extends CharacterBody3D

signal standing_tackle_started(lunge_dir: Vector3)
signal slide_tackle_started(dir: Vector3)
signal skill_move_started(skill_name: StringName, side: StringName)
signal tackle_staggered(duration: float)
signal shoulder_barge_started(side: StringName)
signal foul_committed(offender: Node3D, victim: Node3D, foul_pos: Vector3, is_slide: bool)
signal pass_targeted(passer: Node3D, receiver: Node3D, kick_type: StringName)
signal give_and_go_requested(passer: Node3D, receiver: Node3D)

@export var jog_speed: float = 5.8
@export var jog_accel: float = 36.0
@export var jog_decel: float = 30.0
@export var jog_turn_rate_high: float = 15.5

@export var sprint_speed: float = 8.6
@export var sprint_accel: float = 30.0
@export var sprint_decel: float = 24.0
@export var sprint_turn_rate_high: float = 12.8

@export var close_control_speed: float = 4.0
@export var close_control_accel: float = 38.0
@export var close_control_decel: float = 32.0
@export var close_control_turn_rate_high: float = 20.0

@export var turn_brake_factor: float = 0.48
@export var turn_rate_low_speed: float = 20.0
@export var facing_turn_speed: float = 24.0
@export var max_facing_turn_rate_rad: float = 18.0
@export var close_control_facing_min_dist: float = 0.05
@export var aim_reticle_path: NodePath
@export var ball_path: NodePath
@export var pass_target_paths: Array[NodePath] = []
@export var pitch_half_extents: Vector2 = Vector2(20.0, 12.5)
@export var body_radius: float = 0.35
@export var spawn_position: Vector3 = Vector3.ZERO
@export var spawn_yaw_rad: float = 0.0
@export var opponent_path: NodePath
@export var tackle_reach: float = 1.60
@export var tackle_max_height: float = 0.85
@export var tackle_cone_cos: float = 0.25
@export var tackle_lunge_speed: float = 6.8
@export var tackle_active_duration: float = 0.16
@export var tackle_hit_push_speed: float = 6.2
@export var tackle_victim_lockout: float = 0.45
@export var tackle_victim_stagger: float = 0.38
@export var tackle_hit_cooldown: float = 0.22
@export var tackle_miss_recovery_duration: float = 0.36
@export var tackle_miss_cooldown: float = 0.30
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
@export var sprint_drain_rate: float = 0.052
@export var jog_regen_rate: float = 0.11
@export var idle_regen_rate: float = 0.16
@export var low_stamina_threshold: float = 0.25

@export var kick_charge_duration: float = 0.58
@export var kick_reach: float = 1.55
@export var kick_max_height: float = 0.95
@export var header_max_height: float = 2.25
@export var post_kick_cooldown: float = 0.14
@export var kick_buffer_duration: float = 0.62
@export var kick_min_aim_dist: float = 0.05
@export var kick_face_align_duration: float = 0.22
@export var pass_lock_cone_deg: float = 40.0
@export var finesse_curl_spin: float = 24.0
@export var use_diegetic_ground_charge: bool = false
@export var tap_pass_threshold_sec: float = 0.12

@export var charge_bar_base_y: float = 2.05
@export var charge_bar_max_height: float = 1.0
@export var charge_color_low: Color = Color(1.0, 0.92, 0.12, 1.0)
@export var charge_color_mid: Color = Color(1.0, 0.52, 0.08, 1.0)
@export var charge_color_high: Color = Color(0.95, 0.14, 0.12, 1.0)

@export var pass_min_speed: float = 8.5
@export var pass_max_speed: float = 17.5
@export var pass_assist_cone_deg: float = 14.0
@export var pass_assist_blend: float = 0.5

@export var shot_min_speed: float = 15.0
@export var shot_max_speed: float = 28.5
@export var shot_min_vy: float = 0.6
@export var shot_max_vy: float = 7.4
@export var shot_assist_cone_deg: float = 22.0
@export var shot_assist_blend: float = 0.62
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
var _match_context: Node = null
var _charge_bar: MeshInstance3D
var _charge_bar_mat: StandardMaterial3D
var _pass_targets: Array[Node3D] = []

var _stamina: float = 1.0
var _tackle_foul_emitted: bool = false
var _slide_foul_emitted: bool = false
var _skill_burst_timer: float = 0.0
var _first_touch_boost_timer: float = 0.0
var _kick_hold_elapsed: float = 0.0
var _locked_pass_target: Node3D = null
var _super_cancel_active: bool = false
var _switch_assist_timer: float = 0.0
var _switch_assist_vel: Vector3 = Vector3.ZERO
var mobile_4btn_mode: bool = false
var _virtual_move_vec: Vector2 = Vector2.ZERO
var _virtual_pressed: Dictionary = {}
var _virtual_just_pressed: Dictionary = {}

