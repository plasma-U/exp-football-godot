"""Author the canonical 22-bone humanoid Armature in player_modular.blend (Phase V2, Step 001).

Idempotent headless Blender 5.3 script:
    "C:\\Program Files\\Blender Foundation\\Blender 5.3\\blender.exe" --background --python assets_src/blender/build_player_rig.py

Opens assets_src/blender/player_modular.blend, creates or cleanly rebuilds the
single `Armature` object with exactly 22 canonical bones aligned to the existing
1.80 m A-pose modular footballer meshes, preserves all 6 modular mesh objects
(geometry, UVs, material slots) strictly untouched, runs automated verification
assertions, and saves back to assets_src/blender/player_modular.blend.

Coordinate convention (Blender Z-up, front = -Y):
    +Z = up (boot soles at Z = 0.000, top of Mesh_Hair at Z = 1.800)
    -Y = forward
    +X = anatomical left (.L bones), -X = anatomical right (.R bones)
"""

from __future__ import annotations

import math
import sys
from pathlib import Path
from typing import Dict, List, Optional, Tuple

import bpy
from mathutils import Vector

SCRIPT_DIR = Path(__file__).resolve().parent
BLEND_PATH = SCRIPT_DIR / "player_modular.blend"

EXPECTED_MESH_MATS: Dict[str, str] = {
    "Mesh_Body": "Mat_Skin",
    "Mesh_Hair": "Mat_Hair",
    "Mesh_Jersey": "Mat_Jersey",
    "Mesh_Shorts": "Mat_Shorts",
    "Mesh_Socks": "Mat_Socks",
    "Mesh_Boots": "Mat_Boots",
}

EXPECTED_PARENTS: Dict[str, Optional[str]] = {
    "Root": None,
    "Hips": "Root",
    "Spine": "Hips",
    "Chest": "Spine",
    "Neck": "Chest",
    "Head": "Neck",
    "Shoulder.L": "Chest",
    "UpperArm.L": "Shoulder.L",
    "LowerArm.L": "UpperArm.L",
    "Hand.L": "LowerArm.L",
    "Shoulder.R": "Chest",
    "UpperArm.R": "Shoulder.R",
    "LowerArm.R": "UpperArm.R",
    "Hand.R": "LowerArm.R",
    "UpperLeg.L": "Hips",
    "LowerLeg.L": "UpperLeg.L",
    "Foot.L": "LowerLeg.L",
    "Toe.L": "Foot.L",
    "UpperLeg.R": "Hips",
    "LowerLeg.R": "UpperLeg.R",
    "Foot.R": "LowerLeg.R",
    "Toe.R": "Foot.R",
}

# Landmarks matching build_player_modular.py (meters, Blender Z-up, front = -Y).
LEG_X = 0.110
HIP_X = 0.098
SHOULDER_X = 0.172
SHOULDER_Y = 0.005
SHOULDER_Z = 1.372

ARM_DIR_UPPER = Vector((0.50, -0.02, -0.8658)).normalized()
UPPER_ARM_LEN = 0.290
ELBOW_POS_L = Vector((SHOULDER_X, SHOULDER_Y, SHOULDER_Z)) + ARM_DIR_UPPER * UPPER_ARM_LEN

ARM_DIR_FORE = Vector((0.46, -0.14, -0.8768)).normalized()
FORE_ARM_LEN = 0.260
WRIST_POS_L = ELBOW_POS_L + ARM_DIR_FORE * FORE_ARM_LEN
HAND_TIP_L = WRIST_POS_L + ARM_DIR_FORE * 0.145


def _mirror_x(v: Vector) -> Vector:
    return Vector((-v.x, v.y, v.z))


