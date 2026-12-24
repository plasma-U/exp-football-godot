"""Generate a UV-ready 0.20 m radius stylized 3D football (Phase V1, Step 004).

Creates:
    assets_src/blender/football.blend
    assets/props/ball/football.glb

Geometry:
    Classic generic truncated icosahedron (12 pentagonal panels + 20 hexagonal panels)
    projected onto an exact 0.200 m radius sphere with crisp subtle panel seams
    and smooth curved panel faces. Origin sits at exact geometric center (0, 0, 0).

Materials (Principled BSDF):
    Mat_BallPrimary   - off-white synthetic shell (20 hexagonal panels)
    Mat_BallSecondary - dark charcoal high-contrast pattern (12 pentagonal panels)
"""

from __future__ import annotations

import math
import sys
from pathlib import Path
from typing import Dict, List, Tuple

import bmesh
import bpy
from mathutils import Vector

SCRIPT_DIR = Path(__file__).resolve().parent
PROJECT_ROOT = SCRIPT_DIR.parent.parent
if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))

from export_glb import apply_object_transforms, export_objects_to_glb, reset_scene

BLEND_OUT = SCRIPT_DIR / "football.blend"
GLB_OUT = PROJECT_ROOT / "assets" / "props" / "ball" / "football.glb"

BALL_RADIUS = 0.200
SEAM_RADIUS = 0.1986  # 1.4 mm subtle seam groove; stays strictly inside 0.20 +/- 0.002 m.


def _create_material(
    name: str,
    rgba: Tuple[float, float, float, float],
    roughness: float,
    metallic: float = 0.0,
    spec_ior: float = 0.52,
    coat_weight: float = 0.15,
) -> bpy.types.Material:
    mat = bpy.data.materials.new(name=name)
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
        bsdf.inputs["Coat Weight"].default_value = coat_weight
    mat.diffuse_color = rgba
    return mat


def _build_truncated_icosahedron_panels() -> Tuple[List[List[Vector]], List[int]]:
    """Return 32 planar panel polygons (corners on unit sphere) and material indices.

    mat_index 0 = hexagon (Mat_BallPrimary)
    mat_index 1 = pentagon (Mat_BallSecondary)
    """
    tmp_bm = bmesh.new()
    bmesh.ops.create_icosphere(tmp_bm, subdivisions=1, radius=1.0)
    tmp_bm.verts.ensure_lookup_table()
    # Truncate every vertex by 1/3 along incident edges -> 12 pentagons + 20 hexagons.
    bmesh.ops.bevel(
        tmp_bm,
        geom=list(tmp_bm.verts),
        offset=100.0 / 3.0,
        offset_type="PERCENT",
        segments=1,
        profile=0.5,
        affect="VERTICES",
        clamp_overlap=True,
    )
    bmesh.ops.remove_doubles(tmp_bm, verts=tmp_bm.verts, dist=1e-4)
    bmesh.ops.recalc_face_normals(tmp_bm, faces=tmp_bm.faces)

    panels: List[List[Vector]] = []
    mat_indices: List[int] = []
    for f in tmp_bm.faces:
        n_verts = len(f.verts)
        if n_verts not in (5, 6):
            continue
        corners = [v.co.normalized() for v in f.verts]
        panels.append(corners)
        mat_indices.append(1 if n_verts == 5 else 0)

    tmp_bm.free()
    assert len(panels) == 32, f"Expected 32 panels (12 pent + 20 hex), got {len(panels)}"
    assert sum(1 for m in mat_indices if m == 1) == 12, "Expected 12 pentagons"
    assert sum(1 for m in mat_indices if m == 0) == 20, "Expected 20 hexagons"
    return panels, mat_indices


