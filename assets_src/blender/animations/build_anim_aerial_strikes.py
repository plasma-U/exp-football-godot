"""Author and export 5 aerial/strike animation-only clips for the outfield player.

Idempotent headless Blender 5.3 CLI script:
    "C:\\Program Files\\Blender Foundation\\Blender 5.3\\blender.exe" --background --python assets_src/blender/animations/build_anim_aerial_strikes.py

Outputs:
    assets_src/blender/animations/header_stand.blend  -> assets/characters/player/animations/header_stand.glb
    assets_src/blender/animations/header_jump.blend   -> assets/characters/player/animations/header_jump.glb
    assets_src/blender/animations/chest_trap.blend    -> assets/characters/player/animations/chest_trap.glb
    assets_src/blender/animations/curl_strike.blend   -> assets/characters/player/animations/curl_strike.glb
    assets_src/blender/animations/backheel_pass.blend -> assets/characters/player/animations/backheel_pass.glb

Never modifies player_modular.blend, player_rig.glb, GDScript, or existing .glb files.
"""

from __future__ import annotations

import math
import sys
from pathlib import Path
from typing import Dict, List, Optional, Sequence, Tuple

import bpy
from mathutils import Quaternion, Vector

SCRIPT_DIR = Path(__file__).resolve().parent
if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))

from export_anim_glb import (  # noqa: E402
    ANIM_OUT_DIR,
    EXPECTED_BONES,
    SCENE_FPS,
    audit_reimported_glb,
    compute_boot_min_z,
    keyframe_all_bones,
    prepare_armature_only_scene,
    save_anim_blend_and_export,
    set_bone_world_delta_location,
    set_bone_world_rot,
    smooth_action_curves,
)


def _reset_root(arm_obj: bpy.types.Object) -> None:
    pb = arm_obj.pose.bones["Root"]
    pb.rotation_mode = "QUATERNION"
    pb.location = Vector((0.0, 0.0, 0.0))
    pb.rotation_quaternion = Quaternion((1.0, 0.0, 0.0, 0.0))


def _smoothstep(t: float) -> float:
    t = max(0.0, min(1.0, t))
    return t * t * (3.0 - 2.0 * t)


def _eval_keys(keys: Sequence[Tuple[float, float]], t: float) -> float:
    if t <= keys[0][0]:
        return keys[0][1]
    if t >= keys[-1][0]:
        return keys[-1][1]
    for i in range(len(keys) - 1):
        t0, v0 = keys[i]
        t1, v1 = keys[i + 1]
        if t <= t1:
            local = (t - t0) / max(1e-6, t1 - t0)
            return v0 + (v1 - v0) * _smoothstep(local)
    return keys[-1][1]


def _align_boots_to_floor(
    arm_obj: bpy.types.Object,
    boots_obj: Optional[bpy.types.Object],
    hips_world_offset: Vector,
    floor_target_z: float = 0.004,
) -> float:
    set_bone_world_delta_location(arm_obj, "Hips", hips_world_offset)
    bpy.context.view_layer.update()
    lowest = compute_boot_min_z(arm_obj, boots_obj)
    if lowest < floor_target_z:
        shift = floor_target_z - lowest
        set_bone_world_delta_location(
            arm_obj,
            "Hips",
            Vector((hips_world_offset.x, hips_world_offset.y, hips_world_offset.z + shift)),
        )
        bpy.context.view_layer.update()
        return shift
    return 0.0


def _clamp_floor_after_smooth(
    arm_obj: bpy.types.Object,
    boots_obj: bpy.types.Object,
    frame_start: int,
    frame_end: int,
    floor_target_z: float = 0.003,
) -> None:
    scene = bpy.context.scene
    hips_bone = arm_obj.data.bones["Hips"]
    hips_pb = arm_obj.pose.bones["Hips"]
    rest_inv = hips_bone.matrix_local.to_3x3().inverted()
    for f in range(frame_start, frame_end + 1):
        scene.frame_set(f)
        bpy.context.view_layer.update()
        lowest = compute_boot_min_z(arm_obj, boots_obj)
        if lowest < floor_target_z:
            shift = floor_target_z - lowest
            hips_pb.location = hips_pb.location + (rest_inv @ Vector((0.0, 0.0, shift)))
            hips_pb.keyframe_insert(data_path="location", frame=f, group="Hips")
            bpy.context.view_layer.update()


def _quat_p2p_deg(qs: Sequence[Quaternion]) -> float:
    max_sep = 0.0
    for i in range(len(qs)):
        qi = qs[i]
        for j in range(i + 1, len(qs)):
            dq = abs(qi.dot(qs[j]))
            max_sep = max(max_sep, 2.0 * math.acos(min(1.0, dq)))
    return math.degrees(max_sep)


