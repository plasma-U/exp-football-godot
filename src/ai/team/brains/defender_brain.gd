extends PositionBrain
class_name DefenderBrain

const GOAL_SIDE_OFFSET: float = 2.2
const CB_LINE_TOLERANCE: float = 2.0
const CLEAR_PRESSURE_DIST: float = 3.6
const DRIBBLE_RISK_DIST: float = 6.5
const MAX_SHOOT_DIST: float = 16.0


func get_brain_name() -> StringName:
	return &"DEF"


func evaluate_with_ball(
	actor: CharacterBody3D,
	ctx: MatchContext,
	_slot_info: Dictionary,
	previous_action: StringName = &""
) -> Dictionary:
	if not is_instance_valid(actor) or not is_instance_valid(ctx):
		return empty_ball_decision(actor, 1)
	var side: int = ctx.get_team_side(actor)
	if side == 0:
		return empty_ball_decision(actor, 1)

	var ball_pos: Vector3 = ctx.ball_pos
	var opps: Array[CharacterBody3D] = ctx.get_opponents(actor, false)
	var own_third: bool = is_own_third(ball_pos, side, ctx)
	var opp_dist: float = nearest_opp_dist(ball_pos, opps)
	var att_goal_x: float = ctx.get_attack_goal_x(side)
	var dist_to_goal: float = flat_dist(ball_pos, Vector3(att_goal_x, 0.0, 0.0))

	# Base options.
	var shoot_opt: Dictionary = UtilityBrain.eval_shoot(actor, side, ctx)
	if dist_to_goal > MAX_SHOOT_DIST:
		shoot_opt["score"] = 0.0
	shoot_opt["intent_label"] = &"DEF_REBOUND_SHOT"

	var dribble_opt: Dictionary = UtilityBrain.eval_dribble(actor, side, ctx)
	if own_third and opp_dist < DRIBBLE_RISK_DIST:
		dribble_opt["score"] = maxf(0.0, float(dribble_opt["score"]) - 0.30)
		dribble_opt["use_sprint"] = false
	dribble_opt["intent_label"] = &"DEF_CARRY_OUT"

	# Safe buildup pass with bonus to MID or wide fullbacks (LB/RB).
	var pass_opt: Dictionary = _eval_defender_pass(actor, side, ctx, opps)
	pass_opt["intent_label"] = &"DEF_BUILDUP_PASS"

	# Strong CLEAR under pressure in own third.
	var clear_opt: Dictionary = UtilityBrain.eval_clear(actor, side, ctx)
	if own_third and opp_dist < CLEAR_PRESSURE_DIST:
		var pressure: float = clampf((CLEAR_PRESSURE_DIST - opp_dist) / CLEAR_PRESSURE_DIST, 0.0, 1.0)
		clear_opt["score"] = maxf(float(clear_opt["score"]), 0.55 + pressure * 0.40) + 0.35
	clear_opt["intent_label"] = &"DEF_CLEAR"

	var options: Array[Dictionary] = [shoot_opt, pass_opt, dribble_opt, clear_opt]
	return pick_best_option(options, previous_action)


func _eval_defender_pass(
	actor: CharacterBody3D,
	side: int,
	ctx: MatchContext,
	opps: Array[CharacterBody3D]
) -> Dictionary:
	var best: Dictionary = UtilityBrain.eval_pass(actor, side, ctx)
	var mates: Array[CharacterBody3D] = ctx.get_teammates(actor, false)
	var ball_pos: Vector3 = ctx.ball_pos
	var best_score: float = -1.0

	for mate: CharacterBody3D in mates:
		var cand: Dictionary = UtilityBrain.score_pass_to_mate(ball_pos, mate, side, ctx, opps)
		if float(cand["score"]) <= 0.0:
			continue
		var score: float = float(cand["score"]) + 0.24
		var mate_slot: Dictionary = infer_teammate_slot(mate, side, ctx)
		var mate_line: StringName = mate_slot.get("line", &"") as StringName
		var mate_name: StringName = mate_slot.get("slot_name", &"") as StringName
		if mate_line == &"MID" or mate_name == &"LB" or mate_name == &"RB" or mate_name == &"LWB" or mate_name == &"RWB":
			score += 0.10
		cand["score"] = score
		if score > best_score:
			best_score = score
			best = cand

	if best_score < 0.0:
		best["score"] = 0.0
	return best


