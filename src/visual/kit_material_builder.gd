extends RefCounted
class_name KitMaterialBuilder

## Cached procedural PBR material & normal-map builder for modular characters.
## Always returns StandardMaterial3D with exact requested albedo_color preserved.

const TEX_SIZE: int = 128

static var _initialized: bool = false
static var _fabric_albedo: ImageTexture = null
static var _fabric_normal: ImageTexture = null
static var _leather_normal: ImageTexture = null
static var _hair_normal: ImageTexture = null
static var _glove_normal: ImageTexture = null


static func _ensure_textures() -> void:
	if _initialized:
		return
	_initialized = true
	_fabric_albedo = _build_fabric_albedo()
	_fabric_normal = _build_fabric_normal()
	_leather_normal = _build_leather_normal()
	_hair_normal = _build_hair_normal()
	_glove_normal = _build_glove_normal()


static func make_jersey_material(color: Color) -> StandardMaterial3D:
	_ensure_textures()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.albedo_texture = _fabric_albedo
	mat.normal_enabled = true
	mat.normal_texture = _fabric_normal
	mat.normal_scale = 0.22
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3(38.0, 38.0, 38.0)
	mat.roughness = 0.80
	mat.metallic = 0.0
	mat.rim_enabled = true
	mat.rim = 0.28
	mat.rim_tint = 0.55
	return mat


static func make_shorts_material(color: Color) -> StandardMaterial3D:
	_ensure_textures()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.albedo_texture = _fabric_albedo
	mat.normal_enabled = true
	mat.normal_texture = _fabric_normal
	mat.normal_scale = 0.20
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3(34.0, 34.0, 34.0)
	mat.roughness = 0.84
	mat.metallic = 0.0
	mat.rim_enabled = true
	mat.rim = 0.22
	mat.rim_tint = 0.45
	return mat


static func make_socks_material(color: Color) -> StandardMaterial3D:
	_ensure_textures()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.albedo_texture = _fabric_albedo
	mat.normal_enabled = true
	mat.normal_texture = _fabric_normal
	mat.normal_scale = 0.52
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3(18.0, 18.0, 18.0)
	mat.roughness = 0.86
	mat.metallic = 0.0
	mat.rim_enabled = true
	mat.rim = 0.24
	mat.rim_tint = 0.45
	return mat


static func make_boots_material(color: Color) -> StandardMaterial3D:
	_ensure_textures()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.normal_enabled = true
	mat.normal_texture = _leather_normal
	mat.normal_scale = 0.32
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3(10.0, 10.0, 10.0)
	mat.roughness = 0.32
	mat.metallic = 0.08
	mat.clearcoat_enabled = true
	mat.clearcoat = 0.65
	mat.clearcoat_roughness = 0.18
	return mat


static func make_skin_material(color: Color) -> StandardMaterial3D:
	_ensure_textures()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.62
	mat.metallic = 0.0
	mat.subsurf_scatter_enabled = true
	mat.subsurf_scatter_strength = 0.24
	mat.rim_enabled = true
	mat.rim = 0.18
	mat.rim_tint = 0.65
	return mat


static func make_hair_material(color: Color) -> StandardMaterial3D:
	_ensure_textures()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.normal_enabled = true
	mat.normal_texture = _hair_normal
	mat.normal_scale = 0.55
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3(16.0, 16.0, 16.0)
	mat.roughness = 0.56
	mat.metallic = 0.04
	mat.rim_enabled = true
	mat.rim = 0.24
	mat.rim_tint = 0.55
	return mat


static func make_gloves_material(color: Color) -> StandardMaterial3D:
	_ensure_textures()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.normal_enabled = true
	mat.normal_texture = _glove_normal
	mat.normal_scale = 0.45
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3(16.0, 16.0, 16.0)
	mat.roughness = 0.52
	mat.clearcoat_enabled = true
	mat.clearcoat = 0.25
	mat.clearcoat_roughness = 0.35
	return mat


static func make_for_part(part_name: String, color: Color) -> StandardMaterial3D:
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
			return make_skin_material(color)
		"Mesh_Hair":
			return make_hair_material(color)
		"Mesh_Gloves":
			return make_gloves_material(color)
		_:
			var m := StandardMaterial3D.new()
			m.albedo_color = color
			return m


