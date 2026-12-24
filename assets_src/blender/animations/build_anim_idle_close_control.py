"""Author and export separate Idle and CloseControl animations (Phase V3, Step 001).

Idempotent headless Blender 5.3 CLI script:
    "C:\\Program Files\\Blender Foundation\\Blender 5.3\\blender.exe" --background --python assets_src/blender/animations/build_anim_idle_close_control.py

Outputs:
    assets_src/blender/animations/idle.blend          (Action: Idle, 0 meshes, 22 bones)
    assets_src/blender/animations/close_control.blend (Action: CloseControl, 0 meshes, 22 bones)
    assets/characters/player/animations/idle.glb
    assets/characters/player/animations/close_control.glb

Never modifies assets_src/blender/player_modular.blend or assets/characters/player/player_rig.glb.
"""

from __future__ import annotations

import math
import sys
from pathlib import Path
from typing import Dict

import bpy
from mathutils import Quaternion, Vector

SCRIPT_DIR = Path(__file__).resolve().parent
if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))

from export_anim_glb import (  # noqa: E402
    ANIM_OUT_DIR,
    SCENE_FPS,
    align_stance_feet_to_floor,
    audit_pose_clip,
    audit_reimported_glb,
    enforce_exact_loop_closure,
    keyframe_all_bones,
    prepare_armature_only_scene,
    save_anim_blend_and_export,
    set_bone_world_delta_location,
    set_bone_world_rot,
)

IDLE_BLEND = SCRIPT_DIR / "idle.blend"
IDLE_GLB = ANIM_OUT_DIR / "idle.glb"
CLOSE_BLEND = SCRIPT_DIR / "close_control.blend"
CLOSE_GLB = ANIM_OUT_DIR / "close_control.glb"


def _reset_root(arm_obj: bpy.types.Object) -> None:
    pb = arm_obj.pose.bones["Root"]
    pb.rotation_mode = "QUATERNION"
    pb.location = Vector((0.0, 0.0, 0.0))
    pb.rotation_quaternion = Quaternion((1.0, 0.0, 0.0, 0.0))


