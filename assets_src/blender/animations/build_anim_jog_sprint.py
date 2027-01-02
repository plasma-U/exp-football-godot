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
        ang_raw = phase * 2.0 * math.pi
        # Asymmetric gait shaping: brisker push-off & slightly longer airborne swing recovery.
        ang = ang_raw + 0.12 * math.sin(ang_raw)
        stride = math.cos(ang)
        bounce = -math.sin(2.0 * ang - 0.22 * math.pi)
        arm_phase = math.cos(ang - 0.08)
        hand_phase = math.cos(ang - 0.55)

        _reset_root(arm_obj)

        hips_x = 0.018 * math.sin(ang)
        hips_y = 0.0
        hips_z = -0.058 + 0.044 * bounce
        # +Z moves Left (+X) backward and Right (-X) forward.
        hips_rx = 7.5 + 2.0 * bounce
        hips_yaw = -11.5 * stride
        # Natural single-leg stance pelvic drop (Trendelenburg tilt) toward swing hip.
        hips_roll = -4.8 * math.sin(ang)
        spine_rx = 5.0 + 1.4 * bounce
        chest_rx = 4.5
        torso_lean_rx = hips_rx + spine_rx + chest_rx

        # Moderate forward athletic lean (~17 deg combined) with lively counter-rotation.
        rot("Hips", rx=hips_rx, ry=hips_roll, rz=hips_yaw)
        rot("Spine", rx=spine_rx, ry=2.2 * math.sin(ang), rz=8.0 * stride)
        rot("Chest", rx=chest_rx, ry=1.8 * math.sin(ang), rz=11.0 * stride)
        rot("Neck", rx=-6.5, ry=-1.1 * math.sin(ang), rz=-3.2 * stride)
        rot("Head", rx=-7.5, ry=-0.8 * math.sin(ang), rz=-3.2 * stride)

        # Fuller athletic contralateral arm drive with relaxed elbows and wrist lag.
        arm_comp = -0.45 * torso_lean_rx + 8.5
        rot("Shoulder.L", rx=2.4 * arm_phase, ry=2.4 + 1.0 * math.sin(ang), rz=3.8 * arm_phase)
        rot("UpperArm.L", rx=arm_comp + 26.0 * arm_phase, ry=16.5, rz=4.0)
        rot("LowerArm.L", rx=-62.0 + 26.0 * arm_phase, ry=6.0, rz=-13.0 + 5.5 * arm_phase)
        rot("Hand.L", rx=-6.5 + 9.0 * hand_phase, ry=0.0, rz=-3.2 + 4.0 * hand_phase)

        rot("Shoulder.R", rx=-2.4 * arm_phase, ry=-2.4 - 1.0 * math.sin(ang), rz=3.8 * arm_phase)
        rot("UpperArm.R", rx=arm_comp - 26.0 * arm_phase, ry=-16.5, rz=-4.0)
        rot("LowerArm.R", rx=-62.0 - 26.0 * arm_phase, ry=-6.0, rz=13.0 + 5.5 * arm_phase)
        rot("Hand.R", rx=-6.5 - 9.0 * hand_phase, ry=0.0, rz=3.2 - 4.0 * hand_phase)

        # Corrected gait cycle: swing peaks at a = 3*pi/2 (driving forward), stance peaks at a = pi/2.
        for side, a in (("L", ang), ("R", ang + math.pi)):
            sign_x = 1.0 if side == "L" else -1.0
            s = math.cos(a)
            swing = max(0.0, -math.sin(a))
            stance = max(0.0, math.sin(a))
            trail = max(0.0, -s)

            hip_pitch = -7.0 - 37.0 * s - 11.0 * swing  # negative = forward (-Y)
            knee_flex = 16.0 + 72.0 * swing + 16.0 * stance  # peak ~88 deg swing, ~32 deg stance
            foot_neutral = -(hips_rx + hip_pitch + knee_flex)
            foot_pitch = foot_neutral * (1.0 - 0.62 * swing - 0.52 * trail) + (28.0 * trail - 13.0 * swing) * 0.58
            toe_pitch = -22.0 * trail

            rot(f"UpperLeg.{side}", rx=hip_pitch, ry=1.5 * sign_x, rz=2.0 * sign_x)
            rot(f"LowerLeg.{side}", rx=knee_flex, ry=0.0, rz=0.0)
            rot(f"Foot.{side}", rx=foot_pitch, ry=0.0, rz=-1.5 * sign_x)
            rot(f"Toe.{side}", rx=toe_pitch, ry=0.0, rz=0.0)

        # Authentic jog airborne flight phase on push-off peak while grounded during stance.
        jog_flight = 0.040 * max(0.0, bounce - 0.12)
        align_stance_feet_to_floor(arm_obj, Vector((hips_x, hips_y, hips_z)), floor_target_z=0.002, flight_lift_z=jog_flight)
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
    save_anim_blend_and_export(arm_obj, action, JOG_BLEND, JOG_GLB, interpolation="BEZIER")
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
        ang_raw = phase * 2.0 * math.pi
        ang = ang_raw + 0.14 * math.sin(ang_raw)
        stride = math.cos(ang)
        bounce = -math.sin(2.0 * ang - 0.22 * math.pi)
        arm_phase = math.cos(ang - 0.08)
        hand_phase = math.cos(ang - 0.55)

        _reset_root(arm_obj)

        hips_x = 0.019 * math.sin(ang)
        hips_y = 0.0
        hips_z = -0.056 + 0.048 * bounce
        # +Z moves Left (+X) backward and Right (-X) forward.
        hips_rx = 11.5 + 2.6 * bounce
        hips_yaw = -16.5 * stride
        hips_roll = -6.2 * math.sin(ang)
        spine_rx = 8.2 + 2.0 * bounce
        chest_rx = 7.2
        torso_lean_rx = hips_rx + spine_rx + chest_rx

        # Pronounced forward sprint lean (~27 deg combined) with explosive counter-rotation.
        rot("Hips", rx=hips_rx, ry=hips_roll, rz=hips_yaw)
        rot("Spine", rx=spine_rx, ry=2.6 * math.sin(ang), rz=11.5 * stride)
        rot("Chest", rx=chest_rx, ry=2.2 * math.sin(ang), rz=15.0 * stride)
        rot("Neck", rx=-10.2, ry=-1.3 * math.sin(ang), rz=-4.6 * stride)
        rot("Head", rx=-11.2, ry=-1.0 * math.sin(ang), rz=-4.8 * stride)

        # Explosive sprint arm pump: deep elbow backswing, tight forward fold, lively wrist lag.
        arm_comp = -0.45 * torso_lean_rx + 15.0
        rot("Shoulder.L", rx=3.8 * arm_phase, ry=2.6 + 1.3 * math.sin(ang), rz=6.0 * arm_phase)
        rot("UpperArm.L", rx=arm_comp + 42.0 * arm_phase, ry=15.5, rz=3.5)
        rot("LowerArm.L", rx=-80.0 + 30.0 * arm_phase, ry=6.5, rz=-16.0 + 9.5 * arm_phase)
        rot("Hand.L", rx=-8.5 + 11.0 * hand_phase, ry=0.0, rz=-4.2 + 4.8 * hand_phase)

        rot("Shoulder.R", rx=-3.8 * arm_phase, ry=-2.6 - 1.3 * math.sin(ang), rz=6.0 * arm_phase)
        rot("UpperArm.R", rx=arm_comp - 42.0 * arm_phase, ry=-15.5, rz=-3.5)
        rot("LowerArm.R", rx=-80.0 - 30.0 * arm_phase, ry=-6.5, rz=16.0 + 9.5 * arm_phase)
        rot("Hand.R", rx=-8.5 - 11.0 * hand_phase, ry=0.0, rz=4.2 - 4.8 * hand_phase)

        for side, a in (("L", ang), ("R", ang + math.pi)):
            sign_x = 1.0 if side == "L" else -1.0
            s = math.cos(a)
            swing = max(0.0, -math.sin(a))
            stance = max(0.0, math.sin(a))
            trail = max(0.0, -s)

            # High-knee forward drive + explosive rear extension & ~117 deg swing heel recovery.
            hip_pitch = -9.0 - 50.0 * s - 18.0 * swing
            knee_flex = 15.0 + 102.0 * swing + 17.0 * stance
            foot_neutral = -(hips_rx + hip_pitch + knee_flex)
            foot_pitch = foot_neutral * (1.0 - 0.66 * swing - 0.58 * trail) + (32.0 * trail - 15.0 * swing) * 0.62
            toe_pitch = -28.0 * trail

            rot(f"UpperLeg.{side}", rx=hip_pitch, ry=1.5 * sign_x, rz=2.0 * sign_x)
            rot(f"LowerLeg.{side}", rx=knee_flex, ry=0.0, rz=0.0)
            rot(f"Foot.{side}", rx=foot_pitch, ry=0.0, rz=-1.5 * sign_x)
            rot(f"Toe.{side}", rx=toe_pitch, ry=0.0, rz=0.0)

        # Authentic sprint airborne flight phase so players bound explosively instead of skating.
        sprint_flight = 0.074 * max(0.0, bounce - 0.08)
        align_stance_feet_to_floor(arm_obj, Vector((hips_x, hips_y, hips_z)), floor_target_z=0.002, flight_lift_z=sprint_flight)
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
    save_anim_blend_and_export(arm_obj, action, SPRINT_BLEND, SPRINT_GLB, interpolation="BEZIER")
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