def _bone_specs() -> List[Tuple[str, Optional[str], Vector, Vector, bool, bool, Vector]]:
    """Return ordered list of canonical bone definitions.

    Tuple: (name, parent_name, head, tail, use_connect, use_deform, roll_align_vec)
    """
    hips_head = Vector((0.0, 0.004, 0.920))
    spine_head = Vector((0.0, 0.005, 1.060))
    chest_head = Vector((0.0, 0.004, 1.240))
    neck_head = Vector((0.0, 0.007, 1.445))
    head_head = Vector((0.0, -0.004, 1.555))
    head_tail = Vector((0.0, 0.004, 1.772))

    clav_l_head = Vector((0.055, 0.004, 1.375))
    sh_l = Vector((SHOULDER_X, SHOULDER_Y, SHOULDER_Z))
    el_l = ELBOW_POS_L.copy()
    wr_l = WRIST_POS_L.copy()
    ht_l = HAND_TIP_L.copy()

    hip_l = Vector((HIP_X, 0.004, 0.895))
    knee_l = Vector((LEG_X, -0.006, 0.500))
    ankle_l = Vector((LEG_X, 0.002, 0.086))
    ball_l = Vector((LEG_X, -0.116, 0.028))
    toe_tip_l = Vector((LEG_X, -0.195, 0.022))

    front_vec = Vector((0.0, -1.0, 0.0))
    up_vec = Vector((0.0, 0.0, 1.0))

    specs: List[Tuple[str, Optional[str], Vector, Vector, bool, bool, Vector]] = [
        # Core chain (6)
        ("Root", None, Vector((0.0, 0.0, 0.0)), Vector((0.0, 0.0, 0.200)), False, False, front_vec),
        ("Hips", "Root", hips_head, spine_head, False, True, front_vec),
        ("Spine", "Hips", spine_head, chest_head, True, True, front_vec),
        ("Chest", "Spine", chest_head, neck_head, True, True, front_vec),
        ("Neck", "Chest", neck_head, head_head, True, True, front_vec),
        ("Head", "Neck", head_head, head_tail, True, True, front_vec),
        # Left arm chain (4, X > 0)
        ("Shoulder.L", "Chest", clav_l_head, sh_l, False, True, front_vec),
        ("UpperArm.L", "Shoulder.L", sh_l, el_l, True, True, front_vec),
        ("LowerArm.L", "UpperArm.L", el_l, wr_l, True, True, front_vec),
        ("Hand.L", "LowerArm.L", wr_l, ht_l, True, True, front_vec),
        # Right arm chain (4, X < 0)
        ("Shoulder.R", "Chest", _mirror_x(clav_l_head), _mirror_x(sh_l), False, True, front_vec),
        ("UpperArm.R", "Shoulder.R", _mirror_x(sh_l), _mirror_x(el_l), True, True, front_vec),
        ("LowerArm.R", "UpperArm.R", _mirror_x(el_l), _mirror_x(wr_l), True, True, front_vec),
        ("Hand.R", "LowerArm.R", _mirror_x(wr_l), _mirror_x(ht_l), True, True, front_vec),
        # Left leg chain (4, X > 0)
        ("UpperLeg.L", "Hips", hip_l, knee_l, False, True, front_vec),
        ("LowerLeg.L", "UpperLeg.L", knee_l, ankle_l, True, True, front_vec),
        ("Foot.L", "LowerLeg.L", ankle_l, ball_l, True, True, up_vec),
        ("Toe.L", "Foot.L", ball_l, toe_tip_l, True, True, up_vec),
        # Right leg chain (4, X < 0)
        ("UpperLeg.R", "Hips", _mirror_x(hip_l), _mirror_x(knee_l), False, True, front_vec),
        ("LowerLeg.R", "UpperLeg.R", _mirror_x(knee_l), _mirror_x(ankle_l), True, True, front_vec),
        ("Foot.R", "LowerLeg.R", _mirror_x(ankle_l), _mirror_x(ball_l), True, True, up_vec),
        ("Toe.R", "Foot.R", _mirror_x(ball_l), _mirror_x(toe_tip_l), True, True, up_vec),
    ]
    return specs


def _snapshot_meshes() -> Dict[str, Dict[str, object]]:
    snap: Dict[str, Dict[str, object]] = {}
    for name in EXPECTED_MESH_MATS:
        obj = bpy.data.objects.get(name)
        assert obj is not None and obj.type == "MESH", f"Missing required mesh: {name}"
        mesh = obj.data
        mesh.calc_loop_triangles()
        snap[name] = {
            "verts": len(mesh.vertices),
            "tris": len(mesh.loop_triangles),
            "uv_layers": [uv.name for uv in mesh.uv_layers],
            "materials": [slot.material.name if slot.material else None for slot in obj.material_slots],
        }
    return snap


