extends CharacterBody3D
class_name OpponentController

signal standing_tackle_started(lunge_dir: Vector3)
signal skill_move_started(skill_name: StringName, side: StringName)
signal tackle_staggered(duration: float)
signal shoulder_barge_started(side: StringName)
signal foul_committed(offender: Node3D, victim: Node3D, foul_pos: Vector3, is_slide: bool)

enum AIState {
	DEFEND_JOCKEY,
	PRESS_CONTEST,
	TACKLE_LUNGE,
	RECOVER,
	CHASE_LOOSE,
	ATTACK_DRIBBLE,
	ATTACK_SHOOT,
	SUPPORT_GK_BUILDUP,
	PASS_BALL,
	OFFBALL_POSITION,
}

const SHOT_VARIANCE_PATTERN: Array[float] = [0.35, -0.55, 0.85, -0.25, -0.90, 0.60]

@export var jog_speed: float = 4.9
@export var jog_accel: float = 18.0
@export var jog_decel: float = 22.0
@export var jog_turn_rate_high: float = 9.5

@export var sprint_speed: float = 7.45
@export var sprint_accel: float = 15.0
@export var sprint_decel: float = 17.0
@export var sprint_turn_rate_high: float = 6.2

@export var close_control_speed: float = 3.3
@export var close_control_accel: float = 28.0
@export var close_control_decel: float = 30.0
@export var close_control_turn_rate_high: float = 15.5

@export var turn_brake_factor: float = 0.68
@export var turn_rate_low_speed: float = 19.0
@export var facing_turn_speed: float = 16.0
@export var max_yaw_rate_moving: float = 7.5
@export var max_yaw_rate_idle: float = 5.0

@export var pitch_half_extents: Vector2 = Vector2(20.0, 12.5)
@export var body_radius: float = 0.35

@export var team_side: int = 1
@export var formation_slot_index: int = 0
@export var decision_interval: float = 0.12
@export var teammate_separation_dist: float = 5.5

@export var stamina_enabled: bool = true
@export var sprint_drain_rate: float = 0.042
@export var jog_regen_rate: float = 0.12
@export var idle_regen_rate: float = 0.15
@export var low_stamina_threshold: float = 0.25

@export var player_path: NodePath
@export var ball_path: NodePath
@export var home_gk_path: NodePath
@export var away_gk_path: NodePath
@export var spawn_position: Vector3 = Vector3(6.0, 0.0, 0.0)
@export var spawn_yaw_rad: float = PI
@export var attack_goal_x: float = -20.0
@export var defend_goal_x: float = 20.0
@export var goal_mouth_half_z: float = 3.1

@export var tackle_reach: float = 1.45
@export var tackle_max_height: float = 0.85
@export var tackle_cone_cos: float = 0.25
@export var tackle_lunge_speed: float = 6.8
@export var tackle_active_duration: float = 0.16
@export var tackle_hit_push_speed: float = 6.2
@export var tackle_victim_lockout: float = 0.45
@export var tackle_victim_stagger: float = 0.38
@export var tackle_hit_cooldown: float = 0.25
@export var tackle_miss_recovery_duration: float = 0.45
@export var tackle_miss_cooldown: float = 0.40
@export var tackle_miss_speed_scale: float = 0.40
@export var stagger_speed_scale: float = 0.45
@export var tackle_trigger_dist: float = 1.40
@export var tackle_reaction_delay: float = 0.36

@export var shoot_range_x: float = -3.5
@export var shoot_open_range_x: float = 2.0
@export var shoot_max_abs_z: float = 9.5
@export var kick_reach: float = 1.25
@export var ai_pass_kick_reach: float = 1.05
@export var kick_max_height: float = 0.95
@export var shot_min_speed: float = 15.5
@export var shot_max_speed: float = 21.0
@export var shot_min_vy: float = 1.0
@export var shot_max_vy: float = 3.2
@export var shot_topspin_min: float = 8.0
@export var shot_topspin_max: float = 18.0
@export var shot_aim_variance_z: float = 0.75
@export var shot_charge_min: float = 0.22
@export var shot_charge_max: float = 0.38
@export var shot_cooldown_duration: float = 0.65
@export var jockey_standoff_dist: float = 2.35
@export var jockey_danger_standoff: float = 1.45
@export var press_trigger_x: float = -4.0
@export var avoid_player_dist: float = 4.6

@export var charge_bar_base_y: float = 2.05
@export var charge_bar_max_height: float = 1.0
@export var charge_color_low: Color = Color(1.0, 0.92, 0.12, 1.0)
@export var charge_color_mid: Color = Color(1.0, 0.52, 0.08, 1.0)
@export var charge_color_high: Color = Color(0.95, 0.14, 0.12, 1.0)

var _player: CharacterBody3D = null
var _ball: RigidBody3D = null
var _home_gk: CharacterBody3D = null
var _away_gk: CharacterBody3D = null
var _match_context: MatchContext = null
var _team_coordinator: TeamCoordinator = null
var _charge_bar: MeshInstance3D = null
var _charge_bar_mat: StandardMaterial3D = null

var _ai_enabled: bool = true
var _ai_state: AIState = AIState.CHASE_LOOSE
var _current_band: StringName = &"jog"

var _decision_timer: float = 0.0
var _cached_decision: Dictionary = {}
var _last_brain_action: StringName = &""
var _pass_cooldown_timer: float = 0.0
var _position_brain: PositionBrain = null
var _cached_brain_line: StringName = &""
var _last_intent_label: StringName = &""
var _last_offball_decision: Dictionary = {}
var _offball_eval_timer: float = 0.0
var _cached_offball_role: int = -1
var _cached_offball_target: Vector3 = Vector3.ZERO
var _cached_offball_band: StringName = &"jog"
var _cached_offball_face: Vector3 = Vector3.ZERO

var _tackle_active_timer: float = 0.0
var _tackle_recovery_timer: float = 0.0
var _tackle_cooldown_timer: float = 0.0
var _tackle_reaction_timer: float = 0.0
var _stagger_timer: float = 0.0
var _stagger_push_timer: float = 0.0
var _stagger_push_vel: Vector3 = Vector3.ZERO
var _tackle_hit_ball: bool = false
var _tackle_foul_emitted: bool = false
var _tackle_dir: Vector3 = Vector3.LEFT
var _stamina: float = 1.0
var _wrong_foot_timer: float = 0.0

var _shot_charging: bool = false
var _shot_is_lob: bool = false
var _kick_charge: float = 0.0
var _shot_charge_target: float = 0.30
var _shot_target_pos: Vector3 = Vector3(-20.0, 0.0, 0.0)
var _shot_cooldown_timer: float = 0.0
var _shot_variance_idx: int = 0

var _evade_side: float = 1.0
var _evade_commit_timer: float = 0.0
var _wrap_side: float = 1.0
var _wrap_commit_timer: float = 0.0
var _is_beaten_recovering: bool = false
var _last_yaw_step_sign: float = 0.0
var _yaw_flip_hold_timer: float = 0.0
var _skill_cooldown_timer: float = 0.0
var _skill_alt_idx: int = 0
var _carry_time: float = 0.0
var human_team_defer_on_ball: bool = false
var difficulty_level: int = 1


func _get_attack_dir_x() -> float:
	if is_instance_valid(_match_context):
		return _match_context.get_attack_dir_x(team_side)
	return -float(team_side)


func _get_defend_dir_x() -> float:
	if is_instance_valid(_match_context):
		return _match_context.get_defend_dir_x(team_side)
	return float(team_side)


func _ready() -> void:
	if not player_path.is_empty():
		_player = get_node_or_null(player_path) as CharacterBody3D
	elif get_parent() != null:
		_player = get_parent().get_node_or_null("Player") as CharacterBody3D

	if not ball_path.is_empty():
		_ball = get_node_or_null(ball_path) as RigidBody3D
	elif get_parent() != null:
		_ball = get_parent().get_node_or_null("Ball") as RigidBody3D

	if not home_gk_path.is_empty():
		_home_gk = get_node_or_null(home_gk_path) as CharacterBody3D
	elif get_parent() != null:
		_home_gk = get_parent().get_node_or_null("HomeGK") as CharacterBody3D

	if not away_gk_path.is_empty():
		_away_gk = get_node_or_null(away_gk_path) as CharacterBody3D
	elif get_parent() != null:
		_away_gk = get_parent().get_node_or_null("AwayGK") as CharacterBody3D

	_charge_bar = get_node_or_null("ChargeBar") as MeshInstance3D
	if _charge_bar != null:
		var bar_source: Material = _charge_bar.get_active_material(0)
		if bar_source is StandardMaterial3D:
			_charge_bar_mat = (bar_source as StandardMaterial3D).duplicate() as StandardMaterial3D
			_charge_bar.material_override = _charge_bar_mat
		_charge_bar.visible = false

	if _ball != null and _ball.has_method("register_actor"):
		_ball.call("register_actor", self)
	_offball_eval_timer = float(formation_slot_index % 10) * 0.010
	_cached_offball_role = -1


func set_player(node: CharacterBody3D) -> void:
	_player = node


func set_home_gk(node: CharacterBody3D) -> void:
	_home_gk = node


func set_away_gk(node: CharacterBody3D) -> void:
	_away_gk = node


func set_match_context(ctx: MatchContext) -> void:
	_match_context = ctx


func set_team_coordinator(coord: TeamCoordinator) -> void:
	_team_coordinator = coord


func set_team_side(side: int) -> void:
	team_side = -1 if side < 0 else 1
	attack_goal_x = -float(team_side) * pitch_half_extents.x
	defend_goal_x = float(team_side) * pitch_half_extents.x


func set_pitch_half_extents(extents: Vector2) -> void:
	pitch_half_extents = extents
	attack_goal_x = -float(team_side) * pitch_half_extents.x
	defend_goal_x = float(team_side) * pitch_half_extents.x


