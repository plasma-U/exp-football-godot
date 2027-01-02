"""Author and export separate KickPass, KickShot, and KickLob animations (Phase V5, Step 003).

Idempotent headless Blender 5.3 CLI script:
    "C:\\Program Files\\Blender Foundation\\Blender 5.3\\blender.exe" --background --python assets_src/blender/animations/build_anim_kicks.py

Outputs:
    assets_src/blender/animations/kick_pass.blend (Action: KickPass, 0.38 s, 0 meshes, 22 bones)
    assets_src/blender/animations/kick_shot.blend (Action: KickShot, 0.44 s, 0 meshes, 22 bones)
    assets_src/blender/animations/kick_lob.blend  (Action: KickLob,  0.46 s, 0 meshes, 22 bones)
    assets/characters/player/animations/kick_pass.glb
    assets/characters/player/animations/kick_shot.glb
    assets/characters/player/animations/kick_lob.glb

Never modifies assets_src/blender/player_modular.blend or assets/characters/player/player_rig.glb.
"""

from __future__ import annotations

import math
import sys
from pathlib import Path
from typing import Dict, Sequence, Tuple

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

PASS_BLEND = SCRIPT_DIR / "kick_pass.blend"
PASS_GLB = ANIM_OUT_DIR / "kick_pass.glb"
SHOT_BLEND = SCRIPT_DIR / "kick_shot.blend"
SHOT_GLB = ANIM_OUT_DIR / "kick_shot.glb"
LOB_BLEND = SCRIPT_DIR / "kick_lob.blend"
LOB_GLB = ANIM_OUT_DIR / "kick_lob.glb"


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


