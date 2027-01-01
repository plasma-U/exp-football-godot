"""Generate stylized athletic 1.80 m modular footballer base meshes (Phase V1, Step 002).

Creates:
    assets_src/blender/player_modular.blend
    assets/characters/player/player_modular_mesh.glb

Strict modularity:
    Six separate mesh objects (NEVER joined/fused), all with origin (0, 0, 0),
    rotation (0, 0, 0), scale (1, 1, 1), and zero Armatures/bones/weights/animations:
      - Mesh_Body
      - Mesh_Hair
      - Mesh_Jersey
      - Mesh_Shorts
      - Mesh_Socks
      - Mesh_Boots

Coordinate convention (Blender Z-up -> Godot Y-up via export_yup=True):
    +Z = up (boot soles flush at Z = 0.000, top of Mesh_Hair at Z = 1.800)
    -Y = forward
    +X = anatomical left, -X = anatomical right
"""

from __future__ import annotations

import math
import sys
from pathlib import Path
from typing import List, Sequence, Tuple

import bmesh
import bpy
from mathutils import Matrix, Vector

SCRIPT_DIR = Path(__file__).resolve().parent
PROJECT_ROOT = SCRIPT_DIR.parent.parent
if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))

from export_glb import apply_object_transforms, export_objects_to_glb, reset_scene

BLEND_OUT = SCRIPT_DIR / "player_modular.blend"
GLB_OUT = PROJECT_ROOT / "assets" / "characters" / "player" / "player_modular_mesh.glb"

EXPECTED_MESH_NAMES = [
    "Mesh_Body",
    "Mesh_Hair",
    "Mesh_Jersey",
    "Mesh_Shorts",
    "Mesh_Socks",
    "Mesh_Boots",
]

# Shared stance & joint landmarks (meters, Blender Z-up, front = -Y).
LEG_X = 0.110
SHOULDER_X = 0.172
SHOULDER_Y = 0.005
SHOULDER_Z = 1.372

# Arm A-pose vectors (left side +X; right mirrors X).
# Upper arm angled ~30 deg outward from vertical torso side.
ARM_DIR_UPPER = Vector((0.50, -0.02, -0.8658)).normalized()
UPPER_ARM_LEN = 0.290
ELBOW_POS_L = Vector((SHOULDER_X, SHOULDER_Y, SHOULDER_Z)) + ARM_DIR_UPPER * UPPER_ARM_LEN

ARM_DIR_FORE = Vector((0.46, -0.14, -0.8768)).normalized()
FORE_ARM_LEN = 0.260
WRIST_POS_L = ELBOW_POS_L + ARM_DIR_FORE * FORE_ARM_LEN


def _mirror_x(v: Vector) -> Vector:
    return Vector((-v.x, v.y, v.z))


def _ortho_frame(tangent: Vector) -> Tuple[Vector, Vector]:
    """Build deterministic orthonormal basis (u, v) perpendicular to tangent."""
    t = tangent.normalized()
    ref = Vector((0.0, 1.0, 0.0)) if abs(t.y) < 0.85 else Vector((1.0, 0.0, 0.0))
    u = ref.cross(t).normalized()
    v = t.cross(u).normalized()
    return u, v


def _add_loft_ring(
    bm: bmesh.types.BMesh,
    center: Vector,
    u_axis: Vector,
    v_axis: Vector,
    rx: float,
    ry: float,
    segments: int,
    *,
    phase: float = 0.0,
    shape_fn=None,
) -> List[bmesh.types.BMVert]:
    """Append a closed elliptical (optionally shaped) vertex ring to bm."""
    ring: List[bmesh.types.BMVert] = []
    for i in range(segments):
        theta = phase + (2.0 * math.pi * i) / segments
        cx = math.cos(theta)
        sy = math.sin(theta)
        if shape_fn is not None:
            lx, ly = shape_fn(theta, cx, sy, rx, ry)
        else:
            lx, ly = cx * rx, sy * ry
        pos = center + u_axis * lx + v_axis * ly
        ring.append(bm.verts.new(pos))
    return ring


def _bridge_rings(
    bm: bmesh.types.BMesh,
    rings: Sequence[Sequence[bmesh.types.BMVert]],
    cap_start: bool = False,
    cap_end: bool = False,
) -> None:
    """Connect sequential vertex rings of equal length with quad faces."""
    if len(rings) < 2:
        return
    n = len(rings[0])
    for r_idx in range(len(rings) - 1):
        r0 = rings[r_idx]
        r1 = rings[r_idx + 1]
        for i in range(n):
            ni = (i + 1) % n
            bm.faces.new((r0[i], r0[ni], r1[ni], r1[i]))
    if cap_start:
        c0 = sum((v.co for v in rings[0]), Vector()) / n
        cv = bm.verts.new(c0)
        for i in range(n):
            ni = (i + 1) % n
            bm.faces.new((rings[0][ni], rings[0][i], cv))
    if cap_end:
        c1 = sum((v.co for v in rings[-1]), Vector()) / n
        cv = bm.verts.new(c1)
        for i in range(n):
            ni = (i + 1) % n
            bm.faces.new((rings[-1][i], rings[-1][ni], cv))


