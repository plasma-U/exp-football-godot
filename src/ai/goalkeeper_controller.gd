extends CharacterBody3D
class_name GoalkeeperController

signal gk_dive_started(side: StringName, is_high: bool, target_world_pos: Vector3)
signal gk_catch_started()
signal gk_distribute_started(dist_type: StringName)
signal gk_recover_started()
signal gk_smother_started()
signal gk_punch_started(side: StringName, target_world_pos: Vector3)

enum GKState {
	SET_POSITION,
	NARROW_ANGLE,
	SWEEP_CLAIM,
	INTERCEPT_CATCH,
	DIVE_LOW,
	DIVE_HIGH,
	HOLD_SCAN,
	DISTRIBUTE_THROW,
	DISTRIBUTE_KICK,
	RECOVER_GETUP,
}

const GRAVITY: float = 9.8
const DRAG_COEFF: float = 0.016
const MAGNUS_COEFF: float = 0.012
const GROUND_ROLLING_DECEL: float = 2.0
const GROUND_DRAG_COEFF: float = 0.22
const REST_SPEED_THRESHOLD: float = 0.08
const PREDICT_STEPS: int = 32
const PREDICT_DT: float = 0.05
const BALL_RADIUS: float = 0.20

@export var goal_side: int = 1
@export var team_side: int = 0
@export var is_home_keeper: bool = false
@export var teammate_path: NodePath
@export var attacker_path: NodePath
@export var ball_path: NodePath
@export var spawn_position: Vector3 = Vector3(18.6, 0.0, 0.0)
@export var spawn_yaw_rad: float = PI
@export var goal_line_x: float = 20.0
@export var goal_half_z: float = 3.66
@export var goal_height: float = 2.44
@export var penalty_box_depth: float = 6.92
@export var penalty_box_half_z: float = 6.92
@export var body_radius: float = 0.35

@export var shuffle_speed: float = 4.6
@export var rush_speed: float = 6.4
@export var accel: float = 24.0
@export var decel: float = 22.0
@export var max_yaw_rate: float = 7.0
@export var facing_turn_speed: float = 12.0

@export var gk_reaction_delay: float = 0.18
@export var shot_min_threat_speed: float = 5.8
@export var shot_min_aerial_threat_speed: float = 4.2
@export var dive_max_time_to_cross: float = 0.90
@export var dive_shuffle_margin: float = 0.16
@export var dive_post_margin: float = 0.55
@export var standing_catch_z: float = 0.95
@export var standing_catch_max_y: float = 1.85
@export var dive_low_max_z: float = 2.65
@export var dive_low_max_y: float = 1.15
@export var dive_low_speed: float = 7.2
@export var dive_low_duration: float = 0.56
@export var dive_high_max_z: float = 2.35
@export var dive_high_max_y: float = 2.35
@export var dive_high_speed: float = 7.8
@export var dive_high_duration: float = 0.62
@export var glove_reach_radius: float = 0.78
@export var parry_min_speed: float = 16.5
@export var parry_stretch_z: float = 1.65
@export var parry_high_y: float = 1.78
@export var getup_recovery_duration: float = 0.40
@export var sweep_max_ball_speed: float = 6.5
@export var sweep_lead_margin: float = 0.45
@export var narrow_angle_dist: float = 8.5
@export var hold_settle_time: float = 0.42
@export var throw_release_time: float = 0.21
@export var throw_duration: float = 0.46
@export var dropkick_release_time: float = 0.26
@export var dropkick_duration: float = 0.54

var _teammate: CharacterBody3D = null
var _attacker: CharacterBody3D = null
var _ball: RigidBody3D = null
var _match_context: Node = null
var _dist_target_node: CharacterBody3D = null

var _ai_enabled: bool = true
var _gk_state: GKState = GKState.SET_POSITION
var _current_band: StringName = &"idle"

var _state_timer: float = 0.0
var _state_duration: float = 0.0
var _hold_elapsed: float = 0.0
var _reaction_timer: float = 0.0
var _dist_cooldown: float = 0.0
var _dist_released: bool = false
var _dist_target_pos: Vector3 = Vector3.ZERO
var _dist_target_vel: Vector3 = Vector3.ZERO

var _save_target_pos: Vector3 = Vector3.ZERO
var _dive_start_z: float = 0.0
var _dive_target_z: float = 0.0
var _dive_side: StringName = &"L"
var _save_resolved: bool = false


func _ready() -> void:
	var parent: Node = get_parent()
	if not teammate_path.is_empty():
		_teammate = get_node_or_null(teammate_path) as CharacterBody3D
	elif parent != null:
		var team_name: String = "Player" if is_home_keeper else "Opponent"
		_teammate = parent.get_node_or_null(team_name) as CharacterBody3D

	if not attacker_path.is_empty():
		_attacker = get_node_or_null(attacker_path) as CharacterBody3D
	elif parent != null:
		var att_name: String = "Opponent" if is_home_keeper else "Player"
		_attacker = parent.get_node_or_null(att_name) as CharacterBody3D

	if not ball_path.is_empty():
		_ball = get_node_or_null(ball_path) as RigidBody3D
	elif parent != null:
		_ball = parent.get_node_or_null("Ball") as RigidBody3D


func set_teammate(node: CharacterBody3D) -> void:
	_teammate = node


func set_attacker(node: CharacterBody3D) -> void:
	_attacker = node


func set_match_context(ctx: Node) -> void:
	_match_context = ctx


func _get_effective_team_side() -> int:
	return team_side if team_side != 0 else goal_side


