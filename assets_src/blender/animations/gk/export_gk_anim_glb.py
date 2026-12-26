"""Reusable Blender 5.3 animation helper for modular goalkeeper clips (Stage 2, GK-2).

Reuses canonical bone math and GLB export helpers from ../export_anim_glb.py while
targeting assets_src/blender/goalkeeper_modular.blend (1.88 m, 22 bones) and exporting
animation-only .glb files to assets/characters/goalkeeper/animations/.

Coordinate convention (Blender Z-up, front = -Y):
    +Z = up (rest boot soles at Z = 0.000, top of Mesh_Hair at Z = 1.880)
    -Y = forward (facing shooter / out into pitch)
    +X = anatomical left (.L bones), -X = anatomical right (.R bones)
"""

from __future__ import annotations

import json
import math
import struct
import sys
from pathlib import Path
from typing import Dict, List, Optional, Sequence, Tuple

import bpy
from mathutils import Quaternion, Vector

GK_SCRIPT_DIR = Path(__file__).resolve().parent
ANIM_PARENT_DIR = GK_SCRIPT_DIR.parent
BLENDER_DIR = ANIM_PARENT_DIR.parent
REPO_ROOT = BLENDER_DIR.parent.parent

if str(ANIM_PARENT_DIR) not in sys.path:
    sys.path.insert(0, str(ANIM_PARENT_DIR))

from export_anim_glb import (  # noqa: E402
    EXPECTED_BONES,
    SCENE_FPS,
    keyframe_all_bones,
    enforce_exact_loop_closure,
    save_anim_blend_and_export,
    set_bone_world_delta_location,
    set_bone_world_rot,
    smooth_action_curves,
)

GK_MODULAR_BLEND = BLENDER_DIR / "goalkeeper_modular.blend"
GK_ANIM_OUT_DIR = REPO_ROOT / "assets" / "characters" / "goalkeeper" / "animations"

# Goalkeeper rest-pose vertical offsets from bone anchor down to boot sole (Z = 0.0).
# Measured from goalkeeper_modular.blend: Foot head Z=0.0898, ball Z=0.0290, toe tip Z=0.0230.
GK_HEEL_SOLE_OFFSET_Z = 0.0898
GK_BALL_SOLE_OFFSET_Z = 0.0290
GK_TOE_SOLE_OFFSET_Z = 0.0230


def reset_root(arm_obj: bpy.types.Object) -> None:
    """Strictly pin Root at (0, 0, 0) with identity rotation."""
    pb = arm_obj.pose.bones["Root"]
    pb.rotation_mode = "QUATERNION"
    pb.location = Vector((0.0, 0.0, 0.0))
    pb.rotation_quaternion = Quaternion((1.0, 0.0, 0.0, 0.0))


def _smoothstep(t: float) -> float:
    t = max(0.0, min(1.0, t))
    return t * t * (3.0 - 2.0 * t)


def eval_keys(keys: Sequence[Tuple[float, float]], t: float) -> float:
    """Evaluate piecewise smoothstep curve defined by (time, value) pairs."""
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


def prepare_gk_armature_only_scene(
    action_name: str,
    frame_start: int,
    frame_end: int,
    fps: int = SCENE_FPS,
    keep_boots_for_audit: bool = False,
) -> Tuple[bpy.types.Object, bpy.types.Action, Optional[bpy.types.Object]]:
    """Open goalkeeper_modular.blend, strip non-armature objects, and create a fresh Action.

    Never modifies goalkeeper_modular.blend on disk.
    """
    if not GK_MODULAR_BLEND.exists():
        raise FileNotFoundError(f"Source blend not found: {GK_MODULAR_BLEND}")

    bpy.ops.wm.open_mainfile(filepath=str(GK_MODULAR_BLEND))
    scene = bpy.context.scene
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.scale_length = 1.0
    scene.unit_settings.length_unit = "METERS"
    scene.render.fps = fps
    scene.render.fps_base = 1.0
    scene.frame_start = frame_start
    scene.frame_end = frame_end

    arm_obj = bpy.data.objects.get("Armature")
    assert arm_obj is not None and arm_obj.type == "ARMATURE", "Missing canonical Armature"
    assert len(arm_obj.data.bones) == 22, f"Expected 22 bones, got {len(arm_obj.data.bones)}"

    boots_obj: Optional[bpy.types.Object] = None
    for obj in list(bpy.data.objects):
        if obj == arm_obj:
            continue
        if keep_boots_for_audit and obj.name == "Mesh_Boots":
            boots_obj = obj
            continue
        bpy.data.objects.remove(obj, do_unlink=True)

    if not keep_boots_for_audit:
        for mesh in list(bpy.data.meshes):
            if mesh.users == 0:
                bpy.data.meshes.remove(mesh)
        for mat in list(bpy.data.materials):
            if mat.users == 0:
                bpy.data.materials.remove(mat)
        for img in list(bpy.data.images):
            if img.users == 0:
                bpy.data.images.remove(img)

    for act in list(bpy.data.actions):
        bpy.data.actions.remove(act, do_unlink=True)

    for pb in arm_obj.pose.bones:
        pb.rotation_mode = "QUATERNION"
        pb.location = Vector((0.0, 0.0, 0.0))
        pb.rotation_quaternion = Quaternion((1.0, 0.0, 0.0, 0.0))
        pb.scale = Vector((1.0, 1.0, 1.0))

    arm_obj.animation_data_create()
    action = bpy.data.actions.new(name=action_name)
    action.use_fake_user = True
    arm_obj.animation_data.action = action
    return arm_obj, action, boots_obj


