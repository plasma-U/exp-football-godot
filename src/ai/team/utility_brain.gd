extends RefCounted
class_name UtilityBrain

const DRIBBLE_ANGLES_DEG: Array[float] = [0.0, 22.0, -22.0, 45.0, -45.0, 68.0, -68.0]
const HYSTERESIS_BONUS: float = 0.08


static func evaluate(
	actor: CharacterBody3D,
	ctx: MatchContext,
	previous_action: StringName = &"",
	line_hint: StringName = &""
) -> Dictionary:
	if line_hint != &"":
		var pb_script: GDScript = load("res://src/ai/team/brains/position_brain.gd") as GDScript
		if pb_script != null:
			var brain: RefCounted = pb_script.call("for_line", line_hint) as RefCounted
			if brain != null:
				return brain.call("evaluate_with_ball", actor, ctx, {"line": line_hint}, previous_action) as Dictionary
	var fallback := {
		"action": &"DRIBBLE",
		"score": 0.0,
		"target_pos": actor.global_position if is_instance_valid(actor) else Vector3.ZERO,
		"target_actor": null,
		"is_lob": false,
		"pass_speed": 0.0,
		"dribble_dir": Vector3.LEFT,
		"use_sprint": false,
	}
	if not is_instance_valid(actor) or not is_instance_valid(ctx):
		return fallback

	var side: int = ctx.get_team_side(actor)
	if side == 0:
		return fallback

	var shoot_opt: Dictionary = _eval_shoot(actor, side, ctx)
	var pass_opt: Dictionary = _eval_pass(actor, side, ctx)
	var dribble_opt: Dictionary = _eval_dribble(actor, side, ctx)
	var clear_opt: Dictionary = _eval_clear(actor, side, ctx)

	var options: Array[Dictionary] = [shoot_opt, pass_opt, dribble_opt, clear_opt]
	for opt: Dictionary in options:
		if previous_action != &"" and opt["action"] == previous_action and float(opt["score"]) > 0.0:
			opt["score"] = float(opt["score"]) + HYSTERESIS_BONUS

	var best: Dictionary = options[0]
	for i: int in range(1, options.size()):
		if float(options[i]["score"]) > float(best["score"]):
			best = options[i]
	return best


static func _flat_dist(a: Vector3, b: Vector3) -> float:
	var dx: float = a.x - b.x
	var dz: float = a.z - b.z
	return sqrt(dx * dx + dz * dz)


static func _point_to_segment_dist(p: Vector3, a: Vector3, b: Vector3) -> float:
	var p2 := Vector2(p.x, p.z)
	var a2 := Vector2(a.x, a.z)
	var b2 := Vector2(b.x, b.z)
	var ab: Vector2 = b2 - a2
	var len_sq: float = ab.length_squared()
	if len_sq < 0.0001:
		return p2.distance_to(a2)
	var t: float = clampf((p2 - a2).dot(ab) / len_sq, 0.0, 1.0)
	return p2.distance_to(a2 + ab * t)


static func _nearest_opp_dist(pos: Vector3, opps: Array[CharacterBody3D]) -> float:
	var best: float = INF
	for opp: CharacterBody3D in opps:
		if is_instance_valid(opp):
			best = minf(best, _flat_dist(pos, opp.global_position))
	return best


