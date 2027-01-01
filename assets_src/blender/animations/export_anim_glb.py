"""Reusable Blender 5.3 animation authoring, audit, and GLB export helper.

Designed for modular Phase V3 animations targeting the canonical 22-bone
Armature from assets_src/blender/player_modular.blend.

Exports ONLY the selected Armature and its active Action (zero mesh objects,
zero skins) to an animation-only .glb file under assets/characters/player/animations/.

Coordinate convention (Blender Z-up, front = -Y):
    +Z = up (rest boot soles at Z = 0.000, top of Mesh_Hair at Z = 1.800)
    -Y = forward
    +X = anatomical left (.L bones), -X = anatomical right (.R bones)

World-axis rotation convention (right-hand rule):
    +X rotation: Spine/Chest pitch forward (-Y); UpperLeg/LowerLeg bend backward (+Y);
                 UpperArm/LowerArm swing backward (+Y); Foot plantarflexes (toes down).
    -X rotation: Spine/Chest pitch back (+Y); UpperLeg swings forward (-Y);
                 UpperArm/LowerArm swing/bend forward (-Y); Foot dorsiflexes (toes up).
    +Y rotation: Tilts/rolls +Z bone toward +X (left). Wait: (0,0,1) x_rot_Y(+a) = (sin a, 0, cos a).
                 For downward arm (-Z): (0,0,-1) rot_Y(+a) = (-sin a, 0, -cos a).
    +Z rotation: Yaw CCW looking from above (+X toward -Y? No: X x Y = Z, so (1,0,0)->(0,1,0),
                 meaning +Z rotates front (-Y) toward +X (left)!).
"""

from __future__ import annotations

import math
from pathlib import Path
from typing import Dict, Iterable, List, Optional, Sequence, Tuple

import bpy
from mathutils import Euler, Matrix, Quaternion, Vector

SCRIPT_DIR = Path(__file__).resolve().parent
BLENDER_DIR = SCRIPT_DIR.parent
REPO_ROOT = BLENDER_DIR.parent.parent
PLAYER_MODULAR_BLEND = BLENDER_DIR / "player_modular.blend"
PLAYER_RIG_GLB = REPO_ROOT / "assets" / "characters" / "player" / "player_rig.glb"
ANIM_OUT_DIR = REPO_ROOT / "assets" / "characters" / "player" / "animations"

SCENE_FPS = 50

EXPECTED_BONES: Tuple[str, ...] = (
    "Root",
    "Hips",
    "Spine",
    "Chest",
    "Neck",
    "Head",
    "Shoulder.L",
    "UpperArm.L",
    "LowerArm.L",
    "Hand.L",
    "Shoulder.R",
    "UpperArm.R",
    "LowerArm.R",
    "Hand.R",
    "UpperLeg.L",
    "LowerLeg.L",
    "Foot.L",
    "Toe.L",
    "UpperLeg.R",
    "LowerLeg.R",
    "Foot.R",
    "Toe.R",
)

# Rest-pose vertical offset from bone anchor down to boot sole bottom (meters).
# Matches build_player_rig.py landmarks: ankle Z=0.086 (heel sits 0.086 m below ankle),
# ball Z=0.028, toe tip Z=0.022 (Mesh_Boots min Z = 0.000).
HEEL_SOLE_OFFSET_Z = 0.086
BALL_SOLE_OFFSET_Z = 0.028
TOE_SOLE_OFFSET_Z = 0.022


def world_rot_to_bone_quat(
    arm_obj: bpy.types.Object,
    bone_name: str,
    rx_deg: float = 0.0,
    ry_deg: float = 0.0,
    rz_deg: float = 0.0,
) -> Quaternion:
    """Convert a world-space XYZ Euler delta (degrees) to a PoseBone local quaternion."""
    bone = arm_obj.data.bones[bone_name]
    rest_3x3 = bone.matrix_local.to_3x3()
    world_mat = Euler(
        (math.radians(rx_deg), math.radians(ry_deg), math.radians(rz_deg)),
        "XYZ",
    ).to_matrix()
    local_mat = rest_3x3.inverted() @ world_mat @ rest_3x3
    return local_mat.to_quaternion().normalized()