def compute_gk_boot_min_z(arm_obj: bpy.types.Object, boots_obj: Optional[bpy.types.Object] = None) -> float:
    """Return lowest boot sole height (meters) using skinned Mesh_Boots or GK rest anchors."""
    if boots_obj is not None:
        depsgraph = bpy.context.evaluated_depsgraph_get()
        eval_obj = boots_obj.evaluated_get(depsgraph)
        mesh = eval_obj.to_mesh()
        try:
            mw = eval_obj.matrix_world
            return min((mw @ v.co).z for v in mesh.vertices)
        finally:
            eval_obj.to_mesh_clear()

    min_z = 999.0
    for side in ("L", "R"):
        foot_pb = arm_obj.pose.bones[f"Foot.{side}"]
        toe_pb = arm_obj.pose.bones[f"Toe.{side}"]
        heel_w = arm_obj.matrix_world @ foot_pb.head
        ball_w = arm_obj.matrix_world @ foot_pb.tail
        toe_w = arm_obj.matrix_world @ toe_pb.tail
        min_z = min(
            min_z,
            heel_w.z - GK_HEEL_SOLE_OFFSET_Z,
            ball_w.z - GK_BALL_SOLE_OFFSET_Z,
            toe_w.z - GK_TOE_SOLE_OFFSET_Z,
        )
    return min_z


def align_gk_feet_to_floor(
    arm_obj: bpy.types.Object,
    hips_world_offset: Vector,
    floor_target_z: float = 0.0,
    min_allowed_offset_z: float = -0.35,
) -> float:
    """Adjust Hips vertical offset so lowest boot sole rests >= floor_target_z."""
    set_bone_world_delta_location(arm_obj, "Hips", hips_world_offset)
    bpy.context.view_layer.update()
    lowest = compute_gk_boot_min_z(arm_obj, None)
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


def _quat_p2p_deg(qs: Sequence[Quaternion]) -> float:
    max_sep = 0.0
    for i in range(len(qs)):
        qi = qs[i]
        for j in range(i + 1, len(qs)):
            dq = abs(qi.dot(qs[j]))
            max_sep = max(max_sep, 2.0 * math.acos(min(1.0, dq)))
    return math.degrees(max_sep)