def _audit_player_action(
    arm_obj: bpy.types.Object,
    action_name: str,
    frame_start: int,
    frame_end: int,
    expected_duration_s: float,
    boots_obj: bpy.types.Object,
    min_boot_z_limit: float = 0.0,
) -> Dict[str, float]:
    scene = bpy.context.scene
    fps = scene.render.fps / scene.render.fps_base
    duration_s = (frame_end - frame_start) / fps
    assert abs(duration_s - expected_duration_s) <= 0.015, (
        f"{action_name}: duration {duration_s:.4f}s != {expected_duration_s:.4f}s"
    )
    assert len(arm_obj.data.bones) == 22
    assert {b.name for b in arm_obj.data.bones} == set(EXPECTED_BONES)

    max_root_pos_err = 0.0
    max_root_rot_err = 0.0
    min_boot_z = 999.0
    max_boot_z = -999.0
    min_hips_z = 999.0
    max_hips_z = -999.0
    min_torso_pitch_deg = 999.0
    max_torso_pitch_deg = -999.0
    min_knee_flex = 999.0
    max_knee_flex = -999.0
    min_r_foot_y = 999.0
    max_r_foot_y = -999.0
    max_r_foot_yaw_out_deg = 0.0
    min_ua_l_x = 999.0
    max_ua_l_x = -999.0
    max_ua_r_x = -999.0
    hand_quats: Dict[str, List[Quaternion]] = {"L": [], "R": []}

    for f in range(frame_start, frame_end + 1):
        scene.frame_set(f)
        bpy.context.view_layer.update()

        root_pb = arm_obj.pose.bones["Root"]
        max_root_pos_err = max(max_root_pos_err, root_pb.location.length)
        max_root_rot_err = max(max_root_rot_err, root_pb.rotation_quaternion.angle)

        boot_z = compute_boot_min_z(arm_obj, boots_obj)
        min_boot_z = min(min_boot_z, boot_z)
        max_boot_z = max(max_boot_z, boot_z)

        hips_pb = arm_obj.pose.bones["Hips"]
        chest_pb = arm_obj.pose.bones["Chest"]
        min_hips_z = min(min_hips_z, hips_pb.head.z)
        max_hips_z = max(max_hips_z, hips_pb.head.z)

        torso_vec = (chest_pb.tail - hips_pb.head).normalized()
        torso_pitch_deg = math.degrees(math.atan2(-torso_vec.y, torso_vec.z))
        min_torso_pitch_deg = min(min_torso_pitch_deg, torso_pitch_deg)
        max_torso_pitch_deg = max(max_torso_pitch_deg, torso_pitch_deg)

        for side in ("L", "R"):
            ul = arm_obj.pose.bones[f"UpperLeg.{side}"]
            ll = arm_obj.pose.bones[f"LowerLeg.{side}"]
            thigh_dir = (ul.tail - ul.head).normalized()
            shin_dir = (ll.tail - ll.head).normalized()
            knee_flex_signed = -(shin_dir.y * thigh_dir.z - shin_dir.z * thigh_dir.y)
            min_knee_flex = min(min_knee_flex, knee_flex_signed)
            max_knee_flex = max(max_knee_flex, knee_flex_signed)
            hand_quats[side].append(arm_obj.pose.bones[f"Hand.{side}"].rotation_quaternion.copy())

        fr = arm_obj.pose.bones["Foot.R"]
        min_r_foot_y = min(min_r_foot_y, fr.head.y)
        max_r_foot_y = max(max_r_foot_y, fr.head.y)
        fv = fr.tail - fr.head
        yaw_out_r = math.degrees(math.atan2(-fv.x, -fv.y))
        max_r_foot_yaw_out_deg = max(max_r_foot_yaw_out_deg, yaw_out_r)

        ul_arm_l = arm_obj.pose.bones["UpperArm.L"]
        ul_arm_r = arm_obj.pose.bones["UpperArm.R"]
        min_ua_l_x = min(min_ua_l_x, ul_arm_l.tail.x)
        max_ua_l_x = max(max_ua_l_x, ul_arm_l.tail.x)
        max_ua_r_x = min(max_ua_r_x, ul_arm_r.tail.x) if max_ua_r_x < 0 else ul_arm_r.tail.x

    hand_l_p2p = _quat_p2p_deg(hand_quats["L"])
    hand_r_p2p = _quat_p2p_deg(hand_quats["R"])

    assert max_root_pos_err <= 1e-5, f"{action_name}: Root moved {max_root_pos_err:.6f} m"
    assert max_root_rot_err <= 1e-5, f"{action_name}: Root rotated {max_root_rot_err:.6f} rad"
    assert min_boot_z >= min_boot_z_limit, (
        f"{action_name}: bootMinZ {min_boot_z:.4f} < {min_boot_z_limit:.4f}"
    )
    assert min_knee_flex >= -0.025, f"{action_name}: knee hyperextended ({min_knee_flex:.4f})"

    m = {
        "duration_s": duration_s,
        "min_boot_z": min_boot_z,
        "max_boot_z": max_boot_z,
        "min_hips_z": min_hips_z,
        "max_hips_z": max_hips_z,
        "hips_rise_m": max_hips_z - min_hips_z,
        "min_torso_pitch_deg": min_torso_pitch_deg,
        "max_torso_pitch_deg": max_torso_pitch_deg,
        "min_knee_flex": min_knee_flex,
        "max_knee_flex": max_knee_flex,
        "min_r_foot_y": min_r_foot_y,
        "max_r_foot_y": max_r_foot_y,
        "r_foot_sweep_m": max_r_foot_y - min_r_foot_y,
        "max_r_foot_yaw_out_deg": max_r_foot_yaw_out_deg,
        "hand_l_p2p_deg": hand_l_p2p,
        "hand_r_p2p_deg": hand_r_p2p,
    }
    print(
        f"[AUDIT PASS] {action_name:<14} dur={duration_s:.2f}s | bootZ=[{min_boot_z:.4f},{max_boot_z:.4f}]m | "
        f"hipsZ=[{min_hips_z:.3f},{max_hips_z:.3f}]m | pitch=[{min_torso_pitch_deg:.1f},{max_torso_pitch_deg:.1f}]deg | "
        f"knee=[{min_knee_flex:.3f},{max_knee_flex:.3f}] | rFootY=[{min_r_foot_y:.3f},{max_r_foot_y:.3f}]m | "
        f"rYawOut={max_r_foot_yaw_out_deg:.1f}deg | handP2P=({hand_l_p2p:.1f},{hand_r_p2p:.1f})deg"
    )
    return m