func set_ball(node: RigidBody3D) -> void:
	if _ball == node:
		return
	if is_instance_valid(_ball) and _ball.has_method("unregister_actor"):
		_ball.call("unregister_actor", self)
	_ball = node
	if is_instance_valid(_ball) and _ball.has_method("register_actor"):
		_ball.call("register_actor", self)
	var player_visual: Node = get_node_or_null("PlayerVisual")
	if player_visual != null and player_visual.has_method("bind_ball"):
		player_visual.call("bind_ball", _ball)


func set_ai_enabled(enabled: bool) -> void:
	_ai_enabled = enabled
	if not _ai_enabled:
		_cancel_shot_charge()
		_tackle_reaction_timer = 0.0


func is_ai_enabled() -> bool:
	return _ai_enabled


func get_speed_band() -> StringName:
	return _current_band


func get_locomotion_velocity() -> Vector3:
	return Vector3(velocity.x, 0.0, velocity.z)


func get_facing_direction() -> Vector3:
	var fwd: Vector3 = global_transform.basis.x
	fwd.y = 0.0
	return fwd.normalized() if fwd.length_squared() > 0.0001 else Vector3.LEFT


func is_close_control_active() -> bool:
	return _current_band == &"close_control"


func is_sprint_active() -> bool:
	return _current_band == &"sprint"


func is_charging_kick() -> bool:
	return _shot_charging


func is_preparing_kick() -> bool:
	if _shot_charging:
		return true
	if _ai_state == AIState.ATTACK_DRIBBLE:
		var act: StringName = _cached_decision.get("action", &"") as StringName
		if (act == &"PASS" or act == &"CLEAR") and _pass_cooldown_timer <= 0.0:
			return true
		if act == &"SHOOT" and _shot_cooldown_timer <= 0.0:
			return true
	return false


func get_kick_charge() -> float:
	return _kick_charge


func get_active_kick_type() -> StringName:
	if not _shot_charging:
		return &""
	return &"lob" if _shot_is_lob else &"shot"


func is_tackling() -> bool:
	return _tackle_active_timer > 0.0


func is_tackle_recovering() -> bool:
	return _tackle_recovery_timer > 0.0


func is_staggered() -> bool:
	return _stagger_timer > 0.0


func get_stamina() -> float:
	return _stamina


func can_start_tackle() -> bool:
	return _tackle_active_timer <= 0.0 and _tackle_recovery_timer <= 0.0 and _tackle_cooldown_timer <= 0.0 and _stagger_timer <= 0.0


func get_ai_state() -> AIState:
	return _ai_state


func get_brain_name() -> StringName:
	if _position_brain != null:
		return _position_brain.get_brain_name()
	if is_instance_valid(_team_coordinator):
		return _team_coordinator.get_brain_line(self)
	return &"STANDALONE"


func get_intent_label() -> StringName:
	return _last_intent_label


func get_last_decision() -> Dictionary:
	return _cached_decision.duplicate()


func _ensure_position_brain() -> PositionBrain:
	var line: StringName = &"MID"
	if is_instance_valid(_team_coordinator):
		line = _team_coordinator.get_brain_line(self)
	if _position_brain == null or _cached_brain_line != line:
		_cached_brain_line = line
		_position_brain = PositionBrain.for_line(line)
	return _position_brain


func get_ai_state_name() -> StringName:
	match _ai_state:
		AIState.DEFEND_JOCKEY:
			return &"DEFEND_JOCKEY"
		AIState.PRESS_CONTEST:
			return &"PRESS_CONTEST"
		AIState.TACKLE_LUNGE:
			return &"TACKLE_LUNGE"
		AIState.RECOVER:
			return &"RECOVER"
		AIState.CHASE_LOOSE:
			return &"CHASE_LOOSE"
		AIState.ATTACK_DRIBBLE:
			return &"ATTACK_DRIBBLE"
		AIState.ATTACK_SHOOT:
			return &"ATTACK_SHOOT"
		AIState.SUPPORT_GK_BUILDUP:
			return &"SUPPORT_GK_BUILDUP"
		AIState.PASS_BALL:
			return &"PASS_BALL"
		AIState.OFFBALL_POSITION:
			return &"OFFBALL_POSITION"
	return &"DEFEND_JOCKEY"


func try_standing_tackle() -> bool:
	if not can_start_tackle():
		return false
	var dir: Vector3 = get_facing_direction()
	if is_instance_valid(_ball):
		var to_ball := Vector3(_ball.global_position.x - global_position.x, 0.0, _ball.global_position.z - global_position.z)
		var dist: float = to_ball.length()
		if dist <= tackle_reach + 1.2 and dist >= 0.01:
			dir = to_ball / dist
	_cancel_shot_charge()
	_tackle_reaction_timer = 0.0
	_tackle_active_timer = tackle_active_duration
	_tackle_hit_ball = false
	_tackle_foul_emitted = false
	_tackle_dir = dir
	_ai_state = AIState.TACKLE_LUNGE
	_current_band = &"sprint"
	rotation.y = atan2(-_tackle_dir.z, _tackle_dir.x)
	standing_tackle_started.emit(_tackle_dir)
	_check_tackle_hit()
	return true


func apply_tackle_stagger(duration: float = 0.38) -> void:
	var clamped_dur: float = maxf(0.0, duration)
	_stagger_timer = maxf(_stagger_timer, clamped_dur)
	_cancel_shot_charge()
	_tackle_reaction_timer = 0.0
	velocity *= 0.5
	velocity.y = 0.0
	tackle_staggered.emit(clamped_dur)


func apply_tackle_knockback(push_vel: Vector3, duration: float = 0.14) -> void:
	_stagger_push_vel = Vector3(push_vel.x, 0.0, push_vel.z)
	_stagger_push_timer = maxf(_stagger_push_timer, maxf(0.0, duration))


func apply_wrong_foot_delay(duration: float = 0.28) -> void:
	_wrong_foot_timer = maxf(_wrong_foot_timer, maxf(0.0, duration))
	_tackle_reaction_timer = 0.0


func reset_to_start() -> void:
	position = spawn_position
	velocity = Vector3.ZERO
	rotation = Vector3(0.0, spawn_yaw_rad, 0.0)
	if is_inside_tree():
		PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, global_transform)
		PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
	_ai_state = AIState.CHASE_LOOSE
	_current_band = &"jog"
	_tackle_active_timer = 0.0
	_tackle_recovery_timer = 0.0
	_tackle_cooldown_timer = 0.0
	_tackle_reaction_timer = 0.0
	_stagger_timer = 0.0
	_stagger_push_timer = 0.0
	_stagger_push_vel = Vector3.ZERO
	_tackle_hit_ball = false
	_tackle_foul_emitted = false
	_stamina = 1.0
	_wrong_foot_timer = 0.0
	_tackle_dir = Vector3(-float(team_side), 0.0, 0.0)
	_shot_cooldown_timer = 0.0
	_shot_variance_idx = 0
	_shot_target_pos = Vector3(attack_goal_x, 0.0, 0.0)
	_evade_side = 1.0
	_evade_commit_timer = 0.0
	_wrap_side = 1.0
	_wrap_commit_timer = 0.0
	_is_beaten_recovering = false
	_last_yaw_step_sign = 0.0
	_yaw_flip_hold_timer = 0.0
	_skill_cooldown_timer = 0.0
	_skill_alt_idx = 0
	_shot_is_lob = false
	_decision_timer = 0.0
	_cached_decision = {}
	_last_brain_action = &""
	_pass_cooldown_timer = 0.0
	_position_brain = null
	_cached_brain_line = &""
	_last_intent_label = &""
	_last_offball_decision = {}
	_offball_eval_timer = float(formation_slot_index % 10) * 0.010
	_cached_offball_role = -1
	_cancel_shot_charge()
	var player_visual: Node = get_node_or_null("PlayerVisual")
	if player_visual != null and player_visual.has_method("reset_visual"):
		player_visual.call("reset_visual")
	reset_physics_interpolation()


