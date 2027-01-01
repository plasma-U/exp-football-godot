extends RefCounted
class_name KitMaterialBuilder

## Cached procedural PBR material & anatomical UV texture builder for modular characters.
## Always returns StandardMaterial3D with exact requested albedo_color preserved.
## Textures align 1:1 with the deterministic anatomical UV layout exported by
## assets_src/blender/apply_player_uv_materials.py and apply_goalkeeper_uv_materials.py.

const TEX_HIGH: int = 512
const TEX_MID: int = 256

static var _initialized: bool = false
static var _jersey_albedo: ImageTexture = null
static var _jersey_normal: ImageTexture = null
static var _jersey_rough: ImageTexture = null
static var _shorts_albedo: ImageTexture = null
static var _shorts_normal: ImageTexture = null
static var _socks_albedo: ImageTexture = null
static var _socks_normal: ImageTexture = null
static var _boots_albedo: ImageTexture = null
static var _boots_normal: ImageTexture = null
static var _boots_rough: ImageTexture = null
static var _hair_albedo: ImageTexture = null
static var _hair_normal: ImageTexture = null
static var _glove_albedo: ImageTexture = null
static var _glove_normal: ImageTexture = null
static var _skin_normal: ImageTexture = null
static var _skin_albedo_variants: Dictionary = {}
static var _crest_texture: ImageTexture = null


static func _ensure_textures() -> void:
	if _initialized:
		return
	_initialized = true
	var j := _build_jersey_textures()
	_jersey_albedo = j[0]
	_jersey_normal = j[1]
	_jersey_rough = j[2]

	var sh := _build_shorts_textures()
	_shorts_albedo = sh[0]
	_shorts_normal = sh[1]

	var sk := _build_socks_textures()
	_socks_albedo = sk[0]
	_socks_normal = sk[1]

	var bt := _build_boots_textures()
	_boots_albedo = bt[0]
	_boots_normal = bt[1]
	_boots_rough = bt[2]

	var hr := _build_hair_textures()
	_hair_albedo = hr[0]
	_hair_normal = hr[1]

	var gl := _build_glove_textures()
	_glove_albedo = gl[0]
	_glove_normal = gl[1]

	_skin_normal = _build_skin_normal()
	for style_id: int in [0, 1, 2, 3]:
		_skin_albedo_variants[style_id] = _build_skin_albedo(style_id)


static func get_crest_texture() -> ImageTexture:
	if _crest_texture == null:
		_crest_texture = _build_crest_texture()
	return _crest_texture


static func make_jersey_material(color: Color) -> StandardMaterial3D:
	_ensure_textures()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.albedo_texture = _jersey_albedo
	mat.normal_enabled = true
	mat.normal_texture = _jersey_normal
	mat.normal_scale = 0.16
	mat.roughness = 1.0
	mat.roughness_texture = _jersey_rough
	mat.uv1_triplanar = false
	mat.uv1_scale = Vector3.ONE
	mat.metallic = 0.0
	mat.rim_enabled = true
	mat.rim = 0.18
	mat.rim_tint = 0.45
	return mat


static func make_shorts_material(color: Color) -> StandardMaterial3D:
	_ensure_textures()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.albedo_texture = _shorts_albedo
	mat.normal_enabled = true
	mat.normal_texture = _shorts_normal
	mat.normal_scale = 0.15
	mat.uv1_triplanar = false
	mat.uv1_scale = Vector3.ONE
	mat.roughness = 0.86
	mat.metallic = 0.0
	mat.rim_enabled = true
	mat.rim = 0.14
	mat.rim_tint = 0.40
	return mat


static func make_socks_material(color: Color) -> StandardMaterial3D:
	_ensure_textures()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.albedo_texture = _socks_albedo
	mat.normal_enabled = true
	mat.normal_texture = _socks_normal
	mat.normal_scale = 0.22
	mat.uv1_triplanar = false
	mat.uv1_scale = Vector3.ONE
	mat.roughness = 0.88
	mat.metallic = 0.0
	mat.rim_enabled = true
	mat.rim = 0.14
	mat.rim_tint = 0.42
	return mat


