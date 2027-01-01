"""Unwrap clean non-overlapping UVs and assign named PBR material slots for goalkeeper (Stage 1, GK-1).

Opens & updates in place:
    assets_src/blender/goalkeeper_modular.blend

Exact 1:1 material slot contract:
    Mesh_Body   -> Mat_Skin
    Mesh_Hair   -> Mat_Hair
    Mesh_Jersey -> Mat_GK_Jersey
    Mesh_Shorts -> Mat_GK_Shorts
    Mesh_Socks  -> Mat_GK_Socks
    Mesh_Boots  -> Mat_GK_Boots
    Mesh_Gloves -> Mat_GK_Gloves
"""

from __future__ import annotations

import math
import sys
from pathlib import Path
from typing import Dict, List, Tuple

import bmesh
import bpy

SCRIPT_DIR = Path(__file__).resolve().parent
if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))

from export_glb import configure_metric_scene

BLEND_PATH = SCRIPT_DIR / "goalkeeper_modular.blend"
TARGET_HEIGHT = 1.880

MATERIAL_SPECS: Dict[str, Tuple[str, Tuple[float, float, float, float], float, float, float]] = {
    # mesh_name: (mat_name, base_color_rgba, roughness, metallic, specular_ior_level)
    "Mesh_Body":   ("Mat_Skin",      (0.610, 0.355, 0.215, 1.0), 0.65, 0.00, 0.35),
    "Mesh_Hair":   ("Mat_Hair",      (0.032, 0.020, 0.014, 1.0), 0.72, 0.00, 0.40),
    "Mesh_Jersey": ("Mat_GK_Jersey", (0.900, 0.940, 0.140, 1.0), 0.76, 0.00, 0.42),
    "Mesh_Shorts": ("Mat_GK_Shorts", (0.120, 0.130, 0.160, 1.0), 0.80, 0.00, 0.35),
    "Mesh_Socks":  ("Mat_GK_Socks",  (0.880, 0.920, 0.140, 1.0), 0.82, 0.00, 0.35),
    "Mesh_Boots":  ("Mat_GK_Boots",  (0.120, 0.720, 0.880, 1.0), 0.42, 0.05, 0.60),
    "Mesh_Gloves": ("Mat_GK_Gloves", (0.480, 0.980, 0.280, 1.0), 0.56, 0.00, 0.45),
}


def _get_or_create_material(
    mat_name: str,
    rgba: Tuple[float, float, float, float],
    roughness: float,
    metallic: float,
    spec_ior: float,
) -> bpy.types.Material:
    mat = bpy.data.materials.get(mat_name)
    if mat is None:
        mat = bpy.data.materials.new(name=mat_name)
    if mat.node_tree is None:
        mat.use_nodes = True

    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    if bsdf is None:
        nt.nodes.clear()
        bsdf = nt.nodes.new(type="ShaderNodeBsdfPrincipled")
        out = nt.nodes.new(type="ShaderNodeOutputMaterial")
        nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    bsdf.inputs["Base Color"].default_value = rgba
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = spec_ior
    if "Coat Weight" in bsdf.inputs:
        bsdf.inputs["Coat Weight"].default_value = 0.0

    mat.diffuse_color = rgba
    return mat


