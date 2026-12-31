"""Author and export separate StandingTackle animation (Phase V6).

Idempotent headless Blender 5.3 CLI script:
    "C:\\Program Files\\Blender Foundation\\Blender 5.3\\blender.exe" --background --python assets_src/blender/animations/build_anim_standing_tackle.py

Outputs:
    assets_src/blender/animations/standing_tackle.blend (Action: StandingTackle, 0.36 s, 0 meshes, 22 bones)
    assets/characters/player/animations/standing_tackle.glb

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

ACTION_NAME = "StandingTackle"
DURATION_S = 0.36
FRAME_START = 0
FRAME_END = 18  # 18 / 50 fps = 0.36 s

BLEND_PATH = SCRIPT_DIR / "standing_tackle.blend"
GLB_PATH = ANIM_OUT_DIR / "standing_tackle.glb"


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


def _audit_standing_tackle(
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
    min_r_foot_y = 999.0
    max_r_foot_y = -999.0
    peak_r_foot_z = 0.0
    peak_r_foot_yaw_deg = 0.0
    hand_quats: Dict[str, List[Quaternion]] = {"L": [], "R": []}

    peak_frame = frame_start + int(round((frame_end - frame_start) * 0.34))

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

        for side in ("L", "R"):
            ul = arm_obj.pose.bones[f"UpperLeg.{side}"]
            ll = arm_obj.pose.bones[f"LowerLeg.{side}"]
            thigh_dir = (ul.tail - ul.head).normalized()
            shin_dir = (ll.tail - ll.head).normalized()
            knee_flex_signed = -(shin_dir.y * thigh_dir.z - shin_dir.z * thigh_dir.y)
            min_knee_flex = min(min_knee_flex, knee_flex_signed)
            hand_quats[side].append(arm_obj.pose.bones[f"Hand.{side}"].rotation_quaternion.copy())

        fr = arm_obj.pose.bones["Foot.R"]
        min_r_foot_y = min(min_r_foot_y, fr.head.y)
        max_r_foot_y = max(max_r_foot_y, fr.head.y)
        if f == peak_frame:
            peak_r_foot_z = fr.head.z
            fv = fr.tail - fr.head
            peak_r_foot_yaw_deg = abs(math.degrees(math.atan2(fv.x, -fv.y)))

    r_foot_sweep = max_r_foot_y - min_r_foot_y
    hips_drop = max_hips_z - min_hips_z
    hand_l_p2p = _quat_p2p_deg(hand_quats["L"])
    hand_r_p2p = _quat_p2p_deg(hand_quats["R"])

    assert max_root_pos_err <= 1e-5, f"{action_name}: Root moved {max_root_pos_err:.6f} m"
    assert max_root_rot_err <= 1e-5, f"{action_name}: Root rotated {max_root_rot_err:.6f} rad"
    assert min_boot_z >= -0.015, f"{action_name}: boot sole clipped below -0.015 m ({min_boot_z:.4f})"
    assert min_knee_flex >= -0.02, f"{action_name}: knee hyperextended ({min_knee_flex:.4f})"
    assert r_foot_sweep >= 0.45, f"{action_name}: rFootSweep {r_foot_sweep:.3f}m < 0.45m"
    assert hips_drop >= 0.16, f"{action_name}: hipsDrop {hips_drop:.3f}m < 0.16m"
    assert hand_l_p2p > 5.0 and hand_r_p2p > 5.0, (
        f"{action_name}: hands too static (L={hand_l_p2p:.2f}deg, R={hand_r_p2p:.2f}deg; need > 5.0)"
    )

    print(
        f"[AUDIT PASS] {action_name:<15} dur={duration_s:.2f}s | bootMinZ={min_boot_z:.4f}m | "
        f"minKneeFlex={min_knee_flex:.3f} | rFootSweep={r_foot_sweep:.3f}m | "
        f"hipsDrop={hips_drop:.3f}m | peakFootRZ={peak_r_foot_z:.3f}m | "
        f"peakYaw={peak_r_foot_yaw_deg:.1f}deg | handP2P=({hand_l_p2p:.1f},{hand_r_p2p:.1f})deg"
    )
    return {
        "duration_s": duration_s,
        "min_boot_z": min_boot_z,
        "min_knee_flex": min_knee_flex,
        "r_foot_sweep_m": r_foot_sweep,
        "hips_drop_m": hips_drop,
        "peak_r_foot_z_m": peak_r_foot_z,
        "peak_r_foot_yaw_deg": peak_r_foot_yaw_deg,
        "hand_l_p2p_deg": hand_l_p2p,
        "hand_r_p2p_deg": hand_r_p2p,
    }


def main() -> None:
    # Piecewise smoothstep curves across normalized time t in [0.0, 1.0]:
    #   0.00 -> 0.18: Fast drop & drive into deep committed football lunge
    #   0.18 -> 0.64: Low lunge peak held ~0.07 s longer so tackle_miss T12 reads as committed lunge
    #   0.64 -> 1.00: Retract / Recovery back to athletic ready stance
    curves: Dict[str, Sequence[Tuple[float, float]]] = {
        "hips_z": [(0.00, -0.030), (0.12, -0.200), (0.18, -0.215), (0.64, -0.205), (0.82, -0.105), (1.00, -0.030)],
        "hips_rx": [(0.00, 4.0), (0.12, 10.5), (0.18, 12.0), (0.64, 11.5), (1.00, 4.0)],
        "hips_roll": [(0.00, 0.0), (0.12, 2.5), (0.24, -5.0), (0.64, -4.0), (1.00, 0.0)],
        # +Z yaw turns R hip forward (-Y), L hip back (+Y).
        "hips_yaw": [(0.00, 0.0), (0.12, -10.0), (0.22, 22.0), (0.64, 20.0), (1.00, 0.0)],
        "spine_rx": [(0.00, 3.0), (0.12, 9.5), (0.18, 11.0), (0.64, 10.5), (1.00, 3.0)],
        "spine_ry": [(0.00, 0.0), (0.24, -2.5), (0.64, -2.0), (1.00, 0.0)],
        "spine_rz": [(0.00, 0.0), (0.12, 5.5), (0.24, -12.0), (0.64, -10.5), (1.00, 0.0)],
        "chest_rx": [(0.00, 2.5), (0.12, 9.5), (0.18, 11.0), (0.64, 10.0), (1.00, 2.5)],
        "chest_ry": [(0.00, 0.0), (0.24, -2.5), (0.64, -2.0), (1.00, 0.0)],
        "chest_rz": [(0.00, 0.0), (0.12, 6.5), (0.24, -14.0), (0.64, -12.0), (1.00, 0.0)],
        "neck_rx": [(0.00, -2.5), (0.12, -9.0), (0.24, -11.5), (0.64, -10.5), (1.00, -2.5)],
        "head_rx": [(0.00, -2.0), (0.12, -8.5), (0.24, -11.0), (0.64, -10.0), (1.00, -2.0)],
        # Athletic counterbalance arms: .L spreads wide/back during R lunge, .R drives forward-out.
        "sh_l_rx": [(0.00, 0.0), (0.12, -3.0), (0.24, 4.0), (0.64, 3.5), (1.00, 0.0)],
        "ua_l_rx": [(0.00, -5.0), (0.12, -22.0), (0.24, 34.0), (0.64, 30.0), (1.00, -5.0)],
        # Positive UpperArm.L ry tucks inward from 30 deg A-pose; smaller value flares wider for balance.
        "ua_l_ry": [(0.00, 18.0), (0.12, 12.0), (0.24, 6.0), (0.64, 8.0), (1.00, 18.0)],
        "la_l_rx": [(0.00, -26.0), (0.12, -40.0), (0.24, -30.0), (0.64, -34.0), (1.00, -26.0)],
        "sh_r_rx": [(0.00, 0.0), (0.12, 2.5), (0.24, -3.5), (0.64, -3.0), (1.00, 0.0)],
        "ua_r_rx": [(0.00, -5.0), (0.12, 14.0), (0.24, -32.0), (0.64, -28.0), (1.00, -5.0)],
        # Negative UpperArm.R ry tucks inward from 30 deg A-pose; smaller magnitude spreads wider.
        "ua_r_ry": [(0.00, -18.0), (0.12, -12.0), (0.24, -8.0), (0.64, -10.0), (1.00, -18.0)],
        "la_r_rx": [(0.00, -26.0), (0.12, -34.0), (0.24, -48.0), (0.64, -44.0), (1.00, -26.0)],
        # Plant leg (.L) bends deeply to anchor the low lunge (~0.18-0.20 m true hip drop).
        "l_hip_rx": [(0.00, -8.0), (0.12, -44.0), (0.18, -50.0), (0.64, -48.0), (0.82, -22.0), (1.00, -8.0)],
        "l_knee_rx": [(0.00, 16.0), (0.12, 76.0), (0.18, 84.0), (0.64, 80.0), (0.82, 40.0), (1.00, 16.0)],
        # Tackling leg (.R): fast coil, deep forward lunge reach with crisp medial block foot yaw.
        "r_hip_rx": [(0.00, -6.0), (0.10, 8.0), (0.18, -74.0), (0.64, -70.0), (0.82, -32.0), (1.00, -6.0)],
        "r_hip_ry": [(0.00, -1.5), (0.10, -3.5), (0.18, -7.5), (0.64, -6.5), (1.00, -1.5)],
        "r_hip_rz": [(0.00, -2.0), (0.10, -14.0), (0.18, -32.0), (0.64, -30.0), (1.00, -2.0)],
        "r_knee_rx": [(0.00, 14.0), (0.10, 42.0), (0.18, 22.0), (0.64, 24.0), (0.82, 22.0), (1.00, 14.0)],
        "r_foot_rx": [(0.00, -8.0), (0.10, -6.0), (0.18, -10.0), (0.64, -9.0), (1.00, -8.0)],
        "r_foot_ry": [(0.00, 0.0), (0.18, 8.0), (0.64, 7.0), (1.00, 0.0)],
        # Negative Z externally rotates right (.R) foot to present medial/instep block.
        "r_foot_rz": [(0.00, 0.0), (0.10, -14.0), (0.18, -28.0), (0.64, -26.0), (1.00, 0.0)],
        "r_toe_rx": [(0.00, 0.0), (0.18, -7.0), (0.64, -6.0), (1.00, 0.0)],
    }

    arm_obj, action, boots_obj = prepare_armature_only_scene(
        action_name=ACTION_NAME,
        frame_start=FRAME_START,
        frame_end=FRAME_END,
        fps=SCENE_FPS,
        keep_boots_for_audit=True,
    )
    scene = bpy.context.scene
    prev_q: Dict[str, Quaternion] = {}

    def rot(name: str, rx: float = 0.0, ry: float = 0.0, rz: float = 0.0) -> None:
        prev_q[name] = set_bone_world_rot(arm_obj, name, rx, ry, rz, prev_q.get(name))

    def ev(key: str, t: float) -> float:
        return _eval_keys(curves[key], t)

    for f in range(FRAME_START, FRAME_END + 1):
        scene.frame_set(f)
        t = (f - FRAME_START) / float(FRAME_END - FRAME_START)
        _reset_root(arm_obj)

        hyaw = ev("hips_yaw", t)
        hroll = ev("hips_roll", t)
        hrx = ev("hips_rx", t)
        srx = ev("spine_rx", t)
        crx = ev("chest_rx", t)
        crz = ev("chest_rz", t)
        hz = ev("hips_z", t)
        torso_lean_rx = hrx + srx + crx
        arm_comp = -0.85 * torso_lean_rx
        sh_rz = 0.30 * crz
        t_hand = max(0.0, t - 0.06)

        rot("Hips", rx=hrx, ry=hroll, rz=hyaw)
        rot("Spine", rx=srx, ry=ev("spine_ry", t), rz=ev("spine_rz", t))
        rot("Chest", rx=crx, ry=ev("chest_ry", t), rz=crz)
        rot("Neck", rx=ev("neck_rx", t), ry=0.0, rz=-0.35 * crz)
        rot("Head", rx=ev("head_rx", t), ry=0.0, rz=-0.25 * crz)

        ua_l_dyn = ev("ua_l_rx", t_hand)
        ua_r_dyn = ev("ua_r_rx", t_hand)
        rot("Shoulder.L", rx=ev("sh_l_rx", t), ry=2.5, rz=sh_rz)
        rot("UpperArm.L", rx=arm_comp + ev("ua_l_rx", t), ry=ev("ua_l_ry", t), rz=5.0)
        rot("LowerArm.L", rx=ev("la_l_rx", t), ry=4.0, rz=-6.0)
        rot("Hand.L", rx=-4.0 + 0.32 * ua_l_dyn, ry=0.0, rz=-3.0 + 0.14 * ua_l_dyn)

        rot("Shoulder.R", rx=ev("sh_r_rx", t), ry=-2.5, rz=sh_rz)
        rot("UpperArm.R", rx=arm_comp + ev("ua_r_rx", t), ry=ev("ua_r_ry", t), rz=-5.0)
        rot("LowerArm.R", rx=ev("la_r_rx", t), ry=-4.0, rz=6.0)
        rot("Hand.R", rx=-4.0 + 0.32 * ua_r_dyn, ry=0.0, rz=3.0 - 0.14 * ua_r_dyn)

        lh = ev("l_hip_rx", t)
        lk = ev("l_knee_rx", t)
        rot("UpperLeg.L", rx=lh, ry=1.5, rz=3.5)
        rot("LowerLeg.L", rx=lk, ry=0.0, rz=0.0)
        rot("Foot.L", rx=-(lh + lk), ry=0.0, rz=-3.5)
        rot("Toe.L", rx=0.0, ry=0.0, rz=0.0)

        rot("UpperLeg.R", rx=ev("r_hip_rx", t), ry=ev("r_hip_ry", t), rz=ev("r_hip_rz", t))
        rot("LowerLeg.R", rx=ev("r_knee_rx", t), ry=0.0, rz=0.0)
        rot("Foot.R", rx=ev("r_foot_rx", t), ry=ev("r_foot_ry", t), rz=ev("r_foot_rz", t))
        rot("Toe.R", rx=ev("r_toe_rx", t), ry=0.0, rz=0.0)

        align_stance_feet_to_floor(arm_obj, Vector((0.02, 0.0, hz)), floor_target_z=0.002)
        keyframe_all_bones(arm_obj, f)

    _audit_standing_tackle(arm_obj, ACTION_NAME, FRAME_START, FRAME_END, DURATION_S, boots_obj)
    save_anim_blend_and_export(arm_obj, action, BLEND_PATH, GLB_PATH, interpolation="LINEAR")
    audit_reimported_glb(GLB_PATH, ACTION_NAME, DURATION_S)
    print("PHASE V6 COMPLETE: StandingTackle exported and verified.")


if __name__ == "__main__":
    main()
