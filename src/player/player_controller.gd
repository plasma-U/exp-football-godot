extends CharacterBody3D

signal standing_tackle_started(lunge_dir: Vector3)
signal slide_tackle_started(dir: Vector3)
signal skill_move_started(skill_name: StringName, side: StringName)
signal tackle_staggered(duration: float)
signal shoulder_barge_started(side: StringName)
signal foul_committed(offender: Node3D, victim: Node3D, foul_pos: Vector3, is_slide: bool)

@export var jog_speed: float = 5.2
@export var jog_accel: float = 18.0
@export var jog_decel: float = 16.0
@export var jog_turn_rate_high: float = 7.5

@export var sprint_speed: float = 8.0
@export var sprint_accel: float = 15.0
@export var sprint_decel: float = 11.5
@export var sprint_turn_rate_high: float = 4.6

@export var close_control_speed: float = 3.3
@export var close_control_accel: float = 24.0
@export var close_control_decel: float = 26.0
@export var close_control_turn_rate_high: float = 14.0

@export var turn_brake_factor: float = 0.55
@export var turn_rate_low_speed: float = 16.0
@export var facing_turn_speed: float = 14.0
@export var max_facing_turn_rate_rad: float = 9.0
@export var close_control_facing_min_dist: float = 0.05
@export var aim_reticle_path: NodePath
@export var ball_path: NodePath
@export var pass_target_paths: Array[NodePath] = []
@export var pitch_half_extents: Vector2 = Vector2(20.0, 12.5)
@export var body_radius: float = 0.35
@export var spawn_position: Vector3 = Vector3.ZERO
@export var spawn_yaw_rad: float = 0.0
@export var opponent_path: NodePath
@export var tackle_reach: float = 1.45
@export var tackle_max_height: float = 0.85
@export var tackle_cone_cos: float = 0.25
@export var tackle_lunge_speed: float = 6.8
@export var tackle_active_duration: float = 0.16
@export var tackle_hit_push_speed: float = 6.2
@export var tackle_victim_lockout: float = 0.45
@export var tackle_victim_stagger: float = 0.38
@export var tackle_hit_cooldown: float = 0.22
@export var tackle_miss_recovery_duration: float = 0.45
@export var tackle_miss_cooldown: float = 0.35
@export var tackle_miss_speed_scale: float = 0.40
@export var stagger_speed_scale: float = 0.45
@export var tackle_possess_opponent_dist: float = 1.35
@export var tackle_contest_opponent_dist: float = 1.55
@export var slide_tackle_duration: float = 0.48
@export var slide_tackle_getup_duration: float = 0.18
@export var slide_tackle_cooldown: float = 0.95
@export var slide_tackle_reach: float = 1.55
@export var slide_tackle_burst_speed: float = 9.2
@export var slide_tackle_hit_push_speed: float = 8.0
@export var skill_move_cooldown: float = 0.50
@export var shoulder_barge_cooldown: float = 0.75

@export var stamina_enabled: bool = true
@export var sprint_drain_rate: float = 0.095
@export var jog_regen_rate: float = 0.07
@export var idle_regen_rate: float = 0.16
@export var low_stamina_threshold: float = 0.25

@export var kick_charge_duration: float = 0.72
@export var kick_reach: float = 1.15
@export var kick_max_height: float = 0.95
@export var header_max_height: float = 2.25
@export var post_kick_cooldown: float = 0.28
@export var kick_buffer_duration: float = 0.28
@export var kick_min_aim_dist: float = 0.05
@export var kick_face_align_duration: float = 0.22

@export var charge_bar_base_y: float = 2.05
@export var charge_bar_max_height: float = 1.0
@export var charge_color_low: Color = Color(1.0, 0.92, 0.12, 1.0)
@export var charge_color_mid: Color = Color(1.0, 0.52, 0.08, 1.0)
@export var charge_color_high: Color = Color(0.95, 0.14, 0.12, 1.0)

@export var pass_min_speed: float = 8.5
@export var pass_max_speed: float = 17.5
@export var pass_assist_cone_deg: float = 14.0
@export var pass_assist_blend: float = 0.5

@export var shot_min_speed: float = 12.0
@export var shot_max_speed: float = 25.0
@export var shot_min_vy: float = 0.6
@export var shot_max_vy: float = 7.4
@export var shot_assist_cone_deg: float = 14.0
@export var shot_assist_blend: float = 0.5
@export var goal_mouth_x: float = 20.0
@export var goal_assist_half_z: float = 2.9

@export var lob_min_speed: float = 6.0
@export var lob_max_speed: float = 11.5
@export var lob_min_vy: float = 7.2
@export var lob_max_vy: float = 10.6

@export var shot_curl_spin_min: float = 16.0
@export var shot_curl_spin_max: float = 26.0
@export var lob_curl_spin_min: float = 8.0
@export var lob_curl_spin_max: float = 13.0
@export var pass_curl_spin_min: float = 12.0
@export var pass_curl_spin_max: float = 18.0

@export var shot_topspin_min: float = 6.0
@export var shot_topspin_max: float = 22.0
@export var lob_backspin_min: float = 14.0
@export var lob_backspin_max: float = 26.0

@export var color_jog: Color = Color(0.12, 0.38, 0.85, 1.0)
@export var color_sprint: Color = Color(0.18, 0.78, 0.96, 1.0)
@export var color_close_control: Color = Color(0.06, 0.18, 0.42, 1.0)

var _body_mat: StandardMaterial3D
var _coast_decel: float = 16.0
var _aim_reticle: Node3D
var _ball: RigidBody3D
var _opponent: CharacterBody3D = null
var _nearby_opponents: Array[CharacterBody3D] = []
var _charge_bar: MeshInstance3D
var _charge_bar_mat: StandardMaterial3D
var _pass_targets: Array[Node3D] = []

var _stamina: float = 1.0
var _tackle_foul_emitted: bool = false
var _slide_foul_emitted: bool = false