def set_bone_world_rot(
    arm_obj: bpy.types.Object,
    bone_name: str,
    rx_deg: float = 0.0,
    ry_deg: float = 0.0,
    rz_deg: float = 0.0,
    prev_quat: Optional[Quaternion] = None,
) -> Quaternion:
    """Apply world-space delta rotation to a PoseBone with quaternion hemisphere continuity."""
    pb = arm_obj.pose.bones[bone_name]
    pb.rotation_mode = "QUATERNION"
    q = world_rot_to_bone_quat(arm_obj, bone_name, rx_deg, ry_deg, rz_deg)
    if prev_quat is not None and q.dot(prev_quat) < 0.0:
        q = -q
    pb.rotation_quaternion = q
    return q


def set_bone_world_delta_location(
    arm_obj: bpy.types.Object,
    bone_name: str,
    world_offset: Vector,
) -> None:
    """Set PoseBone.location from a world-space offset vector."""
    bone = arm_obj.data.bones[bone_name]
    pb = arm_obj.pose.bones[bone_name]
    local_offset = bone.matrix_local.to_3x3().inverted() @ world_offset
    pb.location = local_offset


def get_action_fcurves(action: bpy.types.Action) -> List[bpy.types.FCurve]:
    """Safely retrieve FCurves across Blender 5.x slotted/layered actions and legacy API."""
    fcurves: List[bpy.types.FCurve] = []
    if hasattr(action, "layers") and action.layers:
        for layer in action.layers:
            for strip in layer.strips:
                if hasattr(strip, "channelbags"):
                    for bag in strip.channelbags:
                        fcurves.extend(list(bag.fcurves))
    elif hasattr(action, "fcurves"):
        fcurves.extend(list(action.fcurves))
    return fcurves


def set_action_interpolation(action: bpy.types.Action, mode: str = "LINEAR") -> int:
    """Set keyframe interpolation on all FCurves in an action (Blender 5.3 safe)."""
    fcurves = get_action_fcurves(action)
    for fc in fcurves:
        for kp in fc.keyframe_points:
            kp.interpolation = mode
            if mode == "BEZIER":
                kp.handle_left_type = "AUTO_CLAMPED"
                kp.handle_right_type = "AUTO_CLAMPED"
        fc.update()
    return len(fcurves)


def _weighted_quat_slerp(
    q_prev: Quaternion,
    q_curr: Quaternion,
    q_next: Quaternion,
    strength: float,
) -> Quaternion:
    """Compute hemisphere-safe [0.5*s, 1.0 - s, 0.5*s] temporal quaternion SLERP."""
    qp = q_prev.normalized()
    qc = q_curr.normalized()
    qn = q_next.normalized()
    if qp.dot(qc) < 0.0:
        qp = -qp
    if qn.dot(qc) < 0.0:
        qn = -qn
    q_neighbors = qp.slerp(qn, 0.5).normalized()
    if q_neighbors.dot(qc) < 0.0:
        q_neighbors = -q_neighbors
    return qc.slerp(q_neighbors, strength).normalized()