func _physics_process(delta: float) -> void:
	if not _ai_enabled:
		_cancel_shot_charge()
		var stop_vel := Vector3(velocity.x, 0.0, velocity.z).move_toward(Vector3.ZERO, jog_decel * delta)
		velocity = stop_vel
		if not velocity.is_zero_approx():
			move_and_slide()
		_clamp_to_pitch()
		return

	_tackle_cooldown_timer = maxf(0.0, _tackle_cooldown_timer - delta)
	_tackle_recovery_timer = maxf(0.0, _tackle_recovery_timer - delta)
	_stagger_timer = maxf(0.0, _stagger_timer - delta)
	_shot_cooldown_timer = maxf(0.0, _shot_cooldown_timer - delta)
	_pass_cooldown_timer = maxf(0.0, _pass_cooldown_timer - delta)
	_decision_timer = maxf(0.0, _decision_timer - delta)
	_offball_eval_timer = maxf(0.0, _offball_eval_timer - delta)
	_evade_commit_timer = maxf(0.0, _evade_commit_timer - delta)
	_wrap_commit_timer = maxf(0.0, _wrap_commit_timer - delta)
	_yaw_flip_hold_timer = maxf(0.0, _yaw_flip_hold_timer - delta)
	_skill_cooldown_timer = maxf(0.0, _skill_cooldown_timer - delta)
	_wrong_foot_timer = maxf(0.0, _wrong_foot_timer - delta)

	if _tackle_active_timer > 0.0:
		_ai_state = AIState.TACKLE_LUNGE
		_current_band = &"sprint"
		var t_ratio: float = clampf(_tackle_active_timer / maxf(0.01, tackle_active_duration), 0.0, 1.0)
		var lunge_speed: float = tackle_lunge_speed * lerpf(0.65, 1.0, t_ratio)
		velocity = Vector3(_tackle_dir.x * lunge_speed, 0.0, _tackle_dir.z * lunge_speed)
		move_and_slide()
		_clamp_to_pitch()
		_face_direction(_tackle_dir, delta)
		_check_tackle_hit()
		_tackle_active_timer = maxf(0.0, _tackle_active_timer - delta)
		if _tackle_active_timer <= 0.0 and not _tackle_hit_ball:
			_tackle_recovery_timer = tackle_miss_recovery_duration
			_tackle_cooldown_timer = tackle_miss_recovery_duration + tackle_miss_cooldown
			var cap_speed: float = jog_speed * tackle_miss_speed_scale
			var horiz := Vector3(velocity.x, 0.0, velocity.z)
			if horiz.length() > cap_speed:
				velocity = horiz.normalized() * cap_speed
		return

	if _tackle_recovery_timer > 0.0 or _stagger_timer > 0.0:
		_ai_state = AIState.RECOVER
		_cancel_shot_charge()
		_tackle_reaction_timer = 0.0
		_current_band = &"close_control"
		if _stagger_push_timer > 0.0:
			_stagger_push_timer = maxf(0.0, _stagger_push_timer - delta)
			velocity = _stagger_push_vel
			move_and_slide()
			_clamp_to_pitch()
			_stagger_push_vel = _stagger_push_vel.move_toward(Vector3.ZERO, 12.0 * delta)
			return
		var scale_factor: float = tackle_miss_speed_scale if _tackle_recovery_timer > 0.0 else stagger_speed_scale
		var retreat_target := Vector3(defend_goal_x, 0.0, position.z)
		var to_goal := Vector3(retreat_target.x - position.x, 0.0, retreat_target.z - position.z)
		var move_dir: Vector3 = to_goal.normalized() if to_goal.length_squared() > 0.01 else Vector3.RIGHT
		var face_dir: Vector3 = get_facing_direction()
		var skip_recover_face: bool = false
		if is_instance_valid(_ball):
			var to_ball := Vector3(_ball.global_position.x - global_position.x, 0.0, _ball.global_position.z - global_position.z)
			if to_ball.length() < 0.35:
				skip_recover_face = true
			elif to_ball.length_squared() > 0.001:
				face_dir = to_ball.normalized()
		_apply_locomotion(move_dir, &"jog", scale_factor, delta)
		if not skip_recover_face:
			_face_direction(face_dir, delta)
		return

	if not is_instance_valid(_ball):
		_cancel_shot_charge()
		_apply_locomotion(Vector3.ZERO, &"jog", 1.0, delta)
		return

	var ball_pos: Vector3 = _ball.global_position
	var to_ball_flat := Vector3(ball_pos.x - global_position.x, 0.0, ball_pos.z - global_position.z)
	var ai_ball_dist: float = to_ball_flat.length()
	var to_ball_dir: Vector3 = to_ball_flat / ai_ball_dist if ai_ball_dist > 0.0001 else get_facing_direction()

	var own_gk: CharacterBody3D = _get_own_gk()
	var held_by_gk: bool = _ball.has_method("is_held_by_gk") and bool(_ball.call("is_held_by_gk"))
	if held_by_gk:
		_cancel_shot_charge()
		_tackle_reaction_timer = 0.0
		var holder: Node3D = _ball.call("get_gk_holder") as Node3D if _ball.has_method("get_gk_holder") else null
		if is_instance_valid(own_gk) and holder == own_gk:
			_ai_state = AIState.SUPPORT_GK_BUILDUP
			var pocket: Vector3
			if is_instance_valid(_team_coordinator) and is_instance_valid(_match_context):
				pocket = _team_coordinator.get_anchor(self)
			else:
				var open_side: float = -1.0 if (is_instance_valid(_player) and _player.global_position.z >= 0.0) else 1.0
				var target_x: float = clampf(-float(team_side) * 7.5, -pitch_half_extents.x + 2.0, pitch_half_extents.x - 2.0)
				var target_z: float = clampf(open_side * 5.8, -7.5, 7.5)
				if is_instance_valid(_player):
					var cand := Vector3(target_x, 0.0, target_z)
					var from_p := Vector3(cand.x - _player.global_position.x, 0.0, cand.z - _player.global_position.z)
					if from_p.length() < 4.5:
						var push_dir: Vector3 = from_p.normalized() if from_p.length_squared() > 0.001 else Vector3(float(team_side), 0.0, open_side).normalized()
						cand = _player.global_position + push_dir * 4.8
						target_x = clampf(cand.x, -pitch_half_extents.x + 2.0, pitch_half_extents.x - 2.0)
						target_z = clampf(cand.z, -7.5, 7.5)
				pocket = Vector3(target_x, 0.0, target_z)
			var to_pocket := Vector3(pocket.x - global_position.x, 0.0, pocket.z - global_position.z)
			var p_dist: float = to_pocket.length()
			var b_dir: Vector3 = to_pocket / p_dist if p_dist > 0.35 else Vector3.ZERO
			b_dir = _blend_with_separation(b_dir)
			var b_band: StringName = &"sprint" if p_dist > 6.5 else (&"jog" if p_dist > 1.2 else &"close_control")
			_apply_locomotion(b_dir, b_band, 1.0, delta)
			_face_direction(to_ball_dir, delta)
		else:
			_ai_state = AIState.DEFEND_JOCKEY
			var mid_pocket: Vector3
			if is_instance_valid(_team_coordinator) and is_instance_valid(_match_context):
				mid_pocket = _team_coordinator.get_anchor(self)
			else:
				mid_pocket = Vector3(float(team_side) * 3.5, 0.0, clampf(ball_pos.z * 0.4, -3.5, 3.5))
			var to_mid := Vector3(mid_pocket.x - global_position.x, 0.0, mid_pocket.z - global_position.z)
			var m_dist: float = to_mid.length()
			var d_dir: Vector3 = to_mid / m_dist if m_dist > 0.35 else Vector3.ZERO
			d_dir = _blend_with_separation(d_dir)
			var d_band: StringName = &"jog" if m_dist > 1.5 else &"close_control"
			_apply_locomotion(d_dir, d_band, 1.0, delta)
			_face_direction(to_ball_dir, delta)
		return

	if is_instance_valid(own_gk) and own_gk.has_method("is_sweeping") and bool(own_gk.call("is_sweeping")) and ai_ball_dist < 4.0:
		_cancel_shot_charge()
		_tackle_reaction_timer = 0.0
		_ai_state = AIState.DEFEND_JOCKEY
		var away_dir: Vector3 = (-to_ball_dir + Vector3(-float(team_side), 0.0, 0.0) * 0.35).normalized()
		_apply_locomotion(away_dir, &"jog", 0.85, delta)
		_face_direction(to_ball_dir, delta)
		return

	var poss_actor: Node3D = _ball.call("get_possession_actor") as Node3D if _ball.has_method("get_possession_actor") else null
	var ai_locked: bool = bool(_ball.call("is_actor_touch_locked", self)) if _ball.has_method("is_actor_touch_locked") else false

	if _shot_charging:
		var charge_opp: CharacterBody3D = _get_nearest_opponent(ball_pos)
		var charge_opp_dist: float = Vector2(ball_pos.x - charge_opp.global_position.x, ball_pos.z - charge_opp.global_position.z).length() if is_instance_valid(charge_opp) else INF
		_ai_state = AIState.ATTACK_SHOOT
		_current_band = &"close_control"
		var opp_stole: bool = is_instance_valid(charge_opp) and poss_actor == charge_opp and charge_opp_dist < 1.15
		if ai_ball_dist > 1.65 or opp_stole:
			_cancel_shot_charge()
		else:
			_kick_charge = clampf(_kick_charge + delta / 0.85, 0.0, 1.0)
			_update_charge_bar()
			var to_target := Vector3(_shot_target_pos.x - ball_pos.x, 0.0, _shot_target_pos.z - ball_pos.z)
			var shot_dir: Vector3 = to_target.normalized() if to_target.length_squared() > 0.0001 else Vector3(-float(team_side), 0.0, 0.0)
			var max_reach: float = _get_max_ai_kick_reach()
			var approach_dir: Vector3 = to_ball_dir if ai_ball_dist > max_reach * 0.88 else Vector3.ZERO
			_apply_locomotion(approach_dir, &"close_control", 1.0, delta)
			_face_direction(shot_dir, delta)
			if _kick_charge >= _shot_charge_target and ai_ball_dist <= max_reach and ball_pos.y <= kick_max_height:
				_fire_shot(shot_dir)
			return

	if is_instance_valid(_match_context) and is_instance_valid(_team_coordinator):
		_process_coordinated_ai(delta, ball_pos, to_ball_dir, ai_ball_dist, null, INF, ai_locked)
		return

	var nearest_opp: CharacterBody3D = _get_nearest_opponent(ball_pos)
	var player_valid: bool = is_instance_valid(nearest_opp)
	var player_ball_dist: float = INF
	var player_speed: float = 0.0
	if player_valid:
		var p_to_ball := Vector2(ball_pos.x - nearest_opp.global_position.x, ball_pos.z - nearest_opp.global_position.z)
		player_ball_dist = p_to_ball.length()
		player_speed = Vector2(nearest_opp.velocity.x, nearest_opp.velocity.z).length()

	var ai_has_ball: bool = not ai_locked and (
		(poss_actor == self and ai_ball_dist <= 2.35)
		or (ai_ball_dist <= 1.25 and ai_ball_dist + 0.12 < player_ball_dist)
	)
	var player_has_ball: bool = not ai_has_ball and player_valid and (
		(poss_actor == nearest_opp and player_ball_dist <= 1.95)
		or (player_ball_dist <= 1.35 and player_ball_dist + 0.15 < ai_ball_dist)
	)

	var desired_dir: Vector3 = Vector3.ZERO
	var desired_band: StringName = &"jog"
	var face_dir: Vector3 = to_ball_dir

	if ai_has_ball:
		_tackle_reaction_timer = 0.0
		var attack_dir_x: float = -float(team_side)
		var in_close_range: bool = (ball_pos.x * attack_dir_x >= -shoot_range_x) and absf(ball_pos.z) <= shoot_max_abs_z
		var in_open_lane: bool = (ball_pos.x * attack_dir_x >= -shoot_open_range_x) and absf(ball_pos.z) <= 6.5 and not _is_player_blocking_west_lane(ball_pos)
		if (in_close_range or in_open_lane) and _shot_cooldown_timer <= 0.0 and ai_ball_dist <= _get_max_ai_kick_reach() and ball_pos.y <= kick_max_height:
			_start_shot_charge(ball_pos)
			var start_dir := Vector3(_shot_target_pos.x - ball_pos.x, 0.0, _shot_target_pos.z - ball_pos.z)
			face_dir = start_dir.normalized() if start_dir.length_squared() > 0.0001 else Vector3(attack_dir_x, 0.0, 0.0)
			_apply_locomotion(Vector3.ZERO, &"close_control", 1.0, delta)
			_face_direction(face_dir, delta)
			return

		_ai_state = AIState.ATTACK_DRIBBLE
		var move_target := Vector3(attack_goal_x - attack_dir_x * 1.0, 0.0, 0.0)
		var player_dist: float = INF
		if player_valid:
			var p_offset := Vector3(nearest_opp.global_position.x - ball_pos.x, 0.0, nearest_opp.global_position.z - ball_pos.z)
			player_dist = p_offset.length()
			if (p_offset.x * attack_dir_x) > -0.8 and player_dist < avoid_player_dist:
				var safe_max_z: float = pitch_half_extents.y - 2.2
				var room_pos_z: float = safe_max_z - ball_pos.z
				var room_neg_z: float = ball_pos.z - (-safe_max_z)
				if _evade_commit_timer <= 0.0:
					var side: float = 1.0 if room_pos_z >= room_neg_z else -1.0
					if absf(p_offset.z) >= 0.75:
						var away_side: float = -1.0 if p_offset.z > 0.0 else 1.0
						var away_room: float = room_pos_z if away_side > 0.0 else room_neg_z
						if away_room >= 2.0:
							side = away_side
					_evade_side = side
					_evade_commit_timer = 0.55
				move_target.z = clampf(ball_pos.z + _evade_side * 3.8, -safe_max_z, safe_max_z)

		var dribble_vec := Vector3(move_target.x - ball_pos.x, 0.0, move_target.z - ball_pos.z)
		var dribble_dir: Vector3 = dribble_vec.normalized() if dribble_vec.length_squared() > 0.0001 else Vector3(attack_dir_x, 0.0, 0.0)
		desired_dir = _compute_ball_carry_dir(ball_pos, to_ball_dir, ai_ball_dist, dribble_dir)
		if player_dist > 3.8:
			desired_band = &"sprint"
		elif player_dist >= 2.4:
			desired_band = &"jog"
		else:
			desired_band = &"close_control"
		var horiz_speed: float = Vector2(velocity.x, velocity.z).length()
		face_dir = Vector3(velocity.x, 0.0, velocity.z) if horiz_speed > 0.6 else dribble_dir
		if player_valid:
			_maybe_emit_dribble_skill(nearest_opp, ai_ball_dist)
	elif player_has_ball:
		var press_res: Dictionary = _compute_press_or_jockey(ball_pos, to_ball_dir, ai_ball_dist, player_speed, delta)
		if bool(press_res.get("tackled", false)):
			return
		desired_dir = press_res["dir"]
		desired_band = press_res["band"]
		face_dir = to_ball_dir
	else:
		var loose_res: Dictionary = _compute_chase_loose(ball_pos, to_ball_dir, ai_ball_dist, ball_pos + Vector3(_ball.linear_velocity.x, 0.0, _ball.linear_velocity.z) * clampf(ai_ball_dist / 10.0, 0.0, 0.45))
		desired_dir = loose_res["dir"]
		desired_band = loose_res["band"]
		face_dir = loose_res["face_dir"]

	_apply_locomotion(desired_dir, desired_band, 1.0, delta)
	var using_to_ball_facing: bool = _ai_state != AIState.ATTACK_DRIBBLE and face_dir.is_equal_approx(to_ball_dir)
	if not (ai_ball_dist < 0.35 and using_to_ball_facing):
		_face_direction(face_dir, delta)