def _finalize_mesh_object(name: str, bm: bmesh.types.BMesh) -> bpy.types.Object:
    """Recalculate outward normals, smooth-shade, and create a scene mesh object at origin."""
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)

    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()

    for poly in mesh.polygons:
        poly.use_smooth = True

    obj = bpy.data.objects.new(name, mesh)
    obj.location = (0.0, 0.0, 0.0)
    obj.rotation_euler = (0.0, 0.0, 0.0)
    obj.scale = (1.0, 1.0, 1.0)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def _head_shape(theta: float, cx: float, sy: float, rx: float, ry: float, z_norm: float):
    """Athletic cranial, cheekbone, orbital socket, brow, nose, lip, and jaw shaping (-Y = front)."""
    lx = cx * rx
    ly = sy * ry
    if sy < 0.0:
        front = -sy
        center_mask = max(0.0, 1.0 - abs(cx) * 1.15)
        # Taper lower jaw cleanly toward chin while retaining athletic masseter width.
        jaw_taper = max(0.0, 1.0 - z_norm * 1.55)
        lx *= 1.0 - 0.17 * front * jaw_taper
        # Subtle cheekbone (zygomatic) widening at mid-face.
        cheek_band = math.exp(-((z_norm - 0.36) / 0.14) ** 2)
        side_cheek = max(0.0, abs(cx) - 0.28) * front
        lx *= 1.0 + 0.065 * cheek_band * side_cheek
        # Subtle temple hollow above brow edges.
        temple_band = math.exp(-((z_norm - 0.66) / 0.14) ** 2)
        lx *= 1.0 - 0.035 * temple_band * (abs(cx) ** 1.6) * front
        # Chin & jaw shelf facing -Y.
        chin_band = math.exp(-((z_norm - 0.14) / 0.10) ** 2)
        ly -= 0.013 * chin_band * (front ** 2.2)
        # Subtle lip / mouth contour.
        lip_band = math.exp(-((z_norm - 0.25) / 0.045) ** 2)
        ly -= 0.006 * lip_band * (front ** 4.0)
        # Brow ridge framing the eye sockets.
        brow_band = math.exp(-((z_norm - 0.61) / 0.075) ** 2)
        ly -= 0.010 * brow_band * (front ** 2.4)
        # Recessed orbital eye sockets (left and right of midline).
        eye_z = math.exp(-((z_norm - 0.51) / 0.075) ** 2)
        eye_x = math.exp(-((abs(cx) - 0.34) / 0.18) ** 2)
        ly += 0.0095 * eye_z * eye_x * (front ** 1.6)
        # Sculpted nose bridge and tip tapering cleanly downward.
        nose_band = math.exp(-((z_norm - 0.42) / 0.105) ** 2)
        nose_tip = math.exp(-((z_norm - 0.355) / 0.048) ** 2)
        ly -= (0.016 * nose_band + 0.008 * nose_tip) * (front ** 9.0) * (0.4 + 0.6 * center_mask)
        # Slight forehead slope above brow.
        if z_norm > 0.72:
            ly += 0.006 * ((z_norm - 0.72) / 0.28) * front
    else:
        # Fuller occipital cranium and defined nape taper toward +Y.
        back = sy
        if 0.35 < z_norm < 0.88:
            ly += 0.009 * back * math.sin(min(1.0, (z_norm - 0.30) / 0.62) * math.pi)
        elif z_norm < 0.22:
            ly -= 0.006 * (1.0 - z_norm / 0.22) * (back ** 1.5)
    return lx, ly


def _add_sculpted_ear(
    bm: bmesh.types.BMesh,
    side: float,
    x_attach: float,
    y_center: float,
    z_center: float,
    scale: float = 1.0,
) -> None:
    """Append a compact, anatomically angled outer ear shell seamlessly embedded in the head."""
    # Ear loops stack outward along X*side with swept-back C-curve contour.
    layers = [
        (0.000, 0.002 * scale, 0.016 * scale, 0.029 * scale),  # base embedded in skull
        (0.008 * side * scale, 0.004 * scale, 0.014 * scale, 0.027 * scale),  # mid concha flare
        (0.013 * side * scale, 0.007 * scale, 0.011 * scale, 0.022 * scale),  # outer helix rim
        (0.010 * side * scale, 0.006 * scale, 0.007 * scale, 0.016 * scale),  # inner hollow rim
    ]
    segs = 8
    rings = []
    for dx, dy, ry, rz in layers:
        ring = []
        for i in range(segs):
            th = (2.0 * math.pi * i) / segs
            cy = math.cos(th)
            sz = math.sin(th)
            # Taper ear lobe at bottom (sz < 0) and flare helix slightly at top-back.
            lobe_taper = 0.72 if sz < -0.35 else 1.0
            py = y_center + dy + cy * ry * lobe_taper + (0.003 * scale if sz > 0.2 and cy > 0.0 else 0.0)
            pz = z_center + sz * rz
            px = x_attach + dx + (0.002 * side * scale * max(0.0, cy))
            ring.append(bm.verts.new(Vector((px, py, pz))))
        if side < 0.0:
            ring = list(reversed(ring))
        rings.append(ring)
    _bridge_rings(bm, rings, cap_start=True, cap_end=True)


