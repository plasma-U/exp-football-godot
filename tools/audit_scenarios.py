"""Automated visual & biomechanical audit scenarios using Godot InspectionAPIServer."""

from __future__ import annotations

import argparse
import datetime
import json
import math
import os
import sys
from typing import Any, Dict, List, Optional

sys.path.insert(0, os.path.dirname(__file__))
from inspect_client import GodotInspectClient


def _audit_dir(project_dir: str, session: str) -> str:
    path = os.path.join(project_dir, "debug_screenshots", "audits", session)
    os.makedirs(path, exist_ok=True)
    return path


def _summarize_anomalies(anomalies: List[Dict[str, Any]]) -> Dict[str, Any]:
    by_code: Dict[str, int] = {}
    by_severity: Dict[str, int] = {}
    for item in anomalies:
        code = str(item.get("code", "UNKNOWN"))
        sev = str(item.get("severity", "P2"))
        by_code[code] = by_code.get(code, 0) + 1
        by_severity[sev] = by_severity.get(sev, 0) + 1
    return {
        "total": len(anomalies),
        "by_code": by_code,
        "by_severity": by_severity,
        "items": anomalies[:50],
    }


def run_dribble_and_turn(client: GodotInspectClient, session: str) -> Dict[str, Any]:
    client.load_scene("test_pitch_camera", start_paused=True)
    client.clear_input()
    client.setup_state(
        actors=[{"name": "Player", "pos": [-4.0, 0.0, 0.0], "yaw_deg": 0.0, "vel": [0.0, 0.0, 0.0], "reset_visual": True, "reset_state": True}],
        ball={"pos": [-3.2, 0.2, 0.0], "vel": [0.0, 0.0, 0.0]},
    )

    segments = [
        {"label": "JOG_E", "ticks": 30, "input": {"move": [1.0, 0.0]}, "sample_every": 10, "capture_every": 15},
        {"label": "SPRINT_E", "ticks": 36, "input": {"move": [1.0, 0.0], "sprint": True}, "sample_every": 12, "capture_every": 18},
        {"label": "PIVOT_W", "ticks": 30, "input": {"move": [-1.0, 0.0]}, "sample_every": 6, "capture_every": 10},
        {"label": "CLOSE_N", "ticks": 28, "input": {"move": [0.0, -1.0], "close_control": True}, "sample_every": 7, "capture_every": 14},
    ]

    client.camera_inspect(target="Player", preset="side_profile")
    res_side = client.sequence(
        segments=segments,
        session=session,
        tag="dribble_side",
        focus_actor="Player",
        filmstrip=True,
        filmstrip_cols=4,
    )

    client.clear_input()
    client.setup_state(
        actors=[{"name": "Player", "pos": [-4.0, 0.0, 0.0], "yaw_deg": 0.0, "vel": [0.0, 0.0, 0.0], "reset_visual": True, "reset_state": True}],
        ball={"pos": [-3.2, 0.2, 0.0], "vel": [0.0, 0.0, 0.0]},
    )
    client.camera_inspect(target="Player", preset="boot_closeup")
    res_boot = client.sequence(
        segments=segments,
        session=session,
        tag="dribble_boot",
        focus_actor="Player",
        filmstrip=True,
        filmstrip_cols=4,
    )
    client.clear_input()
    client.release_camera()

    anomalies = list(res_side.get("anomalies", [])) + list(res_boot.get("anomalies", []))
    actions_seen = sorted({
        str(p.get("active_action", ""))
        for s in res_side.get("samples", [])
        for p in s.get("players", [])
        if p.get("active_action")
    })
    return {
        "scenario": "dribble_and_turn",
        "filmstrips": [res_side.get("filmstrip", {}), res_boot.get("filmstrip", {})],
        "actions_seen": actions_seen,
        "anomalies": _summarize_anomalies(anomalies),
    }


def run_kicks_and_volleys(client: GodotInspectClient, session: str) -> Dict[str, Any]:
    client.load_scene("test_ball_launcher", start_paused=True)
    client.setup_state(launcher_auto_serve=False)

    def _reset_and_kick(ball_pos: List[float], ball_vel: List[float], aim: List[float], kick_key: str, tag: str, preset: str) -> Dict[str, Any]:
        client.clear_input()
        client.setup_state(
            actors=[{"name": "Player", "pos": [0.0, 0.0, 0.0], "yaw_deg": 0.0, "vel": [0.0, 0.0, 0.0], "reset_visual": True, "reset_state": True}],
            ball={"pos": ball_pos, "vel": ball_vel, "is_lob": ball_pos[1] > 0.4},
        )
        client.camera_inspect(target="Player", preset=preset)
        return client.sequence(
            segments=[
                {"label": f"{tag}_CHG", "ticks": 12, "input": {"aim_world": aim, kick_key: True}, "sample_every": 6, "capture_every": 12},
                {"label": f"{tag}_REL", "ticks": 18, "input": {"aim_world": aim, kick_key: False}, "sample_every": 2, "capture_every": 3},
            ],
            session=session,
            tag=tag,
            focus_actor="Player",
            filmstrip=True,
            filmstrip_cols=4,
        )

    runs = [
        _reset_and_kick([0.65, 0.2, 0.0], [0.0, 0.0, 0.0], [14.0, 0.0, 0.0], "kick_pass", "kick_pass", "side_profile"),
        _reset_and_kick([0.65, 0.2, 0.0], [0.0, 0.0, 0.0], [18.0, 0.0, 0.0], "kick_shot", "kick_shot", "side_profile"),
        _reset_and_kick([0.65, 0.2, 0.0], [0.0, 0.0, 0.0], [16.0, 0.0, 0.0], "kick_lob", "kick_lob", "side_profile"),
        _reset_and_kick([0.65, 0.2, 0.2], [0.0, 0.0, 0.0], [1.0, 0.0, 12.0], "kick_shot", "turn_kick", "front_3q"),
        _reset_and_kick([0.75, 0.72, 0.35], [0.0, 0.0, -0.5], [16.0, 0.0, 0.0], "kick_shot", "side_volley", "front_3q"),
    ]
    client.clear_input()
    client.release_camera()

    all_anomalies: List[Dict[str, Any]] = []
    filmstrips: List[Dict[str, Any]] = []
    actions_seen = set()
    for r in runs:
        all_anomalies.extend(r.get("anomalies", []))
        if r.get("filmstrip"):
            filmstrips.append(r["filmstrip"])
        for s in r.get("samples", []):
            for p in s.get("players", []):
                if p.get("active_action"):
                    actions_seen.add(str(p["active_action"]))

    return {
        "scenario": "kicks_and_volleys",
        "filmstrips": filmstrips,
        "actions_seen": sorted(actions_seen),
        "anomalies": _summarize_anomalies(all_anomalies),
    }


