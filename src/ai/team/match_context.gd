extends Node
class_name MatchContext

enum TeamSide {
	HOME = -1,
	AWAY = 1,
}

enum TeamPossession {
	LOOSE = 0,
	HOME = -1,
	AWAY = 1,
}

const FUTURE_STEPS: int = 40
const FUTURE_DT: float = 0.05
const GRAVITY: float = 9.8
const AIR_DRAG_COEFF: float = 0.016
const REST_SPEED_THRESHOLD: float = 0.08
const DEFAULT_ROLLING_DECEL: float = 2.0
const DEFAULT_GROUND_DRAG: float = 0.22
const DEFAULT_BALL_RADIUS: float = 0.20
const NOMINAL_SPRINT_SPEED: float = 8.0
const PERSISTENT_POSS_WINDOW: float = 1.65
const PASS_FLIGHT_MAX_TIME: float = 2.2

@export var pitch_half_extents: Vector2 = Vector2(20.0, 12.5)
@export var goal_mouth_half_z: float = 3.66
var attack_flip: int = 1

var home_outfield: Array[CharacterBody3D] = []
var away_outfield: Array[CharacterBody3D] = []
var home_gk: CharacterBody3D = null
var away_gk: CharacterBody3D = null

var ball_pos: Vector3 = Vector3.ZERO
var ball_vel: Vector3 = Vector3.ZERO
var ball_speed: float = 0.0
var ball_held_by_gk: bool = false
var gk_holder: Node3D = null
var possession: TeamPossession = TeamPossession.LOOSE
var carrier: CharacterBody3D = null
var ball_rest_pos: Vector3 = Vector3.ZERO
var pass_receiver: CharacterBody3D = null
var pass_team: int = 0
var pass_flight_timer: float = 0.0

var _ball: RigidBody3D = null
var _actor_sides: Dictionary = {}
var _future_positions: Array[Vector3] = []
var _intercept_etas: Dictionary = {}
var _intercept_points: Dictionary = {}
var _persistent_poss_team: int = 0
var _persistent_poss_timer: float = 0.0


func _physics_process(delta: float) -> void:
	update_context(delta)


func register_player(actor: CharacterBody3D, side: int, is_gk: bool = false) -> void:
	if actor == null or not is_instance_valid(actor):
		return
	var norm_side: int = TeamSide.HOME if side < 0 else TeamSide.AWAY
	unregister_player(actor)
	_actor_sides[actor.get_instance_id()] = norm_side
	if is_gk:
		if norm_side == TeamSide.HOME:
			home_gk = actor
		else:
			away_gk = actor
	else:
		if norm_side == TeamSide.HOME:
			home_outfield.append(actor)
		else:
			away_outfield.append(actor)


func unregister_player(actor: CharacterBody3D) -> void:
	if actor == null:
		return
	_actor_sides.erase(actor.get_instance_id())
	home_outfield.erase(actor)
	away_outfield.erase(actor)
	if home_gk == actor:
		home_gk = null
	if away_gk == actor:
		away_gk = null


func set_slot_actor(side: int, slot_index: int, actor: CharacterBody3D) -> void:
	if slot_index < 0:
		return
	var norm_side: int = TeamSide.HOME if side < 0 else TeamSide.AWAY
	var list: Array[CharacterBody3D] = home_outfield if norm_side == TeamSide.HOME else away_outfield
	var other_list: Array[CharacterBody3D] = away_outfield if norm_side == TeamSide.HOME else home_outfield
	if slot_index >= list.size():
		list.resize(slot_index + 1)

	var old_actor: CharacterBody3D = list[slot_index]
	if is_instance_valid(actor):
		for i: int in range(list.size()):
			if i != slot_index and list[i] == actor:
				list[i] = null
		for j: int in range(other_list.size()):
			if other_list[j] == actor:
				other_list[j] = null
		list[slot_index] = actor
		_actor_sides[actor.get_instance_id()] = norm_side
	else:
		list[slot_index] = null

	if is_instance_valid(old_actor) and old_actor != actor:
		if not list.has(old_actor) and not other_list.has(old_actor) and old_actor != home_gk and old_actor != away_gk:
			_actor_sides.erase(old_actor.get_instance_id())


func set_ball(ball_node: RigidBody3D) -> void:
	_ball = ball_node