def build_header_stand() -> None:
    """0.42 s planted standing header: arch back (-18 deg) -> forehead snap (+28 deg) at t=0.35."""
    action_name = "HeaderStand"
    duration_s = 0.42
    frame_start, frame_end = 0, 21  # 21 / 50 fps = 0.42 s
    lock_strike = round(0.35 * frame_end)  # frame 7

    arm_obj, action, boots_obj = prepare_armature_only_scene(
        action_name, frame_start, frame_end, fps=SCENE_FPS, keep_boots_for_audit=True
    )
    scene = bpy.context.scene
    prev_q: Dict[str, Quaternion] = {}

    def rot(name: str, rx: float = 0.0, ry: float = 0.0, rz: float = 0.0) -> None:
        prev_q[name] = set_bone_world_rot(arm_obj, name, rx, ry, rz, prev_q.get(name))

    curves: Dict[str, Sequence[Tuple[float, float]]] = {
        "hips_y": [(0.00, 0.0), (0.18, 0.03), (0.35, -0.05), (0.58, -0.04), (1.00, 0.0)],
        "hips_z": [(0.00, -0.03), (0.18, -0.045), (0.35, -0.055), (0.58, -0.05), (1.00, -0.03)],
        # Chord torso pitch (Hips.head -> Chest.tail):
        # t=0.18 -> ~-18 deg arch back; t=0.35 -> ~+28 deg forehead snap forward!
        "hips_rx": [(0.00, 2.0), (0.18, -9.0), (0.35, 13.0), (0.58, 9.0), (1.00, 2.0)],
        "spine_rx": [(0.00, 1.5), (0.18, -9.0), (0.35, 12.0), (0.58, 8.0), (1.00, 1.5)],
        "chest_rx": [(0.00, 1.5), (0.18, -9.0), (0.35, 12.0), (0.58, 8.0), (1.00, 1.5)],
        "neck_rx": [(0.00, -2.0), (0.18, -10.0), (0.35, 14.0), (0.58, 8.0), (1.00, -2.0)],
        "head_rx": [(0.00, -2.0), (0.18, -8.0), (0.35, 12.0), (0.58, 6.0), (1.00, -2.0)],
        # Arms rise slightly during arch, whip downward/back for snap torque.
        "ua_rx": [(0.00, -6.0), (0.18, -28.0), (0.35, 18.0), (0.58, 12.0), (1.00, -6.0)],
        "ua_ry_out": [(0.00, 6.0), (0.18, 22.0), (0.35, 18.0), (0.58, 12.0), (1.00, 6.0)],
        "la_rx": [(0.00, -26.0), (0.18, -36.0), (0.35, -48.0), (0.58, -40.0), (1.00, -26.0)],
        # Staggered planted stance: .L slightly forward, .R braced back.
        "l_hip_rx": [(0.00, -14.0), (0.18, -18.0), (0.35, -24.0), (0.58, -20.0), (1.00, -14.0)],
        "l_knee_rx": [(0.00, 22.0), (0.18, 28.0), (0.35, 34.0), (0.58, 28.0), (1.00, 22.0)],
        "r_hip_rx": [(0.00, 2.0), (0.18, 4.0), (0.35, -4.0), (0.58, -2.0), (1.00, 2.0)],
        "r_knee_rx": [(0.00, 14.0), (0.18, 16.0), (0.35, 22.0), (0.58, 18.0), (1.00, 14.0)],
    }

    for f in range(frame_start, frame_end + 1):
        scene.frame_set(f)
        t = f / float(frame_end)
        _reset_root(arm_obj)
        hrx = _eval_keys(curves["hips_rx"], t)
        srx = _eval_keys(curves["spine_rx"], t)
        crx = _eval_keys(curves["chest_rx"], t)
        torso_rx = hrx + srx + crx

        rot("Hips", rx=hrx)
        rot("Spine", rx=srx)
        rot("Chest", rx=crx)
        rot("Neck", rx=_eval_keys(curves["neck_rx"], t))
        rot("Head", rx=_eval_keys(curves["head_rx"], t))

        ua_rx = _eval_keys(curves["ua_rx"], t) - 0.55 * torso_rx
        ua_out = _eval_keys(curves["ua_ry_out"], t)
        la_rx = _eval_keys(curves["la_rx"], t)
        rot("Shoulder.L", rx=-2.0, ry=-2.0)
        rot("UpperArm.L", rx=ua_rx, ry=-ua_out, rz=4.0)
        rot("LowerArm.L", rx=la_rx, ry=4.0, rz=-4.0)
        rot("Hand.L", rx=-6.0 + 0.18 * _eval_keys(curves["ua_rx"], t))

        rot("Shoulder.R", rx=-2.0, ry=2.0)
        rot("UpperArm.R", rx=ua_rx, ry=ua_out, rz=-4.0)
        rot("LowerArm.R", rx=la_rx, ry=-4.0, rz=4.0)
        rot("Hand.R", rx=-6.0 + 0.18 * _eval_keys(curves["ua_rx"], t))

        lh = _eval_keys(curves["l_hip_rx"], t)
        lk = _eval_keys(curves["l_knee_rx"], t)
        rot("UpperLeg.L", rx=lh, ry=1.5, rz=3.0)
        rot("LowerLeg.L", rx=lk)
        rot("Foot.L", rx=-(hrx + lh + lk), rz=-3.0)
        rot("Toe.L")

        rh = _eval_keys(curves["r_hip_rx"], t)
        rk = _eval_keys(curves["r_knee_rx"], t)
        rot("UpperLeg.R", rx=rh, ry=-1.5, rz=-3.0)
        rot("LowerLeg.R", rx=rk)
        rot("Foot.R", rx=-(hrx + rh + rk), rz=3.0)
        rot("Toe.R")

        _align_boots_to_floor(arm_obj, boots_obj, Vector((0.0, _eval_keys(curves["hips_y"], t), _eval_keys(curves["hips_z"], t))), 0.004)
        keyframe_all_bones(arm_obj, f)

    smooth_action_curves(arm_obj, action, frame_start, frame_end, looping=False, strength=0.30, lock_frames=[lock_strike])
    _clamp_floor_after_smooth(arm_obj, boots_obj, frame_start, frame_end, floor_target_z=0.003)

    m = _audit_player_action(arm_obj, action_name, frame_start, frame_end, duration_s, boots_obj, min_boot_z_limit=0.002)
    assert m["min_torso_pitch_deg"] <= -14.0, f"HeaderStand arch back too small: {m['min_torso_pitch_deg']:.1f}deg"
    assert m["max_torso_pitch_deg"] >= 24.0, f"HeaderStand snap forward too small: {m['max_torso_pitch_deg']:.1f}deg"

    blend_path = SCRIPT_DIR / "header_stand.blend"
    glb_path = ANIM_OUT_DIR / "header_stand.glb"
    save_anim_blend_and_export(arm_obj, action, blend_path, glb_path, interpolation="BEZIER")
    audit_reimported_glb(glb_path, action_name, duration_s)


