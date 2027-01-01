"""Skin all 7 modular goalkeeper meshes deterministically to Armature and export goalkeeper_rig.glb (Stage 1, GK-1).

Opens & updates in place:
    assets_src/blender/goalkeeper_modular.blend
Exports (0 animations, export_skins=True, export_yup=True, export_def_bones=False, export_apply=False):
    assets/characters/goalkeeper/goalkeeper_rig.glb

Strict constraints:
    - max_inf <= 3 per vertex
    - 0 unweighted vertices
    - 0 Root weight
    - 0 cross-side (.L/.R) or cross-region bleed
    - Mesh_Gloves weighted cleanly to LowerArm.L/R (wrist strap) & Hand.L/R
    - Long-sleeve Mesh_Jersey weighted smoothly across Chest / Shoulder / UpperArm / LowerArm
    - Evaluates all 5 deformation poses (knee_bend, hip_stride, ankle_flex, shoulder_swing, elbow_bend)
    - Resets strictly to identity rest pose and exports with 0 animations
"""

from __future__ import annotations

import math
import sys
from collections import deque
from pathlib import Path
from typing import Dict, List, Tuple

import bpy
from mathutils import Matrix, Vector

SCRIPT_DIR = Path(__file__).resolve().parent
PROJECT_ROOT = SCRIPT_DIR.parent.parent
if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))

from export_glb import export_objects_to_glb

BLEND_PATH = SCRIPT_DIR / "goalkeeper_modular.blend"
GLB_OUT = PROJECT_ROOT / "assets" / "characters" / "goalkeeper" / "goalkeeper_rig.glb"

TARGET_HEIGHT = 1.880
H_SCALE = TARGET_HEIGHT / 1.800

EXPECTED_MESH_MATS: Dict[str, str] = {
    "Mesh_Body": "Mat_Skin",
    "Mesh_Hair": "Mat_Hair",
    "Mesh_Jersey": "Mat_GK_Jersey",
    "Mesh_Shorts": "Mat_GK_Shorts",
    "Mesh_Socks": "Mat_GK_Socks",
    "Mesh_Boots": "Mat_GK_Boots",
    "Mesh_Gloves": "Mat_GK_Gloves",
}

CORE_BONES = {"Hips", "Spine", "Chest", "Neck", "Head"}
ARM_BONES_L = {"Shoulder.L", "UpperArm.L", "LowerArm.L", "Hand.L"}
ARM_BONES_R = {"Shoulder.R", "UpperArm.R", "LowerArm.R", "Hand.R"}
LEG_BONES_L = {"UpperLeg.L", "LowerLeg.L", "Foot.L", "Toe.L"}
LEG_BONES_R = {"UpperLeg.R", "LowerLeg.R", "Foot.R", "Toe.R"}

WEIGHT_EPS = 1e-6


def _clamp01(x: float) -> float:
    return 0.0 if x <= 0.0 else (1.0 if x >= 1.0 else x)


def _smoothstep(edge0: float, edge1: float, x: float) -> float:
    if abs(edge1 - edge0) < 1e-9:
        return 1.0 if x >= edge1 else 0.0
    t = _clamp01((x - edge0) / (edge1 - edge0))
    return t * t * (3.0 - 2.0 * t)


def _find_islands(mesh: bpy.types.Mesh) -> List[List[int]]:
    n = len(mesh.vertices)
    adj: List[List[int]] = [[] for _ in range(n)]
    for e in mesh.edges:
        a, b = e.vertices[0], e.vertices[1]
        adj[a].append(b)
        adj[b].append(a)

    visited = [False] * n
    islands: List[List[int]] = []
    for start in range(n):
        if visited[start]:
            continue
        q = deque([start])
        visited[start] = True
        comp: List[int] = []
        while q:
            v = q.popleft()
            comp.append(v)
            for nb in adj[v]:
                if not visited[nb]:
                    visited[nb] = True
                    q.append(nb)
        islands.append(comp)
    return islands