def _remove_existing_armatures() -> None:
    if bpy.context.active_object and bpy.context.active_object.mode != "OBJECT":
        bpy.ops.object.mode_set(mode="OBJECT")
    to_remove = [obj for obj in bpy.data.objects if obj.type == "ARMATURE"]
    for obj in to_remove:
        bpy.data.objects.remove(obj, do_unlink=True)
    # Clean orphaned armature datablocks so repeated runs leave zero Armature.001 leftovers.
    for arm_data in list(bpy.data.armatures):
        if arm_data.users == 0:
            bpy.data.armatures.remove(arm_data)


def _clear_actions() -> None:
    for act in list(bpy.data.actions):
        bpy.data.actions.remove(act, do_unlink=True)


def _build_armature() -> bpy.types.Object:
    _remove_existing_armatures()

    arm_data = bpy.data.armatures.new("Armature")
    arm_obj = bpy.data.objects.new("Armature", arm_data)
    arm_obj.location = (0.0, 0.0, 0.0)
    arm_obj.rotation_euler = (0.0, 0.0, 0.0)
    arm_obj.scale = (1.0, 1.0, 1.0)
    bpy.context.scene.collection.objects.link(arm_obj)

    bpy.ops.object.select_all(action="DESELECT")
    arm_obj.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")

    edit_bones = arm_data.edit_bones
    created: Dict[str, bpy.types.EditBone] = {}
    for name, parent_name, head, tail, use_connect, use_deform, roll_vec in _bone_specs():
        eb = edit_bones.new(name)
        eb.head = head
        eb.tail = tail
        eb.use_deform = use_deform
        eb.align_roll(roll_vec)
        if parent_name is not None:
            eb.parent = created[parent_name]
            eb.use_connect = use_connect
        created[name] = eb

    bpy.ops.object.mode_set(mode="OBJECT")

    # Configure display for clean Blender inspection.
    arm_data.display_type = "OCTAHEDRAL"
    arm_obj.show_in_front = True
    return arm_obj