func _process_coordinated_ai(
	delta: float,
	ball_pos: Vector3,
	to_ball_dir: Vector3,
	ai_ball_dist: float,
	nearest_opp: CharacterBody3D,
	_nearest_opp_ball_dist: float,
	ai_locked: bool
) -> void:
	var role: TeamCoordinator.TacticalRole = _team_coordinator.get_role(self)
	if role != TeamCoordinator.TacticalRole.BALL_CARRIER:
		_carry_time = 0.0
	var brain: PositionBrain = _ensure_position_brain()
	var slot_info: Dictionary = _team_coordinator.get_slot_info(self)
	var desired_dir: Vector3 = Vector3.ZERO
	var desired_band: StringName = &"jog"
	var face_dir: Vector3 = to_ball_dir

	match role:
		TeamCoordinator.TacticalRole.CONTEST_LOOSE:
			_tackle_reaction_timer = 0.0
			var intercept_pt: Vector3 = _match_context.get_intercept_point(self)
			var is_intended_receiver: bool = _match_context.is_pass_in_flight() and _match_context.pass_receiver == self
			if is_intended_receiver:
				var to_int := Vector3(intercept_pt.x - global_position.x, 0.0, intercept_pt.z - global_position.z)
				var int_dist: float = to_int.length()
				desired_dir = to_int / int_dist if int_dist > 0.25 else Vector3.ZERO
				desired_band = &"sprint" if int_dist > 2.5 else &"close_control"
				face_dir = to_ball_dir
				_ai_state = AIState.CHASE_LOOSE
				_last_intent_label = &"RECEIVE_PASS"
			else:
				var loose_res: Dictionary = _compute_chase_loose(ball_pos, to_ball_dir, ai_ball_dist, intercept_pt)
				desired_dir = loose_res["dir"]
				desired_band = loose_res["band"]
				face_dir = loose_res["face_dir"]
				_last_intent_label = &"CONTEST_LOOSE"

		TeamCoordinator.TacticalRole.BALL_CARRIER:
			_tackle_reaction_timer = 0.0
			_carry_time += delta
			if human_team_defer_on_ball:
				_ai_state = AIState.ATTACK_DRIBBLE
				_last_intent_label = &"DEFER_TO_HUMAN"
				desired_dir = to_ball_dir if ai_ball_dist > 0.7 else Vector3(_get_attack_dir_x(), 0.0, 0.0)
				desired_band = &"close_control"
				face_dir = Vector3(_get_attack_dir_x(), 0.0, 0.0)
			elif ai_locked:
				_ai_state = AIState.CHASE_LOOSE
				desired_dir = to_ball_dir
				desired_band = &"jog"
			else:
				if _decision_timer <= 0.0 or _cached_decision.is_empty():
					_decision_timer = decision_interval
					_cached_decision = brain.evaluate_with_ball(self, _match_context, slot_info, _last_brain_action)
					# Encourage team ball circulation instead of solo hero-ball dribbling after > 1.35s carry.
					if _carry_time > 1.35 and _cached_decision.get("action", &"") == &"DRIBBLE" and _pass_cooldown_timer <= 0.0:
						var tempo_pass: Dictionary = UtilityBrain.eval_pass(self, team_side, _match_context)
						if float(tempo_pass.get("score", 0.0)) >= 0.40:
							_cached_decision = tempo_pass
							_cached_decision["intent_label"] = &"TEMPO_PASS"
				_last_intent_label = _cached_decision.get("intent_label", &"") as StringName
				var action: StringName = _cached_decision.get("action", &"DRIBBLE") as StringName
				if action == &"SHOOT":
					if _shot_cooldown_timer <= 0.0 and ai_ball_dist <= _get_max_ai_kick_reach() and ball_pos.y <= kick_max_height:
						_last_brain_action = &"SHOOT"
						_start_shot_charge_at(ball_pos, _cached_decision["target_pos"], bool(_cached_decision.get("is_lob", false)))
						var s_dir := Vector3(_shot_target_pos.x - ball_pos.x, 0.0, _shot_target_pos.z - ball_pos.z)
						_apply_locomotion(Vector3.ZERO, &"close_control", 1.0, delta)
						_face_direction(s_dir.normalized() if s_dir.length_squared() > 0.0001 else Vector3(-float(team_side), 0.0, 0.0), delta)
						return
					_ai_state = AIState.ATTACK_DRIBBLE
					var shoot_drib_dir: Vector3 = _cached_decision.get("dribble_dir", Vector3(-float(team_side), 0.0, 0.0)) as Vector3
					desired_dir = _compute_ball_carry_dir(ball_pos, to_ball_dir, ai_ball_dist, shoot_drib_dir)
					desired_band = &"jog"
					face_dir = to_ball_dir
				elif action == &"PASS" or action == &"CLEAR":
					if _pass_cooldown_timer <= 0.0 and ai_ball_dist <= _get_max_ai_kick_reach() and ball_pos.y <= kick_max_height:
						_ai_state = AIState.PASS_BALL
						_last_brain_action = action
						var target_actor: CharacterBody3D = _cached_decision.get("target_actor", null) as CharacterBody3D
						_fire_pass(
							_cached_decision.get("target_pos", ball_pos + Vector3(-float(team_side) * 10.0, 0.0, 0.0)),
							target_actor,
							float(_cached_decision.get("pass_speed", 13.5)),
							bool(_cached_decision.get("is_lob", false))
						)
						_apply_locomotion(Vector3.ZERO, &"close_control", 1.0, delta)
						_face_direction(to_ball_dir, delta)
						return
					_ai_state = AIState.ATTACK_DRIBBLE
					var p_drib_dir: Vector3 = _cached_decision.get("dribble_dir", to_ball_dir) as Vector3
					desired_dir = _compute_ball_carry_dir(ball_pos, to_ball_dir, ai_ball_dist, p_drib_dir)
					desired_band = &"jog"
					face_dir = to_ball_dir
				else:
					_ai_state = AIState.ATTACK_DRIBBLE
					_last_brain_action = &"DRIBBLE"
					var d_dir: Vector3 = _cached_decision.get("dribble_dir", Vector3(-float(team_side), 0.0, 0.0)) as Vector3
					desired_dir = _compute_ball_carry_dir(ball_pos, to_ball_dir, ai_ball_dist, d_dir)
					if not is_instance_valid(nearest_opp):
						nearest_opp = _get_nearest_opponent(ball_pos)
					var nearest_opp_dist: float = INF
					if is_instance_valid(nearest_opp):
						nearest_opp_dist = Vector2(nearest_opp.global_position.x - global_position.x, nearest_opp.global_position.z - global_position.z).length()
					if nearest_opp_dist < 2.4:
						desired_band = &"close_control"
					elif bool(_cached_decision.get("use_sprint", false)) and ai_ball_dist <= 1.25:
						desired_band = &"sprint"
					else:
						desired_band = &"jog"
					var h_spd: float = Vector2(velocity.x, velocity.z).length()
					face_dir = Vector3(velocity.x, 0.0, velocity.z) if h_spd > 0.6 else d_dir
					if is_instance_valid(nearest_opp):
						_maybe_emit_dribble_skill(nearest_opp, ai_ball_dist)

		TeamCoordinator.TacticalRole.PRESSER:
			var press_offball: Dictionary = brain.evaluate_off_ball(self, _match_context, _team_coordinator, slot_info)
			var press_aggression: float = float(press_offball.get("press_aggression", 1.0))
			_last_intent_label = press_offball.get("intent_label", &"") as StringName
			if not is_instance_valid(nearest_opp):
				nearest_opp = _get_nearest_opponent(ball_pos)
			var opp_speed: float = Vector2(nearest_opp.velocity.x, nearest_opp.velocity.z).length() if is_instance_valid(nearest_opp) else 0.0
			var force_high_press: bool = press_aggression >= 1.2 and ai_ball_dist <= 9.0
			var press_res: Dictionary = _compute_press_or_jockey(ball_pos, to_ball_dir, ai_ball_dist, opp_speed, delta, force_high_press)
			if bool(press_res.get("tackled", false)):
				return
			desired_dir = press_res["dir"]
			desired_band = press_res["band"]
			if force_high_press and ai_ball_dist > 2.2:
				desired_band = &"sprint"
			face_dir = to_ball_dir

		TeamCoordinator.TacticalRole.SUPPORT_GK_BUILDUP:
			_ai_state = AIState.SUPPORT_GK_BUILDUP
			_tackle_reaction_timer = 0.0
			var buildup_pt: Vector3 = _team_coordinator.get_anchor(self)
			var to_buildup := Vector3(buildup_pt.x - global_position.x, 0.0, buildup_pt.z - global_position.z)
			var b_dist: float = to_buildup.length()
			desired_dir = _blend_with_separation(to_buildup / b_dist if b_dist > 0.35 else Vector3.ZERO)
			desired_band = &"sprint" if b_dist > 6.5 else (&"jog" if b_dist > 1.5 else &"close_control")
			face_dir = to_ball_dir
			_last_intent_label = &"SUPPORT_GK_BUILDUP"

		_:
			# SUPPORT_SHORT, RUN_IN_BEHIND, WIDTH_HOLD, REST_DEFENSE, COVER, ZONE_MARK
			_ai_state = AIState.OFFBALL_POSITION
			_tackle_reaction_timer = 0.0
			if _offball_eval_timer <= 0.0 or _cached_offball_role != int(role) or _last_offball_decision.is_empty():
				_offball_eval_timer = 0.10
				_cached_offball_role = int(role)
				var offball: Dictionary = brain.evaluate_off_ball(self, _match_context, _team_coordinator, slot_info)
				_last_offball_decision = offball
				_last_intent_label = offball.get("intent_label", &"") as StringName
				var raw_target: Vector3 = offball.get("target_pos", _team_coordinator.get_anchor(self)) as Vector3
				_cached_offball_target = _apply_anti_clump_target(raw_target, role, ball_pos)
				_cached_offball_band = offball.get("desired_band", &"jog") as StringName
				_cached_offball_face = offball.get("face_target", ball_pos) as Vector3
			var to_anchor := Vector3(_cached_offball_target.x - global_position.x, 0.0, _cached_offball_target.z - global_position.z)
			var a_dist: float = to_anchor.length()
			var raw_dir: Vector3 = to_anchor / a_dist if a_dist > 0.45 else Vector3.ZERO
			desired_dir = _blend_with_separation(raw_dir)
			desired_band = &"close_control" if a_dist <= 0.45 else _cached_offball_band
			var to_face := Vector3(_cached_offball_face.x - global_position.x, 0.0, _cached_offball_face.z - global_position.z)
			face_dir = to_face.normalized() if to_face.length_squared() > 0.01 else to_ball_dir

	_apply_locomotion(desired_dir, desired_band, 1.0, delta)
	var using_to_ball_facing: bool = _ai_state != AIState.ATTACK_DRIBBLE and face_dir.is_equal_approx(to_ball_dir)
	if not (ai_ball_dist < 0.35 and using_to_ball_facing):
		_face_direction(face_dir, delta)