func evaluate_off_ball(
	actor: CharacterBody3D,
	ctx: MatchContext,
	coord: TeamCoordinator,
	slot_info: Dictionary
) -> Dictionary:
	var side: int = ctx.get_team_side(actor)
	var own_goal := Vector3(ctx.get_defend_goal_x(side), 0.0, 0.0)
	var defend_dir_x: float = ctx.get_defend_dir_x(side)
	var attack_dir_x: float = ctx.get_attack_dir_x(side)
	var slot_name: StringName = get_slot_name(slot_info)
	var is_cb: bool = slot_name == &"LCB" or slot_name == &"RCB" or slot_name == &"CB"
	var is_fb: bool = slot_name == &"LB" or slot_name == &"RB" or slot_name == &"LWB" or slot_name == &"RWB"
	var team_has_ball: bool = int(ctx.possession) == side
	var base_anchor: Vector3 = coord.get_anchor(actor) if is_instance_valid(coord) else actor.global_position
	var pitch_len: float = maxf(1.0, ctx.pitch_half_extents.x * 2.0)
	var half_x: float = ctx.pitch_half_extents.x
	var half_z: float = ctx.pitch_half_extents.y

	var target_pos: Vector3 = base_anchor
	var intent_label: StringName = &"DEF_LINE_HOLD"
	var press_aggression: float = 0.85
	var role: TeamCoordinator.TacticalRole = coord.get_role(actor) if is_instance_valid(coord) else TeamCoordinator.TacticalRole.ZONE_MARK

	if team_has_ball:
		if is_instance_valid(coord) and coord.is_support_outlet(actor):
			target_pos = base_anchor
			intent_label = &"DEF_BUILDUP_OUTLET"
			press_aggression = 0.70
		elif is_fb:
			# Fullbacks / wingbacks overlap wide channels in possession.
			var z_sign: float = -1.0 if (slot_name == &"LB" or slot_name == &"LWB") else 1.0
			var world_z_sign: float = z_sign * attack_dir_x
			var overlap_x: float = base_anchor.x + attack_dir_x * minf(10.5 if (slot_name == &"LWB" or slot_name == &"RWB") else 9.0, half_x * 0.24)
			var wide_z: float = world_z_sign * clampf(half_z * 0.80, 4.0, half_z - 1.5)
			target_pos = Vector3(overlap_x, 0.0, wide_z)
			intent_label = &"DEF_FB_OVERLAP"
			press_aggression = 0.70
		else:
			# CBs hold central rest defense scaled up behind team block.
			var rest_x: float = lerpf(own_goal.x, 0.0, 0.62)
			if absf(ctx.ball_pos.x - own_goal.x) > half_x:
				rest_x = lerpf(own_goal.x, base_anchor.x, 0.55)
			target_pos = Vector3(rest_x, 0.0, clampf(base_anchor.z, -half_z * 0.42, half_z * 0.42))
			intent_label = &"DEF_LINE_HOLD"
			press_aggression = 0.65
	elif role == TeamCoordinator.TacticalRole.COVER and is_instance_valid(coord):
		target_pos = base_anchor
		intent_label = &"DEF_COVER"
		press_aggression = 0.95
	else:
		# Use shared coordinator defensive line so the entire back-4 shifts together as one unit.
		var ball_dist_own: float = absf(ctx.ball_pos.x - own_goal.x)
		var line_dist: float = clampf(ball_dist_own - minf(12.0, pitch_len * 0.20), minf(6.0, half_x * 0.22), half_x * 0.85)
		var line_x: float = own_goal.x + attack_dir_x * line_dist
		if is_instance_valid(coord) and absf(coord.get_shared_def_line_x()) > 0.001:
			line_x = coord.get_shared_def_line_x()
			line_dist = absf(line_x - own_goal.x)

		var deepest_opp_x: float = get_deepest_opposing_attacker_x(side, ctx)
		var opp_dist_own: float = absf(deepest_opp_x - own_goal.x)
		if opp_dist_own < half_x + 4.0:
			var goal_side_opp_dist: float = maxf(3.0, opp_dist_own - GOAL_SIDE_OFFSET)
			if goal_side_opp_dist < line_dist:
				line_x = own_goal.x + attack_dir_x * goal_side_opp_dist

		var mark_target: CharacterBody3D = coord.get_mark_target(actor) if is_instance_valid(coord) else null
		if is_instance_valid(mark_target) and flat_dist(mark_target.global_position, base_anchor) <= 7.5:
			var to_own_goal := Vector3(own_goal.x - mark_target.global_position.x, 0.0, own_goal.z - mark_target.global_position.z)
			var gs_dir: Vector3 = to_own_goal.normalized() if to_own_goal.length_squared() > 0.001 else Vector3(defend_dir_x, 0.0, 0.0)
			var gs_pt: Vector3 = mark_target.global_position + gs_dir * GOAL_SIDE_OFFSET
			if is_cb:
				# Maintain flat CB line within +/- CB_LINE_TOLERANCE while staying goal-side.
				var clamped_x: float = clampf(gs_pt.x, line_x - CB_LINE_TOLERANCE, line_x + CB_LINE_TOLERANCE)
				var gs_dist: float = absf(gs_pt.x - own_goal.x)
				var clamped_dist: float = absf(clamped_x - own_goal.x)
				gs_pt.x = clamped_x if clamped_dist <= gs_dist else gs_pt.x
				target_pos = gs_pt
			else:
				target_pos = base_anchor.lerp(gs_pt, 0.55)
		else:
			var hold_x: float = line_x if is_cb else (line_x + attack_dir_x * 1.0)
			target_pos = Vector3(hold_x, 0.0, base_anchor.z)

		intent_label = &"DEF_LINE_HOLD"
		press_aggression = 1.0 if is_own_third(ctx.ball_pos, side, ctx) else 0.85

	target_pos = clamp_pitch(target_pos, ctx, 1.2)
	var dist: float = flat_dist(actor.global_position, target_pos)
	var desired_band: StringName = band_for_dist(dist, 6.0, 1.8)
	if not team_has_ball and is_own_third(ctx.ball_pos, side, ctx) and dist > 1.0:
		desired_band = &"sprint"

	return {
		"target_pos": target_pos,
		"desired_band": desired_band,
		"face_target": ctx.ball_pos,
		"press_aggression": press_aggression,
		"intent_label": intent_label,
	}