def _mark_natural_seams(obj: bpy.types.Object) -> None:
    """Place clean UV seams hidden along back center (+Y), inner limbs, and sharp creases."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.edges.ensure_lookup_table()
    bm.faces.ensure_lookup_table()

    for e in bm.edges:
        e.seam = False
        if len(e.link_faces) != 2:
            e.seam = True
            continue
        f0, f1 = e.link_faces
        if f0.normal.dot(f1.normal) < 0.45:
            e.seam = True
            continue

        v0, v1 = e.verts[0].co, e.verts[1].co
        mid = (v0 + v1) * 0.5
        edge_vec = v1 - v0
        is_vertical = abs(edge_vec.z) > max(abs(edge_vec.x), abs(edge_vec.y)) * 1.1

        name = obj.name
        if name in ("Mesh_Jersey", "Mesh_Hair") and is_vertical:
            if abs(mid.x) < 0.03 and mid.y > 0.02:
                e.seam = True
        elif name == "Mesh_Body" and is_vertical:
            if mid.z > 1.48 and abs(mid.x) < 0.025 and mid.y > 0.02:
                e.seam = True
            elif mid.z < 0.68 and abs(mid.x) < 0.072:
                e.seam = True
        elif name in ("Mesh_Shorts", "Mesh_Socks") and is_vertical:
            if abs(mid.x) < 0.03 and mid.y > 0.02:
                e.seam = True
            elif mid.z < 0.88 and abs(mid.x) < 0.076:
                e.seam = True

    bm.to_mesh(obj.data)
    bm.free()


from apply_player_uv_materials import (
    _connected_face_islands,
    _island_bbox,
    _map_cylindrical_island,
)


def _unwrap_object_uv(obj: bpy.types.Object) -> None:
    """Create deterministic anatomical UVMap per goalkeeper part matching procedural PBR kit zones."""
    mesh = obj.data
    while len(mesh.uv_layers) > 0:
        mesh.uv_layers.remove(mesh.uv_layers[0])
    uv_layer = mesh.uv_layers.new(name="UVMap")
    mesh.uv_layers.active = uv_layer
    uv_layer.active_render = True

    bm = bmesh.new()
    bm.from_mesh(mesh)
    bm.faces.ensure_lookup_table()
    bm.faces.index_update()
    bm.normal_update()
    uv_bm = bm.loops.layers.uv.verify()

    islands = _connected_face_islands(bm)
    name = obj.name
    h_scale = TARGET_HEIGHT / 1.800

    if name == "Mesh_Jersey":
        for comp in islands:
            x0, x1, y0, y1, z0, z1 = _island_bbox(comp)
            cx = 0.5 * (x0 + x1)
            if abs(cx) < 0.08:
                _map_cylindrical_island(comp, uv_bm, (0.0, 0.0, z0), (0, 0, 1), (0, -1, 0), (0.02, 0.70), (0.04, 0.96))
            elif cx > 0.0:
                _map_cylindrical_island(comp, uv_bm, (cx, 0.0, z0), (0, 0, 1), (0, -1, 0), (0.73, 0.97), (0.52, 0.96))
            else:
                _map_cylindrical_island(comp, uv_bm, (cx, 0.0, z0), (0, 0, 1), (0, -1, 0), (0.73, 0.97), (0.04, 0.48))
    elif name == "Mesh_Shorts":
        for comp in islands:
            x0, x1, y0, y1, z0, z1 = _island_bbox(comp)
            cx = 0.5 * (x0 + x1)
            if abs(cx) < 0.05:
                _map_cylindrical_island(comp, uv_bm, (0.0, 0.0, z0), (0, 0, 1), (0, -1, 0), (0.02, 0.48), (0.04, 0.96))
            elif cx > 0.0:
                _map_cylindrical_island(comp, uv_bm, (cx, 0.0, z0), (0, 0, 1), (0, -1, 0), (0.51, 0.74), (0.04, 0.96))
            else:
                _map_cylindrical_island(comp, uv_bm, (cx, 0.0, z0), (0, 0, 1), (0, -1, 0), (0.76, 0.98), (0.04, 0.96))
    elif name == "Mesh_Socks":
        for comp in islands:
            x0, x1, y0, y1, z0, z1 = _island_bbox(comp)
            cx = 0.5 * (x0 + x1)
            u_rng = (0.03, 0.48) if cx > 0.0 else (0.52, 0.97)
            _map_cylindrical_island(comp, uv_bm, (cx, 0.0, z0), (0, 0, 1), (0, -1, 0), u_rng, (0.04, 0.96))
    elif name == "Mesh_Boots":
        for comp in islands:
            x0, x1, y0, y1, z0, z1 = _island_bbox(comp)
            cx = 0.5 * (x0 + x1)
            u_rng = (0.03, 0.48) if cx > 0.0 else (0.52, 0.97)
            _map_cylindrical_island(comp, uv_bm, (cx, y0, 0.045), (0, 1, 0), (0, 0, -1), u_rng, (0.04, 0.96))
    elif name == "Mesh_Hair":
        for comp in islands:
            x0, x1, y0, y1, z0, z1 = _island_bbox(comp)
            _map_cylindrical_island(comp, uv_bm, (0.0, 0.0, z0), (0, 0, 1), (0, -1, 0), (0.03, 0.97), (0.04, 0.96))
    elif name == "Mesh_Gloves":
        for comp in islands:
            x0, x1, y0, y1, z0, z1 = _island_bbox(comp)
            cx = 0.5 * (x0 + x1)
            is_thumb = (z1 - z0) < 0.12
            if not is_thumb:
                u_rng = (0.03, 0.46) if cx > 0.0 else (0.52, 0.96)
                _map_cylindrical_island(comp, uv_bm, (cx, 0.0, z0), (0, 0, 1), (0, -1, 0), u_rng, (0.20, 0.96))
            else:
                u_rng = (0.03, 0.46) if cx > 0.0 else (0.52, 0.96)
                _map_cylindrical_island(comp, uv_bm, (cx, 0.0, z0), (0, 0, 1), (0, -1, 0), u_rng, (0.03, 0.18))
    elif name == "Mesh_Body":
        for comp in islands:
            x0, x1, y0, y1, z0, z1 = _island_bbox(comp)
            cx = 0.5 * (x0 + x1)
            cz = 0.5 * (z0 + z1)
            if abs(cx) < 0.04 and cz > 1.40 * h_scale:
                _map_cylindrical_island(comp, uv_bm, (0.0, 0.0, z0), (0, 0, 1), (0, -1, 0), (0.02, 0.62), (0.04, 0.96))
            elif cz > 1.55 * h_scale:
                v_rng = (0.72, 0.94) if cx > 0.0 else (0.48, 0.70)
                _map_cylindrical_island(comp, uv_bm, (cx, 0.01, cz), (1 if cx > 0 else -1, 0, 0), (0, -1, 0), (0.65, 0.80), v_rng)
            else:
                u_rng = (0.65, 0.80)
                v_rng = (0.26, 0.46) if cx > 0.0 else (0.04, 0.24)
                _map_cylindrical_island(comp, uv_bm, (cx, 0.0, z0), (0, 0, 1), (0, -1, 0), u_rng, v_rng)

    bm.to_mesh(mesh)
    bm.free()


def _tri_area_2d(a: Tuple[float, float], b: Tuple[float, float], c: Tuple[float, float]) -> float:
    return 0.5 * abs((b[0] - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (b[1] - a[1]))


def _orient_2d(a: Tuple[float, float], b: Tuple[float, float], c: Tuple[float, float]) -> float:
    return (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])


def _point_in_tri_strict(p: Tuple[float, float], tri: Tuple[Tuple[float, float], ...], eps: float = 1e-7) -> bool:
    o1 = _orient_2d(tri[0], tri[1], p)
    o2 = _orient_2d(tri[1], tri[2], p)
    o3 = _orient_2d(tri[2], tri[0], p)
    return (o1 > eps and o2 > eps and o3 > eps) or (o1 < -eps and o2 < -eps and o3 < -eps)


def _segments_cross_strict(a, b, c, d, eps: float = 1e-7) -> bool:
    o1 = _orient_2d(a, b, c)
    o2 = _orient_2d(a, b, d)
    o3 = _orient_2d(c, d, a)
    o4 = _orient_2d(c, d, b)
    return (o1 * o2 < -eps * eps) and (o3 * o4 < -eps * eps)


def _tris_overlap_2d(
    t1: Tuple[Tuple[float, float], Tuple[float, float], Tuple[float, float]],
    t2: Tuple[Tuple[float, float], Tuple[float, float], Tuple[float, float]],
) -> bool:
    for i in range(3):
        a, b = t1[i], t1[(i + 1) % 3]
        for j in range(3):
            c, d = t2[j], t2[(j + 1) % 3]
            if _segments_cross_strict(a, b, c, d):
                return True
    c1 = ((t1[0][0] + t1[1][0] + t1[2][0]) / 3.0, (t1[0][1] + t1[1][1] + t1[2][1]) / 3.0)
    c2 = ((t2[0][0] + t2[1][0] + t2[2][0]) / 3.0, (t2[0][1] + t2[1][1] + t2[2][1]) / 3.0)
    if _point_in_tri_strict(c1, t2) or _point_in_tri_strict(c2, t1):
        return True
    for p in t1:
        if _point_in_tri_strict(p, t2):
            return True
    for p in t2:
        if _point_in_tri_strict(p, t1):
            return True
    return False


def _audit_mesh_uv_and_mat(obj: bpy.types.Object, expected_mat: str) -> None:
    mesh = obj.data
    assert len(mesh.materials) == 1, f"{obj.name} expected 1 material slot, got {len(mesh.materials)}"
    assert mesh.materials[0].name == expected_mat, (
        f"{obj.name} expected material {expected_mat}, got {mesh.materials[0].name}"
    )
    assert len(mesh.uv_layers) == 1 and mesh.uv_layers[0].name == "UVMap", (
        f"{obj.name} must have single UV layer named 'UVMap', got {[l.name for l in mesh.uv_layers]}"
    )

    uv_data = mesh.uv_layers["UVMap"].data
    mesh.calc_loop_triangles()

    min_u = min_v = float("inf")
    max_u = max_v = float("-inf")
    degenerate_count = 0
    densities: List[float] = []
    uv_tris = []

    for tri in mesh.loop_triangles:
        uvs = tuple((float(uv_data[li].uv.x), float(uv_data[li].uv.y)) for li in tri.loops)
        for u, v in uvs:
            min_u = min(min_u, u)
            max_u = max(max_u, u)
            min_v = min(min_v, v)
            max_v = max(max_v, v)
        uv_area = _tri_area_2d(uvs[0], uvs[1], uvs[2])
        if uv_area <= 1e-9:
            degenerate_count += 1
        elif tri.area > 1e-9:
            densities.append(math.sqrt(uv_area / tri.area))
        bbox = (
            min(uvs[0][0], uvs[1][0], uvs[2][0]),
            min(uvs[0][1], uvs[1][1], uvs[2][1]),
            max(uvs[0][0], uvs[1][0], uvs[2][0]),
            max(uvs[0][1], uvs[1][1], uvs[2][1]),
        )
        uv_tris.append((uvs, bbox))

    uv_tris.sort(key=lambda item: item[1][0])
    overlaps = 0
    n = len(uv_tris)
    for i in range(n):
        t1, b1 = uv_tris[i]
        for j in range(i + 1, n):
            t2, b2 = uv_tris[j]
            if b2[0] >= b1[2] - 1e-7:
                break
            if b2[1] >= b1[3] - 1e-7 or b1[1] >= b2[3] - 1e-7:
                continue
            if _tris_overlap_2d(t1, t2):
                overlaps += 1

    densities.sort()
    p05 = densities[int(len(densities) * 0.05)]
    p95 = densities[int(len(densities) * 0.95)]
    spread = p95 / p05 if p05 > 0.0 else float("inf")

    print(
        f"  - {obj.name:<12}: mat={mesh.materials[0].name:<13} uv='UVMap' "
        f"u=[{min_u:.4f}, {max_u:.4f}] v=[{min_v:.4f}, {max_v:.4f}] "
        f"degen={degenerate_count} overlaps={overlaps} texel_p95/p05={spread:.2f}"
    )

    assert min_u >= -1e-5 and max_u <= 1.0 + 1e-5, f"{obj.name} U outside [0,1]: [{min_u}, {max_u}]"
    assert min_v >= -1e-5 and max_v <= 1.0 + 1e-5, f"{obj.name} V outside [0,1]: [{min_v}, {max_v}]"
    assert degenerate_count == 0, f"{obj.name} has {degenerate_count} degenerate UV triangles"
    assert overlaps == 0, f"{obj.name} has {overlaps} overlapping UV triangle pairs"


def main() -> None:
    if not BLEND_PATH.exists():
        raise FileNotFoundError(f"Source blend not found: {BLEND_PATH}")

    bpy.ops.wm.open_mainfile(filepath=str(BLEND_PATH))
    configure_metric_scene(bpy.context.scene)

    ordered_names = list(MATERIAL_SPECS.keys())
    scene_objs = [o for o in bpy.data.objects if o.type == "MESH"]
    assert sorted(o.name for o in scene_objs) == sorted(ordered_names), (
        f"Unexpected mesh objects in {BLEND_PATH}: {[o.name for o in scene_objs]}"
    )

    print("=== Stage 1 GK-1 Goalkeeper UV & Material Slot Audit ===")
    objs: List[bpy.types.Object] = []
    for mesh_name in ordered_names:
        obj = bpy.data.objects[mesh_name]
        mat_name, rgba, roughness, metallic, spec_ior = MATERIAL_SPECS[mesh_name]

        _unwrap_object_uv(obj)

        obj.data.materials.clear()
        mat = _get_or_create_material(mat_name, rgba, roughness, metallic, spec_ior)
        obj.data.materials.append(mat)

        _audit_mesh_uv_and_mat(obj, mat_name)
        objs.append(obj)

    min_z = min((o.matrix_world @ v.co).z for o in objs for v in o.data.vertices)
    max_z = max((o.matrix_world @ v.co).z for o in objs for v in o.data.vertices)
    armatures = [o for o in bpy.data.objects if o.type == "ARMATURE"]
    print(f"Height: {max_z - min_z:.4f} m (z=[{min_z:.4f}, {max_z:.4f}])")
    print(f"Armatures: {len(armatures)} | Actions: {len(bpy.data.actions)}")
    assert abs(min_z) <= 0.002 and abs(max_z - TARGET_HEIGHT) <= 0.005
    assert len(armatures) == 0 and len(bpy.data.actions) == 0

    bpy.ops.wm.save_as_mainfile(filepath=str(BLEND_PATH))
    print(f"Saved blend: {BLEND_PATH} ({BLEND_PATH.stat().st_size} bytes)")
    print("ALL GK-1 UV & MATERIAL ASSERTIONS PASSED.")


if __name__ == "__main__":
    main()