def _build_body() -> bpy.types.Object:
    """Build Mesh_Body: sculpted head + ears, neck, athletic arms + thumb/finger hands, and knees."""
    bm = bmesh.new()
    u_world = Vector((1.0, 0.0, 0.0))
    v_world = Vector((0.0, 1.0, 0.0))

    # --- Head + Neck (higher-res continuous loft for sculpted orbital, jaw, and nose form) ---
    head_neck_profiles = [
        # (z, y_offset, rx, ry, z_norm_for_head)
        (1.440, 0.010, 0.072, 0.070, -1.0),  # trapezius/collar base
        (1.472, 0.008, 0.060, 0.061, -1.0),  # lower neck
        (1.512, 0.002, 0.056, 0.058, -1.0),  # mid neck
        (1.546, -0.004, 0.057, 0.062, -1.0), # throat / upper neck
        (1.564, -0.012, 0.061, 0.072, 0.03), # jaw under-plane
        (1.584, -0.014, 0.070, 0.087, 0.14), # chin / mandible
        (1.608, -0.011, 0.076, 0.094, 0.25), # lips / mouth plane
        (1.630, -0.007, 0.080, 0.098, 0.37), # cheekbones / nose tip
        (1.650, -0.004, 0.082, 0.100, 0.49), # orbital eye socket level
        (1.672, -0.001, 0.083, 0.102, 0.61), # brow ridge / upper ear
        (1.698, 0.003, 0.083, 0.102, 0.72),  # forehead / temples
        (1.732, 0.006, 0.076, 0.094, 0.84),  # upper cranium
        (1.758, 0.006, 0.055, 0.068, 0.93),  # crown taper
        (1.772, 0.005, 0.024, 0.029, 0.98),  # top skull cap
    ]
    head_rings = []
    segs_head = 26
    for z, y_off, rx, ry, zn in head_neck_profiles:
        fn = None
        if zn >= 0.0:
            fn = lambda th, cx, sy, _rx, _ry, _zn=zn: _head_shape(th, cx, sy, _rx, _ry, _zn)
        head_rings.append(
            _add_loft_ring(bm, Vector((0.0, y_off, z)), u_world, v_world, rx, ry, segs_head, shape_fn=fn)
        )
    _bridge_rings(bm, head_rings, cap_start=True, cap_end=True)

    # Symmetric sculpted outer ears sitting slightly behind face midline (+Y).
    for side in (1.0, -1.0):
        _add_sculpted_ear(bm, side, x_attach=0.076 * side, y_center=0.009, z_center=1.648, scale=1.0)

    # --- Bare Arms + Athletic Palm/Finger Block + Separate Thumb ---
    arm_segs = 14
    for side in (1.0, -1.0):
        sh_pos = Vector((SHOULDER_X * side, SHOULDER_Y, SHOULDER_Z))
        d_up = Vector((ARM_DIR_UPPER.x * side, ARM_DIR_UPPER.y, ARM_DIR_UPPER.z)).normalized()
        el_pos = Vector((ELBOW_POS_L.x * side, ELBOW_POS_L.y, ELBOW_POS_L.z))
        d_fo = Vector((ARM_DIR_FORE.x * side, ARM_DIR_FORE.y, ARM_DIR_FORE.z)).normalized()
        wr_pos = Vector((WRIST_POS_L.x * side, WRIST_POS_L.y, WRIST_POS_L.z))

        stations = [
            (sh_pos + d_up * 0.075, d_up, 0.053, 0.055),  # tucked inside sleeve
            (sh_pos + d_up * 0.160, d_up, 0.051, 0.053),  # bicep muscle bulge
            (el_pos - d_up * 0.042, d_up, 0.044, 0.046),  # elbow upper loop
            (el_pos, (d_up + d_fo).normalized(), 0.041, 0.044),  # elbow crease
            (el_pos + d_fo * 0.044, d_fo, 0.045, 0.048),  # brachioradialis bulge
            (el_pos + d_fo * 0.105, d_fo, 0.043, 0.046),  # mid forearm taper
            (el_pos + d_fo * 0.190, d_fo, 0.034, 0.037),  # lower forearm
            (wr_pos, d_fo, 0.026, 0.032),                 # wrist
            # Athletic palm + gently curled 4-finger silhouette.
            (wr_pos + d_fo * 0.032, d_fo, 0.022, 0.041),  # heel of palm
            (wr_pos + d_fo * 0.072, d_fo, 0.019, 0.045),  # palm widest / knuckles
            (wr_pos + d_fo * 0.112, d_fo, 0.015, 0.041),  # proximal finger bend
            (wr_pos + d_fo * 0.146, d_fo, 0.012, 0.031),  # mid fingers curled slightly inward
            (wr_pos + d_fo * 0.162, d_fo, 0.009, 0.020),  # fingertips
        ]

        arm_rings = []
        for idx, (ctr, tang, rx, ry) in enumerate(stations):
            v_ax = Vector((0.0, 1.0, 0.0))
            v_ax = (v_ax - tang * v_ax.dot(tang)).normalized()
            u_ax = v_ax.cross(tang).normalized() * side
            # Subtle natural inward curl of fingers on stations >= 10.
            curl_ctr = ctr
            if idx >= 10:
                curl_ctr = ctr - u_ax * (0.004 * (idx - 9))
            # Subtle knuckle ridge on station 9.
            if idx == 9:
                def _knuckle_fn(th, cx, sy, _rx, _ry):
                    lx = cx * _rx
                    ly = sy * _ry
                    if cx > 0.2:
                        lx += 0.003 * math.cos(sy * 6.0) * cx
                    return lx, ly
                fn = _knuckle_fn
            else:
                fn = None
            ring = _add_loft_ring(bm, curl_ctr, u_ax, v_ax, rx, ry, arm_segs, shape_fn=fn)
            if side < 0.0:
                ring = list(reversed(ring))
            arm_rings.append(ring)
        _bridge_rings(bm, arm_rings, cap_start=True, cap_end=True)

        # Articulated separate thumb pointing forward (-v_ax) and slightly inward (-u_ax).
        v_ax = Vector((0.0, 1.0, 0.0))
        v_ax = (v_ax - d_fo * v_ax.dot(d_fo)).normalized()
        u_ax = v_ax.cross(d_fo).normalized() * side
        thumb_base = wr_pos + d_fo * 0.030 - v_ax * 0.030 - u_ax * 0.006
        thumb_dir = (d_fo * 0.72 - v_ax * 0.65 - u_ax * 0.24).normalized()
        tv_ax = (v_ax - thumb_dir * v_ax.dot(thumb_dir)).normalized()
        tu_ax = tv_ax.cross(thumb_dir).normalized() * side
        thumb_rings = []
        for tdist, trx, try_ in ((0.000, 0.012, 0.013), (0.024, 0.011, 0.012), (0.050, 0.009, 0.010), (0.068, 0.006, 0.007)):
            tring = _add_loft_ring(bm, thumb_base + thumb_dir * tdist, tu_ax, tv_ax, trx, try_, 8)
            if side < 0.0:
                tring = list(reversed(tring))
            thumb_rings.append(tring)
        _bridge_rings(bm, thumb_rings, cap_start=True, cap_end=True)

    # --- Bare Knees & Lower Thighs (athletic quadriceps & patella contour) ---
    knee_segs = 18
    knee_profiles = [
        (0.625, 0.002, 0.074, 0.078, 0.004),  # tucked cleanly inside shorts hem
        (0.575, 0.000, 0.066, 0.070, 0.004),  # lower quad
        (0.532, -0.005, 0.060, 0.064, 0.005), # upper knee
        (0.500, -0.009, 0.057, 0.062, 0.006), # patella forward (-Y)
        (0.468, -0.004, 0.055, 0.059, 0.002), # lower knee taper
        (0.425, 0.003, 0.054, 0.057, 0.000),  # tucked inside sock cuff
    ]
    for side in (1.0, -1.0):
        x_ctr = LEG_X * side
        rings = []
        for z, y_off, rx, ry, patella in knee_profiles:
            def _knee_fn(th, cx, sy, _rx, _ry, _pat=patella):
                lx = cx * _rx
                ly = sy * _ry
                if sy < 0.0:
                    ly -= _pat * ((-sy) ** 3.0)
                return lx, ly
            rings.append(
                _add_loft_ring(bm, Vector((x_ctr, y_off, z)), u_world, v_world, rx, ry, knee_segs, shape_fn=_knee_fn)
            )
        _bridge_rings(bm, rings, cap_start=True, cap_end=True)

    return _finalize_mesh_object("Mesh_Body", bm)


