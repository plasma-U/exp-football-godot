extends RefCounted
class_name PositionBrain

const HYSTERESIS_BONUS: float = 0.08


static func for_line(line: StringName) -> PositionBrain:
	match line:
		&"DEF":
			var def_script: GDScript = load("res://src/ai/team/brains/defender_brain.gd") as GDScript
			return def_script.new() as PositionBrain
		&"FWD":
			var fwd_script: GDScript = load("res://src/ai/team/brains/forward_brain.gd") as GDScript
			return fwd_script.new() as PositionBrain
		_:
			var mid_script: GDScript = load("res://src/ai/team/brains/midfielder_brain.gd") as GDScript
			return mid_script.new() as PositionBrain


func get_brain_name() -> StringName:
	return &"BASE"


func evaluate_with_ball(
	actor: CharacterBody3D,
	ctx: MatchContext,
	_slot_info: Dictionary,
	_previous_action: StringName = &""
) -> Dictionary:
	var side: int = ctx.get_team_side(actor) if is_instance_valid(ctx) and is_instance_valid(actor) else 1
	return empty_ball_decision(actor, side)


func evaluate_off_ball(
	actor: CharacterBody3D,
	ctx: MatchContext,
	coord: TeamCoordinator,
	_slot_info: Dictionary
) -> Dictionary:
	var anchor: Vector3 = coord.get_anchor(actor) if is_instance_valid(coord) and is_instance_valid(actor) else (actor.global_position if is_instance_valid(actor) else Vector3.ZERO)
	var dist: float = flat_dist(actor.global_position, anchor) if is_instance_valid(actor) else 0.0
	return {
		"target_pos": anchor,
		"desired_band": band_for_dist(dist),
		"face_target": ctx.ball_pos if is_instance_valid(ctx) else anchor,
		"press_aggression": 1.0,
		"intent_label": &"",
	}


static func flat_dist(a: Vector3, b: Vector3) -> float:
	var dx: float = a.x - b.x
	var dz: float = a.z - b.z
	return sqrt(dx * dx + dz * dz)


static func clamp_pitch(pt: Vector3, ctx: MatchContext, margin: float = 1.2) -> Vector3:
	if not is_instance_valid(ctx):
		return Vector3(pt.x, 0.0, pt.z)
	var mx: float = maxf(1.0, ctx.pitch_half_extents.x - margin)
	var mz: float = maxf(1.0, ctx.pitch_half_extents.y - margin)
	return Vector3(clampf(pt.x, -mx, mx), 0.0, clampf(pt.z, -mz, mz))


static func point_to_segment_dist(p: Vector3, a: Vector3, b: Vector3) -> float:
	var p2 := Vector2(p.x, p.z)
	var a2 := Vector2(a.x, a.z)
	var b2 := Vector2(b.x, b.z)
	var ab: Vector2 = b2 - a2
	var len_sq: float = ab.length_squared()
	if len_sq < 0.0001:
		return p2.distance_to(a2)
	var t: float = clampf((p2 - a2).dot(ab) / len_sq, 0.0, 1.0)
	return p2.distance_to(a2 + ab * t)


static func nearest_opp_dist(pos: Vector3, opps: Array[CharacterBody3D]) -> float:
	var best: float = INF
	for opp: CharacterBody3D in opps:
		if is_instance_valid(opp):
			best = minf(best, flat_dist(pos, opp.global_position))
	return best


static func is_own_third(pos: Vector3, side: int, ctx: MatchContext) -> bool:
	var own_goal_x: float = ctx.get_defend_goal_x(side)
	var pitch_len: float = maxf(1.0, ctx.pitch_half_extents.x * 2.0)
	return absf(pos.x - own_goal_x) <= pitch_len * 0.34


static func is_attacking_third(pos: Vector3, side: int, ctx: MatchContext) -> bool:
	var att_goal_x: float = ctx.get_attack_goal_x(side)
	var pitch_len: float = maxf(1.0, ctx.pitch_half_extents.x * 2.0)
	return absf(pos.x - att_goal_x) <= pitch_len * 0.34


