"""Author and export separate TurnKick, SideVolley, and PivotTurn animations (Phase V7).

Idempotent headless Blender 5.3 CLI script:
    "C:\\Program Files\\Blender Foundation\\Blender 5.3\\blender.exe" --background --python assets_src/blender/animations/build_anim_turn_strikes.py

Outputs:
    assets_src/blender/animations/turn_kick.blend   (Action: TurnKick,   0.44 s, 0 meshes, 22 bones)
    assets_src/blender/animations/side_volley.blend (Action: SideVolley, 0.46 s, 0 meshes, 22 bones)
    assets_src/blender/animations/pivot_turn.blend  (Action: PivotTurn,  0.34 s, 0 meshes, 22 bones)
    assets/characters/player/animations/turn_kick.glb
    assets/characters/player/animations/side_volley.glb
    assets/characters/player/animations/pivot_turn.glb

Never modifies assets_src/blender/player_modular.blend or assets/characters/player/player_rig.glb.
"""

from __future__ import annotations

import math
import sys
from pathlib import Path
from typing import Dict, List, Sequence, Tuple

import bpy
from mathutils import Quaternion, Vector

SCRIPT_DIR = Path(__file__).resolve().parent
if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))

from export_anim_glb import (  # noqa: E402
    ANIM_OUT_DIR,
    EXPECTED_BONES,
    SCENE_FPS,
    align_stance_feet_to_floor,
    audit_reimported_glb,
    compute_boot_min_z,
    keyframe_all_bones,
    prepare_armature_only_scene,
    save_anim_blend_and_export,
    set_bone_world_rot,
)


def _reset_root(arm_obj: bpy.types.Object) -> None:
    pb = arm_obj.pose.bones["Root"]
    pb.rotation_mode = "QUATERNION"
    pb.location = Vector((0.0, 0.0, 0.0))
    pb.rotation_quaternion = Quaternion((1.0, 0.0, 0.0, 0.0))


def _lerp(a: float, b: float, t: float) -> float:
    return a + (b - a) * t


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
            return _lerp(v0, v1, _smoothstep(local))
    return keys[-1][1]


def _quat_p2p_deg(qs: Sequence[Quaternion]) -> float:
    max_sep = 0.0
    for i in range(len(qs)):
        qi = qs[i]
        for j in range(i + 1, len(qs)):
            dq = abs(qi.dot(qs[j]))
            max_sep = max(max_sep, 2.0 * math.acos(min(1.0, dq)))
    return math.degrees(max_sep)


def _hips_yaw_deg(arm_obj: bpy.types.Object) -> float:
    # Measure pelvis yaw in XY plane from Hips lateral axis (Foot/UpperLeg anchors or bone X axis).
    # In rest pose Hips +X points left (+X); +Z yaw rotates -Y toward +X.
    # More robustly, compare UpperLeg.L.head - UpperLeg.R.head vector in XY.
    l_head = arm_obj.pose.bones["UpperLeg.L"].head
    r_head = arm_obj.pose.bones["UpperLeg.R"].head
    lat = Vector((l_head.x - r_head.x, l_head.y - r_head.y, 0.0))
    return math.degrees(math.atan2(lat.y, lat.x))