def _build_hair() -> bpy.types.Object:
    """Build Mesh_Hair: stylized athletic cropped hair cap reaching Z = 1.800 m."""
    bm = bmesh.new()
    u_world = Vector((1.0, 0.0, 0.0))
    v_world = Vector((0.0, 1.0, 0.0))

    # Build a thick closed athletic hair shell sitting cleanly over the cranium.
    # Outer profile wraps lower at back/sides and rises with a swept crest at forehead.
    def _hair_ring(z_base: float, rx: float, ry: float, y_off: float, front_lift: float, back_drop: float, crest_lift: float, segs: int, texture_amp: float = 0.0):
        ring = []
        for i in range(segs):
            theta = (2.0 * math.pi * i) / segs
            cx = math.cos(theta)
            sy = math.sin(theta)
            lx = cx * rx
            ly = sy * ry
            # Front is sy < 0, back is sy > 0.
            z = z_base
            if sy < 0.0:
                f = -sy
                z += front_lift * f
                # Tapered athletic front hairline with subtle swept texture.
                ly -= 0.011 * crest_lift * (f ** 2)
                z += 0.009 * crest_lift * (f ** 2)
                # Subtle side temple tuck for natural hairline framing.
                if 0.35 < abs(cx) < 0.85:
                    z += 0.008 * f * abs(cx)
            else:
                b = sy
                z -= back_drop * b
                # Clean tapered nape.
                ly += 0.006 * b
            if texture_amp > 0.0:
                wave = math.sin(theta * 5.0 + 0.6) * texture_amp + math.cos(theta * 3.0) * texture_amp * 0.5
                lx += cx * wave
                ly += sy * wave
                z += abs(wave) * 0.45
            ring.append(bm.verts.new(Vector((lx, y_off + ly, z))))
        return ring

    segs = 24
    # Tapered athletic fade on sides/back with textured volume on crown.
    rings = [
        _hair_ring(1.652, 0.077, 0.094, 0.004, front_lift=0.056, back_drop=0.048, crest_lift=0.0, segs=segs, texture_amp=0.0),
        _hair_ring(1.657, 0.087, 0.106, 0.004, front_lift=0.054, back_drop=0.050, crest_lift=0.18, segs=segs, texture_amp=0.0012),
        _hair_ring(1.693, 0.090, 0.110, 0.005, front_lift=0.038, back_drop=0.030, crest_lift=0.72, segs=segs, texture_amp=0.0022),
        _hair_ring(1.732, 0.086, 0.105, 0.005, front_lift=0.020, back_drop=0.015, crest_lift=1.15, segs=segs, texture_amp=0.0028),
        _hair_ring(1.766, 0.071, 0.089, 0.001, front_lift=0.011, back_drop=0.007, crest_lift=1.08, segs=segs, texture_amp=0.0022),
        _hair_ring(1.787, 0.045, 0.058, -0.005, front_lift=0.004, back_drop=0.004, crest_lift=0.60, segs=segs, texture_amp=0.0010),
    ]
    _bridge_rings(bm, rings, cap_start=True, cap_end=False)

    # Top apex cap exactly at Z = 1.800 m (slight swept-forward peak).
    apex = bm.verts.new(Vector((0.0, -0.012, 1.800)))
    top_ring = rings[-1]
    for i in range(segs):
        ni = (i + 1) % segs
        bm.faces.new((top_ring[i], top_ring[ni], apex))

    return _finalize_mesh_object("Mesh_Hair", bm)