func _get_most_dangerous_attacker() -> CharacterBody3D:
	if is_instance_valid(_match_context) and _match_context.has_method("get_team_players"):
		var opps: Variant = _match_context.call("get_team_players", -_get_effective_team_side())
		if opps is Array:
			var best_att: CharacterBody3D = null
			var best_score: float = INF
			var goal_pos := Vector3(float(goal_side) * goal_line_x, 0.0, 0.0)
			var b_pos: Vector3 = _ball.global_position if is_instance_valid(_ball) else goal_pos
			for item: Variant in opps:
				if not is_instance_valid(item) or not (item is CharacterBody3D):
					continue
				var opp := item as CharacterBody3D
				var b_dist: float = Vector2(opp.global_position.x - b_pos.x, opp.global_position.z - b_pos.z).length()
				var g_dist: float = Vector2(opp.global_position.x - goal_pos.x, opp.global_position.z - goal_pos.z).length()
				var score: float = b_dist * 1.4 + g_dist * 0.45
				if score < best_score:
					best_score = score
					best_att = opp
			if best_att != null:
				return best_att
	return _attacker if is_instance_valid(_attacker) else null


func _get_best_distribution_teammate() -> CharacterBody3D:
	if is_instance_valid(_match_context) and _match_context.has_method("get_team_players"):
		var mates: Variant = _match_context.call("get_team_players", _get_effective_team_side())
		var opps: Variant = _match_context.call("get_team_players", -_get_effective_team_side())
		if mates is Array:
			var side_f: float = float(goal_side)
			var best_mate: CharacterBody3D = null
			var best_score: float = -INF
			for item: Variant in mates:
				if not is_instance_valid(item) or not (item is CharacterBody3D):
					continue
				var mate := item as CharacterBody3D
				if mate == self or mate is GoalkeeperController:
					continue
				var mate_pos: Vector3 = mate.global_position
				var dist_to_mate: float = Vector2(mate_pos.x - global_position.x, mate_pos.z - global_position.z).length()
				if dist_to_mate < 2.0:
					continue
				var min_opp_dist: float = 10.0
				if opps is Array:
					for opp_item: Variant in opps:
						if not is_instance_valid(opp_item) or not (opp_item is CharacterBody3D):
							continue
						var opp := opp_item as CharacterBody3D
						var od: float = Vector2(mate_pos.x - opp.global_position.x, mate_pos.z - opp.global_position.z).length()
						min_opp_dist = minf(min_opp_dist, od)
				var lane_bonus: float = 0.0 if _is_attacker_blocking_lane(global_position, mate_pos) else 4.0
				var pressure_penalty: float = -5.5 if min_opp_dist < 3.5 else 0.0
				var counter_bonus: float = 2.5 if (min_opp_dist > 5.0 and dist_to_mate > 16.0) else 0.0
				var forward_prog: float = -side_f * mate_pos.x * 0.25
				var dist_score: float = -absf(dist_to_mate - 13.0) * 0.15
				var score: float = min_opp_dist * 0.8 + lane_bonus + pressure_penalty + counter_bonus + forward_prog + dist_score
				if score > best_score:
					best_score = score
					best_mate = mate
			if best_mate != null:
				return best_mate
	return _teammate if is_instance_valid(_teammate) else null


func set_ball(node: RigidBody3D) -> void:
	_ball = node
	var gk_visual: Node = get_node_or_null("GoalkeeperVisual")
	if gk_visual != null and gk_visual.has_method("bind_ball"):
		gk_visual.call("bind_ball", _ball)


func set_ai_enabled(enabled: bool) -> void:
	_ai_enabled = enabled


func is_ai_enabled() -> bool:
	return _ai_enabled


func get_gk_state() -> GKState:
	return _gk_state


func get_gk_state_name() -> StringName:
	match _gk_state:
		GKState.SET_POSITION:
			return &"SET_POSITION"
		GKState.NARROW_ANGLE:
			return &"NARROW_ANGLE"
		GKState.SWEEP_CLAIM:
			return &"SWEEP_CLAIM"
		GKState.INTERCEPT_CATCH:
			return &"INTERCEPT_CATCH"
		GKState.DIVE_LOW:
			return &"DIVE_LOW"
		GKState.DIVE_HIGH:
			return &"DIVE_HIGH"
		GKState.HOLD_SCAN:
			return &"HOLD_SCAN"
		GKState.DISTRIBUTE_THROW:
			return &"DISTRIBUTE_THROW"
		GKState.DISTRIBUTE_KICK:
			return &"DISTRIBUTE_KICK"
		GKState.RECOVER_GETUP:
			return &"RECOVER_GETUP"
	return &"SET_POSITION"


func get_locomotion_velocity() -> Vector3:
	return Vector3(velocity.x, 0.0, velocity.z)


func get_facing_direction() -> Vector3:
	var fwd: Vector3 = global_transform.basis.x
	fwd.y = 0.0
	if fwd.length_squared() > 0.0001:
		return fwd.normalized()
	return Vector3(-float(goal_side), 0.0, 0.0)


func get_speed_band() -> StringName:
	return _current_band


func is_holding_ball() -> bool:
	return _gk_state == GKState.HOLD_SCAN or (
		(_gk_state == GKState.DISTRIBUTE_THROW or _gk_state == GKState.DISTRIBUTE_KICK)
		and not _dist_released
	)


func is_sweeping() -> bool:
	return _gk_state == GKState.SWEEP_CLAIM


func is_diving() -> bool:
	return _gk_state == GKState.DIVE_LOW or _gk_state == GKState.DIVE_HIGH


func get_ball_hold_world_position() -> Vector3:
	var gk_visual: Node = get_node_or_null("GoalkeeperVisual")
	if gk_visual != null and gk_visual.has_method("get_ball_hold_world_position"):
		var pos_var: Variant = gk_visual.call("get_ball_hold_world_position")
		if pos_var is Vector3:
			return pos_var
	return global_position + get_facing_direction() * 0.42 + Vector3(0.0, 1.15, 0.0)


