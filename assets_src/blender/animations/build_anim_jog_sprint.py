"""Author and export separate Jog and Sprint locomotion animations (Phase V3, Step 002).

Idempotent headless Blender 5.3 CLI script:
    "C:\\Program Files\\Blender Foundation\\Blender 5.3\\blender.exe" --background --python assets_src/blender/animations/build_anim_jog_sprint.py

Outputs:
    assets_src/blender/animations/jog.blend    (Action: Jog, 0 meshes, 22 bones)
    assets_src/blender/animations/sprint.blend (Action: Sprint, 0 meshes, 22 bones)
    assets/characters/player/animations/jog.glb
    assets/characters/player/animations/sprint.glb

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
    set_bone_world_rot,
)

JOG_BLEND = SCRIPT_DIR / "jog.blend"
JOG_GLB = ANIM_OUT_DIR / "jog.glb"
SPRINT_BLEND = SCRIPT_DIR / "sprint.blend"
SPRINT_GLB = ANIM_OUT_DIR / "sprint.glb"


def _reset_root(arm_obj: bpy.types.Object) -> None:
    pb = arm_obj.pose.bones["Root"]
    pb.rotation_mode = "QUATERNION"
    pb.location = Vector((0.0, 0.0, 0.0))
    pb.rotation_quaternion = Quaternion((1.0, 0.0, 0.0, 0.0))


def build_jog() -> Dict[str, float]:
    """0.68 s seamless 2-step L+R jog loop (frames 0..34 @ 50 fps, 2 x 0.34 s dribble cadence)."""
    frame_start = 0
    frame_end = 34
    arm_obj, action, boots_obj = prepare_armature_only_scene(
        action_name="Jog",
        frame_start=frame_start,
        frame_end=frame_end,
        fps=SCENE_FPS,
        keep_boots_for_audit=True,
    )
    scene = bpy.context.scene
    prev_q: Dict[str, Quaternion] = {}

    def rot(name: str, rx: float = 0.0, ry: float = 0.0, rz: float = 0.0) -> None:
        prev_q[name] = set_bone_world_rot(arm_obj, name, rx, ry, rz, prev_q.get(name))

    for f in range(frame_start, frame_end + 1):
        scene.frame_set(f)
        phase = (f - frame_start) / float(frame_end - frame_start)
        ang = phase * 2.0 * math.pi
        # Contact beats at phase = 0.0 (L foot forward) and 0.5 (R foot forward).
        stride = math.cos(ang)
        # Double-frequency vertical bounce: lowest at mid-stance (0.125, 0.625), highest at flight (0.375, 0.875).
        bounce = -math.cos(2.0 * ang - 0.35)

        _reset_root(arm_obj)

        hips_x = 0.016 * stride
        hips_y = 0.0
        hips_z = -0.056 + 0.032 * bounce
        hips_yaw = 9.0 * stride
        hips_roll = -3.8 * stride

        # Moderate forward athletic lean (~16 deg combined) with balanced torso twist.
        rot("Hips", rx=7.5 + 1.5 * bounce, ry=hips_roll, rz=hips_yaw)
        rot("Spine", rx=5.0 + 1.0 * bounce, ry=1.5 * stride, rz=-5.2 * stride)
        rot("Chest", rx=4.5, ry=1.2 * stride, rz=-6.2 * stride)
        rot("Neck", rx=-6.5, ry=-0.8 * stride, rz=3.0 * stride)
        rot("Head", rx=-7.5, ry=-0.6 * stride, rz=3.0 * stride)

        # Relaxed elbow bend with balanced contralateral arm swing:
        # stride > 0 (L leg forward) => R arm forward (-X), L arm back (+X).
        rot("Shoulder.L", rx=1.4 * stride, ry=2.0, rz=-2.6 * stride)
        rot("UpperArm.L", rx=-6.0 + 19.0 * stride, ry=14.0, rz=6.0)
        rot("LowerArm.L", rx=-64.0 - 9.0 * max(0.0, -stride), ry=4.0, rz=-6.0)
        rot("Hand.L", rx=-8.0, ry=0.0, rz=0.0)

        rot("Shoulder.R", rx=-1.4 * stride, ry=-2.0, rz=-2.6 * stride)
        rot("UpperArm.R", rx=-6.0 - 19.0 * stride, ry=-14.0, rz=-6.0)
        rot("LowerArm.R", rx=-64.0 - 9.0 * max(0.0, stride), ry=-4.0, rz=6.0)
        rot("Hand.R", rx=-8.0, ry=0.0, rz=0.0)

        for side, s in (("L", stride), ("R", -stride)):
            sign_x = 1.0 if side == "L" else -1.0
            swing_wave = math.sin(ang) if side == "L" else -math.sin(ang)
            lift = max(0.0, swing_wave)
            trail = max(0.0, -s)

            hip_pitch = -4.0 - 32.0 * s - 8.0 * lift  # negative = forward (-Y)
            knee_flex = 16.0 + 54.0 * lift + 24.0 * trail  # strictly positive = backward bend (+Y)
            # Foot dorsiflexion on forward swing/contact, plantarflexion on toe-off.
            foot_neutral = -(hip_pitch + knee_flex)
            foot_pitch = foot_neutral * (1.0 - 0.50 * trail - 0.35 * lift) + (22.0 * trail - 10.0 * lift) * 0.45
            toe_pitch = -18.0 * trail

            rot(f"UpperLeg.{side}", rx=hip_pitch, ry=1.5 * sign_x, rz=2.0 * sign_x)
            rot(f"LowerLeg.{side}", rx=knee_flex, ry=0.0, rz=0.0)
            rot(f"Foot.{side}", rx=foot_pitch, ry=0.0, rz=-1.5 * sign_x)
            rot(f"Toe.{side}", rx=toe_pitch, ry=0.0, rz=0.0)

        align_stance_feet_to_floor(arm_obj, Vector((hips_x, hips_y, hips_z)), floor_target_z=0.002)
        keyframe_all_bones(arm_obj, f)

    enforce_exact_loop_closure(arm_obj, frame_start, frame_end)
    metrics = audit_pose_clip(
        arm_obj=arm_obj,
        action_name="Jog",
        frame_start=frame_start,
        frame_end=frame_end,
        expected_duration_s=0.68,
        require_contralateral=True,
        min_stride_sweep_m=0.55,
        boots_obj=boots_obj,
    )
    save_anim_blend_and_export(arm_obj, action, JOG_BLEND, JOG_GLB, interpolation="LINEAR")
    audit_reimported_glb(JOG_GLB, "Jog", 0.68)
    return metrics


def build_sprint() -> Dict[str, float]:
    """0.46 s seamless 2-step L+R sprint loop (frames 0..23 @ 50 fps, 1 x 0.46 s knock-on beat)."""
    frame_start = 0
    frame_end = 23
    arm_obj, action, boots_obj = prepare_armature_only_scene(
        action_name="Sprint",
        frame_start=frame_start,
        frame_end=frame_end,
        fps=SCENE_FPS,
        keep_boots_for_audit=True,
    )
    scene = bpy.context.scene
    prev_q: Dict[str, Quaternion] = {}

    def rot(name: str, rx: float = 0.0, ry: float = 0.0, rz: float = 0.0) -> None:
        prev_q[name] = set_bone_world_rot(arm_obj, name, rx, ry, rz, prev_q.get(name))

    for f in range(frame_start, frame_end + 1):
        scene.frame_set(f)
        phase = (f - frame_start) / float(frame_end - frame_start)
        ang = phase * 2.0 * math.pi
        stride = math.cos(ang)
        bounce = -math.cos(2.0 * ang - 0.40)

        _reset_root(arm_obj)

        hips_x = 0.020 * stride
        hips_y = 0.0
        hips_z = -0.058 + 0.042 * bounce
        hips_yaw = 14.0 * stride
        hips_roll = -5.0 * stride

        # Pronounced forward sprint lean (~26 deg combined).
        rot("Hips", rx=11.0 + 2.0 * bounce, ry=hips_roll, rz=hips_yaw)
        rot("Spine", rx=8.0 + 1.5 * bounce, ry=2.0 * stride, rz=-11.0 * stride)
        rot("Chest", rx=7.0, ry=1.5 * stride, rz=-13.0 * stride)
        rot("Neck", rx=-10.0, ry=-1.0 * stride, rz=4.5 * stride)
        rot("Head", rx=-11.0, ry=-0.8 * stride, rz=4.5 * stride)

        # Athletic contralateral arm drive (restrained, no flailing).
        rot("Shoulder.L", rx=3.0 * stride, ry=2.5, rz=-5.2 * stride)
        rot("UpperArm.L", rx=-10.0 + 36.0 * stride, ry=12.0, rz=5.0)
        rot("LowerArm.L", rx=-82.0 - 12.0 * max(0.0, -stride), ry=5.0, rz=-8.0)
        rot("Hand.L", rx=-10.0, ry=0.0, rz=0.0)

        rot("Shoulder.R", rx=-3.0 * stride, ry=-2.5, rz=-5.2 * stride)
        rot("UpperArm.R", rx=-10.0 - 36.0 * stride, ry=-12.0, rz=-5.0)
        rot("LowerArm.R", rx=-82.0 - 12.0 * max(0.0, stride), ry=-5.0, rz=8.0)
        rot("Hand.R", rx=-10.0, ry=0.0, rz=0.0)

        for side, s in (("L", stride), ("R", -stride)):
            sign_x = 1.0 if side == "L" else -1.0
            swing_wave = math.sin(ang) if side == "L" else -math.sin(ang)
            lift = max(0.0, swing_wave)
            trail = max(0.0, -s)

            # High-knee forward drive + explosive rear extension & heel recovery.
            hip_pitch = -6.0 - 46.0 * s - 14.0 * lift
            knee_flex = 18.0 + 76.0 * lift + 36.0 * trail
            foot_neutral = -(hip_pitch + knee_flex)
            foot_pitch = foot_neutral * (1.0 - 0.60 * trail - 0.40 * lift) + (28.0 * trail - 14.0 * lift) * 0.55
            toe_pitch = -24.0 * trail

            rot(f"UpperLeg.{side}", rx=hip_pitch, ry=1.5 * sign_x, rz=2.0 * sign_x)
            rot(f"LowerLeg.{side}", rx=knee_flex, ry=0.0, rz=0.0)
            rot(f"Foot.{side}", rx=foot_pitch, ry=0.0, rz=-1.5 * sign_x)
            rot(f"Toe.{side}", rx=toe_pitch, ry=0.0, rz=0.0)

        align_stance_feet_to_floor(arm_obj, Vector((hips_x, hips_y, hips_z)), floor_target_z=0.002)
        keyframe_all_bones(arm_obj, f)

    enforce_exact_loop_closure(arm_obj, frame_start, frame_end)
    metrics = audit_pose_clip(
        arm_obj=arm_obj,
        action_name="Sprint",
        frame_start=frame_start,
        frame_end=frame_end,
        expected_duration_s=0.46,
        require_contralateral=True,
        min_stride_sweep_m=0.85,
        boots_obj=boots_obj,
    )
    save_anim_blend_and_export(arm_obj, action, SPRINT_BLEND, SPRINT_GLB, interpolation="LINEAR")
    audit_reimported_glb(SPRINT_GLB, "Sprint", 0.46)
    return metrics


def _audit_progression(jog_m: Dict[str, float], sprint_m: Dict[str, float]) -> None:
    # Measure CloseControl from its saved .blend for exact cross-clip comparison.
    close_blend = SCRIPT_DIR / "close_control.blend"
    assert close_blend.exists(), "Missing close_control.blend (run Step 001 first)"
    bpy.ops.wm.open_mainfile(filepath=str(close_blend))
    arm = bpy.data.objects["Armature"]
    close_m = audit_pose_clip(
        arm_obj=arm,
        action_name="CloseControl",
        frame_start=0,
        frame_end=21,
        expected_duration_s=0.42,
        require_contralateral=True,
        min_stride_sweep_m=0.18,
        boots_obj=None,
    )

    assert close_m["max_foot_sweep_m"] < jog_m["max_foot_sweep_m"] < sprint_m["max_foot_sweep_m"], (
        f"Stride sweep progression violated: close={close_m['max_foot_sweep_m']:.3f}, "
        f"jog={jog_m['max_foot_sweep_m']:.3f}, sprint={sprint_m['max_foot_sweep_m']:.3f}"
    )
    assert close_m["max_torso_lean_deg"] < jog_m["max_torso_lean_deg"] < sprint_m["max_torso_lean_deg"], (
        f"Torso lean progression violated: close={close_m['max_torso_lean_deg']:.1f}, "
        f"jog={jog_m['max_torso_lean_deg']:.1f}, sprint={sprint_m['max_torso_lean_deg']:.1f}"
    )
    print(
        "[PROGRESSION PASS] "
        f"sweep: {close_m['max_foot_sweep_m']:.3f}m < {jog_m['max_foot_sweep_m']:.3f}m < {sprint_m['max_foot_sweep_m']:.3f}m | "
        f"lean: {close_m['max_torso_lean_deg']:.1f}deg < {jog_m['max_torso_lean_deg']:.1f}deg < {sprint_m['max_torso_lean_deg']:.1f}deg"
    )


def main() -> None:
    jog_m = build_jog()
    sprint_m = build_sprint()
    _audit_progression(jog_m, sprint_m)
    print("STEP 002 COMPLETE: Jog & Sprint exported and progression verified.")


if __name__ == "__main__":
    main()