func _maybe_emit_dribble_skill(nearest_opp: CharacterBody3D, ai_ball_dist: float) -> void:
	if _skill_cooldown_timer > 0.0 or ai_ball_dist > 1.25 or not is_instance_valid(nearest_opp):
		return
	var to_opp := Vector3(nearest_opp.global_position.x - global_position.x, 0.0, nearest_opp.global_position.z - global_position.z)
	var dist: float = to_opp.length()
	if dist < 1.6 or dist > 2.6:
		return
	var facing: Vector3 = get_facing_direction()
	if (to_opp / dist).dot(facing) < 0.45:
		return
	var right_dir: Vector3 = facing.cross(Vector3.UP).normalized()
	var side: StringName = &"L" if to_opp.dot(right_dir) >= 0.0 else &"R"
	var skill_name: StringName = &"BodyFeint" if (_skill_alt_idx % 2 == 0) else &"StepOver"
	_skill_alt_idx += 1
	_skill_cooldown_timer = 3.5
	skill_move_started.emit(skill_name, side)


func _compute_ball_carry_dir(ball_pos: Vector3, to_ball_dir: Vector3, ai_ball_dist: float, dribble_dir: Vector3) -> Vector3:
	var attack_dir_x: float = _get_attack_dir_x()
	var d_dir: Vector3 = dribble_dir.normalized() if dribble_dir.length_squared() > 0.0001 else Vector3(attack_dir_x, 0.0, 0.0)
	if ai_ball_dist > 0.75:
		var approach_pt := Vector3(ball_pos.x - d_dir.x * 0.35, 0.0, ball_pos.z - d_dir.z * 0.35)
		var to_approach := Vector3(approach_pt.x - global_position.x, 0.0, approach_pt.z - global_position.z)
		if to_approach.length_squared() > 0.0025:
			return to_approach.normalized()
	if (global_position.x - ball_pos.x) * attack_dir_x > 0.35:
		if _wrap_commit_timer <= 0.0:
			_wrap_side = 1.0 if global_position.z >= ball_pos.z else -1.0
			_wrap_commit_timer = 0.45
		var wrap_pt := Vector3(ball_pos.x - attack_dir_x * 0.55, 0.0, ball_pos.z + _wrap_side * 0.75)
		var to_wrap := Vector3(wrap_pt.x - global_position.x, 0.0, wrap_pt.z - global_position.z)
		return to_wrap.normalized() if to_wrap.length_squared() > 0.0001 else to_ball_dir
	var blend_t: float = clampf((ai_ball_dist - 0.45) / 0.65, 0.0, 1.0)
	var blended: Vector3 = d_dir.lerp(to_ball_dir, blend_t)
	return blended.normalized() if blended.length_squared() > 0.0001 else d_dir


func _compute_chase_loose(ball_pos: Vector3, to_ball_dir: Vector3, ai_ball_dist: float, intercept_pt: Vector3) -> Dictionary:
	_ai_state = AIState.CHASE_LOOSE
	var target_pt: Vector3 = _clamp_point_to_pitch(intercept_pt)
	if ai_ball_dist <= 2.2:
		var attack_dir := Vector3(_get_attack_dir_x(), 0.0, 0.0)
		var behind_ball := Vector3(ball_pos.x - attack_dir.x * 0.38, 0.0, ball_pos.z)
		var to_behind := Vector3(behind_ball.x - global_position.x, 0.0, behind_ball.z - global_position.z)
		var aligned_with_goal: bool = (global_position.x - ball_pos.x) * attack_dir.x <= 0.15
		target_pt = _clamp_point_to_pitch(ball_pos if aligned_with_goal else behind_ball)
		if to_behind.length() < 0.35:
			target_pt = ball_pos
	var to_target := Vector3(target_pt.x - global_position.x, 0.0, target_pt.z - global_position.z)
	var dist: float = to_target.length()
	var dir: Vector3 = to_target / dist if dist > 0.05 else to_ball_dir
	dir = _blend_teammate_space(dir, ball_pos, ai_ball_dist, 2.6, false)
	var band: StringName = &"sprint" if ai_ball_dist > 2.2 else (&"jog" if ai_ball_dist >= 1.15 else &"close_control")
	var horiz_speed: float = Vector2(velocity.x, velocity.z).length()
	var face: Vector3 = dir if (dist > 0.6 and horiz_speed > 0.35) else (to_ball_dir if ai_ball_dist > 0.55 else get_facing_direction())
	return {"dir": dir, "band": band, "face_dir": face}


