"""Author and export 3 extended goalkeeper animation-only clips.

Idempotent headless Blender 5.3 CLI script:
    "C:\\Program Files\\Blender Foundation\\Blender 5.3\\blender.exe" --background --python assets_src/blender/animations/gk/build_gk_ext.py

Outputs:
    assets_src/blender/animations/gk/gk_punch_clear.blend    -> assets/characters/goalkeeper/animations/gk_punch_clear.glb
    assets_src/blender/animations/gk/gk_recover_getup.blend  -> assets/characters/goalkeeper/animations/gk_recover_getup.glb
    assets_src/blender/animations/gk/gk_smother_low.blend    -> assets/characters/goalkeeper/animations/gk_smother_low.glb

Never modifies goalkeeper_modular.blend, existing .glb files, GDScript, or scenes.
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
    audit_gk_glb,
    audit_gk_pose_clip,
    compute_gk_boot_min_z,
    eval_keys,
    keyframe_all_bones,
    prepare_gk_armature_only_scene,
    reset_root,
    save_anim_blend_and_export,
    set_bone_world_delta_location,
    set_bone_world_rot,
    smooth_action_curves,
)


def _align_gk_boots_to_floor(
    arm_obj: bpy.types.Object,
    boots_obj: bpy.types.Object,
    hips_world_offset: Vector,
    floor_target_z: float = 0.005,
    min_allowed_offset_z: float = -0.82,
) -> float:
    set_bone_world_delta_location(arm_obj, "Hips", hips_world_offset)
    bpy.context.view_layer.update()
    lowest = compute_gk_boot_min_z(arm_obj, boots_obj)
    if lowest < floor_target_z:
        shift = floor_target_z - lowest
        new_z = max(min_allowed_offset_z, hips_world_offset.z + shift)
        set_bone_world_delta_location(
            arm_obj,
            "Hips",
            Vector((hips_world_offset.x, hips_world_offset.y, new_z)),
        )
        bpy.context.view_layer.update()
        return shift
    return 0.0


def _clamp_gk_floor_after_smooth(
    arm_obj: bpy.types.Object,
    boots_obj: bpy.types.Object,
    frame_start: int,
    frame_end: int,
    floor_target_z: float = 0.003,
) -> None:
    scene = bpy.context.scene
    hips_bone = arm_obj.data.bones["Hips"]
    hips_pb = arm_obj.pose.bones["Hips"]
    rest_inv = hips_bone.matrix_local.to_3x3().inverted()
    for f in range(frame_start, frame_end + 1):
        scene.frame_set(f)
        bpy.context.view_layer.update()
        lowest = compute_gk_boot_min_z(arm_obj, boots_obj)
        if lowest < floor_target_z:
            shift = floor_target_z - lowest
            hips_pb.location = hips_pb.location + (rest_inv @ Vector((0.0, 0.0, shift)))
            hips_pb.keyframe_insert(data_path="location", frame=f, group="Hips")
            bpy.context.view_layer.update()


def build_gk_punch_clear() -> None:
    """0.50 s explosive leap (hipsZ +0.34 m) + high overhead double/right fist punch + landing."""
    action_name = "GK_PunchClear"
    duration_s = 0.50
    frame_start, frame_end = 0, 25  # 25 / 50 fps = 0.50 s
    lock_punch = round(0.44 * frame_end)  # frame 11

    arm_obj, action, boots_obj = prepare_gk_armature_only_scene(
        action_name, frame_start, frame_end, fps=SCENE_FPS, keep_boots_for_audit=True
    )
    scene = bpy.context.scene
    prev_q: Dict[str, Quaternion] = {}

    def rot(name: str, rx: float = 0.0, ry: float = 0.0, rz: float = 0.0) -> None:
        prev_q[name] = set_bone_world_rot(arm_obj, name, rx, ry, rz, prev_q.get(name))

    curves: Dict[str, Sequence[Tuple[float, float]]] = {
        "hips_y": [(0.00, 0.0), (0.14, 0.02), (0.44, -0.06), (0.78, -0.03), (1.00, 0.0)],
        # Crouch (-0.16 m) -> leap apex (+0.34 m above rest) -> cushioned landing (-0.14 m) -> ready.
        "hips_z": [(0.00, -0.045), (0.14, -0.16), (0.30, 0.14), (0.44, 0.34), (0.60, 0.20), (0.78, -0.14), (1.00, -0.045)],
        "hips_rx": [(0.00, 4.0), (0.14, 10.0), (0.44, -3.0), (0.78, 8.0), (1.00, 4.0)],
        "spine_rx": [(0.00, 2.5), (0.14, 7.0), (0.44, -4.0), (0.78, 5.5), (1.00, 2.5)],
        "chest_rx": [(0.00, 2.5), (0.14, 6.0), (0.44, -4.0), (0.78, 5.0), (1.00, 2.5)],
        "neck_rx": [(0.00, -3.0), (0.14, -10.0), (0.44, -14.0), (0.78, -6.0), (1.00, -3.0)],
        "head_rx": [(0.00, -3.0), (0.14, -10.0), (0.44, -12.0), (0.78, -5.0), (1.00, -3.0)],
        # Right fist punches straight overhead sky-high; left fist drives high-forward for double-fist clear!
        "ua_r_rx": [(0.00, -24.0), (0.14, -22.0), (0.44, -162.0), (0.68, -96.0), (1.00, -24.0)],
        "ua_r_ry": [(0.00, 12.0), (0.14, 10.0), (0.44, 16.0), (0.68, 18.0), (1.00, 12.0)],
        "la_r_rx": [(0.00, -68.0), (0.14, -84.0), (0.44, -12.0), (0.68, -42.0), (1.00, -68.0)],
        "ua_l_rx": [(0.00, -24.0), (0.14, -20.0), (0.44, -146.0), (0.68, -86.0), (1.00, -24.0)],
        "ua_l_ry": [(0.00, -12.0), (0.14, -10.0), (0.44, -18.0), (0.68, -18.0), (1.00, -12.0)],
        "la_l_rx": [(0.00, -68.0), (0.14, -82.0), (0.44, -20.0), (0.68, -46.0), (1.00, -68.0)],
        # Drive left knee high defensively on leap, land athletically!
        "l_hip_rx": [(0.00, -12.0), (0.14, -36.0), (0.44, -56.0), (0.78, -34.0), (1.00, -12.0)],
        "l_knee_rx": [(0.00, 22.0), (0.14, 62.0), (0.44, 92.0), (0.78, 58.0), (1.00, 22.0)],
        "r_hip_rx": [(0.00, -10.0), (0.14, -34.0), (0.44, 4.0), (0.78, -30.0), (1.00, -10.0)],
        "r_knee_rx": [(0.00, 18.0), (0.14, 58.0), (0.44, 24.0), (0.78, 52.0), (1.00, 18.0)],
    }

    for f in range(frame_start, frame_end + 1):
        scene.frame_set(f)
        t = f / float(frame_end)
        reset_root(arm_obj)

        hrx = eval_keys(curves["hips_rx"], t)
        rot("Hips", rx=hrx)
        rot("Spine", rx=eval_keys(curves["spine_rx"], t))
        rot("Chest", rx=eval_keys(curves["chest_rx"], t))
        rot("Neck", rx=eval_keys(curves["neck_rx"], t))
        rot("Head", rx=eval_keys(curves["head_rx"], t))

        rot("Shoulder.R", rx=-6.0, ry=-2.0)
        rot("UpperArm.R", rx=eval_keys(curves["ua_r_rx"], t), ry=eval_keys(curves["ua_r_ry"], t), rz=4.0)
        rot("LowerArm.R", rx=eval_keys(curves["la_r_rx"], t), ry=-4.0, rz=4.0)
        rot("Hand.R", rx=-10.0)

        rot("Shoulder.L", rx=-6.0, ry=2.0)
        rot("UpperArm.L", rx=eval_keys(curves["ua_l_rx"], t), ry=eval_keys(curves["ua_l_ry"], t), rz=-4.0)
        rot("LowerArm.L", rx=eval_keys(curves["la_l_rx"], t), ry=4.0, rz=-4.0)
        rot("Hand.L", rx=-10.0)

        hz = eval_keys(curves["hips_z"], t)
        air_factor = max(0.0, min(1.0, (hz - 0.04) / 0.25))

        lh = eval_keys(curves["l_hip_rx"], t)
        lk = eval_keys(curves["l_knee_rx"], t)
        rot("UpperLeg.L", rx=lh, ry=-2.0, rz=2.5)
        rot("LowerLeg.L", rx=lk)
        rot("Foot.L", rx=-(hrx + lh + lk) * (1.0 - air_factor) + 20.0 * air_factor, rz=-2.5)
        rot("Toe.L")

        rh = eval_keys(curves["r_hip_rx"], t)
        rk = eval_keys(curves["r_knee_rx"], t)
        rot("UpperLeg.R", rx=rh, ry=2.0, rz=-2.5)
        rot("LowerLeg.R", rx=rk)
        rot("Foot.R", rx=-(hrx + rh + rk) * (1.0 - air_factor) + 24.0 * air_factor, rz=2.5)
        rot("Toe.R")

        hips_off = Vector((0.0, eval_keys(curves["hips_y"], t), hz))
        _align_gk_boots_to_floor(arm_obj, boots_obj, hips_off, floor_target_z=0.005)
        keyframe_all_bones(arm_obj, f)

    smooth_action_curves(arm_obj, action, frame_start, frame_end, looping=False, strength=0.30, lock_frames=[lock_punch])
    _clamp_gk_floor_after_smooth(arm_obj, boots_obj, frame_start, frame_end, floor_target_z=0.003)

    m = audit_gk_pose_clip(
        arm_obj, action_name, frame_start, frame_end, duration_s,
        require_loop=False, min_boot_z_limit=0.002, boots_obj=boots_obj,
    )
    assert m["max_hips_z"] >= 1.24, f"GK_PunchClear leap too low: max_hips_z={m['max_hips_z']:.3f}m"
    assert m["max_hand_r_z"] >= 2.15, f"GK_PunchClear right fist too low: max_hand_r_z={m['max_hand_r_z']:.3f}m"
    assert m["max_hand_l_z"] >= 2.05, f"GK_PunchClear left fist too low: max_hand_l_z={m['max_hand_l_z']:.3f}m"

    blend_path = SCRIPT_DIR / "gk_punch_clear.blend"
    glb_path = GK_ANIM_OUT_DIR / "gk_punch_clear.glb"
    save_anim_blend_and_export(arm_obj, action, blend_path, glb_path, interpolation="BEZIER")
    audit_gk_glb(glb_path, action_name, duration_s)


def build_gk_recover_getup() -> None:
    """0.46 s smooth turf-to-feet push-up recovery from low dive pose (roll ≈ -70 deg, hipsZ ≈ 0.36 m) to GK_ReadyIdle."""
    action_name = "GK_RecoverGetup"
    duration_s = 0.46
    frame_start, frame_end = 0, 23  # 23 / 50 fps = 0.46 s
    lock_push = round(0.42 * frame_end)  # frame 10

    arm_obj, action, boots_obj = prepare_gk_armature_only_scene(
        action_name, frame_start, frame_end, fps=SCENE_FPS, keep_boots_for_audit=True
    )
    scene = bpy.context.scene
    hips_rest_z = arm_obj.data.bones["Hips"].head_local.z
    start_hips_off = 0.36 - hips_rest_z
    prev_q: Dict[str, Quaternion] = {}

    def rot(name: str, rx: float = 0.0, ry: float = 0.0, rz: float = 0.0) -> None:
        prev_q[name] = set_bone_world_rot(arm_obj, name, rx, ry, rz, prev_q.get(name))

    curves: Dict[str, Sequence[Tuple[float, float]]] = {
        "hips_x": [(0.00, -0.44), (0.18, -0.35), (0.35, -0.24), (0.70, -0.06), (1.00, 0.0)],
        "hips_y": [(0.00, -0.08), (0.18, -0.06), (0.35, -0.04), (0.70, -0.01), (1.00, 0.0)],
        # Keep hips_z elevated comfortably through the supine-to-crouch pivot (>= 0.52 m by t=0.35).
        "hips_z": [
            (0.00, start_hips_off),
            (0.18, 0.48 - hips_rest_z),
            (0.35, 0.60 - hips_rest_z),
            (0.55, 0.78 - hips_rest_z),
            (0.75, -0.12),
            (1.00, -0.055),
        ],
        # Start rolled onto right hip (-76 deg) -> push up via knee/hand -> upright ready!
        "hips_ry": [(0.00, -76.0), (0.35, -36.0), (0.68, -10.0), (1.00, 0.0)],
        "hips_rx": [(0.00, 5.0), (0.35, 14.0), (0.68, 10.0), (1.00, 5.0)],
        "hips_rz": [(0.00, 4.0), (0.35, 6.0), (1.00, 0.0)],
        "spine_rx": [(0.00, 2.5), (0.35, 9.0), (0.68, 6.0), (1.00, 3.5)],
        "spine_ry": [(0.00, -3.0), (0.35, -2.0), (1.00, 0.0)],
        "chest_rx": [(0.00, 2.0), (0.35, 8.0), (0.68, 5.0), (1.00, 3.0)],
        "chest_ry": [(0.00, -3.0), (0.35, -2.0), (1.00, 0.0)],
        "neck_rx": [(0.00, -4.0), (0.35, -8.0), (1.00, -5.0)],
        "neck_ry": [(0.00, 16.0), (0.35, 8.0), (1.00, 0.0)],
        "head_rx": [(0.00, -6.0), (0.35, -8.0), (1.00, -4.0)],
        "head_ry": [(0.00, 18.0), (0.35, 9.0), (1.00, 0.0)],
        # Right hand braces down pushing off turf; left arm pulls forward to drive up!
        "ua_r_ry": [(0.00, 118.0), (0.35, 58.0), (0.70, 26.0), (1.00, 18.0)],
        "ua_r_rx": [(0.00, -24.0), (0.35, -36.0), (0.70, -24.0), (1.00, -22.0)],
        "la_r_rx": [(0.00, -28.0), (0.35, -20.0), (0.70, -54.0), (1.00, -68.0)],
        "ua_l_ry": [(0.00, 92.0), (0.35, 36.0), (0.70, -10.0), (1.00, -18.0)],
        "ua_l_rx": [(0.00, -28.0), (0.35, -42.0), (0.70, -26.0), (1.00, -22.0)],
        "la_l_rx": [(0.00, -34.0), (0.35, -52.0), (0.70, -64.0), (1.00, -68.0)],
        # Staggered push-up knees transitioning cleanly into GK_ReadyIdle stance.
        "ul_r_rx": [(0.00, -12.0), (0.35, -34.0), (0.70, -22.0), (1.00, -12.0)],
        "ul_r_ry": [(0.00, -10.0), (0.35, -2.0), (1.00, 4.0)],
        "ll_r_rx": [(0.00, 26.0), (0.35, 68.0), (0.70, 42.0), (1.00, 22.0)],
        "ul_l_rx": [(0.00, -26.0), (0.35, -52.0), (0.70, -28.0), (1.00, -14.0)],
        "ul_l_ry": [(0.00, -22.0), (0.35, -10.0), (1.00, -4.0)],
        "ll_l_rx": [(0.00, 52.0), (0.35, 86.0), (0.70, 48.0), (1.00, 24.0)],
    }

    for f in range(frame_start, frame_end + 1):
        scene.frame_set(f)
        t = f / float(frame_end)
        reset_root(arm_obj)

        hrx = eval_keys(curves["hips_rx"], t)
        hry = eval_keys(curves["hips_ry"], t)
        rot("Hips", rx=hrx, ry=hry, rz=eval_keys(curves["hips_rz"], t))
        rot("Spine", rx=eval_keys(curves["spine_rx"], t), ry=eval_keys(curves["spine_ry"], t))
        rot("Chest", rx=eval_keys(curves["chest_rx"], t), ry=eval_keys(curves["chest_ry"], t))
        rot("Neck", rx=eval_keys(curves["neck_rx"], t), ry=eval_keys(curves["neck_ry"], t))
        rot("Head", rx=eval_keys(curves["head_rx"], t), ry=eval_keys(curves["head_ry"], t))

        rot("Shoulder.R", rx=-2.0, ry=0.0)
        rot("UpperArm.R", rx=eval_keys(curves["ua_r_rx"], t), ry=eval_keys(curves["ua_r_ry"], t))
        rot("LowerArm.R", rx=eval_keys(curves["la_r_rx"], t))
        rot("Hand.R", rx=-6.0)

        rot("Shoulder.L", rx=-2.0, ry=0.0)
        rot("UpperArm.L", rx=eval_keys(curves["ua_l_rx"], t), ry=eval_keys(curves["ua_l_ry"], t))
        rot("LowerArm.L", rx=eval_keys(curves["la_l_rx"], t))
        rot("Hand.L", rx=-6.0)

        ur = eval_keys(curves["ul_r_rx"], t)
        lr = eval_keys(curves["ll_r_rx"], t)
        rot("UpperLeg.R", rx=ur, ry=eval_keys(curves["ul_r_ry"], t))
        rot("LowerLeg.R", rx=lr)
        rot("Foot.R", rx=-(hrx + ur + lr) * t + 14.0 * (1.0 - t))
        rot("Toe.R")

        ul = eval_keys(curves["ul_l_rx"], t)
        ll = eval_keys(curves["ll_l_rx"], t)
        rot("UpperLeg.L", rx=ul, ry=eval_keys(curves["ul_l_ry"], t))
        rot("LowerLeg.L", rx=ll)
        rot("Foot.L", rx=-(hrx + ul + ll) * t + -6.0 * (1.0 - t))
        rot("Toe.L")

        hips_off = Vector((eval_keys(curves["hips_x"], t), eval_keys(curves["hips_y"], t), eval_keys(curves["hips_z"], t)))
        _align_gk_boots_to_floor(arm_obj, boots_obj, hips_off, floor_target_z=0.015, min_allowed_offset_z=-0.82)
        keyframe_all_bones(arm_obj, f)

    smooth_action_curves(arm_obj, action, frame_start, frame_end, looping=False, strength=0.30, lock_frames=[lock_push])
    _clamp_gk_floor_after_smooth(arm_obj, boots_obj, frame_start, frame_end, floor_target_z=0.015)

    m = audit_gk_pose_clip(
        arm_obj, action_name, frame_start, frame_end, duration_s,
        require_loop=False, min_boot_z_limit=0.012, knee_flex_check=False, boots_obj=boots_obj,
    )
    assert m["min_hips_z"] <= 0.42, f"GK_RecoverGetup should start low on hip: min_hips_z={m['min_hips_z']:.3f}m"
    assert m["max_hips_z"] >= 0.90, f"GK_RecoverGetup should finish upright: max_hips_z={m['max_hips_z']:.3f}m"
    assert m["max_torso_roll_abs_deg"] >= 55.0, f"GK_RecoverGetup start roll too upright: {m['max_torso_roll_abs_deg']:.1f}deg"

    blend_path = SCRIPT_DIR / "gk_recover_getup.blend"
    glb_path = GK_ANIM_OUT_DIR / "gk_recover_getup.glb"
    save_anim_blend_and_export(arm_obj, action, blend_path, glb_path, interpolation="BEZIER")
    audit_gk_glb(glb_path, action_name, duration_s)


def build_gk_smother_low() -> None:
    """0.48 s low kneeling/scooping smother pickup pulling low ground ball into chest."""
    action_name = "GK_SmotherLow"
    duration_s = 0.48
    frame_start, frame_end = 0, 24  # 24 / 50 fps = 0.48 s
    lock_scoop = round(0.40 * frame_end)  # frame 10

    arm_obj, action, boots_obj = prepare_gk_armature_only_scene(
        action_name, frame_start, frame_end, fps=SCENE_FPS, keep_boots_for_audit=True
    )
    scene = bpy.context.scene
    hips_rest_z = arm_obj.data.bones["Hips"].head_local.z
    low_hips_off = 0.48 - hips_rest_z
    prev_q: Dict[str, Quaternion] = {}

    def rot(name: str, rx: float = 0.0, ry: float = 0.0, rz: float = 0.0) -> None:
        prev_q[name] = set_bone_world_rot(arm_obj, name, rx, ry, rz, prev_q.get(name))

    curves: Dict[str, Sequence[Tuple[float, float]]] = {
        "hips_y": [(0.00, 0.0), (0.40, -0.08), (0.74, -0.03), (1.00, 0.0)],
        "hips_z": [(0.00, -0.06), (0.40, low_hips_off), (0.74, -0.32), (1.00, -0.10)],
        # Deep forward chest-over-ball lean (~48 deg chord lean) to smother low ground ball.
        "hips_rx": [(0.00, 6.0), (0.40, 28.0), (0.74, 16.0), (1.00, 6.0)],
        "spine_rx": [(0.00, 4.0), (0.40, 20.0), (0.74, 10.0), (1.00, 3.0)],
        "chest_rx": [(0.00, 3.5), (0.40, 18.0), (0.74, 9.0), (1.00, 3.0)],
        "neck_rx": [(0.00, -4.0), (0.40, 4.0), (0.74, 8.0), (1.00, 2.0)],
        "head_rx": [(0.00, -4.0), (0.40, 6.0), (0.74, 10.0), (1.00, 2.0)],
        # Bent scooping elbows cradle low ground ball forward (-Y), then pull snug into chest.
        "ua_rx": [(0.00, -24.0), (0.40, -84.0), (0.74, -36.0), (1.00, -36.0)],
        "ua_ry_in": [(0.00, 12.0), (0.40, 22.0), (0.74, 18.0), (1.00, 16.0)],
        "la_rx": [(0.00, -68.0), (0.40, -48.0), (0.74, -108.0), (1.00, -88.0)],
        "hand_rx": [(0.00, -6.0), (0.40, -26.0), (0.74, -8.0), (1.00, -6.0)],
        # Deep kneeling smother stance with tucked thighs so hips sit cleanly near ~0.48 m.
        "l_hip_rx": [(0.00, -14.0), (0.40, -106.0), (0.74, -58.0), (1.00, -18.0)],
        "l_knee_rx": [(0.00, 24.0), (0.40, 122.0), (0.74, 78.0), (1.00, 30.0)],
        "r_hip_rx": [(0.00, -12.0), (0.40, -42.0), (0.74, -28.0), (1.00, -14.0)],
        "r_knee_rx": [(0.00, 22.0), (0.40, 136.0), (0.74, 82.0), (1.00, 26.0)],
    }

    for f in range(frame_start, frame_end + 1):
        scene.frame_set(f)
        t = f / float(frame_end)
        reset_root(arm_obj)

        hrx = eval_keys(curves["hips_rx"], t)
        srx = eval_keys(curves["spine_rx"], t)
        crx = eval_keys(curves["chest_rx"], t)
        torso_rx = hrx + srx + crx

        rot("Hips", rx=hrx)
        rot("Spine", rx=srx)
        rot("Chest", rx=crx)
        rot("Neck", rx=eval_keys(curves["neck_rx"], t))
        rot("Head", rx=eval_keys(curves["head_rx"], t))

        # Keep arms scooping low into front ground zone then drawing snug to chest.
        ua_rx = eval_keys(curves["ua_rx"], t) - 0.35 * (torso_rx - 13.5)
        ua_in = eval_keys(curves["ua_ry_in"], t)
        la_rx = eval_keys(curves["la_rx"], t)
        hand_rx = eval_keys(curves["hand_rx"], t)

        rot("Shoulder.L", rx=-4.0, ry=3.0, rz=-4.0)
        rot("UpperArm.L", rx=ua_rx, ry=ua_in, rz=-14.0)
        rot("LowerArm.L", rx=la_rx, ry=10.0, rz=-22.0)
        rot("Hand.L", rx=hand_rx, ry=-8.0, rz=-10.0)

        rot("Shoulder.R", rx=-4.0, ry=-3.0, rz=4.0)
        rot("UpperArm.R", rx=ua_rx, ry=-ua_in, rz=14.0)
        rot("LowerArm.R", rx=la_rx, ry=-10.0, rz=22.0)
        rot("Hand.R", rx=hand_rx, ry=8.0, rz=10.0)

        lh = eval_keys(curves["l_hip_rx"], t)
        lk = eval_keys(curves["l_knee_rx"], t)
        rot("UpperLeg.L", rx=lh, ry=-4.0, rz=4.0)
        rot("LowerLeg.L", rx=lk)
        rot("Foot.L", rx=-(hrx + lh + lk), rz=-4.0)
        rot("Toe.L")

        rh = eval_keys(curves["r_hip_rx"], t)
        rk = eval_keys(curves["r_knee_rx"], t)
        rot("UpperLeg.R", rx=rh, ry=4.0, rz=-4.0)
        rot("LowerLeg.R", rx=rk)
        rot("Foot.R", rx=24.0 * max(0.0, 1.0 - abs(t - 0.40) * 2.5), rz=4.0)
        rot("Toe.R")

        hips_off = Vector((0.0, eval_keys(curves["hips_y"], t), eval_keys(curves["hips_z"], t)))
        _align_gk_boots_to_floor(arm_obj, boots_obj, hips_off, floor_target_z=0.006, min_allowed_offset_z=-0.82)
        keyframe_all_bones(arm_obj, f)

    smooth_action_curves(arm_obj, action, frame_start, frame_end, looping=False, strength=0.30, lock_frames=[lock_scoop])
    _clamp_gk_floor_after_smooth(arm_obj, boots_obj, frame_start, frame_end, floor_target_z=0.003)

    m = audit_gk_pose_clip(
        arm_obj, action_name, frame_start, frame_end, duration_s,
        require_loop=False, min_boot_z_limit=0.002, knee_flex_check=False, boots_obj=boots_obj,
    )
    assert m["min_hips_z"] <= 0.62, f"GK_SmotherLow hips didn't drop low: min_hips_z={m['min_hips_z']:.3f}m"
    assert m["max_torso_lean_deg"] >= 32.0, f"GK_SmotherLow lean too upright: {m['max_torso_lean_deg']:.1f}deg"
    assert m["min_hand_mid_y"] <= -0.35, f"GK_SmotherLow hands didn't scoop forward (-Y): {m['min_hand_mid_y']:.3f}m"

    blend_path = SCRIPT_DIR / "gk_smother_low.blend"
    glb_path = GK_ANIM_OUT_DIR / "gk_smother_low.glb"
    save_anim_blend_and_export(arm_obj, action, blend_path, glb_path, interpolation="BEZIER")
    audit_gk_glb(glb_path, action_name, duration_s)


def main() -> None:
    build_gk_punch_clear()
    build_gk_recover_getup()
    build_gk_smother_low()
    print("GK EXT COMPLETE: GK_PunchClear, GK_RecoverGetup, GK_SmotherLow exported and verified.")


if __name__ == "__main__":
    main()
