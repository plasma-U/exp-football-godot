"""Author and export 3 goalkeeper save animation-only clips (Stage 2, GK-2).

Idempotent headless Blender 5.3 CLI script:
    "C:\\Program Files\\Blender Foundation\\Blender 5.3\\blender.exe" --background --python assets_src/blender/animations/gk/build_gk_saves.py

Outputs:
    assets_src/blender/animations/gk/gk_dive_low.blend    (GK_DiveLow,    0.68 s, 0..34, non-loop)
    assets_src/blender/animations/gk/gk_dive_high.blend   (GK_DiveHigh,   0.74 s, 0..37, non-loop)
    assets_src/blender/animations/gk/gk_catch_stand.blend (GK_CatchStand, 0.42 s, 0..21, non-loop)
    assets/characters/goalkeeper/animations/gk_dive_low.glb
    assets/characters/goalkeeper/animations/gk_dive_high.glb
    assets/characters/goalkeeper/animations/gk_catch_stand.glb

Note: Base dive clips dive to the RIGHT (-X in Blender). Left-side variants
(GK_DiveLow_L, GK_DiveHigh_L) are generated at runtime via sagittal mirroring.
"""

from __future__ import annotations

import sys
from pathlib import Path
from typing import Dict, Sequence, Tuple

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
    eval_keys,
    keyframe_all_bones,
    prepare_gk_armature_only_scene,
    reset_root,
    save_anim_blend_and_export,
    set_bone_world_delta_location,
    set_bone_world_rot,
)


