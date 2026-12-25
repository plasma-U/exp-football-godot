extends RigidBody3D

signal dribble_touched(contact_world_pos: Vector3, push_dir: Vector3, touch_interval: float)
signal ball_received(contact_world_pos: Vector3, out_dir: Vector3, receive_speed: float)
signal kick_executed(contact_world_pos: Vector3, kick_dir: Vector3, kick_type: StringName, spin_vec: Vector3)

@export var player: Node3D
@export var ball_radius: float = 0.20
@export var spawn_position: Vector3 = Vector3(2.0, 0.20, 0.0)
@export var restitution: float = 0.6
@export var grass_friction: float = 0.5
@export var ground_rolling_decel: float = 2.0
@export var ground_drag_coeff: float = 0.22
@export var rest_speed_threshold: float = 0.08
@export var grounded_height_tolerance: float = 0.03
@export var grounded_max_vy: float = 0.35

@export var pitch_half_x: float = 20.0
@export var pitch_half_z: float = 12.5
@export var goal_mouth_half_z: float = 3.66
@export var goal_mouth_height: float = 2.44
@export var goal_back_x: float = 21.5

@export var touch_reach: float = 0.72
@export var touch_max_height: float = 0.85
@export var touch_min_player_speed: float = 0.25
@export var close_touch_ref_speed: float = 3.3
@export var jog_touch_ref_speed: float = 5.2
@export var sprint_touch_ref_speed: float = 8.0
@export var close_touch_interval: float = 0.21
@export var jog_touch_interval: float = 0.34
@export var sprint_touch_interval: float = 0.46
@export var close_touch_push_bonus: float = 1.0
@export var jog_touch_push_bonus: float = 1.9
@export var sprint_touch_push_bonus: float = 3.8
@export var cut_redirect_min: float = 0.35
@export var cut_align_threshold: float = 0.707

@export var receive_reach: float = 0.85
@export var receive_min_ball_speed: float = 4.0
@export var receive_approach_dot_min: float = 0.25
@export var receive_cooldown: float = 0.28
@export var receive_close_ratio_headon: float = 0.12
@export var receive_close_ratio_angled: float = 0.22
@export var receive_close_max_speed: float = 2.2
@export var receive_jog_ratio_headon: float = 0.42
@export var receive_jog_ratio_aligned: float = 0.54
@export var receive_jog_max_speed: float = 7.2
@export var receive_jog_redirect_weight: float = 0.55
@export var receive_sprint_speed_ratio: float = 0.72
@export var receive_sprint_min_bonus: float = 2.2
@export var receive_sprint_max_speed: float = 12.0

@export var player_capsule_radius: float = 0.35
@export var player_capsule_height: float = 1.8
@export var body_bounce: float = 0.20
@export var lob_landing_bounce_scale: float = 0.45
@export var lob_backspin_horiz_check: float = 0.60
@export var air_drag_coeff: float = 0.016
@export var magnus_coeff: float = 0.012
@export var air_spin_decay: float = 0.75
@export var ground_side_spin_decel: float = 6.0

var _reset_pending: bool = false
var _grounded: bool = false
var _touch_cooldown_timer: float = 0.0
var _kick_grace_timer: float = 0.0
var _pending_kick: bool = false
var _pending_kick_vel: Vector3 = Vector3.ZERO
var _pending_kick_ang_vel: Vector3 = Vector3.ZERO
var _pending_kick_is_lob: bool = false
var _pending_kick_cooldown: float = 0.28
var _pending_kick_type: StringName = &""
var _pending_serve: bool = false
var _pending_serve_pos: Vector3 = Vector3.ZERO
var _pending_serve_vel: Vector3 = Vector3.ZERO
var _pending_serve_ang_vel: Vector3 = Vector3.ZERO
var _pending_serve_is_lob: bool = false
var _lob_soft_bounce_armed: bool = false
var _lob_has_left_ground: bool = false
var _prev_vel_y: float = 0.0
var _prev_ball_pos: Vector3 = Vector3.ZERO
var _has_prev_ball_pos: bool = false

func _ready() -> void:
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp = 0.0
	can_sleep = false

	if physics_material_override == null:
		var mat := PhysicsMaterial.new()
		mat.bounce = restitution
		mat.friction = grass_friction
		physics_material_override = mat

func _physics_process(_delta: float) -> void:
	if Input.is_action_just_pressed("reset"):
		request_reset()