def run_standing_tackle(client: GodotInspectClient, session: str) -> Dict[str, Any]:
    client.load_scene("test_1v1", start_paused=True)
    client.camera_inspect(target="Player", preset="front_3q")

    # Contested hit scenario.
    client.setup_state(
        actors=[
            {"name": "Player", "pos": [-1.2, 0.0, 0.0], "yaw_deg": 0.0, "vel": [0.0, 0.0, 0.0], "reset_visual": True},
            {"name": "Opponent", "pos": [0.2, 0.0, 0.0], "yaw_deg": 180.0, "vel": [0.0, 0.0, 0.0], "reset_visual": True},
        ],
        ball={"pos": [-0.35, 0.2, 0.0], "vel": [0.0, 0.0, 0.0]},
    )
    res_hit = client.sequence(
        segments=[
            {"label": "HIT_LUNGE", "ticks": 12, "input": {"move": [1.0, 0.0], "tackle": True}, "sample_every": 3, "capture_every": 4},
            {"label": "HIT_AFTER", "ticks": 24, "input": {"move": [0.0, 0.0]}, "sample_every": 6, "capture_every": 8},
        ],
        session=session,
        tag="tackle_hit",
        focus_actor="Player",
        filmstrip=True,
        filmstrip_cols=4,
    )

    # Miss recovery scenario.
    client.setup_state(
        actors=[
            {"name": "Player", "pos": [-3.0, 0.0, 0.0], "yaw_deg": 0.0, "vel": [0.0, 0.0, 0.0], "reset_visual": True},
            {"name": "Opponent", "pos": [2.0, 0.0, 2.0], "yaw_deg": 180.0, "vel": [0.0, 0.0, 0.0], "reset_visual": True},
        ],
        ball={"pos": [2.5, 0.2, 2.0], "vel": [0.0, 0.0, 0.0]},
    )
    res_miss = client.sequence(
        segments=[
            {"label": "MISS_LUNGE", "ticks": 12, "input": {"move": [1.0, 0.0], "tackle": True}, "sample_every": 3, "capture_every": 4},
            {"label": "MISS_REC", "ticks": 28, "input": {"move": [1.0, 0.0]}, "sample_every": 7, "capture_every": 9},
        ],
        session=session,
        tag="tackle_miss",
        focus_actor="Player",
        filmstrip=True,
        filmstrip_cols=4,
    )
    client.clear_input()
    client.release_camera()

    anomalies = list(res_hit.get("anomalies", [])) + list(res_miss.get("anomalies", []))
    return {
        "scenario": "standing_tackle",
        "filmstrips": [res_hit.get("filmstrip", {}), res_miss.get("filmstrip", {})],
        "anomalies": _summarize_anomalies(anomalies),
    }


def run_goalkeeper_audit(client: GodotInspectClient, session: str) -> Dict[str, Any]:
    client.load_scene("test_1v1_gk", start_paused=True)
    client.camera_inspect(target="AwayGK", preset="gk_goal_line")

    tests = [
        ("gk_slow_roll", [10.0, 0.2, 0.2], [2.4, 0.0, 0.0], 70, 5, 12),
        ("gk_hard_corner", [11.5, 0.30, -0.4], [21.5, 2.2, 7.6], 36, 3, 4),
        ("gk_close_catch", [13.5, 0.35, 0.0], [9.0, 0.8, 0.3], 55, 5, 12),
    ]

    filmstrips: List[Dict[str, Any]] = []
    all_anomalies: List[Dict[str, Any]] = []
    states_by_test: Dict[str, List[str]] = {}
    false_dives = 0

    for tag, bpos, bvel, ticks, sample_every, capture_every in tests:
        # Orbit from the pitch side (X < 19.0) so EastGoal/GoalZone never occludes AwayGK.
        client.camera_inspect(
            target="AwayGK",
            absolute=True,
            yaw_deg=-115.0,
            pitch_deg=14.0,
            distance=6.5,
            height_offset=1.1,
        )
        client.setup_state(
            actors=[
                {"name": "Player", "pos": [-10.0, 0.0, 0.0], "yaw_deg": 0.0, "vel": [0.0, 0.0, 0.0]},
                {"name": "Opponent", "pos": [-15.0, 0.0, -9.0], "yaw_deg": 0.0, "vel": [0.0, 0.0, 0.0]},
                {"name": "AwayGK", "pos": [18.6, 0.0, 0.0], "yaw_deg": 180.0, "vel": [0.0, 0.0, 0.0], "reset_visual": True},
            ],
            ball={"pos": bpos, "vel": bvel, "is_lob": False},
        )
        res = client.step(
            ticks=ticks,
            sample_every=sample_every,
            capture_every=capture_every,
            session=session,
            tag=tag,
            focus_actor="AwayGK",
            filmstrip=True,
            filmstrip_cols=4,
        )
        if res.get("filmstrip"):
            filmstrips.append(res["filmstrip"])
        seen = sorted({
            str(p.get("state", ""))
            for s in res.get("samples", [])
            for p in s.get("players", [])
            if p.get("is_gk")
        })
        states_by_test[tag] = seen
        anoms = list(res.get("anomalies", []))
        all_anomalies.extend(anoms)
        false_dives += sum(1 for a in anoms if a.get("code") == "GK_FALSE_DIVE")

    client.release_camera()
    return {
        "scenario": "goalkeeper_audit",
        "filmstrips": filmstrips,
        "states_by_test": states_by_test,
        "gk_false_dives": false_dives,
        "anomalies": _summarize_anomalies(all_anomalies),
    }


def _compute_clustering_stats(samples: List[Dict[str, Any]]) -> Dict[str, float]:
    pair_dists: List[float] = []
    close_pairs = 0
    total_pairs = 0
    for s in samples:
        outfield = [p for p in s.get("players", []) if not p.get("is_gk")]
        for i in range(len(outfield)):
            pi = outfield[i].get("pos", [0.0, 0.0, 0.0])
            for j in range(i + 1, len(outfield)):
                if outfield[i].get("team") != outfield[j].get("team"):
                    continue
                pj = outfield[j].get("pos", [0.0, 0.0, 0.0])
                d = math.hypot(float(pi[0]) - float(pj[0]), float(pi[2]) - float(pj[2]))
                pair_dists.append(d)
                total_pairs += 1
                if d < 2.0:
                    close_pairs += 1
    avg_dist = sum(pair_dists) / len(pair_dists) if pair_dists else 0.0
    cluster_ratio = (close_pairs / total_pairs) if total_pairs else 0.0
    return {
        "avg_teammate_dist_m": round(avg_dist, 3),
        "close_pair_ratio_lt_2m": round(cluster_ratio, 4),
    }


