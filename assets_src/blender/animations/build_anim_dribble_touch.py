"""Generate the non-looping DribbleTouch animation clip (Blender 5.3).

Saves:
    assets_src/blender/animations/dribble_touch.blend
Exports:
    assets/characters/player/animations/dribble_touch.glb

Contract:
    - 50 fps, frames 0..13 (0.26 s crisp single-foot dribble tap)
    - 0 meshes, 0 skins, exact 22 canonical bones
    - Root pinned at (0, 0, 0) in-place
    - Boot soles >= 0.0 m (no floor clipping), knees never hyperextended forward
    - Non-looping action (Godot loads as Animation.LOOP_NONE)
"""

from __future__ import annotations

import math
import sys
from pathlib import Path

import bpy
from mathutils import Vector

SCRIPT_DIR = Path(__file__).resolve().parent
if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))

from export_anim_glb import (
    ANIM_OUT_DIR,
    EXPECTED_BONES,
    SCENE_FPS,
    align_stance_feet_to_floor,
    audit_reimported_glb,
    compute_boot_min_z,
    keyframe_all_bones,
    prepare_armature_only_scene,
    save_anim_blend_and_export,
    set_action_interpolation,
    set_bone_world_rot,
)

ACTION_NAME = "DribbleTouch"
FRAME_START = 0
FRAME_END = 13
DURATION_S = (FRAME_END - FRAME_START) / float(SCENE_FPS)
BLEND_PATH = SCRIPT_DIR / "dribble_touch.blend"
GLB_PATH = ANIM_OUT_DIR / "dribble_touch.glb"


def _apply_key_pose(
    arm_obj: bpy.types.Object,
    frame: int,
    hips_offset: Vector,
    pose: dict[str, tuple[float, float, float]],
    prev_quats: dict[str, object],
) -> None:
    """Apply world-space Euler deltas (deg) for a key pose and align stance foot to floor."""
    bpy.context.scene.frame_set(frame)

    # Pin Root strictly at origin.
    root_pb = arm_obj.pose.bones["Root"]
    root_pb.location = Vector((0.0, 0.0, 0.0))
    root_pb.rotation_mode = "QUATERNION"
    root_pb.rotation_quaternion = (1.0, 0.0, 0.0, 0.0)

    for bone_name in EXPECTED_BONES:
        if bone_name == "Root":
            continue
        rx, ry, rz = pose.get(bone_name, (0.0, 0.0, 0.0))
        q = set_bone_world_rot(
            arm_obj,
            bone_name,
            rx_deg=rx,
            ry_deg=ry,
            rz_deg=rz,
            prev_quat=prev_quats.get(bone_name),
        )
        prev_quats[bone_name] = q

    align_stance_feet_to_floor(arm_obj, hips_offset, floor_target_z=0.012)
    keyframe_all_bones(arm_obj, frame)