func set_pass_in_flight(receiver: CharacterBody3D, team_side: int) -> void:
	if not is_instance_valid(receiver) or team_side == 0:
		clear_pass_in_flight()
		return
	pass_receiver = receiver
	pass_team = TeamSide.HOME if team_side < 0 else TeamSide.AWAY
	pass_flight_timer = PASS_FLIGHT_MAX_TIME
	_persistent_poss_team = pass_team
	_persistent_poss_timer = PASS_FLIGHT_MAX_TIME


func clear_pass_in_flight() -> void:
	pass_receiver = null
	pass_team = 0
	pass_flight_timer = 0.0


func is_pass_in_flight() -> bool:
	return pass_flight_timer > 0.0 and is_instance_valid(pass_receiver)


func reset_possession_state() -> void:
	clear_pass_in_flight()
	_persistent_poss_team = 0
	_persistent_poss_timer = 0.0
	possession = TeamPossession.LOOSE
	carrier = null


func get_ball() -> RigidBody3D:
	return _ball if is_instance_valid(_ball) else null


func get_team_side(actor: Node3D) -> int:
	if actor == null or not is_instance_valid(actor):
		return 0
	return int(_actor_sides.get(actor.get_instance_id(), 0))


func get_team_outfield(side: int) -> Array[CharacterBody3D]:
	var src: Array[CharacterBody3D] = home_outfield if side < 0 else away_outfield
	var out: Array[CharacterBody3D] = []
	for p: CharacterBody3D in src:
		if is_instance_valid(p):
			out.append(p)
	return out


func get_team_gk(side: int) -> CharacterBody3D:
	var gk: CharacterBody3D = home_gk if side < 0 else away_gk
	return gk if is_instance_valid(gk) else null


func get_team_players(side: int, include_gk: bool = true) -> Array[CharacterBody3D]:
	var out: Array[CharacterBody3D] = get_team_outfield(side)
	if include_gk:
		var gk: CharacterBody3D = get_team_gk(side)
		if gk != null:
			out.append(gk)
	return out


func get_teammates(actor: CharacterBody3D, include_gk: bool = false) -> Array[CharacterBody3D]:
	var side: int = get_team_side(actor)
	if side == 0:
		return []
	var out: Array[CharacterBody3D] = []
	for p: CharacterBody3D in get_team_outfield(side):
		if p != actor:
			out.append(p)
	if include_gk:
		var gk: CharacterBody3D = get_team_gk(side)
		if gk != null and gk != actor:
			out.append(gk)
	return out


func get_opponents(actor: CharacterBody3D, include_gk: bool = false) -> Array[CharacterBody3D]:
	var side: int = get_team_side(actor)
	if side == 0:
		return []
	var opp_side: int = -side
	var out: Array[CharacterBody3D] = get_team_outfield(opp_side)
	if include_gk:
		var gk: CharacterBody3D = get_team_gk(opp_side)
		if gk != null:
			out.append(gk)
	return out


func get_attack_goal_x(side: int) -> float:
	return -float(side * attack_flip) * pitch_half_extents.x


func get_defend_goal_x(side: int) -> float:
	return float(side * attack_flip) * pitch_half_extents.x


func get_attack_dir_x(side: int) -> float:
	return -float(side * attack_flip)


func get_defend_dir_x(side: int) -> float:
	return float(side * attack_flip)


func get_offside_line_x(attacking_side: int) -> float:
	var opps: Array[CharacterBody3D] = get_team_players(-attacking_side, true)
	if opps.size() < 2:
		return get_attack_goal_x(attacking_side)
	var att_dir: float = get_attack_dir_x(attacking_side)
	var projs: Array[float] = []
	for opp: CharacterBody3D in opps:
		if is_instance_valid(opp):
			projs.append(opp.global_position.x * att_dir)
	if projs.size() < 2:
		return get_attack_goal_x(attacking_side)
	projs.sort()
	var second_last_proj: float = projs[projs.size() - 2]
	return second_last_proj * att_dir


func is_actor_offside(actor: CharacterBody3D, attacking_side: int) -> bool:
	if not is_instance_valid(actor):
		return false
	var opps: Array[CharacterBody3D] = get_team_players(-attacking_side, true)
	if opps.size() < 2:
		return false
	var att_dir: float = get_attack_dir_x(attacking_side)
	var actor_proj: float = actor.global_position.x * att_dir
	if actor_proj <= 0.0:
		return false
	var ball_proj: float = ball_pos.x * att_dir
	if actor_proj <= ball_proj + 0.25:
		return false
	var line_proj: float = get_offside_line_x(attacking_side) * att_dir
	return actor_proj > line_proj + 0.25


