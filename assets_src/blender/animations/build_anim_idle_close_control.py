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

    # Sample every 2 frames + endpoint for smooth breathing curve with delayed follow-through.
    step_frames = list(range(frame_start, frame_end, 2)) + [frame_end]
    for f in step_frames:
        scene.frame_set(f)
        phase = (f - frame_start) / float(frame_end - frame_start)
        ang = phase * 2.0 * math.pi
        s1 = math.sin(ang)
        c1 = math.cos(ang)
        s2 = math.sin(2.0 * ang)
        s_arm = math.sin(ang - 0.35)
        s_hand = math.sin(ang - 0.70)

        _reset_root(arm_obj)

        # Livelier athletic weight shift and breathing sway (avoids stiff standing-at-attention).
        hips_x = 0.024 * s1
        hips_y = 0.007 * s2
        hips_z = -0.040 + 0.012 * s1
        hips_rx = 4.5 + 1.0 * s1
        hips_yaw = -4.5 * c1
        hips_roll = -2.8 * s1
        spine_rx = 3.0 + 1.4 * s1
        chest_rx = 2.6 + 2.0 * s1
        torso_lean_rx = hips_rx + spine_rx + chest_rx

        rot("Hips", rx=hips_rx, ry=hips_roll, rz=hips_yaw)
        rot("Spine", rx=spine_rx, ry=1.6 * s1, rz=2.6 * c1)
        rot("Chest", rx=chest_rx, ry=1.2 * s1, rz=3.0 * c1)
        rot("Neck", rx=-3.0 - 1.1 * s1, ry=-0.8 * s1, rz=2.0 * s1 - 0.6 * c1)
        rot("Head", rx=-3.4 - 0.9 * s1, ry=-0.5 * s1, rz=3.2 * s1 - 0.7 * c1)

        # Relaxed athletic arm hang compensated for torso lean with delayed breathing follow-through.
        arm_comp = -0.85 * torso_lean_rx
        rot("Shoulder.L", rx=1.0 * s1, ry=2.0 + 1.0 * s1, rz=0.7 * c1)
        rot("UpperArm.L", rx=arm_comp + 2.4 * s_arm, ry=21.0 + 1.5 * s_arm, rz=3.5)
        rot("LowerArm.L", rx=-34.0 - 4.0 * s_arm, ry=4.5, rz=-5.0)
        rot("Hand.L", rx=-4.0 + 3.2 * s_hand, ry=0.0, rz=-2.2 + 1.5 * s_hand)

        rot("Shoulder.R", rx=1.0 * s1, ry=-2.0 - 1.0 * s1, rz=0.7 * c1)
        rot("UpperArm.R", rx=arm_comp + 2.4 * s_arm, ry=-21.0 - 1.5 * s_arm, rz=-3.5)
        rot("LowerArm.R", rx=-36.0 - 4.0 * s_arm, ry=-4.5, rz=5.0)
        rot("Hand.R", rx=-4.0 + 3.2 * s_hand, ry=0.0, rz=2.2 - 1.5 * s_hand)

        # Deeper athletic ready knee flex (negative UpperLeg X = forward, positive LowerLeg X = backward bend).
        knee_flex_l = 17.0 + 1.8 * s1
        knee_flex_r = 18.5 - 1.8 * s1
        rot("UpperLeg.L", rx=-9.0 - 0.9 * s1, ry=1.5, rz=2.2)
        rot("LowerLeg.L", rx=knee_flex_l, ry=0.0, rz=0.0)
        rot("Foot.L", rx=-(hips_rx + (-9.0 - 0.9 * s1) + knee_flex_l), ry=0.0, rz=-2.2)
        rot("Toe.L", rx=0.0, ry=0.0, rz=0.0)

        rot("UpperLeg.R", rx=-9.8 + 0.9 * s1, ry=-1.5, rz=-2.2)
        rot("LowerLeg.R", rx=knee_flex_r, ry=0.0, rz=0.0)
        rot("Foot.R", rx=-(hips_rx + (-9.8 + 0.9 * s1) + knee_flex_r), ry=0.0, rz=2.2)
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
    save_anim_blend_and_export(arm_obj, action, IDLE_BLEND, IDLE_GLB, interpolation="BEZIER")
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
        # Double-frequency vertical bounce: lowest at mid-stance (0.35*pi, 1.35*pi), peaks at push-off (0.85*pi, 1.85*pi).
        bounce = -math.sin(2.0 * ang - 0.2 * math.pi)
        arm_phase = math.cos(ang - 0.08)
        hand_phase = math.cos(ang - 0.55)

        _reset_root(arm_obj)

        # +X = Left (.L); weight shifts over planted stance leg (+sin(ang) peaks at L mid-stance ang=pi/2).
        hips_x = 0.018 * math.sin(ang)
        hips_y = 0.0
        hips_z = -0.056 + 0.015 * bounce
        # +Z moves Left (+X) backward and Right (-X) forward, so stride > 0 (L leg forward) requires hips_yaw < 0.
        hips_rx = 6.0 + 1.2 * bounce
        hips_yaw = -9.0 * stride
        hips_roll = -3.4 * math.sin(ang)
        spine_rx = 4.5
        chest_rx = 3.5
        torso_lean_rx = hips_rx + spine_rx + chest_rx

        # Compact low center of mass with slight forward athletic lean (~14 deg combined) and lively counter-rotation.
        rot("Hips", rx=hips_rx, ry=hips_roll, rz=hips_yaw)
        rot("Spine", rx=spine_rx, ry=1.2 * math.sin(ang), rz=6.0 * stride)
        rot("Chest", rx=chest_rx, ry=0.9 * math.sin(ang), rz=8.0 * stride)
        rot("Neck", rx=-5.0, ry=-0.7 * math.sin(ang), rz=-2.2 * stride)
        rot("Head", rx=-6.0, ry=-0.5 * math.sin(ang), rz=-2.2 * stride)

        # Nimble guard arms with freer swing inside an athletic corridor.
        # stride > 0 => L leg forward (-Y) => R arm forward (-X), L arm back (+X).
        arm_comp = -0.45 * torso_lean_rx
        rot("Shoulder.L", rx=1.6 * arm_phase, ry=2.0, rz=2.4 * arm_phase)
        rot("UpperArm.L", rx=arm_comp + 18.0 * arm_phase, ry=17.0, rz=4.5)
        rot("LowerArm.L", rx=-48.0 + 16.0 * arm_phase, ry=5.5, rz=-11.0)
        rot("Hand.L", rx=-5.5 + 6.5 * hand_phase, ry=0.0, rz=-2.8 + 2.8 * hand_phase)

        rot("Shoulder.R", rx=-1.6 * arm_phase, ry=-2.0, rz=2.4 * arm_phase)
        rot("UpperArm.R", rx=arm_comp - 18.0 * arm_phase, ry=-17.0, rz=-4.5)
        rot("LowerArm.R", rx=-48.0 - 16.0 * arm_phase, ry=-5.5, rz=11.0)
        rot("Hand.R", rx=-5.5 - 6.5 * hand_phase, ry=0.0, rz=2.8 - 2.8 * hand_phase)

        # Corrected gait cycle: swing peaks at a = 3*pi/2 (driving forward toward -Y), stance peaks at a = pi/2.
        for side, a in (("L", ang), ("R", ang + math.pi)):
            sign_x = 1.0 if side == "L" else -1.0
            s = math.cos(a)
            swing = max(0.0, -math.sin(a))
            stance = max(0.0, math.sin(a))
            trail = max(0.0, -s)

            hip_pitch = -12.0 - 20.0 * s - 6.0 * swing  # negative = forward (-Y)
            knee_flex = 18.0 + 36.0 * swing + 12.0 * stance  # peak ~54 deg swing, ~30 deg stance
            ankle_pitch = -12.0 * swing + 16.0 * trail
            flat_foot = -(hips_rx + hip_pitch + knee_flex)
            foot_pitch = flat_foot * (1.0 - 0.65 * swing - 0.45 * trail) + ankle_pitch * 0.55
            toe_pitch = -14.0 * trail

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
    save_anim_blend_and_export(arm_obj, action, CLOSE_BLEND, CLOSE_GLB, interpolation="BEZIER")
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