func _compute_press_or_jockey(
	ball_pos: Vector3,
	to_ball_dir: Vector3,
	ai_ball_dist: float,
	opp_speed: float,
	delta: float,
	force_press: bool = false
) -> Dictionary:
	var defend_dir_x: float = _get_defend_dir_x()
	var goal_vec := Vector3(defend_goal_x - ball_pos.x, 0.0, -ball_pos.z)
	var to_goal_dir: Vector3 = goal_vec.normalized() if goal_vec.length_squared() > 0.0001 else Vector3(defend_dir_x, 0.0, 0.0)
	var in_danger: bool = (ball_pos.x - press_trigger_x) * defend_dir_x > 0.0
	var standoff: float = jockey_danger_standoff if in_danger else jockey_standoff_dist
	var jockey_pt: Vector3 = _clamp_point_to_pitch(ball_pos + to_goal_dir * standoff)
	var to_jockey := Vector3(jockey_pt.x - global_position.x, 0.0, jockey_pt.z - global_position.z)
	var jockey_dist: float = to_jockey.length()

	if _wrong_foot_timer > 0.0:
		_ai_state = AIState.DEFEND_JOCKEY
		_tackle_reaction_timer = 0.0
		return {
			"dir": to_jockey.normalized() if jockey_dist > 0.32 else Vector3.ZERO,
			"band": &"close_control",
			"tackled": false,
		}

	if (global_position.x - ball_pos.x) * defend_dir_x < -0.15:
		_is_beaten_recovering = true
	elif (global_position.x - ball_pos.x) * defend_dir_x >= 0.15:
		_is_beaten_recovering = false

	if _is_beaten_recovering:
		_ai_state = AIState.DEFEND_JOCKEY
		_tackle_reaction_timer = 0.0
		return {"dir": to_jockey.normalized() if jockey_dist > 0.32 else Vector3.ZERO, "band": &"sprint", "tackled": false}

	var is_assigned_presser: bool = _team_coordinator == null or _team_coordinator.get_role(self) == TeamCoordinator.TacticalRole.PRESSER
	var should_press: bool = force_press or (
		is_assigned_presser
		and (in_danger or ai_ball_dist <= 3.0 or (opp_speed < 2.2 and ai_ball_dist <= 5.5))
	)
	if should_press:
		_ai_state = AIState.PRESS_CONTEST
		var press_target: Vector3 = _clamp_point_to_pitch(ball_pos + to_goal_dir * 1.15)
		# Cover-shadow pressing angle: bias slightly toward the most dangerous forward passing lane.
		if is_instance_valid(_match_context) and is_assigned_presser:
			var opp_team: Array[CharacterBody3D] = _match_context.get_team_outfield(-team_side)
			var best_lane_opp: CharacterBody3D = null
			var best_lane_score: float = -INF
			for o: CharacterBody3D in opp_team:
				if not is_instance_valid(o):
					continue
				var dx_b: float = (o.global_position.x - ball_pos.x) * defend_dir_x
				var d_b: float = Vector2(o.global_position.x - ball_pos.x, o.global_position.z - ball_pos.z).length()
				if dx_b > 1.5 and d_b >= 4.0 and d_b <= 22.0:
					var l_sc: float = dx_b - d_b * 0.35
					if l_sc > best_lane_score:
						best_lane_score = l_sc
						best_lane_opp = o
			if best_lane_opp != null:
				var to_lane := Vector3(best_lane_opp.global_position.x - ball_pos.x, 0.0, best_lane_opp.global_position.z - ball_pos.z)
				if to_lane.length_squared() > 0.01:
					var right_g: Vector3 = to_goal_dir.cross(Vector3.UP).normalized()
					var lane_lat: float = clampf(to_lane.normalized().dot(right_g), -1.0, 1.0)
					press_target = _clamp_point_to_pitch(press_target + right_g * (lane_lat * 0.35))
		if (global_position.x - ball_pos.x) * defend_dir_x < 0.25 and not force_press:
			press_target = jockey_pt
		var to_press := Vector3(press_target.x - global_position.x, 0.0, press_target.z - global_position.z)
		var dir: Vector3 = to_press.normalized() if to_press.length_squared() > 0.0025 else Vector3.ZERO
		dir = _blend_teammate_space(dir, ball_pos, ai_ball_dist, 2.6, true)
		var band: StringName = &"sprint" if ai_ball_dist > 4.2 else (&"jog" if ai_ball_dist > 1.9 else &"close_control")
		if can_start_tackle() and ai_ball_dist <= tackle_trigger_dist and ball_pos.y <= tackle_max_height and get_facing_direction().dot(to_ball_dir) >= 0.45:
			if ai_ball_dist <= 1.15:
				dir = Vector3.ZERO
			_tackle_reaction_timer += delta
			if _tackle_reaction_timer >= tackle_reaction_delay:
				_tackle_reaction_timer = 0.0
				if try_standing_tackle():
					return {"dir": Vector3.ZERO, "band": &"sprint", "tackled": true}
		else:
			_tackle_reaction_timer = maxf(0.0, _tackle_reaction_timer - delta * 2.0)
		return {"dir": dir, "band": band, "tackled": false}

	_ai_state = AIState.DEFEND_JOCKEY
	_tackle_reaction_timer = 0.0
	return {
		"dir": to_jockey.normalized() if jockey_dist > 0.32 else Vector3.ZERO,
		"band": &"close_control" if jockey_dist <= 1.2 else &"jog",
		"tackled": false,
	}


func _blend_with_separation(raw_dir: Vector3) -> Vector3:
	if not is_instance_valid(_match_context) or teammate_separation_dist <= 0.01:
		return raw_dir
	var sep := Vector3.ZERO
	for mate: CharacterBody3D in _match_context.get_teammates(self, false):
		if not is_instance_valid(mate):
			continue
		var diff := Vector3(global_position.x - mate.global_position.x, 0.0, global_position.z - mate.global_position.z)
		var d: float = diff.length()
		if d > 0.001 and d < teammate_separation_dist:
			sep += (diff / d) * ((teammate_separation_dist - d) / teammate_separation_dist)
	if sep.length_squared() <= 0.0001:
		return raw_dir
	var combined: Vector3 = raw_dir + sep * 0.75
	return combined.normalized() if combined.length_squared() > 0.0001 else raw_dir


func _blend_teammate_space(
	raw_dir: Vector3,
	ball_pos: Vector3,
	ai_ball_dist: float,
	min_sep: float = 2.6,
	only_if_mate_closer_near_ball: bool = false
) -> Vector3:
	if not is_instance_valid(_match_context) or min_sep <= 0.01:
		return raw_dir
	var mate_closer_near_ball: bool = false
	var sep := Vector3.ZERO
	for mate: CharacterBody3D in _match_context.get_teammates(self, false):
		if not is_instance_valid(mate):
			continue
		var m_dx: float = ball_pos.x - mate.global_position.x
		var m_dz: float = ball_pos.z - mate.global_position.z
		var m_ball_dist: float = sqrt(m_dx * m_dx + m_dz * m_dz)
		if m_ball_dist <= 1.5 and m_ball_dist + 0.05 < ai_ball_dist:
			mate_closer_near_ball = true
		var diff := Vector3(global_position.x - mate.global_position.x, 0.0, global_position.z - mate.global_position.z)
		var d: float = diff.length()
		if d > 0.001 and d < min_sep:
			sep += (diff / d) * ((min_sep - d) / min_sep)
	var is_non_primary: bool = (
		not only_if_mate_closer_near_ball
		and is_instance_valid(_team_coordinator)
		and _team_coordinator.get_role(self) != TeamCoordinator.TacticalRole.CONTEST_LOOSE
	)
	if (not mate_closer_near_ball and not is_non_primary) or sep.length_squared() <= 0.0001:
		return raw_dir
	var combined: Vector3 = raw_dir + sep * 0.95
	return combined.normalized() if combined.length_squared() > 0.0001 else raw_dir


func _get_own_gk() -> CharacterBody3D:
	if is_instance_valid(_match_context):
		var gk: CharacterBody3D = _match_context.get_team_gk(team_side)
		if gk != null:
			return gk
	return _away_gk if team_side > 0 else _home_gk


func _get_opposing_gk() -> CharacterBody3D:
	if is_instance_valid(_match_context):
		var gk: CharacterBody3D = _match_context.get_team_gk(-team_side)
		if gk != null:
			return gk
	return _home_gk if team_side > 0 else _away_gk


func _get_nearest_opponent(ref_pos: Vector3) -> CharacterBody3D:
	if is_instance_valid(_match_context):
		var best_opp: CharacterBody3D = null
		var best_dist: float = INF
		for opp: CharacterBody3D in _match_context.get_opponents(self, false):
			if not is_instance_valid(opp):
				continue
			var dx: float = opp.global_position.x - ref_pos.x
			var dz: float = opp.global_position.z - ref_pos.z
			var d: float = dx * dx + dz * dz
			if d < best_dist:
				best_dist = d
				best_opp = opp
		if best_opp != null:
			return best_opp
	return _player if is_instance_valid(_player) else null


func _start_shot_charge_at(ball_pos: Vector3, target_pos: Vector3, is_lob: bool) -> void:
	_ai_state = AIState.ATTACK_SHOOT
	_current_band = &"close_control"
	_shot_charging = true
	_shot_is_lob = is_lob
	_kick_charge = 0.0
	_shot_target_pos = Vector3(target_pos.x, 0.0, clampf(target_pos.z, -goal_mouth_half_z, goal_mouth_half_z))
	var charge_t: float = 0.25 if (_shot_variance_idx % 2 == 0) else 0.78
	_shot_charge_target = lerpf(shot_charge_min, shot_charge_max, charge_t)
	_shot_variance_idx += 1
	_update_charge_bar()


func _get_max_ai_kick_reach() -> float:
	return minf(minf(kick_reach, ai_pass_kick_reach), 1.08)


func _is_ball_within_ai_kick_reach() -> bool:
	if not is_instance_valid(_ball):
		return false
	var ball_pos: Vector3 = _ball.global_position
	var flat_dist: float = Vector2(ball_pos.x - global_position.x, ball_pos.z - global_position.z).length()
	return flat_dist <= _get_max_ai_kick_reach() and ball_pos.y <= kick_max_height