func request_reset() -> void:
	_reset_pending = true
	_touch_cooldown_timer = 0.0
	_kick_grace_timer = 0.0
	_pending_kick = false
	_pending_kick_vel = Vector3.ZERO
	_pending_kick_ang_vel = Vector3.ZERO
	_pending_kick_is_lob = false
	_pending_kick_type = &""
	_pending_serve = false
	_lob_soft_bounce_armed = false
	_lob_has_left_ground = false
	_prev_vel_y = 0.0
	_has_prev_ball_pos = false
	sleeping = false
	if player != null and player.has_method("reset_to_start"):
		player.call("reset_to_start")
	if get_parent() != null:
		var goal_zone: Node = get_parent().get_node_or_null("Goal/GoalZone")
		if goal_zone != null and goal_zone.has_method("reset_flash"):
			goal_zone.call("reset_flash", true)

func request_kick(dir: Vector3, horiz_speed: float, vertical_vel: float, is_lob: bool = false, cooldown: float = 0.28, initial_ang_vel: Vector3 = Vector3.ZERO, kick_type: StringName = &"") -> void:
	var flat_dir := Vector3(dir.x, 0.0, dir.z)
	if flat_dir.length_squared() < 0.0001:
		flat_dir = Vector3.RIGHT
	else:
		flat_dir = flat_dir.normalized()
	_pending_kick = true
	_pending_kick_vel = Vector3(flat_dir.x * horiz_speed, vertical_vel, flat_dir.z * horiz_speed)
	_pending_kick_ang_vel = initial_ang_vel
	_pending_kick_is_lob = is_lob
	_pending_kick_cooldown = maxf(0.0, cooldown)
	_pending_kick_type = kick_type if kick_type != &"" else (&"lob" if is_lob else &"kick")
	sleeping = false

func request_serve(spawn_pos: Vector3, launch_vel: Vector3, launch_ang_vel: Vector3 = Vector3.ZERO, is_lob: bool = false) -> void:
	_pending_serve = true
	_pending_serve_pos = spawn_pos
	_pending_serve_vel = launch_vel
	_pending_serve_ang_vel = launch_ang_vel
	_pending_serve_is_lob = is_lob
	sleeping = false

func get_ball_radius() -> float:
	return ball_radius

func is_lob_bounce_armed() -> bool:
	return _lob_soft_bounce_armed

func get_kick_grace_timer() -> float:
	return _kick_grace_timer

func is_grounded() -> bool:
	return _grounded