def audit_gk_pose_clip(
    arm_obj: bpy.types.Object,
    action_name: str,
    frame_start: int,
    frame_end: int,
    expected_duration_s: float,
    require_loop: bool = False,
    min_boot_z_limit: float = -0.02,
    min_hand_p2p_deg: float = 0.0,
    knee_flex_check: bool = True,
    boots_obj: Optional[bpy.types.Object] = None,
) -> Dict[str, float]:
    """Programmatic anatomical, grounding, loop, and hand-range audit for GK clips."""
    scene = bpy.context.scene
    fps = scene.render.fps / scene.render.fps_base
    duration_s = (frame_end - frame_start) / fps
    assert abs(duration_s - expected_duration_s) <= 0.02, (
        f"{action_name}: duration {duration_s:.4f}s != expected {expected_duration_s:.4f}s"
    )
    assert len(arm_obj.data.bones) == 22
    assert {b.name for b in arm_obj.data.bones} == set(EXPECTED_BONES)

    max_root_pos_err = 0.0
    max_root_rot_err = 0.0
    min_boot_z = 999.0
    max_boot_z = -999.0
    min_hips_z = 999.0
    max_hips_z = -999.0
    min_hips_x = 999.0
    max_hips_x = -999.0
    min_hand_r_x = 999.0
    max_hand_r_z = -999.0
    min_hand_l_x = 999.0
    max_hand_l_z = -999.0
    min_hand_sep = 999.0
    max_hand_sep = -999.0
    min_hand_mid_y = 999.0
    max_torso_lean_deg = -999.0
    max_torso_roll_abs_deg = 0.0
    min_knee_flex = 999.0
    max_knee_flex = -999.0
    hand_quats: Dict[str, List[Quaternion]] = {"L": [], "R": []}
    start_snap: Dict[str, Tuple[Vector, Quaternion]] = {}
    end_snap: Dict[str, Tuple[Vector, Quaternion]] = {}
    mid_hand_sep = 0.0
    mid_frame = frame_start + int(round((frame_end - frame_start) * 0.5))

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

        hips_pb = arm_obj.pose.bones["Hips"]
        chest_pb = arm_obj.pose.bones["Chest"]
        min_hips_z = min(min_hips_z, hips_pb.head.z)
        max_hips_z = max(max_hips_z, hips_pb.head.z)
        min_hips_x = min(min_hips_x, hips_pb.head.x)
        max_hips_x = max(max_hips_x, hips_pb.head.x)

        torso_vec = (chest_pb.tail - hips_pb.head).normalized()
        torso_lean_deg = math.degrees(math.atan2(-torso_vec.y, torso_vec.z))
        torso_roll_deg = math.degrees(math.atan2(torso_vec.x, torso_vec.z))
        max_torso_lean_deg = max(max_torso_lean_deg, torso_lean_deg)
        max_torso_roll_abs_deg = max(max_torso_roll_abs_deg, abs(torso_roll_deg))

        boot_z = compute_gk_boot_min_z(arm_obj, boots_obj)
        min_boot_z = min(min_boot_z, boot_z)
        max_boot_z = max(max_boot_z, boot_z)

        hand_l_pos = arm_obj.pose.bones["Hand.L"].head
        hand_r_pos = arm_obj.pose.bones["Hand.R"].head
        hand_sep = (hand_l_pos - hand_r_pos).length
        min_hand_sep = min(min_hand_sep, hand_sep)
        max_hand_sep = max(max_hand_sep, hand_sep)
        hand_mid_y = 0.5 * (hand_l_pos.y + hand_r_pos.y)
        min_hand_mid_y = min(min_hand_mid_y, hand_mid_y)
        if f == mid_frame:
            mid_hand_sep = hand_sep

        min_hand_r_x = min(min_hand_r_x, arm_obj.pose.bones["Hand.R"].tail.x)
        max_hand_r_z = max(max_hand_r_z, arm_obj.pose.bones["Hand.R"].tail.z)
        min_hand_l_x = min(min_hand_l_x, arm_obj.pose.bones["Hand.L"].tail.x)
        max_hand_l_z = max(max_hand_l_z, arm_obj.pose.bones["Hand.L"].tail.z)

        for side in ("L", "R"):
            hand_quats[side].append(arm_obj.pose.bones[f"Hand.{side}"].rotation_quaternion.copy())
            ul = arm_obj.pose.bones[f"UpperLeg.{side}"]
            ll = arm_obj.pose.bones[f"LowerLeg.{side}"]
            thigh_dir = (ul.tail - ul.head).normalized()
            shin_dir = (ll.tail - ll.head).normalized()
            knee_flex_signed = -(shin_dir.y * thigh_dir.z - shin_dir.z * thigh_dir.y)
            min_knee_flex = min(min_knee_flex, knee_flex_signed)
            max_knee_flex = max(max_knee_flex, knee_flex_signed)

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
        f"{action_name}: boot minZ {min_boot_z:.4f} < {min_boot_z_limit:.4f}"
    )
    if require_loop:
        assert max_loop_loc_err <= 1e-4, f"{action_name}: loop loc err {max_loop_loc_err:.6f}"
        assert max_loop_rot_err <= 1e-3, f"{action_name}: loop rot err {max_loop_rot_err:.6f}"
    if knee_flex_check:
        assert min_knee_flex >= -0.02, f"{action_name}: knee hyperextended ({min_knee_flex:.4f})"
    if min_hand_p2p_deg > 0.0:
        assert hand_l_p2p > min_hand_p2p_deg and hand_r_p2p > min_hand_p2p_deg, (
            f"{action_name}: Hand P2P too small (L={hand_l_p2p:.2f}, R={hand_r_p2p:.2f} <= {min_hand_p2p_deg})"
        )

    metrics = {
        "duration_s": duration_s,
        "min_boot_z": min_boot_z,
        "max_boot_z": max_boot_z,
        "min_hips_z": min_hips_z,
        "max_hips_z": max_hips_z,
        "min_hips_x": min_hips_x,
        "max_hips_x": max_hips_x,
        "min_hand_r_x": min_hand_r_x,
        "max_hand_r_z": max_hand_r_z,
        "max_hand_l_z": max_hand_l_z,
        "min_hand_sep": min_hand_sep,
        "max_hand_sep": max_hand_sep,
        "mid_hand_sep": mid_hand_sep,
        "min_hand_mid_y": min_hand_mid_y,
        "max_torso_lean_deg": max_torso_lean_deg,
        "max_torso_roll_abs_deg": max_torso_roll_abs_deg,
        "min_knee_flex": min_knee_flex,
        "max_knee_flex": max_knee_flex,
        "hand_l_p2p_deg": hand_l_p2p,
        "hand_r_p2p_deg": hand_r_p2p,
        "max_loop_loc_err": max_loop_loc_err,
        "max_loop_rot_err": max_loop_rot_err,
    }
    print(
        f"[GK AUDIT PASS] {action_name:<14} dur={duration_s:.2f}s | bootZ=[{min_boot_z:.4f},{max_boot_z:.4f}]m | "
        f"hipsX=[{min_hips_x:.3f},{max_hips_x:.3f}] hipsZ=[{min_hips_z:.3f},{max_hips_z:.3f}]m | "
        f"leanMax={max_torso_lean_deg:.1f}deg rollAbs={max_torso_roll_abs_deg:.1f}deg | "
        f"knee=[{min_knee_flex:.3f},{max_knee_flex:.3f}] | "
        f"handSep=[{min_hand_sep:.3f},{max_hand_sep:.3f}]m (mid={mid_hand_sep:.3f}) | "
        f"handR=(minX={min_hand_r_x:.3f}, maxZ={max_hand_r_z:.3f}) | "
        f"handP2P=({hand_l_p2p:.1f},{hand_r_p2p:.1f})deg | "
        f"loopErr=({max_loop_loc_err:.5f}m,{max_loop_rot_err:.5f}rad)"
    )
    return metrics