def _normalize_weights(raw: Dict[str, float], max_influences: int = 3) -> Dict[str, float]:
    items = [(k, max(0.0, float(v))) for k, v in raw.items() if v > WEIGHT_EPS]
    if not items:
        raise ValueError(f"Vertex received zero valid weights: {raw}")
    items.sort(key=lambda kv: kv[1], reverse=True)
    items = items[:max_influences]
    total = sum(v for _, v in items)
    if total <= WEIGHT_EPS:
        raise ValueError(f"Vertex weight sum too small: {items}")
    return {k: v / total for k, v in items}


def _shared_waist_weights(z: float) -> Dict[str, float]:
    t_spine = _smoothstep(0.960 * H_SCALE, 1.135 * H_SCALE, z)
    return {"Hips": 1.0 - t_spine, "Spine": t_spine}


def _shared_neck_base_weights(z: float) -> Dict[str, float]:
    t_neck = _smoothstep(1.428 * H_SCALE, 1.486 * H_SCALE, z)
    return {"Chest": 1.0 - t_neck, "Neck": t_neck}


def _shared_knee_weights(z: float, side: str) -> Dict[str, float]:
    t_upper = _smoothstep(0.456 * H_SCALE, 0.542 * H_SCALE, z)
    return {f"UpperLeg.{side}": t_upper, f"LowerLeg.{side}": 1.0 - t_upper}


def _shared_ankle_lower_leg_factor(z: float) -> float:
    return _smoothstep(0.052 * H_SCALE, 0.132 * H_SCALE, z)