var _active_kick_action: StringName = &""
var _kick_charge: float = 0.0
var _buffered_kick_type: StringName = &""
var _buffered_kick_charge: float = 0.0
var _buffered_kick_spin: float = 0.0
var _buffered_kick_timer: float = 0.0
var _buffered_kick_dir: Vector3 = Vector3.ZERO
var _charge_aim_dir: Vector3 = Vector3.ZERO
var _buffered_kick_finesse: bool = false
var _buffered_kick_driven: bool = false
var _charge_finesse: bool = false
var _charge_driven: bool = false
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
	_skill_burst_timer = maxf(0.0, _skill_burst_timer - delta)
	_first_touch_boost_timer = maxf(0.0, _first_touch_boost_timer - delta)
	_switch_assist_timer = maxf(0.0, _switch_assist_timer - delta)
	_super_cancel_active = Input.is_action_pressed("sprint") and Input.is_action_pressed("close_control")
	if _super_cancel_active:
		_clear_kick_buffer()
		_switch_assist_timer = 0.0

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
		_virtual_just_pressed.clear()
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
		_virtual_just_pressed.clear()
		return

	var want_slide: bool = Input.is_action_just_pressed("slide_tackle") or (mobile_4btn_mode and bool(_virtual_just_pressed.get(&"slide", false)))
	if want_slide and try_slide_tackle():
		_virtual_just_pressed.clear()
		return
	var want_skill: bool = Input.is_action_just_pressed("skill_move") or (mobile_4btn_mode and bool(_virtual_just_pressed.get(&"skill", false)))
	if want_skill:
		try_skill_move()

	var is_close: bool = is_close_control_active()
	var is_sprint: bool = is_sprint_active()

	var active_speed: float = jog_speed
	var active_accel: float = jog_accel
	var active_decel: float = jog_decel
	var active_turn_high: float = jog_turn_rate_high
	var active_color: Color = color_jog

	if is_close:
		var defending_jockey: bool = false
		if is_instance_valid(_ball) and _ball.has_method("get_possession_actor"):
			var poss_n: Node3D = _ball.call("get_possession_actor") as Node3D
			if is_instance_valid(poss_n) and poss_n != self and not _pass_targets.has(poss_n):
				defending_jockey = true
		active_speed = 4.2 if defending_jockey else close_control_speed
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

	if _skill_burst_timer > 0.0:
		active_speed += 1.5
	elif _first_touch_boost_timer > 0.0:
		active_speed += 0.9

	if _tackle_recovery_timer > 0.0:
		active_speed *= tackle_miss_speed_scale
	elif _stagger_timer > 0.0:
		active_speed *= stagger_speed_scale

	if _body_mat != null and _body_mat.albedo_color != active_color:
		_body_mat.albedo_color = active_color

	var input_vec: Vector2 = get_combined_move_input()
	var desired_dir: Vector3 = Vector3(input_vec.x, 0.0, input_vec.y)
	if desired_dir.length_squared() > 1.0:
		desired_dir = desired_dir.normalized()

	# Switch momentum assist: preserve newly switched teammate's run briefly (0.24s)
	# so holding the previous player's direction doesn't yank them off their line.
	if _switch_assist_timer > 0.0 and not _super_cancel_active and _switch_assist_vel.length_squared() > 0.25:
		var sa_dir: Vector3 = _switch_assist_vel.normalized()
		if desired_dir.length_squared() < 0.04:
			desired_dir = sa_dir
		elif desired_dir.dot(sa_dir) < -0.35:
			_switch_assist_timer = 0.0
		else:
			var blend_w: float = clampf((_switch_assist_timer / 0.24) * 0.55, 0.0, 0.55)
			var blended: Vector3 = desired_dir.lerp(sa_dir, blend_w)
			desired_dir = blended.normalized() if blended.length_squared() > 0.001 else sa_dir

	# Mobile 4-button defending auto-press: hold PRESS to close down and auto-tackle in range.
	if mobile_4btn_mode and bool(_virtual_pressed.get(&"press", false)) and is_instance_valid(_ball):
		var to_pb := Vector3(_ball.global_position.x - global_position.x, 0.0, _ball.global_position.z - global_position.z)
		var pb_dist: float = to_pb.length()
		if should_tackle_instead_of_kick() and pb_dist <= tackle_reach + 0.15:
			if try_standing_tackle():
				_virtual_just_pressed.clear()
				return
		if desired_dir.length_squared() < 0.04 and pb_dist > 0.25:
			desired_dir = to_pb / pb_dist
			active_speed = maxf(active_speed, jog_speed + 0.55)

	# Pass receiver magnet: steer toward incoming pass intercept unless player holds Super-Cancel (Shift+Ctrl).
	if (
		not _super_cancel_active
		and is_instance_valid(_match_context)
		and _match_context.has_method("is_pass_in_flight")
		and bool(_match_context.call("is_pass_in_flight"))
		and _match_context.get("pass_receiver") == self
		and _match_context.has_method("get_intercept_point")
	):
		var intercept_pt: Vector3 = _match_context.call("get_intercept_point", self) as Vector3
		var to_int := Vector3(intercept_pt.x - global_position.x, 0.0, intercept_pt.z - global_position.z)
		var int_dist: float = to_int.length()
		if int_dist > 0.35:
			var int_dir: Vector3 = to_int / int_dist
			if desired_dir.length_squared() < 0.01:
				desired_dir = int_dir
			else:
				var magnet_blend: Vector3 = int_dir * 0.80 + desired_dir * 0.20
				desired_dir = magnet_blend.normalized() if magnet_blend.length_squared() > 0.001 else int_dir
			active_speed = maxf(active_speed, jog_speed + 0.5)

	# Magnetic short approach step while charging or buffering a kick so the player doesn't whiff.
	if is_instance_valid(_ball) and (_buffered_kick_type != &"" or _active_kick_action != &""):
		var mb_pos: Vector3 = _ball.global_position
		var to_mb := Vector3(mb_pos.x - global_position.x, 0.0, mb_pos.z - global_position.z)
		var mb_dist: float = to_mb.length()
		if mb_dist > 1.05 and mb_dist <= 2.65 and mb_pos.y <= 1.25:
			var mb_dir: Vector3 = to_mb / mb_dist
			if desired_dir.length_squared() < 0.01 or desired_dir.dot(mb_dir) > 0.35:
				desired_dir = mb_dir
				if _buffered_kick_type != &"":
					active_speed = maxf(active_speed, jog_speed + 0.6)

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
	if is_close and is_instance_valid(_ball) and _ball.has_method("get_possession_actor"):
		var p_owner: Node3D = _ball.call("get_possession_actor") as Node3D
		if is_instance_valid(p_owner) and p_owner != self and not _pass_targets.has(p_owner):
			var to_b_face := Vector3(_ball.global_position.x - global_position.x, 0.0, _ball.global_position.z - global_position.z)
			if to_b_face.length_squared() > 0.01:
				face_dir = to_b_face
				has_face_dir = true
	if not has_face_dir and is_close and _aim_reticle != null:
		var reticle_world_var: Variant = _aim_reticle.get("aim_world_position")
		var reticle_pos: Vector3 = reticle_world_var as Vector3 if reticle_world_var is Vector3 else _aim_reticle.global_position
		var to_reticle := Vector3(reticle_pos.x - global_position.x, 0.0, reticle_pos.z - global_position.z)
		if to_reticle.length() >= close_control_facing_min_dist:
			face_dir = to_reticle
			has_face_dir = true
	elif not has_face_dir and _kick_face_timer > 0.0 and _kick_face_dir.length_squared() > 0.001:
		face_dir = _kick_face_dir
		has_face_dir = true
	elif not has_face_dir:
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
	_update_locked_pass_target()
	_virtual_just_pressed.clear()