def smooth_action_curves(
    arm_obj: bpy.types.Object,
    action: bpy.types.Action,
    frame_start: int,
    frame_end: int,
    looping: bool = False,
    strength: float = 0.30,
    lock_frames: Optional[Iterable[int]] = None,
) -> int:
    """Smooth baked action poses with temporal quaternion-SLERP and linear root/hips blend.

    Uses weights [0.5 * s, 1.0 - s, 0.5 * s] on bone rotations and Root/Hips locations.
    - When looping=True, wraps periodically across [frame_start, frame_end) and enforces
      exact loop closure by copying frame_start onto frame_end afterwards.
    - When looping=False, locks frame_start, frame_end, and any frames in lock_frames.
    Writes smoothed keys back cleanly across Blender 5.3 slotted/layered actions.
    """
    s = max(0.0, min(1.0, float(strength)))
    if frame_end <= frame_start or s <= 0.0:
        return 0

    scene = bpy.context.scene
    orig_frame = scene.frame_current
    prev_action = arm_obj.animation_data.action if arm_obj.animation_data is not None else None
    if arm_obj.animation_data is None:
        arm_obj.animation_data_create()
    arm_obj.animation_data.action = action

    locked = {int(f) for f in (lock_frames or ())}
    if not looping:
        locked.add(frame_start)
        locked.add(frame_end)

    sample_end = frame_end if looping else (frame_end + 1)
    sample_count = sample_end - frame_start
    if sample_count < 3:
        if arm_obj.animation_data.action != prev_action:
            arm_obj.animation_data.action = prev_action
        scene.frame_set(orig_frame)
        return 0

    bone_names = [pb.name for pb in arm_obj.pose.bones]
    loc_bones = [name for name in ("Root", "Hips") if name in arm_obj.pose.bones]

    orig_rots: Dict[str, List[Quaternion]] = {name: [] for name in bone_names}
    orig_locs: Dict[str, List[Vector]] = {name: [] for name in loc_bones}

    for f in range(frame_start, sample_end):
        scene.frame_set(f)
        bpy.context.view_layer.update()
        for name in bone_names:
            pb = arm_obj.pose.bones[name]
            orig_rots[name].append(pb.rotation_quaternion.copy().normalized())
        for name in loc_bones:
            pb = arm_obj.pose.bones[name]
            orig_locs[name].append(pb.location.copy())

    smooth_rots: Dict[str, List[Quaternion]] = {name: [] for name in bone_names}
    smooth_locs: Dict[str, List[Vector]] = {name: [] for name in loc_bones}
    w_side = 0.5 * s
    w_mid = 1.0 - s

    for i in range(sample_count):
        f = frame_start + i
        if f in locked:
            for name in bone_names:
                q = orig_rots[name][i].copy()
                if i > 0 and q.dot(smooth_rots[name][i - 1]) < 0.0:
                    q = -q
                smooth_rots[name].append(q)
            for name in loc_bones:
                smooth_locs[name].append(orig_locs[name][i].copy())
            continue

        if looping:
            i_prev = (i - 1) % sample_count
            i_next = (i + 1) % sample_count
        else:
            i_prev = max(0, i - 1)
            i_next = min(sample_count - 1, i + 1)

        for name in bone_names:
            q_s = _weighted_quat_slerp(
                orig_rots[name][i_prev],
                orig_rots[name][i],
                orig_rots[name][i_next],
                s,
            )
            if i > 0 and q_s.dot(smooth_rots[name][i - 1]) < 0.0:
                q_s = -q_s
            smooth_rots[name].append(q_s)

        for name in loc_bones:
            p_s = (
                orig_locs[name][i_prev] * w_side
                + orig_locs[name][i] * w_mid
                + orig_locs[name][i_next] * w_side
            )
            smooth_locs[name].append(p_s)

    for i in range(sample_count):
        f = frame_start + i
        scene.frame_set(f)
        for name in bone_names:
            pb = arm_obj.pose.bones[name]
            pb.rotation_mode = "QUATERNION"
            pb.rotation_quaternion = smooth_rots[name][i].copy()
        for name in loc_bones:
            pb = arm_obj.pose.bones[name]
            pb.location = smooth_locs[name][i].copy()
        keyframe_all_bones(arm_obj, f)

    if looping:
        enforce_exact_loop_closure(arm_obj, frame_start, frame_end)

    fcurves = get_action_fcurves(action)
    for fc in fcurves:
        fc.update()

    if arm_obj.animation_data.action != prev_action:
        arm_obj.animation_data.action = prev_action
    scene.frame_set(orig_frame)
    bpy.context.view_layer.update()
    return sample_count


def prepare_armature_only_scene(
    action_name: str,
    frame_start: int,
    frame_end: int,
    fps: int = SCENE_FPS,
    keep_boots_for_audit: bool = False,
) -> Tuple[bpy.types.Object, bpy.types.Action, Optional[bpy.types.Object]]:
    """Open player_modular.blend cleanly, strip non-armature objects, and create a fresh Action.

    Never modifies player_modular.blend on disk.
    """
    if not PLAYER_MODULAR_BLEND.exists():
        raise FileNotFoundError(f"Source blend not found: {PLAYER_MODULAR_BLEND}")

    bpy.ops.wm.open_mainfile(filepath=str(PLAYER_MODULAR_BLEND))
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

    # Remove orphaned mesh/material/image datablocks when building pure animation .blend files.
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

    # Reset all pose bones to clean identity quaternion mode.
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