def _verify(before_snap: Dict[str, Dict[str, object]]) -> None:
    armatures = [obj for obj in bpy.data.objects if obj.type == "ARMATURE"]
    assert len(armatures) == 1, f"Expected 1 armature, found {len(armatures)}: {[a.name for a in armatures]}"
    arm_obj = armatures[0]
    assert arm_obj.name == "Armature", f"Expected armature named 'Armature', got '{arm_obj.name}'"
    assert arm_obj.location.length <= 1e-6, f"Armature location not origin: {arm_obj.location}"
    assert Vector(arm_obj.rotation_euler).length <= 1e-6, f"Armature rotation not zero: {arm_obj.rotation_euler}"
    assert (arm_obj.scale - Vector((1.0, 1.0, 1.0))).length <= 1e-6, f"Armature scale not unit: {arm_obj.scale}"

    bones = arm_obj.data.bones
    assert len(bones) == 22, f"Expected 22 bones, found {len(bones)}"
    bone_names = {b.name for b in bones}
    assert bone_names == set(EXPECTED_PARENTS.keys()), (
        f"Bone mismatch. Missing={set(EXPECTED_PARENTS.keys()) - bone_names}, "
        f"Extra={bone_names - set(EXPECTED_PARENTS.keys())}"
    )

    for name, expected_parent in EXPECTED_PARENTS.items():
        b = bones[name]
        actual_parent = b.parent.name if b.parent else None
        assert actual_parent == expected_parent, f"Bone {name} parent={actual_parent}, expected={expected_parent}"

    root = bones["Root"]
    assert root.head_local.length <= 1e-6, f"Root head not at origin: {root.head_local}"
    assert root.use_deform is False, "Root must have use_deform = False"
    for name in EXPECTED_PARENTS:
        if name == "Root":
            continue
        assert bones[name].use_deform is True, f"Bone {name} must have use_deform = True"

    # Bilateral .L/.R sign & mirror symmetry check (<= 0.0005 m).
    max_sym_err = 0.0
    for name in EXPECTED_PARENTS:
        if name.endswith(".L"):
            r_name = name[:-2] + ".R"
            bl = bones[name]
            br = bones[r_name]
            assert bl.head_local.x > 0.0 and bl.tail_local.x > 0.0, f"{name} must sit at X > 0"
            assert br.head_local.x < 0.0 and br.tail_local.x < 0.0, f"{r_name} must sit at X < 0"
            err_h = (br.head_local - _mirror_x(bl.head_local)).length
            err_t = (br.tail_local - _mirror_x(bl.tail_local)).length
            max_sym_err = max(max_sym_err, err_h, err_t)
            assert err_h <= 0.0005 and err_t <= 0.0005, (
                f"Symmetry error on {name}/{r_name}: head={err_h:.6f}, tail={err_t:.6f}"
            )

    # Confirm rest-pose identity on all pose bones.
    for pb in arm_obj.pose.bones:
        assert pb.location.length <= 1e-6, f"PoseBone {pb.name} location non-zero: {pb.location}"
        assert pb.scale == Vector((1.0, 1.0, 1.0)), f"PoseBone {pb.name} scale non-unit: {pb.scale}"
        assert pb.rotation_quaternion.angle <= 1e-6, f"PoseBone {pb.name} rotation_quaternion non-identity"
        assert Vector(pb.rotation_euler).length <= 1e-6, f"PoseBone {pb.name} rotation_euler non-zero"

    # Confirm zero actions.
    assert len(bpy.data.actions) == 0, f"Expected 0 actions, found {len(bpy.data.actions)}"

    # Confirm all 6 modular meshes remain untouched.
    mesh_objs = [obj for obj in bpy.data.objects if obj.type == "MESH"]
    assert {o.name for o in mesh_objs} == set(EXPECTED_MESH_MATS.keys()), (
        f"Unexpected mesh objects: {[o.name for o in mesh_objs]}"
    )
    after_snap = _snapshot_meshes()
    total_tris = 0
    for name, before in before_snap.items():
        after = after_snap[name]
        assert before == after, f"Mesh {name} changed! before={before}, after={after}"
        total_tris += int(after["tris"])
        expected_mat = EXPECTED_MESH_MATS[name]
        assert after["materials"] == [expected_mat], (
            f"Mesh {name} materials={after['materials']}, expected={[expected_mat]}"
        )
        assert "UVMap" in after["uv_layers"], f"Mesh {name} missing UVMap"

    print("=== Step 001 Canonical Humanoid Armature Audit ===")
    print(f"Armature: {arm_obj.name} | Bones: {len(bones)} | Actions: {len(bpy.data.actions)}")
    print(f"Root head: {tuple(round(v, 5) for v in root.head_local)} | use_deform={root.use_deform}")
    print(f"Max bilateral .L/.R mirror error: {max_sym_err:.6f} m")
    print(f"Modular meshes preserved: {len(mesh_objs)} | Combined tris: {total_tris}")
    for b in bones:
        pname = b.parent.name if b.parent else "None"
        h = tuple(round(v, 4) for v in b.head_local)
        t = tuple(round(v, 4) for v in b.tail_local)
        print(f"  - {b.name:<12} parent={pname:<10} deform={str(b.use_deform):<5} head={h} tail={t}")
    print("ALL STEP 001 ASSERTIONS PASSED.")


def main() -> None:
    if not BLEND_PATH.exists():
        raise FileNotFoundError(f"Source blend not found: {BLEND_PATH}")

    bpy.ops.wm.open_mainfile(filepath=str(BLEND_PATH))
    bpy.context.scene.unit_settings.system = "METRIC"
    bpy.context.scene.unit_settings.scale_length = 1.0
    bpy.context.scene.unit_settings.length_unit = "METERS"

    before_snap = _snapshot_meshes()
    _clear_actions()
    _build_armature()
    _verify(before_snap)

    bpy.ops.wm.save_as_mainfile(filepath=str(BLEND_PATH))
    print(f"Saved: {BLEND_PATH} ({BLEND_PATH.stat().st_size} bytes)")


if __name__ == "__main__":
    main()
