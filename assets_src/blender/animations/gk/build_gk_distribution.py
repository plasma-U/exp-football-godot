"""Author and export 2 goalkeeper distribution animation-only clips (Stage 2, GK-2).

Idempotent headless Blender 5.3 CLI script:
    "C:\\Program Files\\Blender Foundation\\Blender 5.3\\blender.exe" --background --python assets_src/blender/animations/gk/build_gk_distribution.py

Outputs:
    assets_src/blender/animations/gk/gk_throw_pass.blend (GK_ThrowPass, 0.46 s, 0..23, non-loop)
    assets_src/blender/animations/gk/gk_drop_kick.blend  (GK_DropKick,  0.54 s, 0..27, non-loop)
    assets/characters/goalkeeper/animations/gk_throw_pass.glb
    assets/characters/goalkeeper/animations/gk_drop_kick.glb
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
    set_bone_world_rot,
)


def build_gk_throw_pass() -> None:
    """0.46 s athletic sidearm/bowling roll-throw distribution (frames 0..23 @ 50 fps)."""
    frame_start = 0
    frame_end = 23
    arm_obj, action, boots_obj = prepare_gk_armature_only_scene(
        action_name="GK_ThrowPass",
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
        "hips_y": [(0.0, 0.0), (0.25, 0.04), (0.52, -0.06), (1.0, 0.0)],
        "hips_z": [(0.0, -0.025), (0.25, -0.055), (0.52, -0.065), (1.0, -0.025)],
        "hips_rx": [(0.0, 3.0), (0.25, 8.0), (0.52, 12.0), (1.0, 3.0)],
        # +Z yaw rotates front (-Y) toward +X (left), so load right side back with -Z, whip through with +Z.
        "hips_yaw": [(0.0, 0.0), (0.25, -18.0), (0.52, 14.0), (0.76, 10.0), (1.0, 0.0)],
        "spine_rz": [(0.0, 0.0), (0.25, -12.0), (0.52, 10.0), (1.0, 0.0)],
        "chest_rz": [(0.0, 0.0), (0.25, -16.0), (0.52, 14.0), (1.0, 0.0)],
        "spine_rx": [(0.0, 2.0), (0.25, 5.0), (0.52, 7.0), (1.0, 2.0)],
        "chest_rx": [(0.0, 2.0), (0.25, 4.0), (0.52, 6.0), (1.0, 2.0)],
        # Right throwing arm loads far back (+X rot) at t=0.25, whips forward (-X rot) at t=0.52.
        "ua_r_rx": [(0.0, -28.0), (0.25, 58.0), (0.52, -74.0), (0.76, -52.0), (1.0, -18.0)],
        "ua_r_ry": [(0.0, -12.0), (0.25, 22.0), (0.52, 16.0), (1.0, 12.0)],
        "la_r_rx": [(0.0, -78.0), (0.25, -16.0), (0.52, -26.0), (0.76, -42.0), (1.0, -32.0)],
        # Left arm counterbalances cleanly.
        "ua_l_rx": [(0.0, -28.0), (0.25, -36.0), (0.52, 24.0), (1.0, -16.0)],
        "ua_l_ry": [(0.0, 12.0), (0.25, -24.0), (0.52, -28.0), (1.0, -14.0)],
        "la_l_rx": [(0.0, -78.0), (0.25, -34.0), (0.52, -46.0), (1.0, -34.0)],
        # Grounded stride forward with left leg.
        "l_hip_rx": [(0.0, -6.0), (0.25, -14.0), (0.52, -22.0), (1.0, -7.0)],
        "l_knee_rx": [(0.0, 12.0), (0.25, 26.0), (0.52, 34.0), (1.0, 14.0)],
        "r_hip_rx": [(0.0, -6.0), (0.25, 8.0), (0.52, 16.0), (1.0, -7.0)],
        "r_knee_rx": [(0.0, 12.0), (0.25, 18.0), (0.52, 24.0), (1.0, 14.0)],
    }

    for f in range(frame_start, frame_end + 1):
        scene.frame_set(f)
        t = (f - frame_start) / float(frame_end - frame_start)
        reset_root(arm_obj)

        hrx = eval_keys(curves["hips_rx"], t)
        hyaw = eval_keys(curves["hips_yaw"], t)
        crz = eval_keys(curves["chest_rz"], t)
        rot("Hips", rx=hrx, ry=0.0, rz=hyaw)
        rot("Spine", rx=eval_keys(curves["spine_rx"], t), ry=0.0, rz=eval_keys(curves["spine_rz"], t))
        rot("Chest", rx=eval_keys(curves["chest_rx"], t), ry=0.0, rz=crz)
        rot("Neck", rx=-4.0, ry=0.0, rz=-0.4 * crz)
        rot("Head", rx=-4.0, ry=0.0, rz=-0.3 * crz)

        rot("Shoulder.R", rx=0.0, ry=2.0, rz=0.3 * crz)
        rot("UpperArm.R", rx=eval_keys(curves["ua_r_rx"], t), ry=eval_keys(curves["ua_r_ry"], t), rz=-8.0)
        rot("LowerArm.R", rx=eval_keys(curves["la_r_rx"], t), ry=0.0, rz=6.0)
        rot("Hand.R", rx=-10.0, ry=0.0, rz=4.0)

        rot("Shoulder.L", rx=0.0, ry=-2.0, rz=0.3 * crz)
        rot("UpperArm.L", rx=eval_keys(curves["ua_l_rx"], t), ry=eval_keys(curves["ua_l_ry"], t), rz=8.0)
        rot("LowerArm.L", rx=eval_keys(curves["la_l_rx"], t), ry=0.0, rz=-6.0)
        rot("Hand.L", rx=-6.0, ry=0.0, rz=-4.0)

        lh = eval_keys(curves["l_hip_rx"], t)
        lk = eval_keys(curves["l_knee_rx"], t)
        rot("UpperLeg.L", rx=lh, ry=-2.0, rz=2.0)
        rot("LowerLeg.L", rx=lk, ry=0.0, rz=0.0)
        rot("Foot.L", rx=-(hrx + lh + lk), ry=0.0, rz=-2.0)
        rot("Toe.L", rx=0.0, ry=0.0, rz=0.0)

        rh = eval_keys(curves["r_hip_rx"], t)
        rk = eval_keys(curves["r_knee_rx"], t)
        rot("UpperLeg.R", rx=rh, ry=2.0, rz=-2.0)
        rot("LowerLeg.R", rx=rk, ry=0.0, rz=0.0)
        rot("Foot.R", rx=-(hrx + rh + rk), ry=0.0, rz=2.0)
        rot("Toe.R", rx=0.0, ry=0.0, rz=0.0)

        hips_off = Vector((0.0, eval_keys(curves["hips_y"], t), eval_keys(curves["hips_z"], t)))
        align_gk_feet_to_floor(arm_obj, hips_off, floor_target_z=0.002)
        keyframe_all_bones(arm_obj, f)

    audit_gk_pose_clip(
        arm_obj=arm_obj,
        action_name="GK_ThrowPass",
        frame_start=frame_start,
        frame_end=frame_end,
        expected_duration_s=0.46,
        require_loop=False,
        min_boot_z_limit=-0.02,
        boots_obj=boots_obj,
    )
    blend_path = SCRIPT_DIR / "gk_throw_pass.blend"
    glb_path = GK_ANIM_OUT_DIR / "gk_throw_pass.glb"
    save_anim_blend_and_export(arm_obj, action, blend_path, glb_path, interpolation="LINEAR")
    audit_gk_glb(glb_path, "GK_ThrowPass", 0.46)


def build_gk_drop_kick() -> None:
    """0.54 s drop-kick / punt distribution with strong right-foot instep swing (frames 0..27 @ 50 fps)."""
    frame_start = 0
    frame_end = 27
    arm_obj, action, boots_obj = prepare_gk_armature_only_scene(
        action_name="GK_DropKick",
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
        "hips_y": [(0.0, 0.0), (0.28, -0.02), (0.56, -0.04), (1.0, 0.0)],
        "hips_z": [(0.0, -0.025), (0.28, -0.045), (0.56, -0.042), (1.0, -0.025)],
        # Backward lean at impact & high lofted follow-through.
        "hips_rx": [(0.0, 2.0), (0.28, 3.0), (0.56, -8.0), (0.76, -6.0), (1.0, 2.5)],
        "hips_yaw": [(0.0, 0.0), (0.28, -14.0), (0.56, 12.0), (0.76, 14.0), (1.0, 0.0)],
        "spine_rx": [(0.0, 1.5), (0.28, 2.5), (0.56, -8.5), (0.76, -6.0), (1.0, 2.0)],
        "chest_rx": [(0.0, 1.5), (0.28, 2.0), (0.56, -7.5), (0.76, -5.0), (1.0, 1.5)],
        "spine_rz": [(0.0, 0.0), (0.28, 8.0), (0.56, -8.0), (1.0, 0.0)],
        "chest_rz": [(0.0, 0.0), (0.28, 10.0), (0.56, -10.0), (1.0, 0.0)],
        # Hands cradle & release ball forward then open wide for counterbalance.
        "ua_l_rx": [(0.0, -34.0), (0.26, -42.0), (0.56, -14.0), (0.76, 8.0), (1.0, -14.0)],
        "ua_l_ry": [(0.0, 14.0), (0.26, 8.0), (0.56, -34.0), (1.0, -16.0)],
        "la_l_rx": [(0.0, -82.0), (0.26, -52.0), (0.56, -34.0), (1.0, -28.0)],
        "ua_r_rx": [(0.0, -34.0), (0.26, -36.0), (0.56, 12.0), (0.76, -16.0), (1.0, -14.0)],
        "ua_r_ry": [(0.0, -14.0), (0.26, -8.0), (0.56, 32.0), (1.0, 16.0)],
        "la_r_rx": [(0.0, -82.0), (0.26, -46.0), (0.56, -36.0), (1.0, -28.0)],
        # Grounded left plant leg.
        "l_hip_rx": [(0.0, -6.0), (0.28, -10.0), (0.56, -14.0), (1.0, -6.5)],
        "l_knee_rx": [(0.0, 12.0), (0.28, 20.0), (0.56, 22.0), (1.0, 13.0)],
        # Powerful lofted right-foot instep kick.
        "r_hip_rx": [(0.0, -6.0), (0.28, 30.0), (0.56, -44.0), (0.76, -68.0), (1.0, -10.0)],
        "r_knee_rx": [(0.0, 12.0), (0.28, 68.0), (0.56, 18.0), (0.76, 14.0), (1.0, 14.0)],
        "r_foot_rx": [(0.0, -6.0), (0.28, 18.0), (0.56, 32.0), (0.76, 22.0), (1.0, -6.0)],
    }

    for f in range(frame_start, frame_end + 1):
        scene.frame_set(f)
        t = (f - frame_start) / float(frame_end - frame_start)
        reset_root(arm_obj)

        hrx = eval_keys(curves["hips_rx"], t)
        hyaw = eval_keys(curves["hips_yaw"], t)
        crz = eval_keys(curves["chest_rz"], t)
        rot("Hips", rx=hrx, ry=0.0, rz=hyaw)
        rot("Spine", rx=eval_keys(curves["spine_rx"], t), ry=0.0, rz=eval_keys(curves["spine_rz"], t))
        rot("Chest", rx=eval_keys(curves["chest_rx"], t), ry=0.0, rz=crz)
        rot("Neck", rx=-2.0 if t < 0.4 else 7.0, ry=0.0, rz=-0.3 * crz)
        rot("Head", rx=-2.0 if t < 0.4 else 6.0, ry=0.0, rz=-0.2 * crz)

        rot("Shoulder.L", rx=0.0, ry=-2.0, rz=0.3 * crz)
        rot("UpperArm.L", rx=eval_keys(curves["ua_l_rx"], t), ry=eval_keys(curves["ua_l_ry"], t), rz=6.0)
        rot("LowerArm.L", rx=eval_keys(curves["la_l_rx"], t), ry=4.0, rz=-8.0)
        rot("Hand.L", rx=-6.0, ry=0.0, rz=-4.0)

        rot("Shoulder.R", rx=0.0, ry=2.0, rz=0.3 * crz)
        rot("UpperArm.R", rx=eval_keys(curves["ua_r_rx"], t), ry=eval_keys(curves["ua_r_ry"], t), rz=-6.0)
        rot("LowerArm.R", rx=eval_keys(curves["la_r_rx"], t), ry=-4.0, rz=8.0)
        rot("Hand.R", rx=-6.0, ry=0.0, rz=4.0)

        lh = eval_keys(curves["l_hip_rx"], t)
        lk = eval_keys(curves["l_knee_rx"], t)
        rot("UpperLeg.L", rx=lh, ry=-2.0, rz=2.0)
        rot("LowerLeg.L", rx=lk, ry=0.0, rz=0.0)
        rot("Foot.L", rx=-(hrx + lh + lk), ry=0.0, rz=-2.0)
        rot("Toe.L", rx=0.0, ry=0.0, rz=0.0)

        rot("UpperLeg.R", rx=eval_keys(curves["r_hip_rx"], t), ry=2.0, rz=-2.0)
        rot("LowerLeg.R", rx=eval_keys(curves["r_knee_rx"], t), ry=0.0, rz=0.0)
        rot("Foot.R", rx=eval_keys(curves["r_foot_rx"], t), ry=0.0, rz=0.0)
        rot("Toe.R", rx=10.0 if t > 0.35 and t < 0.85 else 0.0, ry=0.0, rz=0.0)

        hips_off = Vector((0.0, eval_keys(curves["hips_y"], t), eval_keys(curves["hips_z"], t)))
        align_gk_feet_to_floor(arm_obj, hips_off, floor_target_z=0.002)
        keyframe_all_bones(arm_obj, f)

    audit_gk_pose_clip(
        arm_obj=arm_obj,
        action_name="GK_DropKick",
        frame_start=frame_start,
        frame_end=frame_end,
        expected_duration_s=0.54,
        require_loop=False,
        min_boot_z_limit=-0.02,
        boots_obj=boots_obj,
    )
    blend_path = SCRIPT_DIR / "gk_drop_kick.blend"
    glb_path = GK_ANIM_OUT_DIR / "gk_drop_kick.glb"
    save_anim_blend_and_export(arm_obj, action, blend_path, glb_path, interpolation="LINEAR")
    audit_gk_glb(glb_path, "GK_DropKick", 0.54)


def main() -> None:
    build_gk_throw_pass()
    build_gk_drop_kick()
    print("GK DISTRIBUTION COMPLETE: GK_ThrowPass, GK_DropKick exported and verified.")


if __name__ == "__main__":
    main()