static func _eval_shoot(actor: CharacterBody3D, side: int, ctx: MatchContext) -> Dictionary:
	var ball_pos: Vector3 = ctx.ball_pos
	var att_goal_x: float = ctx.get_attack_goal_x(side)
	var attack_dir_x: float = ctx.get_attack_dir_x(side)
	var opp_gk: CharacterBody3D = ctx.get_team_gk(-side)
	var opps: Array[CharacterBody3D] = ctx.get_opponents(actor, false)

	var max_shoot_dist: float = maxf(20.0, ctx.pitch_half_extents.x * 0.65)
	var dist_to_goal: float = _flat_dist(ball_pos, Vector3(att_goal_x, 0.0, 0.0))
	if dist_to_goal > max_shoot_dist:
		return {"action": &"SHOOT", "score": 0.0, "target_pos": Vector3(att_goal_x, 0.0, 0.0), "target_actor": null, "is_lob": false, "pass_speed": 0.0, "dribble_dir": Vector3(attack_dir_x, 0.0, 0.0), "use_sprint": false}

	# Aim at far corner opposite opposing GK.
	var gk_z: float = opp_gk.global_position.z if is_instance_valid(opp_gk) else 0.0
	var far_sign: float = -1.0 if gk_z >= 0.0 else 1.0
	var max_corner_z: float = maxf(0.8, ctx.goal_mouth_half_z - 0.75)
	var target_z: float = far_sign * clampf(max_corner_z, 1.2, 2.9)
	var target_pos := Vector3(att_goal_x, 0.0, target_z)

	var to_target := Vector3(target_pos.x - ball_pos.x, 0.0, target_pos.z - ball_pos.z)
	var shoot_dir: Vector3 = to_target.normalized() if to_target.length_squared() > 0.0001 else Vector3(attack_dir_x, 0.0, 0.0)

	# Distance & angle quality.
	var dist_factor: float = clampf(1.0 - (dist_to_goal - 6.0) / maxf(1.0, max_shoot_dist - 6.0), 0.15, 1.0)
	var forward_align: float = clampf(shoot_dir.x * attack_dir_x, 0.0, 1.0)
	var angle_factor: float = clampf((forward_align - 0.25) / 0.75, 0.0, 1.0)

	# Blocked shooting lane check.
	var blocked_penalty: float = 0.0
	for opp: CharacterBody3D in opps:
		if not is_instance_valid(opp):
			continue
		var seg_d: float = _point_to_segment_dist(opp.global_position, ball_pos, target_pos)
		var opp_ahead: float = (opp.global_position.x - ball_pos.x) * attack_dir_x
		if opp_ahead > 0.15 and opp_ahead < dist_to_goal and seg_d < 1.35:
			blocked_penalty += (1.35 - seg_d) * 0.48

	# Detect rushed opposing GK for chip lob.
	var is_lob: bool = false
	var lob_bonus: float = 0.0
	if is_instance_valid(opp_gk):
		var gk_depth: float = absf(att_goal_x - opp_gk.global_position.x)
		if gk_depth > 4.0 and dist_to_goal >= 7.0 and dist_to_goal <= 17.0:
			is_lob = true
			lob_bonus = 0.22

	var score: float = clampf(0.32 + dist_factor * 0.58 + angle_factor * 0.24 + lob_bonus - blocked_penalty, 0.0, 1.25)
	if dist_to_goal > max_shoot_dist * 0.85 and blocked_penalty > 0.25:
		score *= 0.45

	return {
		"action": &"SHOOT",
		"score": score,
		"target_pos": target_pos,
		"target_actor": null,
		"is_lob": is_lob,
		"pass_speed": 0.0,
		"dribble_dir": shoot_dir,
		"use_sprint": false,
	}


static func eval_shoot(actor: CharacterBody3D, side: int, ctx: MatchContext) -> Dictionary:
	return _eval_shoot(actor, side, ctx)


static func eval_pass(actor: CharacterBody3D, side: int, ctx: MatchContext) -> Dictionary:
	return _eval_pass(actor, side, ctx)


static func eval_dribble(actor: CharacterBody3D, side: int, ctx: MatchContext) -> Dictionary:
	return _eval_dribble(actor, side, ctx)


static func eval_clear(actor: CharacterBody3D, side: int, ctx: MatchContext) -> Dictionary:
	return _eval_clear(actor, side, ctx)