var _active_kick_action: StringName = &""
var _kick_charge: float = 0.0
var _buffered_kick_type: StringName = &""
var _buffered_kick_charge: float = 0.0
var _buffered_kick_spin: float = 0.0
var _buffered_kick_timer: float = 0.0
var _tackle_active_timer: float = 0.0
var _tackle_recovery_timer: float = 0.0
var _tackle_cooldown_timer: float = 0.0
var _stagger_timer: float = 0.0
var _tackle_hit_ball: bool = false
var _tackle_suppress_kick_hold: bool = false
var _tackle_dir: Vector3 = Vector3.RIGHT
var _slide_active_timer: float = 0.0
var _slide_cooldown_timer: float = 0.0
var _slide_hit_ball: bool = false
var _slide_dir: Vector3 = Vector3.RIGHT
var _skill_cooldown_timer: float = 0.0
var _skill_alt_side: StringName = &"R"
var _barge_cooldown_timer: float = 0.0
var _kick_face_dir: Vector3 = Vector3.ZERO
var _kick_face_timer: float = 0.0

func _ready() -> void:
	_coast_decel = jog_decel
	if not aim_reticle_path.is_empty():
		_aim_reticle = get_node_or_null(aim_reticle_path) as Node3D
	elif get_parent() != null:
		_aim_reticle = get_parent().get_node_or_null("AimReticle") as Node3D
	if not ball_path.is_empty():
		_ball = get_node_or_null(ball_path) as RigidBody3D
	elif get_parent() != null:
		_ball = get_parent().get_node_or_null("Ball") as RigidBody3D
	if not opponent_path.is_empty():
		_opponent = get_node_or_null(opponent_path) as CharacterBody3D
	elif get_parent() != null:
		_opponent = get_parent().get_node_or_null("Opponent") as CharacterBody3D
	_resolve_pass_targets()
	var body_mesh: MeshInstance3D = get_node_or_null("BodyMesh") as MeshInstance3D
	if body_mesh != null:
		var source_mat: Material = body_mesh.get_active_material(0)
		if source_mat is StandardMaterial3D:
			_body_mat = (source_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
			body_mesh.material_override = _body_mat
			_body_mat.albedo_color = color_jog
	_charge_bar = get_node_or_null("ChargeBar") as MeshInstance3D
	if _charge_bar != null:
		var bar_source: Material = _charge_bar.get_active_material(0)
		if bar_source is StandardMaterial3D:
			_charge_bar_mat = (bar_source as StandardMaterial3D).duplicate() as StandardMaterial3D
			_charge_bar.material_override = _charge_bar_mat
		_charge_bar.visible = false

func _physics_process(delta: float) -> void:
	_tackle_cooldown_timer = maxf(0.0, _tackle_cooldown_timer - delta)
	_tackle_recovery_timer = maxf(0.0, _tackle_recovery_timer - delta)
	_slide_cooldown_timer = maxf(0.0, _slide_cooldown_timer - delta)
	_skill_cooldown_timer = maxf(0.0, _skill_cooldown_timer - delta)
	_barge_cooldown_timer = maxf(0.0, _barge_cooldown_timer - delta)
	_stagger_timer = maxf(0.0, _stagger_timer - delta)
	_kick_face_timer = maxf(0.0, _kick_face_timer - delta)

	if _slide_active_timer > 0.0:
		var s_ratio: float = clampf(_slide_active_timer / maxf(0.01, slide_tackle_duration), 0.0, 1.0)
		var slide_speed: float = slide_tackle_burst_speed * lerpf(0.20, 1.0, s_ratio * s_ratio)
		if _slide_hit_ball:
			slide_speed = minf(slide_speed, lerpf(1.0, 3.6, s_ratio))
		velocity = Vector3(_slide_dir.x * slide_speed, 0.0, _slide_dir.z * slide_speed)
		move_and_slide()
		var s_max_x: float = pitch_half_extents.x - body_radius
		var s_max_z: float = pitch_half_extents.y - body_radius
		_depenetrate_from_opponent(s_max_x, s_max_z)
		var s_clamped_x: float = clampf(position.x, -s_max_x, s_max_x)
		var s_clamped_z: float = clampf(position.z, -s_max_z, s_max_z)
		if s_clamped_x != position.x:
			velocity.x = 0.0
		if s_clamped_z != position.z:
			velocity.z = 0.0
		position = Vector3(s_clamped_x, 0.0, s_clamped_z)
		var slide_yaw: float = atan2(-_slide_dir.z, _slide_dir.x)
		var slide_diff: float = angle_difference(rotation.y, slide_yaw)
		var slide_max_step: float = minf(max_facing_turn_rate_rad, 9.5) * delta
		var slide_step: float = clampf(slide_diff * (1.0 - exp(-facing_turn_speed * delta)), -slide_max_step, slide_max_step)
		rotation.y = wrapf(rotation.y + slide_step, -PI, PI)
		_check_slide_tackle_hit()
		_slide_active_timer = maxf(0.0, _slide_active_timer - delta)
		if _slide_active_timer <= 0.0:
			_tackle_recovery_timer = maxf(_tackle_recovery_timer, slide_tackle_getup_duration)
		return

	if _tackle_active_timer > 0.0:
		var t_ratio: float = clampf(_tackle_active_timer / maxf(0.01, tackle_active_duration), 0.0, 1.0)
		var lunge_speed: float = tackle_lunge_speed * lerpf(0.65, 1.0, t_ratio)
		if _tackle_hit_ball:
			lunge_speed = minf(lunge_speed, 0.8)
		velocity = Vector3(_tackle_dir.x * lunge_speed, 0.0, _tackle_dir.z * lunge_speed)
		move_and_slide()
		var t_max_x: float = pitch_half_extents.x - body_radius
		var t_max_z: float = pitch_half_extents.y - body_radius
		_depenetrate_from_opponent(t_max_x, t_max_z)
		var t_clamped_x: float = clampf(position.x, -t_max_x, t_max_x)
		var t_clamped_z: float = clampf(position.z, -t_max_z, t_max_z)
		if t_clamped_x != position.x:
			velocity.x = 0.0
		if t_clamped_z != position.z:
			velocity.z = 0.0
		position = Vector3(t_clamped_x, 0.0, t_clamped_z)
		var tackle_yaw: float = atan2(-_tackle_dir.z, _tackle_dir.x)
		var tackle_diff: float = angle_difference(rotation.y, tackle_yaw)
		var tackle_max_step: float = minf(max_facing_turn_rate_rad, 9.5) * delta
		var tackle_step: float = clampf(tackle_diff * (1.0 - exp(-facing_turn_speed * delta)), -tackle_max_step, tackle_max_step)
		rotation.y = wrapf(rotation.y + tackle_step, -PI, PI)
		_check_tackle_hit()
		_tackle_active_timer = maxf(0.0, _tackle_active_timer - delta)
		if _tackle_active_timer <= 0.0 and not _tackle_hit_ball:
			_tackle_recovery_timer = tackle_miss_recovery_duration
			_tackle_cooldown_timer = tackle_miss_recovery_duration + tackle_miss_cooldown
		return

	if Input.is_action_just_pressed("slide_tackle") and try_slide_tackle():
		return
	if Input.is_action_just_pressed("skill_move"):
		try_skill_move()

	var is_close: bool = is_close_control_active()
	var is_sprint: bool = is_sprint_active()

	var active_speed: float = jog_speed
	var active_accel: float = jog_accel
	var active_decel: float = jog_decel
	var active_turn_high: float = jog_turn_rate_high
	var active_color: Color = color_jog

	if is_close:
		active_speed = close_control_speed
		active_accel = close_control_accel
		active_decel = close_control_decel
		active_turn_high = close_control_turn_rate_high
		active_color = color_close_control
	elif is_sprint:
		active_speed = sprint_speed
		if stamina_enabled and _stamina < low_stamina_threshold:
			var stam_t: float = clampf(_stamina / maxf(0.01, low_stamina_threshold), 0.0, 1.0)
			active_speed = lerpf(jog_speed * 1.05, sprint_speed, stam_t)
		active_accel = sprint_accel
		active_decel = sprint_decel
		active_turn_high = sprint_turn_rate_high
		active_color = color_sprint

	if _tackle_recovery_timer > 0.0:
		active_speed *= tackle_miss_speed_scale
	elif _stagger_timer > 0.0:
		active_speed *= stagger_speed_scale

	if _body_mat != null and _body_mat.albedo_color != active_color:
		_body_mat.albedo_color = active_color

	var input_vec: Vector2 = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var desired_dir: Vector3 = Vector3(input_vec.x, 0.0, input_vec.y)
	if desired_dir.length_squared() > 1.0:
		desired_dir = desired_dir.normalized()

	var horiz_vel: Vector3 = Vector3(velocity.x, 0.0, velocity.z)
	var speed: float = horiz_vel.length()

	if desired_dir.length_squared() < 0.0001:
		var stop_decel: float = active_decel if (is_close or is_sprint) else _coast_decel
		horiz_vel = horiz_vel.move_toward(Vector3.ZERO, stop_decel * delta)
	elif speed < 0.25:
		_coast_decel = active_decel
		horiz_vel = horiz_vel.move_toward(desired_dir * active_speed, active_accel * delta)
	else:
		_coast_decel = active_decel
		var cur_dir: Vector3 = horiz_vel / speed
		var alignment: float = cur_dir.dot(desired_dir)
		var angle_diff: float = cur_dir.angle_to(desired_dir)
		var speed_ratio: float = clampf(speed / active_speed, 0.0, 1.0)

		if alignment < -0.5:
			var brake_rate: float = active_decel * (1.0 + turn_brake_factor)
			if speed >= 0.8:
				var pivot_rate: float = 16.0 * delta
				var turn_sign: float = 1.0 if cur_dir.cross(desired_dir).y >= 0.0 else -1.0
				var rot_t: float = minf(1.0, pivot_rate / maxf(0.0001, angle_diff))
				var new_dir: Vector3 = cur_dir.rotated(Vector3.UP, turn_sign * angle_diff * rot_t).normalized()
				var pivot_floor: float = minf(active_speed * 0.55, 2.8)
				var new_speed: float = maxf(pivot_floor, speed - brake_rate * delta)
				horiz_vel = new_dir * new_speed
				if is_instance_valid(_ball) and _ball.has_method("request_cutback_touch"):
					_ball.call("request_cutback_touch", self, desired_dir, clampf(speed * 0.80, 4.5, 6.2))
			else:
				horiz_vel = horiz_vel.move_toward(desired_dir * active_speed, brake_rate * delta)
		else:
			var max_turn: float = lerpf(turn_rate_low_speed, active_turn_high, speed_ratio) * delta
			var new_dir: Vector3 = cur_dir
			if angle_diff > 0.0001:
				var rot_t: float = minf(1.0, max_turn / angle_diff)
				var turn_sign: float = 1.0 if cur_dir.cross(desired_dir).y >= 0.0 else -1.0
				new_dir = cur_dir.rotated(Vector3.UP, turn_sign * angle_diff * rot_t).normalized()

			var cut_factor: float = clampf(angle_diff / (PI * 0.5), 0.0, 1.0)
			var target_speed: float = active_speed * (1.0 - turn_brake_factor * 0.45 * cut_factor * speed_ratio)
			var speed_rate: float = active_accel if target_speed >= speed else active_decel
			var new_speed: float = move_toward(speed, target_speed, speed_rate * delta)
			horiz_vel = new_dir * new_speed

	velocity = Vector3(horiz_vel.x, 0.0, horiz_vel.z)
	move_and_slide()

	if stamina_enabled:
		var post_speed: float = Vector2(velocity.x, velocity.z).length()
		if is_sprint and post_speed > 5.5:
			_stamina = maxf(0.0, _stamina - sprint_drain_rate * delta)
		elif post_speed < 0.8:
			_stamina = minf(1.0, _stamina + idle_regen_rate * delta)
		else:
			_stamina = minf(1.0, _stamina + jog_regen_rate * delta)

	var max_x: float = pitch_half_extents.x - body_radius
	var max_z: float = pitch_half_extents.y - body_radius
	_depenetrate_from_opponent(max_x, max_z)
	var clamped_x: float = clampf(position.x, -max_x, max_x)
	var clamped_z: float = clampf(position.z, -max_z, max_z)
	if clamped_x != position.x:
		velocity.x = 0.0
	if clamped_z != position.z:
		velocity.z = 0.0
	position = Vector3(clamped_x, 0.0, clamped_z)

	var has_face_dir: bool = false
	var face_dir: Vector3 = Vector3.ZERO
	if is_close and _aim_reticle != null:
		var reticle_world_var: Variant = _aim_reticle.get("aim_world_position")
		var reticle_pos: Vector3 = reticle_world_var as Vector3 if reticle_world_var is Vector3 else _aim_reticle.global_position
		var to_reticle := Vector3(reticle_pos.x - global_position.x, 0.0, reticle_pos.z - global_position.z)
		if to_reticle.length() >= close_control_facing_min_dist:
			face_dir = to_reticle
			has_face_dir = true
	elif _kick_face_timer > 0.0 and _kick_face_dir.length_squared() > 0.001:
		face_dir = _kick_face_dir
		has_face_dir = true
	else:
		face_dir = desired_dir if desired_dir.length_squared() >= 0.0001 else Vector3(velocity.x, 0.0, velocity.z)
		has_face_dir = face_dir.length_squared() > 0.001

	if has_face_dir:
		# Visual facing marker protrudes along local +X.
		var target_yaw: float = atan2(-face_dir.z, face_dir.x)
		var yaw_weight: float = 1.0 - exp(-facing_turn_speed * delta)
		var diff: float = angle_difference(rotation.y, target_yaw)
		var exp_step: float = diff * yaw_weight
		var max_step: float = max_facing_turn_rate_rad * delta
		rotation.y = wrapf(rotation.y + clampf(exp_step, -max_step, max_step), -PI, PI)

	_update_kick_input(delta)

func get_speed_band() -> StringName:
	if Input.is_action_pressed("close_control"):
		return &"close_control"
	if Input.is_action_pressed("sprint"):
		return &"sprint"
	return &"jog"

func get_locomotion_velocity() -> Vector3:
	return Vector3(velocity.x, 0.0, velocity.z)

func get_facing_direction() -> Vector3:
	var fwd: Vector3 = global_transform.basis.x
	fwd.y = 0.0
	return fwd.normalized() if fwd.length_squared() > 0.0001 else Vector3.RIGHT

func get_kick_charge() -> float:
	return _kick_charge

func is_charging_kick() -> bool:
	return _active_kick_action != &""

func get_active_kick_type() -> StringName:
	return _action_to_kick_type(_active_kick_action)

func has_buffered_kick() -> bool:
	return _buffered_kick_type != &""

func get_buffered_kick_type() -> StringName:
	return _buffered_kick_type

func is_ball_in_kick_reach() -> bool:
	if _ball == null:
		return false
	var ball_pos: Vector3 = _ball.global_position
	var rel_y: float = ball_pos.y - global_position.y
	if rel_y < 0.0:
		return false
	var is_aerial_header: bool = rel_y >= 1.35 and rel_y <= header_max_height
	var is_lob_ball: bool = _ball.has_method("is_lob_bounce_armed") and bool(_ball.call("is_lob_bounce_armed")) and rel_y <= header_max_height
	if rel_y > kick_max_height and not is_aerial_header and not is_lob_ball:
		return false
	var to_ball_horiz := Vector2(ball_pos.x - global_position.x, ball_pos.z - global_position.z)
	return to_ball_horiz.length() <= kick_reach

func set_opponent(node: CharacterBody3D) -> void:
	_opponent = node

func set_nearby_opponents(opps: Array[CharacterBody3D]) -> void:
	_nearby_opponents.clear()
	for o: CharacterBody3D in opps:
		if is_instance_valid(o) and o != self:
			_nearby_opponents.append(o)

func get_stamina() -> float:
	return _stamina

func set_pass_targets(targets: Array[Node3D]) -> void:
	_pass_targets.clear()
	for target: Node3D in targets:
		if target != null and is_instance_valid(target):
			_pass_targets.append(target)

func is_close_control_active() -> bool:
	return Input.is_action_pressed("close_control")

func is_sprint_active() -> bool:
	return not is_close_control_active() and Input.is_action_pressed("sprint")

func is_tackling() -> bool:
	return _tackle_active_timer > 0.0

func is_sliding() -> bool:
	return _slide_active_timer > 0.0

func is_tackle_recovering() -> bool:
	return _tackle_recovery_timer > 0.0

func is_staggered() -> bool:
	return _stagger_timer > 0.0

func can_start_tackle() -> bool:
	return _tackle_active_timer <= 0.0 and _slide_active_timer <= 0.0 and _tackle_recovery_timer <= 0.0 and _tackle_cooldown_timer <= 0.0 and _stagger_timer <= 0.0

func should_tackle_instead_of_kick() -> bool:
	if _opponent == null or not is_instance_valid(_opponent) or _ball == null or not can_start_tackle() or is_charging_kick():
		return false
	var p_dx: float = _ball.global_position.x - global_position.x
	var p_dz: float = _ball.global_position.z - global_position.z
	var p_dist: float = sqrt(p_dx * p_dx + p_dz * p_dz)
	var o_dx: float = _ball.global_position.x - _opponent.global_position.x
	var o_dz: float = _ball.global_position.z - _opponent.global_position.z
	var o_dist: float = sqrt(o_dx * o_dx + o_dz * o_dz)
	var last_actor: Node3D = _ball.call("get_last_touch_actor") as Node3D if _ball.has_method("get_last_touch_actor") else null
	var poss_actor: Node3D = _ball.call("get_possession_actor") as Node3D if _ball.has_method("get_possession_actor") else null
	if poss_actor == _opponent and o_dist <= tackle_possess_opponent_dist:
		return true
	if last_actor == _opponent and o_dist <= tackle_possess_opponent_dist and p_dist > 0.65:
		return true
	if o_dist <= tackle_contest_opponent_dist and o_dist + 0.15 < p_dist and p_dist <= tackle_reach + 0.65:
		return true
	return false

func try_standing_tackle() -> bool:
	if not can_start_tackle():
		return false
	var dir: Vector3 = Vector3.ZERO
	if _ball != null:
		var to_ball := Vector3(_ball.global_position.x - global_position.x, 0.0, _ball.global_position.z - global_position.z)
		var dist: float = to_ball.length()
		if dist <= tackle_reach + 1.2 and dist >= 0.01:
			dir = to_ball / dist
	if dir.length_squared() < 0.0001:
		dir = _get_manual_kick_dir(global_position)
	_active_kick_action = &""
	_kick_charge = 0.0
	_clear_kick_buffer()
	_tackle_suppress_kick_hold = true
	_tackle_active_timer = tackle_active_duration
	_tackle_hit_ball = false
	_tackle_foul_emitted = false
	_tackle_dir = dir
	_update_charge_bar()
	var tackle_yaw: float = atan2(-_tackle_dir.z, _tackle_dir.x)
	var tackle_max_step: float = minf(max_facing_turn_rate_rad, 9.5) * get_physics_process_delta_time()
	rotation.y = wrapf(rotation.y + clampf(angle_difference(rotation.y, tackle_yaw), -tackle_max_step, tackle_max_step), -PI, PI)
	standing_tackle_started.emit(_tackle_dir)
	_check_tackle_hit()
	return true

func try_slide_tackle() -> bool:
	if _tackle_active_timer > 0.0 or _slide_active_timer > 0.0 or _tackle_recovery_timer > 0.0 or _stagger_timer > 0.0 or _slide_cooldown_timer > 0.0:
		return false
	var input_vec: Vector2 = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var dir: Vector3 = Vector3(input_vec.x, 0.0, input_vec.y)
	if dir.length_squared() > 0.0001:
		dir = dir.normalized()
	elif _ball != null:
		var to_ball := Vector3(_ball.global_position.x - global_position.x, 0.0, _ball.global_position.z - global_position.z)
		var dist: float = to_ball.length()
		if dist <= slide_tackle_reach + 1.5 and dist >= 0.01:
			dir = to_ball / dist
	if dir.length_squared() < 0.0001:
		dir = get_facing_direction()
	_active_kick_action = &""
	_kick_charge = 0.0
	_clear_kick_buffer()
	_tackle_suppress_kick_hold = true
	_slide_active_timer = slide_tackle_duration
	_slide_cooldown_timer = slide_tackle_cooldown
	_slide_hit_ball = false
	_slide_foul_emitted = false
	_slide_dir = dir
	_update_charge_bar()
	var slide_yaw: float = atan2(-_slide_dir.z, _slide_dir.x)
	var slide_max_step: float = minf(max_facing_turn_rate_rad, 9.5) * get_physics_process_delta_time()
	rotation.y = wrapf(rotation.y + clampf(angle_difference(rotation.y, slide_yaw), -slide_max_step, slide_max_step), -PI, PI)
	slide_tackle_started.emit(_slide_dir)
	_check_slide_tackle_hit()
	return true

func try_skill_move(forced_skill: StringName = &"") -> bool:
	if _skill_cooldown_timer > 0.0 or is_tackling() or is_sliding() or is_staggered():
		return false
	var facing: Vector3 = get_facing_direction()
	var right_dir: Vector3 = facing.cross(Vector3.UP).normalized()
	var input_vec: Vector2 = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var move_dir := Vector3(input_vec.x, 0.0, input_vec.y)
	var has_move: bool = move_dir.length_squared() > 0.0001
	if has_move:
		move_dir = move_dir.normalized()

	var skill_name: StringName = forced_skill
	if skill_name == &"":
		if Input.is_action_pressed("close_control"):
			skill_name = &"BallRoll"
		elif Input.is_action_pressed("spin_left") or Input.is_action_pressed("spin_right"):
			skill_name = &"RouletteTurn"
		elif has_move and move_dir.dot(facing) < -0.35:
			skill_name = &"HeelChop"
		elif has_move and absf(move_dir.dot(right_dir)) > 0.55:
			skill_name = &"BodyFeint"
		else:
			skill_name = &"StepOver"

	var side: StringName = _skill_alt_side
	if Input.is_action_pressed("spin_left"):
		side = &"L"
	elif Input.is_action_pressed("spin_right"):
		side = &"R"
	elif has_move and absf(move_dir.dot(right_dir)) > 0.2:
		side = &"R" if move_dir.dot(right_dir) > 0.0 else &"L"
	else:
		_skill_alt_side = &"L" if _skill_alt_side == &"R" else &"R"

	if is_instance_valid(_ball) and _ball.has_method("request_skill_touch"):
		var bp: Vector3 = _ball.global_position
		var dx: float = bp.x - global_position.x
		var dz: float = bp.z - global_position.z
		if dx * dx + dz * dz <= 1.35 * 1.35 and bp.y <= 0.65:
			var side_sign: float = 1.0 if side == &"R" else -1.0
			var touch_dir: Vector3 = facing
			var touch_speed: float = 4.4
			match skill_name:
				&"BallRoll":
					touch_dir = facing * 0.5 + right_dir * (side_sign * 0.85)
					touch_speed = 3.8
				&"RouletteTurn":
					touch_dir = facing * 0.85 + right_dir * (side_sign * 0.35)
					touch_speed = 4.2
				&"HeelChop":
					touch_dir = move_dir if has_move else -facing
					touch_speed = 4.6
				&"BodyFeint":
					touch_dir = facing * 0.8 + right_dir * (side_sign * 0.6)
					touch_speed = 4.4
				_:
					touch_dir = facing * 0.9 + right_dir * (side_sign * 0.4)
					touch_speed = 4.5
			if touch_dir.length_squared() > 0.0001:
				_ball.call("request_skill_touch", self, touch_dir.normalized(), touch_speed)

	_skill_cooldown_timer = skill_move_cooldown
	skill_move_started.emit(skill_name, side)
	return true

func apply_tackle_stagger(duration: float = 0.38) -> void:
	var clamped_dur: float = maxf(0.0, duration)
	_stagger_timer = maxf(_stagger_timer, clamped_dur)
	_active_kick_action = &""
	_kick_charge = 0.0
	_clear_kick_buffer()
	_update_charge_bar()
	velocity *= 0.5
	velocity.y = 0.0
	tackle_staggered.emit(clamped_dur)

func _apply_tackle_opponent_hit(ball_pos: Vector3, dir: Vector3) -> void:
	if is_instance_valid(_opponent) and _opponent.has_method("apply_tackle_stagger"):
		var bo_dx: float = ball_pos.x - _opponent.global_position.x
		var bo_dz: float = ball_pos.z - _opponent.global_position.z
		var po_dx: float = global_position.x - _opponent.global_position.x
		var po_dz: float = global_position.z - _opponent.global_position.z
		if sqrt(bo_dx * bo_dx + bo_dz * bo_dz) <= 1.75 or sqrt(po_dx * po_dx + po_dz * po_dz) <= 1.95:
			_opponent.call("apply_tackle_stagger", tackle_victim_stagger)
			var opp_offset := Vector3(_opponent.global_position.x - global_position.x, 0.0, _opponent.global_position.z - global_position.z)
			var opp_dist: float = opp_offset.length()
			var sep_dir: Vector3 = (opp_offset / opp_dist) if opp_dist > 0.001 else dir
			sep_dir.y = 0.0
			sep_dir = sep_dir.normalized() if sep_dir.length_squared() > 0.0001 else Vector3.RIGHT
			if _opponent.has_method("apply_tackle_knockback"):
				_opponent.call("apply_tackle_knockback", sep_dir * 3.0, 0.16)
			_opponent.velocity = Vector3(sep_dir.x * 3.0, 0.0, sep_dir.z * 3.0)
			var min_sep: float = body_radius * 2.8
			if opp_dist < min_sep:
				var max_x: float = pitch_half_extents.x - body_radius
				var max_z: float = pitch_half_extents.y - body_radius
				var pushed_pos: Vector3 = _opponent.global_position + sep_dir * (min_sep - opp_dist)
				_opponent.global_position = Vector3(clampf(pushed_pos.x, -max_x, max_x), 0.0, clampf(pushed_pos.z, -max_z, max_z))
			var tackler_horiz := Vector3(velocity.x, 0.0, velocity.z)
			var tackler_speed: float = tackler_horiz.length()
			if tackler_speed > 0.8:
				velocity = (tackler_horiz / tackler_speed) * 0.8

func _get_contact_opponents() -> Array[CharacterBody3D]:
	var list: Array[CharacterBody3D] = []
	if is_instance_valid(_opponent):
		list.append(_opponent)
	for o: CharacterBody3D in _nearby_opponents:
		if is_instance_valid(o) and not list.has(o):
			list.append(o)
	return list

func _check_foul_contact(is_slide: bool, hit_ball: bool) -> void:
	if hit_ball or _ball == null:
		return
	if is_slide and _slide_foul_emitted:
		return
	if (not is_slide) and _tackle_foul_emitted:
		return
	var bpos: Vector3 = _ball.global_position
	var ball_dist: float = Vector2(bpos.x - global_position.x, bpos.z - global_position.z).length()
	var min_ball_miss_dist: float = 1.35 if is_slide else 1.50
	if ball_dist <= min_ball_miss_dist:
		return
	var hit_radius: float = 0.85 if is_slide else 0.78
	for opp: CharacterBody3D in _get_contact_opponents():
		var odist: float = Vector2(opp.global_position.x - global_position.x, opp.global_position.z - global_position.z).length()
		if odist <= hit_radius:
			if opp.has_method("apply_tackle_stagger"):
				opp.call("apply_tackle_stagger", tackle_victim_stagger)
			if is_slide:
				_slide_foul_emitted = true
			else:
				_tackle_foul_emitted = true
			foul_committed.emit(self, opp, opp.global_position, is_slide)
			return

func _check_slide_tackle_hit() -> bool:
	if _slide_hit_ball or _ball == null or not _ball.has_method("request_tackle_impulse"):
		return false
	var ball_pos: Vector3 = _ball.global_position
	var rel_y: float = ball_pos.y - global_position.y
	if rel_y < 0.0 or rel_y > tackle_max_height:
		_check_foul_contact(true, false)
		return false
	var to_ball := Vector3(ball_pos.x - global_position.x, 0.0, ball_pos.z - global_position.z)
	var dist: float = to_ball.length()
	if dist <= slide_tackle_reach and (dist < 0.05 or (to_ball / dist).dot(_slide_dir) >= tackle_cone_cos):
		_slide_hit_ball = true
		# Skip kick_executed signal so PlayerVisual keeps SlideTackle playing instead of overwriting with StandingTackle.
		_ball.call("request_tackle_impulse", self, _slide_dir, slide_tackle_hit_push_speed, _opponent, tackle_victim_lockout, 0.12, false)
		_apply_tackle_opponent_hit(ball_pos, _slide_dir)
		return true
	_check_foul_contact(true, false)
	return false

func _check_tackle_hit() -> bool:
	if _tackle_hit_ball or _ball == null or not _ball.has_method("request_tackle_impulse"):
		return false
	var ball_pos: Vector3 = _ball.global_position
	var rel_y: float = ball_pos.y - global_position.y
	if rel_y < 0.0 or rel_y > tackle_max_height:
		_check_foul_contact(false, false)
		return false
	var to_ball := Vector3(ball_pos.x - global_position.x, 0.0, ball_pos.z - global_position.z)
	var dist: float = to_ball.length()
	if dist <= tackle_reach and (dist < 0.05 or (to_ball / dist).dot(_tackle_dir) >= tackle_cone_cos):
		_tackle_hit_ball = true
		_tackle_cooldown_timer = tackle_hit_cooldown
		_tackle_active_timer = minf(_tackle_active_timer, 0.04)
		_ball.call("request_tackle_impulse", self, _tackle_dir, tackle_hit_push_speed, _opponent, tackle_victim_lockout)
		_apply_tackle_opponent_hit(ball_pos, _tackle_dir)
		return true
	_check_foul_contact(false, false)
	return false

func _depenetrate_from_opponent(max_x: float, max_z: float) -> void:
	var opps: Array[CharacterBody3D] = _get_contact_opponents()
	if opps.is_empty():
		return
	var min_dist: float = body_radius * 2.1
	var horiz_speed_sq: float = velocity.x * velocity.x + velocity.z * velocity.z
	for opp: CharacterBody3D in opps:
		var offset := Vector3(position.x - opp.global_position.x, 0.0, position.z - opp.global_position.z)
		var dist: float = offset.length()
		if dist < min_dist:
			var push_dir: Vector3 = (offset / dist) if dist > 0.001 else -get_facing_direction()
			var pushed: Vector3 = position + push_dir * (min_dist - dist)
			position = Vector3(clampf(pushed.x, -max_x, max_x), 0.0, clampf(pushed.z, -max_z, max_z))
			if _barge_cooldown_timer <= 0.0 and horiz_speed_sq > 1.0 and not is_charging_kick():
				var right_dir: Vector3 = get_facing_direction().cross(Vector3.UP).normalized()
				var barge_side: StringName = &"R" if (-push_dir).dot(right_dir) >= 0.0 else &"L"
				_barge_cooldown_timer = shoulder_barge_cooldown
				shoulder_barge_started.emit(barge_side)

func reset_to_start() -> void:
	position = spawn_position
	velocity = Vector3.ZERO
	rotation = Vector3(0.0, spawn_yaw_rad, 0.0)
	if is_inside_tree():
		PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, global_transform)
		PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
	_coast_decel = jog_decel
	_active_kick_action = &""
	_kick_charge = 0.0
	_clear_kick_buffer()
	_update_charge_bar()
	_tackle_active_timer = 0.0
	_tackle_recovery_timer = 0.0
	_tackle_cooldown_timer = 0.0
	_stagger_timer = 0.0
	_stamina = 1.0
	_tackle_foul_emitted = false
	_slide_foul_emitted = false
	_tackle_hit_ball = false
	_tackle_suppress_kick_hold = false
	_tackle_dir = Vector3.RIGHT
	_slide_active_timer = 0.0
	_slide_cooldown_timer = 0.0
	_slide_hit_ball = false
	_slide_dir = Vector3.RIGHT
	_skill_cooldown_timer = 0.0
	_skill_alt_side = &"R"
	_barge_cooldown_timer = 0.0
	_kick_face_timer = 0.0
	_kick_face_dir = Vector3.ZERO
	if _body_mat != null:
		_body_mat.albedo_color = color_jog
	var player_visual: Node = get_node_or_null("PlayerVisual")
	if player_visual != null and player_visual.has_method("reset_visual"):
		player_visual.call("reset_visual")
	reset_physics_interpolation()