func reset_to_start() -> void:
	position = spawn_position
	velocity = Vector3.ZERO
	rotation = Vector3(0.0, spawn_yaw_rad, 0.0)
	_gk_state = GKState.SET_POSITION
	_current_band = &"idle"
	_state_timer = 0.0
	_state_duration = 0.0
	_hold_elapsed = 0.0
	_reaction_timer = 0.0
	_dist_cooldown = 0.0
	_dist_released = false
	_dist_target_node = null
	_dist_target_pos = Vector3.ZERO
	_dist_target_vel = Vector3.ZERO
	_save_target_pos = Vector3.ZERO
	_dive_start_z = spawn_position.z
	_dive_target_z = spawn_position.z
	_save_resolved = false
	var gk_visual: Node = get_node_or_null("GoalkeeperVisual")
	if gk_visual != null and gk_visual.has_method("reset_visual"):
		gk_visual.call("reset_visual")
	reset_physics_interpolation()


func predict_goal_crossing(
	override_pos: Variant = null,
	override_vel: Variant = null,
	override_ang_vel: Variant = null
) -> Dictionary:
	var pos: Vector3 = Vector3.ZERO
	var vel: Vector3 = Vector3.ZERO
	var ang_vel: Vector3 = Vector3.ZERO

	if override_pos is Vector3 and override_vel is Vector3:
		pos = override_pos
		vel = override_vel
		if override_ang_vel is Vector3:
			ang_vel = override_ang_vel
	elif is_instance_valid(_ball):
		pos = _ball.global_position
		vel = _ball.linear_velocity
		ang_vel = _ball.angular_velocity
	else:
		return {}

	var side_f: float = float(goal_side)
	if vel.x * side_f <= 0.35:
		return {}

	var x_plane: float = side_f * (goal_line_x - 1.0)
	var start_signed: float = (pos.x - x_plane) * side_f
	if start_signed >= 0.0:
		if start_signed <= 1.0:
			x_plane = side_f * goal_line_x
		else:
			return {}

	var sim_pos: Vector3 = pos
	var sim_vel: Vector3 = vel
	for i: int in range(PREDICT_STEPS):
		var prev_pos: Vector3 = sim_pos
		var is_grounded_sim: bool = sim_pos.y <= BALL_RADIUS + 0.04 and absf(sim_vel.y) <= 0.35
		if is_grounded_sim:
			var horiz_speed: float = sqrt(sim_vel.x * sim_vel.x + sim_vel.z * sim_vel.z)
			if horiz_speed < REST_SPEED_THRESHOLD:
				return {}
			var decel_rate: float = GROUND_ROLLING_DECEL + GROUND_DRAG_COEFF * horiz_speed
			var new_speed: float = maxf(0.0, horiz_speed - decel_rate * PREDICT_DT)
			if new_speed < REST_SPEED_THRESHOLD:
				return {}
			var scale: float = new_speed / horiz_speed
			sim_vel.x *= scale
			sim_vel.z *= scale
			sim_vel.y = 0.0
		else:
			var speed: float = sim_vel.length()
			var drag_acc: Vector3 = -sim_vel * (DRAG_COEFF * speed) if speed > 0.001 else Vector3.ZERO
			var magnus_acc: Vector3 = MAGNUS_COEFF * ang_vel.cross(sim_vel)
			var acc: Vector3 = Vector3(0.0, -GRAVITY, 0.0) + drag_acc + magnus_acc
			sim_vel += acc * PREDICT_DT

		if sim_vel.x * side_f <= 0.35:
			return {}

		sim_pos += sim_vel * PREDICT_DT

		if sim_pos.y < BALL_RADIUS:
			sim_pos.y = BALL_RADIUS
			if sim_vel.y < -0.5:
				sim_vel.y = -sim_vel.y * 0.58
				sim_vel.x *= 0.88
				sim_vel.z *= 0.88
			else:
				sim_vel.y = 0.0

		var prev_signed: float = (prev_pos.x - x_plane) * side_f
		var curr_signed: float = (sim_pos.x - x_plane) * side_f
		if prev_signed < 0.0 and curr_signed >= 0.0:
			var denom: float = curr_signed - prev_signed
			var t_seg: float = clampf(-prev_signed / denom, 0.0, 1.0) if denom > 0.0001 else 0.0
			var cross_pos: Vector3 = prev_pos.lerp(sim_pos, t_seg)
			var cross_speed: float = sim_vel.length()
			var is_aerial: bool = cross_pos.y > 0.55
			var time_to_cross: float = (float(i) + t_seg) * PREDICT_DT
			var in_frame: bool = (
				absf(cross_pos.z) <= goal_half_z + 0.6
				and cross_pos.y >= 0.0
				and cross_pos.y <= goal_height + 0.55
			)
			return {
				"will_cross": in_frame,
				"cross_y": cross_pos.y,
				"cross_z": cross_pos.z,
				"time_to_cross": time_to_cross,
				"cross_speed": cross_speed,
				"is_aerial": is_aerial,
				"target_pos": cross_pos,
			}

	return {}