def _audit_clip(
    arm_obj: bpy.types.Object,
    action_name: str,
    frame_start: int,
    frame_end: int,
    expected_duration_s: float,
    boots_obj=None,
) -> Dict[str, float]:
    scene = bpy.context.scene
    fps = scene.render.fps / scene.render.fps_base
    duration_s = (frame_end - frame_start) / fps
    assert abs(duration_s - expected_duration_s) <= 0.01, (
        f"{action_name}: duration {duration_s:.4f}s != {expected_duration_s:.4f}s"
    )
    assert len(arm_obj.data.bones) == 22
    assert {b.name for b in arm_obj.data.bones} == set(EXPECTED_BONES)

    max_root_pos_err = 0.0
    max_root_rot_err = 0.0
    min_boot_z = 999.0
    min_knee_flex = 999.0
    min_hips_z = 999.0
    max_hips_z = -999.0
    min_hips_yaw = 999.0
    max_hips_yaw = -999.0
    peak_foot_r_z = 0.0
    strike_foot_r_y = 0.0
    follow_foot_r_z = 0.0
    max_ua_r_dz = -999.0
    max_ua_l_dz = -999.0
    hand_quats: Dict[str, List[Quaternion]] = {"L": [], "R": []}
    strike_frame = frame_start + int(round((frame_end - frame_start) * 0.08))
    follow_frame = frame_start + int(round((frame_end - frame_start) * 0.30))

    for f in range(frame_start, frame_end + 1):
        scene.frame_set(f)
        bpy.context.view_layer.update()

        root_pb = arm_obj.pose.bones["Root"]
        max_root_pos_err = max(max_root_pos_err, root_pb.location.length)
        max_root_rot_err = max(max_root_rot_err, root_pb.rotation_quaternion.angle)
        min_boot_z = min(min_boot_z, compute_boot_min_z(arm_obj, boots_obj))

        hips_pb = arm_obj.pose.bones["Hips"]
        min_hips_z = min(min_hips_z, hips_pb.head.z)
        max_hips_z = max(max_hips_z, hips_pb.head.z)

        hyaw = _hips_yaw_deg(arm_obj)
        min_hips_yaw = min(min_hips_yaw, hyaw)
        max_hips_yaw = max(max_hips_yaw, hyaw)

        fr = arm_obj.pose.bones["Foot.R"]
        peak_foot_r_z = max(peak_foot_r_z, fr.head.z)
        if f == strike_frame:
            strike_foot_r_y = fr.head.y
        if f == follow_frame:
            follow_foot_r_z = fr.head.z
        ua_l_pb = arm_obj.pose.bones["UpperArm.L"]
        ua_r_pb = arm_obj.pose.bones["UpperArm.R"]
        max_ua_l_dz = max(max_ua_l_dz, ua_l_pb.tail.z - ua_l_pb.head.z)
        max_ua_r_dz = max(max_ua_r_dz, ua_r_pb.tail.z - ua_r_pb.head.z)

        for side in ("L", "R"):
            ul = arm_obj.pose.bones[f"UpperLeg.{side}"]
            ll = arm_obj.pose.bones[f"LowerLeg.{side}"]
            thigh_dir = (ul.tail - ul.head).normalized()
            shin_dir = (ll.tail - ll.head).normalized()
            knee_flex_signed = -(shin_dir.y * thigh_dir.z - shin_dir.z * thigh_dir.y)
            min_knee_flex = min(min_knee_flex, knee_flex_signed)
            hand_quats[side].append(arm_obj.pose.bones[f"Hand.{side}"].rotation_quaternion.copy())

    hips_drop = max_hips_z - min_hips_z
    hips_yaw_sweep = max_hips_yaw - min_hips_yaw
    hand_l_p2p = _quat_p2p_deg(hand_quats["L"])
    hand_r_p2p = _quat_p2p_deg(hand_quats["R"])

    assert max_root_pos_err <= 1e-5, f"{action_name}: Root moved {max_root_pos_err:.6f} m"
    assert max_root_rot_err <= 1e-5, f"{action_name}: Root rotated {max_root_rot_err:.6f} rad"
    assert min_boot_z >= -0.015, f"{action_name}: boot sole clipped below -0.015 m ({min_boot_z:.4f})"
    assert min_knee_flex >= -0.02, f"{action_name}: knee hyperextended ({min_knee_flex:.4f})"

    if action_name == "TurnKick":
        assert hips_yaw_sweep >= 45.0, f"TurnKick: hipsYawSweep {hips_yaw_sweep:.1f}deg < 45.0deg"
        assert hand_l_p2p > 8.0 and hand_r_p2p > 8.0, (
            f"TurnKick: hand P2P too low (L={hand_l_p2p:.1f}, R={hand_r_p2p:.1f}; need > 8.0)"
        )
    elif action_name == "SideVolley":
        assert peak_foot_r_z >= 0.42, f"SideVolley: peakFootRZ {peak_foot_r_z:.3f}m < 0.42m"
        assert max_ua_r_dz <= 0.02 and max_ua_l_dz <= 0.02, (
            f"SideVolley: upper arm spiked above shoulder level (L_dz={max_ua_l_dz:.3f}m, R_dz={max_ua_r_dz:.3f}m)"
        )
        assert hand_l_p2p > 8.0 and hand_r_p2p > 8.0, (
            f"SideVolley: hand P2P too low (L={hand_l_p2p:.1f}, R={hand_r_p2p:.1f}; need > 8.0)"
        )
    elif action_name == "PivotTurn":
        assert hips_drop >= 0.07, f"PivotTurn: hipsDrop {hips_drop:.3f}m < 0.07m"
        assert hips_yaw_sweep >= 36.0, f"PivotTurn: hipsYawSweep {hips_yaw_sweep:.1f}deg < 36.0deg"
        assert hand_l_p2p > 6.0 and hand_r_p2p > 6.0, (
            f"PivotTurn: hand P2P too low (L={hand_l_p2p:.1f}, R={hand_r_p2p:.1f}; need > 6.0)"
        )

    print(
        f"[AUDIT PASS] {action_name:<12} dur={duration_s:.2f}s | bootMinZ={min_boot_z:.4f}m | "
        f"minKneeFlex={min_knee_flex:.3f} | hipsDrop={hips_drop:.3f}m | "
        f"hipsYawSweep={hips_yaw_sweep:.1f}deg [{min_hips_yaw:.1f},{max_hips_yaw:.1f}] | "
        f"peakFootRZ={peak_foot_r_z:.3f}m | strikeY={strike_foot_r_y:.3f}m | followZ={follow_foot_r_z:.3f}m | "
        f"maxUaDZ=({max_ua_l_dz:.3f},{max_ua_r_dz:.3f})m | handP2P=({hand_l_p2p:.1f},{hand_r_p2p:.1f})deg"
    )
    return {
        "duration_s": duration_s,
        "min_boot_z": min_boot_z,
        "min_knee_flex": min_knee_flex,
        "hips_drop_m": hips_drop,
        "hips_yaw_sweep_deg": hips_yaw_sweep,
        "peak_foot_r_z_m": peak_foot_r_z,
        "hand_l_p2p_deg": hand_l_p2p,
        "hand_r_p2p_deg": hand_r_p2p,
    }