func _fire_pass(target_pos: Vector3, target_actor: CharacterBody3D, pass_speed: float, is_lob: bool) -> void:
	if not _is_ball_within_ai_kick_reach():
		return
	if is_instance_valid(_ball) and _ball.has_method("request_kick"):
		var ball_pos: Vector3 = _ball.global_position
		var aim_pos: Vector3 = target_pos
		if is_instance_valid(target_actor):
			var dist_est: float = Vector2(target_actor.global_position.x - ball_pos.x, target_actor.global_position.z - ball_pos.z).length()
			var flight_t: float = clampf(dist_est / maxf(pass_speed, 6.0), 0.1, 0.85)
			aim_pos = target_actor.global_position + Vector3(target_actor.velocity.x, 0.0, target_actor.velocity.z) * flight_t
		aim_pos = _clamp_point_to_pitch(aim_pos)
		var to_aim := Vector3(aim_pos.x - ball_pos.x, 0.0, aim_pos.z - ball_pos.z)
		var pass_dir: Vector3 = to_aim.normalized() if to_aim.length_squared() > 0.0001 else Vector3(-float(team_side), 0.0, 0.0)
		if is_lob:
			var right_axis: Vector3 = pass_dir.cross(Vector3.UP).normalized()
			_ball.call("request_kick", pass_dir, 14.5, 6.8, true, 0.30, right_axis * 5.0, &"lob", self)
		else:
			_ball.call("request_kick", pass_dir, clampf(pass_speed, 9.5, 19.0), 0.25, false, 0.26, Vector3.ZERO, &"pass", self)
		if is_instance_valid(_match_context) and is_instance_valid(target_actor):
			_match_context.set_pass_in_flight(target_actor, team_side)
		if is_instance_valid(_team_coordinator) and is_instance_valid(target_actor):
			_team_coordinator.notify_team_pass(self, target_actor)
	_carry_time = 0.0
	_pass_cooldown_timer = 0.45


func _start_shot_charge(ball_pos: Vector3) -> void:
	_ai_state = AIState.ATTACK_SHOOT
	_current_band = &"close_control"
	_shot_charging = true
	_shot_is_lob = false
	_kick_charge = 0.0
	if is_instance_valid(_home_gk):
		var open_side: float = -1.0 if _home_gk.global_position.z >= 0.0 else 1.0
		var base_z: float = open_side * (goal_mouth_half_z * 0.68)
		var variance_offset: float = SHOT_VARIANCE_PATTERN[_shot_variance_idx % SHOT_VARIANCE_PATTERN.size()] * (shot_aim_variance_z * 0.45)
		var target_z: float = clampf(base_z + variance_offset, -goal_mouth_half_z, goal_mouth_half_z)
		_shot_target_pos = Vector3(attack_goal_x, 0.0, target_z)
		if _home_gk.global_position.x > -15.5 and ball_pos.x >= -14.0 and ball_pos.x <= -4.5:
			_shot_is_lob = true
	else:
		var base_side: float = 1.0
		if is_instance_valid(_player):
			base_side = -1.0 if _player.global_position.z >= 0.0 else 1.0
		var base_z: float = base_side * (goal_mouth_half_z * 0.52)
		var variance_offset: float = SHOT_VARIANCE_PATTERN[_shot_variance_idx % SHOT_VARIANCE_PATTERN.size()] * shot_aim_variance_z
		var target_z: float = clampf(base_z + variance_offset, -goal_mouth_half_z, goal_mouth_half_z)
		_shot_target_pos = Vector3(attack_goal_x, 0.0, target_z)
	var charge_t: float = 0.25 if (_shot_variance_idx % 2 == 0) else 0.78
	_shot_charge_target = lerpf(shot_charge_min, shot_charge_max, charge_t)
	_shot_variance_idx += 1
	_update_charge_bar()


func _fire_shot(shot_dir: Vector3) -> void:
	if not _is_ball_within_ai_kick_reach():
		_cancel_shot_charge()
		return
	if is_instance_valid(_ball) and _ball.has_method("request_kick"):
		var charge_t: float = clampf(
			(_kick_charge - shot_charge_min) / maxf(0.05, shot_charge_max - shot_charge_min),
			0.0,
			1.0
		)
		var right_axis: Vector3 = shot_dir.cross(Vector3.UP).normalized()
		if _shot_is_lob:
			var horiz_speed: float = lerpf(9.0, 11.2, charge_t)
			var vertical_vel: float = lerpf(7.6, 9.6, charge_t)
			var backspin_ang_vel: Vector3 = right_axis * lerpf(6.0, 11.0, charge_t)
			_ball.call("request_kick", shot_dir, horiz_speed, vertical_vel, true, 0.32, backspin_ang_vel, &"lob", self)
		else:
			var horiz_speed: float = lerpf(shot_min_speed, shot_max_speed, charge_t)
			var vertical_vel: float = lerpf(shot_min_vy, shot_max_vy, charge_t)
			var topspin_ang_vel: Vector3 = -right_axis * lerpf(shot_topspin_min, shot_topspin_max, charge_t)
			_ball.call("request_kick", shot_dir, horiz_speed, vertical_vel, false, 0.28, topspin_ang_vel, &"shot", self)
	_cancel_shot_charge()
	_shot_cooldown_timer = shot_cooldown_duration


func _cancel_shot_charge() -> void:
	_shot_charging = false
	_shot_is_lob = false
	_kick_charge = 0.0
	_update_charge_bar()


func _update_charge_bar() -> void:
	if _charge_bar == null:
		return
	if not _shot_charging:
		_charge_bar.visible = false
		return
	_charge_bar.visible = true
	var bar_height: float = maxf(0.06, _kick_charge * charge_bar_max_height)
	_charge_bar.scale = Vector3(1.0, bar_height, 1.0)
	_charge_bar.position = Vector3(0.0, charge_bar_base_y + bar_height * 0.5, 0.0)
	if _charge_bar_mat != null:
		var tint: Color = (
			charge_color_low.lerp(charge_color_mid, _kick_charge * 2.0)
			if _kick_charge <= 0.5
			else charge_color_mid.lerp(charge_color_high, (_kick_charge - 0.5) * 2.0)
		)
		_charge_bar_mat.albedo_color = tint


func _is_player_blocking_west_lane(ball_pos: Vector3) -> bool:
	if not is_instance_valid(_player):
		return false
	var p_pos: Vector3 = _player.global_position
	if p_pos.x >= ball_pos.x + 0.15 or p_pos.x <= attack_goal_x - 0.5:
		return false
	var seg_a := Vector2(ball_pos.x, ball_pos.z)
	var seg_b := Vector2(attack_goal_x, 0.0)
	var ab: Vector2 = seg_b - seg_a
	var ab_len_sq: float = ab.length_squared()
	if ab_len_sq < 0.0001:
		return false
	var t: float = clampf((Vector2(p_pos.x, p_pos.z) - seg_a).dot(ab) / ab_len_sq, 0.0, 1.0)
	var closest: Vector2 = seg_a + ab * t
	return Vector2(p_pos.x, p_pos.z).distance_to(closest) < 1.65


func _check_tackle_hit() -> bool:
	if _tackle_hit_ball or not is_instance_valid(_ball) or not _ball.has_method("request_tackle_impulse"):
		return false
	var ball_pos: Vector3 = _ball.global_position
	var rel_y: float = ball_pos.y - global_position.y
	if rel_y < 0.0 or rel_y > tackle_max_height:
		_check_ai_foul_contact()
		return false
	var to_ball := Vector3(ball_pos.x - global_position.x, 0.0, ball_pos.z - global_position.z)
	var dist: float = to_ball.length()
	if dist <= tackle_reach and (dist < 0.05 or (to_ball / dist).dot(_tackle_dir) >= tackle_cone_cos):
		_tackle_hit_ball = true
		_tackle_active_timer = minf(_tackle_active_timer, 0.04)
		_tackle_cooldown_timer = tackle_hit_cooldown
		var victim: CharacterBody3D = _get_nearest_opponent(ball_pos)
		_ball.call("request_tackle_impulse", self, _tackle_dir, tackle_hit_push_speed, victim, tackle_victim_lockout)
		if is_instance_valid(victim) and victim.has_method("apply_tackle_stagger"):
			var bp_dx: float = ball_pos.x - victim.global_position.x
			var bp_dz: float = ball_pos.z - victim.global_position.z
			var op_dx: float = global_position.x - victim.global_position.x
			var op_dz: float = global_position.z - victim.global_position.z
			if sqrt(bp_dx * bp_dx + bp_dz * bp_dz) <= 1.75 or sqrt(op_dx * op_dx + op_dz * op_dz) <= 1.95:
				victim.call("apply_tackle_stagger", tackle_victim_stagger)
		return true
	_check_ai_foul_contact()
	return false


func _check_ai_foul_contact() -> void:
	if _tackle_foul_emitted or _tackle_hit_ball or not is_instance_valid(_ball):
		return
	var bpos: Vector3 = _ball.global_position
	var ball_dist: float = Vector2(bpos.x - global_position.x, bpos.z - global_position.z).length()
	if ball_dist <= 1.55:
		return
	var opp: CharacterBody3D = _get_nearest_opponent(global_position)
	if is_instance_valid(opp):
		var odist: float = Vector2(opp.global_position.x - global_position.x, opp.global_position.z - global_position.z).length()
		if odist <= 0.78:
			_tackle_foul_emitted = true
			if opp.has_method("apply_tackle_stagger"):
				opp.call("apply_tackle_stagger", tackle_victim_stagger)
			foul_committed.emit(self, opp, opp.global_position, false)