func get_speed_band() -> StringName:
	if Input.is_action_pressed("close_control"):
		return &"close_control"
	var sprint_down: bool = (bool(_virtual_pressed.get(&"sprint", false)) or Input.is_physical_key_pressed(KEY_SHIFT)) if mobile_4btn_mode else Input.is_action_pressed("sprint")
	if sprint_down:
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

func set_match_context(ctx: Node) -> void:
	_match_context = ctx

func get_stamina() -> float:
	return _stamina

func get_locked_pass_target() -> Node3D:
	return _locked_pass_target if is_instance_valid(_locked_pass_target) else null

func get_shield_offset_dir() -> Vector3:
	if not is_close_control_active():
		return Vector3.ZERO
	var nearest_opp: CharacterBody3D = null
	var best_d_sq: float = 3.2 * 3.2
	for opp: CharacterBody3D in _get_contact_opponents():
		var dx: float = global_position.x - opp.global_position.x
		var dz: float = global_position.z - opp.global_position.z
		var d_sq: float = dx * dx + dz * dz
		if d_sq > 0.001 and d_sq < best_d_sq:
			best_d_sq = d_sq
			nearest_opp = opp
	if nearest_opp == null:
		return Vector3.ZERO
	var away := Vector3(global_position.x - nearest_opp.global_position.x, 0.0, global_position.z - nearest_opp.global_position.z)
	return away.normalized() if away.length_squared() > 0.0001 else Vector3.ZERO

func set_pass_targets(targets: Array[Node3D]) -> void:
	_pass_targets.clear()
	for target: Node3D in targets:
		if target != null and is_instance_valid(target):
			_pass_targets.append(target)

func is_super_cancel_active() -> bool:
	return _super_cancel_active

func notify_first_touch() -> void:
	var input_vec: Vector2 = get_combined_move_input()
	if input_vec.length_squared() > 0.04:
		_first_touch_boost_timer = 0.22

func export_handoff_state() -> Dictionary:
	return {
		"stamina": _stamina,
		"velocity": velocity,
		"yaw": rotation.y,
	}

func apply_handoff_state(state: Dictionary, assist_duration: float = 0.24) -> void:
	if state.has("stamina"):
		_stamina = clampf(float(state["stamina"]), 0.0, 1.0)
	_active_kick_action = &""
	_kick_charge = 0.0
	_kick_hold_elapsed = 0.0
	_clear_kick_buffer()
	_tackle_suppress_kick_hold = false
	_update_charge_bar()
	var v_var: Variant = state.get("velocity", Vector3.ZERO)
	var v: Vector3 = v_var if v_var is Vector3 else Vector3.ZERO
	var flat_v := Vector3(v.x, 0.0, v.z)
	if assist_duration > 0.0 and flat_v.length() > 0.6:
		_switch_assist_timer = assist_duration
		_switch_assist_vel = flat_v
	else:
		_switch_assist_timer = 0.0
		_switch_assist_vel = Vector3.ZERO