def _audit_kick_clip(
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
    assert abs(duration_s - expected_duration_s) <= 0.02, (
        f"{action_name}: duration {duration_s:.4f}s != {expected_duration_s:.4f}s"
    )
    assert len(arm_obj.data.bones) == 22
    assert {b.name for b in arm_obj.data.bones} == set(EXPECTED_BONES)

    max_root_pos_err = 0.0
    max_root_rot_err = 0.0
    min_boot_z = 999.0
    min_knee_flex = 999.0
    min_torso_lean = 999.0
    max_torso_lean = -999.0
    strike_torso_lean = 0.0
    max_foot_z = -999.0
    follow_foot_z = -999.0
    min_foot_y = 999.0
    max_foot_y = -999.0
    strike_foot_yaw_deg = 0.0
    mid_frame = frame_start + int(round((frame_end - frame_start) * 0.14))
    follow_frame = frame_start + int(round((frame_end - frame_start) * 0.36))

    for f in range(frame_start, frame_end + 1):
        scene.frame_set(f)
        bpy.context.view_layer.update()

        root_pb = arm_obj.pose.bones["Root"]
        max_root_pos_err = max(max_root_pos_err, root_pb.location.length)
        max_root_rot_err = max(max_root_rot_err, root_pb.rotation_quaternion.angle)
        min_boot_z = min(min_boot_z, compute_boot_min_z(arm_obj, boots_obj))

        for side in ("L", "R"):
            ul = arm_obj.pose.bones[f"UpperLeg.{side}"]
            ll = arm_obj.pose.bones[f"LowerLeg.{side}"]
            thigh_dir = (ul.tail - ul.head).normalized()
            shin_dir = (ll.tail - ll.head).normalized()
            knee_flex_signed = -(shin_dir.y * thigh_dir.z - shin_dir.z * thigh_dir.y)
            min_knee_flex = min(min_knee_flex, knee_flex_signed)

        hips_pb = arm_obj.pose.bones["Hips"]
        chest_pb = arm_obj.pose.bones["Chest"]
        torso_vec = (chest_pb.tail - hips_pb.head).normalized()
        # Positive = forward lean (-Y), Negative = backward lean (+Y).
        torso_lean = math.degrees(math.atan2(-torso_vec.y, torso_vec.z))
        min_torso_lean = min(min_torso_lean, torso_lean)
        max_torso_lean = max(max_torso_lean, torso_lean)
        if f == mid_frame:
            strike_torso_lean = torso_lean

        fr = arm_obj.pose.bones["Foot.R"]
        max_foot_z = max(max_foot_z, fr.head.z)
        min_foot_y = min(min_foot_y, fr.head.y)
        max_foot_y = max(max_foot_y, fr.head.y)
        if f == follow_frame:
            follow_foot_z = fr.head.z

        if f == mid_frame:
            fv = fr.tail - fr.head
            strike_foot_yaw_deg = abs(math.degrees(math.atan2(fv.x, -fv.y)))

    assert max_root_pos_err <= 1e-5, f"{action_name}: Root moved {max_root_pos_err:.6f} m"
    assert max_root_rot_err <= 1e-5, f"{action_name}: Root rotated {max_root_rot_err:.6f} rad"
    assert min_boot_z >= -0.02, f"{action_name}: boot sole clipped below -0.02 m ({min_boot_z:.4f})"
    assert min_knee_flex >= -0.02, f"{action_name}: knee hyperextended ({min_knee_flex:.4f})"

    print(
        f"[AUDIT PASS] {action_name:<10} dur={duration_s:.2f}s | bootMinZ={min_boot_z:.4f}m | "
        f"minKnee={min_knee_flex:.3f} | lean=[{min_torso_lean:.1f}, {max_torso_lean:.1f}]deg "
        f"(strike={strike_torso_lean:.1f}deg) | FootR_Y=[{min_foot_y:.3f}, {max_foot_y:.3f}]m | "
        f"followZ={follow_foot_z:.3f}m | strikeYaw={strike_foot_yaw_deg:.1f}deg"
    )
    return {
        "duration_s": duration_s,
        "min_boot_z": min_boot_z,
        "min_knee_flex": min_knee_flex,
        "min_torso_lean": min_torso_lean,
        "max_torso_lean": max_torso_lean,
        "strike_torso_lean": strike_torso_lean,
        "foot_y_sweep": max_foot_y - min_foot_y,
        "max_foot_z": max_foot_z,
        "follow_foot_z": follow_foot_z,
        "strike_foot_yaw_deg": strike_foot_yaw_deg,
    }


def _author_kick_clip(
    action_name: str,
    frame_end: int,
    expected_duration_s: float,
    blend_path: Path,
    glb_path: Path,
    curves: Dict[str, Sequence[Tuple[float, float]]],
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

    def ev(key: str, t: float) -> float:
        return _eval_keys(curves[key], t)

    for f in range(frame_start, frame_end + 1):
        scene.frame_set(f)
        t = (f - frame_start) / float(frame_end - frame_start)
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
        sh_rz = 0.32 * crz
        t_hand = max(0.0, t - 0.06)

        rot("Hips", rx=hrx, ry=hroll, rz=hyaw)
        rot("Spine", rx=srx, ry=ev("spine_ry", t), rz=ev("spine_rz", t))
        rot("Chest", rx=crx, ry=ev("chest_ry", t), rz=crz)
        rot("Neck", rx=ev("neck_rx", t), ry=0.0, rz=-0.35 * crz)
        rot("Head", rx=ev("head_rx", t), ry=0.0, rz=-0.25 * crz)

        # Restrained athletic counterbalance arms compensated for torso pitch lean, with shared shoulder protraction & wrist lag.
        ua_l_dyn = ev("ua_l_rx", t_hand)
        ua_r_dyn = ev("ua_r_rx", t_hand)
        rot("Shoulder.L", rx=ev("sh_l_rx", t), ry=2.5, rz=sh_rz)
        rot("UpperArm.L", rx=arm_comp + ev("ua_l_rx", t), ry=ev("ua_l_ry", t), rz=5.0)
        rot("LowerArm.L", rx=ev("la_l_rx", t), ry=4.0, rz=-6.0)
        rot("Hand.L", rx=-4.0 + 0.30 * ua_l_dyn, ry=0.0, rz=-2.5 + 0.12 * ua_l_dyn)

        rot("Shoulder.R", rx=ev("sh_r_rx", t), ry=-2.5, rz=sh_rz)
        rot("UpperArm.R", rx=arm_comp + ev("ua_r_rx", t), ry=ev("ua_r_ry", t), rz=-5.0)
        rot("LowerArm.R", rx=ev("la_r_rx", t), ry=-4.0, rz=6.0)
        rot("Hand.R", rx=-4.0 + 0.30 * ua_r_dyn, ry=0.0, rz=2.5 - 0.12 * ua_r_dyn)

        # Plant leg (.L) grounded firmly.
        lh = ev("l_hip_rx", t)
        lk = ev("l_knee_rx", t)
        rot("UpperLeg.L", rx=lh, ry=1.5, rz=3.5)
        rot("LowerLeg.L", rx=lk, ry=0.0, rz=0.0)
        rot("Foot.L", rx=-(lh + lk), ry=0.0, rz=-3.5)
        rot("Toe.L", rx=0.0, ry=0.0, rz=0.0)

        # Striking leg (.R).
        rot("UpperLeg.R", rx=ev("r_hip_rx", t), ry=ev("r_hip_ry", t), rz=ev("r_hip_rz", t))
        rot("LowerLeg.R", rx=ev("r_knee_rx", t), ry=0.0, rz=0.0)
        rot("Foot.R", rx=ev("r_foot_rx", t), ry=ev("r_foot_ry", t), rz=ev("r_foot_rz", t))
        rot("Toe.R", rx=ev("r_toe_rx", t), ry=0.0, rz=0.0)

        align_stance_feet_to_floor(arm_obj, Vector((0.02, 0.0, hz)), floor_target_z=0.002)
        keyframe_all_bones(arm_obj, f)

    metrics = _audit_kick_clip(arm_obj, action_name, frame_start, frame_end, expected_duration_s, boots_obj)
    save_anim_blend_and_export(arm_obj, action, blend_path, glb_path, interpolation="BEZIER")
    audit_reimported_glb(glb_path, action_name, expected_duration_s)
    return metrics


def build_kick_pass() -> Dict[str, float]:
    """0.38 s early-contact expressive inside-foot pass with athletic follow-through (frames 0..19 @ 50 fps)."""
    curves: Dict[str, Sequence[Tuple[float, float]]] = {
        "hips_z": [(0.00, -0.058), (0.14, -0.068), (0.36, -0.060), (0.64, -0.040), (1.00, -0.028)],
        "hips_rx": [(0.00, 6.0), (0.14, 7.0), (0.36, 8.0), (0.64, 5.0), (1.00, 4.0)],
        "hips_roll": [(0.00, 4.5), (0.14, -3.0), (0.36, -6.0), (0.64, -2.2), (1.00, 0.0)],
        "hips_yaw": [(0.00, -24.0), (0.14, 7.0), (0.36, 28.0), (0.64, 12.0), (1.00, 0.0)],
        "spine_rx": [(0.00, 4.5), (0.14, 4.5), (0.36, 5.8), (0.64, 4.0), (1.00, 3.0)],
        "spine_ry": [(0.00, 1.0), (0.14, -1.8), (0.36, -2.8), (0.64, -1.0), (1.00, 0.0)],
        "spine_rz": [(0.00, 11.5), (0.14, -4.0), (0.36, -15.5), (0.64, -6.5), (1.00, 0.0)],
        "chest_rx": [(0.00, 3.5), (0.14, 3.5), (0.36, 4.5), (0.64, 3.5), (1.00, 2.5)],
        "chest_ry": [(0.00, 1.0), (0.14, -1.4), (0.36, -2.4), (0.64, -0.8), (1.00, 0.0)],
        "chest_rz": [(0.00, 14.0), (0.14, -5.0), (0.36, -18.0), (0.64, -7.5), (1.00, 0.0)],
        "neck_rx": [(0.00, -4.0), (0.14, -4.0), (0.36, -5.0), (0.64, -3.5), (1.00, -2.5)],
        "head_rx": [(0.00, -3.5), (0.14, -3.5), (0.36, -4.5), (0.64, -3.0), (1.00, -2.0)],
        # Expressive left counterbalance arm flare during open-hip strike & across follow-through.
        "sh_l_rx": [(0.00, -3.0), (0.14, 2.0), (0.36, 3.5), (0.64, 1.4), (1.00, 0.0)],
        "sh_l_rz": [(0.00, 4.0), (0.14, -1.8), (0.36, -4.0), (0.64, -1.6), (1.00, 0.0)],
        "ua_l_rx": [(0.00, -32.0), (0.14, 10.0), (0.36, 26.0), (0.64, 7.0), (1.00, -5.0)],
        # Smaller positive ry flares UpperArm.L outward from torso for athletic balance.
        "ua_l_ry": [(0.00, 9.0), (0.14, 4.0), (0.36, 6.0), (0.64, 14.0), (1.00, 18.0)],
        "la_l_rx": [(0.00, -44.0), (0.14, -36.0), (0.36, -30.0), (0.64, -28.0), (1.00, -26.0)],
        "sh_r_rx": [(0.00, 2.5), (0.14, -1.5), (0.36, -2.4), (0.64, -0.9), (1.00, 0.0)],
        "sh_r_rz": [(0.00, -3.0), (0.14, 1.8), (0.36, 3.0), (0.64, 1.2), (1.00, 0.0)],
        "ua_r_rx": [(0.00, 18.0), (0.14, -16.0), (0.36, -24.0), (0.64, -10.0), (1.00, -5.0)],
        "ua_r_ry": [(0.00, -18.0), (0.14, -13.0), (0.36, -15.0), (0.64, -18.0), (1.00, -18.0)],
        "la_r_rx": [(0.00, -36.0), (0.14, -42.0), (0.36, -44.0), (0.64, -32.0), (1.00, -26.0)],
        "l_hip_rx": [(0.00, -15.0), (0.14, -19.0), (0.36, -18.0), (0.64, -12.0), (1.00, -8.0)],
        "l_knee_rx": [(0.00, 28.0), (0.14, 33.0), (0.36, 31.0), (0.64, 22.0), (1.00, 16.0)],
        # Already loaded in late downswing at t=0.00 -> crisp open-hip strike at t=0.14 -> full follow-through at t=0.36.
        "r_hip_rx": [(0.00, 36.0), (0.14, -16.0), (0.36, -60.0), (0.64, -26.0), (1.00, -8.0)],
        "r_hip_ry": [(0.00, -6.5), (0.14, -8.5), (0.36, -5.5), (0.64, -3.0), (1.00, -1.5)],
        "r_hip_rz": [(0.00, -28.0), (0.14, -42.0), (0.36, -18.0), (0.64, -8.0), (1.00, -3.0)],
        "r_knee_rx": [(0.00, 70.0), (0.14, 22.0), (0.36, 16.0), (0.64, 18.0), (1.00, 16.0)],
        "r_foot_rx": [(0.00, -8.0), (0.14, -10.0), (0.36, -10.0), (0.64, -9.0), (1.00, -8.0)],
        "r_foot_ry": [(0.00, 5.5), (0.14, 8.5), (0.36, 5.5), (0.64, 2.0), (1.00, 0.0)],
        "r_foot_rz": [(0.00, -18.0), (0.14, -28.0), (0.36, -15.0), (0.64, -5.0), (1.00, 0.0)],
        "r_toe_rx": [(0.00, -3.0), (0.14, -6.0), (0.36, -4.0), (0.64, -1.5), (1.00, 0.0)],
    }
    return _author_kick_clip("KickPass", 19, 0.38, PASS_BLEND, PASS_GLB, curves)


def build_kick_shot() -> Dict[str, float]:
    """0.44 s early-contact forward-leaning instep power drive (frames 0..22 @ 50 fps)."""
    curves: Dict[str, Sequence[Tuple[float, float]]] = {
        "hips_z": [(0.00, -0.070), (0.14, -0.082), (0.36, -0.070), (0.64, -0.046), (1.00, -0.030)],
        "hips_rx": [(0.00, 9.5), (0.14, 12.5), (0.36, 11.5), (0.64, 7.5), (1.00, 5.5)],
        "hips_roll": [(0.00, 5.5), (0.14, -5.0), (0.36, -7.2), (0.64, -2.5), (1.00, 0.0)],
        "hips_yaw": [(0.00, -28.0), (0.14, 18.0), (0.36, 32.0), (0.64, 12.0), (1.00, 0.0)],
        # Pronounced forward chest lean over the ball from loaded backswing through contact.
        "spine_rx": [(0.00, 8.0), (0.14, 12.0), (0.36, 10.5), (0.64, 6.5), (1.00, 4.5)],
        "spine_ry": [(0.00, 1.2), (0.14, -2.2), (0.36, -3.0), (1.00, 0.0)],
        "spine_rz": [(0.00, 14.0), (0.14, -9.5), (0.36, -16.0), (0.64, -6.5), (1.00, 0.0)],
        "chest_rx": [(0.00, 6.5), (0.14, 10.5), (0.36, 9.0), (0.64, 5.5), (1.00, 4.0)],
        "chest_ry": [(0.00, 1.0), (0.14, -1.8), (0.36, -2.5), (1.00, 0.0)],
        "chest_rz": [(0.00, 16.5), (0.14, -12.0), (0.36, -20.0), (0.64, -7.5), (1.00, 0.0)],
        "neck_rx": [(0.00, -7.5), (0.14, -10.5), (0.36, -9.0), (1.00, -4.0)],
        "head_rx": [(0.00, -7.0), (0.14, -10.0), (0.36, -8.5), (1.00, -3.5)],
        "sh_l_rx": [(0.00, -3.5), (0.14, 2.5), (0.36, 3.8), (1.00, 0.0)],
        "sh_l_rz": [(0.00, 4.5), (0.14, -3.0), (0.36, -4.2), (1.00, 0.0)],
        "ua_l_rx": [(0.00, -38.0), (0.14, 14.0), (0.36, 28.0), (0.64, 7.0), (1.00, -6.0)],
        "ua_l_ry": [(0.00, 14.0), (0.14, 10.0), (0.36, 12.0), (1.00, 18.0)],
        "la_l_rx": [(0.00, -48.0), (0.14, -50.0), (0.36, -42.0), (1.00, -28.0)],
        "sh_r_rx": [(0.00, 3.0), (0.14, -1.8), (0.36, -2.8), (1.00, 0.0)],
        "sh_r_rz": [(0.00, -3.5), (0.14, 2.2), (0.36, 3.4), (1.00, 0.0)],
        "ua_r_rx": [(0.00, 22.0), (0.14, -20.0), (0.36, -30.0), (0.64, -14.0), (1.00, -6.0)],
        "ua_r_ry": [(0.00, -24.0), (0.14, -22.0), (0.36, -20.0), (1.00, -18.0)],
        "la_r_rx": [(0.00, -42.0), (0.14, -46.0), (0.36, -48.0), (1.00, -28.0)],
        "l_hip_rx": [(0.00, -16.0), (0.14, -20.0), (0.36, -18.0), (0.64, -12.0), (1.00, -9.0)],
        "l_knee_rx": [(0.00, 27.0), (0.14, 33.0), (0.36, 29.0), (0.64, 21.0), (1.00, 17.0)],
        # Loaded windup at t=0.00 -> explosive strike contact at t=0.14 -> high follow-through at t=0.36.
        "r_hip_rx": [(0.00, 48.0), (0.14, -42.0), (0.36, -72.0), (0.64, -32.0), (1.00, -10.0)],
        "r_hip_ry": [(0.00, -3.5), (0.14, 1.5), (0.36, 3.5), (1.00, -1.5)],
        "r_hip_rz": [(0.00, -9.0), (0.14, 4.5), (0.36, 12.5), (0.64, 4.5), (1.00, -2.0)],
        "r_knee_rx": [(0.00, 84.0), (0.14, 42.0), (0.36, 18.0), (0.64, 22.0), (1.00, 16.0)],
        "r_foot_rx": [(0.00, 18.0), (0.14, 8.0), (0.36, 20.0), (0.64, 8.0), (1.00, -6.0)],
        "r_foot_ry": [(0.00, -2.0), (0.14, -4.0), (0.36, -3.0), (1.00, 0.0)],
        "r_foot_rz": [(0.00, -6.0), (0.14, -14.0), (0.36, -10.0), (1.00, 0.0)],
        "r_toe_rx": [(0.00, 2.0), (0.14, 0.0), (0.36, 6.0), (1.00, 0.0)],
    }
    return _author_kick_clip("KickShot", 22, 0.44, SHOT_BLEND, SHOT_GLB, curves)


def build_kick_lob() -> Dict[str, float]:
    """0.46 s early-contact backward-leaning lofted chip and upward scoop (frames 0..23 @ 50 fps)."""
    curves: Dict[str, Sequence[Tuple[float, float]]] = {
        "hips_z": [(0.00, -0.052), (0.14, -0.060), (0.36, -0.052), (0.64, -0.036), (1.00, -0.028)],
        # Distinct backward lean already initiated at release and deepened through upward follow-through.
        "hips_rx": [(0.00, -2.5), (0.14, -7.5), (0.36, -7.0), (0.64, -2.0), (1.00, 2.5)],
        "hips_roll": [(0.00, 3.0), (0.14, -3.5), (0.36, -4.5), (0.64, -1.5), (1.00, 0.0)],
        "hips_yaw": [(0.00, -16.0), (0.14, 9.0), (0.36, 17.0), (0.64, 7.0), (1.00, 0.0)],
        "spine_rx": [(0.00, -5.0), (0.14, -12.0), (0.36, -11.0), (0.64, -4.0), (1.00, 2.0)],
        "spine_ry": [(0.00, 0.5), (0.14, -1.8), (0.36, -2.0), (1.00, 0.0)],
        "spine_rz": [(0.00, 9.0), (0.14, -6.0), (0.36, -9.5), (0.64, -4.0), (1.00, 0.0)],
        "chest_rx": [(0.00, -4.0), (0.14, -10.5), (0.36, -9.5), (0.64, -3.5), (1.00, 1.5)],
        "chest_ry": [(0.00, 0.5), (0.14, -1.2), (0.36, -1.6), (1.00, 0.0)],
        "chest_rz": [(0.00, 10.5), (0.14, -7.2), (0.36, -11.5), (0.64, -4.5), (1.00, 0.0)],
        "neck_rx": [(0.00, 4.0), (0.14, 9.5), (0.36, 8.5), (1.00, -1.5)],
        "head_rx": [(0.00, 3.5), (0.14, 9.0), (0.36, 8.0), (1.00, -1.5)],
        "sh_l_rx": [(0.00, -2.5), (0.14, 1.8), (0.36, 2.4), (1.00, 0.0)],
        "sh_l_rz": [(0.00, 3.5), (0.14, -2.2), (0.36, -2.8), (1.00, 0.0)],
        "ua_l_rx": [(0.00, -24.0), (0.14, 12.0), (0.36, 18.0), (0.64, 4.5), (1.00, -4.0)],
        "ua_l_ry": [(0.00, 26.0), (0.14, 28.0), (0.36, 26.0), (1.00, 18.0)],
        "la_l_rx": [(0.00, -36.0), (0.14, -34.0), (0.36, -30.0), (1.00, -24.0)],
        "sh_r_rx": [(0.00, 1.8), (0.14, -1.8), (0.36, -2.4), (1.00, 0.0)],
        "sh_r_rz": [(0.00, -2.5), (0.14, 2.2), (0.36, 2.8), (1.00, 0.0)],
        "ua_r_rx": [(0.00, 16.0), (0.14, -18.0), (0.36, -24.0), (0.64, -10.0), (1.00, -4.0)],
        "ua_r_ry": [(0.00, -24.0), (0.14, -26.0), (0.36, -24.0), (1.00, -18.0)],
        "la_r_rx": [(0.00, -34.0), (0.14, -36.0), (0.36, -38.0), (1.00, -24.0)],
        "l_hip_rx": [(0.00, -13.0), (0.14, -17.0), (0.36, -15.5), (0.64, -11.0), (1.00, -8.0)],
        "l_knee_rx": [(0.00, 24.0), (0.14, 30.0), (0.36, 27.0), (0.64, 20.0), (1.00, 16.0)],
        # Already loaded in scoop backswing at t=0.00 -> crisp open-foot chip at t=0.14 -> high upward follow-through at t=0.36.
        "r_hip_rx": [(0.00, 28.0), (0.14, -22.0), (0.36, -78.0), (0.64, -36.0), (1.00, -10.0)],
        "r_hip_ry": [(0.00, -3.5), (0.14, -2.0), (0.36, -1.5), (1.00, -1.5)],
        "r_hip_rz": [(0.00, -14.0), (0.14, -12.0), (0.36, -6.0), (0.64, -4.0), (1.00, -2.0)],
        "r_knee_rx": [(0.00, 62.0), (0.14, 24.0), (0.36, 14.0), (0.64, 18.0), (1.00, 16.0)],
        "r_foot_rx": [(0.00, -4.0), (0.14, -14.0), (0.36, -24.0), (0.64, -16.0), (1.00, -8.0)],
        "r_foot_ry": [(0.00, 2.0), (0.14, 4.0), (0.36, 3.0), (1.00, 0.0)],
        "r_foot_rz": [(0.00, 6.0), (0.14, 12.0), (0.36, 10.0), (1.00, 0.0)],
        "r_toe_rx": [(0.00, -6.0), (0.14, -10.0), (0.36, -8.0), (1.00, 0.0)],
    }
    return _author_kick_clip("KickLob", 23, 0.46, LOB_BLEND, LOB_GLB, curves)


def main() -> None:
    pass_m = build_kick_pass()
    shot_m = build_kick_shot()
    lob_m = build_kick_lob()

    # Verify silhouette differentiation across the three kick clips.
    assert lob_m["strike_torso_lean"] < pass_m["strike_torso_lean"] < shot_m["strike_torso_lean"], (
        f"Kick torso lean differentiation failed: lob={lob_m['strike_torso_lean']:.1f}, "
        f"pass={pass_m['strike_torso_lean']:.1f}, shot={shot_m['strike_torso_lean']:.1f}"
    )
    assert lob_m["strike_torso_lean"] < 0.0, f"KickLob must lean backward at strike ({lob_m['strike_torso_lean']:.1f})"
    assert pass_m["strike_foot_yaw_deg"] > shot_m["strike_foot_yaw_deg"], (
        f"KickPass strike side-foot yaw ({pass_m['strike_foot_yaw_deg']:.1f}) must exceed KickShot ({shot_m['strike_foot_yaw_deg']:.1f})"
    )
    assert lob_m["follow_foot_z"] > pass_m["follow_foot_z"], (
        f"KickLob upward follow-through ({lob_m['follow_foot_z']:.3f}) must exceed KickPass ({pass_m['follow_foot_z']:.3f})"
    )
    print(
        "[KICK DIFF PASS] "
        f"strikeLean: lob={lob_m['strike_torso_lean']:.1f}deg < pass={pass_m['strike_torso_lean']:.1f}deg < shot={shot_m['strike_torso_lean']:.1f}deg | "
        f"passStrikeYaw={pass_m['strike_foot_yaw_deg']:.1f}deg > shot={shot_m['strike_foot_yaw_deg']:.1f}deg | "
        f"lobFollowZ={lob_m['follow_foot_z']:.3f}m > pass={pass_m['follow_foot_z']:.3f}m"
    )
    print("STEP 003 COMPLETE: KickPass, KickShot & KickLob exported and verified.")


if __name__ == "__main__":
    main()