func _physics_process(delta: float) -> void:
	if not _ai_enabled:
		_apply_velocity(Vector3.ZERO, decel, delta)
		_current_band = &"idle"
		return

	_dist_cooldown = maxf(0.0, _dist_cooldown - delta)

	if not is_instance_valid(_ball):
		_apply_velocity(Vector3.ZERO, decel, delta)
		_current_band = &"idle"
		return

	var ball_held: bool = _ball.has_method("is_held_by_gk") and bool(_ball.call("is_held_by_gk"))
	var held_by_me: bool = ball_held and _ball.has_method("get_gk_holder") and (_ball.call("get_gk_holder") as Node3D) == self

	match _gk_state:
		GKState.HOLD_SCAN:
			_process_hold_scan(held_by_me, delta)
			return
		GKState.DISTRIBUTE_THROW:
			_process_distribute(true, delta)
			return
		GKState.DISTRIBUTE_KICK:
			_process_distribute(false, delta)
			return
		GKState.DIVE_LOW:
			_process_dive(false, delta)
			return
		GKState.DIVE_HIGH:
			_process_dive(true, delta)
			return
		GKState.INTERCEPT_CATCH:
			_process_intercept_catch(delta)
			return
		GKState.RECOVER_GETUP:
			_process_recover_getup(delta)
			return

	# Active play states: SET_POSITION, NARROW_ANGLE, SWEEP_CLAIM
	var ball_pos: Vector3 = _ball.global_position
	var ball_vel: Vector3 = _ball.linear_velocity
	var ball_speed: float = ball_vel.length()
	var to_ball_flat := Vector3(ball_pos.x - global_position.x, 0.0, ball_pos.z - global_position.z)
	var face_dir: Vector3 = to_ball_flat.normalized() if to_ball_flat.length_squared() > 0.0001 else get_facing_direction()

	# 1. Check incoming shot trajectory (4-gate shot-threat filter).
	var ball_actively_dribbled: bool = _ball.has_method("is_ball_actively_dribbled") and bool(_ball.call("is_ball_actively_dribbled", 0.45, 1.45))
	var pred: Dictionary = predict_goal_crossing() if (not ball_held and not ball_actively_dribbled and _dist_cooldown <= 0.0) else {}
	var threat_tracking_z: Variant = null
	if bool(pred.get("will_cross", false)):
		var cross_speed: float = float(pred.get("cross_speed", 0.0))
		var is_aerial: bool = bool(pred.get("is_aerial", false))
		var cross_z: float = float(pred.get("cross_z", 0.0))
		var cross_y: float = float(pred.get("cross_y", 0.0))
		var time_to_cross: float = float(pred.get("time_to_cross", 1.0))
		var min_req_speed: float = shot_min_aerial_threat_speed if is_aerial else shot_min_threat_speed
		var speed_and_frame_ok: bool = (
			cross_speed >= min_req_speed
			and absf(cross_z) <= goal_half_z + dive_post_margin
			and cross_y <= goal_height + 0.55
		)
		if speed_and_frame_ok:
			if time_to_cross > dive_max_time_to_cross:
				_reaction_timer = maxf(0.0, _reaction_timer - delta)
				threat_tracking_z = clampf(cross_z, -(goal_half_z - 0.45), goal_half_z - 0.45)
			else:
				_reaction_timer += delta
				if _reaction_timer >= gk_reaction_delay or time_to_cross <= 0.35:
					_reaction_timer = 0.0
					_commit_save_from_prediction(pred)
					return
		else:
			_reaction_timer = maxf(0.0, _reaction_timer - delta * 2.0)
	else:
		_reaction_timer = maxf(0.0, _reaction_timer - delta * 2.0)

	# 2. Check loose ball sweep claim inside penalty box
	var side_f: float = float(goal_side)
	var defend_goal_x: float = side_f * goal_line_x
	var ball_depth_from_line: float = (defend_goal_x - ball_pos.x) * side_f
	var ball_in_box: bool = (
		ball_depth_from_line >= 0.0
		and ball_depth_from_line <= penalty_box_depth
		and absf(ball_pos.z) <= penalty_box_half_z
	)
	var danger_attacker: CharacterBody3D = _get_most_dangerous_attacker()
	var gk_ball_dist: float = to_ball_flat.length()
	var att_ball_dist: float = INF
	if is_instance_valid(danger_attacker):
		att_ball_dist = Vector2(ball_pos.x - danger_attacker.global_position.x, ball_pos.z - danger_attacker.global_position.z).length()

	if not ball_held and _dist_cooldown <= 0.0 and ball_in_box and ball_speed <= sweep_max_ball_speed and (gk_ball_dist + sweep_lead_margin < att_ball_dist):
		_gk_state = GKState.SWEEP_CLAIM
		var lead_pos: Vector3 = ball_pos + Vector3(ball_vel.x, 0.0, ball_vel.z) * 0.12
		var to_lead := Vector3(lead_pos.x - global_position.x, 0.0, lead_pos.z - global_position.z)
		var move_dir: Vector3 = to_lead.normalized() if to_lead.length_squared() > 0.0025 else face_dir
		_apply_velocity(move_dir * rush_speed, accel, delta)
		_face_direction(face_dir, delta)
		_current_band = &"rush"
		var updated_dist: float = Vector2(ball_pos.x - global_position.x, ball_pos.z - global_position.z).length()
		if updated_dist <= glove_reach_radius and ball_pos.y <= standing_catch_max_y:
			var is_low_roll: bool = ball_pos.y <= 0.55
			if _attempt_catch() and is_low_roll:
				gk_smother_started.emit()
		return

	# 3. Narrow angle when attacker approaches inside danger zone
	var attacker_near_goal: bool = (
		not ball_held
		and ball_depth_from_line >= 0.0
		and ball_depth_from_line <= maxf(narrow_angle_dist, 11.5)
		and absf(ball_pos.z) <= 10.5
		and att_ball_dist <= 1.85
	)

	var target_pos: Vector3
	var target_speed: float = shuffle_speed
	if attacker_near_goal:
		_gk_state = GKState.NARROW_ANGLE
		var goal_center := Vector3(defend_goal_x, 0.0, 0.0)
		var from_goal := Vector3(ball_pos.x - goal_center.x, 0.0, ball_pos.z - goal_center.z)
		var cone_dir: Vector3 = from_goal.normalized() if from_goal.length_squared() > 0.0001 else Vector3(-side_f, 0.0, 0.0)
		var advance_t: float = clampf((ball_depth_from_line - 4.5) / 7.0, 0.0, 1.0)
		var depth_out: float = lerpf(5.0, 3.2, advance_t)
		depth_out = minf(depth_out, maxf(1.2, ball_depth_from_line - 1.8))
		target_pos = goal_center + cone_dir * depth_out
		target_pos.z = clampf(target_pos.z, -(goal_half_z - 0.25), goal_half_z - 0.25)
		target_speed = rush_speed * 0.85
	else:
		_gk_state = GKState.SET_POSITION
		var dist_x: float = maxf(absf(ball_pos.x - defend_goal_x), 1.0)
		var ball_dist_from_goal: float = Vector2(ball_pos.x - defend_goal_x, ball_pos.z).length()
		var depth_x: float = lerpf(1.2, 2.6, clampf(ball_dist_from_goal / 28.0, 0.0, 1.0))
		var target_x: float = defend_goal_x - side_f * depth_x
		var ratio: float = clampf(depth_x / dist_x, 0.0, 1.0)
		var target_z: float = clampf(ball_pos.z * ratio, -(goal_half_z - 0.55), goal_half_z - 0.55)
		if threat_tracking_z != null:
			target_z = float(threat_tracking_z)
		target_pos = Vector3(target_x, 0.0, target_z)
		target_speed = shuffle_speed

	var to_target := Vector3(target_pos.x - global_position.x, 0.0, target_pos.z - global_position.z)
	var dist_to_target: float = to_target.length()
	if dist_to_target <= 0.14:
		_apply_velocity(Vector3.ZERO, decel, delta)
		_current_band = &"idle"
	else:
		var speed_scale: float = clampf(dist_to_target / 0.85, 0.35, 1.0)
		_apply_velocity((to_target / dist_to_target) * target_speed * speed_scale, accel, delta)
		_current_band = &"shuffle" if _gk_state == GKState.SET_POSITION else &"narrow"
	_face_direction(face_dir, delta)


