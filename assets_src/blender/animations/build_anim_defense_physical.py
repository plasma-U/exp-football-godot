"""Author and export 4 defensive/physical animation-only clips for the outfield player.

Idempotent headless Blender 5.3 CLI script:
    "C:\\Program Files\\Blender Foundation\\Blender 5.3\\blender.exe" --background --python assets_src/blender/animations/build_anim_defense_physical.py

Outputs:
    assets_src/blender/animations/slide_tackle.blend    -> assets/characters/player/animations/slide_tackle.glb
    assets_src/blender/animations/shoulder_barge.blend  -> assets/characters/player/animations/shoulder_barge.glb
    assets_src/blender/animations/stagger_recover.blend -> assets/characters/player/animations/stagger_recover.glb
    assets_src/blender/animations/jockey_stance.blend   -> assets/characters/player/animations/jockey_stance.glb

Never modifies player_modular.blend, player_rig.glb, GDScript, or existing .glb files.
"""

from __future__ import annotations

import math
import sys
from pathlib import Path
from typing import Dict, List, Optional, Sequence, Tuple

import bpy
from mathutils import Quaternion, Vector

SCRIPT_DIR = Path(__file__).resolve().parent
if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))

from export_anim_glb import (  # noqa: E402
    ANIM_OUT_DIR,
    EXPECTED_BONES,
    SCENE_FPS,
    audit_reimported_glb,
    compute_boot_min_z,
    enforce_exact_loop_closure,
    keyframe_all_bones,
    prepare_armature_only_scene,
    save_anim_blend_and_export,
    set_bone_world_delta_location,
    set_bone_world_rot,
    smooth_action_curves,
)


def _reset_root(arm_obj: bpy.types.Object) -> None:
    pb = arm_obj.pose.bones["Root"]
    pb.rotation_mode = "QUATERNION"
    pb.location = Vector((0.0, 0.0, 0.0))
    pb.rotation_quaternion = Quaternion((1.0, 0.0, 0.0, 0.0))


def _smoothstep(t: float) -> float:
    t = max(0.0, min(1.0, t))
    return t * t * (3.0 - 2.0 * t)


def _eval_keys(keys: Sequence[Tuple[float, float]], t: float) -> float:
    if t <= keys[0][0]:
        return keys[0][1]
    if t >= keys[-1][0]:
        return keys[-1][1]
    for i in range(len(keys) - 1):
        t0, v0 = keys[i]
        t1, v1 = keys[i + 1]
        if t <= t1:
            local = (t - t0) / max(1e-6, t1 - t0)
            return v0 + (v1 - v0) * _smoothstep(local)
    return keys[-1][1]


def _align_boots_to_floor(
    arm_obj: bpy.types.Object,
    boots_obj: bpy.types.Object,
    hips_world_offset: Vector,
    floor_target_z: float = 0.005,
    min_allowed_offset_z: float = -0.80,
) -> float:
    set_bone_world_delta_location(arm_obj, "Hips", hips_world_offset)
    bpy.context.view_layer.update()
    lowest = compute_boot_min_z(arm_obj, boots_obj)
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


def _clamp_floor_after_smooth(
    arm_obj: bpy.types.Object,
    boots_obj: bpy.types.Object,
    frame_start: int,
    frame_end: int,
    floor_target_z: float = 0.003,
    looping: bool = False,
) -> None:
    scene = bpy.context.scene
    hips_bone = arm_obj.data.bones["Hips"]
    hips_pb = arm_obj.pose.bones["Hips"]
    rest_inv = hips_bone.matrix_local.to_3x3().inverted()
    end_f = frame_end if looping else (frame_end + 1)
    for f in range(frame_start, end_f):
        scene.frame_set(f)
        bpy.context.view_layer.update()
        lowest = compute_boot_min_z(arm_obj, boots_obj)
        if lowest < floor_target_z:
            shift = floor_target_z - lowest
            hips_pb.location = hips_pb.location + (rest_inv @ Vector((0.0, 0.0, shift)))
            hips_pb.keyframe_insert(data_path="location", frame=f, group="Hips")
            bpy.context.view_layer.update()
    if looping:
        enforce_exact_loop_closure(arm_obj, frame_start, frame_end)


def _quat_p2p_deg(qs: Sequence[Quaternion]) -> float:
    max_sep = 0.0
    for i in range(len(qs)):
        qi = qs[i]
        for j in range(i + 1, len(qs)):
            dq = abs(qi.dot(qs[j]))
            max_sep = max(max_sep, 2.0 * math.acos(min(1.0, dq)))
    return math.degrees(max_sep)