def keyframe_all_bones(arm_obj: bpy.types.Object, frame: int) -> None:
    """Insert location/rotation/scale keyframes on Root and Hips, rotation on all others."""
    for pb in arm_obj.pose.bones:
        pb.rotation_mode = "QUATERNION"
        pb.keyframe_insert(data_path="rotation_quaternion", frame=frame, group=pb.name)
        if pb.name in ("Root", "Hips"):
            pb.keyframe_insert(data_path="location", frame=frame, group=pb.name)


def enforce_exact_loop_closure(arm_obj: bpy.types.Object, frame_start: int, frame_end: int) -> None:
    """Copy exact evaluated pose at frame_start onto frame_end to guarantee seamless looping."""
    scene = bpy.context.scene
    scene.frame_set(frame_start)
    bpy.context.view_layer.update()
    snapshot: Dict[str, Tuple[Vector, Quaternion]] = {}
    for pb in arm_obj.pose.bones:
        snapshot[pb.name] = (pb.location.copy(), pb.rotation_quaternion.copy())

    scene.frame_set(frame_end)
    for pb in arm_obj.pose.bones:
        loc, quat = snapshot[pb.name]
        pb.location = loc.copy()
        pb.rotation_quaternion = quat.copy()
    keyframe_all_bones(arm_obj, frame_end)


def compute_boot_min_z(arm_obj: bpy.types.Object, boots_obj: Optional[bpy.types.Object] = None) -> float:
    """Return lowest boot sole height (meters) using skinned Mesh_Boots or analytic anchors."""
    if boots_obj is not None:
        depsgraph = bpy.context.evaluated_depsgraph_get()
        eval_obj = boots_obj.evaluated_get(depsgraph)
        mesh = eval_obj.to_mesh()
        try:
            mw = eval_obj.matrix_world
            min_z = min((mw @ v.co).z for v in mesh.vertices)
        finally:
            eval_obj.to_mesh_clear()
        return min_z

    min_z = 999.0
    for side in ("L", "R"):
        foot_pb = arm_obj.pose.bones[f"Foot.{side}"]
        toe_pb = arm_obj.pose.bones[f"Toe.{side}"]
        heel_world = arm_obj.matrix_world @ foot_pb.head
        ball_world = arm_obj.matrix_world @ foot_pb.tail
        toe_world = arm_obj.matrix_world @ toe_pb.tail
        min_z = min(
            min_z,
            heel_world.z - HEEL_SOLE_OFFSET_Z,
            ball_world.z - BALL_SOLE_OFFSET_Z,
            toe_world.z - TOE_SOLE_OFFSET_Z,
        )
    return min_z


def align_stance_feet_to_floor(
    arm_obj: bpy.types.Object,
    hips_world_offset: Vector,
    floor_target_z: float = 0.0,
    min_allowed_offset_z: float = -0.30,
    flight_lift_z: float = 0.0,
) -> float:
    """Solve Hips vertical offset shift so the lowest foot sole rests at >= floor_target_z + flight_lift_z.

    When flight_lift_z > 0.0, running/sprinting cycles achieve authentic airborne flight phase
    while guaranteeing zero ground clipping during stance.
    """
    target_z = floor_target_z + max(0.0, flight_lift_z)
    set_bone_world_delta_location(arm_obj, "Hips", hips_world_offset)
    bpy.context.view_layer.update()
    lowest = compute_boot_min_z(arm_obj, None)
    if lowest < target_z:
        shift = target_z - lowest
        new_z = max(min_allowed_offset_z, hips_world_offset.z + shift)
        set_bone_world_delta_location(arm_obj, "Hips", Vector((hips_world_offset.x, hips_world_offset.y, new_z)))
        bpy.context.view_layer.update()
        return shift
    return 0.0


def export_armature_anim_glb(arm_obj: bpy.types.Object, glb_path: Path) -> None:
    """Export ONLY the canonical Armature and its active Action as an animation-only .glb."""
    glb_path.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    arm_obj.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj

    bpy.ops.export_scene.gltf(
        filepath=str(glb_path),
        export_format="GLB",
        export_yup=True,
        export_animations=True,
        export_skins=False,
        export_def_bones=False,
        export_apply=False,
        export_optimize_animation_size=False,
        export_force_sampling=True,
        export_frame_range=True,
        export_animation_mode="ACTIONS",
        export_nla_strips=False,
        export_anim_single_armature=True,
        use_selection=True,
        export_materials="NONE",
        export_texcoords=False,
        export_normals=False,
    )