def build_idle() -> None:
    """2.00 s seamless athletic ready stance loop (frames 0..100 @ 50 fps)."""
    frame_start = 0
    frame_end = 100
    arm_obj, action, boots_obj = prepare_armature_only_scene(
        action_name="Idle",
        frame_start=frame_start,
        frame_end=frame_end,
        fps=SCENE_FPS,
        keep_boots_for_audit=True,
    )
    scene = bpy.context.scene
    prev_q: Dict[str, Quaternion] = {}

    def rot(name: str, rx: float = 0.0, ry: float = 0.0, rz: float = 0.0) -> None:
        prev_q[name] = set_bone_world_rot(arm_obj, name, rx, ry, rz, prev_q.get(name))

    # Sample every 5 frames + endpoint for smooth breathing curve with exact LINEAR glTF export.
    step_frames = list(range(frame_start, frame_end, 5)) + [frame_end]
    for f in step_frames:
        scene.frame_set(f)
        phase = (f - frame_start) / float(frame_end - frame_start)
        s1 = math.sin(phase * 2.0 * math.pi)
        c1 = math.cos(phase * 2.0 * math.pi)
        s2 = math.sin(phase * 4.0 * math.pi)

        _reset_root(arm_obj)

        # Gentle lateral weight shift and subtle breathing bob.
        hips_x = 0.008 * s1
        hips_y = 0.003 * s2
        hips_z = -0.024 + 0.006 * s1
        hips_yaw = 2.0 * c1
        hips_roll = -1.2 * s1

        rot("Hips", rx=3.5 + 0.6 * s1, ry=hips_roll, rz=hips_yaw)
        rot("Spine", rx=2.5 + 1.0 * s1, ry=0.8 * s1, rz=-1.2 * c1)
        rot("Chest", rx=2.0 + 1.4 * s1, ry=0.5 * s1, rz=-1.0 * c1)
        rot("Neck", rx=-2.5 - 0.8 * s1, ry=-0.4 * s1, rz=0.5 * c1)
        rot("Head", rx=-3.0 - 0.6 * s1, ry=-0.3 * s1, rz=0.3 * c1)

        # Relaxed athletic arm hang brought closer to torso from A-pose.
        rot("Shoulder.L", rx=1.0 * s1, ry=1.5 + 0.8 * s1, rz=0.0)
        rot("UpperArm.L", rx=-4.0 + 2.2 * s1, ry=20.0 + 1.2 * s1, rz=4.0)
        rot("LowerArm.L", rx=-24.0 - 3.0 * s1, ry=4.0, rz=-4.0)
        rot("Hand.L", rx=-3.0, ry=0.0, rz=0.0)

        rot("Shoulder.R", rx=1.0 * s1, ry=-1.5 - 0.8 * s1, rz=0.0)
        rot("UpperArm.R", rx=-3.0 - 2.0 * s1, ry=-20.0 - 1.2 * s1, rz=-4.0)
        rot("LowerArm.R", rx=-26.0 + 2.5 * s1, ry=-4.0, rz=4.0)
        rot("Hand.R", rx=-3.0, ry=0.0, rz=0.0)

        # Slight balanced ready knee softness (negative UpperLeg X = forward, positive LowerLeg X = backward bend).
        knee_flex_l = 12.0 + 1.4 * s1
        knee_flex_r = 12.5 - 1.4 * s1
        rot("UpperLeg.L", rx=-6.5 - 0.7 * s1, ry=1.5, rz=2.0)
        rot("LowerLeg.L", rx=knee_flex_l, ry=0.0, rz=0.0)
        rot("Foot.L", rx=-knee_flex_l + 6.5 + 0.7 * s1, ry=0.0, rz=-2.0)
        rot("Toe.L", rx=0.0, ry=0.0, rz=0.0)

        rot("UpperLeg.R", rx=-6.8 + 0.7 * s1, ry=-1.5, rz=-2.0)
        rot("LowerLeg.R", rx=knee_flex_r, ry=0.0, rz=0.0)
        rot("Foot.R", rx=-knee_flex_r + 6.8 - 0.7 * s1, ry=0.0, rz=2.0)
        rot("Toe.R", rx=0.0, ry=0.0, rz=0.0)

        align_stance_feet_to_floor(arm_obj, Vector((hips_x, hips_y, hips_z)), floor_target_z=0.002)
        keyframe_all_bones(arm_obj, f)

    enforce_exact_loop_closure(arm_obj, frame_start, frame_end)
    audit_pose_clip(
        arm_obj=arm_obj,
        action_name="Idle",
        frame_start=frame_start,
        frame_end=frame_end,
        expected_duration_s=2.00,
        require_contralateral=False,
        min_stride_sweep_m=0.0,
        boots_obj=boots_obj,
    )
    save_anim_blend_and_export(arm_obj, action, IDLE_BLEND, IDLE_GLB, interpolation="LINEAR")
    audit_reimported_glb(IDLE_GLB, "Idle", 2.00)


