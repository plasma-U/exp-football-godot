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
        # Double-frequency vertical bounce: lowest at mid-stance (0.35*pi, 1.35*pi), highest at push-off/flight (0.85*pi, 1.85*pi).
        bounce = -math.sin(2.0 * ang - 0.2 * math.pi)
        arm_phase = math.cos(ang - 0.08)
        hand_phase = math.cos(ang - 0.55)

        _reset_root(arm_obj)

        hips_x = 0.016 * math.sin(ang)
        hips_y = 0.0
        hips_z = -0.056 + 0.032 * bounce
        # +Z moves Left (+X) backward and Right (-X) forward.
        hips_rx = 7.5 + 1.5 * bounce
        hips_yaw = -8.0 * stride
        hips_roll = -3.6 * math.sin(ang)
        spine_rx = 5.0 + 1.0 * bounce
        chest_rx = 4.5
        torso_lean_rx = hips_rx + spine_rx + chest_rx

        # Moderate forward athletic lean (~17 deg combined) with proper counter-rotation.
        rot("Hips", rx=hips_rx, ry=hips_roll, rz=hips_yaw)
        rot("Spine", rx=spine_rx, ry=1.4 * math.sin(ang), rz=5.5 * stride)
        rot("Chest", rx=chest_rx, ry=1.1 * math.sin(ang), rz=7.0 * stride)
        rot("Neck", rx=-6.5, ry=-0.7 * math.sin(ang), rz=-2.2 * stride)
        rot("Head", rx=-7.5, ry=-0.5 * math.sin(ang), rz=-2.3 * stride)

        # Natural contralateral arm drive: elbows sweep behind torso and hands stay in a tucked corridor.
        # stride > 0 (L leg forward) => R arm forward (-X), L arm back (+X).
        arm_comp = -0.45 * torso_lean_rx + 8.5
        rot("Shoulder.L", rx=1.4 * arm_phase, ry=2.2, rz=2.5 * arm_phase)
        rot("UpperArm.L", rx=arm_comp + 19.5 * arm_phase, ry=23.5, rz=4.5)
        rot("LowerArm.L", rx=-63.0 + 19.0 * arm_phase, ry=6.5, rz=-12.0 + 4.0 * arm_phase)
        rot("Hand.L", rx=-6.0 + 6.5 * hand_phase, ry=0.0, rz=-3.0 + 3.0 * hand_phase)

        rot("Shoulder.R", rx=-1.4 * arm_phase, ry=-2.2, rz=2.5 * arm_phase)
        rot("UpperArm.R", rx=arm_comp - 19.5 * arm_phase, ry=-23.5, rz=-4.5)
        rot("LowerArm.R", rx=-63.0 - 19.0 * arm_phase, ry=-6.5, rz=12.0 + 4.0 * arm_phase)
        rot("Hand.R", rx=-6.0 - 6.5 * hand_phase, ry=0.0, rz=3.0 - 3.0 * hand_phase)

        # Corrected gait cycle: swing peaks at a = 3*pi/2 (driving forward), stance peaks at a = pi/2.
        for side, a in (("L", ang), ("R", ang + math.pi)):
            sign_x = 1.0 if side == "L" else -1.0
            s = math.cos(a)
            swing = max(0.0, -math.sin(a))
            stance = max(0.0, math.sin(a))
            trail = max(0.0, -s)

            hip_pitch = -6.0 - 30.0 * s - 8.0 * swing  # negative = forward (-Y)
            knee_flex = 16.0 + 62.0 * swing + 14.0 * stance  # peak ~78 deg swing, ~30 deg stance, ~16 deg toe-off
            foot_neutral = -(hips_rx + hip_pitch + knee_flex)
            foot_pitch = foot_neutral * (1.0 - 0.60 * swing - 0.50 * trail) + (24.0 * trail - 12.0 * swing) * 0.55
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
        bounce = -math.sin(2.0 * ang - 0.2 * math.pi)
        arm_phase = math.cos(ang - 0.08)
        hand_phase = math.cos(ang - 0.55)

        _reset_root(arm_obj)

        hips_x = 0.016 * math.sin(ang)
        hips_y = 0.0
        hips_z = -0.058 + 0.042 * bounce
        # +Z moves Left (+X) backward and Right (-X) forward.
        hips_rx = 11.0 + 2.0 * bounce
        hips_yaw = -13.0 * stride
        hips_roll = -4.8 * math.sin(ang)
        spine_rx = 8.0 + 1.5 * bounce
        chest_rx = 7.0
        torso_lean_rx = hips_rx + spine_rx + chest_rx

        # Pronounced forward sprint lean (~26 deg combined) with athletic counter-rotation.
        rot("Hips", rx=hips_rx, ry=hips_roll, rz=hips_yaw)
        rot("Spine", rx=spine_rx, ry=1.8 * math.sin(ang), rz=9.0 * stride)
        rot("Chest", rx=chest_rx, ry=1.4 * math.sin(ang), rz=11.5 * stride)
        rot("Neck", rx=-10.0, ry=-0.9 * math.sin(ang), rz=-3.7 * stride)
        rot("Head", rx=-11.0, ry=-0.7 * math.sin(ang), rz=-3.8 * stride)

        # Athletic sprint arm drive: deep elbow backswing, tight forward fold, tucked hand corridor.
        arm_comp = -0.45 * torso_lean_rx + 15.0
        rot("Shoulder.L", rx=2.6 * arm_phase, ry=2.5, rz=4.5 * arm_phase)
        rot("UpperArm.L", rx=arm_comp + 36.0 * arm_phase, ry=22.5, rz=4.0)
        rot("LowerArm.L", rx=-75.0 + 23.0 * arm_phase, ry=7.0, rz=-15.5 + 8.0 * arm_phase)
        rot("Hand.L", rx=-8.0 + 8.0 * hand_phase, ry=0.0, rz=-4.0 + 3.5 * hand_phase)

        rot("Shoulder.R", rx=-2.6 * arm_phase, ry=-2.5, rz=4.5 * arm_phase)
        rot("UpperArm.R", rx=arm_comp - 36.0 * arm_phase, ry=-22.5, rz=-4.0)
        rot("LowerArm.R", rx=-75.0 - 23.0 * arm_phase, ry=-7.0, rz=15.5 + 8.0 * arm_phase)
        rot("Hand.R", rx=-8.0 - 8.0 * hand_phase, ry=0.0, rz=4.0 - 3.5 * hand_phase)

        for side, a in (("L", ang), ("R", ang + math.pi)):
            sign_x = 1.0 if side == "L" else -1.0
            s = math.cos(a)
            swing = max(0.0, -math.sin(a))
            stance = max(0.0, math.sin(a))
            trail = max(0.0, -s)

            # High-knee forward drive + explosive rear extension & ~105 deg swing heel recovery.
            hip_pitch = -8.0 - 44.0 * s - 14.0 * swing
            knee_flex = 15.0 + 90.0 * swing + 15.0 * stance
            foot_neutral = -(hips_rx + hip_pitch + knee_flex)
            foot_pitch = foot_neutral * (1.0 - 0.65 * swing - 0.55 * trail) + (28.0 * trail - 14.0 * swing) * 0.60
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