def run_match_11v11_ai(client: GodotInspectClient, session: str) -> Dict[str, Any]:
    client.load_scene("test_11v11", start_paused=True)
    client.setup_state(spectator_mode=True, debug_overlay="TACTICAL")

    client.camera_inspect(preset="tactical_overhead")
    res_tac = client.step(
        ticks=180,
        sample_every=15,
        capture_every=30,
        session=session,
        tag="match_11v11_tactical",
        filmstrip=True,
        filmstrip_cols=4,
    )

    client.camera_mode("FOLLOW_CARRIER")
    res_car = client.step(
        ticks=120,
        sample_every=15,
        capture_every=20,
        session=session,
        tag="match_11v11_carrier",
        focus_actor="carrier",
        filmstrip=True,
        filmstrip_cols=4,
    )

    samples = list(res_tac.get("samples", [])) + list(res_car.get("samples", []))
    anomalies = list(res_tac.get("anomalies", [])) + list(res_car.get("anomalies", []))

    brain_counts: Dict[str, int] = {}
    final_players = res_car.get("final_state", {}).get("players", [])
    for p in final_players:
        b = str(p.get("brain", "UNKNOWN"))
        brain_counts[b] = brain_counts.get(b, 0) + 1

    gk_false_dives = sum(1 for a in anomalies if a.get("code") == "GK_FALSE_DIVE")
    return {
        "scenario": "match_11v11_ai",
        "filmstrips": [res_tac.get("filmstrip", {}), res_car.get("filmstrip", {})],
        "player_count_final": len(final_players),
        "brain_distribution": brain_counts,
        "clustering": _compute_clustering_stats(samples),
        "gk_false_dives": gk_false_dives,
        "anomalies": _summarize_anomalies(anomalies),
    }


def run_gk_extended_audit(client: GodotInspectClient, session: str) -> Dict[str, Any]:
    client.load_scene("test_1v1_gk", start_paused=True)
    filmstrips: List[Dict[str, Any]] = []
    all_anomalies: List[Dict[str, Any]] = []
    states_by_test: Dict[str, List[str]] = {}
    false_dives = 0

    def _setup_pitch_cam() -> None:
        client.camera_inspect(
            target="AwayGK",
            absolute=True,
            yaw_deg=-115.0,
            pitch_deg=14.0,
            distance=6.5,
            height_offset=1.1,
        )

    # High upper-corner shot calibrated for g=9.8, drag=0.016:
    # crosses x=18.6 at t=24 (y=1.68, z=1.71) and x=20.0 at t=29 (y=1.74, z=2.09).
    _setup_pitch_cam()
    client.setup_state(
        actors=[
            {"name": "Player", "pos": [-10.0, 0.0, 0.0], "yaw_deg": 0.0, "vel": [0.0, 0.0, 0.0]},
            {"name": "Opponent", "pos": [-15.0, 0.0, -9.0], "yaw_deg": 0.0, "vel": [0.0, 0.0, 0.0]},
            {"name": "AwayGK", "pos": [18.6, 0.0, 0.0], "yaw_deg": 180.0, "vel": [0.0, 0.0, 0.0], "reset_visual": True},
        ],
        ball={"pos": [11.0, 0.35, -0.25], "vel": [20.5, 5.65, 5.25], "is_lob": False},
    )
    res_high = client.step(
        ticks=42,
        sample_every=3,
        capture_every=5,
        session=session,
        tag="gk_high_dive",
        focus_actor="AwayGK",
        filmstrip=True,
        filmstrip_cols=4,
    )

    # Clean saveable medium shot with Opponent positioned as an open teammate target.
    _setup_pitch_cam()
    client.setup_state(
        actors=[
            {"name": "Player", "pos": [-10.0, 0.0, 0.0], "yaw_deg": 0.0, "vel": [0.0, 0.0, 0.0]},
            {"name": "Opponent", "pos": [-4.0, 0.0, 4.0], "yaw_deg": 0.0, "vel": [0.0, 0.0, 0.0]},
            {"name": "AwayGK", "pos": [18.6, 0.0, 0.0], "yaw_deg": 180.0, "vel": [0.0, 0.0, 0.0], "reset_visual": True},
        ],
        ball={"pos": [13.0, 0.45, 0.0], "vel": [9.5, 0.9, 0.2], "is_lob": False},
    )
    res_dist = client.step(
        ticks=120,
        sample_every=6,
        capture_every=15,
        session=session,
        tag="gk_catch_distribute",
        focus_actor="AwayGK",
        filmstrip=True,
        filmstrip_cols=4,
    )

    # Lateral dribble across the front of goal without shooting -> expect 0 false dives.
    _setup_pitch_cam()
    client.setup_state(
        actors=[
            {"name": "Player", "pos": [11.0, 0.0, -5.0], "yaw_deg": 90.0, "vel": [0.0, 0.0, 0.0], "reset_visual": True},
            {"name": "Opponent", "pos": [-15.0, 0.0, -9.0], "yaw_deg": 0.0, "vel": [0.0, 0.0, 0.0]},
            {"name": "AwayGK", "pos": [18.6, 0.0, 0.0], "yaw_deg": 180.0, "vel": [0.0, 0.0, 0.0], "reset_visual": True},
        ],
        ball={"pos": [11.0, 0.2, -4.4], "vel": [0.0, 0.0, 0.0], "is_lob": False},
    )
    res_lat = client.sequence(
        segments=[
            {"label": "LAT_DRIB", "ticks": 60, "input": {"move": [0.0, 1.0]}, "sample_every": 5, "capture_every": 10},
        ],
        session=session,
        tag="gk_lateral_shuffle",
        focus_actor="AwayGK",
        filmstrip=True,
        filmstrip_cols=4,
    )
    client.clear_input()
    client.release_camera()

    for tag, res in [
        ("gk_high_dive", res_high),
        ("gk_catch_distribute", res_dist),
        ("gk_lateral_shuffle", res_lat),
    ]:
        if res.get("filmstrip"):
            filmstrips.append(res["filmstrip"])
        seen = sorted({
            str(p.get("state", ""))
            for s in res.get("samples", [])
            for p in s.get("players", [])
            if p.get("is_gk")
        })
        states_by_test[tag] = seen
        anoms = list(res.get("anomalies", []))
        all_anomalies.extend(anoms)
        false_dives += sum(1 for a in anoms if a.get("code") == "GK_FALSE_DIVE")

    return {
        "scenario": "gk_extended_audit",
        "filmstrips": filmstrips,
        "states_by_test": states_by_test,
        "gk_false_dives": false_dives,
        "anomalies": _summarize_anomalies(all_anomalies),
    }