def _compute_mesh_weights(
    obj: bpy.types.Object, arm_obj: bpy.types.Object
) -> Tuple[List[Dict[str, float]], Dict[int, str]]:
    mesh = obj.data
    bones = arm_obj.data.bones
    islands = _find_islands(mesh)
    n_verts = len(mesh.vertices)
    weights: List[Dict[str, float]] = [{} for _ in range(n_verts)]
    island_label: Dict[int, str] = {}

    def vpos(vi: int) -> Vector:
        return obj.matrix_world @ mesh.vertices[vi].co

    if obj.name == "Mesh_Hair":
        for vi in range(n_verts):
            weights[vi] = {"Head": 1.0}
            island_label[vi] = "core"
        return weights, island_label

    if obj.name == "Mesh_Body":
        for comp in islands:
            pts = [vpos(i) for i in comp]
            mean_x = sum(p.x for p in pts) / len(pts)
            mean_z = sum(p.z for p in pts) / len(pts)

            if (abs(mean_x) < 0.05 and mean_z > 1.35 * H_SCALE) or mean_z > 1.50 * H_SCALE:
                for i in comp:
                    p = vpos(i)
                    if p.z < 1.500 * H_SCALE:
                        w = _shared_neck_base_weights(p.z)
                    else:
                        t_head = _smoothstep(1.515 * H_SCALE, 1.575 * H_SCALE, p.z)
                        w = {"Neck": 1.0 - t_head, "Head": t_head}
                    weights[i] = _normalize_weights(w)
                    island_label[i] = "core"
            else:
                side = "L" if mean_x > 0.0 else "R"
                for i in comp:
                    p = vpos(i)
                    weights[i] = _normalize_weights(_shared_knee_weights(p.z, side))
                    island_label[i] = f"leg_{side}"
        return weights, island_label

    if obj.name == "Mesh_Jersey":
        for comp in islands:
            pts = [vpos(i) for i in comp]
            mean_x = sum(p.x for p in pts) / len(pts)
            if abs(mean_x) < 0.05:
                # Torso shell (strictly central core bones only).
                for i in comp:
                    p = vpos(i)
                    if p.z < 1.135 * H_SCALE:
                        w = _shared_waist_weights(p.z)
                    elif p.z < 1.380 * H_SCALE:
                        t_chest = _smoothstep(1.140 * H_SCALE, 1.300 * H_SCALE, p.z)
                        w = {"Spine": 1.0 - t_chest, "Chest": t_chest}
                    else:
                        w = _shared_neck_base_weights(p.z)
                    weights[i] = _normalize_weights(w)
                    island_label[i] = "core"
            else:
                # Long-sleeve shell: smooth Shoulder -> UpperArm -> LowerArm (strictly same side).
                side = "L" if mean_x > 0.0 else "R"
                sh = bones[f"UpperArm.{side}"].head_local
                el = bones[f"LowerArm.{side}"].head_local
                wr = bones[f"Hand.{side}"].head_local
                d_up = (el - sh).normalized()
                d_fo = (wr - el).normalized()
                el_bisect = (d_up + d_fo).normalized()
                for i in comp:
                    p = vpos(i)
                    s_sh = (p - sh).dot(d_up)
                    s_el = (p - el).dot(el_bisect)
                    if s_sh < 0.080:
                        t_upper = _smoothstep(-0.045, 0.055, s_sh)
                        w_sh = 0.55 * (1.0 - t_upper)
                        w = {f"Shoulder.{side}": w_sh, f"UpperArm.{side}": 1.0 - w_sh}
                    else:
                        t_fore = _smoothstep(-0.052, 0.052, s_el)
                        w = {f"UpperArm.{side}": 1.0 - t_fore, f"LowerArm.{side}": t_fore}
                    weights[i] = _normalize_weights(w)
                    island_label[i] = f"arm_{side}"
        return weights, island_label

    if obj.name == "Mesh_Gloves":
        for comp in islands:
            pts = [vpos(i) for i in comp]
            mean_x = sum(p.x for p in pts) / len(pts)
            side = "L" if mean_x > 0.0 else "R"
            el = bones[f"LowerArm.{side}"].head_local
            wr = bones[f"Hand.{side}"].head_local
            d_fo = (wr - el).normalized()
            for i in comp:
                p = vpos(i)
                s_wr = (p - wr).dot(d_fo)
                # Wrist strap blends smoothly from LowerArm into Hand across [-0.048, +0.024].
                t_hand = _smoothstep(-0.044, 0.024, s_wr)
                w = {f"LowerArm.{side}": 1.0 - t_hand, f"Hand.{side}": t_hand}
                weights[i] = _normalize_weights(w)
                island_label[i] = f"arm_{side}"
        return weights, island_label

    if obj.name == "Mesh_Shorts":
        for comp in islands:
            pts = [vpos(i) for i in comp]
            mean_x = sum(p.x for p in pts) / len(pts)
            if abs(mean_x) < 0.04:
                for i in comp:
                    p = vpos(i)
                    weights[i] = _normalize_weights(_shared_waist_weights(p.z))
                    island_label[i] = "core"
            else:
                side = "L" if mean_x > 0.0 else "R"
                for i in comp:
                    p = vpos(i)
                    t_leg = _smoothstep(0.915 * H_SCALE, 0.790 * H_SCALE, p.z)
                    w_hips = 0.55 * (1.0 - t_leg)
                    w = {"Hips": w_hips, f"UpperLeg.{side}": 1.0 - w_hips}
                    weights[i] = _normalize_weights(w)
                    island_label[i] = f"leg_{side}"
        return weights, island_label

    if obj.name == "Mesh_Socks":
        for comp in islands:
            pts = [vpos(i) for i in comp]
            mean_x = sum(p.x for p in pts) / len(pts)
            side = "L" if mean_x > 0.0 else "R"
            for i in comp:
                p = vpos(i)
                if p.z > 0.300 * H_SCALE:
                    w = _shared_knee_weights(p.z, side)
                else:
                    f_ll = _shared_ankle_lower_leg_factor(p.z)
                    w = {f"LowerLeg.{side}": f_ll, f"Foot.{side}": 1.0 - f_ll}
                weights[i] = _normalize_weights(w)
                island_label[i] = f"leg_{side}"
        return weights, island_label

    if obj.name == "Mesh_Boots":
        for comp in islands:
            pts = [vpos(i) for i in comp]
            mean_x = sum(p.x for p in pts) / len(pts)
            side = "L" if mean_x > 0.0 else "R"
            for i in comp:
                p = vpos(i)
                f_ll = _shared_ankle_lower_leg_factor(p.z)
                t_toe = _smoothstep(-0.092, -0.150, p.y)
                rem = 1.0 - f_ll
                w = {
                    f"LowerLeg.{side}": f_ll,
                    f"Foot.{side}": rem * (1.0 - t_toe),
                    f"Toe.{side}": rem * t_toe,
                }
                weights[i] = _normalize_weights(w)
                island_label[i] = f"leg_{side}"
        return weights, island_label

    raise ValueError(f"Unsupported modular mesh: {obj.name}")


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