func set_mobile_4btn_mode(enabled: bool) -> void:
	mobile_4btn_mode = enabled
	_virtual_move_vec = Vector2.ZERO
	_virtual_pressed.clear()
	_virtual_just_pressed.clear()

func set_virtual_move(vec: Vector2) -> void:
	if vec.length_squared() > 1.0:
		_virtual_move_vec = vec.normalized()
	else:
		_virtual_move_vec = vec

func set_virtual_button(btn: StringName, pressed: bool) -> void:
	var was_pressed: bool = bool(_virtual_pressed.get(btn, false))
	_virtual_pressed[btn] = pressed
	if pressed and not was_pressed:
		_virtual_just_pressed[btn] = true

func get_combined_move_input() -> Vector2:
	var hw: Vector2 = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var combined: Vector2 = hw + _virtual_move_vec
	if combined.length_squared() > 1.0:
		combined = combined.normalized()
	return combined

func _map_kick_action_to_virtual(action_name: StringName) -> StringName:
	match action_name:
		&"kick_pass":
			return &"pass"
		&"kick_shot":
			return &"shot"
		&"kick_through":
			return &"through"
		&"kick_lob":
			return &"lob"
	return &""

func _is_kick_action_pressed(action_name: StringName) -> bool:
	if mobile_4btn_mode:
		var vk: StringName = _map_kick_action_to_virtual(action_name)
		return vk != &"" and bool(_virtual_pressed.get(vk, false))
	return Input.is_action_pressed(action_name)

func _is_kick_action_just_pressed(action_name: StringName) -> bool:
	if mobile_4btn_mode:
		var vk: StringName = _map_kick_action_to_virtual(action_name)
		return vk != &"" and bool(_virtual_just_pressed.get(vk, false))
	return Input.is_action_just_pressed(action_name)

func is_close_control_active() -> bool:
	if _super_cancel_active:
		return false
	return Input.is_action_pressed("close_control")