def run_aerial_and_curl(client: GodotInspectClient, session: str) -> Dict[str, Any]:
    client.load_scene("test_ball_launcher", start_paused=True)
    client.setup_state(launcher_auto_serve=False)

    filmstrips: List[Dict[str, Any]] = []
    all_anomalies: List[Dict[str, Any]] = []
    actions_seen = set()

    # Aerial trap
    client.clear_input()
    client.setup_state(
        actors=[{"name": "Player", "pos": [0.0, 0.0, 0.0], "yaw_deg": 0.0, "vel": [0.0, 0.0, 0.0], "reset_visual": True, "reset_state": True}],
        ball={"pos": [6.0, 2.4, 0.0], "vel": [-6.2, 1.8, 0.0], "is_lob": True},
    )
    client.camera_inspect(target="Player", preset="side_profile")
    res_trap = client.step(
        ticks=60,
        sample_every=4,
        capture_every=8,
        session=session,
        tag="aerial_trap",
        focus_actor="Player",
        filmstrip=True,
        filmstrip_cols=4,
    )

    # First-time volley
    client.clear_input()
    client.setup_state(
        actors=[{"name": "Player", "pos": [0.0, 0.0, 0.0], "yaw_deg": 0.0, "vel": [0.0, 0.0, 0.0], "reset_visual": True, "reset_state": True}],
        ball={"pos": [3.0, 1.15, 1.8], "vel": [-6.5, 0.4, -3.5], "is_lob": True},
    )
    client.camera_inspect(target="Player", preset="front_3q")
    res_volley = client.sequence(
        segments=[
            {"label": "VOLLEY_CHG", "ticks": 18, "input": {"aim_world": [18.0, 0.0, 0.0], "kick_shot": True}, "sample_every": 3, "capture_every": 6},
            {"label": "VOLLEY_REL", "ticks": 24, "input": {"aim_world": [18.0, 0.0, 0.0], "kick_shot": False}, "sample_every": 2, "capture_every": 4},
        ],
        session=session,
        tag="first_time_volley",
        focus_actor="Player",
        filmstrip=True,
        filmstrip_cols=4,
    )

    # Curl shots (right and left Magnus spin)
    curl_deflections: Dict[str, float] = {}
    curl_runs: List[Dict[str, Any]] = []
    for spin_key, tag in [("spin_right", "curl_shot_right"), ("spin_left", "curl_shot_left")]:
        client.clear_input()
        client.setup_state(
            actors=[{"name": "Player", "pos": [0.0, 0.0, 0.0], "yaw_deg": 0.0, "vel": [0.0, 0.0, 0.0], "reset_visual": True, "reset_state": True}],
            ball={"pos": [0.65, 0.2, 0.0], "vel": [0.0, 0.0, 0.0], "is_lob": False},
        )
        client.camera_inspect(target="Player", preset="back_follow")
        res_curl = client.sequence(
            segments=[
                {"label": f"{tag}_CHG", "ticks": 16, "input": {"aim_world": [18.0, 0.0, 0.0], "kick_shot": True, spin_key: True}, "sample_every": 8, "capture_every": 16},
                {"label": f"{tag}_REL", "ticks": 36, "input": {"aim_world": [18.0, 0.0, 0.0], "kick_shot": False, spin_key: True}, "sample_every": 4, "capture_every": 6},
            ],
            session=session,
            tag=tag,
            focus_actor="Player",
            filmstrip=True,
            filmstrip_cols=4,
        )
        curl_runs.append(res_curl)
        final_bpos = res_curl.get("final_state", {}).get("ball", {}).get("pos", [0.0, 0.0, 0.0])
        curl_deflections[tag] = round(float(final_bpos[2]), 3)

    client.clear_input()
    client.release_camera()

    for r in [res_trap, res_volley, *curl_runs]:
        if r.get("filmstrip"):
            filmstrips.append(r["filmstrip"])
        all_anomalies.extend(r.get("anomalies", []))
        for s in r.get("samples", []):
            for p in s.get("players", []):
                if p.get("active_action"):
                    actions_seen.add(str(p["active_action"]))

    return {
        "scenario": "aerial_and_curl",
        "filmstrips": filmstrips,
        "actions_seen": sorted(actions_seen),
        "curl_lateral_z_deflection_m": curl_deflections,
        "anomalies": _summarize_anomalies(all_anomalies),
    }


def run_agility_and_cuts(client: GodotInspectClient, session: str) -> Dict[str, Any]:
    client.load_scene("test_pitch_camera", start_paused=True)
    client.clear_input()
    client.setup_state(
        actors=[{"name": "Player", "pos": [-6.0, 0.0, 0.0], "yaw_deg": 0.0, "vel": [0.0, 0.0, 0.0], "reset_visual": True, "reset_state": True}],
        ball={"pos": [-5.2, 0.2, 0.0], "vel": [0.0, 0.0, 0.0]},
    )
    client.camera_inspect(target="Player", preset="front_3q")

    segments = [
        {"label": "SPRINT_E", "ticks": 30, "input": {"move": [1.0, 0.0], "sprint": True}, "sample_every": 6, "capture_every": 12},
        {"label": "HARD_STOP", "ticks": 18, "input": {"move": [0.0, 0.0], "close_control": True}, "sample_every": 6, "capture_every": 12},
        {"label": "SETTLE_N", "ticks": 12, "input": {"move": [0.0, -1.0], "close_control": True}, "sample_every": 6, "capture_every": 12},
        {"label": "CUT_N", "ticks": 20, "input": {"move": [0.0, -1.0]}, "sample_every": 6, "capture_every": 12},
        {"label": "SETTLE_E", "ticks": 10, "input": {"move": [1.0, 0.0], "close_control": True}, "sample_every": 5, "capture_every": 10},
        {"label": "CUT_E", "ticks": 20, "input": {"move": [1.0, 0.0]}, "sample_every": 6, "capture_every": 12},
        {"label": "SETTLE_S", "ticks": 10, "input": {"move": [0.0, 1.0], "close_control": True}, "sample_every": 5, "capture_every": 10},
        {"label": "CUT_S", "ticks": 20, "input": {"move": [0.0, 1.0]}, "sample_every": 6, "capture_every": 12},
        {"label": "CLOSE_W", "ticks": 24, "input": {"move": [-1.0, 0.0], "close_control": True}, "sample_every": 6, "capture_every": 12},
    ]
    res = client.sequence(
        segments=segments,
        session=session,
        tag="sprint_stop_slalom",
        focus_actor="Player",
        filmstrip=True,
        filmstrip_cols=4,
    )
    client.clear_input()
    client.release_camera()

    actions_seen = sorted({
        str(p.get("active_action", ""))
        for s in res.get("samples", [])
        for p in s.get("players", [])
        if p.get("active_action")
    })
    return {
        "scenario": "agility_and_cuts",
        "filmstrips": [res.get("filmstrip", {})],
        "actions_seen": actions_seen,
        "anomalies": _summarize_anomalies(list(res.get("anomalies", []))),
    }