static func make_boots_material(color: Color) -> StandardMaterial3D:
	_ensure_textures()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.albedo_texture = _boots_albedo
	mat.normal_enabled = true
	mat.normal_texture = _boots_normal
	mat.normal_scale = 0.24
	mat.roughness = 1.0
	mat.roughness_texture = _boots_rough
	mat.uv1_triplanar = false
	mat.uv1_scale = Vector3.ONE
	mat.metallic = 0.08
	mat.clearcoat_enabled = true
	mat.clearcoat = 0.35
	mat.clearcoat_roughness = 0.28
	return mat


static func make_skin_material(color: Color, facial_style: int = 0) -> StandardMaterial3D:
	_ensure_textures()
	var style_key: int = clampi(facial_style, 0, 3)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.albedo_texture = _skin_albedo_variants.get(style_key, _skin_albedo_variants[0]) as ImageTexture
	mat.normal_enabled = true
	mat.normal_texture = _skin_normal
	mat.normal_scale = 0.10
	mat.uv1_triplanar = false
	mat.uv1_scale = Vector3.ONE
	mat.roughness = 0.64
	mat.metallic = 0.0
	mat.subsurf_scatter_enabled = true
	mat.subsurf_scatter_strength = 0.22
	mat.rim_enabled = true
	mat.rim = 0.12
	mat.rim_tint = 0.55
	return mat


static func make_hair_material(color: Color) -> StandardMaterial3D:
	_ensure_textures()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.albedo_texture = _hair_albedo
	mat.normal_enabled = true
	mat.normal_texture = _hair_normal
	mat.normal_scale = 0.22
	mat.uv1_triplanar = false
	mat.uv1_scale = Vector3.ONE
	mat.roughness = 0.72
	mat.metallic = 0.02
	mat.rim_enabled = true
	mat.rim = 0.14
	mat.rim_tint = 0.48
	return mat


static func make_gloves_material(color: Color) -> StandardMaterial3D:
	_ensure_textures()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.albedo_texture = _glove_albedo
	mat.normal_enabled = true
	mat.normal_texture = _glove_normal
	mat.normal_scale = 0.26
	mat.uv1_triplanar = false
	mat.uv1_scale = Vector3.ONE
	mat.roughness = 0.58
	mat.clearcoat_enabled = true
	mat.clearcoat = 0.15
	mat.clearcoat_roughness = 0.42
	return mat


static func make_for_part(part_name: String, color: Color, facial_style: int = 0) -> StandardMaterial3D:
	match part_name:
		"Mesh_Jersey":
			return make_jersey_material(color)
		"Mesh_Shorts":
			return make_shorts_material(color)
		"Mesh_Socks":
			return make_socks_material(color)
		"Mesh_Boots":
			return make_boots_material(color)
		"Mesh_Body":
			return make_skin_material(color, facial_style)
		"Mesh_Hair":
			return make_hair_material(color)
		"Mesh_Gloves":
			return make_gloves_material(color)
		_:
			var m := StandardMaterial3D.new()
			m.albedo_color = color
			return m