def _bake_and_export(
    action_name: str,
    file_stem: str,
    frame_end: int,
    duration_s: float,
    curves: Dict[str, Sequence[Tuple[float, float]]],
    hips_xy: Tuple[float, float] = (0.0, 0.0),
    floor_target_z: float = 0.002,
    arm_spread_sign_override: bool = False,
) -> Dict[str, float]:
    frame_start = 0
    arm_obj, action, boots_obj = prepare_armature_only_scene(
        action_name=action_name,
        frame_start=frame_start,
        frame_end=frame_end,
        fps=SCENE_FPS,
        keep_boots_for_audit=True,
    )
    scene = bpy.context.scene
    prev_q: Dict[str, Quaternion] = {}

    def rot(name: str, rx: float = 0.0, ry: float = 0.0, rz: float = 0.0) -> None:
        prev_q[name] = set_bone_world_rot(arm_obj, name, rx, ry, rz, prev_q.get(name))

    def ev(key: str, t: float, default: float = 0.0) -> float:
        if key not in curves:
            return default
        return _eval_keys(curves[key], t)

    for f in range(frame_start, frame_end + 1):
        scene.frame_set(f)
        t = (f - frame_start) / float(frame_end - frame_start)
        _reset_root(arm_obj)

        hrx = ev("hips_rx", t)
        hroll = ev("hips_roll", t)
        hyaw = ev("hips_yaw", t)
        hz = ev("hips_z", t)
        srx = ev("spine_rx", t)
        sry = ev("spine_ry", t)
        srz = ev("spine_rz", t)
        crx = ev("chest_rx", t)
        cry = ev("chest_ry", t)
        crz = ev("chest_rz", t)

        torso_lean_rx = hrx + srx + crx
        arm_comp = -0.85 * torso_lean_rx
        sh_rz = 0.30 * crz
        t_hand = max(0.0, t - 0.06)

        rot("Hips", rx=hrx, ry=hroll, rz=hyaw)
        rot("Spine", rx=srx, ry=sry, rz=srz)
        rot("Chest", rx=crx, ry=cry, rz=crz)
        rot("Neck", rx=ev("neck_rx", t), ry=-0.35 * (sry + cry), rz=-0.35 * crz)
        rot("Head", rx=ev("head_rx", t), ry=-0.25 * (sry + cry), rz=-0.25 * crz)

        ua_l_dyn = ev("ua_l_rx", t_hand)
        ua_r_dyn = ev("ua_r_rx", t_hand)
        ua_l_ry_dyn = ev("ua_l_ry", t_hand)
        ua_r_ry_dyn = ev("ua_r_ry", t_hand)

        rot("Shoulder.L", rx=ev("sh_l_rx", t), ry=ev("sh_l_ry", t, 2.5), rz=sh_rz)
        rot("UpperArm.L", rx=arm_comp + ev("ua_l_rx", t), ry=ev("ua_l_ry", t), rz=ev("ua_l_rz", t, 5.0))
        rot("LowerArm.L", rx=ev("la_l_rx", t), ry=ev("la_l_ry", t, 4.0), rz=ev("la_l_rz", t, -6.0))
        rot(
            "Hand.L",
            rx=-4.0 + 0.34 * ua_l_dyn,
            ry=0.18 * ua_l_ry_dyn if arm_spread_sign_override else 0.0,
            rz=-3.0 + 0.16 * ua_l_dyn,
        )

        rot("Shoulder.R", rx=ev("sh_r_rx", t), ry=ev("sh_r_ry", t, -2.5), rz=sh_rz)
        rot("UpperArm.R", rx=arm_comp + ev("ua_r_rx", t), ry=ev("ua_r_ry", t), rz=ev("ua_r_rz", t, -5.0))
        rot("LowerArm.R", rx=ev("la_r_rx", t), ry=ev("la_r_ry", t, -4.0), rz=ev("la_r_rz", t, 6.0))
        rot(
            "Hand.R",
            rx=-4.0 + 0.34 * ua_r_dyn,
            ry=0.18 * ua_r_ry_dyn if arm_spread_sign_override else 0.0,
            rz=3.0 - 0.16 * ua_r_dyn,
        )

        lh = ev("l_hip_rx", t)
        lh_ry = ev("l_hip_ry", t, 1.5)
        lh_rz = ev("l_hip_rz", t, 3.5)
        lk = ev("l_knee_rx", t)
        rot("UpperLeg.L", rx=lh, ry=lh_ry, rz=lh_rz)
        rot("LowerLeg.L", rx=lk, ry=0.0, rz=0.0)
        rot("Foot.L", rx=ev("l_foot_rx", t, -(lh + lk)), ry=-0.4 * lh_ry, rz=ev("l_foot_rz", t, -lh_rz))
        rot("Toe.L", rx=ev("l_toe_rx", t, 0.0), ry=0.0, rz=0.0)

        rot("UpperLeg.R", rx=ev("r_hip_rx", t), ry=ev("r_hip_ry", t, -1.5), rz=ev("r_hip_rz", t, -2.0))
        rot("LowerLeg.R", rx=ev("r_knee_rx", t), ry=0.0, rz=0.0)
        rot("Foot.R", rx=ev("r_foot_rx", t, -6.0), ry=ev("r_foot_ry", t, 0.0), rz=ev("r_foot_rz", t, 0.0))
        rot("Toe.R", rx=ev("r_toe_rx", t, 0.0), ry=0.0, rz=0.0)

        hx_off = ev("hips_x", t, hips_xy[0])
        hy_off = ev("hips_y", t, hips_xy[1])
        align_stance_feet_to_floor(arm_obj, Vector((hx_off, hy_off, hz)), floor_target_z=floor_target_z)
        keyframe_all_bones(arm_obj, f)

    metrics = _audit_clip(arm_obj, action_name, frame_start, frame_end, duration_s, boots_obj)
    blend_path = SCRIPT_DIR / f"{file_stem}.blend"
    glb_path = ANIM_OUT_DIR / f"{file_stem}.glb"
    save_anim_blend_and_export(arm_obj, action, blend_path, glb_path, interpolation="LINEAR")
    audit_reimported_glb(glb_path, action_name, duration_s)
    return metrics


