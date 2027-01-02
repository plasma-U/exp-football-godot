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
@export var zoom_smooth_speed: float = 3.2
@export var free_roam_speed: float = 28.0
@export var free_roam_zoom_speed: float = 22.0
@export var look_ahead_enabled: bool = false
@export var dynamic_broadcast_enabled: bool = false
@export var base_fov: float = 38.0
@export var box_fov: float = 33.0
@export var velocity_lead_scale: float = 0.26
@export var max_lead_x: float = 4.0
@export var max_lead_z: float = 1.8
@export var midfield_zoom_scale: float = 1.12
@export var box_zoom_scale: float = 0.94

var _fixed_basis: Basis
var _current_zoom_scale: float = 1.0
var _carrier_target: Node3D = null
var _free_roam_pos: Vector3 = Vector3(0.0, 28.0, 32.0)
var _smoothed_lead: Vector3 = Vector3.ZERO
var _set_piece_focus_active: bool = false
var _set_piece_focus_pos: Vector3 = Vector3.ZERO
var _shake_timer: float = 0.0
var _shake_duration: float = 0.2
var _shake_intensity: float = 0.0
var _shake_rng := RandomNumberGenerator.new()
var _celebration_active: bool = false
var _celebration_scorer: Node3D = null
var _penalty_cam_active: bool = false
var _penalty_taker: Node3D = null
var _penalty_goal_x: float = 52.5


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_fixed_basis = global_transform.basis
	_free_roam_pos = Vector3(global_position.x, clampf(global_position.y, 5.0, 75.0), global_position.z)
	_shake_rng.randomize()
	if dynamic_broadcast_enabled:
		base_fov = fov
	if allow_pause_movement:
		process_mode = Node.PROCESS_MODE_ALWAYS


func add_impact_shake(intensity: float = 0.35, duration: float = 0.22) -> void:
	if not dynamic_broadcast_enabled:
		return
	_shake_intensity = maxf(_shake_intensity, intensity)
	_shake_duration = maxf(0.05, duration)
	_shake_timer = maxf(_shake_timer, duration)


func start_goal_celebration(scorer: Node3D) -> void:
	_celebration_active = is_instance_valid(scorer)
	_celebration_scorer = scorer


func stop_goal_celebration() -> void:
	_celebration_active = false
	_celebration_scorer = null


func set_penalty_camera(active: bool, taker: Node3D = null, goal_x: float = 52.5) -> void:
	_penalty_cam_active = active and is_instance_valid(taker)
	_penalty_taker = taker
	_penalty_goal_x = goal_x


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


func _get_interp_pos(node: Node3D) -> Vector3:
	return node.get_global_transform_interpolated().origin