def save_anim_blend_and_export(
    arm_obj: bpy.types.Object,
    action: bpy.types.Action,
    blend_path: Path,
    glb_path: Path,
    interpolation: str = "BEZIER",
) -> None:
    """Ensure only Armature remains, finalize FCurves, save .blend, and export animation .glb."""
    for obj in list(bpy.data.objects):
        if obj != arm_obj:
            bpy.data.objects.remove(obj, do_unlink=True)
    for mesh in list(bpy.data.meshes):
        if mesh.users == 0:
            bpy.data.meshes.remove(mesh)
    for mat in list(bpy.data.materials):
        if mat.users == 0:
            bpy.data.materials.remove(mat)

    assert len([o for o in bpy.data.objects if o.type == "MESH"]) == 0, "Animation .blend must contain 0 meshes"
    assert len([o for o in bpy.data.objects if o.type == "ARMATURE"]) == 1, "Animation .blend must contain 1 armature"
    assert len(bpy.data.actions) == 1, f"Expected 1 action, got {len(bpy.data.actions)}"

    fc_count = set_action_interpolation(action, interpolation)
    print(f"Action '{action.name}': {fc_count} FCurves set to {interpolation}")

    blend_path.parent.mkdir(parents=True, exist_ok=True)
    bpy.context.scene.frame_set(bpy.context.scene.frame_start)
    bpy.ops.wm.save_as_mainfile(filepath=str(blend_path))
    export_armature_anim_glb(arm_obj, glb_path)
    print(f"Saved: {blend_path} ({blend_path.stat().st_size} bytes)")
    print(f"Exported: {glb_path} ({glb_path.stat().st_size} bytes)")


