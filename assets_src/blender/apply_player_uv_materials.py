"""Unwrap clean non-overlapping UVs and assign named PBR material slots (Phase V1, Step 003).

Opens:
    assets_src/blender/player_modular.blend
Updates in place & re-exports:
    assets_src/blender/player_modular.blend
    assets/characters/player/player_modular_mesh.glb

Exact 1:1 material slot contract:
    Mesh_Jersey -> Mat_Jersey
    Mesh_Shorts -> Mat_Shorts
    Mesh_Socks  -> Mat_Socks
    Mesh_Boots  -> Mat_Boots
    Mesh_Body   -> Mat_Skin
    Mesh_Hair   -> Mat_Hair
"""

from __future__ import annotations

import math
import sys
from pathlib import Path
from typing import Dict, List, Tuple

import bmesh
import bpy

SCRIPT_DIR = Path(__file__).resolve().parent
PROJECT_ROOT = SCRIPT_DIR.parent.parent
if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))

from export_glb import configure_metric_scene, export_objects_to_glb

BLEND_PATH = SCRIPT_DIR / "player_modular.blend"
GLB_OUT = PROJECT_ROOT / "assets" / "characters" / "player" / "player_modular_mesh.glb"

MATERIAL_SPECS: Dict[str, Tuple[str, Tuple[float, float, float, float], float, float, float]] = {
    # mesh_name: (mat_name, linear_base_color_rgba, roughness, metallic, specular_ior_level)
    "Mesh_Jersey": ("Mat_Jersey", (0.025, 0.115, 0.620, 1.0), 0.78, 0.00, 0.40),
    "Mesh_Shorts": ("Mat_Shorts", (0.820, 0.840, 0.870, 1.0), 0.80, 0.00, 0.35),
    "Mesh_Socks":  ("Mat_Socks",  (0.015, 0.042, 0.185, 1.0), 0.82, 0.00, 0.35),
    "Mesh_Boots":  ("Mat_Boots",  (0.900, 0.135, 0.018, 1.0), 0.42, 0.05, 0.60),
    "Mesh_Body":   ("Mat_Skin",   (0.610, 0.355, 0.215, 1.0), 0.65, 0.00, 0.35),
    "Mesh_Hair":   ("Mat_Hair",   (0.032, 0.020, 0.014, 1.0), 0.72, 0.00, 0.40),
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

    # Ensure zero missing external image links.
    mat.diffuse_color = rgba
    return mat


def _mark_natural_seams(obj: bpy.types.Object) -> None:
    """Place clean UV seams hidden along back center (+Y), inner limbs, and cuff rims."""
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
        # Sharp creases (hem/collar/sole plate rims) get clean seams.
        if f0.normal.dot(f1.normal) < 0.45:
            e.seam = True
            continue

        v0, v1 = e.verts[0].co, e.verts[1].co
        mid = (v0 + v1) * 0.5
        edge_vec = v1 - v0
        is_vertical = abs(edge_vec.z) > max(abs(edge_vec.x), abs(edge_vec.y)) * 1.1

        name = obj.name
        if name in ("Mesh_Jersey", "Mesh_Hair") and is_vertical:
            # Back center seam along +Y, near X = 0.
            if abs(mid.x) < 0.03 and mid.y > 0.02:
                e.seam = True
        elif name == "Mesh_Body" and is_vertical:
            # Back of head/neck seam.
            if mid.z > 1.43 and abs(mid.x) < 0.025 and mid.y > 0.02:
                e.seam = True
            # Inner leg seam facing X=0.
            elif mid.z < 0.65 and abs(mid.x) < 0.068:
                e.seam = True
        elif name in ("Mesh_Shorts", "Mesh_Socks") and is_vertical:
            # Back center pelvis seam & inner leg seam.
            if abs(mid.x) < 0.03 and mid.y > 0.02:
                e.seam = True
            elif mid.z < 0.84 and abs(mid.x) < 0.072:
                e.seam = True

    bm.to_mesh(obj.data)
    bm.free()


def _unwrap_object_uv(obj: bpy.types.Object) -> None:
    """Create single UVMap, unwrap cleanly with smart_project + average scale + pack."""
    mesh = obj.data
    while len(mesh.uv_layers) > 0:
        mesh.uv_layers.remove(mesh.uv_layers[0])
    uv_layer = mesh.uv_layers.new(name="UVMap")
    mesh.uv_layers.active = uv_layer
    uv_layer.active_render = True

    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj

    _mark_natural_seams(obj)

    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(
        angle_limit=math.radians(66.0),
        margin_method="SCALED",
        island_margin=0.02,
        area_weight=0.0,
        correct_aspect=True,
        scale_to_bounds=False,
    )
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.average_islands_scale(scale_uv=False, shear=False)
    bpy.ops.uv.pack_islands(rotate=True, margin_method="SCALED", margin=0.02)
    bpy.ops.object.mode_set(mode="OBJECT")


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
    """Strict interior overlap check between two 2D triangles (edges touching is ok)."""
    for i in range(3):
        a, b = t1[i], t1[(i + 1) % 3]
        for j in range(3):
            c, d = t2[j], t2[(j + 1) % 3]
            if _segments_cross_strict(a, b, c, d):
                return True
    # Check interior vertex / centroid containment.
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
        loops = tri.loops
        uvs = tuple((float(uv_data[li].uv.x), float(uv_data[li].uv.y)) for li in loops)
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

    # Broad-phase AABB sweep along min_u for fast exact overlap detection.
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
        f"  - {obj.name}: mat={mesh.materials[0].name}, uv='UVMap', "
        f"u=[{min_u:.4f}, {max_u:.4f}], v=[{min_v:.4f}, {max_v:.4f}], "
        f"degen={degenerate_count}, overlaps={overlaps}, "
        f"texel_p95/p05={spread:.2f}"
    )

    assert min_u >= -1e-5 and max_u <= 1.0 + 1e-5, f"{obj.name} U outside [0,1]: [{min_u}, {max_u}]"
    assert min_v >= -1e-5 and max_v <= 1.0 + 1e-5, f"{obj.name} V outside [0,1]: [{min_v}, {max_v}]"
    assert degenerate_count == 0, f"{obj.name} has {degenerate_count} degenerate UV triangles"
    assert overlaps == 0, f"{obj.name} has {overlaps} overlapping UV triangle pairs"