func _commit_save_from_prediction(pred: Dictionary) -> void:
	var cross_y: float = float(pred["cross_y"])
	var cross_z: float = float(pred["cross_z"])
	var time_to_cross: float = float(pred.get("time_to_cross", 0.5))
	var target_pos: Vector3 = pred["target_pos"]
	var dz: float = cross_z - global_position.z
	var abs_dz: float = absf(dz)

	_save_target_pos = target_pos
	_save_resolved = false
	_state_timer = 0.0

	var extra_z: float = maxf(0.0, abs_dz - standing_catch_z * 0.65)
	var shuffle_time_needed: float = extra_z / maxf(shuffle_speed, 0.1)
	var can_reach_standing: bool = (
		(abs_dz <= standing_catch_z and cross_y <= standing_catch_max_y)
		or (shuffle_time_needed <= time_to_cross - dive_shuffle_margin and cross_y <= standing_catch_max_y)
	)
	if can_reach_standing:
		_gk_state = GKState.INTERCEPT_CATCH
		_state_duration = maxf(0.35, time_to_cross + 0.18)
		_current_band = &"shuffle"
		return

	var left_dir: Vector3 = Vector3.UP.cross(get_facing_direction()).normalized()
	_dive_side = &"L" if (Vector3(0.0, 0.0, dz).dot(left_dir) >= 0.0) else &"R"
	_dive_start_z = global_position.z

	var is_high: bool = cross_y >= dive_low_max_y
	if is_high:
		_gk_state = GKState.DIVE_HIGH
		_state_duration = dive_high_duration
		_dive_target_z = _dive_start_z + signf(dz) * minf(abs_dz, dive_high_max_z)
		_current_band = &"dive_high"
	else:
		_gk_state = GKState.DIVE_LOW
		_state_duration = dive_low_duration
		_dive_target_z = _dive_start_z + signf(dz) * minf(abs_dz, dive_low_max_z)
		_current_band = &"dive_low"

	gk_dive_started.emit(_dive_side, is_high, target_pos)


func _process_intercept_catch(delta: float) -> void:
	_state_timer += delta
	var dz: float = _save_target_pos.z - global_position.z
	var vel_target := Vector3.ZERO
	if absf(dz) > 0.08:
		vel_target = Vector3(0.0, 0.0, signf(dz) * minf(shuffle_speed, absf(dz) * 8.0))
	_apply_velocity(vel_target, accel, delta)
	var to_ball := Vector3(_ball.global_position.x - global_position.x, 0.0, _ball.global_position.z - global_position.z)
	if to_ball.length_squared() > 0.001:
		_face_direction(to_ball.normalized(), delta)
	_current_band = &"shuffle"

	var check_y: float = clampf(_save_target_pos.y, 0.65, 1.45)
	if _try_glove_save(check_y, false):
		return

	if _state_timer >= _state_duration:
		_gk_state = GKState.SET_POSITION
		_save_resolved = false