def audit_pose_clip(
    arm_obj: bpy.types.Object,
    action_name: str,
    frame_start: int,
    frame_end: int,
    expected_duration_s: float,
    require_contralateral: bool = False,
    min_stride_sweep_m: float = 0.0,
    boots_obj: Optional[bpy.types.Object] = None,
) -> Dict[str, float]:
    """Run programmatic anatomical, grounding, loop, and amplitude audit on the active clip."""
    scene = bpy.context.scene
    fps = scene.render.fps / scene.render.fps_base
    duration_s = (frame_end - frame_start) / fps
    assert abs(duration_s - expected_duration_s) <= 0.02, (
        f"{action_name}: duration {duration_s:.4f}s != expected {expected_duration_s:.4f}s"
    )

    bones = arm_obj.data.bones
    assert len(bones) == 22, f"{action_name}: expected 22 bones, got {len(bones)}"
    assert {b.name for b in bones} == set(EXPECTED_BONES), f"{action_name}: bone set mismatch"

    max_root_pos_err = 0.0
    max_root_rot_err = 0.0
    min_boot_z = 999.0
    max_boot_z = -999.0
    min_knee_back_y_offset = 999.0
    max_knee_back_y_offset = -999.0
    max_foot_lead_sweep = 0.0
    max_torso_lean_deg = 0.0
    min_hips_z = 999.0
    max_hips_z = -999.0
    contra_samples = 0
    contra_matches = 0
    foot_y_hist: Dict[str, List[float]] = {"L": [], "R": []}
    knee_flex_deg_hist: Dict[str, List[float]] = {"L": [], "R": []}
    hand_quats: Dict[str, List[Quaternion]] = {"L": [], "R": []}
    ua_quats: Dict[str, List[Quaternion]] = {"L": [], "R": []}

    start_snapshot: Dict[str, Tuple[Vector, Quaternion]] = {}
    end_snapshot: Dict[str, Tuple[Vector, Quaternion]] = {}

    for f in range(frame_start, frame_end + 1):
        scene.frame_set(f)
        bpy.context.view_layer.update()

        root_pb = arm_obj.pose.bones["Root"]
        max_root_pos_err = max(max_root_pos_err, root_pb.location.length)
        max_root_rot_err = max(max_root_rot_err, root_pb.rotation_quaternion.angle)

        if f == frame_start:
            for pb in arm_obj.pose.bones:
                start_snapshot[pb.name] = (pb.location.copy(), pb.rotation_quaternion.copy())
        if f == frame_end:
            for pb in arm_obj.pose.bones:
                end_snapshot[pb.name] = (pb.location.copy(), pb.rotation_quaternion.copy())

        hips_pb = arm_obj.pose.bones["Hips"]
        min_hips_z = min(min_hips_z, hips_pb.head.z)
        max_hips_z = max(max_hips_z, hips_pb.head.z)

        # Forward torso lean angle in sagittal plane (Spine head -> Chest tail).
        chest_pb = arm_obj.pose.bones["Chest"]
        torso_vec = (chest_pb.tail - hips_pb.head).normalized()
        # Blender front is -Y, up is +Z -> positive lean when torso_vec.y < 0.
        torso_lean_deg = math.degrees(math.atan2(-torso_vec.y, torso_vec.z))
        max_torso_lean_deg = max(max_torso_lean_deg, torso_lean_deg)

        boot_z = compute_boot_min_z(arm_obj, boots_obj)
        min_boot_z = min(min_boot_z, boot_z)
        max_boot_z = max(max_boot_z, boot_z)

        # Backward knee flexion check: ankle Y relative to straight line from hip through knee.
        # In local bone-independent check: compare LowerLeg vector dot vs UpperLeg forward angle.
        # Positive (ankle_y - expected_straight_ankle_y) means foot/shin bent BACK toward +Y!
        for side in ("L", "R"):
            ul = arm_obj.pose.bones[f"UpperLeg.{side}"]
            ll = arm_obj.pose.bones[f"LowerLeg.{side}"]
            thigh_dir = (ul.tail - ul.head).normalized()
            shin_dir = (ll.tail - ll.head).normalized()
            # Project onto sagittal (Y, Z) plane; cross product y*z' - z*y'.
            # Since vectors point downward (-Z): straight down is (0, -1).
            # Bend backward means shin pitches toward +Y relative to thigh:
            # thigh=(ty, tz), shin=(sy, sz): sy*tz - sz*ty > 0 when shin is more +Y than thigh.
            sag_cross = shin_dir.y * thigh_dir.z - shin_dir.z * thigh_dir.y
            # Using angle convention: straight = 0, backward bend = negative/positive check:
            # Test: thigh=(0,-1), shin=(+0.5,-0.866) -> 0.5*(-1) - (-0.866)*0 = -0.5 < 0!
            # So knee_flex_signed = -sag_cross is POSITIVE when bending backward (+Y)!
            knee_flex_signed = -sag_cross
            min_knee_back_y_offset = min(min_knee_back_y_offset, knee_flex_signed)
            max_knee_back_y_offset = max(max_knee_back_y_offset, knee_flex_signed)

            knee_angle_deg = math.degrees(math.asin(max(-1.0, min(1.0, knee_flex_signed))))
            knee_flex_deg_hist[side].append(knee_angle_deg)
            foot_y_hist[side].append(arm_obj.pose.bones[f"Foot.{side}"].head.y)
            hand_quats[side].append(arm_obj.pose.bones[f"Hand.{side}"].rotation_quaternion.copy())
            ua_quats[side].append(arm_obj.pose.bones[f"UpperArm.{side}"].rotation_quaternion.copy())

        foot_l = arm_obj.pose.bones["Foot.L"]
        foot_r = arm_obj.pose.bones["Foot.R"]
        hand_l = arm_obj.pose.bones["Hand.L"]
        hand_r = arm_obj.pose.bones["Hand.R"]

        leg_sep_y = foot_r.head.y - foot_l.head.y  # > 0 when L leg is forward (-Y)
        arm_sep_y = hand_l.tail.y - hand_r.tail.y  # > 0 when R arm is forward (-Y)
        max_foot_lead_sweep = max(max_foot_lead_sweep, abs(leg_sep_y))

        if abs(leg_sep_y) > 0.08:
            contra_samples += 1
            if leg_sep_y * arm_sep_y > 0.0:
                contra_matches += 1

    # Loop closure check
    max_loop_loc_err = 0.0
    max_loop_rot_err = 0.0
    for bname in EXPECTED_BONES:
        loc0, q0 = start_snapshot[bname]
        loc1, q1 = end_snapshot[bname]
        max_loop_loc_err = max(max_loop_loc_err, (loc1 - loc0).length)
        dq = abs(q0.dot(q1))
        rot_err = 2.0 * math.acos(min(1.0, dq))
        max_loop_rot_err = max(max_loop_rot_err, rot_err)

    def _quat_p2p_deg(qs: Sequence[Quaternion]) -> float:
        max_sep = 0.0
        for i in range(len(qs)):
            qi = qs[i]
            for j in range(i + 1, len(qs)):
                dq = abs(qi.dot(qs[j]))
                max_sep = max(max_sep, 2.0 * math.acos(min(1.0, dq)))
        return math.degrees(max_sep)

    hand_l_p2p = _quat_p2p_deg(hand_quats["L"])
    hand_r_p2p = _quat_p2p_deg(hand_quats["R"])
    ua_l_p2p = _quat_p2p_deg(ua_quats["L"])
    ua_r_p2p = _quat_p2p_deg(ua_quats["R"])

    # Compute mean swing-phase vs stance-phase knee flexion from sagittal foot velocity.
    swing_knees: List[float] = []
    stance_knees: List[float] = []
    for side in ("L", "R"):
        ys = foot_y_hist[side]
        ks = knee_flex_deg_hist[side]
        for i in range(len(ys) - 1):
            dy = ys[i + 1] - ys[i]
            k_mid = 0.5 * (ks[i] + ks[i + 1])
            if dy < -0.002:
                swing_knees.append(k_mid)
            elif dy > 0.002:
                stance_knees.append(k_mid)
    mean_swing_knee = sum(swing_knees) / len(swing_knees) if swing_knees else 0.0
    mean_stance_knee = sum(stance_knees) / len(stance_knees) if stance_knees else 0.0

    contra_ratio = (contra_matches / contra_samples) if contra_samples > 0 else 1.0

    assert max_root_pos_err <= 1e-5, f"{action_name}: Root moved {max_root_pos_err:.6f} m"
    assert max_root_rot_err <= 1e-5, f"{action_name}: Root rotated {max_root_rot_err:.6f} rad"
    assert max_loop_loc_err <= 1e-4, f"{action_name}: loop loc err {max_loop_loc_err:.6f} m"
    assert max_loop_rot_err <= 1e-3, f"{action_name}: loop rot err {max_loop_rot_err:.6f} rad"
    assert min_knee_back_y_offset >= -0.02, (
        f"{action_name}: knee hyperextended forward! min_knee_flex={min_knee_back_y_offset:.4f}"
    )
    assert min_boot_z >= -0.02, f"{action_name}: boot sole clipped below -0.02 m! min_z={min_boot_z:.4f}"
    assert max_foot_lead_sweep >= min_stride_sweep_m, (
        f"{action_name}: stride sweep {max_foot_lead_sweep:.4f} < {min_stride_sweep_m:.4f}"
    )
    if require_contralateral:
        assert contra_samples > 0 and contra_ratio >= 0.90, (
            f"{action_name}: contralateral ratio too low ({contra_matches}/{contra_samples} = {contra_ratio:.2f})"
        )
        assert swing_knees and stance_knees and mean_swing_knee > mean_stance_knee, (
            f"{action_name}: inverted gait knee flexion! mean swing={mean_swing_knee:.1f}deg <= stance={mean_stance_knee:.1f}deg"
        )
    if action_name in ("Jog", "Sprint"):
        assert hand_l_p2p > 3.0 and hand_r_p2p > 3.0, (
            f"{action_name}: hands too static! P2P L={hand_l_p2p:.2f}deg, R={hand_r_p2p:.2f}deg (need > 3.0)"
        )

    metrics = {
        "duration_s": duration_s,
        "min_boot_z": min_boot_z,
        "max_boot_z": max_boot_z,
        "min_knee_flex": min_knee_back_y_offset,
        "max_knee_flex": max_knee_back_y_offset,
        "mean_swing_knee_deg": mean_swing_knee,
        "mean_stance_knee_deg": mean_stance_knee,
        "max_foot_sweep_m": max_foot_lead_sweep,
        "max_torso_lean_deg": max_torso_lean_deg,
        "hips_bob_m": max_hips_z - min_hips_z,
        "contra_ratio": contra_ratio,
        "ua_l_p2p_deg": ua_l_p2p,
        "ua_r_p2p_deg": ua_r_p2p,
        "hand_l_p2p_deg": hand_l_p2p,
        "hand_r_p2p_deg": hand_r_p2p,
        "max_loop_loc_err": max_loop_loc_err,
        "max_loop_rot_err": max_loop_rot_err,
    }
    print(
        f"[AUDIT PASS] {action_name:<12} dur={duration_s:.2f}s | bootZ=[{min_boot_z:.4f}, {max_boot_z:.4f}]m | "
        f"kneeFlex=[{min_knee_back_y_offset:.3f}, {max_knee_back_y_offset:.3f}] "
        f"(sw={mean_swing_knee:.1f}/st={mean_stance_knee:.1f}deg) | "
        f"sweep={max_foot_lead_sweep:.3f}m | lean={max_torso_lean_deg:.1f}deg | "
        f"bob={metrics['hips_bob_m']:.3f}m | contra={contra_ratio:.2f} | "
        f"uaP2P=({ua_l_p2p:.1f},{ua_r_p2p:.1f})deg | handP2P=({hand_l_p2p:.1f},{hand_r_p2p:.1f})deg | "
        f"loopErr=({max_loop_loc_err:.5f}m, {max_loop_rot_err:.5f}rad)"
    )
    return metrics