func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if _reset_pending:
		_reset_pending = false
		_touch_cooldown_timer = 0.0
		_kick_grace_timer = 0.0
		_pending_kick = false
		_pending_kick_vel = Vector3.ZERO
		_pending_kick_ang_vel = Vector3.ZERO
		_pending_kick_is_lob = false
		_pending_kick_type = &""
		_pending_serve = false
		_lob_soft_bounce_armed = false
		_lob_has_left_ground = false
		_prev_vel_y = 0.0
		_prev_ball_pos = spawn_position
		_has_prev_ball_pos = false
		state.transform = Transform3D(Basis.IDENTITY, spawn_position)
		state.linear_velocity = Vector3.ZERO
		state.angular_velocity = Vector3.ZERO
		_grounded = true
		reset_physics_interpolation()
		return

	if _pending_serve:
		_pending_serve = false
		_touch_cooldown_timer = 0.0
		_kick_grace_timer = 0.0
		_pending_kick = false
		_pending_kick_type = &""
		_lob_soft_bounce_armed = _pending_serve_is_lob
		_lob_has_left_ground = false
		_prev_vel_y = _pending_serve_vel.y
		_prev_ball_pos = _pending_serve_pos
		_has_prev_ball_pos = false
		state.transform = Transform3D(Basis.IDENTITY, _pending_serve_pos)
		state.linear_velocity = _pending_serve_vel
		state.angular_velocity = _pending_serve_ang_vel
		_grounded = _pending_serve_pos.y <= ball_radius + grounded_height_tolerance and absf(_pending_serve_vel.y) <= grounded_max_vy
		reset_physics_interpolation()
		return

	var pos: Vector3 = state.transform.origin
	var vel: Vector3 = state.linear_velocity
	var ang_vel: Vector3 = state.angular_velocity
	var dt: float = state.step

	# Keep ball contained within playable pitch while leaving goal mouth open.
	var min_x: float = -pitch_half_x + ball_radius
	var max_x: float = pitch_half_x - ball_radius
	var max_z: float = pitch_half_z - ball_radius
	var in_goal_mouth: bool = absf(pos.z) < goal_mouth_half_z and pos.y < goal_mouth_height

	if pos.x < min_x:
		pos.x = min_x
		if vel.x < 0.0:
			vel.x = -vel.x * restitution

	if pos.x <= pitch_half_x:
		if pos.z < -max_z:
			pos.z = -max_z
			if vel.z < 0.0:
				vel.z = -vel.z * restitution
		elif pos.z > max_z:
			pos.z = max_z
			if vel.z > 0.0:
				vel.z = -vel.z * restitution

	if pos.x > max_x:
		var already_in_goal: bool = _has_prev_ball_pos and _prev_ball_pos.x > pitch_half_x
		if in_goal_mouth or already_in_goal:
			var max_goal_x: float = goal_back_x - ball_radius
			var max_goal_z: float = goal_mouth_half_z - ball_radius
			var max_goal_y: float = goal_mouth_height - ball_radius

			# Floor guard inside goal interior where PitchFloor ends at x = pitch_half_x.
			if pos.y < ball_radius:
				pos.y = ball_radius
				if vel.y < 0.0:
					vel.y = -vel.y * restitution if absf(vel.y) >= 0.15 else 0.0

			if pos.x > max_goal_x:
				pos.x = max_goal_x
				if vel.x > 0.0:
					vel.x = -vel.x * restitution

			if pos.x > pitch_half_x:
				if pos.z < -max_goal_z:
					pos.z = -max_goal_z
					if vel.z < 0.0:
						vel.z = -vel.z * restitution
				elif pos.z > max_goal_z:
					pos.z = max_goal_z
					if vel.z > 0.0:
						vel.z = -vel.z * restitution
				if pos.y > max_goal_y:
					pos.y = max_goal_y
					if vel.y > 0.0:
						vel.y = -vel.y * restitution
		else:
			pos.x = max_x
			if vel.x > 0.0:
				vel.x = -vel.x * restitution

	# Soften only the first ground contact bounce after a lob kick.
	if _lob_soft_bounce_armed:
		if pos.y > ball_radius + 0.25:
			_lob_has_left_ground = true
		elif _lob_has_left_ground and pos.y <= ball_radius + 0.18 and _prev_vel_y < -0.5 and vel.y >= 0.0:
			if vel.y > 0.1:
				vel.y *= lob_landing_bounce_scale
			vel.x *= lob_backspin_horiz_check
			vel.z *= lob_backspin_horiz_check
			_lob_soft_bounce_armed = false
			_lob_has_left_ground = false

	# Apply rolling resistance only when grounded; quadratic aerodynamic drag in flight.
	_grounded = pos.y <= ball_radius + grounded_height_tolerance and absf(vel.y) <= grounded_max_vy
	if _grounded:
		var horiz := Vector2(vel.x, vel.z)
		var speed: float = horiz.length()
		if speed < rest_speed_threshold:
			vel.x = 0.0
			vel.z = 0.0
			ang_vel.x = 0.0
			ang_vel.z = 0.0
			ang_vel.y = move_toward(ang_vel.y, 0.0, ground_side_spin_decel * dt)
		else:
			var decel: float = ground_rolling_decel + ground_drag_coeff * speed
			var new_speed: float = maxf(0.0, speed - decel * dt)
			if new_speed < rest_speed_threshold:
				vel.x = 0.0
				vel.z = 0.0
				ang_vel.x = 0.0
				ang_vel.z = 0.0
			else:
				var scale: float = new_speed / speed
				vel.x *= scale
				vel.z *= scale
				ang_vel.x = vel.z / ball_radius
				ang_vel.z = -vel.x / ball_radius
			ang_vel.y = move_toward(ang_vel.y, 0.0, ground_side_spin_decel * dt)
	else:
		var air_speed: float = vel.length()
		if air_speed > 0.0001:
			if air_drag_coeff > 0.0:
				var drag_decel: float = air_drag_coeff * air_speed * air_speed
				var new_air_speed: float = maxf(0.0, air_speed - drag_decel * dt)
				vel *= new_air_speed / air_speed
			if magnus_coeff > 0.0 and ang_vel.length_squared() > 0.0001:
				var magnus_accel: Vector3 = magnus_coeff * ang_vel.cross(vel)
				vel += magnus_accel * dt
		if air_spin_decay > 0.0 and ang_vel.length_squared() > 0.0001:
			ang_vel *= exp(-air_spin_decay * dt)

	_touch_cooldown_timer = maxf(0.0, _touch_cooldown_timer - dt)
	_kick_grace_timer = maxf(0.0, _kick_grace_timer - dt)

	if _pending_kick:
		_pending_kick = false
		vel = _pending_kick_vel
		ang_vel = _pending_kick_ang_vel
		_lob_soft_bounce_armed = _pending_kick_is_lob
		_lob_has_left_ground = false
		_touch_cooldown_timer = _pending_kick_cooldown
		_kick_grace_timer = _pending_kick_cooldown
		_grounded = pos.y <= ball_radius + grounded_height_tolerance and absf(vel.y) <= grounded_max_vy
		var kick_dir_flat := Vector3(vel.x, 0.0, vel.z)
		if kick_dir_flat.length_squared() > 0.0001:
			kick_dir_flat = kick_dir_flat.normalized()
		else:
			kick_dir_flat = Vector3.RIGHT
		var kick_contact_pos: Vector3 = pos - kick_dir_flat * ball_radius
		var executed_kick_type: StringName = _pending_kick_type
		_pending_kick_type = &""
		kick_executed.emit(kick_contact_pos, kick_dir_flat, executed_kick_type, ang_vel)

	if _touch_cooldown_timer <= 0.0 and player is CharacterBody3D:
		var player_body: CharacterBody3D = player as CharacterBody3D
		var player_pos: Vector3 = player_body.global_position
		var rel_y: float = pos.y - player_pos.y
		if rel_y >= 0.0 and rel_y <= touch_max_height:
			var player_horiz_vel := Vector3(player_body.velocity.x, 0.0, player_body.velocity.z)
			var player_speed: float = player_horiz_vel.length()
			var to_ball_horiz := Vector3(pos.x - player_pos.x, 0.0, pos.z - player_pos.z)
			var horiz_dist: float = to_ball_horiz.length()
			var ball_horiz := Vector3(vel.x, 0.0, vel.z)
			var ball_speed: float = ball_horiz.length()

			var received_ball: bool = false
			if horiz_dist > 0.0001 and horiz_dist <= receive_reach and ball_speed >= receive_min_ball_speed:
				var ball_dir: Vector3 = ball_horiz / ball_speed
				var to_player_dir: Vector3 = -to_ball_horiz / horiz_dist
				var approach_dot: float = ball_dir.dot(to_player_dir)
				if approach_dot > receive_approach_dot_min:
					var is_close: bool = Input.is_action_pressed("close_control")
					var is_sprint: bool = not is_close and Input.is_action_pressed("sprint")
					var move_dir: Vector3 = player_horiz_vel / player_speed if player_speed >= touch_min_player_speed else Vector3.ZERO
					var player_fwd: Vector3 = player_body.global_transform.basis.x
					player_fwd.y = 0.0
					player_fwd = player_fwd.normalized() if player_fwd.length_squared() > 0.0001 else Vector3.RIGHT

					var out_dir: Vector3 = player_fwd
					var out_speed: float = 0.0
					if is_close or move_dir.length_squared() < 0.0001:
						var head_on: float = clampf(approach_dot, 0.0, 1.0)
						var cushion_ratio: float = lerpf(receive_close_ratio_angled, receive_close_ratio_headon, head_on)
						out_speed = clampf(ball_speed * cushion_ratio, 0.4, receive_close_max_speed)
						if move_dir.length_squared() < 0.0001:
							out_dir = player_fwd if ball_dir.dot(player_fwd) < 0.0 else ball_dir
						else:
							var blended_close: Vector3 = ball_dir.lerp(move_dir, 0.75)
							out_dir = blended_close.normalized() if blended_close.length_squared() > 0.0001 else move_dir
					elif is_sprint:
						out_speed = minf(maxf(ball_speed * receive_sprint_speed_ratio, player_speed + receive_sprint_min_bonus), receive_sprint_max_speed)
						out_dir = move_dir
					else:
						var travel_dot: float = ball_dir.dot(move_dir)
						var dir_align: float = clampf((travel_dot + 1.0) * 0.5, 0.0, 1.0)
						var jog_ratio: float = lerpf(receive_jog_ratio_headon, receive_jog_ratio_aligned, dir_align)
						out_speed = clampf(ball_speed * jog_ratio, 1.5, receive_jog_max_speed)
						if travel_dot < -0.5:
							out_dir = move_dir
						else:
							var blended_jog: Vector3 = ball_dir.lerp(move_dir, receive_jog_redirect_weight)
							out_dir = blended_jog.normalized() if blended_jog.length_squared() > 0.0001 else move_dir

					vel.x = out_dir.x * out_speed
					vel.z = out_dir.z * out_speed
					_touch_cooldown_timer = receive_cooldown
					received_ball = true
					var recv_contact_pos: Vector3 = pos - (to_ball_horiz / horiz_dist) * ball_radius
					ball_received.emit(recv_contact_pos, out_dir, out_speed)

			if not received_ball and player_speed >= touch_min_player_speed and horiz_dist <= touch_reach:
				var move_dir: Vector3 = player_horiz_vel / player_speed
				if horiz_dist <= 0.0001 or (to_ball_horiz / horiz_dist).dot(move_dir) > 0.1:
					var touch_interval: float = close_touch_interval
					var push_bonus: float = close_touch_push_bonus
					if player_speed <= jog_touch_ref_speed:
						var low_t: float = clampf(
							(player_speed - close_touch_ref_speed) / maxf(0.001, jog_touch_ref_speed - close_touch_ref_speed),
							0.0,
							1.0
						)
						touch_interval = lerpf(close_touch_interval, jog_touch_interval, low_t)
						push_bonus = lerpf(close_touch_push_bonus, jog_touch_push_bonus, low_t)
					else:
						var high_t: float = clampf(
							(player_speed - jog_touch_ref_speed) / maxf(0.001, sprint_touch_ref_speed - jog_touch_ref_speed),
							0.0,
							1.0
						)
						touch_interval = lerpf(jog_touch_interval, sprint_touch_interval, high_t)
						push_bonus = lerpf(jog_touch_push_bonus, sprint_touch_push_bonus, high_t)
					var target_speed: float = player_speed + push_bonus
					var along_speed: float = ball_horiz.dot(move_dir)
					if along_speed < target_speed:
						var desired_vel: Vector3 = move_dir * target_speed
						if ball_speed >= 0.5:
							var vel_align: float = (ball_horiz / ball_speed).dot(move_dir)
							if vel_align < cut_align_threshold:
								var redirect_t: float = clampf(vel_align / maxf(0.001, cut_align_threshold), 0.0, 1.0)
								var redirect_weight: float = lerpf(cut_redirect_min, 1.0, redirect_t)
								desired_vel = ball_horiz.lerp(desired_vel, redirect_weight)
						vel.x = desired_vel.x
						vel.z = desired_vel.z
						_touch_cooldown_timer = touch_interval
						var touch_contact_pos: Vector3 = pos - (to_ball_horiz / horiz_dist) * ball_radius if horiz_dist > 0.0001 else pos
						dribble_touched.emit(touch_contact_pos, move_dir, touch_interval)

	# Soft capsule-sphere depenetration & body-block resolver (keeps Player/Ball layers separated).
	if _kick_grace_timer <= 0.0 and player is CharacterBody3D:
		var player_body: CharacterBody3D = player as CharacterBody3D
		var player_pos: Vector3 = player_body.global_position
		var player_vel: Vector3 = player_body.velocity
		var min_dist: float = player_capsule_radius + ball_radius
		var seg_bottom_y: float = player_pos.y + player_capsule_radius
		var seg_top_y: float = player_pos.y + maxf(player_capsule_radius, player_capsule_height - player_capsule_radius)

		var resolved_contact: bool = false
		var contact_normal: Vector3 = Vector3.ZERO
		var contact_pos: Vector3 = pos

		# Guard against single-frame tunneling on fast incoming balls (skip on teleports).
		if _has_prev_ball_pos:
			var move_vec: Vector3 = pos - _prev_ball_pos
			var move_len: float = move_vec.length()
			var max_sweep_len: float = maxf(vel.length() * dt * 2.0, min_dist)
			if move_len > 0.0001 and move_len <= max_sweep_len:
				var d_xz := Vector2(move_vec.x, move_vec.z)
				var d_xz_len_sq: float = d_xz.length_squared()
				if d_xz_len_sq > 0.000001:
					var f_xz := Vector2(_prev_ball_pos.x - player_pos.x, _prev_ball_pos.z - player_pos.z)
					var t_closest: float = clampf(-f_xz.dot(d_xz) / d_xz_len_sq, 0.0, 1.0)
					if t_closest > 0.0:
						var closest_ball: Vector3 = _prev_ball_pos + move_vec * t_closest
						var c_ground: bool = closest_ball.y <= ball_radius + 0.05 and player_pos.y <= 0.1
						var c_axis_y: float = closest_ball.y if c_ground else clampf(closest_ball.y, seg_bottom_y, seg_top_y)
						var c_offset: Vector3 = closest_ball - Vector3(player_pos.x, c_axis_y, player_pos.z)
						var c_dist_sq: float = c_offset.length_squared()
						if c_dist_sq < min_dist * min_dist:
							var c_prev_xz := Vector2(_prev_ball_pos.x - player_pos.x, _prev_ball_pos.z - player_pos.z)
							var c_curr_xz := Vector2(pos.x - player_pos.x, pos.z - player_pos.z)
							var crossed_center: bool = c_prev_xz.dot(c_curr_xz) < 0.0 or (c_curr_xz.length_squared() >= min_dist * min_dist and c_prev_xz.length_squared() >= min_dist * min_dist)
							if crossed_center:
								var d_xz_len: float = sqrt(d_xz_len_sq)
								var perp_dist_sq: float = maxf(0.0, (f_xz + d_xz * t_closest).length_squared())
								var back_dist: float = sqrt(maxf(0.0, min_dist * min_dist - perp_dist_sq))
								var t_entry: float = maxf(0.0, t_closest - back_dist / d_xz_len)
								var entry_pos: Vector3 = _prev_ball_pos + move_vec * t_entry
								var e_ground: bool = entry_pos.y <= ball_radius + 0.05 and player_pos.y <= 0.1
								var e_axis_y: float = entry_pos.y if e_ground else clampf(entry_pos.y, seg_bottom_y, seg_top_y)
								var e_offset: Vector3 = entry_pos - Vector3(player_pos.x, e_axis_y, player_pos.z)
								if e_ground:
									e_offset.y = 0.0
								var e_len: float = e_offset.length()
								if e_len > 0.0001:
									contact_normal = e_offset / e_len
								else:
									var move_fb: Vector3 = -move_vec
									move_fb.y = 0.0
									contact_normal = move_fb.normalized() if move_fb.length_squared() > 0.0001 else Vector3.RIGHT
								contact_pos = Vector3(player_pos.x, e_axis_y, player_pos.z) + contact_normal * min_dist
								resolved_contact = true

		# Standard capsule-sphere depenetration check at current position.
		if not resolved_contact:
			var is_ground_contact: bool = pos.y <= ball_radius + 0.05 and player_pos.y <= 0.1
			var closest_y: float = pos.y if is_ground_contact else clampf(pos.y, seg_bottom_y, seg_top_y)
			var closest_pt := Vector3(player_pos.x, closest_y, player_pos.z)
			var offset: Vector3 = pos - closest_pt
			if is_ground_contact:
				offset.y = 0.0
			var dist: float = offset.length()
			if dist < min_dist:
				if dist > 0.0001:
					contact_normal = offset / dist
				else:
					var player_fwd: Vector3 = player_body.global_transform.basis.x
					player_fwd.y = 0.0
					contact_normal = player_fwd.normalized() if player_fwd.length_squared() > 0.0001 else Vector3.RIGHT
				contact_pos = closest_pt + contact_normal * min_dist
				resolved_contact = true

		if resolved_contact:
			pos = contact_pos
			if pos.y < ball_radius:
				pos.y = ball_radius
				if vel.y < 0.0:
					vel.y = 0.0
			var rel_vel: Vector3 = vel - player_vel
			var rel_dot: float = rel_vel.dot(contact_normal)
			if rel_dot < 0.0:
				vel -= (1.0 + body_bounce) * rel_dot * contact_normal

	_prev_vel_y = vel.y
	_prev_ball_pos = pos
	_has_prev_ball_pos = true

	state.transform = Transform3D(state.transform.basis, pos)
	state.linear_velocity = vel
	state.angular_velocity = ang_vel