def build_turn_kick() -> Dict[str, float]:
    # Early-contact 0.44 s hip-whip strike (frames 0..22 @ 50 fps):
    # t = 0.00: Already coiled open in late downswing (hips_yaw=-26 deg, .R loaded).
    # t = 0.08: Crisp hip-whip strike / contact pose.
    # t = 0.26 .. 0.36: Strong whip follow-through (hips_yaw: -26 -> +34 deg, ~60 deg sweep!).
    # t = 0.36 .. 1.00: Smooth deceleration and recovery to athletic ready stance.
    curves: Dict[str, Sequence[Tuple[float, float]]] = {
        "hips_x": [(0.00, 0.03), (0.08, 0.02), (0.30, 0.01), (0.58, 0.005), (1.00, 0.00)],
        "hips_z": [(0.00, -0.065), (0.08, -0.060), (0.30, -0.050), (0.58, -0.034), (1.00, -0.020)],
        "hips_rx": [(0.00, 7.0), (0.08, 10.5), (0.30, 11.0), (0.58, 7.0), (1.00, 4.0)],
        "hips_roll": [(0.00, 4.5), (0.08, 6.0), (0.30, 6.5), (0.58, 3.0), (1.00, 0.0)],
        "hips_yaw": [(0.00, -26.0), (0.08, 18.0), (0.30, 34.0), (0.58, 16.0), (1.00, 0.0)],
        "spine_rx": [(0.00, 5.0), (0.08, 7.0), (0.30, 7.5), (0.58, 5.0), (1.00, 3.0)],
        "spine_ry": [(0.00, 3.5), (0.08, 5.0), (0.30, 5.5), (0.58, 2.5), (1.00, 0.0)],
        "spine_rz": [(0.00, -10.0), (0.08, -14.0), (0.30, -18.0), (0.58, -8.5), (1.00, 0.0)],
        "chest_rx": [(0.00, 4.5), (0.08, 6.0), (0.30, 6.5), (0.58, 4.0), (1.00, 2.5)],
        "chest_ry": [(0.00, 3.5), (0.08, 5.0), (0.30, 5.5), (0.58, 2.5), (1.00, 0.0)],
        "chest_rz": [(0.00, -12.0), (0.08, -18.0), (0.30, -22.0), (0.58, -10.0), (1.00, 0.0)],
        "neck_rx": [(0.00, -4.0), (0.08, -5.5), (0.30, -6.0), (1.00, -2.0)],
        "head_rx": [(0.00, -3.5), (0.08, -5.0), (0.30, -5.0), (1.00, -2.0)],
        # Left arm opens wide for counterbalance during the whip across.
        "sh_l_rx": [(0.00, -3.0), (0.08, 3.0), (0.30, 5.0), (1.00, 0.0)],
        "ua_l_rx": [(0.00, -28.0), (0.08, 18.0), (0.30, 32.0), (0.58, 14.0), (1.00, -6.0)],
        "ua_l_ry": [(0.00, 4.0), (0.08, -6.0), (0.30, -10.0), (0.58, 6.0), (1.00, 18.0)],
        "ua_l_rz": [(0.00, 14.0), (0.08, -4.0), (0.30, -12.0), (1.00, 5.0)],
        "la_l_rx": [(0.00, -48.0), (0.08, -32.0), (0.30, -28.0), (1.00, -26.0)],
        # Right arm pulls forward-across for torque balance.
        "sh_r_rx": [(0.00, 3.0), (0.08, -2.5), (0.30, -4.0), (1.00, 0.0)],
        "ua_r_rx": [(0.00, 22.0), (0.08, -18.0), (0.30, -30.0), (0.58, -14.0), (1.00, -6.0)],
        "ua_r_ry": [(0.00, -10.0), (0.08, -20.0), (0.30, -24.0), (0.58, -20.0), (1.00, -18.0)],
        "ua_r_rz": [(0.00, -12.0), (0.08, 6.0), (0.30, 14.0), (1.00, -5.0)],
        "la_r_rx": [(0.00, -34.0), (0.08, -48.0), (0.30, -52.0), (1.00, -26.0)],
        # Plant leg (.L) anchors & bends to pivot cleanly.
        "l_hip_rx": [(0.00, -18.0), (0.08, -18.0), (0.30, -16.0), (0.58, -10.0), (1.00, -6.0)],
        "l_hip_ry": [(0.00, 4.0), (0.08, 3.5), (0.30, 3.0), (1.00, 1.5)],
        "l_hip_rz": [(0.00, 12.0), (0.08, 0.0), (0.30, -8.0), (1.00, 3.5)],
        "l_knee_rx": [(0.00, 36.0), (0.08, 34.0), (0.30, 30.0), (0.58, 20.0), (1.00, 12.0)],
        # Striking leg (.R) already loaded in late downswing -> whips across and forward -> follow-through.
        "r_hip_rx": [(0.00, 24.0), (0.08, -32.0), (0.30, -48.0), (0.58, -24.0), (1.00, -6.0)],
        "r_hip_ry": [(0.00, 16.0), (0.08, -8.0), (0.30, -14.0), (0.58, -6.0), (1.00, -1.5)],
        "r_hip_rz": [(0.00, -28.0), (0.08, 6.0), (0.30, 14.0), (0.58, 4.0), (1.00, -2.0)],
        "r_knee_rx": [(0.00, 60.0), (0.08, 20.0), (0.30, 18.0), (0.58, 24.0), (1.00, 14.0)],
        "r_foot_rx": [(0.00, 12.0), (0.08, 16.0), (0.30, 14.0), (0.58, 2.0), (1.00, -8.0)],
        "r_foot_ry": [(0.00, 10.0), (0.08, 12.0), (0.30, 14.0), (1.00, 0.0)],
        "r_foot_rz": [(0.00, -24.0), (0.08, -28.0), (0.30, -24.0), (0.58, -10.0), (1.00, 0.0)],
        "r_toe_rx": [(0.00, 0.0), (0.08, 6.0), (0.30, 6.0), (1.00, 0.0)],
    }
    return _bake_and_export("TurnKick", "turn_kick", frame_end=22, duration_s=0.44, curves=curves, arm_spread_sign_override=True)


