extends Camera3D

enum CameraMode {
	PLAYER_BALL,
	BALL_TV,
	TACTICAL_TOPDOWN,
	FOLLOW_CARRIER,
	FREE_ROAM,
}

@export var camera_mode: CameraMode = CameraMode.PLAYER_BALL
@export var allow_pause_movement: bool = false
@export var target: Node3D
@export var secondary_target: Node3D
@export var ball_target: Node3D
@export var secondary_weight: float = 0.35
@export var follow_offset: Vector3 = Vector3(0.0, 6.5, 10.5)
@export var tv_follow_offset: Vector3 = Vector3(0.0, 16.0, 25.0)
@export var tactical_position: Vector3 = Vector3(0.0, 62.0, 14.0)
@export var carrier_follow_offset: Vector3 = Vector3(0.0, 5.2, 8.8)
@export var max_focus_x: float = 17.5
@export var max_focus_z: float = 10.5
@export var smooth_speed: float = 8.0
@export var dynamic_zoom_enabled: bool = false
@export var zoom_start_dist: float = 6.0
@export var zoom_max_dist: float = 20.0
@export var max_zoom_scale: float = 1.65
@export var zoom_smooth_speed: float = 5.0
@export var free_roam_speed: float = 28.0
@export var free_roam_zoom_speed: float = 22.0
@export var look_ahead_enabled: bool = false
@export var velocity_lead_scale: float = 0.48
@export var max_lead_x: float = 6.5
@export var max_lead_z: float = 3.2
@export var midfield_zoom_scale: float = 1.12
@export var box_zoom_scale: float = 0.94

var _fixed_basis: Basis
var _current_zoom_scale: float = 1.0
var _carrier_target: Node3D = null
var _free_roam_pos: Vector3 = Vector3(0.0, 28.0, 32.0)
var _smoothed_lead: Vector3 = Vector3.ZERO
var _set_piece_focus_active: bool = false
var _set_piece_focus_pos: Vector3 = Vector3.ZERO


func _ready() -> void:
	_fixed_basis = global_transform.basis
	_free_roam_pos = Vector3(global_position.x, clampf(global_position.y, 5.0, 75.0), global_position.z)
	if allow_pause_movement:
		process_mode = Node.PROCESS_MODE_ALWAYS


func get_current_zoom_scale() -> float:
	return _current_zoom_scale


func set_camera_mode(mode: int) -> void:
	var clamped: int = clampi(mode, 0, CameraMode.FREE_ROAM)
	var new_mode: CameraMode = clamped as CameraMode
	if new_mode == CameraMode.FREE_ROAM and camera_mode != CameraMode.FREE_ROAM:
		_free_roam_pos = Vector3(global_position.x, clampf(global_position.y, 5.0, 75.0), global_position.z)
	camera_mode = new_mode


func cycle_camera_mode() -> CameraMode:
	var next_idx: int = (int(camera_mode) + 1) % 5
	set_camera_mode(next_idx)
	return camera_mode


func get_camera_mode() -> CameraMode:
	return camera_mode


func get_camera_mode_name() -> String:
	match camera_mode:
		CameraMode.PLAYER_BALL:
			return "Player+Ball"
		CameraMode.BALL_TV:
			return "Ball TV"
		CameraMode.TACTICAL_TOPDOWN:
			return "Tactical TopDown"
		CameraMode.FOLLOW_CARRIER:
			return "Follow Carrier"
		CameraMode.FREE_ROAM:
			return "Free Roam"
	return "Player+Ball"


func set_carrier_target(node: Node3D) -> void:
	_carrier_target = node


func set_ball_target(node: Node3D) -> void:
	ball_target = node


func set_set_piece_focus(active: bool, world_focus: Vector3 = Vector3.ZERO) -> void:
	_set_piece_focus_active = active
	_set_piece_focus_pos = world_focus


func get_smoothed_lead() -> Vector3:
	return _smoothed_lead


func _physics_process(delta: float) -> void:
	if allow_pause_movement:
		return
	_update_camera(delta)


func _process(delta: float) -> void:
	if not allow_pause_movement:
		return
	var real_dt: float = clampf(delta / maxf(Engine.time_scale, 0.05), 0.0, 0.05)
	_update_camera(real_dt)


