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
@export var diegetic_mode_enabled: bool = false
@export var directional_only_mode: bool = false
@export var mouse_aim_timeout_sec: float = 0.85
@export var mouse_move_threshold_px: float = 48.0
@export var diegetic_line_max_length: float = 2.4

var aim_world_position: Vector3 = Vector3.ZERO
var _aim_override_active: bool = false
var _aim_override_world: Vector3 = Vector3.ZERO
var _match_context: Node = null
var _base_mat: StandardMaterial3D
var _line_mat: StandardMaterial3D
var _active_alpha: float = 0.9
var _mouse_aim_timer: float = 0.0
var _last_mouse_pos: Vector2 = Vector2(-9999.0, -9999.0)
var _hybrid_dir: Vector3 = Vector3.RIGHT

func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if aim_line != null:
		aim_line.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		var l_src: Material = aim_line.get_active_material(0)
		if l_src is StandardMaterial3D:
			_line_mat = (l_src as StandardMaterial3D).duplicate() as StandardMaterial3D
			aim_line.material_override = _line_mat
	var src_mat: Material = get_active_material(0)
	if src_mat is StandardMaterial3D:
		_base_mat = (src_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
		material_override = _base_mat
		_active_alpha = _base_mat.albedo_color.a
	if diegetic_mode_enabled and is_instance_valid(player):
		_update_hybrid_directional_aim()
	else:
		update_aim(get_viewport().get_mouse_position())

func _process(delta: float) -> void:
	if _aim_override_active:
		_apply_aim_override()
		return
	if directional_only_mode and is_instance_valid(player):
		_mouse_aim_timer = 0.0
		_update_hybrid_directional_aim()
		return
	var mp: Vector2 = get_viewport().get_mouse_position()
	var move_input: Vector2 = Vector2.ZERO
	if is_instance_valid(player) and player.has_method("get_combined_move_input"):
		move_input = player.call("get_combined_move_input") as Vector2
	else:
		move_input = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var move_thresh_sq: float = mouse_move_threshold_px * mouse_move_threshold_px
	if _last_mouse_pos.x < -1000.0:
		_last_mouse_pos = mp
		_mouse_aim_timer = 0.0
	elif mp.distance_squared_to(_last_mouse_pos) > move_thresh_sq:
		_last_mouse_pos = mp
		_mouse_aim_timer = mouse_aim_timeout_sec
	else:
		_mouse_aim_timer = maxf(0.0, _mouse_aim_timer - delta)
	if diegetic_mode_enabled and move_input.length_squared() > 0.04:
		_mouse_aim_timer = 0.0
	var prefer_directional: bool = (
		diegetic_mode_enabled
		and is_instance_valid(player)
		and _mouse_aim_timer <= 0.0
	)
	if prefer_directional:
		_update_hybrid_directional_aim()
		return
	update_aim(mp)

func is_mouse_aim_active() -> bool:
	if directional_only_mode:
		return false
	if _aim_override_active:
		return true
	if diegetic_mode_enabled:
		return _mouse_aim_timer > 0.0
	return true

func get_directional_aim() -> Vector3:
	return _hybrid_dir

func _update_hybrid_directional_aim() -> void:
	var input_vec: Vector2 = Vector2.ZERO
	if is_instance_valid(player) and player.has_method("get_combined_move_input"):
		input_vec = player.call("get_combined_move_input") as Vector2
	else:
		input_vec = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if input_vec.length_squared() > 0.04:
		_hybrid_dir = Vector3(input_vec.x, 0.0, input_vec.y).normalized()
	elif player.has_method("get_facing_direction"):
		_hybrid_dir = player.call("get_facing_direction") as Vector3
	var origin: Vector3 = player.global_position
	var point: Vector3 = origin + _hybrid_dir * 8.0
	aim_world_position = Vector3(
		clampf(point.x, -half_pitch_x, half_pitch_x),
		0.0,
		clampf(point.z, -half_pitch_z, half_pitch_z)
	)
	global_position = Vector3(aim_world_position.x, reticle_y, aim_world_position.z)
	_update_aim_line()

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
		if diegetic_mode_enabled:
			var show_reticle: bool = line_active and (_mouse_aim_timer > 0.0 or _aim_override_active)
			visible = show_reticle
		if _base_mat != null:
			var col: Color = _base_mat.albedo_color
			col.a = (0.52 if diegetic_mode_enabled else _active_alpha) if line_active else (0.18 if diegetic_mode_enabled else 0.35)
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
	if diegetic_mode_enabled:
		var clamped_len: float = minf(length, diegetic_line_max_length)
		var lead_start: Vector3 = start + forward * 0.70
		var lead_end: Vector3 = lead_start + forward * clamped_len
		var d_right: Vector3 = Vector3.UP.cross(forward).normalized() * 0.22
		aim_line.visible = true
		aim_line.global_transform = Transform3D(Basis(d_right, Vector3.UP, forward * clamped_len), (lead_start + lead_end) * 0.5)
		if _line_mat != null:
			var charging: bool = player.has_method("is_charging_kick") and bool(player.call("is_charging_kick"))
			var charge_v: float = float(player.call("get_kick_charge")) if (charging and player.has_method("get_kick_charge")) else 0.0
			_line_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			_line_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			if charging:
				var c_col: Color = Color(0.25, 0.95, 0.55, 0.72).lerp(Color(1.0, 0.75, 0.15, 0.85), minf(1.0, charge_v * 1.4)) if charge_v < 0.7 else Color(1.0, 0.75, 0.15, 0.85).lerp(Color(1.0, 0.25, 0.20, 0.92), (charge_v - 0.7) / 0.3)
				_line_mat.albedo_color = c_col
			else:
				_line_mat.albedo_color = Color(0.85, 0.96, 1.0, 0.34)
		return
	var width_scale: float = 0.55 if (ball != null and is_instance_valid(ball)) else 1.0
	var right: Vector3 = Vector3.UP.cross(forward).normalized() * width_scale
	var line_basis := Basis(right, Vector3.UP, forward * length)
	aim_line.visible = true
	aim_line.global_transform = Transform3D(line_basis, (start + target) * 0.5)