def build_header_jump() -> None:
    """0.58 s jumping header: crouch -> +0.42 m leap -> mid-air forehead snap -> cushioned landing."""
    action_name = "HeaderJump"
    duration_s = 0.58
    frame_start, frame_end = 0, 29  # 29 / 50 fps = 0.58 s
    lock_strike = round(0.48 * frame_end)  # frame 14

    arm_obj, action, boots_obj = prepare_armature_only_scene(
        action_name, frame_start, frame_end, fps=SCENE_FPS, keep_boots_for_audit=True
    )
    scene = bpy.context.scene
    prev_q: Dict[str, Quaternion] = {}

    def rot(name: str, rx: float = 0.0, ry: float = 0.0, rz: float = 0.0) -> None:
        prev_q[name] = set_bone_world_rot(arm_obj, name, rx, ry, rz, prev_q.get(name))

    curves: Dict[str, Sequence[Tuple[float, float]]] = {
        "hips_y": [(0.00, 0.0), (0.16, 0.02), (0.34, 0.02), (0.48, -0.06), (0.78, -0.04), (1.00, 0.0)],
        # Crouch (-0.18 m) -> leap apex (+0.42 m) -> cushioned landing (-0.15 m) -> upright (-0.025 m).
        "hips_z": [(0.00, -0.025), (0.16, -0.18), (0.30, 0.14), (0.46, 0.42), (0.58, 0.30), (0.78, -0.15), (1.00, -0.025)],
        "hips_rx": [(0.00, 3.0), (0.16, 10.0), (0.34, -4.0), (0.48, 8.0), (0.78, 8.0), (1.00, 3.0)],
        "spine_rx": [(0.00, 2.0), (0.16, 8.0), (0.34, -7.0), (0.48, 10.0), (0.78, 6.0), (1.00, 2.0)],
        "chest_rx": [(0.00, 2.0), (0.16, 7.0), (0.34, -8.0), (0.48, 10.0), (0.78, 5.0), (1.00, 2.0)],
        "neck_rx": [(0.00, -2.0), (0.16, -8.0), (0.34, -9.0), (0.48, 13.0), (0.78, -6.0), (1.00, -2.0)],
        "head_rx": [(0.00, -2.0), (0.16, -7.0), (0.34, -8.0), (0.48, 12.0), (0.78, -5.0), (1.00, -2.0)],
        # Arms drive down on crouch, thrust up on takeoff, snap wide-back on header contact.
        "ua_rx": [(0.00, -6.0), (0.16, 26.0), (0.34, -44.0), (0.48, 16.0), (0.78, -24.0), (1.00, -6.0)],
        "ua_ry_out": [(0.00, 6.0), (0.16, 10.0), (0.34, 24.0), (0.48, 28.0), (0.78, 14.0), (1.00, 6.0)],
        "la_rx": [(0.00, -24.0), (0.16, -34.0), (0.34, -46.0), (0.48, -52.0), (0.78, -36.0), (1.00, -24.0)],
        # Legs coil in crouch, split/tuck slightly mid-air, bend smoothly on landing.
        "l_hip_rx": [(0.00, -8.0), (0.16, -40.0), (0.34, -18.0), (0.48, -10.0), (0.78, -36.0), (1.00, -8.0)],
        "l_knee_rx": [(0.00, 14.0), (0.16, 68.0), (0.34, 38.0), (0.48, 42.0), (0.78, 60.0), (1.00, 14.0)],
        "r_hip_rx": [(0.00, -6.0), (0.16, -38.0), (0.34, 4.0), (0.48, 10.0), (0.78, -32.0), (1.00, -6.0)],
        "r_knee_rx": [(0.00, 12.0), (0.16, 64.0), (0.34, 24.0), (0.48, 36.0), (0.78, 56.0), (1.00, 12.0)],
    }

    for f in range(frame_start, frame_end + 1):
        scene.frame_set(f)
        t = f / float(frame_end)
        _reset_root(arm_obj)
        hrx = _eval_keys(curves["hips_rx"], t)
        srx = _eval_keys(curves["spine_rx"], t)
        crx = _eval_keys(curves["chest_rx"], t)
        torso_rx = hrx + srx + crx

        rot("Hips", rx=hrx)
        rot("Spine", rx=srx)
        rot("Chest", rx=crx)
        rot("Neck", rx=_eval_keys(curves["neck_rx"], t))
        rot("Head", rx=_eval_keys(curves["head_rx"], t))

        ua_rx = _eval_keys(curves["ua_rx"], t) - 0.45 * torso_rx
        ua_out = _eval_keys(curves["ua_ry_out"], t)
        la_rx = _eval_keys(curves["la_rx"], t)
        rot("Shoulder.L", rx=-2.0, ry=-2.0)
        rot("UpperArm.L", rx=ua_rx, ry=-ua_out, rz=4.0)
        rot("LowerArm.L", rx=la_rx, ry=4.0, rz=-4.0)
        rot("Hand.L", rx=-6.0 + 0.16 * _eval_keys(curves["ua_rx"], t))

        rot("Shoulder.R", rx=-2.0, ry=2.0)
        rot("UpperArm.R", rx=ua_rx, ry=ua_out, rz=-4.0)
        rot("LowerArm.R", rx=la_rx, ry=-4.0, rz=4.0)
        rot("Hand.R", rx=-6.0 + 0.16 * _eval_keys(curves["ua_rx"], t))

        lh = _eval_keys(curves["l_hip_rx"], t)
        lk = _eval_keys(curves["l_knee_rx"], t)
        air_factor = max(0.0, min(1.0, (_eval_keys(curves["hips_z"], t) - 0.05) / 0.30))
        rot("UpperLeg.L", rx=lh, ry=1.5, rz=3.0)
        rot("LowerLeg.L", rx=lk)
        rot("Foot.L", rx=-(hrx + lh + lk) * (1.0 - air_factor) + 22.0 * air_factor, rz=-3.0)
        rot("Toe.L", rx=8.0 * air_factor)

        rh = _eval_keys(curves["r_hip_rx"], t)
        rk = _eval_keys(curves["r_knee_rx"], t)
        rot("UpperLeg.R", rx=rh, ry=-1.5, rz=-3.0)
        rot("LowerLeg.R", rx=rk)
        rot("Foot.R", rx=-(hrx + rh + rk) * (1.0 - air_factor) + 26.0 * air_factor, rz=3.0)
        rot("Toe.R", rx=10.0 * air_factor)

        _align_boots_to_floor(arm_obj, boots_obj, Vector((0.0, _eval_keys(curves["hips_y"], t), _eval_keys(curves["hips_z"], t))), 0.004)
        keyframe_all_bones(arm_obj, f)

    smooth_action_curves(arm_obj, action, frame_start, frame_end, looping=False, strength=0.30, lock_frames=[lock_strike])
    _clamp_floor_after_smooth(arm_obj, boots_obj, frame_start, frame_end, floor_target_z=0.003)

    m = _audit_player_action(arm_obj, action_name, frame_start, frame_end, duration_s, boots_obj, min_boot_z_limit=0.002)
    assert m["hips_rise_m"] >= 0.45, f"HeaderJump hips rise too small: {m['hips_rise_m']:.3f}m"
    assert m["min_boot_z"] <= 0.03, f"HeaderJump should return to ground, min_boot_z={m['min_boot_z']:.3f}m"
    assert m["max_boot_z"] >= 0.30, f"HeaderJump boots didn't lift high enough: {m['max_boot_z']:.3f}m"

    blend_path = SCRIPT_DIR / "header_jump.blend"
    glb_path = ANIM_OUT_DIR / "header_jump.glb"
    save_anim_blend_and_export(arm_obj, action, blend_path, glb_path, interpolation="BEZIER")
    audit_reimported_glb(glb_path, action_name, duration_s)