func _resolve_pass_targets() -> void:
	_pass_targets.clear()
	if not pass_target_paths.is_empty():
		for path: NodePath in pass_target_paths:
			var target: Node3D = get_node_or_null(path) as Node3D
			if target != null:
				_pass_targets.append(target)
		return
	if get_parent() == null:
		return
	for rel_path: String in ["TargetBlocks/TargetBlockLeft", "TargetBlocks/TargetBlockRight", "ReboundWall"]:
		var node: Node3D = get_parent().get_node_or_null(rel_path) as Node3D
		if node != null:
			_pass_targets.append(node)

func _update_kick_input(delta: float) -> void:
	if is_tackling() or is_sliding() or is_staggered():
		if _active_kick_action != &"" or _kick_charge > 0.0:
			_active_kick_action = &""
			_kick_charge = 0.0
		_update_charge_bar()
		return
	if _tackle_suppress_kick_hold:
		if not Input.is_action_pressed("kick_shot") and not Input.is_action_pressed("kick_pass") and not Input.is_action_pressed("kick_lob"):
			_tackle_suppress_kick_hold = false
		else:
			_active_kick_action = &""
			_kick_charge = 0.0
			_update_charge_bar()
			return
	if _active_kick_action != &"":
		if _has_lost_ball_for_charge():
			_active_kick_action = &""
			_kick_charge = 0.0
			_update_charge_bar()
			return
		elif Input.is_action_pressed(_active_kick_action):
			_kick_charge = clampf(_kick_charge + delta / maxf(0.01, kick_charge_duration), 0.0, 1.0)
			_update_charge_bar()
		else:
			var released_type: StringName = _action_to_kick_type(_active_kick_action)
			var released_charge: float = _kick_charge
			var released_spin: float = _get_spin_dir()
			_active_kick_action = &""
			_kick_charge = 0.0
			_update_charge_bar()
			if is_ball_in_kick_reach():
				_clear_kick_buffer()
				_execute_kick(released_type, released_charge, released_spin)
			else:
				_buffered_kick_type = released_type
				_buffered_kick_charge = released_charge
				_buffered_kick_spin = released_spin
				_buffered_kick_timer = kick_buffer_duration

	if _active_kick_action == &"":
		if (Input.is_action_just_pressed("kick_shot") or Input.is_action_just_pressed("kick_pass")) and should_tackle_instead_of_kick():
			try_standing_tackle()
			return
		var next_action: StringName = _pick_pressed_kick_action()
		if next_action != &"":
			_active_kick_action = next_action
			_kick_charge = 0.0
			_update_charge_bar()

	if _buffered_kick_type != &"":
		if is_ball_in_kick_reach():
			var buffered_type: StringName = _buffered_kick_type
			var buffered_charge: float = _buffered_kick_charge
			var buffered_spin: float = _buffered_kick_spin
			_clear_kick_buffer()
			_execute_kick(buffered_type, buffered_charge, buffered_spin)
		else:
			_buffered_kick_timer -= delta
			if _buffered_kick_timer <= 0.0:
				_clear_kick_buffer()