static func _build_fabric_albedo() -> ImageTexture:
	var img := Image.create(TEX_SIZE, TEX_SIZE, false, Image.FORMAT_RGBA8)
	for y: int in range(TEX_SIZE):
		for x: int in range(TEX_SIZE):
			var wx: float = sin(float(x) * TAU / 4.0)
			var wy: float = sin(float(y) * TAU / 4.0)
			var checker: float = 1.0 if (((x / 2) + (y / 2)) % 2 == 0) else -1.0
			var v: float = clampf(0.985 + wx * wy * 0.012 + checker * 0.008, 0.94, 1.0)
			img.set_pixel(x, y, Color(v, v, v, 1.0))
	return ImageTexture.create_from_image(img)


static func _build_fabric_normal() -> ImageTexture:
	var heights := PackedFloat32Array()
	heights.resize(TEX_SIZE * TEX_SIZE)
	for y: int in range(TEX_SIZE):
		for x: int in range(TEX_SIZE):
			var wx: float = sin(float(x) * TAU / 4.0)
			var wy: float = cos(float(y) * TAU / 4.0)
			var micro: float = 0.25 * sin(float(x + y) * TAU / 8.0)
			heights[y * TEX_SIZE + x] = (wx * 0.5 + wy * 0.5 + micro) * 0.65
	return _normal_from_heights(heights, 1.6)


static func _build_leather_normal() -> ImageTexture:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4041
	var heights := PackedFloat32Array()
	heights.resize(TEX_SIZE * TEX_SIZE)
	for y: int in range(TEX_SIZE):
		for x: int in range(TEX_SIZE):
			var grain: float = sin(float(x) * TAU / 6.0) * sin(float(y) * TAU / 6.0) * 0.28
			heights[y * TEX_SIZE + x] = grain + rng.randf_range(-0.18, 0.18)
	return _normal_from_heights(heights, 1.1)


static func _build_hair_normal() -> ImageTexture:
	var heights := PackedFloat32Array()
	heights.resize(TEX_SIZE * TEX_SIZE)
	for y: int in range(TEX_SIZE):
		for x: int in range(TEX_SIZE):
			var strand: float = sin(float(x) * TAU / 3.0 + sin(float(y) * TAU / 32.0) * 1.4)
			var fine: float = 0.4 * sin(float(x) * TAU / 2.0)
			heights[y * TEX_SIZE + x] = (strand * 0.7 + fine * 0.3) * 0.8
	return _normal_from_heights(heights, 1.8)


static func _build_glove_normal() -> ImageTexture:
	var heights := PackedFloat32Array()
	heights.resize(TEX_SIZE * TEX_SIZE)
	for y: int in range(TEX_SIZE):
		for x: int in range(TEX_SIZE):
			var dx: float = fmod(float(x), 8.0) - 4.0
			var dy: float = fmod(float(y), 8.0) - 4.0
			var dimple: float = maxf(0.0, 1.0 - sqrt(dx * dx + dy * dy) / 3.2)
			heights[y * TEX_SIZE + x] = dimple * 0.9
	return _normal_from_heights(heights, 1.9)


static func _normal_from_heights(heights: PackedFloat32Array, strength: float) -> ImageTexture:
	var img := Image.create(TEX_SIZE, TEX_SIZE, false, Image.FORMAT_RGBA8)
	for y: int in range(TEX_SIZE):
		var ym: int = (y - 1 + TEX_SIZE) % TEX_SIZE
		var yp: int = (y + 1) % TEX_SIZE
		for x: int in range(TEX_SIZE):
			var xm: int = (x - 1 + TEX_SIZE) % TEX_SIZE
			var xp: int = (x + 1) % TEX_SIZE
			var dx: float = (heights[y * TEX_SIZE + xp] - heights[y * TEX_SIZE + xm]) * strength
			var dy: float = (heights[yp * TEX_SIZE + x] - heights[ym * TEX_SIZE + x]) * strength
			var n := Vector3(-dx, -dy, 1.0).normalized()
			img.set_pixel(x, y, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5, 1.0))
	return ImageTexture.create_from_image(img)