func _process_dive(is_high: bool, delta: float) -> void:
	_state_timer += delta
	var t_norm: float = clampf(_state_timer / maxf(0.01, _state_duration), 0.0, 1.0)
	var base_speed: float = dive_high_speed if is_high else dive_low_speed
	var remaining_z: float = _dive_target_z - global_position.z
	var vel_z: float = 0.0
	if absf(remaining_z) > 0.06:
		var eased_speed: float = base_speed * lerpf(1.0, 0.25, t_norm)
		vel_z = signf(remaining_z) * minf(eased_speed, absf(remaining_z) / maxf(delta, 0.016))
	velocity = Vector3(0.0, 0.0, vel_z)
	move_and_slide()
	_clamp_to_penalty_box()
	_current_band = &"dive_high" if is_high else &"dive_low"

	var check_y: float = 1.55 if is_high else 0.65
	if _try_glove_save(check_y, is_high):
		if _gk_state == GKState.HOLD_SCAN:
			return

	if _state_timer >= _state_duration:
		_gk_state = GKState.RECOVER_GETUP
		_state_timer = 0.0
		_state_duration = getup_recovery_duration
		_current_band = &"recover"
		gk_recover_started.emit()


func _try_glove_save(save_check_y: float, is_high_dive: bool) -> bool:
	if _save_resolved or _dist_cooldown > 0.0:
		return false
	if _ball.has_method("is_held_by_gk") and bool(_ball.call("is_held_by_gk")):
		return false

	var ball_pos: Vector3 = _ball.global_position
	var side_f: float = float(goal_side)
	# Ignore balls already past the goal line
	if ball_pos.x * side_f > goal_line_x + 0.15:
		return false

	var check_center: Vector3 = global_position + Vector3(0.0, save_check_y, 0.0)
	if check_center.distance_to(ball_pos) > glove_reach_radius:
		return false

	var ball_vel: Vector3 = _ball.linear_velocity
	var ball_speed: float = ball_vel.length()
	var dz_from_start: float = absf(ball_pos.z - _dive_start_z) if is_diving() else absf(ball_pos.z - global_position.z)

	var should_parry: bool = (
		ball_speed >= parry_min_speed
		or (is_diving() and dz_from_start > parry_stretch_z)
		or ball_pos.y > parry_high_y
		or (is_high_dive and ball_speed >= parry_min_speed * 0.85)
	)

	if should_parry:
		var lateral_sign: float = 1.0 if ball_pos.z >= 0.0 else -1.0
		if absf(ball_pos.z) < 0.25:
			lateral_sign = 1.0 if (ball_pos.z - global_position.z) >= 0.0 else -1.0
		var speed_ratio: float = clampf(ball_speed / 22.0, 0.0, 1.0)
		var deflect_vel := Vector3(
			-side_f * lerpf(5.5, 8.0, speed_ratio),
			lerpf(2.0, 3.6, speed_ratio),
			lateral_sign * lerpf(6.5, 9.5, speed_ratio)
		)
		var deflect_spin := Vector3(0.0, lateral_sign * 4.5, side_f * 3.0)
		if _ball.has_method("request_gk_parry"):
			_ball.call("request_gk_parry", self, deflect_vel, deflect_spin)
		if ball_pos.y >= 1.75:
			var def_x: float = side_f * goal_line_x
			var depth_from_line: float = (def_x - ball_pos.x) * side_f
			if depth_from_line >= 0.0 and depth_from_line <= penalty_box_depth and absf(ball_pos.z) <= penalty_box_half_z:
				var left_dir: Vector3 = Vector3.UP.cross(get_facing_direction()).normalized()
				var punch_side: StringName = &"L" if (Vector3(0.0, 0.0, ball_pos.z - global_position.z).dot(left_dir) >= 0.0) else &"R"
				gk_punch_started.emit(punch_side, ball_pos)
		_save_resolved = true
		return true

	return _attempt_catch()


func _attempt_catch() -> bool:
	if not _ball.has_method("request_gk_catch"):
		return false
	var res: Variant = _ball.call("request_gk_catch", self)
	if res is bool and not res:
		return false
	_save_resolved = true
	_gk_state = GKState.HOLD_SCAN
	_hold_elapsed = 0.0
	_state_timer = 0.0
	_dist_released = false
	_current_band = &"idle"
	gk_catch_started.emit()
	return true


func _process_recover_getup(delta: float) -> void:
	_state_timer += delta
	_apply_velocity(Vector3.ZERO, decel * 1.2, delta)
	var to_ball := Vector3(_ball.global_position.x - global_position.x, 0.0, _ball.global_position.z - global_position.z)
	if to_ball.length_squared() > 0.001:
		_face_direction(to_ball.normalized(), delta)
	_current_band = &"recover"
	if _state_timer >= _state_duration:
		_gk_state = GKState.SET_POSITION
		_save_resolved = false


func _process_hold_scan(held_by_me: bool, delta: float) -> void:
	if not held_by_me:
		_gk_state = GKState.SET_POSITION
		_hold_elapsed = 0.0
		return

	_hold_elapsed += delta
	var side_f: float = float(goal_side)
	var best_mate: CharacterBody3D = _get_best_distribution_teammate()
	var teammate_pos: Vector3 = best_mate.global_position if is_instance_valid(best_mate) else Vector3(-side_f * 4.0, 0.0, 0.0)
	var to_mate := Vector3(teammate_pos.x - global_position.x, 0.0, teammate_pos.z - global_position.z)
	var dist_to_mate: float = to_mate.length()
	var face_dir: Vector3 = to_mate / dist_to_mate if dist_to_mate > 0.01 else Vector3(-side_f, 0.0, 0.0)
	_face_direction(face_dir, delta)

	# Sidestep smoothly inside penalty box if attacker presses near ground lane
	var desired_vel := Vector3.ZERO
	var danger_attacker: CharacterBody3D = _get_most_dangerous_attacker()
	if is_instance_valid(danger_attacker):
		var att_dist: float = Vector2(danger_attacker.global_position.x - global_position.x, danger_attacker.global_position.z - global_position.z).length()
		if att_dist < 5.5:
			var away_z: float = -1.0 if danger_attacker.global_position.z >= global_position.z else 1.0
			var target_x: float = side_f * (goal_line_x - clampf(3.8, 1.2, 5.2))
			var target_z: float = clampf(global_position.z + away_z * 2.2, -4.8, 4.8)
			var to_step := Vector3(target_x - global_position.x, 0.0, target_z - global_position.z)
			if to_step.length() > 0.2:
				desired_vel = to_step.normalized() * (shuffle_speed * 0.65)
	_apply_velocity(desired_vel, accel, delta)
	_current_band = &"shuffle" if desired_vel.length_squared() > 0.05 else &"idle"

	if _hold_elapsed < hold_settle_time:
		return

	var lane_clear: bool = not _is_attacker_blocking_lane(global_position, teammate_pos)

	if is_home_keeper and InputMap.has_action("kick_pass") and Input.is_action_just_pressed("kick_pass"):
		_begin_distribution(lane_clear)
		return

	if lane_clear:
		_begin_distribution(dist_to_mate <= 16.5)
	elif _hold_elapsed >= 1.8:
		# Tactical loft over persistent presser (not a forced forfeit timer)
		_begin_distribution(false)


