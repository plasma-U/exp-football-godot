extends PositionBrain
class_name ForwardBrain

const SHOOT_BONUS_DIST: float = 24.0
const LAYOFF_PRESSURE_DIST: float = 5.0
const RUN_BEHIND_OFFSET: float = 4.2
const LINK_DROP_OFFSET: float = 4.8


func get_brain_name() -> StringName:
	return &"FWD"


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
	var att_goal_x: float = ctx.get_attack_goal_x(side)
	var dist_to_goal: float = flat_dist(ball_pos, Vector3(att_goal_x, 0.0, 0.0))
	var in_att_third: bool = is_attacking_third(ball_pos, side, ctx)
	var opp_dist: float = nearest_opp_dist(ball_pos, opps)

	var shoot_opt: Dictionary = UtilityBrain.eval_shoot(actor, side, ctx)
	var shoot_bonus_dist: float = minf(SHOOT_BONUS_DIST, ctx.pitch_half_extents.x * 0.65)
	if in_att_third and dist_to_goal <= shoot_bonus_dist and float(shoot_opt["score"]) > 0.0:
		shoot_opt["score"] = float(shoot_opt["score"]) + 0.22
	shoot_opt["intent_label"] = &"FWD_CHIP_LOB" if bool(shoot_opt.get("is_lob", false)) else &"FWD_FINISH"

	var dribble_opt: Dictionary = UtilityBrain.eval_dribble(actor, side, ctx)
	if in_att_third:
		dribble_opt["score"] = float(dribble_opt["score"]) + 0.12
	dribble_opt["intent_label"] = &"FWD_TAKE_ON"

	var pass_opt: Dictionary = _eval_forward_pass(actor, side, ctx, opps, in_att_third, opp_dist)
	pass_opt["intent_label"] = &"FWD_LAYOFF"

	var clear_opt: Dictionary = UtilityBrain.eval_clear(actor, side, ctx)
	clear_opt["intent_label"] = &"FWD_LAYOFF"

	var options: Array[Dictionary] = [shoot_opt, pass_opt, dribble_opt, clear_opt]
	return pick_best_option(options, previous_action)