def _audit_defense_action(
    arm_obj: bpy.types.Object,
    action_name: str,
    frame_start: int,
    frame_end: int,
    expected_duration_s: float,
    boots_obj: bpy.types.Object,
    require_loop: bool = False,
    min_boot_z_limit: float = 0.002,
    knee_flex_check: bool = True,
) -> Dict[str, float]:
    scene = bpy.context.scene
    fps = scene.render.fps / scene.render.fps_base
    duration_s = (frame_end - frame_start) / fps
    assert abs(duration_s - expected_duration_s) <= 0.015, (
        f"{action_name}: duration {duration_s:.4f}s != {expected_duration_s:.4f}s"
    )
    assert len(arm_obj.data.bones) == 22
    assert {b.name for b in arm_obj.data.bones} == set(EXPECTED_BONES)

    max_root_pos_err = 0.0
    max_root_rot_err = 0.0
    min_boot_z = 999.0
    max_boot_z = -999.0
    min_hips_z = 999.0
    max_hips_z = -999.0
    min_r_foot_y = 999.0
    max_r_foot_y = -999.0
    max_torso_roll_abs_deg = 0.0
    min_knee_flex = 999.0
    hand_quats: Dict[str, List[Quaternion]] = {"L": [], "R": []}
    start_snap: Dict[str, Tuple[Vector, Quaternion]] = {}
    end_snap: Dict[str, Tuple[Vector, Quaternion]] = {}

    for f in range(frame_start, frame_end + 1):
        scene.frame_set(f)
        bpy.context.view_layer.update()

        root_pb = arm_obj.pose.bones["Root"]
        max_root_pos_err = max(max_root_pos_err, root_pb.location.length)
        max_root_rot_err = max(max_root_rot_err, root_pb.rotation_quaternion.angle)

        if f == frame_start:
            for pb in arm_obj.pose.bones:
                start_snap[pb.name] = (pb.location.copy(), pb.rotation_quaternion.copy())
        if f == frame_end:
            for pb in arm_obj.pose.bones:
                end_snap[pb.name] = (pb.location.copy(), pb.rotation_quaternion.copy())

        boot_z = compute_boot_min_z(arm_obj, boots_obj)
        min_boot_z = min(min_boot_z, boot_z)
        max_boot_z = max(max_boot_z, boot_z)

        hips_pb = arm_obj.pose.bones["Hips"]
        chest_pb = arm_obj.pose.bones["Chest"]
        min_hips_z = min(min_hips_z, hips_pb.head.z)
        max_hips_z = max(max_hips_z, hips_pb.head.z)

        torso_vec = (chest_pb.tail - hips_pb.head).normalized()
        torso_roll_deg = math.degrees(math.atan2(torso_vec.x, torso_vec.z))
        max_torso_roll_abs_deg = max(max_torso_roll_abs_deg, abs(torso_roll_deg))

        min_r_foot_y = min(min_r_foot_y, arm_obj.pose.bones["Foot.R"].head.y)
        max_r_foot_y = max(max_r_foot_y, arm_obj.pose.bones["Foot.R"].head.y)

        for side in ("L", "R"):
            hand_quats[side].append(arm_obj.pose.bones[f"Hand.{side}"].rotation_quaternion.copy())
            ul = arm_obj.pose.bones[f"UpperLeg.{side}"]
            ll = arm_obj.pose.bones[f"LowerLeg.{side}"]
            thigh_dir = (ul.tail - ul.head).normalized()
            shin_dir = (ll.tail - ll.head).normalized()
            knee_flex_signed = -(shin_dir.y * thigh_dir.z - shin_dir.z * thigh_dir.y)
            min_knee_flex = min(min_knee_flex, knee_flex_signed)

    max_loop_loc_err = 0.0
    max_loop_rot_err = 0.0
    for bname in EXPECTED_BONES:
        l0, q0 = start_snap[bname]
        l1, q1 = end_snap[bname]
        max_loop_loc_err = max(max_loop_loc_err, (l1 - l0).length)
        dq = abs(q0.dot(q1))
        max_loop_rot_err = max(max_loop_rot_err, 2.0 * math.acos(min(1.0, dq)))

    hand_l_p2p = _quat_p2p_deg(hand_quats["L"])
    hand_r_p2p = _quat_p2p_deg(hand_quats["R"])

    assert max_root_pos_err <= 1e-5, f"{action_name}: Root moved {max_root_pos_err:.6f} m"
    assert max_root_rot_err <= 1e-5, f"{action_name}: Root rotated {max_root_rot_err:.6f} rad"
    assert min_boot_z >= min_boot_z_limit, (
        f"{action_name}: bootMinZ {min_boot_z:.4f} < {min_boot_z_limit:.4f}"
    )
    if knee_flex_check:
        assert min_knee_flex >= -0.025, f"{action_name}: knee hyperextended ({min_knee_flex:.4f})"
    if require_loop:
        assert max_loop_loc_err <= 1e-4, f"{action_name}: loop loc err {max_loop_loc_err:.6f}"
        assert max_loop_rot_err <= 1e-3, f"{action_name}: loop rot err {max_loop_rot_err:.6f}"

    m = {
        "duration_s": duration_s,
        "min_boot_z": min_boot_z,
        "max_boot_z": max_boot_z,
        "min_hips_z": min_hips_z,
        "max_hips_z": max_hips_z,
        "min_r_foot_y": min_r_foot_y,
        "max_r_foot_y": max_r_foot_y,
        "max_torso_roll_abs_deg": max_torso_roll_abs_deg,
        "min_knee_flex": min_knee_flex,
        "hand_l_p2p_deg": hand_l_p2p,
        "hand_r_p2p_deg": hand_r_p2p,
        "max_loop_loc_err": max_loop_loc_err,
        "max_loop_rot_err": max_loop_rot_err,
    }
    print(
        f"[AUDIT PASS] {action_name:<15} dur={duration_s:.2f}s | bootZ=[{min_boot_z:.4f},{max_boot_z:.4f}]m | "
        f"hipsZ=[{min_hips_z:.3f},{max_hips_z:.3f}]m | rollAbs={max_torso_roll_abs_deg:.1f}deg | "
        f"minKnee={min_knee_flex:.3f} | rFootY=[{min_r_foot_y:.3f},{max_r_foot_y:.3f}]m | "
        f"handP2P=({hand_l_p2p:.1f},{hand_r_p2p:.1f})deg | "
        f"loopErr=({max_loop_loc_err:.5f}m,{max_loop_rot_err:.5f}rad)"
    )
    return m


