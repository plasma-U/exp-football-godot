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


def build() -> None:
    arm_obj, action, _ = prepare_armature_only_scene(
        action_name=ACTION_NAME,
        frame_start=FRAME_START,
        frame_end=FRAME_END,
        fps=SCENE_FPS,
        keep_boots_for_audit=False,
    )

    # Neutral athletic entry/exit pose for smooth OneShot blending over locomotion.
    entry_pose = {
        "Hips": (4.0, 0.0, 0.0),
        "Spine": (4.0, 0.0, 0.0),
        "Chest": (4.0, 0.0, 0.0),
        "Neck": (-3.0, 0.0, 0.0),
        "Head": (-2.0, 0.0, 0.0),
        "Shoulder.L": (0.0, 0.0, -3.0),
        "UpperArm.L": (-10.0, -6.0, 0.0),
        "LowerArm.L": (-28.0, 0.0, 0.0),
        "Hand.L": (0.0, 0.0, 0.0),
        "Shoulder.R": (0.0, 0.0, 3.0),
        "UpperArm.R": (8.0, 6.0, 0.0),
        "LowerArm.R": (-24.0, 0.0, 0.0),
        "Hand.R": (0.0, 0.0, 0.0),
        "UpperLeg.L": (-10.0, 0.0, 2.0),
        "LowerLeg.L": (18.0, 0.0, 0.0),
        "Foot.L": (-6.0, 0.0, 0.0),
        "Toe.L": (2.0, 0.0, 0.0),
        "UpperLeg.R": (-2.0, 0.0, -2.0),
        "LowerLeg.R": (16.0, 0.0, 0.0),
        "Foot.R": (-6.0, 0.0, 0.0),
        "Toe.R": (2.0, 0.0, 0.0),
    }

    # Wind-up: hips drop, torso leans slightly, right foot cocks back to prepare tap.
    windup_pose = {
        "Hips": (5.0, 2.0, -5.0),
        "Spine": (5.0, -1.0, 2.0),
        "Chest": (6.0, -1.0, 4.0),
        "Neck": (-4.0, 0.0, -1.0),
        "Head": (-3.0, 0.0, -1.0),
        "Shoulder.L": (0.0, 0.0, -4.0),
        "UpperArm.L": (-22.0, -8.0, 0.0),
        "LowerArm.L": (-38.0, 0.0, 0.0),
        "Hand.L": (0.0, 0.0, 0.0),
        "Shoulder.R": (0.0, 0.0, 4.0),
        "UpperArm.R": (18.0, 8.0, 0.0),
        "LowerArm.R": (-28.0, 0.0, 0.0),
        "Hand.R": (0.0, 0.0, 0.0),
        "UpperLeg.L": (-12.0, 0.0, 3.0),
        "LowerLeg.L": (22.0, 0.0, 0.0),
        "Foot.L": (-8.0, 0.0, 0.0),
        "Toe.L": (4.0, 0.0, 0.0),
        "UpperLeg.R": (12.0, 0.0, -4.0),
        "LowerLeg.R": (36.0, 0.0, 0.0),
        "Foot.R": (8.0, 0.0, 4.0),
        "Toe.R": (-6.0, 0.0, 0.0),
    }

    # Contact peak (t = 0.12 s): right foot punches forward into crisp dribble push.
    contact_pose = {
        "Hips": (6.0, -2.0, 4.0),
        "Spine": (6.0, 1.0, -2.0),
        "Chest": (6.0, 1.0, -4.0),
        "Neck": (-5.0, 0.0, 1.0),
        "Head": (-4.0, 0.0, 1.0),
        "Shoulder.L": (0.0, 0.0, -5.0),
        "UpperArm.L": (-28.0, -9.0, 0.0),
        "LowerArm.L": (-44.0, 0.0, 0.0),
        "Hand.L": (0.0, 0.0, 0.0),
        "Shoulder.R": (0.0, 0.0, 5.0),
        "UpperArm.R": (24.0, 9.0, 0.0),
        "LowerArm.R": (-32.0, 0.0, 0.0),
        "Hand.R": (0.0, 0.0, 0.0),
        "UpperLeg.L": (-7.0, 0.0, 3.0),
        "LowerLeg.L": (18.0, 0.0, 0.0),
        "Foot.L": (-9.0, 0.0, 0.0),
        "Toe.L": (4.0, 0.0, 0.0),
        "UpperLeg.R": (-28.0, 0.0, -3.0),
        "LowerLeg.R": (26.0, 0.0, 0.0),
        "Foot.R": (2.0, 0.0, 10.0),
        "Toe.R": (-4.0, 0.0, 0.0),
    }

    # Follow-through (t = 0.18 s): brief extension after pushing the ball forward.
    follow_pose = {
        "Hips": (5.0, -1.0, 3.0),
        "Spine": (5.0, 1.0, -1.0),
        "Chest": (5.0, 1.0, -2.0),
        "Neck": (-4.0, 0.0, 0.0),
        "Head": (-3.0, 0.0, 0.0),
        "Shoulder.L": (0.0, 0.0, -4.0),
        "UpperArm.L": (-20.0, -7.0, 0.0),
        "LowerArm.L": (-36.0, 0.0, 0.0),
        "Hand.L": (0.0, 0.0, 0.0),
        "Shoulder.R": (0.0, 0.0, 4.0),
        "UpperArm.R": (16.0, 7.0, 0.0),
        "LowerArm.R": (-28.0, 0.0, 0.0),
        "Hand.R": (0.0, 0.0, 0.0),
        "UpperLeg.L": (-9.0, 0.0, 2.0),
        "LowerLeg.L": (18.0, 0.0, 0.0),
        "Foot.L": (-7.0, 0.0, 0.0),
        "Toe.L": (3.0, 0.0, 0.0),
        "UpperLeg.R": (-32.0, 0.0, -2.0),
        "LowerLeg.R": (22.0, 0.0, 0.0),
        "Foot.R": (4.0, 0.0, 6.0),
        "Toe.R": (-4.0, 0.0, 0.0),
    }

    keyframes = [
        (0, Vector((0.0, 0.0, -0.020)), entry_pose),
        (3, Vector((0.0, 0.0, -0.030)), windup_pose),
        (6, Vector((0.0, -0.015, -0.020)), contact_pose),
        (9, Vector((0.0, -0.010, -0.018)), follow_pose),
        (13, Vector((0.0, 0.0, -0.020)), entry_pose),
    ]

    prev_quats: dict[str, object] = {}
    for frame, hips_off, pose in keyframes:
        _apply_key_pose(arm_obj, frame, hips_off, pose, prev_quats)

    set_action_interpolation(action, "LINEAR")
    _audit_dribble_touch(arm_obj)
    save_anim_blend_and_export(arm_obj, action, BLEND_PATH, GLB_PATH, interpolation="LINEAR")
    audit_reimported_glb(GLB_PATH, ACTION_NAME, DURATION_S)


if __name__ == "__main__":
    build()