def _apply_skinning(
    obj: bpy.types.Object, arm_obj: bpy.types.Object
) -> Tuple[List[Dict[str, float]], Dict[int, str]]:
    obj.vertex_groups.clear()
    for mod in list(obj.modifiers):
        if mod.type == "ARMATURE":
            obj.modifiers.remove(mod)

    world_mat = obj.matrix_world.copy()
    obj.parent = arm_obj
    obj.parent_type = "OBJECT"
    obj.matrix_parent_inverse = arm_obj.matrix_world.inverted()
    obj.matrix_world = world_mat

    mod = obj.modifiers.new(name="Armature", type="ARMATURE")
    mod.object = arm_obj
    mod.use_vertex_groups = True
    mod.use_bone_envelopes = False

    weights, island_label = _compute_mesh_weights(obj, arm_obj)
    used_bones = sorted({bn for wmap in weights for bn in wmap})
    vgroups = {bn: obj.vertex_groups.new(name=bn) for bn in used_bones}

    for vi, wmap in enumerate(weights):
        for bn, w in wmap.items():
            vgroups[bn].add([vi], w, "REPLACE")

    return weights, island_label


def _reset_pose(arm_obj: bpy.types.Object) -> None:
    for pb in arm_obj.pose.bones:
        pb.location = (0.0, 0.0, 0.0)
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = (1.0, 0.0, 0.0, 0.0)
        pb.rotation_euler = (0.0, 0.0, 0.0)
        pb.scale = (1.0, 1.0, 1.0)
    bpy.context.view_layer.update()


def _rotate_pose_bone_world(
    arm_obj: bpy.types.Object, bone_name: str, world_axis: Vector, angle_deg: float
) -> None:
    pb = arm_obj.pose.bones[bone_name]
    pb.rotation_mode = "QUATERNION"
    rot_world = Matrix.Rotation(math.radians(angle_deg), 3, world_axis.normalized())
    b_rest = arm_obj.matrix_world.to_3x3() @ pb.bone.matrix_local.to_3x3()
    q_local = (b_rest.inverted() @ rot_world @ b_rest).to_quaternion()
    pb.rotation_quaternion = q_local


def _audit_weights(
    mesh_objs: List[bpy.types.Object],
    all_labels: Dict[str, Dict[int, str]],
) -> None:
    print("=== Stage 1 GK-1 Weight Audit ===")
    for obj in mesh_objs:
        mesh = obj.data
        labels = all_labels[obj.name]
        vg_names = {vg.index: vg.name for vg in obj.vertex_groups}
        max_inf = 0
        max_sum_err = 0.0
        unweighted = 0
        root_hits = 0
        cross_side_hits = 0
        cross_region_hits = 0

        for v in mesh.vertices:
            infs = [(vg_names[g.group], g.weight) for g in v.groups if g.weight > WEIGHT_EPS]
            if not infs:
                unweighted += 1
                continue
            max_inf = max(max_inf, len(infs))
            wsum = sum(w for _, w in infs)
            max_sum_err = max(max_sum_err, abs(wsum - 1.0))

            lbl = labels[v.index]
            for bname, _ in infs:
                if bname == "Root":
                    root_hits += 1
                if obj.name == "Mesh_Hair" and bname != "Head":
                    cross_region_hits += 1
                if lbl == "core" and bname not in CORE_BONES:
                    cross_region_hits += 1
                elif lbl == "arm_L" and bname not in ARM_BONES_L:
                    cross_side_hits += 1
                elif lbl == "arm_R" and bname not in ARM_BONES_R:
                    cross_side_hits += 1
                elif lbl == "leg_L" and bname not in (LEG_BONES_L | {"Hips"}):
                    cross_side_hits += 1
                elif lbl == "leg_R" and bname not in (LEG_BONES_R | {"Hips"}):
                    cross_side_hits += 1

        print(
            f"  - {obj.name:<12}: verts={len(mesh.vertices):<4} groups={len(obj.vertex_groups):<2} "
            f"max_inf={max_inf} max_sum_err={max_sum_err:.6f} "
            f"unweighted={unweighted} root={root_hits} cross_side={cross_side_hits} cross_region={cross_region_hits}"
        )
        assert unweighted == 0, f"{obj.name} has {unweighted} unweighted vertices"
        assert max_inf <= 3, f"{obj.name} exceeds 3 influences/vertex: {max_inf}"
        assert max_sum_err <= 0.0001, f"{obj.name} normalization error too large: {max_sum_err}"
        assert root_hits == 0, f"{obj.name} weighted to Root!"
        assert cross_side_hits == 0, f"{obj.name} has cross-side bleed!"
        assert cross_region_hits == 0, f"{obj.name} has cross-region bleed!"


