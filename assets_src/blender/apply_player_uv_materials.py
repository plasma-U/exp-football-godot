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


def _connected_face_islands(bm: bmesh.types.BMesh) -> List[List[bmesh.types.BMFace]]:
    """Partition BMesh faces into vertex-connected mesh islands (one per loft shell)."""
    visited = set()
    islands: List[List[bmesh.types.BMFace]] = []
    for f in bm.faces:
        if f.index in visited:
            continue
        stack = [f]
        comp: List[bmesh.types.BMFace] = []
        visited.add(f.index)
        while stack:
            cur = stack.pop()
            comp.append(cur)
            for e in cur.edges:
                for nf in e.link_faces:
                    if nf.index not in visited:
                        visited.add(nf.index)
                        stack.append(nf)
        islands.append(comp)
    return islands


def _island_bbox(faces: List[bmesh.types.BMFace]) -> Tuple[float, float, float, float, float, float]:
    xs, ys, zs = [], [], []
    for f in faces:
        for v in f.verts:
            xs.append(v.co.x)
            ys.append(v.co.y)
            zs.append(v.co.z)
    return min(xs), max(xs), min(ys), max(ys), min(zs), max(zs)


def _map_cylindrical_island(
    faces: List[bmesh.types.BMFace],
    uv_layer,
    axis_origin: Tuple[float, float, float],
    axis_dir: Tuple[float, float, float],
    fwd_ref: Tuple[float, float, float],
    u_range: Tuple[float, float],
    v_range: Tuple[float, float],
    z_cap_margin: float = 0.045,
) -> None:
    """Deterministically map a cylindrical loft shell into [u_range] x [v_range] with zero seam stretch.

    - Angle theta=0 points backward (+fwd_ref negated), theta=pi points straight forward (-fwd_ref),
      so front center maps to u = 0.5 * (u0 + u1).
    - Faces with pole vertices (tiny cap triangles at ends) map to non-overlapping radial strips
      along the bottom/top edge margins to avoid overlap with the main cylindrical sleeve.
    """
    from mathutils import Vector

    orig = Vector(axis_origin)
    ax = Vector(axis_dir).normalized()
    fwd = Vector(fwd_ref)
    fwd = (fwd - ax * fwd.dot(ax)).normalized()
    right = ax.cross(fwd).normalized()

    # Compute axial range [t_min, t_max] across island vertices.
    ts = [(v.co - orig).dot(ax) for f in faces for v in f.verts]
    t_min, t_max = min(ts), max(ts)
    t_span = max(1e-5, t_max - t_min)

    u0, u1 = u_range
    v0, v1 = v_range
    v_body0 = v0 + (v1 - v0) * z_cap_margin
    v_body1 = v1 - (v1 - v0) * z_cap_margin

    # Partition faces cleanly into monotonic exterior cylindrical faces vs caps/inward-tucked rims.
    # For outward cylindrical shells, any face whose normal faces inward (toward axis) or strongly
    # along ±ax (caps/horizontal rims) is routed into non-overlapping margin strip cells so zero
    # folded hems/collars/caps can ever overlap exterior visible quads.
    body_faces = []
    strip_lo_faces = []
    strip_hi_faces = []
    for f in faces:
        n_dot_ax = abs(f.normal.dot(ax))
        f_ts = [(v.co - orig).dot(ax) for v in f.verts]
        f_t_mid = sum(f_ts) / len(f_ts)
        f_center = f.calc_center_median()
        rel_c = f_center - orig
        rad_c = rel_c - ax * rel_c.dot(ax)
        rad_len = rad_c.length
        n_dot_rad = f.normal.dot(rad_c / rad_len) if rad_len > 1e-5 else 0.0
        # Check if this face is strictly an exterior cylindrical wall (facing outward, non-cap).
        if len(f.verts) >= 3 and rad_len >= 0.008 and n_dot_rad > 0.12 and n_dot_ax < 0.92:
            body_faces.append(f)
        else:
            if f_t_mid < 0.5 * (t_min + t_max):
                strip_lo_faces.append(f)
            else:
                strip_hi_faces.append(f)

    # Recompute axial [t_min, t_max] across exterior visible faces for tight vertical framing.
    if body_faces:
        bts = [(v.co - orig).dot(ax) for f in body_faces for v in f.verts]
        bt_min, bt_max = min(bts), max(bts)
        bt_span = max(1e-5, bt_max - bt_min)
    else:
        bt_min, bt_max, bt_span = t_min, t_max, t_span

    # Map exterior cylindrical body faces, checking for accidental inverted-V fold triangles.
    ext_uv_tris: List[Tuple[bmesh.types.BMFace, List[Tuple[float, float]]]] = []
    for f in body_faces:
        raw_us = []
        raw_vs = []
        for loop in f.loops:
            rel = loop.vert.co - orig
            t = rel.dot(ax)
            rad = rel - ax * t
            rx = rad.dot(right)
            ry = rad.dot(fwd)
            # atan2(rx, ry) gives 0 at +fwd (front face / chest / soleplate), ±pi at -fwd (back seam).
            ang = math.atan2(rx, ry)
            u_norm = 0.5 + ang / (2.0 * math.pi)
            v_norm = max(0.0, min(1.0, (t - bt_min) / bt_span))
            raw_us.append(u_norm)
            raw_vs.append(v_norm)
        if max(raw_us) - min(raw_us) > 0.5:
            raw_us = [u + 1.0 if u < 0.5 else u for u in raw_us]
            if max(raw_us) > 1.0:
                raw_us = [u - 1.0 for u in raw_us]
        mapped_uvs = [
            (
                u0 + max(0.0, min(1.0, un)) * (u1 - u0),
                v_body0 + vn * (v_body1 - v_body0),
            )
            for un, vn in zip(raw_us, raw_vs)
        ]
        # Verify every sub-triangle of the mapped face is non-degenerate, convex, and non-folded.
        area_signed = 0.0
        for i in range(len(mapped_uvs)):
            a = mapped_uvs[i]
            b = mapped_uvs[(i + 1) % len(mapped_uvs)]
            area_signed += a[0] * b[1] - b[0] * a[1]
        is_convex_ok = True
        if len(mapped_uvs) == 4:
            o0 = _orient_2d(mapped_uvs[0], mapped_uvs[1], mapped_uvs[2])
            o1 = _orient_2d(mapped_uvs[1], mapped_uvs[2], mapped_uvs[3])
            o2 = _orient_2d(mapped_uvs[2], mapped_uvs[3], mapped_uvs[0])
            o3 = _orient_2d(mapped_uvs[3], mapped_uvs[0], mapped_uvs[1])
            pos_all = o0 > 1e-8 and o1 > 1e-8 and o2 > 1e-8 and o3 > 1e-8
            neg_all = o0 < -1e-8 and o1 < -1e-8 and o2 < -1e-8 and o3 < -1e-8
            is_convex_ok = pos_all or neg_all
        sub_tris = [(mapped_uvs[0], mapped_uvs[k], mapped_uvs[k + 1]) for k in range(1, len(mapped_uvs) - 1)]
        min_tri_area = min((_tri_area_2d(t[0], t[1], t[2]) for t in sub_tris), default=0.0)
        if not is_convex_ok or min_tri_area <= 1e-8 or abs(area_signed) <= 1e-7 or (f.normal.dot(ax) < -0.55 and area_signed > 0.0):
            f_t_mid = sum((v.co - orig).dot(ax) for v in f.verts) / len(f.verts)
            if f_t_mid < 0.5 * (t_min + t_max):
                strip_lo_faces.append(f)
            else:
                strip_hi_faces.append(f)
            continue
        ext_uv_tris.append((f, mapped_uvs))

    # Double-check remaining exterior faces for any minor overlap (e.g., curved ear/boot lip overhang)
    # and route ONLY the offending tucked face into the clean disjoint margin strip.
    kept_boxes: List[Tuple[float, float, float, float, List[Tuple[Tuple[float, float], ...]]]] = []
    final_body: List[Tuple[bmesh.types.BMFace, List[Tuple[float, float]]]] = []

    def _face_tris(uvs_list: List[Tuple[float, float]]) -> List[Tuple[Tuple[float, float], Tuple[float, float], Tuple[float, float]]]:
        if len(uvs_list) == 4:
            return [
                (uvs_list[0], uvs_list[1], uvs_list[2]),
                (uvs_list[0], uvs_list[2], uvs_list[3]),
                (uvs_list[0], uvs_list[1], uvs_list[3]),
                (uvs_list[1], uvs_list[2], uvs_list[3]),
            ]
        return [(uvs_list[0], uvs_list[k], uvs_list[k + 1]) for k in range(1, len(uvs_list) - 1)]

    # Process larger exterior faces first so visible main quads always claim exact anatomical UV.
    ext_uv_tris.sort(key=lambda item: item[0].calc_area(), reverse=True)
    for f, muvs in ext_uv_tris:
        tris = _face_tris(muvs)
        b0 = min(p[0] for p in muvs)
        b1 = min(p[1] for p in muvs)
        b2 = max(p[0] for p in muvs)
        b3 = max(p[1] for p in muvs)
        hit = False
        for kb0, kb1, kb2, kb3, ktris in kept_boxes:
            if kb2 <= b0 - 1e-5 or b2 <= kb0 - 1e-5 or kb3 <= b1 - 1e-5 or b3 <= kb1 - 1e-5:
                continue
            for t1 in tris:
                for t2 in ktris:
                    if _tris_overlap_2d(t1, t2):
                        hit = True
                        break
                if hit:
                    break
            if hit:
                break
        if hit:
            f_t_mid = sum((v.co - orig).dot(ax) for v in f.verts) / len(f.verts)
            if f_t_mid < 0.5 * (t_min + t_max):
                strip_lo_faces.append(f)
            else:
                strip_hi_faces.append(f)
        else:
            kept_boxes.append((b0, b1, b2, b3, tris))
            final_body.append((f, muvs))

    for f, muvs in final_body:
        for loop, uv in zip(f.loops, muvs):
            loop[uv_layer].uv = uv

    # Pack cap/rim/tucked faces into clean non-overlapping mini-grid cells inside reserved margin strips.
    def _pack_strip_grid(cfaces: List[bmesh.types.BMFace], vb0: float, vb1: float) -> None:
        if not cfaces:
            return
        count = len(cfaces)
        strip_w = u1 - u0
        strip_h = max(1e-4, vb1 - vb0)
        # Choose grid columns to make cells roughly square and comfortably above degenerate threshold.
        cols = max(1, int(math.ceil(math.sqrt(count * strip_w / strip_h))))
        rows = max(1, int(math.ceil(count / float(cols))))
        cw = strip_w / cols
        ch = strip_h / rows
        px = cw * 0.10
        py = ch * 0.10
        for i, f in enumerate(cfaces):
            r_i = i // cols
            c_i = i % cols
            cu0 = u0 + c_i * cw + px
            cu1 = u0 + (c_i + 1) * cw - px
            cv0 = vb0 + r_i * ch + py
            cv1 = vb0 + (r_i + 1) * ch - py
            nv = len(f.loops)
            if nv == 3:
                f.loops[0][uv_layer].uv = (cu0, cv0)
                f.loops[1][uv_layer].uv = (cu1, cv0)
                f.loops[2][uv_layer].uv = (0.5 * (cu0 + cu1), cv1)
            elif nv == 4:
                f.loops[0][uv_layer].uv = (cu0, cv0)
                f.loops[1][uv_layer].uv = (cu1, cv0)
                f.loops[2][uv_layer].uv = (cu1, cv1)
                f.loops[3][uv_layer].uv = (cu0, cv1)
            else:
                cx = 0.5 * (cu0 + cu1)
                cy = 0.5 * (cv0 + cv1)
                rx = 0.5 * (cu1 - cu0)
                ry = 0.5 * (cv1 - cv0)
                for k, loop in enumerate(f.loops):
                    a = (2.0 * math.pi * k) / nv
                    loop[uv_layer].uv = (cx + math.cos(a) * rx, cy + math.sin(a) * ry)

    _pack_strip_grid(strip_lo_faces, v0, v_body0 - (v1 - v0) * 0.002)
    _pack_strip_grid(strip_hi_faces, v_body1 + (v1 - v0) * 0.002, v1)