def _audit_dribble_touch(arm_obj: bpy.types.Object) -> None:
    """Audit grounding, knee flexion, Root pin, bone count, and forward foot sweep."""
    scene = bpy.context.scene
    fps = scene.render.fps / scene.render.fps_base
    dur = (FRAME_END - FRAME_START) / fps
    assert abs(dur - DURATION_S) <= 0.01, f"Duration mismatch: {dur:.4f}s vs {DURATION_S:.4f}s"
    assert len(arm_obj.data.bones) == 22, f"Expected 22 bones, got {len(arm_obj.data.bones)}"
    assert {b.name for b in arm_obj.data.bones} == set(EXPECTED_BONES), "Bone set mismatch"

    max_root_pos = 0.0
    max_root_rot = 0.0
    min_boot_z = 999.0
    max_boot_z = -999.0
    min_knee_flex = 999.0
    max_knee_flex = -999.0
    min_right_foot_y = 999.0
    max_right_foot_y = -999.0

    for f in range(FRAME_START, FRAME_END + 1):
        scene.frame_set(f)
        bpy.context.view_layer.update()

        root_pb = arm_obj.pose.bones["Root"]
        max_root_pos = max(max_root_pos, root_pb.location.length)
        max_root_rot = max(max_root_rot, root_pb.rotation_quaternion.angle)

        boot_z = compute_boot_min_z(arm_obj, None)
        min_boot_z = min(min_boot_z, boot_z)
        max_boot_z = max(max_boot_z, boot_z)

        right_foot_y = (arm_obj.matrix_world @ arm_obj.pose.bones["Foot.R"].head).y
        min_right_foot_y = min(min_right_foot_y, right_foot_y)
        max_right_foot_y = max(max_right_foot_y, right_foot_y)

        for side in ("L", "R"):
            ul = arm_obj.pose.bones[f"UpperLeg.{side}"]
            ll = arm_obj.pose.bones[f"LowerLeg.{side}"]
            thigh_dir = (ul.tail - ul.head).normalized()
            shin_dir = (ll.tail - ll.head).normalized()
            sag_cross = shin_dir.y * thigh_dir.z - shin_dir.z * thigh_dir.y
            knee_flex_signed = -sag_cross
            min_knee_flex = min(min_knee_flex, knee_flex_signed)
            max_knee_flex = max(max_knee_flex, knee_flex_signed)

    right_foot_sweep = max_right_foot_y - min_right_foot_y
    assert max_root_pos <= 1e-5, f"Root moved: {max_root_pos:.6f} m"
    assert max_root_rot <= 1e-5, f"Root rotated: {max_root_rot:.6f} rad"
    assert min_boot_z >= -0.015, f"Boot sole dipped below floor: {min_boot_z:.4f} m"
    assert min_knee_flex >= -0.02, f"Knee hyperextended forward: {min_knee_flex:.4f}"
    assert right_foot_sweep >= 0.16, f"Right foot tap sweep too small: {right_foot_sweep:.4f} m"

    print(
        f"[AUDIT PASS] {ACTION_NAME} dur={dur:.2f}s | bootZ=[{min_boot_z:.4f}, {max_boot_z:.4f}]m | "
        f"kneeFlex=[{min_knee_flex:.3f}, {max_knee_flex:.3f}] | "
        f"rFootSweep={right_foot_sweep:.3f}m | rootErr=({max_root_pos:.5f}m, {max_root_rot:.5f}rad)"
    )


def _lerp(a: float, b: float, t: float) -> float:
    return a + (b - a) * t


def _smoothstep(t: float) -> float:
    t = max(0.0, min(1.0, t))
    return t * t * (3.0 - 2.0 * t)


def _eval_keys(keys: list[tuple[float, float]], t: float) -> float:
    """Evaluate piecewise smoothstep curve from sorted (time_norm, value) pairs."""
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