def run_duel_1v1_live(client: GodotInspectClient, session: str) -> Dict[str, Any]:
    client.load_scene("test_1v1", start_paused=True)

    # Player attacking duel -> diagonal cut -> shot
    client.clear_input()
    client.setup_state(
        actors=[
            {"name": "Player", "pos": [-7.0, 0.0, 0.0], "yaw_deg": 0.0, "vel": [0.0, 0.0, 0.0], "reset_visual": True, "reset_state": True},
            {"name": "Opponent", "pos": [2.0, 0.0, 0.3], "yaw_deg": 180.0, "vel": [0.0, 0.0, 0.0], "reset_visual": True, "reset_state": True},
        ],
        ball={"pos": [-6.2, 0.2, 0.0], "vel": [0.0, 0.0, 0.0]},
    )
    client.camera_inspect(target="Player", preset="back_follow")
    res_p_att = client.sequence(
        segments=[
            {"label": "DRIBBLE_E", "ticks": 36, "input": {"move": [1.0, 0.0]}, "sample_every": 6, "capture_every": 12},
            {"label": "CUT_DIAG", "ticks": 20, "input": {"move": [0.85, -0.55], "close_control": True}, "sample_every": 5, "capture_every": 10},
            {"label": "SHOT_CHG", "ticks": 10, "input": {"move": [0.85, -0.55], "close_control": True, "aim_world": [20.0, 0.0, 1.8], "kick_shot": True}, "sample_every": 5, "capture_every": 5},
            {"label": "SHOT_REL", "ticks": 24, "input": {"aim_world": [20.0, 0.0, 1.8], "kick_shot": False}, "sample_every": 4, "capture_every": 6},
        ],
        session=session,
        tag="duel_player_attack",
        focus_actor="Player",
        filmstrip=True,
        filmstrip_cols=4,
    )

    # AI attacking West goal while Player closes in and tackles
    client.clear_input()
    client.setup_state(
        actors=[
            {"name": "Opponent", "pos": [6.0, 0.0, 0.0], "yaw_deg": 180.0, "vel": [0.0, 0.0, 0.0], "reset_visual": True, "reset_state": True},
            {"name": "Player", "pos": [-4.0, 0.0, 0.4], "yaw_deg": 0.0, "vel": [0.0, 0.0, 0.0], "reset_visual": True, "reset_state": True},
        ],
        ball={"pos": [5.2, 0.2, 0.0], "vel": [0.0, 0.0, 0.0]},
    )
    client.camera_inspect(target="Player", preset="front_3q")
    res_ai_att = client.sequence(
        segments=[
            {"label": "CLOSE_IN", "ticks": 48, "input": {"move": [1.0, 0.0]}, "sample_every": 8, "capture_every": 12},
            {"label": "TACKLE", "ticks": 16, "input": {"move": [1.0, 0.0], "tackle": True}, "sample_every": 4, "capture_every": 4},
            {"label": "AFTER", "ticks": 20, "input": {"move": [0.0, 0.0]}, "sample_every": 5, "capture_every": 10},
        ],
        session=session,
        tag="duel_ai_attack",
        focus_actor="Player",
        filmstrip=True,
        filmstrip_cols=4,
    )
    client.clear_input()
    client.release_camera()

    anomalies = list(res_p_att.get("anomalies", [])) + list(res_ai_att.get("anomalies", []))
    return {
        "scenario": "duel_1v1_live",
        "filmstrips": [res_p_att.get("filmstrip", {}), res_ai_att.get("filmstrip", {})],
        "anomalies": _summarize_anomalies(anomalies),
    }


def run_match_11v11_extended(client: GodotInspectClient, session: str) -> Dict[str, Any]:
    client.load_scene("test_11v11", start_paused=True)
    client.setup_state(spectator_mode=True, debug_overlay="TACTICAL")
    client.camera_inspect(preset="tactical_overhead")
    res_open = client.step(
        ticks=360,
        sample_every=20,
        capture_every=45,
        session=session,
        tag="match_11v11_openplay",
        focus_actor="carrier",
        filmstrip=True,
        filmstrip_cols=4,
    )

    client.clear_input()
    client.setup_state(spectator_mode=False, debug_overlay="OFF")
    client.camera_mode("FOLLOW_CARRIER")
    res_human = client.sequence(
        segments=[
            {"label": "HUM_DRIB", "ticks": 48, "input": {"move": [1.0, 0.0]}, "sample_every": 10, "capture_every": 20},
            {"label": "HUM_PASS_CHG", "ticks": 12, "input": {"move": [1.0, 0.0], "aim_world": [18.0, 0.0, 0.0], "kick_pass": True}, "sample_every": 10, "capture_every": 20},
            {"label": "HUM_PASS_REL", "ticks": 18, "input": {"move": [1.0, 0.0], "aim_world": [18.0, 0.0, 0.0], "kick_pass": False}, "sample_every": 10, "capture_every": 20},
            {"label": "HUM_SHOT_CHG", "ticks": 14, "input": {"aim_world": [52.0, 0.0, 0.0], "kick_shot": True}, "sample_every": 10, "capture_every": 20},
            {"label": "HUM_SHOT_REL", "ticks": 28, "input": {"aim_world": [52.0, 0.0, 0.0], "kick_shot": False}, "sample_every": 10, "capture_every": 20},
        ],
        session=session,
        tag="match_11v11_human",
        focus_actor="carrier",
        filmstrip=True,
        filmstrip_cols=4,
    )
    client.clear_input()

    samples = list(res_open.get("samples", [])) + list(res_human.get("samples", []))
    anomalies = list(res_open.get("anomalies", [])) + list(res_human.get("anomalies", []))
    final_players = res_human.get("final_state", {}).get("players", [])
    brain_counts: Dict[str, int] = {}
    for p in final_players:
        b = str(p.get("brain", "UNKNOWN"))
        brain_counts[b] = brain_counts.get(b, 0) + 1

    return {
        "scenario": "match_11v11_extended",
        "filmstrips": [res_open.get("filmstrip", {}), res_human.get("filmstrip", {})],
        "player_count_final": len(final_players),
        "brain_distribution": brain_counts,
        "clustering": _compute_clustering_stats(samples),
        "gk_false_dives": sum(1 for a in anomalies if a.get("code") == "GK_FALSE_DIVE"),
        "anomalies": _summarize_anomalies(anomalies),
    }