def build_slide_tackle() -> None:
    """0.64 s committed low turf slide (hipsZ ≈ 0.30 m), tucked .L trail leg, sweeping .R lead leg."""
    action_name = "SlideTackle"
    duration_s = 0.64
    frame_start, frame_end = 0, 32  # 32 / 50 fps = 0.64 s
    lock_peak = round(0.40 * frame_end)  # frame 13

    arm_obj, action, boots_obj = prepare_armature_only_scene(
        action_name, frame_start, frame_end, fps=SCENE_FPS, keep_boots_for_audit=True
    )
    scene = bpy.context.scene
    hips_rest_z = arm_obj.data.bones["Hips"].head_local.z
    low_hips_off = 0.30 - hips_rest_z
    prev_q: Dict[str, Quaternion] = {}

    def rot(name: str, rx: float = 0.0, ry: float = 0.0, rz: float = 0.0) -> None:
        prev_q[name] = set_bone_world_rot(arm_obj, name, rx, ry, rz, prev_q.get(name))

    curves: Dict[str, Sequence[Tuple[float, float]]] = {
        "hips_x": [(0.00, 0.0), (0.20, 0.05), (0.58, 0.06), (0.80, 0.02), (1.00, 0.0)],
        "hips_y": [(0.00, 0.0), (0.20, 0.04), (0.58, 0.02), (0.80, 0.0), (1.00, 0.0)],
        # Drop down to absolute hipsZ ≈ 0.30 m during committed turf slide (0.24..0.60), smooth knee-push recovery.
        "hips_z": [
            (0.00, -0.04),
            (0.14, -0.32),
            (0.24, low_hips_off),
            (0.60, low_hips_off),
            (0.80, -0.24),
            (1.00, -0.04),
        ],
        # Lean back (-rx) and slightly onto left side (+ry roll) while facing forward-right.
        "hips_rx": [(0.00, 4.0), (0.14, -18.0), (0.24, -34.0), (0.60, -32.0), (0.80, 12.0), (1.00, 4.0)],
        "hips_ry": [(0.00, 0.0), (0.24, 22.0), (0.60, 20.0), (0.80, 6.0), (1.00, 0.0)],
        "hips_rz": [(0.00, 0.0), (0.24, -16.0), (0.60, -14.0), (0.80, -6.0), (1.00, 0.0)],
        "spine_rx": [(0.00, 2.0), (0.14, -15.0), (0.24, -30.0), (0.60, -28.0), (0.80, 8.0), (1.00, 2.0)],
        "spine_ry": [(0.00, 0.0), (0.24, -4.0), (0.60, -3.0), (1.00, 0.0)],
        "chest_rx": [(0.00, 2.0), (0.14, -14.0), (0.24, -28.0), (0.60, -26.0), (0.80, 6.0), (1.00, 2.0)],
        "neck_rx": [(0.00, -2.0), (0.24, 14.0), (0.60, 12.0), (0.80, -6.0), (1.00, -2.0)],
        "head_rx": [(0.00, -2.0), (0.24, 10.0), (0.60, 8.0), (0.80, -4.0), (1.00, -2.0)],
        # .L arm braces back-down behind left hip, then pushes off turf during recovery tail.
        "ua_l_rx": [(0.00, -8.0), (0.24, 42.0), (0.60, 38.0), (0.80, -34.0), (1.00, -8.0)],
        "ua_l_ry": [(0.00, -8.0), (0.24, -22.0), (0.60, -20.0), (0.80, -14.0), (1.00, -8.0)],
        "la_l_rx": [(0.00, -26.0), (0.24, -18.0), (0.60, -22.0), (0.80, -44.0), (1.00, -26.0)],
        # .R arm raises forward-out for dynamic counterbalance.
        "ua_r_rx": [(0.00, -8.0), (0.24, -26.0), (0.60, -20.0), (0.80, -22.0), (1.00, -8.0)],
        "ua_r_ry": [(0.00, 8.0), (0.24, 34.0), (0.60, 30.0), (0.80, 16.0), (1.00, 8.0)],
        "la_r_rx": [(0.00, -26.0), (0.24, -46.0), (0.60, -42.0), (0.80, -36.0), (1.00, -26.0)],
        # Tucked trail leg (.L): rolled flat sideways on turf (verified hipsZ=0.305 m, bootMinZ=0.004 m!).
        "l_hip_rx": [(0.00, -10.0), (0.24, -82.0), (0.60, -82.0), (0.80, -50.0), (1.00, -10.0)],
        "l_hip_ry": [(0.00, 0.0), (0.24, -75.0), (0.60, -72.0), (0.80, -22.0), (1.00, 0.0)],
        "l_hip_rz": [(0.00, 2.0), (0.24, 0.0), (0.60, 0.0), (0.80, 4.0), (1.00, 2.0)],
        "l_knee_rx": [(0.00, 18.0), (0.24, 90.0), (0.60, 88.0), (0.80, 62.0), (1.00, 18.0)],
        # Extended sweeping lead leg (.R): straight-ish sweeping forward (-Y) along the turf!
        "r_hip_rx": [(0.00, -10.0), (0.24, -62.0), (0.60, -60.0), (0.80, -42.0), (1.00, -10.0)],
        "r_hip_ry": [(0.00, 0.0), (0.24, -6.0), (0.60, -5.0), (1.00, 0.0)],
        "r_hip_rz": [(0.00, -2.0), (0.24, -12.0), (0.60, -10.0), (1.00, -2.0)],
        "r_knee_rx": [(0.00, 16.0), (0.24, 12.0), (0.60, 14.0), (0.80, 44.0), (1.00, 16.0)],
        "r_foot_rx": [(0.00, 0.0), (0.24, -12.0), (0.60, -10.0), (1.00, 0.0)],
        "r_foot_rz": [(0.00, 0.0), (0.24, -18.0), (0.60, -14.0), (1.00, 0.0)],
    }

    for f in range(frame_start, frame_end + 1):
        scene.frame_set(f)
        t = f / float(frame_end)
        _reset_root(arm_obj)

        hrx = _eval_keys(curves["hips_rx"], t)
        rot("Hips", rx=hrx, ry=_eval_keys(curves["hips_ry"], t), rz=_eval_keys(curves["hips_rz"], t))
        rot("Spine", rx=_eval_keys(curves["spine_rx"], t), ry=_eval_keys(curves["spine_ry"], t))
        rot("Chest", rx=_eval_keys(curves["chest_rx"], t))
        rot("Neck", rx=_eval_keys(curves["neck_rx"], t))
        rot("Head", rx=_eval_keys(curves["head_rx"], t))

        rot("Shoulder.L", rx=-2.0, ry=-2.0)
        rot("UpperArm.L", rx=_eval_keys(curves["ua_l_rx"], t), ry=_eval_keys(curves["ua_l_ry"], t), rz=4.0)
        rot("LowerArm.L", rx=_eval_keys(curves["la_l_rx"], t), ry=4.0, rz=-4.0)
        rot("Hand.L", rx=-6.0)

        rot("Shoulder.R", rx=-2.0, ry=2.0)
        rot("UpperArm.R", rx=_eval_keys(curves["ua_r_rx"], t), ry=_eval_keys(curves["ua_r_ry"], t), rz=-4.0)
        rot("LowerArm.R", rx=_eval_keys(curves["la_r_rx"], t), ry=-4.0, rz=4.0)
        rot("Hand.R", rx=-6.0)

        lh = _eval_keys(curves["l_hip_rx"], t)
        lk = _eval_keys(curves["l_knee_rx"], t)
        rot("UpperLeg.L", rx=lh, ry=_eval_keys(curves["l_hip_ry"], t), rz=_eval_keys(curves["l_hip_rz"], t))
        rot("LowerLeg.L", rx=lk)
        rot("Foot.L", rx=10.0)
        rot("Toe.L")

        rot("UpperLeg.R", rx=_eval_keys(curves["r_hip_rx"], t), ry=_eval_keys(curves["r_hip_ry"], t), rz=_eval_keys(curves["r_hip_rz"], t))
        rot("LowerLeg.R", rx=_eval_keys(curves["r_knee_rx"], t))
        rot("Foot.R", rx=_eval_keys(curves["r_foot_rx"], t), rz=_eval_keys(curves["r_foot_rz"], t))
        rot("Toe.R")

        hips_off = Vector((_eval_keys(curves["hips_x"], t), _eval_keys(curves["hips_y"], t), _eval_keys(curves["hips_z"], t)))
        _align_boots_to_floor(arm_obj, boots_obj, hips_off, floor_target_z=0.006, min_allowed_offset_z=-0.80)
        keyframe_all_bones(arm_obj, f)

    smooth_action_curves(arm_obj, action, frame_start, frame_end, looping=False, strength=0.30, lock_frames=[lock_peak])
    _clamp_floor_after_smooth(arm_obj, boots_obj, frame_start, frame_end, floor_target_z=0.003)

    # Quick diagnostic on peak slide frame to confirm both feet skim cleanly at low hipsZ.
    scene.frame_set(lock_peak)
    bpy.context.view_layer.update()
    print(
        f"  [SlideTackle f={lock_peak}] HipsZ={arm_obj.pose.bones['Hips'].head.z:.3f}m "
        f"FootL={tuple(round(v, 3) for v in arm_obj.pose.bones['Foot.L'].head)} "
        f"FootR={tuple(round(v, 3) for v in arm_obj.pose.bones['Foot.R'].head)} "
        f"bootMinZ={compute_boot_min_z(arm_obj, boots_obj):.4f}m"
    )

    m = _audit_defense_action(arm_obj, action_name, frame_start, frame_end, duration_s, boots_obj, min_boot_z_limit=0.002, knee_flex_check=False)
    assert m["min_hips_z"] <= 0.36, f"SlideTackle hips did not drop low enough: min_hips_z={m['min_hips_z']:.3f}m"
    assert m["min_r_foot_y"] <= -0.50, f"SlideTackle lead foot did not extend forward (-Y): min_r_foot_y={m['min_r_foot_y']:.3f}m"

    blend_path = SCRIPT_DIR / "slide_tackle.blend"
    glb_path = ANIM_OUT_DIR / "slide_tackle.glb"
    save_anim_blend_and_export(arm_obj, action, blend_path, glb_path, interpolation="BEZIER")
    audit_reimported_glb(glb_path, action_name, duration_s)