def _build_ball_mesh() -> bpy.types.Object:
    panels, mat_indices = _build_truncated_icosahedron_panels()
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")

    # Pack 32 panel islands cleanly into a 6 x 6 grid inside [0.0, 1.0].
    # Each cell gets generous margin padding so zero bleed or overlap occurs.
    grid_n = 6
    cell_size = 1.0 / grid_n
    cell_pad = cell_size * 0.14  # >0.023 UV margin between adjacent islands.
    island_r = (cell_size * 0.5) - cell_pad

    for p_idx, (corners, mat_idx) in enumerate(zip(panels, mat_indices)):
        # Subdivide each polygon edge once so the spherical silhouette stays
        # within 0.400 +/- 0.004 m on X, Y, and Z from every orientation.
        dense_corners: List[Vector] = []
        raw_n = len(corners)
        for i in range(raw_n):
            c0 = corners[i]
            c1 = corners[(i + 1) % raw_n]
            dense_corners.append(c0)
            dense_corners.append((c0 + c1).normalized())
        n = len(dense_corners)
        center_dir = sum(corners, Vector()).normalized()

        # Local tangent frame for flat distortion-free per-panel UV projection.
        ref = Vector((0.0, 0.0, 1.0)) if abs(center_dir.z) < 0.9 else Vector((1.0, 0.0, 0.0))
        t_u = ref.cross(center_dir).normalized()
        t_v = center_dir.cross(t_u).normalized()

        # UV grid cell center for this panel.
        gx = p_idx % grid_n
        gy = p_idx // grid_n
        uv_cx = (gx + 0.5) * cell_size
        uv_cy = (gy + 0.5) * cell_size

        # Maximum projected radius in tangent plane so island fills cell uniformly.
        max_proj = max(
            math.hypot((c - center_dir * c.dot(center_dir)).dot(t_u), (c - center_dir * c.dot(center_dir)).dot(t_v))
            for c in dense_corners
        )
        uv_scale = island_r / max_proj

        def _dir_to_uv(d: Vector) -> Tuple[float, float]:
            proj = d - center_dir * d.dot(center_dir)
            return (
                uv_cx + proj.dot(t_u) * uv_scale,
                uv_cy + proj.dot(t_v) * uv_scale,
            )

        # Build concentric curved rings per panel (all independent islands in UV space):
        # Ring 0: outer seam edge (slightly recessed at SEAM_RADIUS)
        # Ring 1: seam lip rise (smooth spherical surface at BALL_RADIUS)
        # Ring 2: mid panel ring (smooth spherical curvature at BALL_RADIUS)
        # Center: apex vertex at exact BALL_RADIUS
        rings_spec = [
            (1.00, SEAM_RADIUS),   # seam floor edge
            (0.91, BALL_RADIUS),   # crisp seam shoulder bevel
            (0.50, BALL_RADIUS),   # mid curved dome ring
        ]

        ring_verts: List[List[bmesh.types.BMVert]] = []
        ring_uvs: List[List[Tuple[float, float]]] = []
        for frac, rad in rings_spec:
            verts_r = []
            uvs_r = []
            for c in dense_corners:
                d = (center_dir * (1.0 - frac) + c * frac).normalized()
                verts_r.append(bm.verts.new(d * rad))
                uvs_r.append(_dir_to_uv(d))
            ring_verts.append(verts_r)
            ring_uvs.append(uvs_r)

        c_vert = bm.verts.new(center_dir * BALL_RADIUS)
        c_uv = (uv_cx, uv_cy)

        # Quad strips between concentric rings.
        for r in range(len(ring_verts) - 1):
            v0, v1 = ring_verts[r], ring_verts[r + 1]
            u0, u1 = ring_uvs[r], ring_uvs[r + 1]
            for i in range(n):
                ni = (i + 1) % n
                f = bm.faces.new((v0[i], v0[ni], v1[ni], v1[i]))
                f.material_index = mat_idx
                f.smooth = True
                for loop, uv_pt in zip(f.loops, (u0[i], u0[ni], u1[ni], u1[i])):
                    loop[uv_layer].uv = uv_pt

        # Inner triangle fan around panel center.
        last_v = ring_verts[-1]
        last_u = ring_uvs[-1]
        for i in range(n):
            ni = (i + 1) % n
            f = bm.faces.new((last_v[i], last_v[ni], c_vert))
            f.material_index = mat_idx
            f.smooth = True
            for loop, uv_pt in zip(f.loops, (last_u[i], last_u[ni], c_uv)):
                loop[uv_layer].uv = uv_pt

    # Keep seam UV island borders separated while welding seam geometry verts cleanly?
    # Note: remove_doubles merges shared seam vertices across panels while preserving per-loop UVs!
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)

    mesh = bpy.data.meshes.new("Mesh_Ball")
    bm.to_mesh(mesh)
    bm.free()

    # Keep subtle panel seam crease readable while keeping interior panel faces smooth.
    for poly in mesh.polygons:
        poly.use_smooth = True

    mat_primary = _create_material(
        "Mat_BallPrimary",
        (0.94, 0.94, 0.91, 1.0),
        roughness=0.35,
        metallic=0.0,
        spec_ior=0.55,
        coat_weight=0.18,
    )
    mat_secondary = _create_material(
        "Mat_BallSecondary",
        (0.025, 0.028, 0.038, 1.0),
        roughness=0.38,
        metallic=0.0,
        spec_ior=0.50,
        coat_weight=0.18,
    )
    mesh.materials.append(mat_primary)
    mesh.materials.append(mat_secondary)

    obj = bpy.data.objects.new("Mesh_Ball", mesh)
    obj.location = (0.0, 0.0, 0.0)
    obj.rotation_euler = (0.0, 0.0, 0.0)
    obj.scale = (1.0, 1.0, 1.0)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def _tri_area_2d(a, b, c) -> float:
    return 0.5 * abs((b[0] - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (b[1] - a[1]))


def _orient_2d(a, b, c) -> float:
    return (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])