def _read_glb_json(glb_path: Path) -> Dict[str, object]:
    data = glb_path.read_bytes()
    assert data[:4] == b"glTF", f"{glb_path.name}: invalid GLB magic"
    json_len = struct.unpack_from("<I", data, 12)[0]
    assert data[16:20] == b"JSON", f"{glb_path.name}: missing JSON chunk"
    return json.loads(data[20 : 20 + json_len].decode("utf-8"))


def audit_gk_glb(glb_path: Path, expected_action_name: str, expected_duration_s: float) -> Dict[str, object]:
    """Strict GLB container and re-import check for goalkeeper animation-only clips."""
    assert glb_path.exists(), f"Missing exported GLB: {glb_path}"
    g = _read_glb_json(glb_path)
    meshes_json = g.get("meshes", [])
    skins_json = g.get("skins", [])
    nodes_json = g.get("nodes", [])
    anims_json = g.get("animations", [])
    accessors_json = g.get("accessors", [])

    assert len(meshes_json) == 0, f"{glb_path.name}: expected 0 meshes, got {len(meshes_json)}"
    assert len(skins_json) == 0, f"{glb_path.name}: expected 0 skins, got {len(skins_json)}"
    node_names = {str(n.get("name", "")) for n in nodes_json}
    expected_set = set(EXPECTED_BONES)
    assert expected_set.issubset(node_names), f"{glb_path.name}: missing bones {expected_set - node_names}"
    extra_nodes = node_names - expected_set - {"Armature"}
    assert not extra_nodes, f"{glb_path.name}: unexpected nodes {extra_nodes}"
    assert len(anims_json) == 1, f"{glb_path.name}: expected 1 anim, got {len(anims_json)}"

    anim = anims_json[0]
    anim_name = str(anim.get("name", ""))
    channels = anim.get("channels", [])
    assert anim_name == expected_action_name, f"{glb_path.name}: anim '{anim_name}' != '{expected_action_name}'"
    assert len(channels) == 66, f"{glb_path.name}: expected 66 channels, got {len(channels)}"

    max_t = 0.0
    for sampler in anim.get("samplers", []):
        acc = accessors_json[sampler["input"]]
        acc_max = acc.get("max", [0.0])
        if acc_max:
            max_t = max(max_t, float(acc_max[0]))
    assert abs(max_t - expected_duration_s) <= 0.02, (
        f"{glb_path.name}: GLB duration {max_t:.4f}s != {expected_duration_s:.4f}s"
    )

    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(glb_path))
    re_meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    assert len(re_meshes) == 0, f"{glb_path.name}: re-import produced meshes {[m.name for m in re_meshes]}"
    re_names = {o.name for o in bpy.data.objects}
    assert expected_set.issubset(re_names), f"{glb_path.name}: re-import missing bones"

    print(
        f"[GK GLB PASS] {glb_path.name:<22} meshes=0 | skins=0 | bones=22 | "
        f"channels={len(channels)} | anim='{anim_name}' | dur={max_t:.3f}s"
    )
    return {"channels": len(channels), "duration_s": max_t, "size_bytes": glb_path.stat().st_size}