func _pick_pressed_kick_action() -> StringName:
	for action_name: StringName in [&"kick_shot", &"kick_pass", &"kick_lob"]:
		if Input.is_action_just_pressed(action_name):
			return action_name
	for action_name: StringName in [&"kick_shot", &"kick_pass", &"kick_lob"]:
		if Input.is_action_pressed(action_name):
			return action_name
	return &""

func _action_to_kick_type(action_name: StringName) -> StringName:
	match action_name:
		&"kick_pass":
			return &"pass"
		&"kick_shot":
			return &"shot"
		&"kick_lob":
			return &"lob"
	return &""

func _clear_kick_buffer() -> void:
	_buffered_kick_type = &""
	_buffered_kick_charge = 0.0
	_buffered_kick_spin = 0.0
	_buffered_kick_timer = 0.0

func _get_spin_dir() -> float:
	var left: float = 1.0 if Input.is_action_pressed("spin_left") else 0.0
	var right: float = 1.0 if Input.is_action_pressed("spin_right") else 0.0
	return left - right

func _has_lost_ball_for_charge() -> bool:
	if not is_instance_valid(_ball):
		return true
	var poss_actor: Node3D = _ball.call("get_possession_actor") as Node3D if _ball.has_method("get_possession_actor") else null
	if is_instance_valid(poss_actor) and poss_actor != self:
		return true
	if poss_actor != self:
		var to_ball := Vector3(_ball.global_position.x - global_position.x, 0.0, _ball.global_position.z - global_position.z)
		if to_ball.length_squared() > 1.25 * 1.25 and to_ball.normalized().dot(get_facing_direction()) < -0.35:
			return true
	return false