static func score_pass_to_mate(
	ball_pos: Vector3,
	mate: CharacterBody3D,
	side: int,
	ctx: MatchContext,
	opps: Array[CharacterBody3D]
) -> Dictionary:
	var attack_dir_x: float = ctx.get_attack_dir_x(side)
	var att_goal_x: float = ctx.get_attack_goal_x(side)
	var empty := {
		"action": &"PASS",
		"score": 0.0,
		"target_pos": ball_pos,
		"target_actor": null,
		"is_lob": false,
		"pass_speed": 0.0,
		"dribble_dir": Vector3(attack_dir_x, 0.0, 0.0),
		"use_sprint": false,
	}
	if not is_instance_valid(mate):
		return empty
	var max_pass_dist: float = maxf(22.0, ctx.pitch_half_extents.x * 0.65)
	var raw_dist: float = _flat_dist(ball_pos, mate.global_position)
	var est_speed: float = clampf(10.0 + raw_dist * 0.45, 10.0, 20.0)
	var t_lead: float = clampf(raw_dist / est_speed, 0.16, 0.72)
	var lead_pos: Vector3 = mate.global_position + Vector3(mate.velocity.x, 0.0, mate.velocity.z) * t_lead
	lead_pos.x = clampf(lead_pos.x, -ctx.pitch_half_extents.x + 1.0, ctx.pitch_half_extents.x - 1.0)
	lead_pos.z = clampf(lead_pos.z, -ctx.pitch_half_extents.y + 1.0, ctx.pitch_half_extents.y - 1.0)
	var dist: float = _flat_dist(ball_pos, lead_pos)
	if dist < 4.5 or dist > max_pass_dist:
		return empty

	var is_cross: bool = (
		absf(ball_pos.z) > 15.0
		and _flat_dist(ball_pos, Vector3(att_goal_x, 0.0, 0.0)) < 26.5
		and absf(mate.global_position.x - att_goal_x) < 17.0
		and absf(mate.global_position.z) < 11.0
	)

	var min_lane_d: float = 6.0
	for opp: CharacterBody3D in opps:
		if not is_instance_valid(opp):
			continue
		var d_seg: float = _point_to_segment_dist(opp.global_position, ball_pos, lead_pos)
		min_lane_d = minf(min_lane_d, d_seg)
	if not is_cross and min_lane_d < 1.35:
		return empty

	var lane_score: float = 0.75 if is_cross else clampf((min_lane_d - 1.35) / 3.2, 0.0, 1.0)
	var prog_x: float = (lead_pos.x - ball_pos.x) * attack_dir_x
	var prog_score: float = clampf(prog_x / 12.0, -0.20, 1.0)
	var receiver_open: float = clampf(_nearest_opp_dist(lead_pos, opps) / 5.2, 0.0, 1.0)
	var dist_score: float = clampf(1.0 - absf(dist - 11.5) / 16.0, 0.25, 1.0)
	var cross_bonus: float = 0.14 if is_cross else 0.0
	var pressure_bonus: float = 0.10 if (min_lane_d >= 2.0 and _nearest_opp_dist(ball_pos, opps) < 4.5) else 0.0
	var score: float = clampf(0.22 + lane_score * 0.32 + prog_score * 0.30 + receiver_open * 0.20 + dist_score * 0.10 + cross_bonus + pressure_bonus, 0.0, 0.94)
	if ctx.is_actor_offside(mate, side):
		score *= 0.10
	var dir_v := Vector3(lead_pos.x - ball_pos.x, 0.0, lead_pos.z - ball_pos.z)
	var pass_dir: Vector3 = dir_v.normalized() if dir_v.length_squared() > 0.0001 else Vector3(attack_dir_x, 0.0, 0.0)
	var v_arrive: float = clampf(3.2 + dist * 0.08, 3.2, 5.4)
	var kin_speed: float = clampf(sqrt(v_arrive * v_arrive + 2.0 * 3.1 * dist), 8.2, 21.5)
	return {
		"action": &"PASS",
		"score": score,
		"target_pos": lead_pos,
		"target_actor": mate,
		"is_lob": is_cross,
		"pass_speed": kin_speed,
		"dribble_dir": pass_dir,
		"use_sprint": false,
	}


static func _eval_pass(actor: CharacterBody3D, side: int, ctx: MatchContext) -> Dictionary:
	var mates: Array[CharacterBody3D] = ctx.get_teammates(actor, false)
	var attack_dir_x: float = ctx.get_attack_dir_x(side)
	var empty := {
		"action": &"PASS",
		"score": 0.0,
		"target_pos": ctx.ball_pos,
		"target_actor": null,
		"is_lob": false,
		"pass_speed": 0.0,
		"dribble_dir": Vector3(attack_dir_x, 0.0, 0.0),
		"use_sprint": false,
	}
	if mates.is_empty():
		return empty

	var opps: Array[CharacterBody3D] = ctx.get_opponents(actor, false)
	var ball_pos: Vector3 = ctx.ball_pos
	var best: Dictionary = empty
	for mate: CharacterBody3D in mates:
		var cand: Dictionary = score_pass_to_mate(ball_pos, mate, side, ctx, opps)
		if float(cand["score"]) > float(best["score"]):
			best = cand
	return best