def _read_glb_json(glb_path: Path) -> Dict[str, object]:
    import json
    import struct

    data = glb_path.read_bytes()
    assert data[:4] == b"glTF", f"{glb_path.name}: invalid GLB magic"
    json_len = struct.unpack_from("<I", data, 12)[0]
    chunk_type = data[16:20]
    assert chunk_type == b"JSON", f"{glb_path.name}: missing JSON chunk"
    return json.loads(data[20 : 20 + json_len].decode("utf-8"))


def audit_reimported_glb(glb_path: Path, expected_action_name: str, expected_duration_s: float) -> None:
    """Verify GLB container JSON and Blender re-import contract for an animation-only .glb."""
    assert glb_path.exists(), f"Missing exported GLB: {glb_path}"

    # 1. Strict GLB JSON container check (0 meshes, 0 skins, exact 22 bones, 1 animation).
    g = _read_glb_json(glb_path)
    meshes_json = g.get("meshes", [])
    skins_json = g.get("skins", [])
    nodes_json = g.get("nodes", [])
    anims_json = g.get("animations", [])
    accessors_json = g.get("accessors", [])

    assert len(meshes_json) == 0, f"{glb_path.name}: expected 0 meshes in GLB, got {len(meshes_json)}"
    assert len(skins_json) == 0, f"{glb_path.name}: expected 0 skins in GLB, got {len(skins_json)}"
    node_names = {str(n.get("name", "")) for n in nodes_json}
    expected_set = set(EXPECTED_BONES)
    assert expected_set.issubset(node_names), (
        f"{glb_path.name}: missing bone nodes {expected_set - node_names}"
    )
    extra_nodes = node_names - expected_set - {"Armature"}
    assert not extra_nodes, f"{glb_path.name}: unexpected nodes {extra_nodes}"
    assert len(anims_json) == 1, f"{glb_path.name}: expected 1 animation, got {len(anims_json)}"

    anim = anims_json[0]
    anim_name = str(anim.get("name", ""))
    assert anim_name == expected_action_name, (
        f"{glb_path.name}: animation name '{anim_name}' != expected '{expected_action_name}'"
    )
    # Read max timestamp across all samplers.
    max_t = 0.0
    for sampler in anim.get("samplers", []):
        acc = accessors_json[sampler["input"]]
        acc_max = acc.get("max", [0.0])
        if acc_max:
            max_t = max(max_t, float(acc_max[0]))
    assert abs(max_t - expected_duration_s) <= 0.02, (
        f"{glb_path.name}: GLB duration {max_t:.4f}s != expected {expected_duration_s:.4f}s"
    )

    # 2. Verify Blender re-imports cleanly with 0 meshes and all 22 bone nodes intact.
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(glb_path))
    re_meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    assert len(re_meshes) == 0, f"{glb_path.name}: re-import produced meshes {[m.name for m in re_meshes]}"
    re_names = {o.name for o in bpy.data.objects}
    assert expected_set.issubset(re_names), (
        f"{glb_path.name}: re-import missing bone nodes {expected_set - re_names}"
    )

    print(
        f"[GLB PASS] {glb_path.name:<18} meshes=0 | skins=0 | bones=22 | "
        f"anim='{anim_name}' | channels={len(anim.get('channels', []))} | dur={max_t:.3f}s"
    )