func _can_show_charge_bar() -> bool:
	if _active_kick_action == &"" or is_tackling() or is_sliding() or is_staggered():
		return false
	if _has_lost_ball_for_charge():
		return false
	var dx: float = _ball.global_position.x - global_position.x
	var dz: float = _ball.global_position.z - global_position.z
	if dx * dx + dz * dz > 4.0 * 4.0:
		return false
	return true

func _update_charge_bar() -> void:
	if _charge_bar == null:
		return
	if not _can_show_charge_bar():
		_charge_bar.visible = false
		return
	_charge_bar.visible = true
	var bar_height: float = maxf(0.06, _kick_charge * charge_bar_max_height)
	_charge_bar.scale = Vector3(1.0, bar_height, 1.0)
	_charge_bar.position = Vector3(0.0, charge_bar_base_y + bar_height * 0.5, 0.0)
	if _charge_bar_mat != null:
		var tint: Color = charge_color_low.lerp(charge_color_mid, _kick_charge * 2.0) if _kick_charge <= 0.5 else charge_color_mid.lerp(charge_color_high, (_kick_charge - 0.5) * 2.0)
		_charge_bar_mat.albedo_color = tint

func _get_aim_origin() -> Vector3:
	return _ball.global_position if _ball != null else global_position

func _get_manual_kick_dir(origin: Vector3) -> Vector3:
	var fallback_fwd: Vector3 = global_transform.basis.x
	fallback_fwd.y = 0.0
	fallback_fwd = fallback_fwd.normalized() if fallback_fwd.length_squared() > 0.0001 else Vector3.RIGHT
	if _aim_reticle == null:
		return fallback_fwd
	var reticle_world_var: Variant = _aim_reticle.get("aim_world_position")
	var reticle_pos: Vector3 = reticle_world_var as Vector3 if reticle_world_var is Vector3 else _aim_reticle.global_position
	var to_reticle := Vector3(reticle_pos.x - origin.x, 0.0, reticle_pos.z - origin.z)
	if to_reticle.length() >= kick_min_aim_dist:
		return to_reticle.normalized()
	var from_player := Vector3(reticle_pos.x - global_position.x, 0.0, reticle_pos.z - global_position.z)
	if from_player.length() >= kick_min_aim_dist:
		return from_player.normalized()
	return fallback_fwd