func _begin_distribution(is_throw: bool) -> void:
	var side_f: float = float(goal_side)
	var best_mate: CharacterBody3D = _get_best_distribution_teammate()
	_dist_target_node = best_mate
	if is_instance_valid(best_mate):
		_dist_target_pos = best_mate.global_position
		_dist_target_vel = Vector3(best_mate.velocity.x, 0.0, best_mate.velocity.z)
	else:
		_dist_target_pos = Vector3(-side_f * 4.0, 0.0, 0.0)
		_dist_target_vel = Vector3.ZERO

	_gk_state = GKState.DISTRIBUTE_THROW if is_throw else GKState.DISTRIBUTE_KICK
	_state_timer = 0.0
	_state_duration = throw_duration if is_throw else dropkick_duration
	_dist_released = false
	_current_band = &"idle"
	gk_distribute_started.emit(&"throw" if is_throw else &"dropkick")


func _process_distribute(is_throw: bool, delta: float) -> void:
	_state_timer += delta
	_apply_velocity(Vector3.ZERO, decel, delta)
	_current_band = &"idle"

	if is_instance_valid(_dist_target_node):
		_dist_target_pos = _dist_target_node.global_position
		_dist_target_vel = Vector3(_dist_target_node.velocity.x, 0.0, _dist_target_node.velocity.z)
	elif is_instance_valid(_teammate):
		_dist_target_pos = _teammate.global_position
		_dist_target_vel = Vector3(_teammate.velocity.x, 0.0, _teammate.velocity.z)

	var to_target := Vector3(_dist_target_pos.x - global_position.x, 0.0, _dist_target_pos.z - global_position.z)
	if to_target.length_squared() > 0.001:
		_face_direction(to_target.normalized(), delta)

	var release_time: float = throw_release_time if is_throw else dropkick_release_time
	if not _dist_released and _state_timer >= release_time:
		_release_distribution(is_throw)

	if _state_timer >= _state_duration:
		_gk_state = GKState.SET_POSITION
		_hold_elapsed = 0.0


func _release_distribution(is_throw: bool) -> void:
	_dist_released = true
	_dist_cooldown = 0.65
	if not is_instance_valid(_ball) or not _ball.has_method("request_gk_release"):
		return

	var release_pos: Vector3 = get_ball_hold_world_position()
	var launch_vel: Vector3
	var launch_ang_vel: Vector3 = Vector3.ZERO
	var is_lob: bool = false
	var dist_type: StringName

	if is_throw:
		var lead_target: Vector3 = _clamp_point_to_pitch(_dist_target_pos + _dist_target_vel * 0.25)
		var to_lead := Vector3(lead_target.x - release_pos.x, 0.0, lead_target.z - release_pos.z)
		var dist: float = maxf(to_lead.length(), 0.5)
		var dir: Vector3 = to_lead / dist
		var throw_speed: float = clampf(dist * 1.15, 10.5, 14.5)
		launch_vel = Vector3(dir.x * throw_speed, 0.85, dir.z * throw_speed)
		dist_type = &"throw"
	else:
		var lead_target: Vector3 = _clamp_point_to_pitch(_dist_target_pos + _dist_target_vel * 0.45)
		var to_lead := Vector3(lead_target.x - release_pos.x, 0.0, lead_target.z - release_pos.z)
		var dist: float = maxf(to_lead.length(), 0.5)
		var dir: Vector3 = to_lead / dist
		var t_flight: float = clampf(dist / 10.5, 0.9, 1.45)
		var horiz_speed: float = clampf((dist / t_flight) * 1.15, 7.5, 19.5)
		var dy: float = 0.35 - release_pos.y
		var vy: float = clampf((dy + 0.5 * GRAVITY * t_flight * t_flight) / t_flight, 3.8, 10.5)
		launch_vel = Vector3(dir.x * horiz_speed, vy, dir.z * horiz_speed)
		var right_axis: Vector3 = dir.cross(Vector3.UP).normalized()
		launch_ang_vel = right_axis * 5.0
		is_lob = true
		dist_type = &"dropkick"

	_ball.call("request_gk_release", self, release_pos, launch_vel, launch_ang_vel, is_lob, dist_type)


