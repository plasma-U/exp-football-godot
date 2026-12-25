"""Author and export 3 goalkeeper locomotion animation-only clips (Stage 2, GK-2).

Idempotent headless Blender 5.3 CLI script:
    "C:\\Program Files\\Blender Foundation\\Blender 5.3\\blender.exe" --background --python assets_src/blender/animations/gk/build_gk_locomotion.py

Outputs:
    assets_src/blender/animations/gk/gk_ready_idle.blend   (GK_ReadyIdle,   1.60 s, 0..80, loop)
    assets_src/blender/animations/gk/gk_side_shuffle.blend (GK_SideShuffle, 0.44 s, 0..22, loop)
    assets_src/blender/animations/gk/gk_hold_idle.blend    (GK_HoldIdle,    1.80 s, 0..90, loop)
    assets/characters/goalkeeper/animations/gk_ready_idle.glb
    assets/characters/goalkeeper/animations/gk_side_shuffle.glb
    assets/characters/goalkeeper/animations/gk_hold_idle.glb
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

from export_gk_anim_glb import (  # noqa: E402
    GK_ANIM_OUT_DIR,
    SCENE_FPS,
    align_gk_feet_to_floor,
    audit_gk_glb,
    audit_gk_pose_clip,
    enforce_exact_loop_closure,
    keyframe_all_bones,
    prepare_gk_armature_only_scene,
    reset_root,
    save_anim_blend_and_export,
    set_bone_world_rot,
)


def build_gk_ready_idle() -> None:
    """1.60 s low athletic goalkeeper set stance loop (frames 0..80 @ 50 fps)."""
    frame_start = 0
    frame_end = 80
    arm_obj, action, boots_obj = prepare_gk_armature_only_scene(
        action_name="GK_ReadyIdle",
        frame_start=frame_start,
        frame_end=frame_end,
        fps=SCENE_FPS,
        keep_boots_for_audit=True,
    )
    scene = bpy.context.scene
    prev_q: Dict[str, Quaternion] = {}

    def rot(name: str, rx: float = 0.0, ry: float = 0.0, rz: float = 0.0) -> None:
        prev_q[name] = set_bone_world_rot(arm_obj, name, rx, ry, rz, prev_q.get(name))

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

        reset_root(arm_obj)

        hips_x = 0.010 * s1
        hips_y = 0.004 * s2
        hips_z = -0.065 + 0.010 * s1
        hips_rx = 4.5 + 0.8 * s1
        hips_roll = -1.2 * s1
        hips_yaw = -1.5 * c1
        spine_rx = 4.0 + 1.0 * s1
        chest_rx = 3.5 + 1.2 * s1
        torso_lean_rx = hips_rx + spine_rx + chest_rx  # ~12 deg forward pitch

        rot("Hips", rx=hips_rx, ry=hips_roll, rz=hips_yaw)
        rot("Spine", rx=spine_rx, ry=0.7 * s1, rz=0.9 * c1)
        rot("Chest", rx=chest_rx, ry=0.5 * s1, rz=1.0 * c1)
        rot("Neck", rx=-5.5 - 0.8 * s1, ry=-0.4 * s1, rz=-0.4 * c1)
        rot("Head", rx=-6.0 - 0.7 * s1, ry=-0.3 * s1, rz=-0.4 * c1)

        # Low wide athletic guard arms poised forward at chest/hip height.
        # Downward arm (-Z) rotates toward +X (left outward) with ry < 0, and forward (-Y) with rx < 0.
        arm_comp = -0.45 * torso_lean_rx
        rot("Shoulder.L", rx=-2.0 + 1.0 * s1, ry=-2.0 - 0.8 * s1, rz=2.0)
        rot("UpperArm.L", rx=arm_comp - 18.0 + 2.4 * s_arm, ry=-24.0 - 2.0 * s_arm, rz=10.0)
        rot("LowerArm.L", rx=-72.0 - 4.0 * s_arm, ry=8.0, rz=-14.0)
        rot("Hand.L", rx=-10.0 + 5.0 * s_hand, ry=-6.0, rz=-8.0 + 3.0 * s_hand)

        rot("Shoulder.R", rx=-2.0 + 1.0 * s1, ry=2.0 + 0.8 * s1, rz=-2.0)
        rot("UpperArm.R", rx=arm_comp - 18.0 + 2.4 * s_arm, ry=24.0 + 2.0 * s_arm, rz=-10.0)
        rot("LowerArm.R", rx=-72.0 - 4.0 * s_arm, ry=-8.0, rz=14.0)
        rot("Hand.R", rx=-10.0 + 5.0 * s_hand, ry=6.0, rz=8.0 - 3.0 * s_hand)

        # Wide bent knees (~26 deg total knee flexion) grounded squarely on soles.
        knee_l = 26.0 + 2.0 * s1
        knee_r = 26.0 - 2.0 * s1
        hip_l = -14.0 - 1.0 * s1
        hip_r = -14.0 + 1.0 * s1
        rot("UpperLeg.L", rx=hip_l, ry=-8.0, rz=4.0)
        rot("LowerLeg.L", rx=knee_l, ry=0.0, rz=0.0)
        rot("Foot.L", rx=-(hips_rx + hip_l + knee_l), ry=0.0, rz=-4.0)
        rot("Toe.L", rx=0.0, ry=0.0, rz=0.0)

        rot("UpperLeg.R", rx=hip_r, ry=8.0, rz=-4.0)
        rot("LowerLeg.R", rx=knee_r, ry=0.0, rz=0.0)
        rot("Foot.R", rx=-(hips_rx + hip_r + knee_r), ry=0.0, rz=4.0)
        rot("Toe.R", rx=0.0, ry=0.0, rz=0.0)

        align_gk_feet_to_floor(arm_obj, Vector((hips_x, hips_y, hips_z)), floor_target_z=0.002)
        keyframe_all_bones(arm_obj, f)

    enforce_exact_loop_closure(arm_obj, frame_start, frame_end)
    audit_gk_pose_clip(
        arm_obj=arm_obj,
        action_name="GK_ReadyIdle",
        frame_start=frame_start,
        frame_end=frame_end,
        expected_duration_s=1.60,
        require_loop=True,
        min_boot_z_limit=-0.02,
        min_hand_p2p_deg=3.0,
        boots_obj=boots_obj,
    )
    blend_path = SCRIPT_DIR / "gk_ready_idle.blend"
    glb_path = GK_ANIM_OUT_DIR / "gk_ready_idle.glb"
    save_anim_blend_and_export(arm_obj, action, blend_path, glb_path, interpolation="LINEAR")
    audit_gk_glb(glb_path, "GK_ReadyIdle", 1.60)


def build_gk_side_shuffle() -> None:
    """0.44 s crisp lateral goal-line crab shuffle loop (frames 0..22 @ 50 fps)."""
    frame_start = 0
    frame_end = 22
    arm_obj, action, boots_obj = prepare_gk_armature_only_scene(
        action_name="GK_SideShuffle",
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
        s1 = math.sin(ang)
        c1 = math.cos(ang)
        bounce = -math.sin(2.0 * ang)
        s_hand = math.sin(ang - 0.50)

        reset_root(arm_obj)

        # Keep chest square to shooter (-Y); lateral shift and low center of gravity.
        hips_x = 0.055 * s1
        hips_y = 0.0
        hips_z = -0.095 + 0.022 * bounce
        hips_rx = 5.5 + 1.0 * bounce
        hips_roll = -3.0 * s1
        hips_yaw = 1.5 * c1
        spine_rx = 4.5
        chest_rx = 4.0

        rot("Hips", rx=hips_rx, ry=hips_roll, rz=hips_yaw)
        rot("Spine", rx=spine_rx, ry=1.5 * s1, rz=-1.0 * c1)
        rot("Chest", rx=chest_rx, ry=1.5 * s1, rz=-1.0 * c1)
        rot("Neck", rx=-6.5, ry=-0.8 * s1, rz=0.5 * c1)
        rot("Head", rx=-7.0, ry=-0.7 * s1, rz=0.5 * c1)

        # Compact poised gloves in front with subtle lateral balance sway.
        rot("Shoulder.L", rx=-2.5, ry=-2.0, rz=2.0)
        rot("UpperArm.L", rx=-22.0 + 3.5 * c1, ry=-26.0 - 4.0 * s1, rz=10.0)
        rot("LowerArm.L", rx=-76.0 - 5.0 * bounce, ry=8.0, rz=-16.0)
        rot("Hand.L", rx=-8.0 + 5.0 * s_hand, ry=-6.0, rz=-8.0 + 3.0 * s_hand)

        rot("Shoulder.R", rx=-2.5, ry=2.0, rz=-2.0)
        rot("UpperArm.R", rx=-22.0 - 3.5 * c1, ry=26.0 - 4.0 * s1, rz=-10.0)
        rot("LowerArm.R", rx=-76.0 - 5.0 * bounce, ry=-8.0, rz=16.0)
        rot("Hand.R", rx=-8.0 - 5.0 * s_hand, ry=6.0, rz=8.0 - 3.0 * s_hand)

        # Alternating lateral crab-step abduction & knee flex.
        # Spread legs apart on open phase (s1 > 0 -> L out, R in slightly) and close at center.
        spread_l = 12.0 + 9.0 * max(0.0, s1)
        spread_r = 12.0 + 9.0 * max(0.0, -s1)
        lift_l = max(0.0, c1)
        lift_r = max(0.0, -c1)

        knee_l = 28.0 + 18.0 * lift_l
        hip_l = -15.0 - 9.0 * lift_l
        rot("UpperLeg.L", rx=hip_l, ry=-spread_l, rz=3.0)
        rot("LowerLeg.L", rx=knee_l, ry=0.0, rz=0.0)
        rot("Foot.L", rx=-(hips_rx + hip_l + knee_l) * (1.0 - 0.35 * lift_l), ry=0.0, rz=-3.0)
        rot("Toe.L", rx=-8.0 * lift_l, ry=0.0, rz=0.0)

        knee_r = 28.0 + 18.0 * lift_r
        hip_r = -15.0 - 9.0 * lift_r
        rot("UpperLeg.R", rx=hip_r, ry=spread_r, rz=-3.0)
        rot("LowerLeg.R", rx=knee_r, ry=0.0, rz=0.0)
        rot("Foot.R", rx=-(hips_rx + hip_r + knee_r) * (1.0 - 0.35 * lift_r), ry=0.0, rz=3.0)
        rot("Toe.R", rx=-8.0 * lift_r, ry=0.0, rz=0.0)

        align_gk_feet_to_floor(arm_obj, Vector((hips_x, hips_y, hips_z)), floor_target_z=0.002)
        keyframe_all_bones(arm_obj, f)

    enforce_exact_loop_closure(arm_obj, frame_start, frame_end)
    audit_gk_pose_clip(
        arm_obj=arm_obj,
        action_name="GK_SideShuffle",
        frame_start=frame_start,
        frame_end=frame_end,
        expected_duration_s=0.44,
        require_loop=True,
        min_boot_z_limit=-0.02,
        min_hand_p2p_deg=3.0,
        boots_obj=boots_obj,
    )
    blend_path = SCRIPT_DIR / "gk_side_shuffle.blend"
    glb_path = GK_ANIM_OUT_DIR / "gk_side_shuffle.glb"
    save_anim_blend_and_export(arm_obj, action, blend_path, glb_path, interpolation="LINEAR")
    audit_gk_glb(glb_path, "GK_SideShuffle", 0.44)


def build_gk_hold_idle() -> None:
    """1.80 s upright scanning stance cradling ball with both gloved hands (frames 0..90 @ 50 fps)."""
    frame_start = 0
    frame_end = 90
    arm_obj, action, boots_obj = prepare_gk_armature_only_scene(
        action_name="GK_HoldIdle",
        frame_start=frame_start,
        frame_end=frame_end,
        fps=SCENE_FPS,
        keep_boots_for_audit=True,
    )
    scene = bpy.context.scene
    prev_q: Dict[str, Quaternion] = {}

    def rot(name: str, rx: float = 0.0, ry: float = 0.0, rz: float = 0.0) -> None:
        prev_q[name] = set_bone_world_rot(arm_obj, name, rx, ry, rz, prev_q.get(name))

    step_frames = list(range(frame_start, frame_end, 2)) + [frame_end]
    for f in step_frames:
        scene.frame_set(f)
        phase = (f - frame_start) / float(frame_end - frame_start)
        ang = phase * 2.0 * math.pi
        s1 = math.sin(ang)
        s_breath = math.sin(2.0 * ang)
        s_hand = math.sin(ang - 0.55)

        reset_root(arm_obj)

        hips_x = 0.008 * s1
        hips_y = 0.002 * s_breath
        hips_z = -0.022 + 0.006 * s_breath
        hips_rx = 2.0 + 0.5 * s_breath
        hips_yaw = 2.5 * s1
        spine_rx = 1.5 + 0.8 * s_breath
        chest_rx = 1.5 + 0.8 * s_breath

        rot("Hips", rx=hips_rx, ry=-0.8 * s1, rz=hips_yaw)
        rot("Spine", rx=spine_rx, ry=0.4 * s1, rz=2.0 * s1)
        rot("Chest", rx=chest_rx, ry=0.3 * s1, rz=2.5 * s1)
        # Confident head scan left/right.
        rot("Neck", rx=-2.0 - 0.5 * s_breath, ry=0.0, rz=6.0 * s1)
        rot("Head", rx=-2.5 - 0.5 * s_breath, ry=0.0, rz=9.0 * s1)

        # Cradle a 0.20 m radius ball cleanly in front of chest:
        # UpperArms pitched forward (-Y) and angled slightly inward so Hand.L & Hand.R sit ~0.34-0.40 m apart.
        # Recall: for downward arm (-Z), rot_Y(+a) tilts toward -X (right), rot_Y(-a) tilts toward +X (left).
        # So UpperArm.L (+X side) needs ry > 0 to swing inward toward center!
        rot("Shoulder.L", rx=-3.0 + 0.8 * s_breath, ry=3.0, rz=-4.0)
        rot("UpperArm.L", rx=-36.0 + 2.0 * s_breath, ry=16.0, rz=-16.0)
        rot("LowerArm.L", rx=-86.0 - 3.0 * s_breath, ry=12.0, rz=-24.0)
        rot("Hand.L", rx=-6.0 + 3.5 * s_hand, ry=-10.0, rz=-12.0 + 2.0 * s_hand)

        rot("Shoulder.R", rx=-3.0 + 0.8 * s_breath, ry=-3.0, rz=4.0)
        rot("UpperArm.R", rx=-36.0 + 2.0 * s_breath, ry=-16.0, rz=16.0)
        rot("LowerArm.R", rx=-86.0 - 3.0 * s_breath, ry=-12.0, rz=24.0)
        rot("Hand.R", rx=-6.0 + 3.5 * s_hand, ry=10.0, rz=12.0 - 2.0 * s_hand)

        # Upright balanced stance with soft knees.
        knee_l = 10.0 + 1.0 * s_breath
        knee_r = 10.0 + 1.0 * s_breath
        hip_l = -5.5 - 0.5 * s_breath
        hip_r = -5.5 - 0.5 * s_breath
        rot("UpperLeg.L", rx=hip_l, ry=-2.0, rz=2.0)
        rot("LowerLeg.L", rx=knee_l, ry=0.0, rz=0.0)
        rot("Foot.L", rx=-(hips_rx + hip_l + knee_l), ry=0.0, rz=-2.0)
        rot("Toe.L", rx=0.0, ry=0.0, rz=0.0)

        rot("UpperLeg.R", rx=hip_r, ry=2.0, rz=-2.0)
        rot("LowerLeg.R", rx=knee_r, ry=0.0, rz=0.0)
        rot("Foot.R", rx=-(hips_rx + hip_r + knee_r), ry=0.0, rz=2.0)
        rot("Toe.R", rx=0.0, ry=0.0, rz=0.0)

        align_gk_feet_to_floor(arm_obj, Vector((hips_x, hips_y, hips_z)), floor_target_z=0.002)
        keyframe_all_bones(arm_obj, f)

    enforce_exact_loop_closure(arm_obj, frame_start, frame_end)
    metrics = audit_gk_pose_clip(
        arm_obj=arm_obj,
        action_name="GK_HoldIdle",
        frame_start=frame_start,
        frame_end=frame_end,
        expected_duration_s=1.80,
        require_loop=True,
        min_boot_z_limit=-0.02,
        min_hand_p2p_deg=2.0,
        boots_obj=boots_obj,
    )
    assert 0.28 <= metrics["mid_hand_sep"] <= 0.45, (
        f"GK_HoldIdle hand separation {metrics['mid_hand_sep']:.3f} m outside [0.28, 0.45] m"
    )
    assert metrics["min_hand_mid_y"] < -0.18, (
        f"GK_HoldIdle hands must cradle ball in front (-Y), got min_mid_y={metrics['min_hand_mid_y']:.3f}"
    )
    blend_path = SCRIPT_DIR / "gk_hold_idle.blend"
    glb_path = GK_ANIM_OUT_DIR / "gk_hold_idle.glb"
    save_anim_blend_and_export(arm_obj, action, blend_path, glb_path, interpolation="LINEAR")
    audit_gk_glb(glb_path, "GK_HoldIdle", 1.80)


def main() -> None:
    build_gk_ready_idle()
    build_gk_side_shuffle()
    build_gk_hold_idle()
    print("GK LOCOMOTION COMPLETE: GK_ReadyIdle, GK_SideShuffle, GK_HoldIdle exported and verified.")


if __name__ == "__main__":
    main()