def build_shoulder_barge() -> None:
    """0.34 s compact lowered shoulder-to-shoulder lean/bump (tucked arms, roll toward .R)."""
    action_name = "ShoulderBarge"
    duration_s = 0.34
    frame_start, frame_end = 0, 17  # 17 / 50 fps = 0.34 s
    lock_bump = round(0.35 * frame_end)  # frame 6

    arm_obj, action, boots_obj = prepare_armature_only_scene(
        action_name, frame_start, frame_end, fps=SCENE_FPS, keep_boots_for_audit=True
    )
    scene = bpy.context.scene
    prev_q: Dict[str, Quaternion] = {}

    def rot(name: str, rx: float = 0.0, ry: float = 0.0, rz: float = 0.0) -> None:
        prev_q[name] = set_bone_world_rot(arm_obj, name, rx, ry, rz, prev_q.get(name))

    curves: Dict[str, Sequence[Tuple[float, float]]] = {
        "hips_x": [(0.00, 0.0), (0.35, -0.07), (0.65, -0.04), (1.00, 0.0)],
        "hips_z": [(0.00, -0.035), (0.35, -0.105), (0.65, -0.08), (1.00, -0.035)],
        # Lower compact forward lean + roll toward .R (-X: negative world Y roll!).
        "hips_rx": [(0.00, 4.0), (0.35, 9.0), (0.65, 7.0), (1.00, 4.0)],
        "hips_ry": [(0.00, 0.0), (0.35, -8.0), (0.65, -4.0), (1.00, 0.0)],
        "hips_rz": [(0.00, 0.0), (0.35, 10.0), (0.65, 5.0), (1.00, 0.0)],
        "spine_rx": [(0.00, 2.5), (0.35, 6.0), (0.65, 4.5), (1.00, 2.5)],
        "spine_ry": [(0.00, 0.0), (0.35, -6.0), (0.65, -3.0), (1.00, 0.0)],
        "chest_rx": [(0.00, 2.0), (0.35, 5.0), (0.65, 4.0), (1.00, 2.0)],
        "chest_ry": [(0.00, 0.0), (0.35, -6.0), (0.65, -3.0), (1.00, 0.0)],
        "neck_rx": [(0.00, -2.0), (0.35, -7.0), (1.00, -2.0)],
        "neck_ry": [(0.00, 0.0), (0.35, 8.0), (1.00, 0.0)],
        "head_rx": [(0.00, -2.0), (0.35, -6.0), (1.00, -2.0)],
        "head_ry": [(0.00, 0.0), (0.35, 8.0), (1.00, 0.0)],
        # Tightly tucked arms against torso! In RHR: .L inward ry > 0, .R inward ry < 0.
        "ua_l_rx": [(0.00, -8.0), (0.35, -14.0), (1.00, -8.0)],
        "ua_l_ry": [(0.00, 14.0), (0.35, 24.0), (1.00, 14.0)],
        "la_l_rx": [(0.00, -44.0), (0.35, -82.0), (1.00, -44.0)],
        "ua_r_rx": [(0.00, -8.0), (0.35, -18.0), (1.00, -8.0)],
        "ua_r_ry": [(0.00, -14.0), (0.35, -26.0), (1.00, -14.0)],
        "la_r_rx": [(0.00, -48.0), (0.35, -92.0), (1.00, -48.0)],
        # Compact athletic knee bend anchored wide.
        "l_hip_rx": [(0.00, -14.0), (0.35, -26.0), (1.00, -14.0)],
        "l_knee_rx": [(0.00, 24.0), (0.35, 44.0), (1.00, 24.0)],
        "r_hip_rx": [(0.00, -12.0), (0.35, -28.0), (1.00, -12.0)],
        "r_knee_rx": [(0.00, 22.0), (0.35, 48.0), (1.00, 22.0)],
    }

    for f in range(frame_start, frame_end + 1):
        scene.frame_set(f)
        t = f / float(frame_end)
        _reset_root(arm_obj)

        hrx = _eval_keys(curves["hips_rx"], t)
        hry = _eval_keys(curves["hips_ry"], t)
        hrz = _eval_keys(curves["hips_rz"], t)
        rot("Hips", rx=hrx, ry=hry, rz=hrz)
        rot("Spine", rx=_eval_keys(curves["spine_rx"], t), ry=_eval_keys(curves["spine_ry"], t))
        rot("Chest", rx=_eval_keys(curves["chest_rx"], t), ry=_eval_keys(curves["chest_ry"], t))
        rot("Neck", rx=_eval_keys(curves["neck_rx"], t), ry=_eval_keys(curves["neck_ry"], t))
        rot("Head", rx=_eval_keys(curves["head_rx"], t), ry=_eval_keys(curves["head_ry"], t))

        rot("Shoulder.L", rx=-2.0, ry=2.0)
        rot("UpperArm.L", rx=_eval_keys(curves["ua_l_rx"], t), ry=_eval_keys(curves["ua_l_ry"], t), rz=-12.0)
        rot("LowerArm.L", rx=_eval_keys(curves["la_l_rx"], t), ry=10.0, rz=-20.0)
        rot("Hand.L", rx=-8.0, rz=-10.0)

        rot("Shoulder.R", rx=-4.0, ry=-3.0)
        rot("UpperArm.R", rx=_eval_keys(curves["ua_r_rx"], t), ry=_eval_keys(curves["ua_r_ry"], t), rz=12.0)
        rot("LowerArm.R", rx=_eval_keys(curves["la_r_rx"], t), ry=-10.0, rz=20.0)
        rot("Hand.R", rx=-10.0, rz=10.0)

        lh = _eval_keys(curves["l_hip_rx"], t)
        lk = _eval_keys(curves["l_knee_rx"], t)
        rot("UpperLeg.L", rx=lh, ry=-4.0 - 0.5 * hry, rz=4.0 - 0.5 * hrz)
        rot("LowerLeg.L", rx=lk)
        rot("Foot.L", rx=-(hrx + lh + lk), ry=-0.5 * hry, rz=-4.0 - 0.5 * hrz)
        rot("Toe.L")

        rh = _eval_keys(curves["r_hip_rx"], t)
        rk = _eval_keys(curves["r_knee_rx"], t)
        rot("UpperLeg.R", rx=rh, ry=4.0 - 0.5 * hry, rz=-4.0 - 0.5 * hrz)
        rot("LowerLeg.R", rx=rk)
        rot("Foot.R", rx=-(hrx + rh + rk), ry=-0.5 * hry, rz=4.0 - 0.5 * hrz)
        rot("Toe.R")

        hips_off = Vector((_eval_keys(curves["hips_x"], t), 0.0, _eval_keys(curves["hips_z"], t)))
        _align_boots_to_floor(arm_obj, boots_obj, hips_off, floor_target_z=0.005)
        keyframe_all_bones(arm_obj, f)

    smooth_action_curves(arm_obj, action, frame_start, frame_end, looping=False, strength=0.30, lock_frames=[lock_bump])
    _clamp_floor_after_smooth(arm_obj, boots_obj, frame_start, frame_end, floor_target_z=0.003)

    m = _audit_defense_action(arm_obj, action_name, frame_start, frame_end, duration_s, boots_obj, min_boot_z_limit=0.002)
    assert m["max_torso_roll_abs_deg"] >= 10.0, f"ShoulderBarge roll too upright: {m['max_torso_roll_abs_deg']:.1f}deg"

    blend_path = SCRIPT_DIR / "shoulder_barge.blend"
    glb_path = ANIM_OUT_DIR / "shoulder_barge.glb"
    save_anim_blend_and_export(arm_obj, action, blend_path, glb_path, interpolation="BEZIER")
    audit_reimported_glb(glb_path, action_name, duration_s)