func _is_attacker_blocking_lane(from_pos: Vector3, to_pos: Vector3) -> bool:
	var a := Vector2(from_pos.x, from_pos.z)
	var b := Vector2(to_pos.x, to_pos.z)
	var ab: Vector2 = b - a
	var ab_len_sq: float = ab.length_squared()
	if ab_len_sq < 0.0001:
		return false
	if is_instance_valid(_match_context) and _match_context.has_method("get_team_players"):
		var opps: Variant = _match_context.call("get_team_players", -_get_effective_team_side())
		if opps is Array:
			for opp_item: Variant in opps:
				if not is_instance_valid(opp_item) or not (opp_item is CharacterBody3D):
					continue
				var opp := opp_item as CharacterBody3D
				var op := Vector2(opp.global_position.x, opp.global_position.z)
				var ot: float = (op - a).dot(ab) / ab_len_sq
				if ot > 0.05 and ot < 0.95 and op.distance_to(a + ab * ot) < 1.8:
					return true
			return false
	if not is_instance_valid(_attacker):
		return false
	var p := Vector2(_attacker.global_position.x, _attacker.global_position.z)
	var t: float = (p - a).dot(ab) / ab_len_sq
	if t <= 0.05 or t >= 0.95:
		return false
	var closest: Vector2 = a + ab * t
	return p.distance_to(closest) < 1.8


func _apply_velocity(target_horiz_vel: Vector3, rate: float, delta: float) -> void:
	var current_horiz := Vector3(velocity.x, 0.0, velocity.z)
	current_horiz = current_horiz.move_toward(target_horiz_vel, rate * delta)
	velocity = current_horiz
	move_and_slide()
	_clamp_to_penalty_box()


func _face_direction(face_dir: Vector3, delta: float) -> void:
	var flat := Vector3(face_dir.x, 0.0, face_dir.z)
	if flat.length_squared() <= 0.001:
		return
	var target_yaw: float = atan2(-flat.z, flat.x)
	var diff: float = angle_difference(rotation.y, target_yaw)
	if absf(diff) < 0.025:
		return
	var smooth_step: float = diff * (1.0 - exp(-facing_turn_speed * delta))
	var max_step: float = max_yaw_rate * delta
	rotation.y += clampf(smooth_step, -max_step, max_step)


func _clamp_point_to_pitch(pt: Vector3) -> Vector3:
	var hx: float = maxf(goal_line_x - 0.5, 19.65)
	var hz: float = 33.5 if goal_line_x > 30.0 else 12.15
	if is_instance_valid(_match_context):
		var px: Variant = _match_context.get("pitch_half_x")
		var pz: Variant = _match_context.get("pitch_half_z")
		if (px is float or px is int) and float(px) > 5.0:
			hx = float(px) - 0.5
		if (pz is float or pz is int) and float(pz) > 5.0:
			hz = float(pz) - 0.5
	return Vector3(clampf(pt.x, -hx, hx), 0.0, clampf(pt.z, -hz, hz))


func _clamp_to_penalty_box() -> void:
	var side_f: float = float(goal_side)
	var defend_goal_x: float = side_f * goal_line_x
	var x_a: float = defend_goal_x - side_f * (penalty_box_depth - body_radius)
	var x_b: float = defend_goal_x - side_f * body_radius
	var min_x: float = minf(x_a, x_b)
	var max_x: float = maxf(x_a, x_b)
	var max_z: float = penalty_box_half_z - body_radius

	var clamped_x: float = clampf(position.x, min_x, max_x)
	var clamped_z: float = clampf(position.z, -max_z, max_z)
	if clamped_x != position.x:
		velocity.x = 0.0
	if clamped_z != position.z:
		velocity.z = 0.0
	position = Vector3(clamped_x, 0.0, clamped_z)


## Adjusts GK difficulty preset without altering default PRO baseline values.
## level: 0 = AMATEUR, 1 = PRO, 2 = WORLD_CLASS
func apply_difficulty(level: int) -> void:
	match clampi(level, 0, 2):
		0: # AMATEUR
			gk_reaction_delay = 0.25
			dive_low_speed = 6.3
			dive_high_speed = 6.8
			shuffle_speed = 4.0
			glove_reach_radius = 0.70
		2: # WORLD_CLASS
			gk_reaction_delay = 0.08
			dive_low_speed = 8.0
			dive_high_speed = 8.5
			shuffle_speed = 5.2
			glove_reach_radius = 0.88
		_: # PRO (baseline)
			gk_reaction_delay = 0.18
			dive_low_speed = 7.2
			dive_high_speed = 7.8
			shuffle_speed = 4.6
			glove_reach_radius = 0.78


## Triggers a human-controlled goalkeeper dive during penalty shootouts.
## dir_z: -1.0 (north/left), +1.0 (south/right), or 0.0 (stay center/catch)
func trigger_manual_dive(dir_z: float, is_high: bool = false) -> void:
	if is_diving():
		return
	_save_resolved = false
	_state_timer = 0.0
	_dive_start_z = global_position.z
	if absf(dir_z) < 0.15:
		_gk_state = GKState.INTERCEPT_CATCH
		_state_duration = 0.45
		_dive_target_z = global_position.z
		_save_target_pos = global_position + Vector3(0.0, 1.0, 0.0)
		gk_catch_started.emit()
		return
	var sign_z: float = 1.0 if dir_z > 0.0 else -1.0
	var max_reach: float = dive_high_max_z if is_high else dive_low_max_z
	_dive_target_z = clampf(sign_z * max_reach, -goal_half_z + 0.35, goal_half_z - 0.35)
	_dive_side = &"R" if sign_z > 0.0 else &"L"
	if goal_side > 0:
		_dive_side = &"L" if sign_z > 0.0 else &"R"
	_save_target_pos = Vector3(float(goal_side) * (goal_line_x - 0.6), 1.65 if is_high else 0.72, _dive_target_z)
	_gk_state = GKState.DIVE_HIGH if is_high else GKState.DIVE_LOW
	_state_duration = dive_high_duration if is_high else dive_low_duration
	gk_dive_started.emit(_dive_side, is_high, _save_target_pos)