def run_skills_and_moves(client: GodotInspectClient, session: str) -> Dict[str, Any]:
    client.load_scene("test_pitch_camera", start_paused=True)

    # Skills showcase: StepOver, BodyFeint, RouletteTurn, HeelChop, BallRoll
    client.clear_input()
    client.setup_state(
        actors=[{"name": "Player", "pos": [-4.0, 0.0, 0.0], "yaw_deg": 0.0, "vel": [0.0, 0.0, 0.0], "reset_visual": True, "reset_state": True}],
        ball={"pos": [-3.2, 0.2, 0.0], "vel": [0.0, 0.0, 0.0]},
    )
    client.camera_inspect(target="Player", preset="front_3q")
    res_skills = client.sequence(
        segments=[
            {"label": "DRIB_INIT", "ticks": 16, "input": {"move": [1.0, 0.0]}, "sample_every": 8, "capture_every": 16},
            {"label": "STEPOVER", "ticks": 18, "input": {"move": [1.0, 0.0], "skill_move": True}, "sample_every": 4, "capture_every": 6},
            {"label": "SETTLE_1", "ticks": 14, "input": {"move": [1.0, 0.0], "skill_move": False}, "sample_every": 7, "capture_every": 14},
            {"label": "BODY_FEINT", "ticks": 18, "input": {"move": [0.4, -0.9], "skill_move": True}, "sample_every": 4, "capture_every": 6},
            {"label": "SETTLE_2", "ticks": 14, "input": {"move": [1.0, 0.0], "skill_move": False}, "sample_every": 7, "capture_every": 14},
            {"label": "ROULETTE", "ticks": 22, "input": {"move": [1.0, 0.0], "spin_right": True, "skill_move": True}, "sample_every": 4, "capture_every": 7},
            {"label": "SETTLE_3", "ticks": 14, "input": {"move": [1.0, 0.0], "skill_move": False}, "sample_every": 7, "capture_every": 14},
            {"label": "HEEL_CHOP", "ticks": 18, "input": {"move": [-1.0, 0.0], "skill_move": True}, "sample_every": 4, "capture_every": 6},
            {"label": "SETTLE_4", "ticks": 14, "input": {"move": [1.0, 0.0], "skill_move": False}, "sample_every": 7, "capture_every": 14},
            {"label": "BALL_ROLL", "ticks": 18, "input": {"move": [0.0, 1.0], "close_control": True, "skill_move": True}, "sample_every": 4, "capture_every": 6},
            {"label": "SETTLE_5", "ticks": 12, "input": {"move": [0.0, 0.0], "close_control": False, "skill_move": False}, "sample_every": 6, "capture_every": 12},
        ],
        session=session,
        tag="skills_showcase",
        focus_actor="Player",
        filmstrip=True,
        filmstrip_cols=4,
    )

    # Extended locomotion (off-ball so dribble touches don't mask states): Walk, StrafeLeft, StrafeRight, Backpedal, Sprint -> HardStop braking skid
    client.clear_input()
    client.setup_state(
        actors=[{"name": "Player", "pos": [-4.0, 0.0, 0.0], "yaw_deg": 0.0, "vel": [0.0, 0.0, 0.0], "reset_visual": True, "reset_state": True}],
        ball={"pos": [-12.0, 0.2, 8.0], "vel": [0.0, 0.0, 0.0]},
    )
    client.camera_inspect(target="Player", preset="side_profile")
    res_loco = client.sequence(
        segments=[
            {"label": "WALK_SLOW", "ticks": 22, "input": {"move": [0.42, 0.0]}, "sample_every": 4, "capture_every": 11},
            {"label": "STRAFE_L", "ticks": 12, "input": {"move": [0.0, -1.0]}, "sample_every": 2, "capture_every": 6},
            {"label": "FACE_E", "ticks": 12, "input": {"move": [1.0, 0.0]}, "sample_every": 6, "capture_every": 12},
            {"label": "STRAFE_R", "ticks": 12, "input": {"move": [0.0, 1.0]}, "sample_every": 2, "capture_every": 6},
            {"label": "BACKPEDAL", "ticks": 22, "input": {"move": [-1.0, 0.0], "close_control": True, "aim_world": [18.0, 0.0, 0.0]}, "sample_every": 4, "capture_every": 11},
            {"label": "SPRINT_E", "ticks": 32, "input": {"move": [1.0, 0.0], "sprint": True}, "sample_every": 8, "capture_every": 16},
            {"label": "HARD_STOP", "ticks": 22, "input": {"move": [0.0, 0.0]}, "sample_every": 4, "capture_every": 8},
        ],
        session=session,
        tag="locomotion_ext",
        focus_actor="Player",
        filmstrip=True,
        filmstrip_cols=4,
    )
    client.clear_input()
    client.release_camera()

    anomalies = list(res_skills.get("anomalies", [])) + list(res_loco.get("anomalies", []))
    actions_seen = sorted({
        str(p.get("active_action", ""))
        for r in (res_skills, res_loco)
        for s in r.get("samples", [])
        for p in s.get("players", [])
        if p.get("active_action")
    })
    return {
        "scenario": "skills_and_moves",
        "filmstrips": [res_skills.get("filmstrip", {}), res_loco.get("filmstrip", {})],
        "actions_seen": actions_seen,
        "anomalies": _summarize_anomalies(anomalies),
    }


