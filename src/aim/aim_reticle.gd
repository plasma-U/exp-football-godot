extends MeshInstance3D

const PITCH_PLANE := Plane(Vector3.UP, 0.0)
const MIN_LINE_LENGTH: float = 0.01

@export var camera: Camera3D
@export var player: Node3D
@export var ball: Node3D
@export var aim_line: MeshInstance3D
@export var half_pitch_x: float = 20.0
@export var half_pitch_z: float = 12.5
@export var reticle_y: float = 0.04
@export var line_y: float = 0.035
@export var show_line_max_ball_dist: float = 4.5
@export var idle_reticle_scale: float = 0.42
@export var active_reticle_scale: float = 0.65

var aim_world_position: Vector3 = Vector3.ZERO
var _aim_override_active: bool = false
var _aim_override_world: Vector3 = Vector3.ZERO
var _match_context: Node = null
var _base_mat: StandardMaterial3D
var _active_alpha: float = 0.9

func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if aim_line != null:
		aim_line.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var src_mat: Material = get_active_material(0)
	if src_mat is StandardMaterial3D:
		_base_mat = (src_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
		material_override = _base_mat
		_active_alpha = _base_mat.albedo_color.a
	update_aim(get_viewport().get_mouse_position())

func _process(_delta: float) -> void:
	if _aim_override_active:
		_apply_aim_override()
		return
	update_aim(get_viewport().get_mouse_position())

func set_aim_override(world_pos: Vector3) -> void:
	_aim_override_active = true
	_aim_override_world = world_pos
	_apply_aim_override()

func set_match_context(ctx: Node) -> void:
	_match_context = ctx

func clear_aim_override() -> void:
	_aim_override_active = false

func _apply_aim_override() -> void:
	aim_world_position = Vector3(
		clampf(_aim_override_world.x, -half_pitch_x, half_pitch_x),
		0.0,
		clampf(_aim_override_world.z, -half_pitch_z, half_pitch_z)
	)
	global_position = Vector3(aim_world_position.x, reticle_y, aim_world_position.z)
	_update_aim_line()

func update_aim(screen_position: Vector2) -> void:
	if camera == null:
		return

	var cam_xform: Transform3D = camera.get_global_transform_interpolated()
	var ray_origin: Vector3 = cam_xform.origin
	var ray_dir: Vector3 = (cam_xform.basis * camera.project_local_ray_normal(screen_position)).normalized()
	var hit: Variant = PITCH_PLANE.intersects_ray(ray_origin, ray_dir)
	if hit == null:
		return

	var point: Vector3 = hit as Vector3
	aim_world_position = Vector3(
		clampf(point.x, -half_pitch_x, half_pitch_x),
		0.0,
		clampf(point.z, -half_pitch_z, half_pitch_z)
	)
	global_position = Vector3(aim_world_position.x, reticle_y, aim_world_position.z)
	_update_aim_line()

func _is_aim_line_active() -> bool:
	if ball == null or not is_instance_valid(ball) or player == null or not is_instance_valid(player):
		return true
	if is_instance_valid(_match_context) and int(_match_context.get("possession")) == 1:
		return false
	if player.has_method("is_charging_kick") and bool(player.call("is_charging_kick")):
		return true
	var p_pos: Vector3 = player.global_position
	var b_pos: Vector3 = ball.global_position
	var dx: float = b_pos.x - p_pos.x
	var dz: float = b_pos.z - p_pos.z
	return dx * dx + dz * dz <= show_line_max_ball_dist * show_line_max_ball_dist

func _update_aim_line() -> void:
	if aim_line == null or player == null:
		return

	var line_active: bool = _is_aim_line_active()
	if ball != null and is_instance_valid(ball):
		var s: float = active_reticle_scale if line_active else idle_reticle_scale
		scale = Vector3(s, 1.0, s)
		if _base_mat != null:
			var col: Color = _base_mat.albedo_color
			col.a = _active_alpha if line_active else 0.35
			_base_mat.albedo_color = col
			_base_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if col.a < 0.99 else BaseMaterial3D.TRANSPARENCY_DISABLED

	if not line_active:
		aim_line.visible = false
		return

	var player_pos: Vector3 = player.get_global_transform_interpolated().origin
	var start: Vector3 = Vector3(player_pos.x, line_y, player_pos.z)
	var target: Vector3 = Vector3(aim_world_position.x, line_y, aim_world_position.z)
	var delta_vec: Vector3 = target - start
	var length: float = delta_vec.length()

	if length < MIN_LINE_LENGTH:
		aim_line.visible = false
		return

	var forward: Vector3 = delta_vec / length
	var width_scale: float = 0.55 if (ball != null and is_instance_valid(ball)) else 1.0
	var right: Vector3 = Vector3.UP.cross(forward).normalized() * width_scale
	var line_basis := Basis(right, Vector3.UP, forward * length)
	aim_line.visible = true
	aim_line.global_transform = Transform3D(line_basis, (start + target) * 0.5)