static func _smoothstep(edge0: float, edge1: float, x: float) -> float:
	if absf(edge1 - edge0) < 1e-6:
		return 1.0 if x >= edge1 else 0.0
	var t: float = clampf((x - edge0) / (edge1 - edge0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


static func _hash2(x: int, y: int) -> float:
	var n: int = x * 374761393 + y * 668265263
	n = (n ^ (n >> 13)) * 1274126177
	n = n ^ (n >> 16)
	return float(n & 0xFFFF) / 65535.0


static func _build_jersey_textures() -> Array[ImageTexture]:
	var s: int = TEX_HIGH
	var albedo := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var rough := Image.create(s, s, false, Image.FORMAT_L8)
	var heights := PackedFloat32Array()
	heights.resize(s * s)

	for y: int in range(s):
		var vb: float = 1.0 - float(y) / float(s - 1)
		for x: int in range(s):
			var u: float = float(x) / float(s - 1)
			var val: float = 0.97
			var h: float = 0.0
			var r: float = 0.82

			# Clean matte polyester athletic micro-grain (zero distracting diagonal stripes).
			var grain: float = (_hash2(x, y) - 0.5) * 0.018
			var fine_knit: float = sin(u * TAU * 64.0) * sin(vb * TAU * 64.0) * 0.006
			val += grain + fine_knit
			h += fine_knit * 6.0 + grain * 2.0

			if u < 0.72:
				# Torso shell [0.02..0.70] x [0.08..0.92], front center at u=0.36.
				# Keep outer margin strips clean (solid base brightness) so inner-tuck caps never bleed.
				var in_body: bool = vb > 0.08 and vb < 0.92
				if in_body:
					var t_v: float = clampf((vb - 0.08) / 0.84, 0.0, 1.0)
					# Subtle soft side panels near u=0.19 and u=0.53.
					var side_dist: float = minf(absf(u - 0.19), absf(u - 0.53))
					if side_dist < 0.036 and t_v > 0.08 and t_v < 0.80:
						var panel: float = 1.0 - _smoothstep(0.024, 0.036, side_dist)
						val -= panel * 0.055
						r = lerpf(r, 0.90, panel)
					# Clean crisp collar trim band right at neckline.
					if t_v > 0.89:
						var collar: float = _smoothstep(0.89, 0.93, t_v)
						val = lerpf(val, 0.68, collar)
						h += collar * 0.35
						r = lerpf(r, 0.76, collar)
					# Gentle hem stitch shadow.
					if t_v < 0.07:
						val -= 0.06 * (1.0 - _smoothstep(0.0, 0.07, t_v))
					# Soft vertical lower-waist drape.
					var fold_mask: float = (1.0 - _smoothstep(0.0, 0.42, t_v)) * _smoothstep(0.0, 0.08, t_v)
					val += sin((u - 0.36) * TAU * 5.0) * fold_mask * 0.018
			else:
				# Sleeves: left [0.52..0.96], right [0.04..0.48]. v_norm=0 is cuff, 1 is shoulder.
				var sv: float = (vb - 0.54) / 0.40 if vb >= 0.50 else (vb - 0.06) / 0.40
				if sv > 0.02 and sv < 0.98:
					sv = clampf(sv, 0.0, 1.0)
					if sv < 0.14:
						var cuff: float = 1.0 - _smoothstep(0.08, 0.14, sv)
						val = lerpf(val, 0.72, cuff)
						h += cuff * 0.30
						r = lerpf(r, 0.76, cuff)
					elif sv > 0.88:
						val -= 0.05 * _smoothstep(0.88, 1.0, sv)

			val = clampf(val, 0.50, 1.0)
			albedo.set_pixel(x, y, Color(val, val, val, 1.0))
			rough.set_pixel(x, y, Color(r, r, r, 1.0))
			heights[y * s + x] = h

	return [
		ImageTexture.create_from_image(albedo),
		_normal_from_heights(heights, s, 1.7),
		ImageTexture.create_from_image(rough),
	]


static func _build_shorts_textures() -> Array[ImageTexture]:
	var s: int = TEX_MID
	var albedo := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var heights := PackedFloat32Array()
	heights.resize(s * s)

	for y: int in range(s):
		var vb: float = 1.0 - float(y) / float(s - 1)
		var in_body: bool = vb > 0.08 and vb < 0.92
		var tv: float = clampf((vb - 0.08) / 0.84, 0.0, 1.0)
		for x: int in range(s):
			var u: float = float(x) / float(s - 1)
			var val: float = 0.97
			var grain: float = (_hash2(x, y) - 0.5) * 0.016
			val += grain
			var h: float = grain * 2.0

			if in_body:
				# Subtle outer side stripe panels on left/right leg shells (front u_norm=0.5 => outer edges 0.25/0.75).
				var leg_side_dist: float = minf(absf(u - 0.567), absf(u - 0.925))
				if u > 0.49 and leg_side_dist < 0.016:
					var stripe: float = 1.0 - _smoothstep(0.010, 0.016, leg_side_dist)
					val = lerpf(val, 0.78, stripe)
					h += stripe * 0.18
				# Subtle pelvis waistband gather shading.
				if u < 0.49 and tv > 0.82:
					var band: float = _smoothstep(0.82, 0.95, tv)
					val -= 0.06 * band
				# Subtle leg hem stitch shadow.
				if tv < 0.10:
					val -= 0.06 * (1.0 - _smoothstep(0.0, 0.10, tv))

			val = clampf(val, 0.55, 1.0)
			albedo.set_pixel(x, y, Color(val, val, val, 1.0))
			heights[y * s + x] = h

	return [ImageTexture.create_from_image(albedo), _normal_from_heights(heights, s, 1.5)]


static func _build_socks_textures() -> Array[ImageTexture]:
	var s: int = TEX_MID
	var albedo := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var heights := PackedFloat32Array()
	heights.resize(s * s)

	for y: int in range(s):
		var vb: float = 1.0 - float(y) / float(s - 1)
		var in_body: bool = vb > 0.08 and vb < 0.92
		var tv: float = clampf((vb - 0.08) / 0.84, 0.0, 1.0)
		for x: int in range(s):
			var u: float = float(x) / float(s - 1)
			var u_leg: float = (u - 0.03) / 0.45 if u < 0.50 else (u - 0.52) / 0.45
			var rib: float = sin(u_leg * TAU * 28.0)
			var val: float = 0.96 - 0.012 * (0.5 + 0.5 * rib)
			var h: float = rib * 0.18

			if in_body:
				# Crisp athletic double fold-over cuff bands near top of sock.
				if (tv > 0.82 and tv < 0.855) or (tv > 0.89 and tv < 0.935):
					val = 0.62
					h += 0.22
				# Subtle ankle compression shadow near boot collar.
				if tv < 0.16:
					val -= 0.10 * (1.0 - _smoothstep(0.0, 0.16, tv))

			val = clampf(val, 0.45, 1.0)
			albedo.set_pixel(x, y, Color(val, val, val, 1.0))
			heights[y * s + x] = h

	return [ImageTexture.create_from_image(albedo), _normal_from_heights(heights, s, 2.0)]


static func _build_boots_textures() -> Array[ImageTexture]:
	var s: int = TEX_MID
	var albedo := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var rough := Image.create(s, s, false, Image.FORMAT_L8)
	var heights := PackedFloat32Array()
	heights.resize(s * s)

	for y: int in range(s):
		var vb: float = 1.0 - float(y) / float(s - 1)
		# Along boot axis: vb=0 -> toe tip, vb=1 -> heel counter.
		var tv: float = clampf((vb - 0.06) / 0.88, 0.0, 1.0)
		for x: int in range(s):
			var u: float = float(x) / float(s - 1)
			# u_boot: 0/1 = top instep/laces, 0.5 = bottom soleplate/studs, 0.25/0.75 = side walls.
			var u_boot: float = (u - 0.03) / 0.45 if u < 0.50 else (u - 0.52) / 0.45
			var dist_bottom: float = absf(u_boot - 0.5)
			var dist_top: float = minf(u_boot, 1.0 - u_boot)

			var val: float = 0.96
			var r: float = 0.30
			var grain: float = (_hash2(x, y) - 0.5) * 0.04
			var h: float = grain * 2.5

			# Dark soleplate & molded cleat studs along bottom of boot.
			if dist_bottom < 0.175:
				var sole: float = 1.0 - _smoothstep(0.135, 0.175, dist_bottom)
				val = lerpf(val, 0.15, sole)
				r = lerpf(r, 0.72, sole)
				var stud: float = sin(tv * TAU * 8.0) * sin((u_boot - 0.5) * TAU * 10.0)
				h += stud * 0.55 * sole
			# Sleek athletic side speed-stripe accent.
			elif absf(dist_bottom - 0.27) < 0.045 and tv > 0.18 and tv < 0.86:
				var stripe_c: float = 1.0 - absf(dist_bottom - 0.27) / 0.045
				val = lerpf(val, 0.32, _smoothstep(0.15, 0.65, stripe_c))
				h += stripe_c * 0.28
			# Instep laces & tongue detail.
			if dist_top < 0.13 and tv > 0.32 and tv < 0.76:
				val *= 0.48
				r = 0.62
				var lace: float = absf(sin(tv * TAU * 12.0))
				val += (1.0 - lace) * 0.14
				h += (1.0 - lace) * 0.75
			# Heel counter reinforcement.
			if tv > 0.78:
				var heel: float = _smoothstep(0.78, 0.88, tv)
				val *= lerpf(1.0, 0.56, heel)
				h += heel * 0.22

			val = clampf(val + grain, 0.08, 1.0)
			albedo.set_pixel(x, y, Color(val, val, val, 1.0))
			rough.set_pixel(x, y, Color(r, r, r, 1.0))
			heights[y * s + x] = h

	return [
		ImageTexture.create_from_image(albedo),
		_normal_from_heights(heights, s, 1.9),
		ImageTexture.create_from_image(rough),
	]


static func _build_hair_textures() -> Array[ImageTexture]:
	var s: int = TEX_MID
	var albedo := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var heights := PackedFloat32Array()
	heights.resize(s * s)

	for y: int in range(s):
		var vb: float = 1.0 - float(y) / float(s - 1)
		for x: int in range(s):
			var u: float = float(x) / float(s - 1)
			var grain: float = (_hash2(x, y) - 0.5) * 0.035
			var strand: float = sin(u * TAU * 42.0) * 0.035
			var fade: float = lerpf(0.76, 1.0, _smoothstep(0.08, 0.45, vb))
			var val: float = clampf((0.92 + strand + grain) * fade, 0.52, 1.0)
			albedo.set_pixel(x, y, Color(val, val, val, 1.0))
			heights[y * s + x] = strand * 4.0 + grain * 2.0

	return [ImageTexture.create_from_image(albedo), _normal_from_heights(heights, s, 0.9)]


static func _build_glove_textures() -> Array[ImageTexture]:
	var s: int = TEX_MID
	var albedo := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var heights := PackedFloat32Array()
	heights.resize(s * s)

	for y: int in range(s):
		var vb: float = 1.0 - float(y) / float(s - 1)
		for x: int in range(s):
			var u: float = float(x) / float(s - 1)
			var dimple: float = sin(u * TAU * 32.0) * sin(vb * TAU * 32.0)
			var val: float = 0.96 - 0.04 * (0.5 + 0.5 * dimple)
			var h: float = dimple * 0.45
			# Dark wrist strap near cuff of glove.
			if vb > 0.20 and vb < 0.34:
				val = 0.24
				h += 0.55
			# Segmented padded backhand ridges.
			elif vb > 0.50 and vb < 0.88:
				var seg: float = absf(sin(vb * TAU * 6.0))
				val -= (1.0 - seg) * 0.14
				h += seg * 0.55
			albedo.set_pixel(x, y, Color(val, val, val, 1.0))
			heights[y * s + x] = h

	return [ImageTexture.create_from_image(albedo), _normal_from_heights(heights, s, 2.0)]


static func _build_skin_normal() -> ImageTexture:
	var s: int = TEX_MID
	var heights := PackedFloat32Array()
	heights.resize(s * s)
	for y: int in range(s):
		for x: int in range(s):
			var pore: float = (_hash2(x, y) - 0.5) * 0.38
			var fine: float = sin(float(x) * TAU / 12.0) * cos(float(y) * TAU / 12.0) * 0.14
			heights[y * s + x] = pore + fine
	return _normal_from_heights(heights, s, 0.95)


static func _build_skin_albedo(facial_style: int) -> ImageTexture:
	# Head + Neck UV island sits at u=[0.02..0.62], v_b=[0.04..0.96].
	# Exact face front (-Y) is centered at u=0.32.
	# Player heights mapped to v_b (span 0.332m, v_body [0.063..0.937]):
	#   neck=0.06..0.36 | jaw=0.39 | chin=0.44 | mouth=0.505 | nose=0.563 | eyes=0.616 | brows=0.674
	var s: int = TEX_HIGH
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)

	for y: int in range(s):
		var vb: float = 1.0 - float(y) / float(s - 1)
		for x: int in range(s):
			var u: float = float(x) / float(s - 1)
			var micro: float = (_hash2(x, y) - 0.5) * 0.022
			var c := Color(0.98 + micro, 0.96 + micro, 0.95 + micro, 1.0)

			if u >= 0.015 and u <= 0.625:
				# Head + neck island.
				var du: float = (u - 0.32) / 0.30 # [-1..+1], 0 = face center
				var abs_du: float = absf(du)

				# Subtle neck/throat shadow under jaw.
				if vb < 0.42:
					var neck_ao: float = (1.0 - _smoothstep(0.26, 0.43, vb)) * 0.16
					var chin_shadow: float = exp(-pow((vb - 0.36) / 0.055, 2.0)) * exp(-pow(abs_du / 0.42, 2.0)) * 0.14
					c = c.darkened(neck_ao + chin_shadow)

				# Subtle cheek warmth & side jaw contour AO.
				var side_ao: float = _smoothstep(0.42, 0.92, abs_du) * 0.11
				c = c.darkened(side_ao)

				# Soft hairline fade shadow near forehead top & temples.
				var temple_ao: float = _smoothstep(0.73, 0.88, vb) * 0.22
				c = c.darkened(temple_ao)

				# Subtle orbital eye-socket shadow framing both eyes.
				var eye_dx: float = absf(abs_du - 0.098)
				var eye_dy: float = vb - 0.614
				var socket_d: float = sqrt(pow(eye_dx / 0.062, 2.0) + pow(eye_dy / 0.042, 2.0))
				if socket_d < 1.35:
					var sock_shade: float = (1.0 - _smoothstep(0.2, 1.35, socket_d)) * 0.17
					c = c.darkened(sock_shade)

				# Natural almond eye (seated cleanly inside sculpted orbital socket).
				var eye_ell: float = sqrt(pow(eye_dx / 0.036, 2.0) + pow(eye_dy / 0.017, 2.0))
				if eye_ell < 1.0:
					# Soft upper-eyelid shadow over sclera so eyes never look like bright stickers.
					var sclera_shade: float = lerpf(0.86, 0.99, 1.0 - _smoothstep(-0.008, 0.014, eye_dy))
					c = Color(sclera_shade, sclera_shade * 0.99, sclera_shade * 0.98, 1.0)
					# Iris & dark pupil.
					var iris_d: float = sqrt(pow(eye_dx / 0.017, 2.0) + pow((eye_dy + 0.001) / 0.015, 2.0))
					if iris_d < 1.0:
						c = Color(0.24, 0.18, 0.14, 1.0)
					var pupil_d: float = sqrt(pow(eye_dx / 0.008, 2.0) + pow((eye_dy + 0.001) / 0.008, 2.0))
					if pupil_d < 1.0:
						c = Color(0.08, 0.07, 0.07, 1.0)
				# Natural upper/lower lash contour line.
				var lash_line: float = absf(eye_dy - 0.014 * (1.0 - minf(1.0, pow(eye_dx / 0.038, 2.0))))
				if eye_dx < 0.038 and lash_line < 0.0055:
					c = c.darkened(0.64)

				# Smoothly contoured arched eyebrows aligned above tightened eye sockets.
				var brow_arch: float = 0.666 + 0.006 * cos((abs_du - 0.105) * 22.0) - 0.004 * abs_du
				var brow_dy: float = absf(vb - brow_arch)
				if abs_du > 0.040 and abs_du < 0.172 and brow_dy < 0.013:
					var b_inner: float = _smoothstep(0.040, 0.056, abs_du)
					var b_outer: float = 1.0 - _smoothstep(0.132, 0.172, abs_du)
					var b_alpha: float = (1.0 - _smoothstep(0.003, 0.013, brow_dy)) * b_inner * b_outer
					c = c.lerp(Color(0.16, 0.13, 0.11, 1.0), b_alpha * 0.72)

				# Nose bridge highlight & subtle nostril/under-nose shadows.
				if vb > 0.54 and vb < 0.66 and abs_du < 0.040:
					var bridge: float = 1.0 - abs_du / 0.040
					c = c.lightened(0.045 * bridge)
				var nose_under: float = exp(-pow((vb - 0.542) / 0.013, 2.0)) * exp(-pow(abs_du / 0.056, 2.0))
				c = c.darkened(nose_under * 0.15)
				var nostril_d: float = sqrt(pow((absf(abs_du - 0.024)) / 0.013, 2.0) + pow((vb - 0.544) / 0.008, 2.0))
				if nostril_d < 1.0:
					c = c.darkened(0.24 * (1.0 - nostril_d))

				# Subtle natural mouth/lips contour.
				var mouth_dx: float = abs_du / 0.088
				if mouth_dx < 1.0:
					var lip_m: float = 1.0 - mouth_dx * mouth_dx
					var mouth_line: float = exp(-pow((vb - 0.502) / 0.0055, 2.0))
					c = c.darkened(mouth_line * 0.30 * lip_m)
					var upper_lip: float = exp(-pow((vb - 0.511) / 0.011, 2.0))
					var lower_lip: float = exp(-pow((vb - 0.491) / 0.012, 2.0))
					c = c.lerp(Color(0.76, 0.58, 0.55, 1.0), (upper_lip * 0.20 + lower_lip * 0.16) * lip_m)
					var under_lip: float = exp(-pow((vb - 0.474) / 0.010, 2.0)) * lip_m
					c = c.darkened(under_lip * 0.10)

				# Smooth Gaussian facial hair styles (0=clean, 1=stubble, 2=short beard, 3=goatee+stubble).
				# Zero hard rectangular borders — smoothly feathered across chin, jaw, and cheeks.
				if facial_style > 0:
					var grain: float = 0.55 + 0.45 * _hash2(x * 3, y * 3)
					var jaw_env: float = exp(-pow((vb - 0.425) / 0.055, 2.0)) * exp(-pow(abs_du / 0.24, 2.2))
					var chin_env: float = exp(-pow((vb - 0.435) / 0.048, 2.0)) * exp(-pow(abs_du / 0.11, 2.0))
					var stache_env: float = exp(-pow((vb - 0.528) / 0.014, 2.0)) * exp(-pow(abs_du / 0.10, 2.0))
					var beard_mask: float = 0.0
					if facial_style == 1:
						beard_mask = maxf(jaw_env * 0.22, stache_env * 0.20) * grain
					elif facial_style == 2:
						beard_mask = maxf(jaw_env * 0.48, stache_env * 0.46) * grain
					elif facial_style == 3:
						beard_mask = maxf(maxf(chin_env * 0.48, stache_env * 0.46), jaw_env * 0.14) * grain
					# Keep mouth interior unobstructed smoothly.
					var mouth_clear: float = _smoothstep(0.010, 0.022, absf(vb - 0.502)) if mouth_dx < 0.92 else 1.0
					beard_mask *= mouth_clear
					c = c.lerp(Color(0.20, 0.16, 0.13, 1.0), clampf(beard_mask, 0.0, 0.58))
			elif u < 0.81:
				# Ears (upper) & bare knees/thumbs (lower): gentle concave/joint shading.
				if vb > 0.48:
					c = c.darkened(0.08 + 0.06 * sin(u * TAU * 10.0))
				else:
					var kneecap: float = exp(-pow((vb - 0.26) / 0.12, 2.0))
					c = c.darkened((1.0 - kneecap) * 0.08)
			else:
				# Bare arms: subtle joint/forearm tonal shading.
				var elbow_ao: float = exp(-pow((vb - 0.56) / 0.10, 2.0)) * 0.05
				c = c.darkened(elbow_ao)

			img.set_pixel(x, y, Color(clampf(c.r, 0.06, 1.0), clampf(c.g, 0.06, 1.0), clampf(c.b, 0.06, 1.0), 1.0))

	return ImageTexture.create_from_image(img)


static func _build_crest_texture() -> ImageTexture:
	var s: int = 128
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))
	for y: int in range(s):
		var ny: float = float(y) / float(s - 1) # 0 top, 1 bottom
		var half_w: float = 0.42 if ny < 0.52 else 0.42 * maxf(0.0, 1.0 - pow((ny - 0.52) / 0.46, 1.65))
		for x: int in range(s):
			var nx: float = absf(float(x) / float(s - 1) - 0.5)
			if ny < 0.06 or ny > 0.96 or nx > half_w:
				continue
			var border_d: float = minf(half_w - nx, minf(ny - 0.06, 0.96 - ny))
			if border_d < 0.065:
				img.set_pixel(x, y, Color(0.95, 0.96, 0.98, 1.0))
			elif border_d < 0.11:
				img.set_pixel(x, y, Color(0.85, 0.85, 0.88, 1.0))
			else:
				var stripe: float = 0.92 if (nx < 0.08 or (ny > 0.36 and ny < 0.48)) else 0.48
				img.set_pixel(x, y, Color(stripe, stripe, stripe, 1.0))
	return ImageTexture.create_from_image(img)


static func _normal_from_heights(heights: PackedFloat32Array, size: int, strength: float) -> ImageTexture:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y: int in range(size):
		var ym: int = (y - 1 + size) % size
		var yp: int = (y + 1) % size
		for x: int in range(size):
			var xm: int = (x - 1 + size) % size
			var xp: int = (x + 1) % size
			var dx: float = (heights[y * size + xp] - heights[y * size + xm]) * strength
			var dy: float = (heights[yp * size + x] - heights[ym * size + x]) * strength
			var n := Vector3(-dx, -dy, 1.0).normalized()
			img.set_pixel(x, y, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5, 1.0))
	return ImageTexture.create_from_image(img)