func update_context(delta: float = 0.0) -> void:
	_prune_invalid_actors()
	_intercept_etas.clear()
	_intercept_points.clear()

	if delta > 0.0:
		if pass_flight_timer > 0.0:
			pass_flight_timer = maxf(0.0, pass_flight_timer - delta)
			if pass_flight_timer <= 0.0:
				clear_pass_in_flight()
		if _persistent_poss_timer > 0.0:
			_persistent_poss_timer = maxf(0.0, _persistent_poss_timer - delta)
			if _persistent_poss_timer <= 0.0:
				_persistent_poss_team = 0
	elif not is_instance_valid(pass_receiver):
		clear_pass_in_flight()

	if not is_instance_valid(_ball):
		ball_pos = Vector3.ZERO
		ball_vel = Vector3.ZERO
		ball_speed = 0.0
		ball_held_by_gk = false
		gk_holder = null
		possession = TeamPossession.LOOSE
		carrier = null
		ball_rest_pos = Vector3.ZERO
		_future_positions.clear()
		return

	ball_pos = _ball.global_position
	ball_vel = _ball.linear_velocity
	ball_speed = ball_vel.length()
	ball_held_by_gk = _ball.has_method("is_held_by_gk") and bool(_ball.call("is_held_by_gk"))
	gk_holder = _ball.call("get_gk_holder") as Node3D if (ball_held_by_gk and _ball.has_method("get_gk_holder")) else null

	_simulate_ball_future()
	_update_possession()
	_cache_outfield_intercepts()


func ball_pos_at(t: float) -> Vector3:
	if _future_positions.is_empty():
		return ball_pos
	var clamped_t: float = clampf(t, 0.0, float(_future_positions.size() - 1) * FUTURE_DT)
	var f_idx: float = clamped_t / FUTURE_DT
	var idx0: int = clampi(int(floor(f_idx)), 0, _future_positions.size() - 1)
	var idx1: int = clampi(idx0 + 1, 0, _future_positions.size() - 1)
	var frac: float = f_idx - float(idx0)
	return _future_positions[idx0].lerp(_future_positions[idx1], frac)


func get_intercept_eta(actor: CharacterBody3D) -> float:
	if actor == null or not is_instance_valid(actor):
		return INF
	var id: int = actor.get_instance_id()
	if _intercept_etas.has(id):
		return float(_intercept_etas[id])
	var info: Dictionary = _compute_intercept_for(actor)
	_intercept_etas[id] = float(info["eta"])
	_intercept_points[id] = info["point"]
	return float(info["eta"])


func get_intercept_point(actor: CharacterBody3D) -> Vector3:
	if actor == null or not is_instance_valid(actor):
		return ball_pos
	var id: int = actor.get_instance_id()
	if _intercept_points.has(id):
		return _intercept_points[id]
	var info: Dictionary = _compute_intercept_for(actor)
	_intercept_etas[id] = float(info["eta"])
	_intercept_points[id] = info["point"]
	return info["point"]


func _prune_invalid_actors() -> void:
	for i: int in range(home_outfield.size() - 1, -1, -1):
		if not is_instance_valid(home_outfield[i]):
			home_outfield.remove_at(i)
	for i: int in range(away_outfield.size() - 1, -1, -1):
		if not is_instance_valid(away_outfield[i]):
			away_outfield.remove_at(i)
	if home_gk != null and not is_instance_valid(home_gk):
		home_gk = null
	if away_gk != null and not is_instance_valid(away_gk):
		away_gk = null