static func _eval_dribble(actor: CharacterBody3D, side: int, ctx: MatchContext) -> Dictionary:
	var ball_pos: Vector3 = ctx.ball_pos
	var att_goal_x: float = ctx.get_attack_goal_x(side)
	var attack_dir_x: float = ctx.get_attack_dir_x(side)
	var to_goal := Vector3(att_goal_x - ball_pos.x, 0.0, -ball_pos.z * 0.45)
	var base_dir: Vector3 = to_goal.normalized() if to_goal.length_squared() > 0.0001 else Vector3(attack_dir_x, 0.0, 0.0)
	var opps: Array[CharacterBody3D] = ctx.get_opponents(actor, false)

	var best_score: float = -INF
	var best_dir: Vector3 = base_dir
	var best_ahead_opp: float = INF

	for deg: float in DRIBBLE_ANGLES_DEG:
		var rad: float = deg_to_rad(deg)
		var ray_dir: Vector3 = base_dir.rotated(Vector3.UP, rad).normalized()
		var ahead_opp_dist: float = INF
		var opp_penalty: float = 0.0
		for opp: CharacterBody3D in opps:
			if not is_instance_valid(opp):
				continue
			var rel := Vector3(opp.global_position.x - ball_pos.x, 0.0, opp.global_position.z - ball_pos.z)
			var dist: float = rel.length()
			if dist < 0.01:
				opp_penalty += 0.9
				ahead_opp_dist = 0.0
				continue
			var proj: float = rel.dot(ray_dir)
			if proj > 0.0:
				var perp: float = (rel - ray_dir * proj).length()
				if perp < 2.6:
					ahead_opp_dist = minf(ahead_opp_dist, proj)
				if dist < 3.8:
					var dir_threat: float = clampf(rel.normalized().dot(ray_dir), 0.0, 1.0)
					opp_penalty += (3.8 - dist) / 3.8 * dir_threat * 0.55

		var probe_pt: Vector3 = ball_pos + ray_dir * 4.5
		var boundary_penalty: float = 0.0
		if absf(probe_pt.x) > ctx.pitch_half_extents.x - 1.5:
			boundary_penalty += 0.35
		if absf(probe_pt.z) > ctx.pitch_half_extents.y - 1.5:
			boundary_penalty += 0.35

		var forward_score: float = clampf((ray_dir.x * attack_dir_x + 1.0) * 0.5, 0.0, 1.0)
		var space_score: float = clampf(minf(ahead_opp_dist, 7.0) / 7.0, 0.0, 1.0)
		var ray_score: float = 0.22 + forward_score * 0.22 + space_score * 0.32 - opp_penalty - boundary_penalty
		if ray_score > best_score:
			best_score = ray_score
			best_dir = ray_dir
			best_ahead_opp = ahead_opp_dist

	var use_sprint: bool = best_ahead_opp > 3.6
	return {
		"action": &"DRIBBLE",
		"score": clampf(best_score, 0.0, 1.0),
		"target_pos": ball_pos + best_dir * 4.5,
		"target_actor": null,
		"is_lob": false,
		"pass_speed": 0.0,
		"dribble_dir": best_dir,
		"use_sprint": use_sprint,
	}


static func _eval_clear(actor: CharacterBody3D, side: int, ctx: MatchContext) -> Dictionary:
	var ball_pos: Vector3 = ctx.ball_pos
	var own_goal_x: float = ctx.get_defend_goal_x(side)
	var pitch_len: float = ctx.pitch_half_extents.x * 2.0
	var dist_from_own_goal: float = absf(ball_pos.x - own_goal_x)
	var in_own_third: bool = dist_from_own_goal <= pitch_len * 0.33
	var opps: Array[CharacterBody3D] = ctx.get_opponents(actor, false)
	var nearest_opp: float = _nearest_opp_dist(ball_pos, opps)
	var clear_dir := Vector3(ctx.get_attack_dir_x(side), 0.0, signf(ball_pos.z) * 0.35).normalized()

	var score: float = 0.0
	if in_own_third and nearest_opp < 2.2:
		var pressure: float = clampf((2.2 - nearest_opp) / 2.2, 0.0, 1.0)
		score = 0.55 + pressure * 0.40

	return {
		"action": &"CLEAR",
		"score": score,
		"target_pos": ball_pos + clear_dir * 16.0,
		"target_actor": null,
		"is_lob": true,
		"pass_speed": 18.0,
		"dribble_dir": clear_dir,
		"use_sprint": false,
	}