func is_sprint_active() -> bool:
	var sprint_down: bool = (bool(_virtual_pressed.get(&"sprint", false)) or Input.is_physical_key_pressed(KEY_SHIFT)) if mobile_4btn_mode else Input.is_action_pressed("sprint")
	if _super_cancel_active:
		return sprint_down
	return not is_close_control_active() and sprint_down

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
	if (poss_actor == self or last_actor == self) and p_dist <= kick_reach + 0.35:
		return false
	if _match_context != null and _match_context.has_method("get_team_side"):
		if int(_match_context.get("possession")) == int(_match_context.call("get_team_side", self)) and p_dist <= kick_reach + 0.5:
			return false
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
	var input_vec: Vector2 = get_combined_move_input()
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
	var input_vec: Vector2 = get_combined_move_input()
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
				_skill_burst_timer = 0.32
				# 1v1 reward: briefly wrong-foot nearby defenders in front.
				for opp: CharacterBody3D in _get_contact_opponents():
					var to_opp := Vector3(opp.global_position.x - global_position.x, 0.0, opp.global_position.z - global_position.z)
					var o_dist: float = to_opp.length()
					if o_dist <= 3.2 and o_dist > 0.1 and (to_opp / o_dist).dot(facing) > 0.1:
						if opp.has_method("apply_wrong_foot_delay"):
							opp.call("apply_wrong_foot_delay", 0.28)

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
			var overlap: float = min_dist - dist
			var step_corr: float = minf(overlap, 0.06)
			var pushed: Vector3 = position + push_dir * step_corr
			position = Vector3(clampf(pushed.x, -max_x, max_x), 0.0, clampf(pushed.z, -max_z, max_z))
			var into_vel: float = velocity.dot(push_dir)
			if into_vel < 0.0:
				velocity -= push_dir * into_vel * 0.65
			velocity += push_dir * clampf(overlap * 5.0, 0.0, 2.2)
			velocity.y = 0.0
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
	_skill_burst_timer = 0.0
	_first_touch_boost_timer = 0.0
	_kick_hold_elapsed = 0.0
	_super_cancel_active = false
	_locked_pass_target = null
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
			_charge_aim_dir = Vector3.ZERO
		_update_charge_bar()
		return
	if _tackle_suppress_kick_hold:
		if not _is_kick_action_pressed(&"kick_shot") and not _is_kick_action_pressed(&"kick_pass") and not _is_kick_action_pressed(&"kick_lob") and not _is_kick_action_pressed(&"kick_through"):
			_tackle_suppress_kick_hold = false
		else:
			_active_kick_action = &""
			_kick_charge = 0.0
			_charge_aim_dir = Vector3.ZERO
			_update_charge_bar()
			return
	if _active_kick_action != &"":
		if _has_lost_ball_for_charge():
			_active_kick_action = &""
			_kick_charge = 0.0
			_charge_aim_dir = Vector3.ZERO
			_update_charge_bar()
			return
		elif _is_kick_action_pressed(_active_kick_action):
			_kick_hold_elapsed += delta
			_kick_charge = clampf(_kick_charge + delta / maxf(0.01, kick_charge_duration), 0.0, 1.0)
			var mouse_active_hold: bool = _aim_reticle != null and _aim_reticle.has_method("is_mouse_aim_active") and bool(_aim_reticle.call("is_mouse_aim_active"))
			if get_combined_move_input().length_squared() > 0.04 or mouse_active_hold:
				_charge_aim_dir = _get_manual_kick_dir(_get_aim_origin())
			if Input.is_action_pressed("close_control"):
				_charge_finesse = true
			if Input.is_action_pressed("sprint"):
				_charge_driven = true
			_update_charge_bar()
		else:
			var released_type: StringName = _action_to_kick_type(_active_kick_action)
			var released_charge: float = _kick_charge
			if released_type == &"pass" and _kick_hold_elapsed <= tap_pass_threshold_sec:
				released_charge = maxf(released_charge, 0.24)
			var released_spin: float = _get_spin_dir()
			var rel_finesse: bool = _charge_finesse or Input.is_action_pressed("close_control")
			var rel_driven: bool = _charge_driven or Input.is_action_pressed("sprint")
			var release_dir: Vector3 = _get_manual_kick_dir(_get_aim_origin()) if (get_combined_move_input().length_squared() > 0.04 or _charge_aim_dir.length_squared() < 0.01) else _charge_aim_dir
			_active_kick_action = &""
			_kick_charge = 0.0
			_kick_hold_elapsed = 0.0
			_charge_finesse = false
			_charge_driven = false
			_charge_aim_dir = Vector3.ZERO
			_update_charge_bar()
			if is_ball_in_kick_reach():
				_clear_kick_buffer()
				_execute_kick(released_type, released_charge, released_spin, rel_finesse, rel_driven, release_dir)
			else:
				_buffered_kick_type = released_type
				_buffered_kick_charge = released_charge
				_buffered_kick_spin = released_spin
				_buffered_kick_finesse = rel_finesse
				_buffered_kick_driven = rel_driven
				_buffered_kick_dir = release_dir
				_buffered_kick_timer = kick_buffer_duration

	if _active_kick_action == &"":
		var want_tackle_pass: bool = _is_kick_action_just_pressed(&"kick_pass") and should_tackle_instead_of_kick()
		var want_tackle_shot: bool = _is_kick_action_just_pressed(&"kick_shot") and (not is_ball_in_kick_reach()) and should_tackle_instead_of_kick()
		if want_tackle_pass or want_tackle_shot:
			try_standing_tackle()
			return
		var next_action: StringName = _pick_pressed_kick_action()
		if next_action != &"":
			_active_kick_action = next_action
			_kick_charge = 0.0
			_kick_hold_elapsed = 0.0
			_charge_aim_dir = _get_manual_kick_dir(_get_aim_origin())
			_charge_finesse = Input.is_action_pressed("close_control")
			_charge_driven = Input.is_action_pressed("sprint")
			_update_charge_bar()

	if _buffered_kick_type != &"":
		if is_ball_in_kick_reach():
			var buffered_type: StringName = _buffered_kick_type
			var buffered_charge: float = _buffered_kick_charge
			var buffered_spin: float = _buffered_kick_spin
			var buffered_fin: bool = _buffered_kick_finesse
			var buffered_drv: bool = _buffered_kick_driven
			var buffered_dir: Vector3 = _buffered_kick_dir
			_clear_kick_buffer()
			_execute_kick(buffered_type, buffered_charge, buffered_spin, buffered_fin, buffered_drv, buffered_dir)
		else:
			_buffered_kick_timer -= delta
			if _buffered_kick_timer <= 0.0:
				_clear_kick_buffer()

func _pick_pressed_kick_action() -> StringName:
	for action_name: StringName in [&"kick_shot", &"kick_pass", &"kick_lob", &"kick_through"]:
		if _is_kick_action_just_pressed(action_name):
			return action_name
	for action_name: StringName in [&"kick_shot", &"kick_pass", &"kick_lob", &"kick_through"]:
		if _is_kick_action_pressed(action_name):
			return action_name
	return &""

func _action_to_kick_type(action_name: StringName) -> StringName:
	match action_name:
		&"kick_pass":
			return &"pass"
		&"kick_through":
			return &"through"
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
	_buffered_kick_dir = Vector3.ZERO
	_buffered_kick_finesse = false
	_buffered_kick_driven = false

func _get_spin_dir() -> float:
	var left: float = 1.0 if Input.is_action_pressed("spin_left") else 0.0
	var right: float = 1.0 if Input.is_action_pressed("spin_right") else 0.0
	return left - right