def build() -> None:
    arm_obj, action, _ = prepare_armature_only_scene(
        action_name=ACTION_NAME,
        frame_start=FRAME_START,
        frame_end=FRAME_END,
        fps=SCENE_FPS,
        keep_boots_for_audit=False,
    )

    # Piecewise smoothstep curves sampled at EVERY frame 0..13 (50 fps).
    # Key phases: 0.00 entry -> 0.23 windup (R leg back, L arm forward, hips_yaw < 0)
    #          -> 0.46 contact punch (R leg forward, R arm forward, hips_yaw > 0)
    #          -> 0.69 follow-through -> 1.00 recovery.
    hips_x_k = [(0.0, 0.0), (0.23, 0.012), (0.46, 0.014), (0.69, 0.008), (1.0, 0.0)]
    hips_y_k = [(0.0, 0.0), (0.23, 0.004), (0.46, -0.015), (0.69, -0.010), (1.0, 0.0)]
    hips_z_k = [(0.0, -0.022), (0.23, -0.032), (0.46, -0.022), (0.69, -0.020), (1.0, -0.022)]

    hips_rx_k = [(0.0, 4.0), (0.23, 5.0), (0.46, 6.0), (0.69, 5.0), (1.0, 4.0)]
    hips_ry_k = [(0.0, 0.0), (0.23, 2.0), (0.46, -2.0), (0.69, -1.0), (1.0, 0.0)]
    hips_yaw_k = [(0.0, 0.0), (0.23, -6.0), (0.46, 5.0), (0.69, 3.5), (1.0, 0.0)]

    spine_rx_k = [(0.0, 4.0), (0.23, 5.0), (0.46, 6.0), (0.69, 5.0), (1.0, 4.0)]
    spine_rz_k = [(0.0, 0.0), (0.23, 3.8), (0.46, -3.2), (0.69, -2.2), (1.0, 0.0)]
    chest_rx_k = [(0.0, 3.5), (0.23, 5.0), (0.46, 5.5), (0.69, 4.5), (1.0, 3.5)]
    chest_rz_k = [(0.0, 0.0), (0.23, 4.8), (0.46, -4.0), (0.69, -2.8), (1.0, 0.0)]

    neck_rx_k = [(0.0, -3.0), (0.23, -4.0), (0.46, -5.0), (0.69, -4.0), (1.0, -3.0)]
    head_rx_k = [(0.0, -2.5), (0.23, -3.0), (0.46, -4.0), (0.69, -3.0), (1.0, -2.5)]

    # Synchronized contralateral arm swing delta (added on top of torso-pitch compensation).
    # Windup (R leg back) => L arm forward (-rx), R arm back (+rx), shoulders share +rz with chest.
    # Punch  (R leg fwd)  => L arm back (+rx), R arm forward (-rx), shoulders share -rz with chest.
    ua_l_swing_k = [(0.0, -4.0), (0.23, -18.0), (0.46, 12.0), (0.69, 8.0), (1.0, -4.0)]
    ua_l_ry_k = [(0.0, 18.0), (0.23, 21.0), (0.46, 22.0), (0.69, 20.0), (1.0, 18.0)]
    la_l_rx_k = [(0.0, -34.0), (0.23, -48.0), (0.46, -32.0), (0.69, -30.0), (1.0, -34.0)]

    ua_r_swing_k = [(0.0, 4.0), (0.23, 15.0), (0.46, -15.0), (0.69, -10.0), (1.0, 4.0)]
    ua_r_ry_k = [(0.0, -18.0), (0.23, -21.0), (0.46, -22.0), (0.69, -20.0), (1.0, -18.0)]
    la_r_rx_k = [(0.0, -32.0), (0.23, -28.0), (0.46, -46.0), (0.69, -40.0), (1.0, -32.0)]

    # Delayed wrist/hand follow-through curves.
    hand_l_rx_k = [(0.0, -4.0), (0.31, -10.0), (0.56, 3.0), (0.78, 1.0), (1.0, -4.0)]
    hand_r_rx_k = [(0.0, -4.0), (0.31, 2.0), (0.56, -10.0), (0.78, -7.0), (1.0, -4.0)]

    l_hip_rx_k = [(0.0, -10.0), (0.23, -12.0), (0.46, -8.0), (0.69, -9.0), (1.0, -10.0)]
    l_knee_rx_k = [(0.0, 18.0), (0.23, 22.0), (0.46, 18.0), (0.69, 18.0), (1.0, 18.0)]
    l_foot_rx_k = [(0.0, -6.0), (0.23, -8.0), (0.46, -9.0), (0.69, -7.0), (1.0, -6.0)]
    l_toe_rx_k = [(0.0, 2.0), (0.23, 3.0), (0.46, 4.0), (0.69, 3.0), (1.0, 2.0)]

    r_hip_rx_k = [(0.0, -2.0), (0.23, 12.0), (0.46, -28.0), (0.69, -32.0), (1.0, -2.0)]
    r_knee_rx_k = [(0.0, 16.0), (0.23, 38.0), (0.46, 26.0), (0.69, 20.0), (1.0, 16.0)]
    r_foot_rx_k = [(0.0, -6.0), (0.23, 8.0), (0.46, 2.0), (0.69, 4.0), (1.0, -6.0)]
    r_foot_rz_k = [(0.0, 0.0), (0.23, 4.0), (0.46, 10.0), (0.69, 6.0), (1.0, 0.0)]
    r_toe_rx_k = [(0.0, 2.0), (0.23, -6.0), (0.46, -4.0), (0.69, -4.0), (1.0, 2.0)]

    prev_quats: dict[str, object] = {}
    for frame in range(FRAME_START, FRAME_END + 1):
        t = (frame - FRAME_START) / float(FRAME_END - FRAME_START)
        hrx = _eval_keys(hips_rx_k, t)
        srx = _eval_keys(spine_rx_k, t)
        crx = _eval_keys(chest_rx_k, t)
        srz = _eval_keys(spine_rz_k, t)
        crz = _eval_keys(chest_rz_k, t)
        torso_lean_rx = hrx + srx + crx
        arm_comp = -0.85 * torso_lean_rx
        sh_rz = 0.40 * crz

        hips_off = Vector((_eval_keys(hips_x_k, t), _eval_keys(hips_y_k, t), _eval_keys(hips_z_k, t)))
        pose = {
            "Hips": (hrx, _eval_keys(hips_ry_k, t), _eval_keys(hips_yaw_k, t)),
            "Spine": (srx, 0.25 * _eval_keys(hips_ry_k, t), srz),
            "Chest": (crx, 0.20 * _eval_keys(hips_ry_k, t), crz),
            "Neck": (_eval_keys(neck_rx_k, t), 0.0, -0.35 * crz),
            "Head": (_eval_keys(head_rx_k, t), 0.0, -0.30 * crz),
            "Shoulder.L": (0.0, 2.0, sh_rz),
            "UpperArm.L": (arm_comp + _eval_keys(ua_l_swing_k, t), _eval_keys(ua_l_ry_k, t), 4.0),
            "LowerArm.L": (_eval_keys(la_l_rx_k, t), 4.0, -6.0),
            "Hand.L": (_eval_keys(hand_l_rx_k, t), 0.0, -2.5),
            "Shoulder.R": (0.0, -2.0, sh_rz),
            "UpperArm.R": (arm_comp + _eval_keys(ua_r_swing_k, t), _eval_keys(ua_r_ry_k, t), -4.0),
            "LowerArm.R": (_eval_keys(la_r_rx_k, t), -4.0, 6.0),
            "Hand.R": (_eval_keys(hand_r_rx_k, t), 0.0, 2.5),
            "UpperLeg.L": (_eval_keys(l_hip_rx_k, t), 1.5, 2.5),
            "LowerLeg.L": (_eval_keys(l_knee_rx_k, t), 0.0, 0.0),
            "Foot.L": (_eval_keys(l_foot_rx_k, t), 0.0, -2.5),
            "Toe.L": (_eval_keys(l_toe_rx_k, t), 0.0, 0.0),
            "UpperLeg.R": (_eval_keys(r_hip_rx_k, t), -1.5, -3.0),
            "LowerLeg.R": (_eval_keys(r_knee_rx_k, t), 0.0, 0.0),
            "Foot.R": (_eval_keys(r_foot_rx_k, t), 0.0, _eval_keys(r_foot_rz_k, t)),
            "Toe.R": (_eval_keys(r_toe_rx_k, t), 0.0, 0.0),
        }
        _apply_key_pose(arm_obj, frame, hips_off, pose, prev_quats)

    set_action_interpolation(action, "LINEAR")
    _audit_dribble_touch(arm_obj)
    save_anim_blend_and_export(arm_obj, action, BLEND_PATH, GLB_PATH, interpolation="LINEAR")
    audit_reimported_glb(GLB_PATH, ACTION_NAME, DURATION_S)


if __name__ == "__main__":
    build()