func _eval_forward_pass(
	actor: CharacterBody3D,
	side: int,
	ctx: MatchContext,
	opps: Array[CharacterBody3D],
	in_att_third: bool,
	opp_dist: float
) -> Dictionary:
	var best: Dictionary = UtilityBrain.eval_pass(actor, side, ctx)
	var mates: Array[CharacterBody3D] = ctx.get_teammates(actor, false)
	var ball_pos: Vector3 = ctx.ball_pos
	var best_score: float = -1.0

	for mate: CharacterBody3D in mates:
		var cand: Dictionary = UtilityBrain.score_pass_to_mate(ball_pos, mate, side, ctx, opps)
		if float(cand["score"]) <= 0.0:
			continue
		var score: float = float(cand["score"])
		var mate_slot: Dictionary = infer_teammate_slot(mate, side, ctx)
		var mate_line: StringName = mate_slot.get("line", &"") as StringName
		if in_att_third and opp_dist < LAYOFF_PRESSURE_DIST and mate_line == &"FWD":
			score += 0.18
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
	var slot_name: StringName = get_slot_name(slot_info)
	var attack_dir_x: float = ctx.get_attack_dir_x(side)
	var att_goal_x: float = ctx.get_attack_goal_x(side)
	var half_x: float = ctx.pitch_half_extents.x
	var team_has_ball: bool = int(ctx.possession) == side
	var base_anchor: Vector3 = coord.get_anchor(actor) if is_instance_valid(coord) else actor.global_position
	var opp_line_x: float = get_opposing_defensive_line_x(side, ctx)

	var target_pos: Vector3 = base_anchor
	var intent_label: StringName = &"FWD_RUN_BEHIND"
	var press_aggression: float = 0.90
	var face_target: Vector3 = ctx.ball_pos
	var desired_band: StringName = &"jog"

	if team_has_ball:
		var ball_z_sign: float = 1.0 if ctx.ball_pos.z >= 0.0 else -1.0
		var waiting_for_pass: bool = ctx.is_pass_in_flight() and ctx.pass_receiver == actor
		var is_coord_special: bool = is_instance_valid(coord) and (
			coord.is_box_pattern_actor(actor)
			or coord.triggered_runner == actor
			or coord.third_man_runner == actor
			or coord.triggered_support_actor == actor
		)
		var is_counter: bool = is_instance_valid(coord) and coord.get_team_phase() == TeamCoordinator.TeamPhase.COUNTER_ATTACK
		if ctx.is_actor_offside(actor, side) and not waiting_for_pass:
			# Pull back onside immediately so AI does not camp offside.
			target_pos = Vector3(opp_line_x - attack_dir_x * 1.1, 0.0, base_anchor.z)
			intent_label = &"FWD_LINK_DROP"
			face_target = ctx.ball_pos
		elif is_coord_special:
			target_pos = base_anchor
			if is_instance_valid(coord) and coord.triggered_support_actor == actor:
				intent_label = &"FWD_LINK_DROP"
				face_target = ctx.ball_pos
			else:
				intent_label = &"FWD_RUN_BEHIND"
				face_target = Vector3(att_goal_x, 0.0, 0.0)
		elif is_counter and slot_name != &"LST":
			target_pos = Vector3(opp_line_x + attack_dir_x * RUN_BEHIND_OFFSET, 0.0, base_anchor.z - ball_z_sign * 2.0)
			intent_label = &"FWD_STRETCH_LINE"
			face_target = Vector3(att_goal_x, 0.0, 0.0)
		elif slot_name == &"LST":
			# Stagger partner 1: check short on left lane to link play without crowding RST.
			var drop_x: float = opp_line_x - attack_dir_x * LINK_DROP_OFFSET
			var link_z: float = minf(lerpf(base_anchor.z, ctx.ball_pos.z, 0.15), -7.0) if attack_dir_x > 0.0 else maxf(lerpf(base_anchor.z, ctx.ball_pos.z, 0.15), 7.0)
			target_pos = Vector3(drop_x, 0.0, link_z)
			intent_label = &"FWD_LINK_DROP"
			face_target = ctx.ball_pos
		elif slot_name == &"RST":
			# Stagger partner 2: stretch opposing defensive line wide on right lane.
			var stretch_x: float = opp_line_x + attack_dir_x * RUN_BEHIND_OFFSET
			var stretch_z: float = maxf(base_anchor.z - ball_z_sign * 1.5, 7.0) if attack_dir_x > 0.0 else minf(base_anchor.z - ball_z_sign * 1.5, -7.0)
			target_pos = Vector3(stretch_x, 0.0, stretch_z)
			intent_label = &"FWD_STRETCH_LINE"
			face_target = Vector3(att_goal_x, 0.0, 0.0)
		else:
			# Solo ST or winger: penetrating diagonal run in behind opposing defensive line.
			var run_x: float = opp_line_x + attack_dir_x * RUN_BEHIND_OFFSET
			var diag_sign: float = -ball_z_sign
			if slot_name == &"LW":
				diag_sign = attack_dir_x
			elif slot_name == &"RW":
				diag_sign = -attack_dir_x
			target_pos = Vector3(run_x, 0.0, base_anchor.z + diag_sign * 2.5)
			intent_label = &"FWD_RUN_BEHIND"
			face_target = Vector3(att_goal_x, 0.0, 0.0)

		target_pos = clamp_pitch(target_pos, ctx, 1.5)
		var dist: float = flat_dist(actor.global_position, target_pos)
		desired_band = &"sprint" if ((intent_label != &"FWD_LINK_DROP" or is_counter) and dist > 1.8) else band_for_dist(dist, 6.5, 2.0)
	else:
		# Defending: only the single assigned PRESSER chases the ball high; other forwards hold wide outlets.
		var is_presser: bool = is_instance_valid(coord) and coord.get_role(actor) == TeamCoordinator.TacticalRole.PRESSER
		var ball_in_att_half: bool = (ctx.ball_pos.x * attack_dir_x) >= 0.0
		if is_presser and ball_in_att_half:
			var press_offset := Vector3(attack_dir_x * 1.2, 0.0, -signf(ctx.ball_pos.z) * 1.5)
			target_pos = ctx.ball_pos + press_offset
			press_aggression = 1.25
			intent_label = &"FWD_HIGH_PRESS"
		else:
			# Hold spaced counter-attack outlet in natural flank lane >= 12m from the ball.
			var outlet_min_x: float = -half_x * 0.25 if attack_dir_x > 0.0 else -half_x * 0.85
			var outlet_max_x: float = half_x * 0.85 if attack_dir_x > 0.0 else half_x * 0.25
			var outlet_x: float = clampf(base_anchor.x, outlet_min_x, outlet_max_x)
			if absf(outlet_x - ctx.get_defend_goal_x(side)) < half_x * 0.72:
				outlet_x = ctx.get_defend_goal_x(side) + attack_dir_x * (half_x * 0.72)
			var lane_z: float = base_anchor.z
			if slot_name == &"LST":
				lane_z = minf(lane_z, -8.5) if attack_dir_x > 0.0 else maxf(lane_z, 8.5)
			elif slot_name == &"RST":
				lane_z = maxf(lane_z, 8.5) if attack_dir_x > 0.0 else minf(lane_z, -8.5)
			var outlet_z: float = clampf(lane_z, -20.0, 20.0)
			target_pos = Vector3(outlet_x, 0.0, outlet_z)
			var from_b := Vector3(target_pos.x - ctx.ball_pos.x, 0.0, target_pos.z - ctx.ball_pos.z)
			if from_b.length() < 12.0:
				var fb_dir: Vector3 = from_b.normalized() if from_b.length_squared() > 0.001 else Vector3(attack_dir_x, 0.0, 1.0 if lane_z >= 0.0 else -1.0).normalized()
				target_pos = ctx.ball_pos + fb_dir * 12.5
			press_aggression = 0.85
			intent_label = &"FWD_STRETCH_LINE"

		target_pos = clamp_pitch(target_pos, ctx, 1.5)
		var dist_def: float = flat_dist(actor.global_position, target_pos)
		desired_band = &"sprint" if (is_presser and ball_in_att_half and dist_def > 2.2) else band_for_dist(dist_def, 7.0, 2.0)
		face_target = ctx.ball_pos

	return {
		"target_pos": target_pos,
		"desired_band": desired_band,
		"face_target": face_target,
		"press_aggression": press_aggression,
		"intent_label": intent_label,
	}
