extends MeshInstance3D
class_name BallGroundShadow

## Keeps a soft translucent ground shadow disk directly underneath the parent ball
## so aerial height and landing position read clearly from elevated cameras.

@export var ground_y: float = 0.025
@export var base_radius: float = 0.26
@export var max_scale: float = 2.0
@export var base_alpha: float = 0.42
@export var min_alpha: float = 0.12

var _mat: StandardMaterial3D


func _ready() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var cyl := CylinderMesh.new()
	cyl.top_radius = base_radius
	cyl.bottom_radius = base_radius
	cyl.height = 0.008
	cyl.radial_segments = 16
	mesh = cyl

	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.albedo_color = Color(0.0, 0.0, 0.0, base_alpha)
	_mat.no_depth_test = false
	material_override = _mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _process(_delta: float) -> void:
	var parent_ball := get_parent() as Node3D
	if parent_ball == null:
		return
	var bpos: Vector3 = parent_ball.get_global_transform_interpolated().origin
	global_position = Vector3(bpos.x, ground_y, bpos.z)
	var height: float = maxf(0.0, bpos.y - 0.20)
	var t: float = clampf(height / 6.0, 0.0, 1.0)
	var s: float = lerpf(1.0, max_scale, t)
	scale = Vector3(s, 1.0, s)
	if _mat != null:
		var c: Color = _mat.albedo_color
		c.a = lerpf(base_alpha, min_alpha, t)
		_mat.albedo_color = c