func _apply_pass_assist(manual_dir: Vector3, origin: Vector3) -> Vector3:
	var cone_rad: float = deg_to_rad(pass_assist_cone_deg)
	var best_angle: float = cone_rad + 0.0001
	var best_dir: Vector3 = Vector3.ZERO
	var found_target: bool = false
	for target: Node3D in _pass_targets:
		if target == null or not is_instance_valid(target):
			continue
		var t_pos: Vector3 = target.global_position
		if target is CharacterBody3D:
			var t_vel: Vector3 = (target as CharacterBody3D).velocity
			var lead_t: float = clampf(origin.distance_to(t_pos) / 16.0, 0.0, 0.45)
			t_pos += Vector3(t_vel.x, 0.0, t_vel.z) * lead_t
		var to_target := Vector3(t_pos.x - origin.x, 0.0, t_pos.z - origin.z)
		if to_target.length() < kick_min_aim_dist:
			continue
		var target_dir: Vector3 = to_target.normalized()
		var angle: float = manual_dir.angle_to(target_dir)
		if angle <= cone_rad and angle < best_angle:
			best_angle = angle
			best_dir = target_dir
			found_target = true
	if not found_target or best_angle < 0.0001:
		return manual_dir
	var turn_sign: float = 1.0 if manual_dir.cross(best_dir).y >= 0.0 else -1.0
	return manual_dir.rotated(Vector3.UP, turn_sign * best_angle * pass_assist_blend).normalized()