def build_side_volley() -> Dict[str, float]:
    # Early-contact mid-air side-on volley strike (0.46 s, frames 0..23 @ 50 fps):
    # t = 0.00: Already loaded in side-on late downswing.
    # t = 0.08: Crisp elevated side-volley contact (peak Foot.R Z >= 0.42 m).
    # t = 0.26 .. 0.36: Balanced follow-through with diagonal arms strictly below shoulder level.
    # t = 0.36 .. 1.00: Smooth deceleration & recovery to ready stance.
    curves: Dict[str, Sequence[Tuple[float, float]]] = {
        "hips_x": [(0.00, 0.05), (0.08, 0.07), (0.30, 0.08), (0.58, 0.04), (1.00, 0.00)],
        "hips_z": [(0.00, -0.072), (0.08, -0.068), (0.30, -0.058), (0.58, -0.038), (1.00, -0.025)],
        "hips_rx": [(0.00, 3.0), (0.08, -2.5), (0.30, -4.0), (0.58, 1.5), (1.00, 4.0)],
        # Moderate lateral tilt toward +X (left) clears the right hip without spiking UpperArm.R overhead.
        "hips_roll": [(0.00, 12.0), (0.08, 14.0), (0.30, 14.0), (0.58, 6.0), (1.00, 0.0)],
        "hips_yaw": [(0.00, -22.0), (0.08, 14.0), (0.30, 26.0), (0.58, 12.0), (1.00, 0.0)],
        "spine_rx": [(0.00, 2.0), (0.08, -2.5), (0.30, -4.0), (1.00, 3.0)],
        "spine_ry": [(0.00, 8.0), (0.08, 10.0), (0.30, 10.0), (0.58, 4.5), (1.00, 0.0)],
        "spine_rz": [(0.00, -8.0), (0.08, -11.0), (0.30, -14.0), (1.00, 0.0)],
        "chest_rx": [(0.00, 1.5), (0.08, -2.0), (0.30, -3.5), (1.00, 2.5)],
        "chest_ry": [(0.00, 6.0), (0.08, 8.0), (0.30, 8.0), (0.58, 3.5), (1.00, 0.0)],
        "chest_rz": [(0.00, -10.0), (0.08, -14.0), (0.30, -18.0), (1.00, 0.0)],
        "neck_rx": [(0.00, -2.0), (0.08, 1.5), (0.30, 2.0), (1.00, -2.0)],
        "head_rx": [(0.00, -2.0), (0.08, 1.5), (0.30, 2.0), (1.00, -2.0)],
        # Smooth athletic counterbalance arms extended out-and-diagonal (~45-60 deg from torso), elbow soft.
        # Torso rolls +32 deg toward +X; keeping UpperArm.R ry negative (-10..-16) holds it safely below shoulder level.
        "sh_l_rx": [(0.00, -2.5), (0.08, 2.5), (0.30, 3.5), (1.00, 0.0)],
        "sh_l_ry": [(0.00, 5.0), (0.08, 7.0), (0.30, 7.0), (1.00, 2.5)],
        "ua_l_rx": [(0.00, -16.0), (0.08, 10.0), (0.30, 20.0), (0.58, 6.0), (1.00, -6.0)],
        "ua_l_ry": [(0.00, -12.0), (0.08, -22.0), (0.30, -26.0), (0.58, -4.0), (1.00, 16.0)],
        "ua_l_rz": [(0.00, 4.0), (0.08, -4.0), (0.30, -8.0), (0.58, 0.0), (1.00, 5.0)],
        "la_l_rx": [(0.00, -34.0), (0.08, -26.0), (0.30, -24.0), (0.58, -26.0), (1.00, -26.0)],
        "sh_r_rx": [(0.00, 2.0), (0.08, -1.5), (0.30, -2.5), (1.00, 0.0)],
        "sh_r_ry": [(0.00, -4.0), (0.08, -6.0), (0.30, -6.0), (1.00, -2.5)],
        "ua_r_rx": [(0.00, 12.0), (0.08, -8.0), (0.30, -16.0), (0.58, -8.0), (1.00, -6.0)],
        "ua_r_ry": [(0.00, -14.0), (0.08, -12.0), (0.30, -10.0), (0.58, -14.0), (1.00, -16.0)],
        "ua_r_rz": [(0.00, -4.0), (0.08, 4.0), (0.30, 6.0), (0.58, 0.0), (1.00, -5.0)],
        "la_r_rx": [(0.00, -28.0), (0.08, -32.0), (0.30, -34.0), (0.58, -28.0), (1.00, -26.0)],
        # Plant leg (.L) grounded with solid knee bend.
        "l_hip_rx": [(0.00, -22.0), (0.08, -22.0), (0.30, -20.0), (0.58, -12.0), (1.00, -8.0)],
        "l_hip_ry": [(0.00, 6.0), (0.08, 7.0), (0.30, 8.0), (1.00, 1.5)],
        "l_hip_rz": [(0.00, 10.0), (0.08, 0.0), (0.30, -6.0), (1.00, 3.5)],
        "l_knee_rx": [(0.00, 42.0), (0.08, 40.0), (0.30, 38.0), (0.58, 24.0), (1.00, 16.0)],
        # Striking leg (.R) already loaded -> whips high and sideways -> athletic follow-through.
        "r_hip_rx": [(0.00, 12.0), (0.08, -64.0), (0.30, -78.0), (0.58, -30.0), (1.00, -6.0)],
        "r_hip_ry": [(0.00, 32.0), (0.08, 42.0), (0.30, 46.0), (0.58, 16.0), (1.00, -1.5)],
        "r_hip_rz": [(0.00, -22.0), (0.08, 8.0), (0.30, 14.0), (0.58, 4.0), (1.00, -2.0)],
        "r_knee_rx": [(0.00, 66.0), (0.08, 22.0), (0.30, 20.0), (0.58, 30.0), (1.00, 14.0)],
        "r_foot_rx": [(0.00, 14.0), (0.08, 20.0), (0.30, 22.0), (0.58, 4.0), (1.00, -8.0)],
        "r_foot_ry": [(0.00, 6.0), (0.08, 14.0), (0.30, 18.0), (1.00, 0.0)],
        "r_foot_rz": [(0.00, -18.0), (0.08, -14.0), (0.30, -12.0), (1.00, 0.0)],
        "r_toe_rx": [(0.00, 4.0), (0.08, 10.0), (0.30, 10.0), (1.00, 0.0)],
    }
    return _bake_and_export("SideVolley", "side_volley", frame_end=23, duration_s=0.46, curves=curves, arm_spread_sign_override=True)