def _torso_shape(theta: float, cx: float, sy: float, rx: float, ry: float, chest_push: float, back_push: float, shoulder_square: float):
    lx = cx * rx
    ly = sy * ry
    if sy < 0.0:
        # Pectoral/chest athletic fullness facing -Y.
        ly -= chest_push * ((-sy) ** 1.4)
    else:
        # Upper back / lats subtle curve facing +Y.
        ly += back_push * (sy ** 1.5)
    # Slightly squarer shoulder profile along X.
    if shoulder_square > 0.0:
        lx *= 1.0 + shoulder_square * (abs(cx) ** 3) * 0.08
    return lx, ly


def _build_jersey() -> bpy.types.Object:
    """Build Mesh_Jersey: athletic short-sleeved shirt with collar rim and shoulder sleeves."""
    bm = bmesh.new()
    u_world = Vector((1.0, 0.0, 0.0))
    v_world = Vector((0.0, 1.0, 0.0))

    segs = 24
    # (z, y_off, rx, ry, chest_push, back_push, shoulder_square, front_dip)
    torso_profiles = [
        # Inner tucked hem return (prevents bottom gap when viewing from below).
        (0.996, 0.002, 0.142, 0.098, 0.002, 0.002, 0.0, 0.0),
        (0.985, 0.002, 0.160, 0.114, 0.004, 0.004, 0.0, 0.0),   # bottom hem lip cleanly over shorts
        (1.035, 0.003, 0.156, 0.110, 0.004, 0.005, 0.0, 0.0),   # lower waist overlap over shorts
        (1.105, 0.005, 0.150, 0.105, 0.006, 0.006, 0.0, 0.0),   # athletic tapered waist
        (1.185, 0.004, 0.164, 0.112, 0.010, 0.008, 0.1, 0.0),   # lower ribcage
        (1.265, 0.002, 0.182, 0.119, 0.016, 0.011, 0.25, 0.0),  # mid chest / lats
        (1.345, 0.003, 0.196, 0.119, 0.018, 0.012, 0.45, 0.0),  # upper chest
        (1.408, 0.005, 0.194, 0.108, 0.010, 0.009, 0.35, 0.0),  # rounded deltoid shoulder slope
        (1.454, 0.007, 0.128, 0.090, 0.002, 0.004, 0.1, 0.008), # trapezius slope
        (1.474, 0.008, 0.082, 0.080, 0.000, 0.002, 0.0, 0.016), # collar outer rim
        (1.482, 0.008, 0.072, 0.074, 0.000, 0.002, 0.0, 0.016), # collar top crest
        (1.460, 0.008, 0.064, 0.066, 0.000, 0.000, 0.0, 0.012), # collar inner tuck
    ]

    rings = []
    for z, y_off, rx, ry, cp, bp, sq, dip in torso_profiles:
        ring = []
        for i in range(segs):
            theta = (2.0 * math.pi * i) / segs
            cx = math.cos(theta)
            sy = math.sin(theta)
            lx, ly = _torso_shape(theta, cx, sy, rx, ry, cp, bp, sq)
            # Subtle natural cloth drapery ripple near lower waist/hem.
            if 0.99 < z < 1.16:
                ripple = 0.0022 * math.sin(theta * 6.0) * (1.0 - (z - 0.99) / 0.17)
                lx += cx * ripple
                ly += sy * ripple
            dz = -dip * ((-sy) ** 2) if sy < 0.0 else 0.0
            ring.append(bm.verts.new(Vector((lx, y_off + ly, z + dz))))
        rings.append(ring)
    _bridge_rings(bm, rings, cap_start=True, cap_end=False)

    # --- Short Athletic Sleeves (separate sub-shells tucked cleanly into torso shoulders) ---
    sleeve_segs = 16
    for side in (1.0, -1.0):
        sh_pos = Vector((SHOULDER_X * side, SHOULDER_Y, SHOULDER_Z))
        d_up = Vector((ARM_DIR_UPPER.x * side, ARM_DIR_UPPER.y, ARM_DIR_UPPER.z)).normalized()
        v_ax = Vector((0.0, 1.0, 0.0))
        v_ax = (v_ax - d_up * v_ax.dot(d_up)).normalized()
        u_ax = v_ax.cross(d_up).normalized() * side

        sleeve_stations = [
            # (dist_along_arm, rx, ry)
            (-0.055, 0.052, 0.056),  # deeply tucked inside rounded torso shoulder
            (-0.004, 0.062, 0.068),  # smooth flush deltoid transition (no boxy bump)
            (0.038, 0.064, 0.069),   # upper sleeve contour
            (0.098, 0.062, 0.066),   # mid upper sleeve
            (0.155, 0.060, 0.063),   # lower sleeve
            (0.190, 0.061, 0.064),   # subtle athletic cuff edge
            (0.180, 0.052, 0.054),   # inner cuff thickness tuck
        ]
        s_rings = []
        for dist, rx, ry in sleeve_stations:
            ctr = sh_pos + d_up * dist
            ring = _add_loft_ring(bm, ctr, u_ax, v_ax, rx, ry, sleeve_segs)
            if side < 0.0:
                ring = list(reversed(ring))
            s_rings.append(ring)
        _bridge_rings(bm, s_rings, cap_start=True, cap_end=False)

    return _finalize_mesh_object("Mesh_Jersey", bm)