def _point_in_tri_strict(p, tri, eps: float = 1e-7) -> bool:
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


def _tris_overlap_2d(t1, t2) -> bool:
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
    return any(_point_in_tri_strict(p, t2) for p in t1) or any(_point_in_tri_strict(p, t1) for p in t2)


def _audit_ball(obj: bpy.types.Object) -> None:
    mesh = obj.data
    mesh.calc_loop_triangles()

    radii = [v.co.length for v in mesh.vertices]
    min_r, max_r = min(radii), max(radii)
    xs = [v.co.x for v in mesh.vertices]
    ys = [v.co.y for v in mesh.vertices]
    zs = [v.co.z for v in mesh.vertices]
    span = (max(xs) - min(xs), max(ys) - min(ys), max(zs) - min(zs))

    mat_counts: Dict[str, int] = {m.name: 0 for m in mesh.materials}
    for poly in mesh.polygons:
        mat_counts[mesh.materials[poly.material_index].name] += 1

    uv_data = mesh.uv_layers["UVMap"].data
    min_u = min_v = float("inf")
    max_u = max_v = float("-inf")
    degen = 0
    densities = []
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
            degen += 1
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
    spread = densities[int(len(densities) * 0.95)] / densities[int(len(densities) * 0.05)]

    print("=== Step 004 Football Audit ===")
    print(f"Objects: {[o.name for o in bpy.data.objects]}")
    print(f"Triangles: {len(mesh.loop_triangles)} | Verts: {len(mesh.vertices)} | Polygons: {len(mesh.polygons)}")
    print(f"Radius: min={min_r:.4f} m, max={max_r:.4f} m")
    print(f"BBox span: ({span[0]:.4f}, {span[1]:.4f}, {span[2]:.4f}) m")
    print(f"Materials ({len(mesh.materials)}): {mat_counts}")
    print(
        f"UVMap: u=[{min_u:.4f}, {max_u:.4f}], v=[{min_v:.4f}, {max_v:.4f}], "
        f"degen={degen}, overlaps={overlaps}, texel_p95/p05={spread:.2f}"
    )

    assert len(bpy.data.objects) == 1 and bpy.data.objects[0].name == "Mesh_Ball"
    assert 600 <= len(mesh.loop_triangles) <= 2000
    assert abs(min_r - BALL_RADIUS) <= 0.002 and abs(max_r - BALL_RADIUS) <= 0.002
    for s in span:
        assert abs(s - 0.400) <= 0.004, f"Ball bbox span outside 0.400+/-0.004: {span}"
    assert [m.name for m in mesh.materials] == ["Mat_BallPrimary", "Mat_BallSecondary"]
    assert mat_counts["Mat_BallPrimary"] > 0 and mat_counts["Mat_BallSecondary"] > 0
    assert min_u >= 0.0 and max_u <= 1.0 and min_v >= 0.0 and max_v <= 1.0
    assert degen == 0 and overlaps == 0
    assert len(bpy.data.actions) == 0


def main() -> None:
    reset_scene()
    ball = _build_ball_mesh()
    apply_object_transforms([ball], location=False, rotation=True, scale=True)
    _audit_ball(ball)

    BLEND_OUT.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(BLEND_OUT))
    exported = export_objects_to_glb([ball], GLB_OUT, export_apply=True)
    print(f"Saved blend: {BLEND_OUT} ({BLEND_OUT.stat().st_size} bytes)")
    print(f"Exported glb: {exported} ({exported.stat().st_size} bytes)")
    print("ALL STEP 004 ASSERTIONS PASSED.")


if __name__ == "__main__":
    main()