func _apply_shot_assist(manual_dir: Vector3, origin: Vector3) -> Vector3:
	if manual_dir.x <= 0.05 or origin.x >= goal_mouth_x - 0.1:
		return manual_dir
	var t_goal: float = (goal_mouth_x - origin.x) / manual_dir.x
	var aim_z: float = origin.z + manual_dir.z * t_goal
	var target_z: float = clampf(aim_z, -goal_assist_half_z, goal_assist_half_z)
	var to_goal := Vector3(goal_mouth_x - origin.x, 0.0, target_z - origin.z)
	if to_goal.length() < kick_min_aim_dist:
		return manual_dir
	var goal_dir: Vector3 = to_goal.normalized()
	var angle: float = manual_dir.angle_to(goal_dir)
	var cone_rad: float = deg_to_rad(shot_assist_cone_deg)
	if angle > cone_rad or angle < 0.0001:
		return manual_dir
	var turn_sign: float = 1.0 if manual_dir.cross(goal_dir).y >= 0.0 else -1.0
	return manual_dir.rotated(Vector3.UP, turn_sign * angle * shot_assist_blend).normalized()

func _execute_kick(kick_type: StringName, charge: float, spin_dir: float = 0.0) -> void:
	if _ball == null or not _ball.has_method("request_kick"):
		return
	var c: float = clampf(charge, 0.0, 1.0)
	var origin: Vector3 = _get_aim_origin()
	var dir: Vector3 = _get_manual_kick_dir(origin)
	var horiz_speed: float = 0.0
	var vertical_vel: float = 0.0
	var is_lob: bool = false
	var initial_ang_vel: Vector3 = Vector3.ZERO
	var right_axis: Vector3 = dir.cross(Vector3.UP).normalized()
	match kick_type:
		&"pass":
			dir = _apply_pass_assist(dir, origin)
			right_axis = dir.cross(Vector3.UP).normalized()
			horiz_speed = lerpf(pass_min_speed, pass_max_speed, c)
			vertical_vel = 0.0
			if spin_dir != 0.0:
				initial_ang_vel += Vector3.UP * (spin_dir * lerpf(pass_curl_spin_min, pass_curl_spin_max, c))
		&"shot":
			dir = _apply_shot_assist(dir, origin)
			right_axis = dir.cross(Vector3.UP).normalized()
			horiz_speed = lerpf(shot_min_speed, shot_max_speed, c)
			vertical_vel = lerpf(shot_min_vy, shot_max_vy, c)
			initial_ang_vel += -right_axis * lerpf(shot_topspin_min, shot_topspin_max, c)
			if spin_dir != 0.0:
				initial_ang_vel += Vector3.UP * (spin_dir * lerpf(shot_curl_spin_min, shot_curl_spin_max, c))
		&"lob":
			horiz_speed = lerpf(lob_min_speed, lob_max_speed, c)
			vertical_vel = lerpf(lob_min_vy, lob_max_vy, c)
			is_lob = true
			initial_ang_vel += right_axis * lerpf(lob_backspin_min, lob_backspin_max, c)
			if spin_dir != 0.0:
				initial_ang_vel += Vector3.UP * (spin_dir * lerpf(lob_curl_spin_min, lob_curl_spin_max, c))
		_:
			return
	_kick_face_dir = dir
	_kick_face_timer = kick_face_align_duration
	_ball.call("request_kick", dir, horiz_speed, vertical_vel, is_lob, post_kick_cooldown, initial_ang_vel, kick_type)