func _has_lost_ball_for_charge() -> bool:
	if not is_instance_valid(_ball):
		return true
	var poss_actor: Node3D = _ball.call("get_possession_actor") as Node3D if _ball.has_method("get_possession_actor") else null
	if is_instance_valid(poss_actor) and poss_actor != self:
		if _match_context != null and _match_context.has_method("get_team_side"):
			if int(_match_context.call("get_team_side", poss_actor)) != int(_match_context.call("get_team_side", self)):
				return true
		else:
			return true
	var to_ball := Vector3(_ball.global_position.x - global_position.x, 0.0, _ball.global_position.z - global_position.z)
	if to_ball.length_squared() > 3.2 * 3.2:
		return true
	return false

func _can_show_charge_bar() -> bool:
	if use_diegetic_ground_charge:
		return false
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
	var move_in: Vector2 = get_combined_move_input()
	var mouse_active: bool = _aim_reticle != null and _aim_reticle.has_method("is_mouse_aim_active") and bool(_aim_reticle.call("is_mouse_aim_active"))
	if move_in.length_squared() > 0.04 and not mouse_active:
		return Vector3(move_in.x, 0.0, move_in.y).normalized()
	if _aim_reticle != null and not mouse_active and _aim_reticle.has_method("get_directional_aim"):
		var dir_aim: Vector3 = _aim_reticle.call("get_directional_aim") as Vector3
		var flat_aim := Vector3(dir_aim.x, 0.0, dir_aim.z)
		if flat_aim.length_squared() > 0.01:
			return flat_aim.normalized()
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

func _update_locked_pass_target() -> void:
	if _ball == null or _pass_targets.is_empty():
		_locked_pass_target = null
		return
	var bpos: Vector3 = _ball.global_position
	var flat_dist: float = Vector2(bpos.x - global_position.x, bpos.z - global_position.z).length()
	if flat_dist > 4.8 and _active_kick_action == &"":
		_locked_pass_target = null
		return
	var has_char_targets: bool = false
	for t: Node3D in _pass_targets:
		if is_instance_valid(t) and t is CharacterBody3D:
			has_char_targets = true
			break
	if not has_char_targets:
		_locked_pass_target = null
		return
	var manual_dir: Vector3 = _get_manual_kick_dir(bpos)
	var charge_ref: float = _kick_charge if _active_kick_action == &"kick_pass" else 0.35
	_locked_pass_target = _resolve_best_pass_target(manual_dir, bpos, charge_ref)

func _resolve_best_pass_target(manual_dir: Vector3, origin: Vector3, charge: float) -> Node3D:
	var cone_rad: float = deg_to_rad(pass_lock_cone_deg)
	var desired_dist: float = lerpf(8.0, 32.0, clampf(charge, 0.0, 1.0))
	var opps: Array[CharacterBody3D] = _get_contact_opponents()
	var best_target: Node3D = null
	var best_score: float = -INF
	for target: Node3D in _pass_targets:
		if target == null or not is_instance_valid(target) or not (target is CharacterBody3D):
			continue
		var t_pos: Vector3 = target.global_position
		var to_t := Vector3(t_pos.x - origin.x, 0.0, t_pos.z - origin.z)
		var dist: float = to_t.length()
		if dist < 1.8 or dist > 48.0:
			continue
		var angle: float = manual_dir.angle_to(to_t / dist)
		if angle > cone_rad:
			continue
		var angle_score: float = (1.0 - angle / cone_rad) * 2.4
		var dist_score: float = -absf(dist - desired_dist) * 0.035
		var lane_score: float = 0.0
		var seg_a := Vector2(origin.x, origin.z)
		var seg_b := Vector2(t_pos.x, t_pos.z)
		var ab: Vector2 = seg_b - seg_a
		var ab_len_sq: float = maxf(0.001, ab.length_squared())
		for opp: CharacterBody3D in opps:
			var o2 := Vector2(opp.global_position.x, opp.global_position.z)
			var proj_t: float = clampf((o2 - seg_a).dot(ab) / ab_len_sq, 0.0, 1.0)
			var d_lane: float = o2.distance_to(seg_a + ab * proj_t)
			if d_lane < 1.4:
				lane_score -= 1.2
		var total: float = angle_score + dist_score + lane_score
		if total > best_score:
			best_score = total
			best_target = target
	return best_target