def build_gk_dive_low() -> None:
    """0.68 s explosive lateral low dive to the right (-X) (frames 0..34 @ 50 fps)."""
    frame_start = 0
    frame_end = 34
    arm_obj, action, boots_obj = prepare_gk_armature_only_scene(
        action_name="GK_DiveLow",
        frame_start=frame_start,
        frame_end=frame_end,
        fps=SCENE_FPS,
        keep_boots_for_audit=True,
    )
    scene = bpy.context.scene
    prev_q: Dict[str, Quaternion] = {}

    def rot(name: str, rx: float = 0.0, ry: float = 0.0, rz: float = 0.0) -> None:
        prev_q[name] = set_bone_world_rot(arm_obj, name, rx, ry, rz, prev_q.get(name))

    curves: Dict[str, Sequence[Tuple[float, float]]] = {
        # Hips drop low & translate laterally to -X; Root stays strictly pinned at (0,0,0).
        "hips_x": [(0.0, 0.0), (0.18, -0.14), (0.44, -0.48), (0.68, -0.44), (1.0, 0.0)],
        "hips_y": [(0.0, 0.0), (0.18, -0.04), (0.44, -0.10), (0.68, -0.08), (1.0, 0.0)],
        "hips_z": [(0.0, -0.065), (0.18, -0.24), (0.44, -0.44), (0.68, -0.48), (1.0, -0.065)],
        # World Y roll negative tilts UP (+Z) torso toward RIGHT (-X) up to ~74 deg total (parent-relative!).
        "hips_ry": [(0.0, 0.0), (0.18, -28.0), (0.44, -70.0), (0.68, -72.0), (1.0, 0.0)],
        "hips_rx": [(0.0, 5.0), (0.18, 8.0), (0.44, 6.0), (0.68, 5.0), (1.0, 5.0)],
        "hips_rz": [(0.0, 0.0), (0.44, 6.0), (1.0, 0.0)],
        "spine_ry": [(0.0, 0.0), (0.44, -4.0), (1.0, 0.0)],
        "chest_ry": [(0.0, 0.0), (0.44, -4.0), (1.0, 0.0)],
        "neck_ry": [(0.0, 0.0), (0.44, 14.0), (1.0, 0.0)],
        "head_ry": [(0.0, 0.0), (0.44, 16.0), (1.0, 0.0)],
        # Parent-relative arm angles: in Chest frame, -Z points toward feet (+X during dive).
        # Rotating +ry (~155-168 deg) swings arms overhead straight out toward the dive corner (-X)!
        "ua_r_ry": [(0.0, 22.0), (0.18, 88.0), (0.44, 164.0), (0.68, 156.0), (1.0, 22.0)],
        "ua_r_rx": [(0.0, -18.0), (0.18, -22.0), (0.44, -12.0), (0.68, -16.0), (1.0, -18.0)],
        "la_r_rx": [(0.0, -72.0), (0.18, -28.0), (0.44, -8.0), (0.68, -12.0), (1.0, -72.0)],
        "ua_l_ry": [(0.0, -22.0), (0.18, 72.0), (0.44, 154.0), (0.68, 146.0), (1.0, -22.0)],
        "ua_l_rx": [(0.0, -18.0), (0.18, -26.0), (0.44, -16.0), (0.68, -20.0), (1.0, -18.0)],
        "la_l_rx": [(0.0, -72.0), (0.18, -32.0), (0.44, -12.0), (0.68, -16.0), (1.0, -72.0)],
        # Parent-relative legs extend back (+X) cleanly behind the diving body.
        "ul_r_ry": [(0.0, 6.0), (0.18, 2.0), (0.44, -8.0), (0.68, -6.0), (1.0, 6.0)],
        "ul_r_rx": [(0.0, -14.0), (0.18, -10.0), (0.44, -4.0), (1.0, -14.0)],
        "ll_r_rx": [(0.0, 26.0), (0.18, 28.0), (0.44, 18.0), (0.68, 24.0), (1.0, 26.0)],
        "ul_l_ry": [(0.0, -6.0), (0.18, -4.0), (0.44, -14.0), (0.68, -12.0), (1.0, -6.0)],
        "ul_l_rx": [(0.0, -14.0), (0.18, -6.0), (0.44, -2.0), (1.0, -14.0)],
        "ll_l_rx": [(0.0, 26.0), (0.18, 18.0), (0.44, 12.0), (0.68, 18.0), (1.0, 26.0)],
    }

    for f in range(frame_start, frame_end + 1):
        scene.frame_set(f)
        t = (f - frame_start) / float(frame_end - frame_start)
        reset_root(arm_obj)

        h_ry = eval_keys(curves["hips_ry"], t)
        h_rx = eval_keys(curves["hips_rx"], t)
        h_rz = eval_keys(curves["hips_rz"], t)
        rot("Hips", rx=h_rx, ry=h_ry, rz=h_rz)
        rot("Spine", rx=2.5, ry=eval_keys(curves["spine_ry"], t), rz=0.0)
        rot("Chest", rx=2.0, ry=eval_keys(curves["chest_ry"], t), rz=0.0)
        rot("Neck", rx=-4.0, ry=eval_keys(curves["neck_ry"], t), rz=0.0)
        rot("Head", rx=-6.0, ry=eval_keys(curves["head_ry"], t), rz=0.0)

        rot("Shoulder.R", rx=-2.0, ry=0.0, rz=0.0)
        rot("UpperArm.R", rx=eval_keys(curves["ua_r_rx"], t), ry=eval_keys(curves["ua_r_ry"], t), rz=0.0)
        rot("LowerArm.R", rx=eval_keys(curves["la_r_rx"], t), ry=0.0, rz=0.0)
        rot("Hand.R", rx=-6.0, ry=0.0, rz=0.0)

        rot("Shoulder.L", rx=-2.0, ry=0.0, rz=0.0)
        rot("UpperArm.L", rx=eval_keys(curves["ua_l_rx"], t), ry=eval_keys(curves["ua_l_ry"], t), rz=0.0)
        rot("LowerArm.L", rx=eval_keys(curves["la_l_rx"], t), ry=0.0, rz=0.0)
        rot("Hand.L", rx=-6.0, ry=0.0, rz=0.0)

        rot("UpperLeg.R", rx=eval_keys(curves["ul_r_rx"], t), ry=eval_keys(curves["ul_r_ry"], t), rz=0.0)
        rot("LowerLeg.R", rx=eval_keys(curves["ll_r_rx"], t), ry=0.0, rz=0.0)
        rot("Foot.R", rx=10.0, ry=0.0, rz=0.0)
        rot("Toe.R", rx=0.0, ry=0.0, rz=0.0)

        rot("UpperLeg.L", rx=eval_keys(curves["ul_l_rx"], t), ry=eval_keys(curves["ul_l_ry"], t), rz=0.0)
        rot("LowerLeg.L", rx=eval_keys(curves["ll_l_rx"], t), ry=0.0, rz=0.0)
        rot("Foot.L", rx=8.0, ry=0.0, rz=0.0)
        rot("Toe.L", rx=0.0, ry=0.0, rz=0.0)

        hips_off = Vector((
            eval_keys(curves["hips_x"], t),
            eval_keys(curves["hips_y"], t),
            eval_keys(curves["hips_z"], t),
        ))
        align_gk_feet_to_floor(arm_obj, hips_off, floor_target_z=0.00, min_allowed_offset_z=-0.52)
        keyframe_all_bones(arm_obj, f)

    metrics = audit_gk_pose_clip(
        arm_obj=arm_obj,
        action_name="GK_DiveLow",
        frame_start=frame_start,
        frame_end=frame_end,
        expected_duration_s=0.68,
        require_loop=False,
        min_boot_z_limit=-0.05,
        knee_flex_check=False,
        boots_obj=boots_obj,
    )
    assert metrics["min_hips_x"] < -0.35, f"GK_DiveLow must dive toward -X, got min_hips_x={metrics['min_hips_x']:.3f}"
    assert metrics["min_hand_r_x"] < -0.95, f"GK_DiveLow Hand.R must reach far -X, got {metrics['min_hand_r_x']:.3f}"
    assert metrics["max_torso_roll_abs_deg"] >= 55.0, (
        f"GK_DiveLow torso roll {metrics['max_torso_roll_abs_deg']:.1f}deg too upright"
    )
    blend_path = SCRIPT_DIR / "gk_dive_low.blend"
    glb_path = GK_ANIM_OUT_DIR / "gk_dive_low.glb"
    save_anim_blend_and_export(arm_obj, action, blend_path, glb_path, interpolation="LINEAR")
    audit_gk_glb(glb_path, "GK_DiveLow", 0.68)