def build_pivot_turn() -> Dict[str, float]:
    # Athletic planted sharp-cut / 180 deg pivot turn (0.34 s, frames 0..17):
    # Hips drop low (>= 0.07 m), outside plant foot .L anchors, pelvis & torso coil
    # and snap around (hips_yaw sweep >= 36 deg), inside knee .R lifts to step out.
    curves: Dict[str, Sequence[Tuple[float, float]]] = {
        "hips_x": [(0.00, 0.00), (0.28, 0.03), (0.58, 0.01), (1.00, 0.00)],
        "hips_z": [(0.00, -0.020), (0.28, -0.115), (0.58, -0.105), (0.80, -0.055), (1.00, -0.020)],
        "hips_rx": [(0.00, 4.0), (0.28, 12.0), (0.58, 11.0), (1.00, 4.0)],
        "hips_roll": [(0.00, 0.0), (0.28, 7.0), (0.58, -6.0), (1.00, 0.0)],
        "hips_yaw": [(0.00, 0.0), (0.28, -20.0), (0.58, 28.0), (0.80, 14.0), (1.00, 0.0)],
        "spine_rx": [(0.00, 3.0), (0.28, 8.0), (0.58, 7.0), (1.00, 3.0)],
        "spine_ry": [(0.00, 0.0), (0.28, 5.0), (0.58, -4.0), (1.00, 0.0)],
        "spine_rz": [(0.00, 0.0), (0.28, -8.0), (0.58, 14.0), (0.80, 7.0), (1.00, 0.0)],
        "chest_rx": [(0.00, 2.5), (0.28, 7.0), (0.58, 6.0), (1.00, 2.5)],
        "chest_ry": [(0.00, 0.0), (0.28, 5.0), (0.58, -4.0), (1.00, 0.0)],
        "chest_rz": [(0.00, 0.0), (0.28, -10.0), (0.58, 18.0), (0.80, 8.0), (1.00, 0.0)],
        "neck_rx": [(0.00, -2.0), (0.28, -5.0), (0.58, -4.5), (1.00, -2.0)],
        "head_rx": [(0.00, -2.0), (0.28, -4.5), (0.58, -4.0), (1.00, -2.0)],
        # Arms tuck tightly & drive cleanly for angular momentum.
        "sh_l_rx": [(0.00, 0.0), (0.28, -3.0), (0.58, 3.5), (1.00, 0.0)],
        "ua_l_rx": [(0.00, -6.0), (0.28, 22.0), (0.58, -26.0), (1.00, -6.0)],
        "ua_l_ry": [(0.00, 18.0), (0.28, 24.0), (0.58, 14.0), (1.00, 18.0)],
        "la_l_rx": [(0.00, -26.0), (0.28, -52.0), (0.58, -62.0), (1.00, -26.0)],
        "sh_r_rx": [(0.00, 0.0), (0.28, 3.0), (0.58, -3.5), (1.00, 0.0)],
        "ua_r_rx": [(0.00, -6.0), (0.28, -22.0), (0.58, 26.0), (1.00, -6.0)],
        "ua_r_ry": [(0.00, -18.0), (0.28, -14.0), (0.58, -24.0), (1.00, -18.0)],
        "la_r_rx": [(0.00, -26.0), (0.28, -58.0), (0.58, -46.0), (1.00, -26.0)],
        # Outside plant leg (.L) anchors low to brake & push off.
        "l_hip_rx": [(0.00, -8.0), (0.28, -26.0), (0.58, -24.0), (0.80, -14.0), (1.00, -8.0)],
        "l_hip_ry": [(0.00, 1.5), (0.28, 5.0), (0.58, 4.0), (1.00, 1.5)],
        "l_hip_rz": [(0.00, 3.5), (0.28, 14.0), (0.58, -6.0), (1.00, 3.5)],
        "l_knee_rx": [(0.00, 16.0), (0.28, 50.0), (0.58, 44.0), (0.80, 26.0), (1.00, 16.0)],
        # Inside leg (.R) lifts smoothly to step out into the new direction.
        "r_hip_rx": [(0.00, -6.0), (0.28, -16.0), (0.58, -42.0), (0.80, -20.0), (1.00, -6.0)],
        "r_hip_ry": [(0.00, -1.5), (0.28, 4.0), (0.58, 10.0), (1.00, -1.5)],
        "r_hip_rz": [(0.00, -2.0), (0.28, -10.0), (0.58, 14.0), (1.00, -2.0)],
        "r_knee_rx": [(0.00, 14.0), (0.28, 44.0), (0.58, 58.0), (0.80, 28.0), (1.00, 14.0)],
        "r_foot_rx": [(0.00, -8.0), (0.28, -6.0), (0.58, 8.0), (1.00, -8.0)],
        "r_foot_ry": [(0.00, 0.0), (0.58, 6.0), (1.00, 0.0)],
        "r_foot_rz": [(0.00, 0.0), (0.58, -8.0), (1.00, 0.0)],
        "r_toe_rx": [(0.00, 0.0), (0.58, -6.0), (1.00, 0.0)],
    }
    return _bake_and_export("PivotTurn", "pivot_turn", frame_end=17, duration_s=0.34, curves=curves)


def main() -> None:
    m_tk = build_turn_kick()
    m_sv = build_side_volley()
    m_pt = build_pivot_turn()
    print(f"PHASE V7 COMPLETE: TurnKick={m_tk}, SideVolley={m_sv}, PivotTurn={m_pt}")


if __name__ == "__main__":
    main()