func _simulate_ball_future() -> void:
	_future_positions.clear()
	var rolling_decel: float = DEFAULT_ROLLING_DECEL
	var ground_drag: float = DEFAULT_GROUND_DRAG
	var ball_radius: float = DEFAULT_BALL_RADIUS
	if is_instance_valid(_ball):
		var decel_var: Variant = _ball.get("ground_rolling_decel")
		if decel_var is float or decel_var is int:
			rolling_decel = float(decel_var)
		var drag_var: Variant = _ball.get("ground_drag_coeff")
		if drag_var is float or drag_var is int:
			ground_drag = float(drag_var)
		var rad_var: Variant = _ball.get("ball_radius")
		if rad_var is float or rad_var is int:
			ball_radius = float(rad_var)

	var sim_pos: Vector3 = ball_pos
	var sim_vel: Vector3 = ball_vel
	_future_positions.append(sim_pos)
	var max_x: float = pitch_half_extents.x - ball_radius
	var max_z: float = pitch_half_extents.y - ball_radius

	for _i: int in range(FUTURE_STEPS):
		var grounded: bool = sim_pos.y <= ball_radius + 0.04 and absf(sim_vel.y) <= 0.35
		if grounded:
			var h_speed: float = sqrt(sim_vel.x * sim_vel.x + sim_vel.z * sim_vel.z)
			if h_speed < REST_SPEED_THRESHOLD:
				sim_vel = Vector3.ZERO
			else:
				var decel_rate: float = rolling_decel + ground_drag * h_speed
				var new_speed: float = maxf(0.0, h_speed - decel_rate * FUTURE_DT)
				if new_speed < REST_SPEED_THRESHOLD:
					sim_vel = Vector3.ZERO
				else:
					var s: float = new_speed / h_speed
					sim_vel.x *= s
					sim_vel.z *= s
					sim_vel.y = 0.0
		else:
			var spd: float = sim_vel.length()
			if spd > 0.001:
				sim_vel -= sim_vel * (AIR_DRAG_COEFF * spd * FUTURE_DT)
			sim_vel.y -= GRAVITY * FUTURE_DT

		sim_pos += sim_vel * FUTURE_DT
		if sim_pos.y < ball_radius:
			sim_pos.y = ball_radius
			if sim_vel.y < -0.5:
				sim_vel.y = -sim_vel.y * 0.58
				sim_vel.x *= 0.88
				sim_vel.z *= 0.88
			else:
				sim_vel.y = 0.0
		sim_pos.x = clampf(sim_pos.x, -max_x, max_x)
		sim_pos.z = clampf(sim_pos.z, -max_z, max_z)
		_future_positions.append(sim_pos)

	ball_rest_pos = sim_pos


func _is_fast_ball_moving_away_from(actor: Node3D) -> bool:
	if not is_instance_valid(actor):
		return false
	var h_vel := Vector2(ball_vel.x, ball_vel.z)
	var h_speed: float = h_vel.length()
	if h_speed <= 8.5:
		return false
	var to_ball := Vector2(ball_pos.x - actor.global_position.x, ball_pos.z - actor.global_position.z)
	if to_ball.length_squared() < 0.04:
		return false
	return h_vel.normalized().dot(to_ball.normalized()) > 0.4


func _closest_actor_dist_in_list(list: Array[CharacterBody3D]) -> float:
	var best: float = INF
	for actor: CharacterBody3D in list:
		if not is_instance_valid(actor):
			continue
		var dx: float = ball_pos.x - actor.global_position.x
		var dz: float = ball_pos.z - actor.global_position.z
		best = minf(best, sqrt(dx * dx + dz * dz))
	return best