def _build_shorts() -> bpy.types.Object:
    """Build Mesh_Shorts: pelvis waistband overlapping jersey + two wide athletic leg tubes."""
    bm = bmesh.new()
    u_world = Vector((1.0, 0.0, 0.0))
    v_world = Vector((0.0, 1.0, 0.0))

    # Pelvis / hip band (tucked slightly inside jersey hem so torso bending never shows gaps).
    pelvis_segs = 22
    pelvis_profiles = [
        # (z, y_off, rx, ry, glute_push)
        (1.038, 0.002, 0.132, 0.092, 0.002),  # inner waistband strictly inside jersey hem
        (0.990, 0.003, 0.146, 0.101, 0.005),  # hips upper (inside jersey hem 0.160/0.114)
        (0.938, 0.006, 0.172, 0.114, 0.014),  # hips / glutes fullness
        (0.880, 0.005, 0.182, 0.116, 0.013),  # broad outer hip blending into legs
        (0.835, 0.002, 0.176, 0.106, 0.006),  # crotch band
    ]
    p_rings = []
    for z, y_off, rx, ry, gp in pelvis_profiles:
        ring = []
        for i in range(pelvis_segs):
            theta = (2.0 * math.pi * i) / pelvis_segs
            cx = math.cos(theta)
            sy = math.sin(theta)
            lx = cx * rx
            ly = sy * ry
            if sy > 0.0:
                ly += gp * (sy ** 1.4)
            ring.append(bm.verts.new(Vector((lx, y_off + ly, z))))
        p_rings.append(ring)
    _bridge_rings(bm, p_rings, cap_start=True, cap_end=True)

    # Left and right shorts leg tubes overlapping the pelvis smoothly.
    leg_segs = 18
    for side in (1.0, -1.0):
        # Slightly narrower offset at crotch, widening cleanly into stance line at hem.
        leg_stations = [
            # (x_off, y_off, z, rx, ry)
            (0.086 * side, 0.004, 0.905, 0.084, 0.094),  # smoothly tucked inside pelvis
            (0.096 * side, 0.004, 0.830, 0.089, 0.098),  # upper thigh blend
            (0.105 * side, 0.002, 0.725, 0.089, 0.096),  # mid thigh
            (0.110 * side, 0.001, 0.625, 0.086, 0.091),  # lower thigh
            (0.110 * side, 0.000, 0.566, 0.085, 0.089),  # shorts hem lip
            (0.110 * side, 0.000, 0.576, 0.072, 0.076),  # inner hem cuff tuck
        ]
        l_rings = []
        for xc, yc, z, rx, ry in leg_stations:
            l_rings.append(
                _add_loft_ring(bm, Vector((xc, yc, z)), u_world, v_world, rx, ry, leg_segs)
            )
        _bridge_rings(bm, l_rings, cap_start=True, cap_end=False)

    return _finalize_mesh_object("Mesh_Shorts", bm)