def run_headers_and_specials(client: GodotInspectClient, session: str) -> Dict[str, Any]:
    client.load_scene("test_ball_launcher", start_paused=True)
    client.setup_state(launcher_auto_serve=False)

    filmstrips: List[Dict[str, Any]] = []
    all_anomalies: List[Dict[str, Any]] = []
    actions_seen = set()

    # Chest trap lob (g=9.8, drag=0.016): arrives at x=0.53..-0.02 (t=28..32) at y=1.31..1.16 m, spd=8.46..8.55 m/s.
    client.clear_input()
    client.setup_state(
        actors=[{"name": "Player", "pos": [0.0, 0.0, 0.0], "yaw_deg": 0.0, "vel": [0.0, 0.0, 0.0], "reset_visual": True, "reset_state": True}],
        ball={"pos": [4.5, 1.15, 0.0], "vel": [-8.8, 2.75, 0.0], "is_lob": True},
    )
    client.camera_inspect(target="Player", preset="side_profile")
    res_chest = client.step(
        ticks=48,
        sample_every=4,
        capture_every=8,
        session=session,
        tag="chest_trap",
        focus_actor="Player",
        filmstrip=True,
        filmstrip_cols=4,
    )

    # Standing header (g=9.8, drag=0.016): arrives at x=0.94..0.13 (t=12..18) at y=1.66..1.61 m, spd=8.13..8.18 m/s.
    client.clear_input()
    client.setup_state(
        actors=[{"name": "Player", "pos": [0.0, 0.0, 0.0], "yaw_deg": 0.0, "vel": [0.0, 0.0, 0.0], "reset_visual": True, "reset_state": True}],
        ball={"pos": [2.6, 1.48, 0.0], "vel": [-8.4, 2.0, 0.0], "is_lob": True},
    )
    client.camera_inspect(target="Player", preset="side_profile")
    res_hdr_stand = client.sequence(
        segments=[
            {"label": "HDR_S_CHG", "ticks": 10, "input": {"aim_world": [16.0, 0.0, 0.0], "kick_shot": True}, "sample_every": 2, "capture_every": 5},
            {"label": "HDR_S_REL", "ticks": 24, "input": {"aim_world": [16.0, 0.0, 0.0], "kick_shot": False}, "sample_every": 2, "capture_every": 4},
        ],
        session=session,
        tag="header_stand",
        focus_actor="Player",
        filmstrip=True,
        filmstrip_cols=4,
    )

    # Jumping header (g=9.8, drag=0.016): arrives at x=0.94..0.13 (t=12..18) at y=2.08..2.03 m, spd=8.13..8.18 m/s.
    client.clear_input()
    client.setup_state(
        actors=[{"name": "Player", "pos": [0.0, 0.0, 0.0], "yaw_deg": 0.0, "vel": [0.0, 0.0, 0.0], "reset_visual": True, "reset_state": True}],
        ball={"pos": [2.6, 1.90, 0.0], "vel": [-8.4, 2.0, 0.0], "is_lob": True},
    )
    client.camera_inspect(target="Player", preset="side_profile")
    res_hdr_jump = client.sequence(
        segments=[
            {"label": "HDR_J_CHG", "ticks": 10, "input": {"aim_world": [16.0, 0.0, 0.0], "kick_shot": True}, "sample_every": 2, "capture_every": 5},
            {"label": "HDR_J_REL", "ticks": 26, "input": {"aim_world": [16.0, 0.0, 0.0], "kick_shot": False}, "sample_every": 2, "capture_every": 4},
        ],
        session=session,
        tag="header_jump",
        focus_actor="Player",
        filmstrip=True,
        filmstrip_cols=4,
    )

    # Curl strike (kick_shot + spin_right)
    client.clear_input()
    client.setup_state(
        actors=[{"name": "Player", "pos": [0.0, 0.0, 0.0], "yaw_deg": 0.0, "vel": [0.0, 0.0, 0.0], "reset_visual": True, "reset_state": True}],
        ball={"pos": [0.65, 0.2, 0.0], "vel": [0.0, 0.0, 0.0], "is_lob": False},
    )
    client.camera_inspect(target="Player", preset="front_3q")
    res_curl = client.sequence(
        segments=[
            {"label": "CURL_CHG", "ticks": 14, "input": {"aim_world": [18.0, 0.0, 0.0], "kick_shot": True, "spin_right": True}, "sample_every": 7, "capture_every": 14},
            {"label": "CURL_REL", "ticks": 30, "input": {"aim_world": [18.0, 0.0, 0.0], "kick_shot": False, "spin_right": True}, "sample_every": 3, "capture_every": 6},
        ],
        session=session,
        tag="curl_strike",
        focus_actor="Player",
        filmstrip=True,
        filmstrip_cols=4,
    )

    # Backheel pass (ball behind/close, aimed behind player)
    client.clear_input()
    client.setup_state(
        actors=[{"name": "Player", "pos": [0.0, 0.0, 0.0], "yaw_deg": 0.0, "vel": [0.0, 0.0, 0.0], "reset_visual": True, "reset_state": True}],
        ball={"pos": [-0.35, 0.2, 0.0], "vel": [0.0, 0.0, 0.0], "is_lob": False},
    )
    client.camera_inspect(target="Player", preset="front_3q")
    res_backheel = client.sequence(
        segments=[
            {"label": "BH_CHG", "ticks": 10, "input": {"aim_world": [-12.0, 0.0, 0.0], "kick_pass": True}, "sample_every": 2, "capture_every": 5},
            {"label": "BH_REL", "ticks": 22, "input": {"aim_world": [-12.0, 0.0, 0.0], "kick_pass": False}, "sample_every": 2, "capture_every": 4},
        ],
        session=session,
        tag="backheel_pass",
        focus_actor="Player",
        filmstrip=True,
        filmstrip_cols=4,
    )

    client.clear_input()
    client.release_camera()

    for r in (res_chest, res_hdr_stand, res_hdr_jump, res_curl, res_backheel):
        if r.get("filmstrip"):
            filmstrips.append(r["filmstrip"])
        all_anomalies.extend(r.get("anomalies", []))
        for s in r.get("samples", []):
            for p in s.get("players", []):
                if p.get("active_action"):
                    actions_seen.add(str(p["active_action"]))

    return {
        "scenario": "headers_and_specials",
        "filmstrips": filmstrips,
        "actions_seen": sorted(actions_seen),
        "anomalies": _summarize_anomalies(all_anomalies),
    }