def build_close_control() -> None:
    """0.42 s seamless 2-step L+R close-control shuffle (frames 0..21 @ 50 fps)."""
    frame_start = 0
    frame_end = 21
    arm_obj, action, boots_obj = prepare_armature_only_scene(
        action_name="CloseControl",
        frame_start=frame_start,
        frame_end=frame_end,
        fps=SCENE_FPS,
        keep_boots_for_audit=True,
    )
    scene = bpy.context.scene
    prev_q: Dict[str, Quaternion] = {}

    def rot(name: str, rx: float = 0.0, ry: float = 0.0, rz: float = 0.0) -> None:
        prev_q[name] = set_bone_world_rot(arm_obj, name, rx, ry, rz, prev_q.get(name))

    # Every single frame at 50 fps gives crisp 0.02 s precision aligned to 0.21 s touch beat.
    for f in range(frame_start, frame_end + 1):
        scene.frame_set(f)
        phase = (f - frame_start) / float(frame_end - frame_start)
        ang = phase * 2.0 * math.pi
        # At phase=0.0 -> L leg forward (cos=1); at phase=0.5 -> R leg forward (cos=-1).
        stride = math.cos(ang)
        bounce = -math.cos(2.0 * ang)  # lowest at contact (0, 0.5), slightly higher mid-step (0.25, 0.75)

        _reset_root(arm_obj)

        hips_x = 0.018 * stride
        hips_y = 0.0
        hips_z = -0.056 + 0.016 * bounce
        hips_yaw = 5.5 * stride
        hips_roll = -2.2 * stride

        # Compact low center of mass with slight forward athletic lean (~8 deg).
        rot("Hips", rx=6.0 + 1.0 * bounce, ry=hips_roll, rz=hips_yaw)
        rot("Spine", rx=4.5, ry=1.0 * stride, rz=-4.0 * stride)
        rot("Chest", rx=3.5, ry=0.8 * stride, rz=-5.0 * stride)
        rot("Neck", rx=-5.0, ry=-0.6 * stride, rz=1.5 * stride)
        rot("Head", rx=-6.0, ry=-0.5 * stride, rz=1.5 * stride)

        # Compact guard arms with balanced contralateral swing:
        # stride > 0 => L leg forward (-Y) => R arm forward (-X), L arm back (+X).
        rot("Shoulder.L", rx=1.0 * stride, ry=2.0, rz=-1.6 * stride)
        rot("UpperArm.L", rx=-6.0 + 10.5 * stride, ry=13.0, rz=7.0)
        rot("LowerArm.L", rx=-43.0 - 6.0 * max(0.0, -stride), ry=5.0, rz=-10.0)
        rot("Hand.L", rx=-6.0, ry=0.0, rz=0.0)

        rot("Shoulder.R", rx=-1.0 * stride, ry=-2.0, rz=-1.6 * stride)
        rot("UpperArm.R", rx=-6.0 - 10.5 * stride, ry=-13.0, rz=-7.0)
        rot("LowerArm.R", rx=-43.0 - 6.0 * max(0.0, stride), ry=-5.0, rz=10.0)
        rot("Hand.R", rx=-6.0, ry=0.0, rz=0.0)

        # Short, low alternating shuffle steps (never hyperextended).
        for side, s in (("L", stride), ("R", -stride)):
            sign_x = 1.0 if side == "L" else -1.0
            # Swing lift peaks mid-swing when moving forward (sin(ang) > 0 for L).
            lift_wave = math.sin(ang) if side == "L" else -math.sin(ang)
            lift = max(0.0, lift_wave)

            hip_pitch = -10.0 - 13.0 * s - 6.0 * lift  # negative = forward (-Y)
            knee_flex = 22.0 + 12.0 * (1.0 - max(0.0, s)) * 0.5 + 16.0 * lift  # always positive = backward bend
            ankle_pitch = -12.0 * lift + 8.0 * max(0.0, -s) - 6.0 * max(0.0, s)
            # Keep stance foot flat on ground by canceling leg tilt when near stance.
            flat_foot = -(hip_pitch + knee_flex)
            foot_pitch = flat_foot * (1.0 - 0.55 * lift) + ankle_pitch * (0.55 * lift)
            toe_pitch = -10.0 * max(0.0, -s)

            rot(f"UpperLeg.{side}", rx=hip_pitch, ry=1.5 * sign_x, rz=3.0 * sign_x)
            rot(f"LowerLeg.{side}", rx=knee_flex, ry=0.0, rz=0.0)
            rot(f"Foot.{side}", rx=foot_pitch, ry=0.0, rz=-2.5 * sign_x)
            rot(f"Toe.{side}", rx=toe_pitch, ry=0.0, rz=0.0)

        align_stance_feet_to_floor(arm_obj, Vector((hips_x, hips_y, hips_z)), floor_target_z=0.002)
        keyframe_all_bones(arm_obj, f)

    enforce_exact_loop_closure(arm_obj, frame_start, frame_end)
    audit_pose_clip(
        arm_obj=arm_obj,
        action_name="CloseControl",
        frame_start=frame_start,
        frame_end=frame_end,
        expected_duration_s=0.42,
        require_contralateral=True,
        min_stride_sweep_m=0.18,
        boots_obj=boots_obj,
    )
    save_anim_blend_and_export(arm_obj, action, CLOSE_BLEND, CLOSE_GLB, interpolation="LINEAR")
    audit_reimported_glb(CLOSE_GLB, "CloseControl", 0.42)


def main() -> None:
    cli_args = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    close_control_only = "--close-control-only" in cli_args
    if not close_control_only:
        build_idle()
    build_close_control()
    if close_control_only:
        print("STEP 001 COMPLETE: CloseControl exported and verified (Idle untouched).")
    else:
        print("STEP 001 COMPLETE: Idle & CloseControl exported and verified.")


if __name__ == "__main__":
    main()