def build_gk_dive_high() -> None:
    """0.74 s powerful airborne upper-corner dive to the right (-X) (frames 0..37 @ 50 fps)."""
    frame_start = 0
    frame_end = 37
    arm_obj, action, boots_obj = prepare_gk_armature_only_scene(
        action_name="GK_DiveHigh",
        frame_start=frame_start,
        frame_end=frame_end,
        fps=SCENE_FPS,
        keep_boots_for_audit=True,
    )
    scene = bpy.context.scene
    prev_q: Dict[str, Quaternion] = {}

    def rot(name: str, rx: float = 0.0, ry: float = 0.0, rz: float = 0.0) -> None:
        prev_q[name] = set_bone_world_rot(arm_obj, name, rx, ry, rz, prev_q.get(name))

    curves: Dict[str, Sequence[Tuple[float, float]]] = {
        "hips_x": [(0.0, 0.0), (0.14, -0.06), (0.42, -0.44), (0.72, -0.36), (1.0, 0.0)],
        "hips_y": [(0.0, 0.0), (0.42, -0.10), (1.0, 0.0)],
        # Quick crouch load at t=0.14 then explosive airborne rise (+0.44 m above rest!) at peak flight.
        "hips_z": [(0.0, -0.065), (0.14, -0.14), (0.42, 0.44), (0.72, -0.12), (1.0, -0.065)],
        # Parent-relative roll tilts UP (+Z) torso toward RIGHT (-X) ~58-64 deg total.
        "hips_ry": [(0.0, 0.0), (0.14, -12.0), (0.42, -56.0), (0.72, -46.0), (1.0, 0.0)],
        "hips_rx": [(0.0, 5.0), (0.14, 10.0), (0.42, 4.0), (0.72, 8.0), (1.0, 5.0)],
        "hips_rz": [(0.0, 0.0), (0.42, 6.0), (1.0, 0.0)],
        "neck_ry": [(0.0, 0.0), (0.42, 12.0), (1.0, 0.0)],
        "head_ry": [(0.0, 0.0), (0.42, 14.0), (1.0, 0.0)],
        # Parent-relative arms stretch sky-high overhead along upper-right dive line (-X, +Z).
        "ua_r_ry": [(0.0, 22.0), (0.14, 60.0), (0.42, 168.0), (0.72, 128.0), (1.0, 22.0)],
        "ua_r_rx": [(0.0, -18.0), (0.14, -20.0), (0.42, -8.0), (0.72, -18.0), (1.0, -18.0)],
        "la_r_rx": [(0.0, -72.0), (0.14, -36.0), (0.42, -6.0), (0.72, -18.0), (1.0, -72.0)],
        "ua_l_ry": [(0.0, -22.0), (0.14, 42.0), (0.42, 152.0), (0.72, 114.0), (1.0, -22.0)],
        "ua_l_rx": [(0.0, -18.0), (0.14, -24.0), (0.42, -14.0), (0.72, -22.0), (1.0, -18.0)],
        "la_l_rx": [(0.0, -72.0), (0.14, -38.0), (0.42, -12.0), (0.72, -20.0), (1.0, -72.0)],
        # Explosive drive legs extending cleanly below & behind (+X).
        "ul_r_ry": [(0.0, 6.0), (0.14, 0.0), (0.42, -6.0), (0.72, -4.0), (1.0, 6.0)],
        "ul_r_rx": [(0.0, -14.0), (0.14, -18.0), (0.42, -4.0), (1.0, -14.0)],
        "ll_r_rx": [(0.0, 26.0), (0.14, 38.0), (0.42, 16.0), (0.72, 26.0), (1.0, 26.0)],
        "ul_l_ry": [(0.0, -6.0), (0.14, -4.0), (0.42, -12.0), (0.72, -8.0), (1.0, -6.0)],
        "ul_l_rx": [(0.0, -14.0), (0.14, -14.0), (0.42, -2.0), (1.0, -14.0)],
        "ll_l_rx": [(0.0, 26.0), (0.14, 32.0), (0.42, 12.0), (0.72, 22.0), (1.0, 26.0)],
    }

    for f in range(frame_start, frame_end + 1):
        scene.frame_set(f)
        t = (f - frame_start) / float(frame_end - frame_start)
        reset_root(arm_obj)

        h_ry = eval_keys(curves["hips_ry"], t)
        h_rx = eval_keys(curves["hips_rx"], t)
        h_rz = eval_keys(curves["hips_rz"], t)
        rot("Hips", rx=h_rx, ry=h_ry, rz=h_rz)
        rot("Spine", rx=2.5, ry=-3.0 * (1.0 - abs(2.0 * t - 1.0)), rz=0.0)
        rot("Chest", rx=2.0, ry=-3.0 * (1.0 - abs(2.0 * t - 1.0)), rz=0.0)
        rot("Neck", rx=-4.0, ry=eval_keys(curves["neck_ry"], t), rz=0.0)
        rot("Head", rx=-6.0, ry=eval_keys(curves["head_ry"], t), rz=0.0)

        rot("Shoulder.R", rx=-2.0, ry=0.0, rz=0.0)
        rot("UpperArm.R", rx=eval_keys(curves["ua_r_rx"], t), ry=eval_keys(curves["ua_r_ry"], t), rz=0.0)
        rot("LowerArm.R", rx=eval_keys(curves["la_r_rx"], t), ry=0.0, rz=0.0)
        rot("Hand.R", rx=-4.0, ry=0.0, rz=0.0)

        rot("Shoulder.L", rx=-2.0, ry=0.0, rz=0.0)
        rot("UpperArm.L", rx=eval_keys(curves["ua_l_rx"], t), ry=eval_keys(curves["ua_l_ry"], t), rz=0.0)
        rot("LowerArm.L", rx=eval_keys(curves["la_l_rx"], t), ry=0.0, rz=0.0)
        rot("Hand.L", rx=-4.0, ry=0.0, rz=0.0)

        rot("UpperLeg.R", rx=eval_keys(curves["ul_r_rx"], t), ry=eval_keys(curves["ul_r_ry"], t), rz=0.0)
        rot("LowerLeg.R", rx=eval_keys(curves["ll_r_rx"], t), ry=0.0, rz=0.0)
        rot("Foot.R", rx=14.0, ry=0.0, rz=0.0)
        rot("Toe.R", rx=0.0, ry=0.0, rz=0.0)

        rot("UpperLeg.L", rx=eval_keys(curves["ul_l_rx"], t), ry=eval_keys(curves["ul_l_ry"], t), rz=0.0)
        rot("LowerLeg.L", rx=eval_keys(curves["ll_l_rx"], t), ry=0.0, rz=0.0)
        rot("Foot.L", rx=12.0, ry=0.0, rz=0.0)
        rot("Toe.L", rx=0.0, ry=0.0, rz=0.0)

        hips_off = Vector((
            eval_keys(curves["hips_x"], t),
            eval_keys(curves["hips_y"], t),
            eval_keys(curves["hips_z"], t),
        ))
        align_gk_feet_to_floor(arm_obj, hips_off, floor_target_z=0.00, min_allowed_offset_z=-0.20)
        keyframe_all_bones(arm_obj, f)

    metrics = audit_gk_pose_clip(
        arm_obj=arm_obj,
        action_name="GK_DiveHigh",
        frame_start=frame_start,
        frame_end=frame_end,
        expected_duration_s=0.74,
        require_loop=False,
        min_boot_z_limit=-0.04,
        knee_flex_check=False,
        boots_obj=boots_obj,
    )
    assert metrics["max_hips_z"] >= 1.25, f"GK_DiveHigh must rise airborne! max_hips_z={metrics['max_hips_z']:.3f}"
    assert metrics["max_hand_r_z"] >= 1.85, (
        f"GK_DiveHigh peak Hand.R Z {metrics['max_hand_r_z']:.3f} < 1.85 m"
    )
    assert metrics["max_torso_roll_abs_deg"] >= 50.0, (
        f"GK_DiveHigh torso roll {metrics['max_torso_roll_abs_deg']:.1f}deg too upright"
    )
    blend_path = SCRIPT_DIR / "gk_dive_high.blend"
    glb_path = GK_ANIM_OUT_DIR / "gk_dive_high.glb"
    save_anim_blend_and_export(arm_obj, action, blend_path, glb_path, interpolation="LINEAR")
    audit_gk_glb(glb_path, "GK_DiveHigh", 0.74)