def build_chest_trap() -> None:
    """0.40 s arched chest cushion (-16 deg pitch back) with symmetric outward balance arms."""
    action_name = "ChestTrap"
    duration_s = 0.40
    frame_start, frame_end = 0, 20  # 20 / 50 fps = 0.40 s
    lock_impact = round(0.42 * frame_end)  # frame 8

    arm_obj, action, boots_obj = prepare_armature_only_scene(
        action_name, frame_start, frame_end, fps=SCENE_FPS, keep_boots_for_audit=True
    )
    scene = bpy.context.scene
    prev_q: Dict[str, Quaternion] = {}

    def rot(name: str, rx: float = 0.0, ry: float = 0.0, rz: float = 0.0) -> None:
        prev_q[name] = set_bone_world_rot(arm_obj, name, rx, ry, rz, prev_q.get(name))

    curves: Dict[str, Sequence[Tuple[float, float]]] = {
        "hips_y": [(0.00, 0.0), (0.18, -0.02), (0.42, 0.05), (0.72, 0.03), (1.00, 0.0)],
        "hips_z": [(0.00, -0.035), (0.18, -0.05), (0.42, -0.065), (0.72, -0.05), (1.00, -0.035)],
        # Total chord pitch at t=0.42: ~-16 deg arched chest cushion!
        "hips_rx": [(0.00, 2.0), (0.18, 2.0), (0.42, -8.0), (0.72, -3.0), (1.00, 2.0)],
        "spine_rx": [(0.00, 1.5), (0.18, 1.0), (0.42, -8.0), (0.72, -3.0), (1.00, 1.5)],
        "chest_rx": [(0.00, 1.5), (0.18, 0.0), (0.42, -8.0), (0.72, -3.0), (1.00, 1.5)],
        # Keep chin tucked slightly down watching ball drop off chest.
        "neck_rx": [(0.00, -2.0), (0.18, -4.0), (0.42, 6.0), (0.72, 4.0), (1.00, -2.0)],
        "head_rx": [(0.00, -2.0), (0.18, -3.0), (0.42, 8.0), (0.72, 5.0), (1.00, -2.0)],
        # Symmetric outward balance wings: in Blender +Y-back RHR, UpperArm.L ry < 0, UpperArm.R ry > 0!
        "ua_rx": [(0.00, -6.0), (0.18, -10.0), (0.42, -16.0), (0.72, -12.0), (1.00, -6.0)],
        "ua_ry_out_mag": [(0.00, 8.0), (0.18, 22.0), (0.42, 44.0), (0.72, 24.0), (1.00, 8.0)],
        "la_rx": [(0.00, -28.0), (0.18, -36.0), (0.42, -46.0), (0.72, -36.0), (1.00, -28.0)],
        # Balanced wide knees cushioning the downward weight transfer.
        "l_hip_rx": [(0.00, -10.0), (0.18, -14.0), (0.42, -20.0), (0.72, -15.0), (1.00, -10.0)],
        "l_knee_rx": [(0.00, 18.0), (0.18, 24.0), (0.42, 34.0), (0.72, 26.0), (1.00, 18.0)],
        "r_hip_rx": [(0.00, -8.0), (0.18, -12.0), (0.42, -18.0), (0.72, -13.0), (1.00, -8.0)],
        "r_knee_rx": [(0.00, 16.0), (0.18, 22.0), (0.42, 32.0), (0.72, 24.0), (1.00, 16.0)],
    }

    for f in range(frame_start, frame_end + 1):
        scene.frame_set(f)
        t = f / float(frame_end)
        _reset_root(arm_obj)
        hrx = _eval_keys(curves["hips_rx"], t)
        srx = _eval_keys(curves["spine_rx"], t)
        crx = _eval_keys(curves["chest_rx"], t)
        torso_rx = hrx + srx + crx

        rot("Hips", rx=hrx)
        rot("Spine", rx=srx)
        rot("Chest", rx=crx)
        rot("Neck", rx=_eval_keys(curves["neck_rx"], t))
        rot("Head", rx=_eval_keys(curves["head_rx"], t))

        ua_rx = _eval_keys(curves["ua_rx"], t) - 0.50 * torso_rx
        ua_out = _eval_keys(curves["ua_ry_out_mag"], t)
        la_rx = _eval_keys(curves["la_rx"], t)

        # TRUE outward RHR flare: .L uses ry < 0 (+X outward), .R uses ry > 0 (-X outward)!
        rot("Shoulder.L", rx=-2.0, ry=-3.0)
        rot("UpperArm.L", rx=ua_rx, ry=-ua_out, rz=6.0)
        rot("LowerArm.L", rx=la_rx, ry=6.0, rz=-10.0)
        rot("Hand.L", rx=-8.0 - 0.12 * ua_out)

        rot("Shoulder.R", rx=-2.0, ry=3.0)
        rot("UpperArm.R", rx=ua_rx, ry=ua_out, rz=-6.0)
        rot("LowerArm.R", rx=la_rx, ry=-6.0, rz=10.0)
        rot("Hand.R", rx=-8.0 - 0.12 * ua_out)

        lh = _eval_keys(curves["l_hip_rx"], t)
        lk = _eval_keys(curves["l_knee_rx"], t)
        rot("UpperLeg.L", rx=lh, ry=-2.0, rz=4.0)
        rot("LowerLeg.L", rx=lk)
        rot("Foot.L", rx=-(hrx + lh + lk), rz=-4.0)
        rot("Toe.L")

        rh = _eval_keys(curves["r_hip_rx"], t)
        rk = _eval_keys(curves["r_knee_rx"], t)
        rot("UpperLeg.R", rx=rh, ry=2.0, rz=-4.0)
        rot("LowerLeg.R", rx=rk)
        rot("Foot.R", rx=-(hrx + rh + rk), rz=4.0)
        rot("Toe.R")

        _align_boots_to_floor(arm_obj, boots_obj, Vector((0.0, _eval_keys(curves["hips_y"], t), _eval_keys(curves["hips_z"], t))), 0.004)
        keyframe_all_bones(arm_obj, f)

    smooth_action_curves(arm_obj, action, frame_start, frame_end, looping=False, strength=0.30, lock_frames=[lock_impact])
    _clamp_floor_after_smooth(arm_obj, boots_obj, frame_start, frame_end, floor_target_z=0.003)

    # Extra symmetry check on impact frame: arms must spread outward symmetrically beyond rest width!
    scene.frame_set(lock_impact)
    bpy.context.view_layer.update()
    hl_x = arm_obj.pose.bones["Hand.L"].head.x
    hr_x = arm_obj.pose.bones["Hand.R"].head.x
    assert hl_x > 0.48 and hr_x < -0.48, f"ChestTrap balance arms not spread outward! Hand.L.x={hl_x:.3f}, Hand.R.x={hr_x:.3f}"
    assert abs(abs(hl_x) - abs(hr_x)) <= 0.02, f"ChestTrap arms asymmetric: L={hl_x:.3f}, R={hr_x:.3f}"

    m = _audit_player_action(arm_obj, action_name, frame_start, frame_end, duration_s, boots_obj, min_boot_z_limit=0.002)
    assert m["min_torso_pitch_deg"] <= -13.0, f"ChestTrap cushion pitch back too small: {m['min_torso_pitch_deg']:.1f}deg"

    blend_path = SCRIPT_DIR / "chest_trap.blend"
    glb_path = ANIM_OUT_DIR / "chest_trap.glb"
    save_anim_blend_and_export(arm_obj, action, blend_path, glb_path, interpolation="BEZIER")
    audit_reimported_glb(glb_path, action_name, duration_s)