def run_slide_tackle_and_gk_ext(client: GodotInspectClient, session: str) -> Dict[str, Any]:
    filmstrips: List[Dict[str, Any]] = []
    all_anomalies: List[Dict[str, Any]] = []
    states_by_test: Dict[str, List[str]] = {}

    # Slide tackle duel in test_1v1
    client.load_scene("test_1v1", start_paused=True)
    client.clear_input()
    client.setup_state(
        actors=[
            {"name": "Player", "pos": [-2.0, 0.0, 0.0], "yaw_deg": 0.0, "vel": [0.0, 0.0, 0.0], "reset_visual": True, "reset_state": True},
            {"name": "Opponent", "pos": [0.0, 0.0, 0.0], "yaw_deg": 180.0, "vel": [0.0, 0.0, 0.0], "reset_visual": True, "reset_state": True},
        ],
        ball={"pos": [-0.6, 0.2, 0.0], "vel": [0.0, 0.0, 0.0]},
    )
    client.camera_inspect(target="Player", preset="front_3q")
    res_slide = client.sequence(
        segments=[
            {"label": "SLIDE_TRIG", "ticks": 8, "input": {"move": [1.0, 0.0], "slide_tackle": True}, "sample_every": 4, "capture_every": 4},
            {"label": "SLIDE_RUN", "ticks": 36, "input": {"move": [1.0, 0.0], "slide_tackle": False}, "sample_every": 4, "capture_every": 4},
        ],
        session=session,
        tag="slide_tackle_duel",
        focus_actor="Player",
        filmstrip=True,
        filmstrip_cols=4,
    )
    if res_slide.get("filmstrip"):
        filmstrips.append(res_slide["filmstrip"])
    all_anomalies.extend(res_slide.get("anomalies", []))

    # Extended GK dive -> getup, smother, and high aerial punch
    client.load_scene("test_1v1_gk", start_paused=True)
    gk_tests = [
        ("gk_dive_getup", [11.5, 0.30, -0.4], [21.5, 2.2, 7.6], 75, 5, 8),
        ("gk_smother_low", [13.0, 0.20, 0.0], [4.2, 0.0, 0.0], 65, 5, 8),
        # Crosses x=18.40..18.73 (t=20..21) at y=1.95..2.00 m, z=0.25..0.26 m, spd=19.70..19.83 m/s (above parry_high_y=1.78 and parry_min_speed=17.5).
        ("gk_aerial_punch", [11.5, 0.45, 0.0], [22.0, 6.55, 0.8], 60, 4, 8),
    ]
    false_dives = 0
    for tag, bpos, bvel, ticks, sample_every, capture_every in gk_tests:
        client.camera_inspect(
            target="AwayGK",
            absolute=True,
            yaw_deg=-115.0,
            pitch_deg=14.0,
            distance=6.5,
            height_offset=1.1,
        )
        client.setup_state(
            actors=[
                {"name": "Player", "pos": [-10.0, 0.0, 0.0], "yaw_deg": 0.0, "vel": [0.0, 0.0, 0.0]},
                {"name": "Opponent", "pos": [-15.0, 0.0, -9.0], "yaw_deg": 0.0, "vel": [0.0, 0.0, 0.0]},
                {"name": "AwayGK", "pos": [18.6, 0.0, 0.0], "yaw_deg": 180.0, "vel": [0.0, 0.0, 0.0], "reset_visual": True},
            ],
            ball={"pos": bpos, "vel": bvel, "is_lob": False},
        )
        res = client.step(
            ticks=ticks,
            sample_every=sample_every,
            capture_every=capture_every,
            session=session,
            tag=tag,
            focus_actor="AwayGK",
            filmstrip=True,
            filmstrip_cols=4,
        )
        if res.get("filmstrip"):
            filmstrips.append(res["filmstrip"])
        seen = sorted({
            str(p.get("state", ""))
            for s in res.get("samples", [])
            for p in s.get("players", [])
            if p.get("is_gk")
        })
        states_by_test[tag] = seen
        anoms = list(res.get("anomalies", []))
        all_anomalies.extend(anoms)
        false_dives += sum(1 for a in anoms if a.get("code") == "GK_FALSE_DIVE")

    client.clear_input()
    client.release_camera()
    return {
        "scenario": "slide_tackle_and_gk_ext",
        "filmstrips": filmstrips,
        "states_by_test": states_by_test,
        "gk_false_dives": false_dives,
        "anomalies": _summarize_anomalies(all_anomalies),
    }


SCENARIOS = {
    "dribble_and_turn": run_dribble_and_turn,
    "kicks_and_volleys": run_kicks_and_volleys,
    "standing_tackle": run_standing_tackle,
    "goalkeeper_audit": run_goalkeeper_audit,
    "match_11v11_ai": run_match_11v11_ai,
    "gk_extended_audit": run_gk_extended_audit,
    "aerial_and_curl": run_aerial_and_curl,
    "agility_and_cuts": run_agility_and_cuts,
    "duel_1v1_live": run_duel_1v1_live,
    "match_11v11_extended": run_match_11v11_extended,
    "skills_and_moves": run_skills_and_moves,
    "headers_and_specials": run_headers_and_specials,
    "slide_tackle_and_gk_ext": run_slide_tackle_and_gk_ext,
}


def main(argv: Optional[List[str]] = None) -> int:
    parser = argparse.ArgumentParser(description="Run automated visual & biomech audit scenarios")
    parser.add_argument("--all", action="store_true", help="Run all audit scenarios")
    parser.add_argument("--only", choices=sorted(SCENARIOS.keys()), help="Run a single scenario")
    parser.add_argument("--attach", action="store_true", help="Attach to an already running Godot instance")
    parser.add_argument("--port", type=int, default=19870)
    parser.add_argument("--session", default="")
    parser.add_argument("--resolution", default="1280x720")
    args = parser.parse_args(argv)

    if not args.all and not args.only:
        parser.error("Specify --all or --only <scenario>")

    session = args.session or datetime.datetime.now().strftime("audit_%Y%m%d_%H%M%S")
    selected = list(SCENARIOS.keys()) if args.all else [args.only]

    client = GodotInspectClient(port=args.port)
    out_dir = _audit_dir(client.project_dir, session)

    if args.attach:
        client.health(timeout=3.0)
        client.attached = True
    else:
        client.connect_or_launch(resolution=args.resolution)

    results: List[Dict[str, Any]] = []
    try:
        for name in selected:
            print(f"[AUDIT] Running {name}...")
            res = SCENARIOS[name](client, session)
            results.append(res)
            print(
                f"[AUDIT] Done {name}: anomalies={res.get('anomalies', {}).get('total', 0)}"
            )
    finally:
        if not args.attach:
            client.close()

    summary = {
        "session": session,
        "port": args.port,
        "scenarios": results,
    }
    summary_path = os.path.join(out_dir, "audit_summary.json")
    with open(summary_path, "w", encoding="utf-8") as fh:
        json.dump(summary, fh, indent=2)
    print(f"[AUDIT] Summary saved to {summary_path}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