func _compute_lane_avoid_curve(origin: Vector3, target_pos: Vector3, base_dir: Vector3) -> Dictionary:
	var seg_a := Vector2(origin.x, origin.z)
	var seg_b := Vector2(target_pos.x, target_pos.z)
	var ab: Vector2 = seg_b - seg_a
	var ab_len_sq: float = maxf(0.001, ab.length_squared())
	for opp: CharacterBody3D in _get_contact_opponents():
		var o2 := Vector2(opp.global_position.x, opp.global_position.z)
		var proj_t: float = (o2 - seg_a).dot(ab) / ab_len_sq
		if proj_t <= 0.12 or proj_t >= 0.88:
			continue
		var closest: Vector2 = seg_a + ab * proj_t
		var perp: Vector2 = o2 - closest
		var d: float = perp.length()
		if d < 1.3:
			var right_axis: Vector3 = base_dir.cross(Vector3.UP).normalized()
			var blocker_side: float = Vector3(opp.global_position.x - closest.x, 0.0, opp.global_position.z - closest.y).dot(right_axis)
			var curve_sign: float = -1.0 if blocker_side >= 0.0 else 1.0
			var angled_dir: Vector3 = base_dir.rotated(Vector3.UP, curve_sign * deg_to_rad(6.5)).normalized()
			return {"dir": angled_dir, "spin_y": -curve_sign * 6.5}
	return {"dir": base_dir, "spin_y": 0.0}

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
	var target_goal_x: float = goal_mouth_x
	if _match_context != null and _match_context.has_method("get_attack_goal_x") and _match_context.has_method("get_team_side"):
		target_goal_x = float(_match_context.call("get_attack_goal_x", int(_match_context.call("get_team_side", self))))
	var attack_sign: float = signf(target_goal_x - origin.x)
	if absf(target_goal_x - origin.x) <= 0.1 or manual_dir.x * attack_sign <= 0.05:
		return manual_dir
	var t_goal: float = (target_goal_x - origin.x) / manual_dir.x
	var aim_z: float = origin.z + manual_dir.z * t_goal
	var mouse_active: bool = _aim_reticle != null and _aim_reticle.has_method("is_mouse_aim_active") and bool(_aim_reticle.call("is_mouse_aim_active"))
	var target_z: float = clampf(aim_z, -goal_assist_half_z, goal_assist_half_z)
	var cone_rad: float = deg_to_rad(shot_assist_cone_deg)
	var blend: float = shot_assist_blend
	if not mouse_active and absf(target_goal_x - origin.x) <= 36.0 and absf(origin.z) <= 22.0 and manual_dir.x * attack_sign > 0.15:
		if manual_dir.z < -0.22:
			target_z = -2.65
		elif manual_dir.z > 0.22:
			target_z = 2.65
		else:
			target_z = clampf(aim_z, -2.4, 2.4)
		cone_rad = deg_to_rad(48.0)
		blend = 0.98
	var to_goal := Vector3(target_goal_x - origin.x, 0.0, target_z - origin.z)
	if to_goal.length() < kick_min_aim_dist:
		return manual_dir
	var goal_dir: Vector3 = to_goal.normalized()
	var angle: float = manual_dir.angle_to(goal_dir)
	if angle > cone_rad or angle < 0.0001:
		return manual_dir
	var turn_sign: float = 1.0 if manual_dir.cross(goal_dir).y >= 0.0 else -1.0
	return manual_dir.rotated(Vector3.UP, turn_sign * angle * blend).normalized()