func _update_possession() -> void:
	if ball_held_by_gk and is_instance_valid(gk_holder):
		var holder_side: int = get_team_side(gk_holder)
		if holder_side != 0:
			clear_pass_in_flight()
			_persistent_poss_team = holder_side
			_persistent_poss_timer = PERSISTENT_POSS_WINDOW
			possession = holder_side as TeamPossession
			carrier = gk_holder as CharacterBody3D
			return

	var last_actor: Node3D = _ball.call("get_last_touch_actor") as Node3D if _ball.has_method("get_last_touch_actor") else null
	var last_age: float = float(_ball.call("get_last_touch_age")) if _ball.has_method("get_last_touch_age") else 999.0

	if is_instance_valid(last_actor) and last_actor is CharacterBody3D:
		var last_side: int = get_team_side(last_actor)
		if last_side != 0:
			# If an opponent touched the ball, cancel any active pass-in-flight lock.
			if is_pass_in_flight() and last_side != pass_team and last_age <= 0.35:
				clear_pass_in_flight()
			# If the intended pass receiver reached and touched the ball, pass is completed.
			if is_pass_in_flight() and last_actor == pass_receiver and last_age <= 0.25:
				clear_pass_in_flight()
			if last_age <= 0.75 and not _is_fast_ball_moving_away_from(last_actor):
				var ldx: float = ball_pos.x - last_actor.global_position.x
				var ldz: float = ball_pos.z - last_actor.global_position.z
				var last_dist: float = sqrt(ldx * ldx + ldz * ldz)
				var opp_list: Array[CharacterBody3D] = get_team_players(-last_side, true)
				var min_opp_dist: float = _closest_actor_dist_in_list(opp_list)
				if last_dist <= 2.35 and (min_opp_dist == INF or last_dist <= min_opp_dist + 0.20):
					_persistent_poss_team = last_side
					_persistent_poss_timer = PERSISTENT_POSS_WINDOW
					possession = last_side as TeamPossession
					carrier = last_actor as CharacterBody3D
					return

	var ball_poss: Node3D = _ball.call("get_possession_actor", 1.85) as Node3D if _ball.has_method("get_possession_actor") else null
	if is_instance_valid(ball_poss) and ball_poss is CharacterBody3D:
		var poss_side: int = get_team_side(ball_poss)
		if poss_side != 0 and not _is_fast_ball_moving_away_from(ball_poss):
			if is_pass_in_flight() and poss_side != pass_team:
				clear_pass_in_flight()
			_persistent_poss_team = poss_side
			_persistent_poss_timer = PERSISTENT_POSS_WINDOW
			possession = poss_side as TeamPossession
			carrier = ball_poss as CharacterBody3D
			return

	# Keep team possession stable while a targeted pass is traveling in flight.
	if is_pass_in_flight() and pass_team != 0:
		var opp_min: float = _closest_actor_dist_in_list(get_team_players(-pass_team, true))
		if opp_min > 1.1:
			possession = pass_team as TeamPossession
			carrier = pass_receiver
			return
		clear_pass_in_flight()

	# Keep persistent possession during brief sprint knock-on dribbles.
	if _persistent_poss_timer > 0.0 and _persistent_poss_team != 0 and is_instance_valid(last_actor) and last_actor is CharacterBody3D:
		var persist_side: int = get_team_side(last_actor)
		if persist_side == _persistent_poss_team:
			var pdx: float = ball_pos.x - last_actor.global_position.x
			var pdz: float = ball_pos.z - last_actor.global_position.z
			var p_dist: float = sqrt(pdx * pdx + pdz * pdz)
			var opp_near: float = _closest_actor_dist_in_list(get_team_players(-persist_side, true))
			if p_dist <= 4.2 and opp_near > 1.35:
				possession = persist_side as TeamPossession
				carrier = last_actor as CharacterBody3D
				return

	var nearest_any: float = minf(
		_closest_actor_dist_in_list(get_team_players(TeamSide.HOME, true)),
		_closest_actor_dist_in_list(get_team_players(TeamSide.AWAY, true))
	)
	if nearest_any > 1.55 or (is_instance_valid(last_actor) and _is_fast_ball_moving_away_from(last_actor)):
		possession = TeamPossession.LOOSE
		carrier = null
		return

	possession = TeamPossession.LOOSE
	carrier = null


func _cache_outfield_intercepts() -> void:
	for actor: CharacterBody3D in home_outfield:
		if is_instance_valid(actor):
			var info: Dictionary = _compute_intercept_for(actor)
			var id: int = actor.get_instance_id()
			_intercept_etas[id] = float(info["eta"])
			_intercept_points[id] = info["point"]
	for actor: CharacterBody3D in away_outfield:
		if is_instance_valid(actor):
			var info: Dictionary = _compute_intercept_for(actor)
			var id: int = actor.get_instance_id()
			_intercept_etas[id] = float(info["eta"])
			_intercept_points[id] = info["point"]


func _compute_intercept_for(actor: CharacterBody3D) -> Dictionary:
	var a_pos: Vector3 = actor.global_position
	for i: int in range(_future_positions.size()):
		var pt: Vector3 = _future_positions[i]
		var t: float = float(i) * FUTURE_DT
		var dx: float = pt.x - a_pos.x
		var dz: float = pt.z - a_pos.z
		var dist: float = sqrt(dx * dx + dz * dz)
		if dist <= NOMINAL_SPRINT_SPEED * t + 0.35:
			return {"eta": t, "point": Vector3(pt.x, 0.0, pt.z)}
	var rdx: float = ball_rest_pos.x - a_pos.x
	var rdz: float = ball_rest_pos.z - a_pos.z
	var r_dist: float = sqrt(rdx * rdx + rdz * rdz)
	return {"eta": r_dist / NOMINAL_SPRINT_SPEED, "point": Vector3(ball_rest_pos.x, 0.0, ball_rest_pos.z)}