def _eval_world_verts(obj: bpy.types.Object, depsgraph) -> List[Vector]:
    eval_obj = obj.evaluated_get(depsgraph)
    eval_mesh = eval_obj.to_mesh()
    mat = eval_obj.matrix_world
    pts = [mat @ v.co for v in eval_mesh.vertices]
    eval_obj.to_mesh_clear()
    return pts


def _run_deformation_pose_checks(
    arm_obj: bpy.types.Object, mesh_objs: List[bpy.types.Object]
) -> None:
    print("=== Stage 1 GK-1 Joint Deformation Pose Checks ===")
    _reset_pose(arm_obj)
    deps0 = bpy.context.evaluated_depsgraph_get()
    rest_verts: Dict[str, List[Vector]] = {}
    rest_edges: Dict[str, List[Tuple[int, int, float]]] = {}
    for obj in mesh_objs:
        pts = _eval_world_verts(obj, deps0)
        rest_verts[obj.name] = pts
        edges = []
        for e in obj.data.edges:
            a, b = e.vertices[0], e.vertices[1]
            length = (pts[a] - pts[b]).length
            if length > 1e-5:
                edges.append((a, b, length))
        rest_edges[obj.name] = edges

    poses = [
        ("knee_bend", [("LowerLeg.L", Vector((1, 0, 0)), 75.0), ("LowerLeg.R", Vector((1, 0, 0)), 85.0)]),
        ("hip_stride", [("UpperLeg.L", Vector((1, 0, 0)), -45.0), ("UpperLeg.R", Vector((1, 0, 0)), 30.0)]),
        ("ankle_flex", [("Foot.L", Vector((1, 0, 0)), -25.0), ("Foot.R", Vector((1, 0, 0)), 25.0)]),
        ("shoulder_swing", [("UpperArm.L", Vector((1, 0, 0)), -45.0), ("UpperArm.R", Vector((1, 0, 0)), 45.0)]),
        ("elbow_bend", [("LowerArm.L", Vector((1, 0, 0)), -75.0), ("LowerArm.R", Vector((1, 0, 0)), -75.0)]),
    ]

    for pose_name, bone_rots in poses:
        _reset_pose(arm_obj)
        for bname, axis, deg in bone_rots:
            _rotate_pose_bone_world(arm_obj, bname, axis, deg)
        bpy.context.view_layer.update()
        deps = bpy.context.evaluated_depsgraph_get()

        pose_max_disp = 0.0
        pose_max_stretch = 1.0
        pose_min_compress = 1.0
        deformed: Dict[str, List[Vector]] = {}

        for obj in mesh_objs:
            pts = _eval_world_verts(obj, deps)
            deformed[obj.name] = pts
            rpts = rest_verts[obj.name]
            assert len(pts) == len(rpts)
            for i, p in enumerate(pts):
                assert all(math.isfinite(c) for c in p)
                disp = (p - rpts[i]).length
                if disp > pose_max_disp:
                    pose_max_disp = disp
            for a, b, rlen in rest_edges[obj.name]:
                ratio = (pts[a] - pts[b]).length / rlen
                if ratio > pose_max_stretch:
                    pose_max_stretch = ratio
                if ratio < pose_min_compress:
                    pose_min_compress = ratio

        boot_pts = deformed["Mesh_Boots"]
        boot_rpts = rest_verts["Mesh_Boots"]
        boot_l_min_x = min(boot_pts[i].x for i, rp in enumerate(boot_rpts) if rp.x > 0.0)
        boot_r_max_x = max(boot_pts[i].x for i, rp in enumerate(boot_rpts) if rp.x < 0.0)
        assert boot_l_min_x > 0.01 and boot_r_max_x < -0.01

        glove_pts = deformed["Mesh_Gloves"]
        glove_rpts = rest_verts["Mesh_Gloves"]
        glove_l_min_x = min(glove_pts[i].x for i, rp in enumerate(glove_rpts) if rp.x > 0.0)
        glove_r_max_x = max(glove_pts[i].x for i, rp in enumerate(glove_rpts) if rp.x < 0.0)
        assert glove_l_min_x > 0.10 and glove_r_max_x < -0.10

        hair_max_disp = max(
            (deformed["Mesh_Hair"][i] - rest_verts["Mesh_Hair"][i]).length
            for i in range(len(rest_verts["Mesh_Hair"]))
        )
        assert hair_max_disp <= 1e-4

        print(
            f"  - {pose_name:<15}: max_disp={pose_max_disp:.4f} m "
            f"| edge_ratio=[{pose_min_compress:.3f}, {pose_max_stretch:.3f}] "
            f"| hair_disp={hair_max_disp:.6f}"
        )
        assert pose_max_stretch <= 3.2, f"Excessive edge stretch in {pose_name}: {pose_max_stretch:.3f}"

    _reset_pose(arm_obj)