def build_stagger_recover() -> None:
    """0.42 s athletic stumble step back + arm windmill balance catch + re-centering."""
    action_name = "StaggerRecover"
    duration_s = 0.42
    frame_start, frame_end = 0, 21  # 21 / 50 fps = 0.42 s
    lock_stumble = round(0.33 * frame_end)  # frame 7

    arm_obj, action, boots_obj = prepare_armature_only_scene(
        action_name, frame_start, frame_end, fps=SCENE_FPS, keep_boots_for_audit=True
    )
    scene = bpy.context.scene
    prev_q: Dict[str, Quaternion] = {}

    def rot(name: str, rx: float = 0.0, ry: float = 0.0, rz: float = 0.0) -> None:
        prev_q[name] = set_bone_world_rot(arm_obj, name, rx, ry, rz, prev_q.get(name))

    curves: Dict[str, Sequence[Tuple[float, float]]] = {
        "hips_x": [(0.00, 0.0), (0.33, 0.08), (0.65, 0.03), (1.00, 0.0)],
        "hips_y": [(0.00, 0.0), (0.33, 0.14), (0.65, 0.06), (1.00, 0.0)],
        "hips_z": [(0.00, -0.03), (0.33, -0.14), (0.65, -0.08), (1.00, -0.03)],
        # Knocked slightly back and off-axis (+ry toward .L) then catching forward balance.
        "hips_rx": [(0.00, 3.0), (0.33, -10.0), (0.65, 9.0), (1.00, 3.0)],
        "hips_ry": [(0.00, 0.0), (0.33, 12.0), (0.65, -4.0), (1.00, 0.0)],
        "hips_rz": [(0.00, 0.0), (0.33, -16.0), (0.65, 6.0), (1.00, 0.0)],
        "spine_rx": [(0.00, 2.0), (0.33, -7.0), (0.65, 8.0), (1.00, 2.0)],
        "chest_rx": [(0.00, 2.0), (0.33, -6.0), (0.65, 7.0), (1.00, 2.0)],
        "neck_rx": [(0.00, -2.0), (0.33, 12.0), (0.65, -6.0), (1.00, -2.0)],
        "head_rx": [(0.00, -2.0), (0.33, 10.0), (0.65, -5.0), (1.00, -2.0)],
        # Arm windmill balance catch: .L shoots high-forward-out, .R sweeps back-out then swaps!
        "ua_l_rx": [(0.00, -6.0), (0.28, -58.0), (0.58, 22.0), (1.00, -6.0)],
        "ua_l_ry": [(0.00, -8.0), (0.28, -36.0), (0.58, -24.0), (1.00, -8.0)],
        "la_l_rx": [(0.00, -26.0), (0.28, -22.0), (0.58, -44.0), (1.00, -26.0)],
        "ua_r_rx": [(0.00, -6.0), (0.28, 30.0), (0.58, -48.0), (1.00, -6.0)],
        "ua_r_ry": [(0.00, 8.0), (0.28, 32.0), (0.58, 26.0), (1.00, 8.0)],
        "la_r_rx": [(0.00, -26.0), (0.28, -46.0), (0.58, -28.0), (1.00, -26.0)],
        # .R steps back to catch stumble; .L stays slightly forward-braced.
        "l_hip_rx": [(0.00, -10.0), (0.33, -26.0), (0.65, -18.0), (1.00, -10.0)],
        "l_knee_rx": [(0.00, 18.0), (0.33, 38.0), (0.65, 28.0), (1.00, 18.0)],
        "r_hip_rx": [(0.00, -8.0), (0.33, 22.0), (0.65, -2.0), (1.00, -8.0)],
        "r_knee_rx": [(0.00, 16.0), (0.33, 46.0), (0.65, 24.0), (1.00, 16.0)],
    }

    for f in range(frame_start, frame_end + 1):
        scene.frame_set(f)
        t = f / float(frame_end)
        _reset_root(arm_obj)

        hrx = _eval_keys(curves["hips_rx"], t)
        hry = _eval_keys(curves["hips_ry"], t)
        hrz = _eval_keys(curves["hips_rz"], t)
        rot("Hips", rx=hrx, ry=hry, rz=hrz)
        rot("Spine", rx=_eval_keys(curves["spine_rx"], t), ry=-0.2 * hry, rz=-0.3 * hrz)
        rot("Chest", rx=_eval_keys(curves["chest_rx"], t), ry=-0.2 * hry, rz=-0.3 * hrz)
        rot("Neck", rx=_eval_keys(curves["neck_rx"], t))
        rot("Head", rx=_eval_keys(curves["head_rx"], t))

        rot("Shoulder.L", rx=-2.0, ry=-2.0)
        rot("UpperArm.L", rx=_eval_keys(curves["ua_l_rx"], t), ry=_eval_keys(curves["ua_l_ry"], t), rz=6.0)
        rot("LowerArm.L", rx=_eval_keys(curves["la_l_rx"], t), ry=4.0, rz=-4.0)
        rot("Hand.L", rx=-6.0 + 0.16 * _eval_keys(curves["ua_l_rx"], t))

        rot("Shoulder.R", rx=-2.0, ry=2.0)
        rot("UpperArm.R", rx=_eval_keys(curves["ua_r_rx"], t), ry=_eval_keys(curves["ua_r_ry"], t), rz=-6.0)
        rot("LowerArm.R", rx=_eval_keys(curves["la_r_rx"], t), ry=-4.0, rz=4.0)
        rot("Hand.R", rx=-6.0 + 0.16 * _eval_keys(curves["ua_r_rx"], t))

        lh = _eval_keys(curves["l_hip_rx"], t)
        lk = _eval_keys(curves["l_knee_rx"], t)
        rot("UpperLeg.L", rx=lh, ry=1.5, rz=3.0)
        rot("LowerLeg.L", rx=lk)
        rot("Foot.L", rx=-(hrx + lh + lk), rz=-3.0)
        rot("Toe.L")

        rh = _eval_keys(curves["r_hip_rx"], t)
        rk = _eval_keys(curves["r_knee_rx"], t)
        rot("UpperLeg.R", rx=rh, ry=-1.5, rz=-3.0)
        rot("LowerLeg.R", rx=rk)
        rot("Foot.R", rx=-(hrx + rh + rk), rz=3.0)
        rot("Toe.R")

        hips_off = Vector((_eval_keys(curves["hips_x"], t), _eval_keys(curves["hips_y"], t), _eval_keys(curves["hips_z"], t)))
        _align_boots_to_floor(arm_obj, boots_obj, hips_off, floor_target_z=0.005)
        keyframe_all_bones(arm_obj, f)

    smooth_action_curves(arm_obj, action, frame_start, frame_end, looping=False, strength=0.30, lock_frames=[lock_stumble])
    _clamp_floor_after_smooth(arm_obj, boots_obj, frame_start, frame_end, floor_target_z=0.003)

    m = _audit_defense_action(arm_obj, action_name, frame_start, frame_end, duration_s, boots_obj, min_boot_z_limit=0.002)
    assert m["max_r_foot_y"] >= 0.25, f"StaggerRecover did not step back (+Y): max_r_foot_y={m['max_r_foot_y']:.3f}m"

    blend_path = SCRIPT_DIR / "stagger_recover.blend"
    glb_path = ANIM_OUT_DIR / "stagger_recover.glb"
    save_anim_blend_and_export(arm_obj, action, blend_path, glb_path, interpolation="BEZIER")
    audit_reimported_glb(glb_path, action_name, duration_s)