func _update_camera(delta: float) -> void:
	var pos_weight: float = 1.0 - exp(-smooth_speed * delta)
	var basis_weight: float = 1.0 - exp(-maxf(smooth_speed, 6.0) * delta)

	if dynamic_broadcast_enabled and _celebration_active and is_instance_valid(_celebration_scorer):
		var sc_pos: Vector3 = _get_interp_pos(_celebration_scorer)
		var celeb_offset := Vector3(0.0, 3.6, 8.2)
		var desired_celeb := Vector3(clampf(sc_pos.x, -46.0, 46.0), 0.0, clampf(sc_pos.z, -28.0, 28.0)) + celeb_offset
		global_position = global_position.lerp(desired_celeb, 1.0 - exp(-4.0 * delta))
		var celeb_look := sc_pos + Vector3(0.0, 1.25, 0.0)
		var celeb_basis: Basis = Transform3D(Basis.IDENTITY, global_position).looking_at(celeb_look, Vector3.UP).basis
		_blend_basis(celeb_basis, 1.0 - exp(-6.0 * delta))
		fov = lerpf(fov, 34.0, 1.0 - exp(-4.0 * delta))
		_apply_shake(delta)
		return

	if dynamic_broadcast_enabled and _penalty_cam_active and is_instance_valid(_penalty_taker):
		var t_pos: Vector3 = _get_interp_pos(_penalty_taker)
		var g_dir_x: float = 1.0 if _penalty_goal_x >= 0.0 else -1.0
		var pen_cam_pos := Vector3(t_pos.x - g_dir_x * 6.5, 2.35, t_pos.z + 0.55)
		global_position = global_position.lerp(pen_cam_pos, 1.0 - exp(-6.5 * delta))
		var pen_look := Vector3(_penalty_goal_x, 1.15, 0.0)
		var pen_basis: Basis = Transform3D(Basis.IDENTITY, global_position).looking_at(pen_look, Vector3.UP).basis
		_blend_basis(pen_basis, 1.0 - exp(-7.0 * delta))
		fov = lerpf(fov, 44.0, 1.0 - exp(-5.0 * delta))
		_apply_shake(delta)
		return

	match camera_mode:
		CameraMode.BALL_TV:
			var tv_focus: Node3D = ball_target if is_instance_valid(ball_target) else target
			if tv_focus == null or not is_instance_valid(tv_focus):
				return
			var tv_pos: Vector3 = _get_interp_pos(tv_focus)
			var cx: float = clampf(tv_pos.x, -max_focus_x, max_focus_x)
			var cz: float = clampf(tv_pos.z, -max_focus_z, max_focus_z)
			var desired_tv := Vector3(cx, 0.0, cz) + tv_follow_offset
			global_position = global_position.lerp(desired_tv, pos_weight)
			if dynamic_broadcast_enabled:
				var tv_look := Vector3(clampf(tv_pos.x, -48.0, 48.0), 0.3, clampf(tv_pos.z, -30.0, 30.0))
				var tv_basis: Basis = Transform3D(Basis.IDENTITY, global_position).looking_at(tv_look, Vector3.UP).basis
				_blend_basis(_fixed_basis.slerp(tv_basis, 0.22).orthonormalized(), basis_weight)
				var abs_tx: float = absf(tv_pos.x)
				var target_fov_tv: float = lerpf(base_fov, box_fov, clampf((abs_tx - 30.0) / 16.0, 0.0, 1.0))
				fov = lerpf(fov, target_fov_tv, 1.0 - exp(-3.5 * delta))
			else:
				_blend_basis(_fixed_basis, basis_weight)

		CameraMode.TACTICAL_TOPDOWN:
			global_position = global_position.lerp(tactical_position, pos_weight)
			var tac_basis: Basis = Transform3D(Basis.IDENTITY, tactical_position).looking_at(Vector3.ZERO, Vector3.UP).basis
			_blend_basis(tac_basis, basis_weight)

		CameraMode.FOLLOW_CARRIER:
			var c_focus: Node3D = _carrier_target if is_instance_valid(_carrier_target) else (ball_target if is_instance_valid(ball_target) else target)
			if c_focus == null or not is_instance_valid(c_focus):
				return
			var c_pos: Vector3 = _get_interp_pos(c_focus)
			var cx: float = clampf(c_pos.x, -max_focus_x, max_focus_x)
			var cz: float = clampf(c_pos.z, -max_focus_z, max_focus_z)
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
			var tgt_pos: Vector3 = _get_interp_pos(target)
			var focus_pos: Vector3 = tgt_pos
			var target_zoom: float = 1.0
			if secondary_target != null and is_instance_valid(secondary_target):
				var sec_pos: Vector3 = _get_interp_pos(secondary_target)
				focus_pos = tgt_pos.lerp(sec_pos, clampf(secondary_weight, 0.0, 1.0))
				if dynamic_zoom_enabled:
					var dx: float = tgt_pos.x - sec_pos.x
					var dz: float = tgt_pos.z - sec_pos.z
					var d: float = sqrt(dx * dx + dz * dz)
					var zoom_t: float = clampf((d - zoom_start_dist) / maxf(0.1, zoom_max_dist - zoom_start_dist), 0.0, 1.0)
					target_zoom = lerpf(1.0, maxf(1.0, max_zoom_scale), zoom_t)

			var b_interp_pos: Vector3 = _get_interp_pos(ball_target) if is_instance_valid(ball_target) else focus_pos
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
				var abs_bx: float = absf(b_interp_pos.x)
				var zone_zoom: float = midfield_zoom_scale if abs_bx < 26.0 else lerpf(midfield_zoom_scale, box_zoom_scale, clampf((abs_bx - 26.0) / 14.0, 0.0, 1.0))
				target_zoom *= zone_zoom

			var zoom_weight: float = 1.0 - exp(-zoom_smooth_speed * delta)
			_current_zoom_scale = lerpf(_current_zoom_scale, target_zoom, zoom_weight)

			var clamped_x: float = clampf(focus_pos.x, -max_focus_x, max_focus_x)
			var clamped_z: float = clampf(focus_pos.z, -max_focus_z, max_focus_z)
			var desired_pos: Vector3 = Vector3(clamped_x, 0.0, clamped_z) + follow_offset * _current_zoom_scale
			global_position = global_position.lerp(desired_pos, pos_weight)
			if dynamic_broadcast_enabled:
				var pan_look := Vector3(clampf(focus_pos.x, -48.0, 48.0), 0.35, clampf(focus_pos.z, -30.0, 30.0))
				var dyn_basis: Basis = Transform3D(Basis.IDENTITY, global_position).looking_at(pan_look, Vector3.UP).basis
				_blend_basis(_fixed_basis.slerp(dyn_basis, 0.18).orthonormalized(), basis_weight)
				var abs_fx: float = absf(b_interp_pos.x) if is_instance_valid(ball_target) else absf(focus_pos.x)
				var target_fov: float = lerpf(base_fov, box_fov, clampf((abs_fx - 30.0) / 16.0, 0.0, 1.0))
				fov = lerpf(fov, target_fov, 1.0 - exp(-3.5 * delta))
			elif allow_pause_movement:
				_blend_basis(_fixed_basis, basis_weight)
			else:
				global_transform.basis = _fixed_basis

	if dynamic_broadcast_enabled:
		_apply_shake(delta)


func _apply_shake(delta: float) -> void:
	if _shake_timer <= 0.0:
		h_offset = lerpf(h_offset, 0.0, clampf(delta * 16.0, 0.0, 1.0))
		v_offset = lerpf(v_offset, 0.0, clampf(delta * 16.0, 0.0, 1.0))
		_shake_intensity = 0.0
		return
	_shake_timer = maxf(0.0, _shake_timer - delta)
	var decay: float = _shake_timer / maxf(0.01, _shake_duration)
	h_offset = _shake_rng.randf_range(-1.0, 1.0) * _shake_intensity * decay
	v_offset = _shake_rng.randf_range(-1.0, 1.0) * _shake_intensity * decay


func _blend_basis(target_basis: Basis, weight: float) -> void:
	global_transform.basis = global_transform.basis.slerp(target_basis, weight).orthonormalized()