def _verify_rest_and_scene(
    arm_obj: bpy.types.Object,
    mesh_objs: List[bpy.types.Object],
    before_snap: Dict[str, Dict[str, object]],
) -> None:
    assert len(mesh_objs) == 7
    for obj in mesh_objs:
        assert obj.parent == arm_obj
        arm_mods = [m for m in obj.modifiers if m.type == "ARMATURE"]
        assert len(arm_mods) == 1 and arm_mods[0].object == arm_obj
    after_snap = _snapshot_meshes()
    for name, before in before_snap.items():
        assert before == after_snap[name]

    for pb in arm_obj.pose.bones:
        assert pb.location.length <= 1e-6
        assert pb.scale == Vector((1.0, 1.0, 1.0))
        assert pb.rotation_quaternion.angle <= 1e-6
        assert Vector(pb.rotation_euler).length <= 1e-6

    for act in list(bpy.data.actions):
        bpy.data.actions.remove(act, do_unlink=True)
    assert len(bpy.data.actions) == 0


def main() -> None:
    if not BLEND_PATH.exists():
        raise FileNotFoundError(f"Source blend not found: {BLEND_PATH}")

    bpy.ops.wm.open_mainfile(filepath=str(BLEND_PATH))
    arm_obj = bpy.data.objects.get("Armature")
    assert arm_obj is not None and arm_obj.type == "ARMATURE", "Run build_goalkeeper_rig.py first!"

    before_snap = _snapshot_meshes()
    mesh_objs = [bpy.data.objects[name] for name in EXPECTED_MESH_MATS]

    all_labels: Dict[str, Dict[int, str]] = {}
    for obj in mesh_objs:
        _, labels = _apply_skinning(obj, arm_obj)
        all_labels[obj.name] = labels

    _audit_weights(mesh_objs, all_labels)
    _run_deformation_pose_checks(arm_obj, mesh_objs)
    _verify_rest_and_scene(arm_obj, mesh_objs, before_snap)

    bpy.ops.wm.save_as_mainfile(filepath=str(BLEND_PATH))
    exported = export_objects_to_glb(
        [arm_obj] + mesh_objs,
        GLB_OUT,
        export_apply=False,
        export_skins=True,
        export_def_bones=False,
    )
    print(f"Saved blend: {BLEND_PATH} ({BLEND_PATH.stat().st_size} bytes)")
    print(f"Exported glb: {exported} ({exported.stat().st_size} bytes) | animations=0")
    print("ALL GK-1 SKINNING & EXPORT ASSERTIONS PASSED.")


if __name__ == "__main__":
    main()