static func get_deepest_opposing_attacker_x(side: int, ctx: MatchContext) -> float:
	var opps: Array[CharacterBody3D] = ctx.get_team_outfield(-side)
	if opps.is_empty():
		return 0.0
	var own_goal_x: float = ctx.get_defend_goal_x(side)
	var best_x: float = 0.0
	var best_dist: float = INF
	for opp: CharacterBody3D in opps:
		if not is_instance_valid(opp):
			continue
		var d: float = absf(opp.global_position.x - own_goal_x)
		if d < best_dist:
			best_dist = d
			best_x = opp.global_position.x
	return best_x


static func get_opposing_defensive_line_x(side: int, ctx: MatchContext) -> float:
	var att_goal_x: float = ctx.get_attack_goal_x(side)
	var opps: Array[CharacterBody3D] = ctx.get_team_outfield(-side)
	if opps.is_empty():
		return att_goal_x * 0.5
	var best_x: float = att_goal_x * 0.5
	var best_dist: float = INF
	for opp: CharacterBody3D in opps:
		if not is_instance_valid(opp):
			continue
		var d: float = absf(opp.global_position.x - att_goal_x)
		if d < best_dist:
			best_dist = d
			best_x = opp.global_position.x
	return best_x


static func band_for_dist(dist: float, sprint_thresh: float = 7.0, jog_thresh: float = 2.0) -> StringName:
	if dist > sprint_thresh:
		return &"sprint"
	if dist > jog_thresh:
		return &"jog"
	return &"close_control"


static func get_slot_name(slot_info: Dictionary) -> StringName:
	return slot_info.get("slot_name", &"") as StringName


static func infer_teammate_slot(mate: CharacterBody3D, side: int, ctx: MatchContext) -> Dictionary:
	if not is_instance_valid(mate):
		return {}
	var coord_var: Variant = mate.get("_team_coordinator")
	if is_instance_valid(coord_var) and coord_var is TeamCoordinator:
		var info: Dictionary = (coord_var as TeamCoordinator).get_slot_info(mate)
		if not info.is_empty():
			return info
	if mate.has_meta(&"slot_info"):
		var meta_val: Variant = mate.get_meta(&"slot_info")
		if meta_val is Dictionary:
			return meta_val as Dictionary
	var own_goal_x: float = ctx.get_defend_goal_x(side)
	var pitch_len: float = maxf(1.0, ctx.pitch_half_extents.x * 2.0)
	var norm_x: float = clampf(absf(mate.global_position.x - own_goal_x) / pitch_len, 0.0, 1.0)
	var norm_abs_z: float = absf(mate.global_position.z) / maxf(1.0, ctx.pitch_half_extents.y)
	var z_sign: float = mate.global_position.z * ctx.get_attack_dir_x(side)
	if norm_x >= 0.62:
		return {"slot_name": &"ST", "line": &"FWD"}
	if norm_x >= 0.34:
		var m_name: StringName = (&"LM" if z_sign < 0.0 else &"RM") if norm_abs_z >= 0.50 else &"CM"
		return {"slot_name": m_name, "line": &"MID"}
	var d_name: StringName = (&"LB" if z_sign < 0.0 else &"RB") if norm_abs_z >= 0.50 else &"CB"
	return {"slot_name": d_name, "line": &"DEF"}


static func empty_ball_decision(actor: CharacterBody3D, side: int) -> Dictionary:
	return {
		"action": &"DRIBBLE",
		"score": 0.0,
		"target_pos": actor.global_position if is_instance_valid(actor) else Vector3.ZERO,
		"target_actor": null,
		"is_lob": false,
		"pass_speed": 0.0,
		"dribble_dir": Vector3(-float(side), 0.0, 0.0),
		"use_sprint": false,
		"intent_label": &"",
	}


static func pick_best_option(options: Array[Dictionary], previous_action: StringName) -> Dictionary:
	for opt: Dictionary in options:
		if previous_action != &"" and opt["action"] == previous_action and float(opt["score"]) > 0.0:
			opt["score"] = float(opt["score"]) + HYSTERESIS_BONUS
	var best: Dictionary = options[0]
	for i: int in range(1, options.size()):
		if float(options[i]["score"]) > float(best["score"]):
			best = options[i]
	return best