def build_gk_catch_stand() -> None:
    """0.42 s two-handed scoop/cradle catch absorbing shot into chest (frames 0..21 @ 50 fps)."""
    frame_start = 0
    frame_end = 21
    arm_obj, action, boots_obj = prepare_gk_armature_only_scene(
        action_name="GK_CatchStand",
        frame_start=frame_start,
        frame_end=frame_end,
        fps=SCENE_FPS,
        keep_boots_for_audit=True,
    )
    scene = bpy.context.scene
    prev_q: Dict[str, Quaternion] = {}

    def rot(name: str, rx: float = 0.0, ry: float = 0.0, rz: float = 0.0) -> None:
        prev_q[name] = set_bone_world_rot(arm_obj, name, rx, ry, rz, prev_q.get(name))

    curves: Dict[str, Sequence[Tuple[float, float]]] = {
        "hips_y": [(0.0, 0.0), (0.30, -0.04), (0.65, 0.04), (1.0, 0.0)],
        "hips_z": [(0.0, -0.055), (0.30, -0.068), (0.65, -0.045), (1.0, -0.022)],
        "hips_rx": [(0.0, 5.0), (0.30, 8.0), (0.65, -2.0), (1.0, 2.0)],
        "spine_rx": [(0.0, 3.5), (0.30, 7.0), (0.65, -3.0), (1.0, 1.5)],
        "chest_rx": [(0.0, 3.0), (0.30, 6.0), (0.65, -2.5), (1.0, 1.5)],
        # Both arms reach forward (-Y) at t=0.30, recoil cleanly into chest at t=0.65, settle into GK_HoldIdle.
        "ua_rx": [(0.0, -24.0), (0.30, -78.0), (0.65, -32.0), (1.0, -36.0)],
        "ua_ry_in": [(0.0, 10.0), (0.30, 22.0), (0.65, 18.0), (1.0, 16.0)],
        "la_rx": [(0.0, -70.0), (0.30, -38.0), (0.65, -104.0), (1.0, -86.0)],
        "hand_rx": [(0.0, -8.0), (0.30, -20.0), (0.65, -4.0), (1.0, -6.0)],
        "hip_l_rx": [(0.0, -14.0), (0.30, -16.0), (0.65, -10.0), (1.0, -5.5)],
        "knee_l_rx": [(0.0, 24.0), (0.30, 28.0), (0.65, 18.0), (1.0, 10.0)],
        "hip_r_rx": [(0.0, -10.0), (0.30, -12.0), (0.65, -8.0), (1.0, -5.5)],
        "knee_r_rx": [(0.0, 20.0), (0.30, 24.0), (0.65, 16.0), (1.0, 10.0)],
    }

    for f in range(frame_start, frame_end + 1):
        scene.frame_set(f)
        t = (f - frame_start) / float(frame_end - frame_start)
        reset_root(arm_obj)

        hrx = eval_keys(curves["hips_rx"], t)
        rot("Hips", rx=hrx, ry=0.0, rz=0.0)
        rot("Spine", rx=eval_keys(curves["spine_rx"], t), ry=0.0, rz=0.0)
        rot("Chest", rx=eval_keys(curves["chest_rx"], t), ry=0.0, rz=0.0)
        rot("Neck", rx=-5.0, ry=0.0, rz=0.0)
        rot("Head", rx=-4.0, ry=0.0, rz=0.0)

        ua_rx = eval_keys(curves["ua_rx"], t)
        ua_in = eval_keys(curves["ua_ry_in"], t)
        la_rx = eval_keys(curves["la_rx"], t)
        h_rx = eval_keys(curves["hand_rx"], t)

        # Inward roll for downward arm (-Z): .L uses +ry, .R uses -ry.
        rot("Shoulder.L", rx=-4.0, ry=3.0, rz=-4.0)
        rot("UpperArm.L", rx=ua_rx, ry=ua_in, rz=-16.0)
        rot("LowerArm.L", rx=la_rx, ry=12.0, rz=-24.0)
        rot("Hand.L", rx=h_rx, ry=-10.0, rz=-12.0)

        rot("Shoulder.R", rx=-4.0, ry=-3.0, rz=4.0)
        rot("UpperArm.R", rx=ua_rx, ry=-ua_in, rz=16.0)
        rot("LowerArm.R", rx=la_rx, ry=-12.0, rz=24.0)
        rot("Hand.R", rx=h_rx, ry=10.0, rz=12.0)

        hl = eval_keys(curves["hip_l_rx"], t)
        kl = eval_keys(curves["knee_l_rx"], t)
        rot("UpperLeg.L", rx=hl, ry=-2.5, rz=2.5)
        rot("LowerLeg.L", rx=kl, ry=0.0, rz=0.0)
        rot("Foot.L", rx=-(hrx + hl + kl), ry=0.0, rz=-2.5)
        rot("Toe.L", rx=0.0, ry=0.0, rz=0.0)

        hr = eval_keys(curves["hip_r_rx"], t)
        kr = eval_keys(curves["knee_r_rx"], t)
        rot("UpperLeg.R", rx=hr, ry=2.5, rz=-2.5)
        rot("LowerLeg.R", rx=kr, ry=0.0, rz=0.0)
        rot("Foot.R", rx=-(hrx + hr + kr), ry=0.0, rz=2.5)
        rot("Toe.R", rx=0.0, ry=0.0, rz=0.0)

        hips_off = Vector((0.0, eval_keys(curves["hips_y"], t), eval_keys(curves["hips_z"], t)))
        align_gk_feet_to_floor(arm_obj, hips_off, floor_target_z=0.002)
        keyframe_all_bones(arm_obj, f)

    metrics = audit_gk_pose_clip(
        arm_obj=arm_obj,
        action_name="GK_CatchStand",
        frame_start=frame_start,
        frame_end=frame_end,
        expected_duration_s=0.42,
        require_loop=False,
        min_boot_z_limit=-0.02,
        boots_obj=boots_obj,
    )
    assert metrics["min_hand_mid_y"] < -0.40, (
        f"GK_CatchStand hands must reach forward (-Y), got min_mid_y={metrics['min_hand_mid_y']:.3f}"
    )
    blend_path = SCRIPT_DIR / "gk_catch_stand.blend"
    glb_path = GK_ANIM_OUT_DIR / "gk_catch_stand.glb"
    save_anim_blend_and_export(arm_obj, action, blend_path, glb_path, interpolation="LINEAR")
    audit_gk_glb(glb_path, "GK_CatchStand", 0.42)


def main() -> None:
    build_gk_dive_low()
    build_gk_dive_high()
    build_gk_catch_stand()
    print("GK SAVES COMPLETE: GK_DiveLow, GK_DiveHigh, GK_CatchStand exported and verified.")


if __name__ == "__main__":
    main()