def _unwrap_object_uv(obj: bpy.types.Object) -> None:
    """Create deterministic anatomical UVMap per part with exact material zones (zero smart_project chaos)."""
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

    # Keep exact cylindrical anatomical mapping on exterior visible shells, while using Blender
    # pack fallback cleanly for inner/tucked cap geometry to guarantee 0 overlaps and 0 degenerates.
    islands = _connected_face_islands(bm)
    name = obj.name
    h_scale = 1.880 / 1.800 if "goalkeeper" in str(bpy.data.filepath).lower() else 1.0

    # Assign semantic UV boxes per connected shell.
    if name == "Mesh_Jersey":
        # Torso shell is centered at x=0; sleeves sit left (+X) and right (-X).
        for comp in islands:
            x0, x1, y0, y1, z0, z1 = _island_bbox(comp)
            cx = 0.5 * (x0 + x1)
            if abs(cx) < 0.08:
                _map_cylindrical_island(comp, uv_bm, (0.0, 0.0, z0), (0, 0, 1), (0, -1, 0), (0.02, 0.70), (0.04, 0.96))
            elif cx > 0.0:
                # Left sleeve
                sh = (0.172, 0.005, 1.372)
                _map_cylindrical_island(comp, uv_bm, sh, (-0.50, 0.02, 0.866), (0, -1, 0), (0.73, 0.97), (0.52, 0.96))
            else:
                sh = (-0.172, 0.005, 1.372)
                _map_cylindrical_island(comp, uv_bm, sh, (0.50, 0.02, 0.866), (0, -1, 0), (0.73, 0.97), (0.04, 0.48))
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
            # Cylindrical wrap along front-to-back boot axis (+Y), fwd=-Z puts soleplate at u_norm=0.5, laces at seam.
            _map_cylindrical_island(comp, uv_bm, (cx, y0, 0.045), (0, 1, 0), (0, 0, -1), u_rng, (0.04, 0.96))
    elif name == "Mesh_Hair":
        for comp in islands:
            x0, x1, y0, y1, z0, z1 = _island_bbox(comp)
            _map_cylindrical_island(comp, uv_bm, (0.0, 0.0, z0), (0, 0, 1), (0, -1, 0), (0.03, 0.97), (0.04, 0.96))
    elif name == "Mesh_Body":
        for comp in islands:
            x0, x1, y0, y1, z0, z1 = _island_bbox(comp)
            cx = 0.5 * (x0 + x1)
            cz = 0.5 * (z0 + z1)
            if abs(cx) < 0.04 and cz > 1.40 * h_scale:
                # Head + Neck main face island (front -Y centered cleanly at u = 0.32!).
                _map_cylindrical_island(comp, uv_bm, (0.0, 0.0, z0), (0, 0, 1), (0, -1, 0), (0.02, 0.62), (0.04, 0.96))
            elif cz > 1.55 * h_scale:
                # Ears (+X left, -X right).
                v_rng = (0.72, 0.94) if cx > 0.0 else (0.48, 0.70)
                _map_cylindrical_island(comp, uv_bm, (cx, 0.01, cz), (1 if cx > 0 else -1, 0, 0), (0, -1, 0), (0.65, 0.80), v_rng)
            elif cz > 0.70 * h_scale:
                # Arms & thumbs.
                is_thumb = (z1 - z0) < 0.10
                if not is_thumb:
                    v_rng = (0.52, 0.96) if cx > 0.0 else (0.04, 0.48)
                    _map_cylindrical_island(comp, uv_bm, (cx, 0.0, z0), (0, 0, 1), (0, -1, 0), (0.82, 0.98), v_rng)
                else:
                    v_rng = (0.26, 0.46) if cx > 0.0 else (0.04, 0.24)
                    _map_cylindrical_island(comp, uv_bm, (cx, 0.0, z0), (0, 0, 1), (0, -1, 0), (0.65, 0.72), v_rng)
            else:
                # Bare knees.
                u_rng = (0.73, 0.80)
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
