extends MeshInstance3D
class_name PlayerGroundShadow

## Soft radial AO ground contact shadow disk that grounds footballers cleanly onto the pitch.

const SHADOW_TEX_SIZE: int = 64

@export var ground_y: float = 0.018
@export var shadow_radius: float = 0.56
@export var shadow_alpha: float = 0.42

static var _shared_quad: QuadMesh = null
static var _shared_mat: StandardMaterial3D = null


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ensure_shared_resources()
	mesh = _shared_quad
	material_override = _shared_mat
	position = Vector3(0.0, ground_y, 0.0)
	rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	scale = Vector3(shadow_radius * 2.0, shadow_radius * 2.0, 1.0)


static func _ensure_shared_resources() -> void:
	if _shared_quad != null and _shared_mat != null:
		return
	_shared_quad = QuadMesh.new()
	_shared_quad.size = Vector2(1.0, 1.0)

	var img := Image.create(SHADOW_TEX_SIZE, SHADOW_TEX_SIZE, false, Image.FORMAT_RGBA8)
	var half: float = float(SHADOW_TEX_SIZE - 1) * 0.5
	for y: int in range(SHADOW_TEX_SIZE):
		for x: int in range(SHADOW_TEX_SIZE):
			var nx: float = (float(x) - half) / half
			var ny: float = (float(y) - half) / half
			var r: float = sqrt(nx * nx + ny * ny)
			var falloff: float = clampf(1.0 - r, 0.0, 1.0)
			var alpha: float = falloff * falloff * 0.44
			img.set_pixel(x, y, Color(0.02, 0.04, 0.02, alpha))
	var tex := ImageTexture.create_from_image(img)

	_shared_mat = StandardMaterial3D.new()
	_shared_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shared_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_shared_mat.albedo_texture = tex
	_shared_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_shared_mat.no_depth_test = false