def build_jockey_stance() -> None:
    """0.68 s looping low athletic defensive jockey bounce with active low hands."""
    action_name = "JockeyStance"
    duration_s = 0.68
    frame_start, frame_end = 0, 34  # 34 / 50 fps = 0.68 s

    arm_obj, action, boots_obj = prepare_armature_only_scene(
        action_name, frame_start, frame_end, fps=SCENE_FPS, keep_boots_for_audit=True
    )
    scene = bpy.context.scene
    prev_q: Dict[str, Quaternion] = {}

    def rot(name: str, rx: float = 0.0, ry: float = 0.0, rz: float = 0.0) -> None:
        prev_q[name] = set_bone_world_rot(arm_obj, name, rx, ry, rz, prev_q.get(name))

    for f in range(frame_start, frame_end):
        scene.frame_set(f)
        phase = 2.0 * math.pi * (f / float(frame_end))
        bounce = math.sin(2.0 * phase)  # two athletic bounces per 0.68 s cycle
        sway = math.sin(phase)
        sway_cos = math.cos(phase)

        _reset_root(arm_obj)
        hz = -0.155 + 0.022 * bounce
        hx = 0.028 * sway
        hy = 0.012 * bounce
        hrx = 12.0 + 1.5 * bounce
        hry = -2.5 * sway
        hrz = 4.5 * sway

        rot("Hips", rx=hrx, ry=hry, rz=hrz)
        rot("Spine", rx=8.0 + 1.0 * bounce, ry=1.5 * sway, rz=-3.0 * sway)
        rot("Chest", rx=7.0 + 1.0 * bounce, ry=1.5 * sway, rz=-3.5 * sway)
        rot("Neck", rx=-10.0 - 0.8 * bounce, ry=0.0, rz=2.0 * sway)
        rot("Head", rx=-10.0 - 0.8 * bounce, ry=0.0, rz=1.5 * sway)

        # Active low balanced hands out in front-sides (true outward RHR: .L ry < 0, .R ry > 0!).
        rot("Shoulder.L", rx=-2.0, ry=-2.0, rz=2.0 * sway)
        rot("UpperArm.L", rx=-28.0 + 6.0 * sway_cos, ry=-18.0 - 3.0 * bounce, rz=8.0)
        rot("LowerArm.L", rx=-58.0 + 6.0 * sway, ry=8.0, rz=-12.0)
        rot("Hand.L", rx=-8.0 + 6.0 * sway_cos, ry=0.0, rz=-4.0)

        rot("Shoulder.R", rx=-2.0, ry=2.0, rz=2.0 * sway)
        rot("UpperArm.R", rx=-28.0 - 6.0 * sway_cos, ry=18.0 + 3.0 * bounce, rz=-8.0)
        rot("LowerArm.R", rx=-58.0 - 6.0 * sway, ry=-8.0, rz=12.0)
        rot("Hand.R", rx=-8.0 - 6.0 * sway_cos, ry=0.0, rz=4.0)

        # Wide athletic low staggered crouch!
        lh = -36.0 - 4.5 * bounce - 2.0 * sway
        lk = 60.0 + 6.5 * bounce + 2.0 * sway
        rot("UpperLeg.L", rx=lh, ry=-5.5 - 1.5 * sway, rz=6.0)
        rot("LowerLeg.L", rx=lk)
        rot("Foot.L", rx=-(hrx + lh + lk), rz=-6.0)
        rot("Toe.L")

        rh = -34.0 - 4.5 * bounce + 2.0 * sway
        rk = 58.0 + 6.5 * bounce - 2.0 * sway
        rot("UpperLeg.R", rx=rh, ry=5.5 - 1.5 * sway, rz=-6.0)
        rot("LowerLeg.R", rx=rk)
        rot("Foot.R", rx=-(hrx + rh + rk), rz=6.0)
        rot("Toe.R")

        _align_boots_to_floor(arm_obj, boots_obj, Vector((hx, hy, hz)), floor_target_z=0.005)
        keyframe_all_bones(arm_obj, f)

    enforce_exact_loop_closure(arm_obj, frame_start, frame_end)
    smooth_action_curves(arm_obj, action, frame_start, frame_end, looping=True, strength=0.30)
    _clamp_floor_after_smooth(arm_obj, boots_obj, frame_start, frame_end, floor_target_z=0.003, looping=True)

    m = _audit_defense_action(
        arm_obj, action_name, frame_start, frame_end, duration_s, boots_obj,
        require_loop=True, min_boot_z_limit=0.002,
    )
    assert m["max_hips_z"] <= 0.88, f"JockeyStance too upright: max_hips_z={m['max_hips_z']:.3f}m"
    assert m["hand_l_p2p_deg"] > 4.0 and m["hand_r_p2p_deg"] > 4.0, "JockeyStance hands too static!"

    blend_path = SCRIPT_DIR / "jockey_stance.blend"
    glb_path = ANIM_OUT_DIR / "jockey_stance.glb"
    save_anim_blend_and_export(arm_obj, action, blend_path, glb_path, interpolation="BEZIER")
    audit_reimported_glb(glb_path, action_name, duration_s)


def main() -> None:
    build_slide_tackle()
    build_shoulder_barge()
    build_stagger_recover()
    build_jockey_stance()
    print("DEFENSE/PHYSICAL COMPLETE: 4 animation-only .glb clips exported and verified.")


if __name__ == "__main__":
    main()