def main() -> None:
    bpy.ops.wm.open_mainfile(filepath=str(BLEND_PATH))
    configure_metric_scene(bpy.context.scene)

    ordered_names = list(MATERIAL_SPECS.keys())
    scene_objs = [o for o in bpy.data.objects if o.type == "MESH"]
    assert sorted(o.name for o in scene_objs) == sorted(ordered_names), (
        f"Unexpected mesh objects in {BLEND_PATH}: {[o.name for o in scene_objs]}"
    )

    print("=== Step 003 Player UV & Material Slot Audit ===")
    exported_objs: List[bpy.types.Object] = []
    for mesh_name in ordered_names:
        obj = bpy.data.objects[mesh_name]
        mat_name, rgba, roughness, metallic, spec_ior = MATERIAL_SPECS[mesh_name]

        _unwrap_object_uv(obj)

        obj.data.materials.clear()
        mat = _get_or_create_material(mat_name, rgba, roughness, metallic, spec_ior)
        obj.data.materials.append(mat)

        _audit_mesh_uv_and_mat(obj, mat_name)
        exported_objs.append(obj)

    # Confirm spatial contract from Step 002 is preserved.
    min_z = min((o.matrix_world @ v.co).z for o in exported_objs for v in o.data.vertices)
    max_z = max((o.matrix_world @ v.co).z for o in exported_objs for v in o.data.vertices)
    armatures = [o for o in bpy.data.objects if o.type == "ARMATURE"]
    print(f"Height: {max_z - min_z:.4f} m (z=[{min_z:.4f}, {max_z:.4f}])")
    print(f"Armatures: {len(armatures)} | Actions: {len(bpy.data.actions)}")
    assert abs(min_z) <= 0.002 and abs(max_z - 1.80) <= 0.01
    assert len(armatures) == 0 and len(bpy.data.actions) == 0

    bpy.ops.wm.save_as_mainfile(filepath=str(BLEND_PATH))
    exported = export_objects_to_glb(exported_objs, GLB_OUT, export_apply=True)
    print(f"Saved blend: {BLEND_PATH} ({BLEND_PATH.stat().st_size} bytes)")
    print(f"Exported glb: {exported} ({exported.stat().st_size} bytes)")
    print("ALL STEP 003 ASSERTIONS PASSED.")


if __name__ == "__main__":
    main()