def build_curl_strike() -> None:
    """0.44 s opened-hip inside-foot finesse whip strike (~50 deg Foot.R yaw, lock t=0.14)."""
    action_name = "CurlStrike"
    duration_s = 0.44
    frame_start, frame_end = 0, 22  # 22 / 50 fps = 0.44 s
    lock_strike = round(0.14 * frame_end)  # frame 3

    arm_obj, action, boots_obj = prepare_armature_only_scene(
        action_name, frame_start, frame_end, fps=SCENE_FPS, keep_boots_for_audit=True
    )
    scene = bpy.context.scene
    prev_q: Dict[str, Quaternion] = {}

    def rot(name: str, rx: float = 0.0, ry: float = 0.0, rz: float = 0.0) -> None:
        prev_q[name] = set_bone_world_rot(arm_obj, name, rx, ry, rz, prev_q.get(name))

    curves: Dict[str, Sequence[Tuple[float, float]]] = {
        "hips_x": [(0.00, 0.02), (0.14, 0.03), (0.45, -0.02), (0.76, -0.008), (1.00, 0.0)],
        "hips_y": [(0.00, 0.02), (0.14, -0.02), (0.45, -0.05), (0.76, -0.018), (1.00, 0.0)],
        "hips_z": [(0.00, -0.04), (0.14, -0.055), (0.45, -0.045), (0.76, -0.032), (1.00, -0.025)],
        # Angled torso lean away from kicking leg (.L side +X -> positive ry roll).
        "hips_rx": [(0.00, 4.0), (0.14, 6.0), (0.45, 5.0), (0.76, 3.6), (1.00, 3.0)],
        "hips_ry": [(0.00, 6.0), (0.14, 10.0), (0.45, 8.0), (0.76, 2.5), (1.00, 0.0)],
        "hips_rz": [(0.00, -10.0), (0.14, -12.0), (0.45, 22.0), (0.76, 6.0), (1.00, 0.0)],
        "spine_rx": [(0.00, 3.0), (0.14, 4.0), (0.45, 4.0), (0.76, 2.6), (1.00, 2.0)],
        "spine_ry": [(0.00, 4.0), (0.14, 8.0), (0.45, 5.0), (0.76, 1.5), (1.00, 0.0)],
        "spine_rz": [(0.00, 6.0), (0.14, 8.0), (0.45, -14.0), (0.76, -3.5), (1.00, 0.0)],
        "chest_rx": [(0.00, 3.0), (0.14, 4.0), (0.45, 3.0), (0.76, 2.4), (1.00, 2.0)],
        "chest_ry": [(0.00, 4.0), (0.14, 6.0), (0.45, 4.0), (0.76, 1.2), (1.00, 0.0)],
        "chest_rz": [(0.00, 6.0), (0.14, 10.0), (0.45, -16.0), (0.76, -4.0), (1.00, 0.0)],
        # Relaxed counterbalance arms with bent, slightly tucked elbows settling smoothly to neutral.
        "ua_l_rx": [(0.00, -8.0), (0.14, -14.0), (0.45, 10.0), (0.76, 0.0), (1.00, -6.0)],
        "ua_l_ry": [(0.00, -10.0), (0.14, -18.0), (0.45, -14.0), (0.76, -8.0), (1.00, -6.0)],
        "la_l_rx": [(0.00, -40.0), (0.14, -56.0), (0.45, -50.0), (0.76, -34.0), (1.00, -24.0)],
        "ua_r_rx": [(0.00, 10.0), (0.14, 12.0), (0.45, -22.0), (0.76, -10.0), (1.00, -6.0)],
        "ua_r_ry": [(0.00, 10.0), (0.14, 12.0), (0.45, 8.0), (0.76, 7.0), (1.00, 6.0)],
        "la_r_rx": [(0.00, -38.0), (0.14, -52.0), (0.45, -58.0), (0.76, -36.0), (1.00, -24.0)],
        # Plant leg (.L) anchored firmly with subtle knee cushion.
        "l_hip_rx": [(0.00, -14.0), (0.14, -18.0), (0.45, -16.0), (0.76, -11.0), (1.00, -8.0)],
        "l_knee_rx": [(0.00, 24.0), (0.14, 30.0), (0.45, 26.0), (0.76, 18.0), (1.00, 14.0)],
        # Kicking leg (.R): opened hip & ~50 deg outward foot yaw at contact (t=0.14), cross-body sweep!
        "r_hip_rx": [(0.00, 12.0), (0.14, -30.0), (0.45, -62.0), (0.76, -24.0), (1.00, -6.0)],
        "r_hip_ry": [(0.00, 4.0), (0.14, 8.0), (0.45, -14.0), (0.76, -4.0), (1.00, 0.0)],
        "r_hip_rz": [(0.00, -16.0), (0.14, -22.0), (0.45, 20.0), (0.76, 5.0), (1.00, 0.0)],
        "r_knee_rx": [(0.00, 42.0), (0.14, 24.0), (0.45, 20.0), (0.76, 26.0), (1.00, 12.0)],
        "r_foot_rx": [(0.00, 14.0), (0.14, 12.0), (0.45, 18.0), (0.76, 5.0), (1.00, 0.0)],
        # World-space Foot.R yaw combines hips_rz + r_hip_rz + r_foot_rz -> opens ~50 deg (-X right)!
        "r_foot_rz": [(0.00, -10.0), (0.14, -16.0), (0.45, -10.0), (0.76, -3.0), (1.00, 0.0)],
    }

    for f in range(frame_start, frame_end + 1):
        scene.frame_set(f)
        t = f / float(frame_end)
        _reset_root(arm_obj)
        hrx = _eval_keys(curves["hips_rx"], t)
        hry = _eval_keys(curves["hips_ry"], t)
        hrz = _eval_keys(curves["hips_rz"], t)
        rot("Hips", rx=hrx, ry=hry, rz=hrz)
        rot("Spine", rx=_eval_keys(curves["spine_rx"], t), ry=_eval_keys(curves["spine_ry"], t), rz=_eval_keys(curves["spine_rz"], t))
        rot("Chest", rx=_eval_keys(curves["chest_rx"], t), ry=_eval_keys(curves["chest_ry"], t), rz=_eval_keys(curves["chest_rz"], t))
        rot("Neck", rx=-4.0, ry=-0.4 * hry, rz=-0.4 * hrz)
        rot("Head", rx=-4.0, ry=-0.4 * hry, rz=-0.3 * hrz)

        rot("Shoulder.L", rx=-2.0, ry=-3.0)
        rot("UpperArm.L", rx=_eval_keys(curves["ua_l_rx"], t), ry=_eval_keys(curves["ua_l_ry"], t), rz=6.0)
        rot("LowerArm.L", rx=_eval_keys(curves["la_l_rx"], t), ry=4.0, rz=-6.0)
        rot("Hand.L", rx=-6.0 + 0.16 * _eval_keys(curves["ua_l_rx"], t))

        rot("Shoulder.R", rx=-2.0, ry=3.0)
        rot("UpperArm.R", rx=_eval_keys(curves["ua_r_rx"], t), ry=_eval_keys(curves["ua_r_ry"], t), rz=-6.0)
        rot("LowerArm.R", rx=_eval_keys(curves["la_r_rx"], t), ry=-4.0, rz=6.0)
        rot("Hand.R", rx=-6.0 + 0.16 * _eval_keys(curves["ua_r_rx"], t))

        lh = _eval_keys(curves["l_hip_rx"], t)
        lk = _eval_keys(curves["l_knee_rx"], t)
        rot("UpperLeg.L", rx=lh, ry=-0.6 * hry, rz=-0.6 * hrz)
        rot("LowerLeg.L", rx=lk)
        rot("Foot.L", rx=-(hrx + lh + lk), ry=-0.4 * hry, rz=-0.4 * hrz)
        rot("Toe.L")

        rot("UpperLeg.R", rx=_eval_keys(curves["r_hip_rx"], t), ry=_eval_keys(curves["r_hip_ry"], t), rz=_eval_keys(curves["r_hip_rz"], t))
        rot("LowerLeg.R", rx=_eval_keys(curves["r_knee_rx"], t))
        rot("Foot.R", rx=_eval_keys(curves["r_foot_rx"], t), ry=0.0, rz=_eval_keys(curves["r_foot_rz"], t))
        rot("Toe.R")

        _align_boots_to_floor(arm_obj, boots_obj, Vector((_eval_keys(curves["hips_x"], t), _eval_keys(curves["hips_y"], t), _eval_keys(curves["hips_z"], t))), 0.004)
        keyframe_all_bones(arm_obj, f)

    smooth_action_curves(arm_obj, action, frame_start, frame_end, looping=False, strength=0.30, lock_frames=[lock_strike])
    _clamp_floor_after_smooth(arm_obj, boots_obj, frame_start, frame_end, floor_target_z=0.003)

    m = _audit_player_action(arm_obj, action_name, frame_start, frame_end, duration_s, boots_obj, min_boot_z_limit=0.002)
    assert m["max_r_foot_yaw_out_deg"] >= 42.0, (
        f"CurlStrike Foot.R outward yaw too small: {m['max_r_foot_yaw_out_deg']:.1f}deg (expected ~50 deg)"
    )

    blend_path = SCRIPT_DIR / "curl_strike.blend"
    glb_path = ANIM_OUT_DIR / "curl_strike.glb"
    save_anim_blend_and_export(arm_obj, action, blend_path, glb_path, interpolation="BEZIER")
    audit_reimported_glb(glb_path, action_name, duration_s)