func _update_camera(delta: float) -> void:
	var pos_weight: float = 1.0 - exp(-smooth_speed * delta)
	var basis_weight: float = 1.0 - exp(-maxf(smooth_speed, 6.0) * delta)

	match camera_mode:
		CameraMode.BALL_TV:
			var tv_focus: Node3D = ball_target if is_instance_valid(ball_target) else target
			if tv_focus == null or not is_instance_valid(tv_focus):
				return
			var cx: float = clampf(tv_focus.global_position.x, -max_focus_x, max_focus_x)
			var cz: float = clampf(tv_focus.global_position.z, -max_focus_z, max_focus_z)
			var desired_tv := Vector3(cx, 0.0, cz) + tv_follow_offset
			global_position = global_position.lerp(desired_tv, pos_weight)
			_blend_basis(_fixed_basis, basis_weight)

		CameraMode.TACTICAL_TOPDOWN:
			global_position = global_position.lerp(tactical_position, pos_weight)
			var tac_basis: Basis = Transform3D(Basis.IDENTITY, tactical_position).looking_at(Vector3.ZERO, Vector3.UP).basis
			_blend_basis(tac_basis, basis_weight)

		CameraMode.FOLLOW_CARRIER:
			var c_focus: Node3D = _carrier_target if is_instance_valid(_carrier_target) else (ball_target if is_instance_valid(ball_target) else target)
			if c_focus == null or not is_instance_valid(c_focus):
				return
			var cx: float = clampf(c_focus.global_position.x, -max_focus_x, max_focus_x)
			var cz: float = clampf(c_focus.global_position.z, -max_focus_z, max_focus_z)
			var desired_c := Vector3(cx, 0.0, cz) + carrier_follow_offset
			global_position = global_position.lerp(desired_c, pos_weight)
			_blend_basis(_fixed_basis, basis_weight)

		CameraMode.FREE_ROAM:
			var move_x: float = (1.0 if Input.is_physical_key_pressed(KEY_RIGHT) else 0.0) - (1.0 if Input.is_physical_key_pressed(KEY_LEFT) else 0.0)
			var move_z: float = (1.0 if Input.is_physical_key_pressed(KEY_DOWN) else 0.0) - (1.0 if Input.is_physical_key_pressed(KEY_UP) else 0.0)
			var move_y: float = (1.0 if Input.is_physical_key_pressed(KEY_PAGEUP) else 0.0) - (1.0 if Input.is_physical_key_pressed(KEY_PAGEDOWN) else 0.0)
			var horiz := Vector2(move_x, move_z)
			if horiz.length_squared() > 1.0:
				horiz = horiz.normalized()
			_free_roam_pos.x = clampf(_free_roam_pos.x + horiz.x * free_roam_speed * delta, -70.0, 70.0)
			_free_roam_pos.z = clampf(_free_roam_pos.z + horiz.y * free_roam_speed * delta, -50.0, 55.0)
			_free_roam_pos.y = clampf(_free_roam_pos.y + move_y * free_roam_zoom_speed * delta, 5.0, 75.0)
			global_position = global_position.lerp(_free_roam_pos, pos_weight)
			var look_target := Vector3(_free_roam_pos.x, 0.0, _free_roam_pos.z - 10.0)
			var roam_basis: Basis = Transform3D(Basis.IDENTITY, _free_roam_pos).looking_at(look_target, Vector3.UP).basis
			_blend_basis(roam_basis, basis_weight)

		_:
			# CameraMode.PLAYER_BALL (exact legacy-compatible framing).
			if target == null or not is_instance_valid(target):
				return
			var focus_pos: Vector3 = target.global_position
			var target_zoom: float = 1.0
			if secondary_target != null and is_instance_valid(secondary_target):
				focus_pos = target.global_position.lerp(secondary_target.global_position, clampf(secondary_weight, 0.0, 1.0))
				if dynamic_zoom_enabled:
					var dx: float = target.global_position.x - secondary_target.global_position.x
					var dz: float = target.global_position.z - secondary_target.global_position.z
					var d: float = sqrt(dx * dx + dz * dz)
					var zoom_t: float = clampf((d - zoom_start_dist) / maxf(0.1, zoom_max_dist - zoom_start_dist), 0.0, 1.0)
					target_zoom = lerpf(1.0, maxf(1.0, max_zoom_scale), zoom_t)

			if _set_piece_focus_active and look_ahead_enabled:
				focus_pos = focus_pos.lerp(_set_piece_focus_pos, 0.45)
			elif look_ahead_enabled and is_instance_valid(ball_target):
				var bvel := Vector3.ZERO
				if ball_target is RigidBody3D:
					bvel = (ball_target as RigidBody3D).linear_velocity
				var lead_target := Vector3(
					clampf(bvel.x * velocity_lead_scale, -max_lead_x, max_lead_x),
					0.0,
					clampf(bvel.z * (velocity_lead_scale * 0.62), -max_lead_z, max_lead_z)
				)
				_smoothed_lead = _smoothed_lead.lerp(lead_target, 1.0 - exp(-3.5 * delta))
				focus_pos += _smoothed_lead
				var abs_bx: float = absf(ball_target.global_position.x)
				var zone_zoom: float = midfield_zoom_scale if abs_bx < 26.0 else lerpf(midfield_zoom_scale, box_zoom_scale, clampf((abs_bx - 26.0) / 14.0, 0.0, 1.0))
				target_zoom *= zone_zoom

			var zoom_weight: float = 1.0 - exp(-zoom_smooth_speed * delta)
			_current_zoom_scale = lerpf(_current_zoom_scale, target_zoom, zoom_weight)

			var clamped_x: float = clampf(focus_pos.x, -max_focus_x, max_focus_x)
			var clamped_z: float = clampf(focus_pos.z, -max_focus_z, max_focus_z)
			var desired_pos: Vector3 = Vector3(clamped_x, 0.0, clamped_z) + follow_offset * _current_zoom_scale
			global_position = global_position.lerp(desired_pos, pos_weight)
			if allow_pause_movement:
				_blend_basis(_fixed_basis, basis_weight)
			else:
				global_transform.basis = _fixed_basis


func _blend_basis(target_basis: Basis, weight: float) -> void:
	global_transform.basis = global_transform.basis.slerp(target_basis, weight).orthonormalized()