def _build_socks() -> bpy.types.Object:
    """Build Mesh_Socks: knee-high ribbed cuff sleeves with sculpted calf bulge."""
    bm = bmesh.new()
    u_world = Vector((1.0, 0.0, 0.0))
    v_world = Vector((0.0, 1.0, 0.0))
    segs = 16

    # (z, y_off, rx, ry, calf_push)
    sock_profiles = [
        (0.440, 0.002, 0.052, 0.055, 0.000),  # inner cuff tuck into knee
        (0.456, 0.002, 0.062, 0.065, 0.000),  # cuff top edge
        (0.422, 0.003, 0.061, 0.064, 0.000),  # cuff bottom fold
        (0.415, 0.004, 0.056, 0.060, 0.002),  # upper shin
        (0.352, 0.010, 0.059, 0.068, 0.009),  # calf muscle peak (pushed +Y)
        (0.285, 0.008, 0.054, 0.063, 0.006),  # lower calf taper
        (0.205, 0.005, 0.044, 0.051, 0.002),  # lower shin
        (0.130, 0.003, 0.039, 0.045, 0.000),  # ankle deformation loop
        (0.088, 0.002, 0.038, 0.044, 0.000),  # ankle entry into boot collar
        (0.052, 0.000, 0.037, 0.042, 0.000),  # tucked cleanly inside boot
    ]

    for side in (1.0, -1.0):
        x_ctr = LEG_X * side
        rings = []
        for z, y_off, rx, ry, cp in sock_profiles:
            ring = []
            for i in range(segs):
                theta = (2.0 * math.pi * i) / segs
                cx = math.cos(theta)
                sy = math.sin(theta)
                lx = cx * rx
                ly = sy * ry
                if sy > 0.0:
                    ly += cp * (sy ** 1.6)
                # Subtle molded shin-guard profile along front shin (-Y).
                if sy < 0.0 and 0.16 < z < 0.38:
                    sg = math.sin(((z - 0.16) / 0.22) * math.pi)
                    ly -= 0.0055 * sg * ((-sy) ** 2.2)
                ring.append(bm.verts.new(Vector((x_ctr + lx, y_off + ly, z))))
            rings.append(ring)
        _bridge_rings(bm, rings, cap_start=True, cap_end=True)

    return _finalize_mesh_object("Mesh_Socks", bm)


def _build_boots() -> bpy.types.Object:
    """Build Mesh_Boots: sculpted athletic football boots with flat sole at Z = 0.000."""
    bm = bmesh.new()
    # Cross-section stations along Y from heel (+Y) to toe tip (-Y).
    # Each station builds an athletic D-shaped ring with flat bottom plate at z_bot.
    # (y, half_width, z_bot, z_top, heel_pinch)
    boot_stations = [
        (0.072, 0.026, 0.014, 0.052),   # rear rounded heel cap
        (0.056, 0.038, 0.000, 0.086),   # heel counter / Achilles tab
        (0.028, 0.042, 0.000, 0.080),   # rear ankle collar
        (0.000, 0.043, 0.000, 0.076),   # ankle midpoint
        (-0.034, 0.042, 0.000, 0.088),  # instep / tongue crest
        (-0.072, 0.046, 0.000, 0.074),  # mid-arch
        (-0.116, 0.052, 0.000, 0.058),  # forefoot ball (widest)
        (-0.160, 0.049, 0.000, 0.046),  # toe box mid
        (-0.190, 0.036, 0.003, 0.036),  # toe bevel start (slight athletic rocker)
        (-0.205, 0.020, 0.010, 0.026),  # toe tip
    ]

    # Ring vertex layout (14 verts around cross-section in X-Z plane):
    # Flat bottom plate with sharp sole rim so boot orientation reads cleanly from side.
    def _boot_ring(x_ctr: float, y: float, hw: float, z_bot: float, z_top: float) -> List[bmesh.types.BMVert]:
        sole_h = min(z_bot + 0.015, z_top - 0.008)
        mid_h = z_bot + (z_top - z_bot) * 0.56
        # Sculpt subtle instep lace ridge for mid/forefoot stations.
        lace_ridge = 0.004 if -0.13 < y < -0.02 else 0.0
        # Ordered CCW looking from +Y toward -Y.
        pts = [
            (0.00, z_bot),
            (hw * 0.62, z_bot),
            (hw * 0.94, z_bot + 0.002 if z_bot == 0.0 else z_bot),
            (hw * 1.02, sole_h),
            (hw * 0.95, mid_h),
            (hw * 0.72, z_top * 0.84 + z_bot * 0.16),
            (hw * 0.33, z_top),
            (0.00, z_top + 0.002 + lace_ridge),
            (-hw * 0.33, z_top),
            (-hw * 0.72, z_top * 0.84 + z_bot * 0.16),
            (-hw * 0.95, mid_h),
            (-hw * 1.02, sole_h),
            (-hw * 0.94, z_bot + 0.002 if z_bot == 0.0 else z_bot),
            (-hw * 0.62, z_bot),
        ]
        return [bm.verts.new(Vector((x_ctr + px, y, pz))) for px, pz in pts]

    for side in (1.0, -1.0):
        x_ctr = LEG_X * side
        rings = [_boot_ring(x_ctr, y, hw, zb, zt) for (y, hw, zb, zt) in boot_stations]
        _bridge_rings(bm, rings, cap_start=True, cap_end=True)

    return _finalize_mesh_object("Mesh_Boots", bm)