func _apply_locomotion(desired_dir: Vector3, band: StringName, speed_scale: float, delta: float) -> void:
	_current_band = band
	var active_speed: float = jog_speed
	var active_accel: float = jog_accel
	var active_decel: float = jog_decel
	var active_turn_high: float = jog_turn_rate_high

	if band == &"close_control":
		active_speed = close_control_speed
		active_accel = close_control_accel
		active_decel = close_control_decel
		active_turn_high = close_control_turn_rate_high
	elif band == &"sprint":
		active_speed = sprint_speed
		if stamina_enabled and _stamina < low_stamina_threshold:
			var stam_t: float = clampf(_stamina / maxf(0.01, low_stamina_threshold), 0.0, 1.0)
			active_speed = lerpf(jog_speed * 1.05, sprint_speed, stam_t)
		active_accel = sprint_accel
		active_decel = sprint_decel
		active_turn_high = sprint_turn_rate_high

	active_speed *= speed_scale
	if _wrong_foot_timer > 0.0:
		active_speed *= 0.72
		active_turn_high *= 0.52

	var horiz_vel := Vector3(velocity.x, 0.0, velocity.z)
	var speed: float = horiz_vel.length()

	if desired_dir.length_squared() < 0.0001:
		horiz_vel = horiz_vel.move_toward(Vector3.ZERO, active_decel * delta)
	elif speed < 0.25:
		horiz_vel = horiz_vel.move_toward(desired_dir * active_speed, active_accel * delta)
	else:
		var cur_dir: Vector3 = horiz_vel / speed
		var alignment: float = cur_dir.dot(desired_dir)
		var angle_diff: float = cur_dir.angle_to(desired_dir)
		var speed_ratio: float = clampf(speed / maxf(0.01, active_speed), 0.0, 1.0)

		if alignment < -0.5:
			var brake_rate: float = active_decel * (1.0 + turn_brake_factor)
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
	_soft_separate_actors(delta)
	if stamina_enabled:
		var post_speed: float = Vector2(velocity.x, velocity.z).length()
		if band == &"sprint" and post_speed > 5.5:
			_stamina = maxf(0.0, _stamina - sprint_drain_rate * delta)
		elif post_speed < 0.8:
			_stamina = minf(1.0, _stamina + idle_regen_rate * delta)
		else:
			_stamina = minf(1.0, _stamina + jog_regen_rate * delta)
	_clamp_to_pitch()


func _face_direction(face_dir: Vector3, delta: float) -> void:
	var flat := Vector3(face_dir.x, 0.0, face_dir.z)
	if flat.length_squared() <= 0.001:
		return
	var target_yaw: float = atan2(-flat.z, flat.x)
	var diff: float = angle_difference(rotation.y, target_yaw)
	if absf(diff) < 0.04:
		return
	var horiz_speed: float = Vector2(velocity.x, velocity.z).length()
	if horiz_speed < 0.25 and absf(diff) < 0.14:
		return
	var diff_sign: float = 1.0 if diff > 0.0 else -1.0
	if _last_yaw_step_sign != 0.0 and diff_sign != _last_yaw_step_sign and absf(diff) < 0.28 and _yaw_flip_hold_timer > 0.0:
		return
	var max_rate: float = max_yaw_rate_idle if horiz_speed < 0.8 else max_yaw_rate_moving
	var smooth_step: float = diff * (1.0 - exp(-facing_turn_speed * delta))
	var max_step: float = max_rate * delta
	var step: float = clampf(smooth_step, -max_step, max_step)
	rotation.y += step
	if absf(step) > 0.001:
		var cur_sign: float = 1.0 if step > 0.0 else -1.0
		if cur_sign != _last_yaw_step_sign:
			_yaw_flip_hold_timer = 0.08
		_last_yaw_step_sign = cur_sign


func _clamp_point_to_pitch(pt: Vector3) -> Vector3:
	var max_x: float = pitch_half_extents.x - body_radius
	var max_z: float = pitch_half_extents.y - body_radius
	return Vector3(clampf(pt.x, -max_x, max_x), 0.0, clampf(pt.z, -max_z, max_z))


func _apply_anti_clump_target(target_pos: Vector3, role: TeamCoordinator.TacticalRole, ball_pos: Vector3) -> Vector3:
	if not is_instance_valid(_match_context):
		return target_pos
	var out := Vector3(target_pos.x, 0.0, target_pos.z)
	# Rule A: Hard ball-space bubble for non-pressing, non-contesting actors.
	if (
		role != TeamCoordinator.TacticalRole.PRESSER
		and role != TeamCoordinator.TacticalRole.CONTEST_LOOSE
		and role != TeamCoordinator.TacticalRole.BALL_CARRIER
	):
		var min_ball_r: float = 7.5 if role == TeamCoordinator.TacticalRole.COVER else (10.0 if role == TeamCoordinator.TacticalRole.SUPPORT_SHORT else 10.5)
		var from_b := Vector3(out.x - ball_pos.x, 0.0, out.z - ball_pos.z)
		var b_dist: float = from_b.length()
		if b_dist < min_ball_r:
			var b_dir: Vector3 = from_b / b_dist if b_dist > 0.001 else Vector3(-_get_attack_dir_x(), 0.0, 1.0 if global_position.z >= ball_pos.z else -1.0).normalized()
			out = ball_pos + b_dir * min_ball_r
	# Rule B: Teammate target repulsion (>= 7.5m spacing so teammates never share the same spot).
	var mate_rep := Vector3.ZERO
	for mate: CharacterBody3D in _match_context.get_teammates(self, false):
		if not is_instance_valid(mate):
			continue
		var diff := Vector3(out.x - mate.global_position.x, 0.0, out.z - mate.global_position.z)
		var d: float = diff.length()
		if d > 0.001 and d < 7.5:
			mate_rep += (diff / d) * (7.5 - d)
	if mate_rep.length_squared() > 0.001:
		out += mate_rep.limit_length(4.5)
	# Rule C: Off-ball attackers drift into open grass (>= 4.8m from nearest defender).
	if int(_match_context.possession) == team_side and role != TeamCoordinator.TacticalRole.BALL_CARRIER:
		var near_opp: CharacterBody3D = null
		var best_opp_d: float = 4.8
		for opp: CharacterBody3D in _match_context.get_opponents(self, false):
			if not is_instance_valid(opp):
				continue
			var od: float = Vector2(out.x - opp.global_position.x, out.z - opp.global_position.z).length()
			if od < best_opp_d:
				best_opp_d = od
				near_opp = opp
		if near_opp != null:
			var away_o := Vector3(out.x - near_opp.global_position.x, 0.0, out.z - near_opp.global_position.z)
			var o_dir: Vector3 = away_o.normalized() if away_o.length_squared() > 0.001 else Vector3(_get_attack_dir_x(), 0.0, 1.0 if global_position.z >= 0.0 else -1.0).normalized()
			out = near_opp.global_position + o_dir * 5.0
	return _clamp_point_to_pitch(out)


func _soft_separate_actors(delta: float) -> void:
	if not is_instance_valid(_match_context):
		return
	var push := Vector3.ZERO
	for mate: CharacterBody3D in _match_context.get_teammates(self, false):
		if not is_instance_valid(mate):
			continue
		var diff := Vector3(position.x - mate.global_position.x, 0.0, position.z - mate.global_position.z)
		var d: float = diff.length()
		if d > 0.001 and d < 1.1:
			push += (diff / d) * ((1.1 - d) * 3.0)
	var is_active_duel: bool = is_tackling()
	if not is_active_duel and is_instance_valid(_team_coordinator):
		var r: TeamCoordinator.TacticalRole = _team_coordinator.get_role(self)
		is_active_duel = (r == TeamCoordinator.TacticalRole.PRESSER or r == TeamCoordinator.TacticalRole.CONTEST_LOOSE or r == TeamCoordinator.TacticalRole.BALL_CARRIER)
	if not is_active_duel:
		for opp: CharacterBody3D in _match_context.get_opponents(self, false):
			if not is_instance_valid(opp):
				continue
			var odiff := Vector3(position.x - opp.global_position.x, 0.0, position.z - opp.global_position.z)
			var od: float = odiff.length()
			if od > 0.001 and od < 1.2:
				push += (odiff / od) * ((1.2 - od) * 2.4)
	if push.length_squared() > 0.0001:
		position += push * delta


func _clamp_to_pitch() -> void:
	var max_x: float = pitch_half_extents.x - body_radius
	var max_z: float = pitch_half_extents.y - body_radius
	var clamped_x: float = clampf(position.x, -max_x, max_x)
	var clamped_z: float = clampf(position.z, -max_z, max_z)
	if clamped_x != position.x:
		velocity.x = 0.0
	if clamped_z != position.z:
		velocity.z = 0.0
	position = Vector3(clamped_x, 0.0, clamped_z)


## Adjusts AI difficulty preset without altering default PRO baseline values.
## level: 0 = AMATEUR, 1 = PRO, 2 = WORLD_CLASS
func apply_difficulty(level: int) -> void:
	difficulty_level = clampi(level, 0, 2)
	match difficulty_level:
		0: # AMATEUR
			jog_speed = 4.4
			sprint_speed = 6.7
			decision_interval = 0.20
			tackle_reaction_delay = 0.50
			shot_aim_variance_z = 1.35
			shot_max_speed = 18.5
			jockey_standoff_dist = 2.8
			jockey_danger_standoff = 1.75
		2: # WORLD_CLASS
			jog_speed = 5.35
			sprint_speed = 8.15
			decision_interval = 0.07
			tackle_reaction_delay = 0.18
			shot_aim_variance_z = 0.35
			shot_max_speed = 22.8
			jockey_standoff_dist = 1.75
			jockey_danger_standoff = 1.25
		_: # PRO (baseline)
			jog_speed = 4.9
			sprint_speed = 7.45
			decision_interval = 0.12
			tackle_reaction_delay = 0.36
			shot_aim_variance_z = 0.75
			shot_max_speed = 21.0
			jockey_standoff_dist = 2.35
			jockey_danger_standoff = 1.45