func _execute_kick(kick_type: StringName, charge: float, spin_dir: float = 0.0, is_finesse_flag: bool = false, is_driven_flag: bool = false, override_dir: Vector3 = Vector3.ZERO) -> void:
	if _ball == null or not _ball.has_method("request_kick"):
		return
	var c: float = clampf(charge, 0.0, 1.0)
	var origin: Vector3 = _get_aim_origin()
	var flat_override := Vector3(override_dir.x, 0.0, override_dir.z)
	var dir: Vector3 = flat_override.normalized() if flat_override.length_squared() > 0.01 else _get_manual_kick_dir(origin)
	var horiz_speed: float = 0.0
	var vertical_vel: float = 0.0
	var is_lob: bool = false
	var initial_ang_vel: Vector3 = Vector3.ZERO
	var right_axis: Vector3 = dir.cross(Vector3.UP).normalized()
	var targeted_receiver: Node3D = null
	match kick_type:
		&"through":
			var locked_tb: Node3D = _resolve_best_pass_target(dir, origin, maxf(c, 0.55))
			if is_instance_valid(locked_tb) and locked_tb is CharacterBody3D:
				targeted_receiver = locked_tb
				var tb_pos: Vector3 = locked_tb.global_position
				var tb_vel: Vector3 = (locked_tb as CharacterBody3D).velocity
				var forward_lead := Vector3(dir.x, 0.0, dir.z) * lerpf(5.5, 11.5, c)
				var space_pos: Vector3 = tb_pos + Vector3(tb_vel.x, 0.0, tb_vel.z) * 0.55 + forward_lead
				space_pos.x = clampf(space_pos.x, -pitch_half_extents.x + 1.5, pitch_half_extents.x - 1.5)
				space_pos.z = clampf(space_pos.z, -pitch_half_extents.y + 1.5, pitch_half_extents.y - 1.5)
				var to_space := Vector3(space_pos.x - origin.x, 0.0, space_pos.z - origin.z)
				var sp_dist: float = to_space.length()
				if sp_dist >= kick_min_aim_dist:
					dir = to_space / sp_dist
				horiz_speed = clampf(sqrt(4.2 * 4.2 + 2.0 * 3.1 * sp_dist), 11.0, 23.0)
			else:
				horiz_speed = lerpf(12.5, 21.5, c)
			vertical_vel = 0.0
			right_axis = dir.cross(Vector3.UP).normalized()
			kick_type = &"pass"
		&"pass":
			var locked: Node3D = _resolve_best_pass_target(dir, origin, c)
			if is_instance_valid(locked) and locked is CharacterBody3D:
				targeted_receiver = locked
				var t_pos: Vector3 = locked.global_position
				var t_vel: Vector3 = (locked as CharacterBody3D).velocity
				var raw_dist: float = Vector2(t_pos.x - origin.x, t_pos.z - origin.z).length()
				var est_flight: float = clampf(raw_dist / 13.0, 0.08, 0.65)
				var lead_pos: Vector3 = t_pos + Vector3(t_vel.x, 0.0, t_vel.z) * est_flight
				var to_lead := Vector3(lead_pos.x - origin.x, 0.0, lead_pos.z - origin.z)
				var target_dist: float = to_lead.length()
				if target_dist >= kick_min_aim_dist:
					dir = to_lead / target_dist
				var curve_info: Dictionary = _compute_lane_avoid_curve(origin, lead_pos, dir)
				dir = curve_info["dir"] as Vector3
				var lane_spin: float = float(curve_info["spin_y"])
				# Kinematic ground-friction pass weight: short passes gentle, long passes crisp.
				var v_arrive: float = clampf(3.0 + target_dist * 0.08, 3.0, 5.4)
				horiz_speed = clampf(sqrt(v_arrive * v_arrive + 2.0 * 3.1 * target_dist), 7.8, 22.0)
				vertical_vel = 0.0
				if spin_dir != 0.0:
					initial_ang_vel += Vector3.UP * (spin_dir * lerpf(pass_curl_spin_min, pass_curl_spin_max, c))
				elif absf(lane_spin) > 0.1:
					initial_ang_vel += Vector3.UP * lane_spin
			else:
				dir = _apply_pass_assist(dir, origin)
				horiz_speed = lerpf(pass_min_speed, pass_max_speed, c)
				vertical_vel = 0.0
				if spin_dir != 0.0:
					initial_ang_vel += Vector3.UP * (spin_dir * lerpf(pass_curl_spin_min, pass_curl_spin_max, c))
			right_axis = dir.cross(Vector3.UP).normalized()
		&"shot":
			var is_finesse: bool = is_finesse_flag or Input.is_action_pressed("close_control")
			var is_driven: bool = (not is_finesse) and (is_driven_flag or Input.is_action_pressed("sprint")) and c <= 0.65
			var saved_blend: float = shot_assist_blend
			if is_finesse:
				shot_assist_blend = 0.72
			dir = _apply_shot_assist(dir, origin)
			shot_assist_blend = saved_blend
			right_axis = dir.cross(Vector3.UP).normalized()
			var dist_to_goal: float = maxf(6.0, absf(goal_mouth_x - origin.x))
			if is_finesse:
				horiz_speed = lerpf(15.5, 21.5, c)
				vertical_vel = lerpf(1.4, 3.6, c)
				initial_ang_vel += -right_axis * lerpf(8.0, 14.0, c)
				var auto_curl_sign: float = spin_dir if spin_dir != 0.0 else (-1.0 if origin.z >= 0.0 else 1.0)
				initial_ang_vel += Vector3.UP * (auto_curl_sign * finesse_curl_spin)
			elif is_driven:
				var dt: float = clampf(c / 0.65, 0.0, 1.0)
				horiz_speed = lerpf(21.0, 26.5, dt)
				vertical_vel = lerpf(0.5, 1.35, dt)
				initial_ang_vel += -right_axis * lerpf(10.0, 18.0, dt)
				if spin_dir != 0.0:
					initial_ang_vel += Vector3.UP * (spin_dir * lerpf(shot_curl_spin_min, shot_curl_spin_max, dt))
			else:
				# Nonlinear sweet-spot elevation: <= 80% stays dangerous under crossbar; >80% risks blasting high.
				horiz_speed = lerpf(shot_min_speed, shot_max_speed, c)
				if c <= 0.80:
					var sweet_top: float = clampf(2.6 + dist_to_goal * 0.07, 2.8, 4.4)
					vertical_vel = lerpf(1.1, sweet_top, c / 0.80)
				else:
					vertical_vel = lerpf(clampf(2.6 + dist_to_goal * 0.07, 2.8, 4.4), shot_max_vy, (c - 0.80) / 0.20)
				initial_ang_vel += -right_axis * lerpf(shot_topspin_min, shot_topspin_max, c)
				if spin_dir != 0.0:
					initial_ang_vel += Vector3.UP * (spin_dir * lerpf(shot_curl_spin_min, shot_curl_spin_max, c))
		&"lob":
			var locked_lob: Node3D = _resolve_best_pass_target(dir, origin, c)
			if is_instance_valid(locked_lob) and locked_lob is CharacterBody3D:
				targeted_receiver = locked_lob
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
	if is_instance_valid(targeted_receiver):
		pass_targeted.emit(self, targeted_receiver, kick_type)
		if kick_type == &"pass" and (Input.is_action_pressed("trigger_run") or Input.is_action_pressed("spin_right") or is_driven_flag or Input.is_action_pressed("sprint")):
			give_and_go_requested.emit(self, targeted_receiver)