def _triangle_count(obj: bpy.types.Object) -> int:
    obj.data.calc_loop_triangles()
    return len(obj.data.loop_triangles)


def _mesh_bounds(objs: Sequence[bpy.types.Object]) -> Tuple[Vector, Vector]:
    mins = Vector((float("inf"), float("inf"), float("inf")))
    maxs = Vector((float("-inf"), float("-inf"), float("-inf")))
    for obj in objs:
        for v in obj.data.vertices:
            w = obj.matrix_world @ v.co
            mins.x = min(mins.x, w.x)
            mins.y = min(mins.y, w.y)
            mins.z = min(mins.z, w.z)
            maxs.x = max(maxs.x, w.x)
            maxs.y = max(maxs.y, w.y)
            maxs.z = max(maxs.z, w.z)
    return mins, maxs


def _audit_symmetry(objs: Sequence[bpy.types.Object]) -> float:
    """Measure X-axis symmetry tolerance by checking abs(min_x + max_x)."""
    mins, maxs = _mesh_bounds(objs)
    return abs(mins.x + maxs.x)


def main() -> None:
    reset_scene()

    objs = [
        _build_body(),
        _build_hair(),
        _build_jersey(),
        _build_shorts(),
        _build_socks(),
        _build_boots(),
    ]

    apply_object_transforms(objs, location=False, rotation=True, scale=True)

    # Save .blend source with zero armatures/cameras/lights/animations.
    BLEND_OUT.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(BLEND_OUT))

    # Export modular mesh bundle via shared export helper (export_yup=True, export_animations=False).
    exported = export_objects_to_glb(objs, GLB_OUT, export_apply=True)

    # Automated verification audit.
    names = [o.name for o in bpy.data.objects]
    armatures = [o.name for o in bpy.data.objects if o.type == "ARMATURE"]
    total_tris = 0
    print("=== Step 002 Player Modular Mesh Audit ===")
    print(f"Objects ({len(names)}): {names}")
    for o in objs:
        tris = _triangle_count(o)
        total_tris += tris
        omins, omaxs = _mesh_bounds([o])
        print(
            f"  - {o.name}: {tris} tris, "
            f"scale={tuple(round(s, 4) for s in o.scale)}, "
            f"z=[{omins.z:.4f}, {omaxs.z:.4f}]"
        )
    mins, maxs = _mesh_bounds(objs)
    height = maxs.z - mins.z
    sym_err = _audit_symmetry(objs)
    print(f"Combined tris: {total_tris}")
    print(
        f"Combined bbox: x=[{mins.x:.4f}, {maxs.x:.4f}], "
        f"y=[{mins.y:.4f}, {maxs.y:.4f}], z=[{mins.z:.4f}, {maxs.z:.4f}]"
    )
    print(f"Height: {height:.4f} m | Symmetry |min_x+max_x|: {sym_err:.5f} m")
    print(f"Armatures: {len(armatures)} | Actions: {len(bpy.data.actions)}")
    print(f"Saved blend: {BLEND_OUT} ({BLEND_OUT.stat().st_size} bytes)")
    print(f"Exported glb: {exported} ({exported.stat().st_size} bytes)")

    assert sorted(names) == sorted(EXPECTED_MESH_NAMES), f"Unexpected objects: {names}"
    assert len(armatures) == 0, "Armature must not exist in Phase V1!"
    assert len(bpy.data.actions) == 0, "Actions must not exist in Phase V1!"
    assert abs(mins.z) <= 0.002, f"Boot soles not at Z=0: {mins.z}"
    assert abs(maxs.z - 1.80) <= 0.01, f"Top height not 1.80m: {maxs.z}"
    assert sym_err <= 0.002, f"Bilateral symmetry error too large: {sym_err}"
    assert 2500 <= total_tris <= 8000, f"Triangle count outside [2500, 8000]: {total_tris}"
    for o in objs:
        assert len(o.vertex_groups) == 0, f"Unexpected vertex groups on {o.name}"
        assert tuple(round(s, 4) for s in o.scale) == (1.0, 1.0, 1.0), f"Unapplied scale on {o.name}"
        assert o.data.shape_keys is None, f"Unexpected shape keys on {o.name}"
    print("ALL STEP 002 ASSERTIONS PASSED.")


if __name__ == "__main__":
    main()