def build_backheel_pass() -> None:
    """0.38 s planted-support-leg backward heel flick (+Y kick, forward torso counterbalance, lock t=0.22)."""
    action_name = "BackheelPass"
    duration_s = 0.38
    frame_start, frame_end = 0, 19  # 19 / 50 fps = 0.38 s
    lock_strike = round(0.22 * frame_end)  # frame 4

    arm_obj, action, boots_obj = prepare_armature_only_scene(
        action_name, frame_start, frame_end, fps=SCENE_FPS, keep_boots_for_audit=True
    )
    scene = bpy.context.scene
    prev_q: Dict[str, Quaternion] = {}

    def rot(name: str, rx: float = 0.0, ry: float = 0.0, rz: float = 0.0) -> None:
        prev_q[name] = set_bone_world_rot(arm_obj, name, rx, ry, rz, prev_q.get(name))

    curves: Dict[str, Sequence[Tuple[float, float]]] = {
        "hips_y": [(0.00, 0.0), (0.10, -0.02), (0.22, -0.04), (0.42, -0.02), (0.68, -0.005), (1.00, 0.0)],
        "hips_z": [(0.00, -0.03), (0.10, -0.05), (0.22, -0.06), (0.42, -0.045), (0.68, -0.033), (1.00, -0.03)],
        # Forward torso lean (~+23 deg chord) counterbalancing the backward heel flick.
        "hips_rx": [(0.00, 3.0), (0.10, 8.0), (0.22, 12.0), (0.42, 8.0), (0.68, 4.0), (1.00, 3.0)],
        "spine_rx": [(0.00, 2.0), (0.10, 7.0), (0.22, 11.0), (0.42, 7.5), (0.68, 3.0), (1.00, 2.0)],
        "chest_rx": [(0.00, 2.0), (0.10, 6.5), (0.22, 10.0), (0.42, 7.0), (0.68, 3.0), (1.00, 2.0)],
        "neck_rx": [(0.00, -2.0), (0.22, -9.0), (0.42, -6.0), (0.68, -3.0), (1.00, -2.0)],
        "head_rx": [(0.00, -2.0), (0.22, -8.0), (0.42, -5.0), (0.68, -3.0), (1.00, -2.0)],
        # Arms spread & drive forward/opposite for crisp balance.
        "ua_l_rx": [(0.00, -6.0), (0.22, 18.0), (0.42, 8.0), (0.68, -4.0), (1.00, -6.0)],
        "ua_l_ry": [(0.00, -6.0), (0.22, -20.0), (0.42, -12.0), (0.68, -7.0), (1.00, -6.0)],
        "la_l_rx": [(0.00, -26.0), (0.22, -44.0), (0.42, -32.0), (0.68, -27.0), (1.00, -26.0)],
        "ua_r_rx": [(0.00, -6.0), (0.22, -32.0), (0.42, -16.0), (0.68, -8.0), (1.00, -6.0)],
        "ua_r_ry": [(0.00, 6.0), (0.22, 18.0), (0.42, 10.0), (0.68, 7.0), (1.00, 6.0)],
        "la_r_rx": [(0.00, -26.0), (0.22, -38.0), (0.42, -30.0), (0.68, -27.0), (1.00, -26.0)],
        # Support leg (.L) solidly planted with knee bend.
        "l_hip_rx": [(0.00, -10.0), (0.22, -22.0), (0.42, -15.0), (0.68, -11.0), (1.00, -10.0)],
        "l_knee_rx": [(0.00, 18.0), (0.22, 34.0), (0.42, 24.0), (0.68, 19.0), (1.00, 18.0)],
        # Flick leg (.R): brief forward load (-24 deg) -> sharp backward heel kick -> crisp snap-back after t=0.45.
        "r_hip_rx": [(0.00, -8.0), (0.10, -24.0), (0.22, 34.0), (0.36, 30.0), (0.50, 6.0), (0.68, -4.0), (1.00, -6.0)],
        "r_knee_rx": [(0.00, 14.0), (0.10, 22.0), (0.22, 50.0), (0.36, 46.0), (0.50, 22.0), (0.68, 15.0), (1.00, 14.0)],
        "r_foot_rx": [(0.00, 0.0), (0.10, -10.0), (0.22, 18.0), (0.36, 12.0), (0.50, 2.0), (0.68, 0.0), (1.00, 0.0)],
    }

    for f in range(frame_start, frame_end + 1):
        scene.frame_set(f)
        t = f / float(frame_end)
        _reset_root(arm_obj)
        hrx = _eval_keys(curves["hips_rx"], t)
        srx = _eval_keys(curves["spine_rx"], t)
        crx = _eval_keys(curves["chest_rx"], t)
        torso_rx = hrx + srx + crx

        rot("Hips", rx=hrx)
        rot("Spine", rx=srx)
        rot("Chest", rx=crx)
        rot("Neck", rx=_eval_keys(curves["neck_rx"], t))
        rot("Head", rx=_eval_keys(curves["head_rx"], t))

        rot("Shoulder.L", rx=-2.0, ry=-2.0)
        rot("UpperArm.L", rx=_eval_keys(curves["ua_l_rx"], t) - 0.50 * torso_rx, ry=_eval_keys(curves["ua_l_ry"], t), rz=4.0)
        rot("LowerArm.L", rx=_eval_keys(curves["la_l_rx"], t), ry=4.0, rz=-4.0)
        rot("Hand.L", rx=-6.0 + 0.18 * _eval_keys(curves["ua_l_rx"], t))

        rot("Shoulder.R", rx=-2.0, ry=2.0)
        rot("UpperArm.R", rx=_eval_keys(curves["ua_r_rx"], t) - 0.50 * torso_rx, ry=_eval_keys(curves["ua_r_ry"], t), rz=-4.0)
        rot("LowerArm.R", rx=_eval_keys(curves["la_r_rx"], t), ry=-4.0, rz=4.0)
        rot("Hand.R", rx=-6.0 + 0.18 * _eval_keys(curves["ua_r_rx"], t))

        lh = _eval_keys(curves["l_hip_rx"], t)
        lk = _eval_keys(curves["l_knee_rx"], t)
        rot("UpperLeg.L", rx=lh, ry=1.5, rz=2.5)
        rot("LowerLeg.L", rx=lk)
        rot("Foot.L", rx=-(hrx + lh + lk), rz=-2.5)
        rot("Toe.L")

        rot("UpperLeg.R", rx=_eval_keys(curves["r_hip_rx"], t), ry=-2.0, rz=-3.0)
        rot("LowerLeg.R", rx=_eval_keys(curves["r_knee_rx"], t))
        rot("Foot.R", rx=_eval_keys(curves["r_foot_rx"], t), rz=3.0)
        rot("Toe.R")

        _align_boots_to_floor(arm_obj, boots_obj, Vector((0.0, _eval_keys(curves["hips_y"], t), _eval_keys(curves["hips_z"], t))), 0.004)
        keyframe_all_bones(arm_obj, f)

    smooth_action_curves(arm_obj, action, frame_start, frame_end, looping=False, strength=0.30, lock_frames=[lock_strike])
    _clamp_floor_after_smooth(arm_obj, boots_obj, frame_start, frame_end, floor_target_z=0.003)

    m = _audit_player_action(arm_obj, action_name, frame_start, frame_end, duration_s, boots_obj, min_boot_z_limit=0.002)
    assert m["max_r_foot_y"] >= 0.42, f"BackheelPass Foot.R did not flick backward (+Y): maxY={m['max_r_foot_y']:.3f}m"
    assert m["max_torso_pitch_deg"] >= 20.0, f"BackheelPass torso counterbalance lean too small: {m['max_torso_pitch_deg']:.1f}deg"

    blend_path = SCRIPT_DIR / "backheel_pass.blend"
    glb_path = ANIM_OUT_DIR / "backheel_pass.glb"
    save_anim_blend_and_export(arm_obj, action, blend_path, glb_path, interpolation="BEZIER")
    audit_reimported_glb(glb_path, action_name, duration_s)


def main() -> None:
    build_header_stand()
    build_header_jump()
    build_chest_trap()
    build_curl_strike()
    build_backheel_pass()
    print("AERIAL/STRIKES COMPLETE: 5 animation-only .glb clips exported and verified.")


if __name__ == "__main__":
    main()
