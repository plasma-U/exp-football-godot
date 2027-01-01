"""Generate stylized athletic 1.88 m modular goalkeeper base meshes (Stage 1, GK-1).

Creates:
    assets_src/blender/goalkeeper_modular.blend

Strict modularity:
    Seven separate mesh objects (NEVER joined/fused), all with origin (0, 0, 0),
    rotation (0, 0, 0), scale (1, 1, 1), and zero Armatures/bones/weights/animations:
      - Mesh_Body    (head, neck, exposed knees; arms inside long sleeves, hands inside gloves)
      - Mesh_Hair    (stylized athletic keeper hair cap reaching Z = 1.880 m)
      - Mesh_Jersey  (long-sleeved shirt to wrists, ~1.08x broader shoulders, padded forearm/elbow)
      - Mesh_Shorts  (slightly longer athletic keeper shorts)
      - Mesh_Socks   (knee-high keeper socks)
      - Mesh_Boots   (high-contrast keeper boots, flat soles at Z = 0.000)
      - Mesh_Gloves  (thick, bold, padded goalkeeper gloves with wrist straps and thumbs)

Coordinate convention (Blender Z-up -> Godot Y-up via export_yup=True):
    +Z = up (boot soles flush at Z = 0.000, top of Mesh_Hair at Z = 1.880)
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
from mathutils import Vector

SCRIPT_DIR = Path(__file__).resolve().parent
if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))

from export_glb import apply_object_transforms, reset_scene

BLEND_OUT = SCRIPT_DIR / "goalkeeper_modular.blend"

EXPECTED_MESH_NAMES = [
    "Mesh_Body",
    "Mesh_Hair",
    "Mesh_Jersey",
    "Mesh_Shorts",
    "Mesh_Socks",
    "Mesh_Boots",
    "Mesh_Gloves",
]

# Shared goalkeeper proportion constants (meters, Blender Z-up, front = -Y).
TARGET_HEIGHT = 1.880
H_SCALE = TARGET_HEIGHT / 1.800          # ~1.044444x height vs outfield player
SHOULDER_W_SCALE = 1.080                 # ~1.08x broader shoulders
ARM_L_SCALE = 1.060                      # slightly longer keeper reach
STANCE_W_SCALE = 1.040                   # slightly wider athletic stance

LEG_X = 0.110 * STANCE_W_SCALE
HIP_X = 0.098 * STANCE_W_SCALE
SHOULDER_X = 0.172 * SHOULDER_W_SCALE
SHOULDER_Y = 0.005 * H_SCALE
SHOULDER_Z = 1.372 * H_SCALE

# Arm A-pose vectors (left side +X; right mirrors X).
ARM_DIR_UPPER = Vector((0.50, -0.02, -0.8658)).normalized()
UPPER_ARM_LEN = 0.290 * ARM_L_SCALE
ELBOW_POS_L = Vector((SHOULDER_X, SHOULDER_Y, SHOULDER_Z)) + ARM_DIR_UPPER * UPPER_ARM_LEN

ARM_DIR_FORE = Vector((0.46, -0.14, -0.8768)).normalized()
FORE_ARM_LEN = 0.260 * ARM_L_SCALE
WRIST_POS_L = ELBOW_POS_L + ARM_DIR_FORE * FORE_ARM_LEN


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
        jaw_taper = max(0.0, 1.0 - z_norm * 1.55)
        lx *= 1.0 - 0.16 * front * jaw_taper
        cheek_band = math.exp(-((z_norm - 0.36) / 0.14) ** 2)
        side_cheek = max(0.0, abs(cx) - 0.28) * front
        lx *= 1.0 + 0.065 * cheek_band * side_cheek
        temple_band = math.exp(-((z_norm - 0.66) / 0.14) ** 2)
        lx *= 1.0 - 0.035 * temple_band * (abs(cx) ** 1.6) * front
        chin_band = math.exp(-((z_norm - 0.14) / 0.10) ** 2)
        ly -= 0.014 * chin_band * (front ** 2.2)
        lip_band = math.exp(-((z_norm - 0.25) / 0.045) ** 2)
        ly -= 0.006 * lip_band * (front ** 4.0)
        brow_band = math.exp(-((z_norm - 0.61) / 0.075) ** 2)
        ly -= 0.011 * brow_band * (front ** 2.4)
        eye_z = math.exp(-((z_norm - 0.51) / 0.075) ** 2)
        eye_x = math.exp(-((abs(cx) - 0.34) / 0.18) ** 2)
        ly += 0.0095 * eye_z * eye_x * (front ** 1.6)
        nose_band = math.exp(-((z_norm - 0.42) / 0.105) ** 2)
        nose_tip = math.exp(-((z_norm - 0.355) / 0.048) ** 2)
        ly -= (0.017 * nose_band + 0.008 * nose_tip) * (front ** 9.0) * (0.4 + 0.6 * center_mask)
        if z_norm > 0.72:
            ly += 0.006 * ((z_norm - 0.72) / 0.28) * front
    else:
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
    layers = [
        (0.000, 0.002 * scale, 0.016 * scale, 0.029 * scale),
        (0.008 * side * scale, 0.004 * scale, 0.014 * scale, 0.027 * scale),
        (0.013 * side * scale, 0.007 * scale, 0.011 * scale, 0.022 * scale),
        (0.010 * side * scale, 0.006 * scale, 0.007 * scale, 0.016 * scale),
    ]
    segs = 8
    rings = []
    for dx, dy, ry, rz in layers:
        ring = []
        for i in range(segs):
            th = (2.0 * math.pi * i) / segs
            cy = math.cos(th)
            sz = math.sin(th)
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
    """Build Mesh_Body: sculpted head + ears, neck, and exposed knees."""
    bm = bmesh.new()
    u_world = Vector((1.0, 0.0, 0.0))
    v_world = Vector((0.0, 1.0, 0.0))

    # --- Head + Neck ---
    head_neck_profiles = [
        (1.440, 0.010, 0.074, 0.072, -1.0),
        (1.472, 0.008, 0.062, 0.063, -1.0),
        (1.512, 0.002, 0.059, 0.060, -1.0),
        (1.546, -0.004, 0.060, 0.064, -1.0),
        (1.564, -0.012, 0.063, 0.074, 0.03),
        (1.584, -0.014, 0.072, 0.089, 0.14),
        (1.608, -0.011, 0.078, 0.096, 0.25),
        (1.630, -0.007, 0.082, 0.100, 0.37),
        (1.650, -0.004, 0.084, 0.102, 0.49),
        (1.672, -0.001, 0.085, 0.104, 0.61),
        (1.698, 0.003, 0.085, 0.104, 0.72),
        (1.732, 0.006, 0.078, 0.096, 0.84),
        (1.758, 0.006, 0.056, 0.070, 0.93),
        (1.772, 0.005, 0.024, 0.030, 0.98),
    ]
    head_rings = []
    segs_head = 26
    for z, y_off, rx, ry, zn in head_neck_profiles:
        fn = None
        if zn >= 0.0:
            fn = lambda th, cx, sy, _rx, _ry, _zn=zn: _head_shape(th, cx, sy, _rx, _ry, _zn)
        head_rings.append(
            _add_loft_ring(
                bm,
                Vector((0.0, y_off * H_SCALE, z * H_SCALE)),
                u_world,
                v_world,
                rx,
                ry,
                segs_head,
                shape_fn=fn,
            )
        )
    _bridge_rings(bm, head_rings, cap_start=True, cap_end=True)

    for side in (1.0, -1.0):
        _add_sculpted_ear(bm, side, x_attach=0.078 * side, y_center=0.009 * H_SCALE, z_center=1.648 * H_SCALE, scale=1.02)

    # --- Exposed Knees & Lower Thighs (bridging slightly longer shorts hem and sock cuff) ---
    knee_segs = 16
    knee_profiles = [
        (0.605, 0.002, 0.074, 0.078),  # tucked cleanly inside shorts hem
        (0.560, 0.000, 0.066, 0.070),  # just below keeper shorts hem
        (0.526, -0.004, 0.061, 0.065), # knee upper loop
        (0.500, -0.008, 0.059, 0.063), # knee center (patella forward -Y)
        (0.468, -0.003, 0.057, 0.061), # knee lower loop
        (0.425, 0.003, 0.056, 0.059),  # tucked inside sock cuff
    ]
    for side in (1.0, -1.0):
        x_ctr = LEG_X * side
        rings = []
        for z, y_off, rx, ry in knee_profiles:
            rings.append(
                _add_loft_ring(
                    bm,
                    Vector((x_ctr, y_off * H_SCALE, z * H_SCALE)),
                    u_world,
                    v_world,
                    rx,
                    ry,
                    knee_segs,
                )
            )
        _bridge_rings(bm, rings, cap_start=True, cap_end=True)

    return _finalize_mesh_object("Mesh_Body", bm)


def _build_hair() -> bpy.types.Object:
    """Build Mesh_Hair: stylized athletic cropped keeper hair cap reaching Z = 1.880 m."""
    bm = bmesh.new()

    def _hair_ring(
        z_base: float,
        rx: float,
        ry: float,
        y_off: float,
        front_lift: float,
        back_drop: float,
        crest_lift: float,
        segs: int,
    ):
        ring = []
        for i in range(segs):
            theta = (2.0 * math.pi * i) / segs
            cx = math.cos(theta)
            sy = math.sin(theta)
            lx = cx * rx
            ly = sy * ry
            z = z_base
            if sy < 0.0:
                f = -sy
                z += front_lift * f
                ly -= 0.012 * crest_lift * (f ** 2)
                z += 0.010 * crest_lift * (f ** 2)
            else:
                b = sy
                z -= back_drop * b
                ly += 0.008 * b
            ring.append(bm.verts.new(Vector((lx, y_off + ly, z * H_SCALE))))
        return ring

    segs = 20
    rings = [
        _hair_ring(1.652, 0.079, 0.096, 0.004, front_lift=0.058, back_drop=0.048, crest_lift=0.0, segs=segs),
        _hair_ring(1.656, 0.090, 0.109, 0.004, front_lift=0.056, back_drop=0.052, crest_lift=0.2, segs=segs),
        _hair_ring(1.692, 0.093, 0.113, 0.005, front_lift=0.040, back_drop=0.032, crest_lift=0.8, segs=segs),
        _hair_ring(1.732, 0.088, 0.108, 0.005, front_lift=0.022, back_drop=0.016, crest_lift=1.2, segs=segs),
        _hair_ring(1.766, 0.072, 0.091, 0.001, front_lift=0.012, back_drop=0.008, crest_lift=1.1, segs=segs),
        _hair_ring(1.787, 0.046, 0.060, -0.005, front_lift=0.004, back_drop=0.004, crest_lift=0.6, segs=segs),
    ]
    _bridge_rings(bm, rings, cap_start=True, cap_end=False)

    # Exact crown peak at Z = 1.880 m.
    apex = bm.verts.new(Vector((0.0, -0.012, TARGET_HEIGHT)))
    top_ring = rings[-1]
    for i in range(segs):
        ni = (i + 1) % segs
        bm.faces.new((top_ring[i], top_ring[ni], apex))

    return _finalize_mesh_object("Mesh_Hair", bm)


def _torso_shape(
    theta: float,
    cx: float,
    sy: float,
    rx: float,
    ry: float,
    chest_push: float,
    back_push: float,
    shoulder_square: float,
):
    lx = cx * rx
    ly = sy * ry
    if sy < 0.0:
        ly -= chest_push * ((-sy) ** 1.4)
    else:
        ly += back_push * (sy ** 1.5)
    if shoulder_square > 0.0:
        lx *= 1.0 + shoulder_square * (abs(cx) ** 3) * 0.10
    return lx, ly


def _build_jersey() -> bpy.types.Object:
    """Build Mesh_Jersey: long-sleeved goalkeeper shirt with broader shoulders & padded elbows/forearms."""
    bm = bmesh.new()

    segs = 24
    # (z, y_off, rx, ry, chest_push, back_push, shoulder_square, front_dip)
    torso_profiles = [
        (0.996, 0.002, 0.148, 0.103, 0.002, 0.002, 0.0, 0.0),
        (0.985, 0.002, 0.167, 0.119, 0.005, 0.005, 0.0, 0.0),
        (1.035, 0.003, 0.163, 0.115, 0.005, 0.006, 0.0, 0.0),
        (1.105, 0.005, 0.158, 0.110, 0.007, 0.007, 0.0, 0.0),
        (1.185, 0.004, 0.174, 0.117, 0.011, 0.009, 0.15, 0.0),
        (1.265, 0.002, 0.194, 0.125, 0.017, 0.012, 0.30, 0.0),
        (1.345, 0.003, 0.212, 0.125, 0.019, 0.013, 0.55, 0.0),
        (1.408, 0.005, 0.209, 0.114, 0.011, 0.010, 0.42, 0.0),
        (1.454, 0.007, 0.136, 0.094, 0.002, 0.004, 0.12, 0.008),
        (1.474, 0.008, 0.086, 0.083, 0.000, 0.002, 0.0, 0.016),
        (1.482, 0.008, 0.075, 0.077, 0.000, 0.002, 0.0, 0.016),
        (1.460, 0.008, 0.067, 0.069, 0.000, 0.000, 0.0, 0.012),
    ]

    rings = []
    for z, y_off, rx, ry, cp, bp, sq, dip in torso_profiles:
        ring = []
        for i in range(segs):
            theta = (2.0 * math.pi * i) / segs
            cx = math.cos(theta)
            sy = math.sin(theta)
            lx, ly = _torso_shape(theta, cx, sy, rx, ry, cp, bp, sq)
            dz = -dip * ((-sy) ** 2) if sy < 0.0 else 0.0
            ring.append(bm.verts.new(Vector((lx, y_off * H_SCALE + ly, (z + dz) * H_SCALE))))
        rings.append(ring)
    _bridge_rings(bm, rings, cap_start=True, cap_end=False)

    # --- Long Sleeves extending all the way to the wrists with subtle padded elbow/forearm ---
    sleeve_segs = 16
    for side in (1.0, -1.0):
        sh_pos = Vector((SHOULDER_X * side, SHOULDER_Y, SHOULDER_Z))
        d_up = Vector((ARM_DIR_UPPER.x * side, ARM_DIR_UPPER.y, ARM_DIR_UPPER.z)).normalized()
        el_pos = Vector((ELBOW_POS_L.x * side, ELBOW_POS_L.y, ELBOW_POS_L.z))
        d_fo = Vector((ARM_DIR_FORE.x * side, ARM_DIR_FORE.y, ARM_DIR_FORE.z)).normalized()
        wr_pos = Vector((WRIST_POS_L.x * side, WRIST_POS_L.y, WRIST_POS_L.z))

        stations = [
            # (center, tangent, rx, ry, pad_boost)
            (sh_pos - d_up * 0.045, d_up, 0.060, 0.064, 0.0),          # tucked inside torso shoulder
            (sh_pos, d_up, 0.076, 0.082, 0.0),                         # rounded broader deltoid cap
            (sh_pos + d_up * 0.065, d_up, 0.073, 0.077, 0.0),          # upper bicep
            (sh_pos + d_up * 0.145, d_up, 0.068, 0.071, 0.0),          # mid upper arm
            (el_pos - d_up * 0.050, d_up, 0.061, 0.064, 0.003),        # elbow pad approach
            (el_pos, (d_up + d_fo).normalized(), 0.063, 0.068, 0.008), # padded elbow peak
            (el_pos + d_fo * 0.050, d_fo, 0.062, 0.066, 0.007),        # upper forearm pad
            (el_pos + d_fo * 0.118, d_fo, 0.059, 0.063, 0.006),        # forearm padded silhouette
            (el_pos + d_fo * 0.195, d_fo, 0.050, 0.054, 0.002),        # lower forearm taper
            (wr_pos - d_fo * 0.012, d_fo, 0.044, 0.048, 0.0),          # wrist cuff entry
            (wr_pos + d_fo * 0.018, d_fo, 0.041, 0.045, 0.0),          # tucked neatly inside glove strap
        ]
        s_rings = []
        for ctr, tang, rx, ry, pad in stations:
            v_ax = Vector((0.0, 1.0, 0.0))
            v_ax = (v_ax - tang * v_ax.dot(tang)).normalized()
            u_ax = v_ax.cross(tang).normalized() * side

            def _pad_fn(th, cx, sy, _rx, _ry, _pad=pad):
                lx = cx * _rx
                ly = sy * _ry
                # Subtle outer/back (+Y) athletic elbow & forearm pad swell.
                if _pad > 0.0 and sy > 0.0:
                    ly += _pad * (sy ** 1.3)
                if _pad > 0.0 and cx > 0.0:
                    lx += _pad * 0.55 * (cx ** 1.4)
                return lx, ly

            ring = _add_loft_ring(bm, ctr, u_ax, v_ax, rx, ry, sleeve_segs, shape_fn=_pad_fn)
            if side < 0.0:
                ring = list(reversed(ring))
            s_rings.append(ring)
        _bridge_rings(bm, s_rings, cap_start=True, cap_end=True)

    return _finalize_mesh_object("Mesh_Jersey", bm)


def _build_shorts() -> bpy.types.Object:
    """Build Mesh_Shorts: slightly longer athletic keeper shorts."""
    bm = bmesh.new()
    u_world = Vector((1.0, 0.0, 0.0))
    v_world = Vector((0.0, 1.0, 0.0))

    pelvis_segs = 22
    pelvis_profiles = [
        (1.038, 0.002, 0.138, 0.097, 0.002),
        (0.990, 0.003, 0.153, 0.106, 0.006),
        (0.938, 0.006, 0.180, 0.119, 0.015),
        (0.880, 0.005, 0.190, 0.121, 0.014),
        (0.835, 0.002, 0.184, 0.111, 0.007),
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
            ring.append(bm.verts.new(Vector((lx, y_off * H_SCALE + ly, z * H_SCALE))))
        p_rings.append(ring)
    _bridge_rings(bm, p_rings, cap_start=True, cap_end=True)

    leg_segs = 18
    for side in (1.0, -1.0):
        # Slightly longer keeper shorts reaching lower thigh (hem at 0.542 * H_SCALE).
        leg_stations = [
            (0.086 * STANCE_W_SCALE * side, 0.004, 0.905, 0.088, 0.098),
            (0.096 * STANCE_W_SCALE * side, 0.004, 0.825, 0.093, 0.102),
            (0.105 * STANCE_W_SCALE * side, 0.002, 0.715, 0.093, 0.100),
            (0.110 * STANCE_W_SCALE * side, 0.001, 0.610, 0.090, 0.095),
            (0.110 * STANCE_W_SCALE * side, 0.000, 0.542, 0.089, 0.093),
            (0.110 * STANCE_W_SCALE * side, 0.000, 0.554, 0.075, 0.079),
        ]
        l_rings = []
        for xc, yc, z, rx, ry in leg_stations:
            l_rings.append(
                _add_loft_ring(
                    bm,
                    Vector((xc, yc * H_SCALE, z * H_SCALE)),
                    u_world,
                    v_world,
                    rx,
                    ry,
                    leg_segs,
                )
            )
        _bridge_rings(bm, l_rings, cap_start=True, cap_end=False)

    return _finalize_mesh_object("Mesh_Shorts", bm)


def _build_socks() -> bpy.types.Object:
    """Build Mesh_Socks: knee-high keeper socks with ribbed cuff and sculpted calf."""
    bm = bmesh.new()
    segs = 16

    sock_profiles = [
        (0.440, 0.002, 0.054, 0.057, 0.000),
        (0.456, 0.002, 0.064, 0.067, 0.000),
        (0.422, 0.003, 0.063, 0.066, 0.000),
        (0.415, 0.004, 0.058, 0.062, 0.002),
        (0.352, 0.010, 0.061, 0.070, 0.009),
        (0.285, 0.008, 0.056, 0.065, 0.006),
        (0.205, 0.005, 0.046, 0.053, 0.002),
        (0.130, 0.003, 0.041, 0.047, 0.000),
        (0.088, 0.002, 0.040, 0.046, 0.000),
        (0.052, 0.000, 0.039, 0.044, 0.000),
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
                if sy < 0.0 and 0.16 < z < 0.38:
                    sg = math.sin(((z - 0.16) / 0.22) * math.pi)
                    ly -= 0.0055 * sg * ((-sy) ** 2.2)
                ring.append(bm.verts.new(Vector((x_ctr + lx, y_off * H_SCALE + ly, z * H_SCALE))))
            rings.append(ring)
        _bridge_rings(bm, rings, cap_start=True, cap_end=True)

    return _finalize_mesh_object("Mesh_Socks", bm)


def _build_boots() -> bpy.types.Object:
    """Build Mesh_Boots: sculpted keeper boots with flat sole strictly flush at Z = 0.000."""
    bm = bmesh.new()
    # Slightly longer/wider proportion for a 1.88 m goalkeeper.
    boot_stations = [
        (0.075, 0.028, 0.015, 0.054),
        (0.058, 0.040, 0.000, 0.090),
        (0.029, 0.044, 0.000, 0.084),
        (0.000, 0.045, 0.000, 0.080),
        (-0.036, 0.044, 0.000, 0.092),
        (-0.075, 0.048, 0.000, 0.077),
        (-0.121, 0.054, 0.000, 0.061),
        (-0.167, 0.051, 0.000, 0.048),
        (-0.198, 0.038, 0.003, 0.038),
        (-0.214, 0.021, 0.010, 0.027),
    ]

    def _boot_ring(x_ctr: float, y: float, hw: float, z_bot: float, z_top: float) -> List[bmesh.types.BMVert]:
        sole_h = min(z_bot + 0.016, z_top - 0.008)
        mid_h = z_bot + (z_top - z_bot) * 0.56
        lace_ridge = 0.004 if -0.14 < y < -0.02 else 0.0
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


def _build_gloves() -> bpy.types.Object:
    """Build Mesh_Gloves: bold, thick padded goalkeeper gloves with wrist straps and thumbs."""
    bm = bmesh.new()
    segs = 16

    for side in (1.0, -1.0):
        d_fo = Vector((ARM_DIR_FORE.x * side, ARM_DIR_FORE.y, ARM_DIR_FORE.z)).normalized()
        wr_pos = Vector((WRIST_POS_L.x * side, WRIST_POS_L.y, WRIST_POS_L.z))

        v_ax = Vector((0.0, 1.0, 0.0))
        v_ax = (v_ax - d_fo * v_ax.dot(d_fo)).normalized()
        u_ax = v_ax.cross(d_fo).normalized() * side

        # Thick wrist strap collar overlapping sleeve cuff + oversized padded glove body.
        # (offset_from_wrist, rx_thickness, ry_width, backhand_pad, palm_pad)
        glove_stations = [
            (-0.048, 0.044, 0.048, 0.000, 0.000),  # inner strap overlap over sleeve
            (-0.044, 0.056, 0.060, 0.002, 0.002),  # chunky wrist strap back lip
            (-0.008, 0.056, 0.061, 0.003, 0.003),  # wrist strap front lip
            (0.004, 0.048, 0.056, 0.004, 0.002),   # flex notch into palm
            (0.036, 0.046, 0.068, 0.010, 0.006),   # heel of thick padded palm
            (0.082, 0.044, 0.075, 0.013, 0.008),   # wide padded palm / knuckles
            (0.130, 0.038, 0.070, 0.010, 0.006),   # thick foam finger block
            (0.168, 0.030, 0.056, 0.006, 0.003),   # rounded finger pad front
            (0.184, 0.019, 0.036, 0.002, 0.001),   # bold fingertip bumper
        ]
        rings = []
        for dist, rx, ry, back_pad, palm_pad in glove_stations:
            ctr = wr_pos + d_fo * dist

            def _glove_fn(th, cx, sy, _rx, _ry, _bp=back_pad, _pp=palm_pad):
                lx = cx * _rx
                ly = sy * _ry
                # Flatten inner palm (-u) slightly less than flat human hand; puff outer backhand (+u) foam.
                if cx > 0.0:
                    lx += _bp * (cx ** 1.15)
                else:
                    lx -= _pp * ((-cx) ** 1.2)
                return lx, ly

            ring = _add_loft_ring(bm, ctr, u_ax, v_ax, rx, ry, segs, shape_fn=_glove_fn)
            if side < 0.0:
                ring = list(reversed(ring))
            rings.append(ring)
        _bridge_rings(bm, rings, cap_start=True, cap_end=True)

        # Bold separate padded thumb lobe projecting forward (-v_ax) and slightly outward (+u_ax).
        thumb_base = wr_pos + d_fo * 0.036 - v_ax * 0.050 - u_ax * 0.006
        thumb_dir = (d_fo * 0.72 - v_ax * 0.66 - u_ax * 0.16).normalized()
        tv_ax = (v_ax - thumb_dir * v_ax.dot(thumb_dir)).normalized()
        tu_ax = tv_ax.cross(thumb_dir).normalized() * side
        thumb_segs = 12
        thumb_stations = [
            (0.000, 0.025, 0.027),
            (0.026, 0.027, 0.028),
            (0.060, 0.024, 0.025),
            (0.088, 0.017, 0.018),
        ]
        t_rings = []
        for tdist, trx, try_ in thumb_stations:
            t_ctr = thumb_base + thumb_dir * tdist
            tring = _add_loft_ring(bm, t_ctr, tu_ax, tv_ax, trx, try_, thumb_segs)
            if side < 0.0:
                tring = list(reversed(tring))
            t_rings.append(tring)
        _bridge_rings(bm, t_rings, cap_start=True, cap_end=True)

    return _finalize_mesh_object("Mesh_Gloves", bm)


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


def main() -> None:
    reset_scene()

    objs = [
        _build_body(),
        _build_hair(),
        _build_jersey(),
        _build_shorts(),
        _build_socks(),
        _build_boots(),
        _build_gloves(),
    ]

    apply_object_transforms(objs, location=False, rotation=True, scale=True)

    BLEND_OUT.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(BLEND_OUT))

    names = [o.name for o in bpy.data.objects]
    armatures = [o.name for o in bpy.data.objects if o.type == "ARMATURE"]
    total_tris = 0
    print("=== Stage 1 GK-1 Goalkeeper Modular Mesh Audit ===")
    print(f"Objects ({len(names)}): {names}")
    for o in objs:
        tris = _triangle_count(o)
        total_tris += tris
        omins, omaxs = _mesh_bounds([o])
        print(
            f"  - {o.name:<12}: {tris:>4} tris, "
            f"scale={tuple(round(s, 4) for s in o.scale)}, "
            f"z=[{omins.z:.4f}, {omaxs.z:.4f}]"
        )
    mins, maxs = _mesh_bounds(objs)
    height = maxs.z - mins.z
    sym_err = abs(mins.x + maxs.x)
    print(f"Combined tris: {total_tris}")
    print(
        f"Combined bbox: x=[{mins.x:.4f}, {maxs.x:.4f}], "
        f"y=[{mins.y:.4f}, {maxs.y:.4f}], z=[{mins.z:.4f}, {maxs.z:.4f}]"
    )
    print(f"Height: {height:.4f} m | Symmetry |min_x+max_x|: {sym_err:.6f} m")
    print(f"Armatures: {len(armatures)} | Actions: {len(bpy.data.actions)}")
    print(f"Saved blend: {BLEND_OUT} ({BLEND_OUT.stat().st_size} bytes)")

    assert sorted(names) == sorted(EXPECTED_MESH_NAMES), f"Unexpected objects: {names}"
    assert len(armatures) == 0, "Armature must not exist in mesh-build step!"
    assert len(bpy.data.actions) == 0, "Actions must not exist in mesh-build step!"
    assert abs(mins.z) <= 0.002, f"Boot soles not at Z=0: {mins.z}"
    assert abs(maxs.z - TARGET_HEIGHT) <= 0.005, f"Top height not {TARGET_HEIGHT}m: {maxs.z}"
    assert sym_err <= 0.002, f"Bilateral symmetry error too large: {sym_err}"
    for o in objs:
        assert len(o.vertex_groups) == 0, f"Unexpected vertex groups on {o.name}"
        assert tuple(round(s, 4) for s in o.scale) == (1.0, 1.0, 1.0), f"Unapplied scale on {o.name}"
        assert o.data.shape_keys is None, f"Unexpected shape keys on {o.name}"
    print("ALL GK-1 MESH ASSERTIONS PASSED.")


if __name__ == "__main__":
    main()
