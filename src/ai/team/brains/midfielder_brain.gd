extends PositionBrain
class_name MidfielderBrain

const SAMPLE_OFFSET: float = 4.5
const EDGE_SHOT_MAX_DIST: float = 22.0
const OPEN_SPACE_DRIVE_DIST: float = 4.5


func get_brain_name() -> StringName:
	return &"MID"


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

	var shoot_opt: Dictionary = UtilityBrain.eval_shoot(actor, side, ctx)
	if dist_to_goal <= EDGE_SHOT_MAX_DIST:
		shoot_opt["score"] = float(shoot_opt["score"]) + 0.06
	else:
		shoot_opt["score"] = float(shoot_opt["score"]) * 0.60
	shoot_opt["intent_label"] = &"MID_EDGE_SHOT"

	var pass_opt: Dictionary = _eval_midfielder_pass(actor, side, ctx, opps)

	var dribble_opt: Dictionary = UtilityBrain.eval_dribble(actor, side, ctx)
	var drib_dir: Vector3 = dribble_opt.get("dribble_dir", Vector3(ctx.get_attack_dir_x(side), 0.0, 0.0)) as Vector3
	var ahead_clear: float = _space_ahead_dist(ball_pos, drib_dir, opps)
	if ahead_clear > OPEN_SPACE_DRIVE_DIST:
		dribble_opt["score"] = float(dribble_opt["score"]) + 0.14
		if ahead_clear > 5.2:
			dribble_opt["use_sprint"] = true
	dribble_opt["intent_label"] = &"MID_DRIVE_SPACE"

	var clear_opt: Dictionary = UtilityBrain.eval_clear(actor, side, ctx)
	clear_opt["intent_label"] = &"MID_SWITCH_PLAY"

	var options: Array[Dictionary] = [shoot_opt, pass_opt, dribble_opt, clear_opt]
	return pick_best_option(options, previous_action)


func _eval_midfielder_pass(
	actor: CharacterBody3D,
	side: int,
	ctx: MatchContext,
	opps: Array[CharacterBody3D]
) -> Dictionary:
	var best: Dictionary = UtilityBrain.eval_pass(actor, side, ctx)
	var mates: Array[CharacterBody3D] = ctx.get_teammates(actor, false)
	var ball_pos: Vector3 = ctx.ball_pos
	var attack_dir_x: float = ctx.get_attack_dir_x(side)
	var switch_min_z: float = maxf(6.0, ctx.pitch_half_extents.y * 0.45)
	var best_score: float = -1.0
	var best_intent: StringName = &"MID_THROUGH_PASS"

	for mate: CharacterBody3D in mates:
		var cand: Dictionary = UtilityBrain.score_pass_to_mate(ball_pos, mate, side, ctx, opps)
		if float(cand["score"]) <= 0.0:
			continue
		var score: float = float(cand["score"]) + 0.20
		var target_pos: Vector3 = cand["target_pos"] as Vector3
		var mate_slot: Dictionary = infer_teammate_slot(mate, side, ctx)
		var mate_line: StringName = mate_slot.get("line", &"") as StringName
		var mate_name: StringName = mate_slot.get("slot_name", &"") as StringName
		var prog_x: float = (target_pos.x - ball_pos.x) * attack_dir_x
		var z_shift: float = absf(target_pos.z - ball_pos.z)
		var is_wide_switch: bool = (mate_name == &"LM" or mate_name == &"RM" or mate_name == &"LAM" or mate_name == &"RAM" or mate_name == &"LWB" or mate_name == &"RWB") and z_shift >= switch_min_z
		var is_progressive_fwd: bool = mate_line == &"FWD" and prog_x > 1.5

		var intent: StringName = &"MID_THROUGH_PASS"
		if is_progressive_fwd:
			score += 0.16
			intent = &"MID_THROUGH_PASS"
		elif is_wide_switch:
			score += 0.16
			intent = &"MID_SWITCH_PLAY"

		cand["score"] = score
		if score > best_score:
			best_score = score
			best = cand
			best_intent = intent

	if best_score < 0.0:
		best["score"] = 0.0
	best["intent_label"] = best_intent
	return best


func _space_ahead_dist(origin: Vector3, dir: Vector3, opps: Array[CharacterBody3D]) -> float:
	var n_dir: Vector3 = dir.normalized() if dir.length_squared() > 0.0001 else Vector3.LEFT
	var min_ahead: float = 10.0
	for opp: CharacterBody3D in opps:
		if not is_instance_valid(opp):
			continue
		var rel := Vector3(opp.global_position.x - origin.x, 0.0, opp.global_position.z - origin.z)
		var proj: float = rel.dot(n_dir)
		if proj > 0.0:
			var perp: float = (rel - n_dir * proj).length()
			if perp < 2.6:
				min_ahead = minf(min_ahead, proj)
	return min_ahead


func evaluate_off_ball(
	actor: CharacterBody3D,
	ctx: MatchContext,
	coord: TeamCoordinator,
	slot_info: Dictionary
) -> Dictionary:
	var side: int = ctx.get_team_side(actor)
	var attack_dir_x: float = ctx.get_attack_dir_x(side)
	var slot_name: StringName = get_slot_name(slot_info)
	var is_wide: bool = slot_name == &"LM" or slot_name == &"RM" or slot_name == &"LAM" or slot_name == &"RAM" or slot_name == &"LWB" or slot_name == &"RWB"
	var is_cam: bool = slot_name == &"CAM"
	var is_dm: bool = slot_name == &"CDM" or slot_name == &"LDM" or slot_name == &"RDM"
	var team_has_ball: bool = int(ctx.possession) == side
	var base_anchor: Vector3 = coord.get_anchor(actor) if is_instance_valid(coord) else actor.global_position
	var opps: Array[CharacterBody3D] = ctx.get_opponents(actor, false)
	var carrier_pos: Vector3 = ctx.carrier.global_position if is_instance_valid(ctx.carrier) else ctx.ball_pos

	var target_pos: Vector3 = base_anchor
	var intent_label: StringName = &"MID_OPEN_TRIANGLE"
	var press_aggression: float = 0.85
	var role: TeamCoordinator.TacticalRole = coord.get_role(actor) if is_instance_valid(coord) else TeamCoordinator.TacticalRole.ZONE_MARK
	var force_sprint: bool = false

	if team_has_ball:
		if is_instance_valid(coord) and (coord.is_box_pattern_actor(actor) or coord.triggered_runner == actor or coord.third_man_runner == actor):
			target_pos = base_anchor
			intent_label = &"MID_THIRD_MAN_RUN"
			force_sprint = true
		elif is_instance_valid(coord) and (coord.is_support_outlet(actor) or role == TeamCoordinator.TacticalRole.SUPPORT_SHORT):
			target_pos = _pick_open_triangle_point(base_anchor, carrier_pos, opps, ctx)
			intent_label = &"MID_OPEN_TRIANGLE"
		elif is_wide:
			var half_z: float = ctx.pitch_half_extents.y
			var z_sign: float = -1.0 if (slot_name == &"LM" or slot_name == &"LAM" or slot_name == &"LWB") else 1.0
			var world_z_sign: float = z_sign * attack_dir_x
			var touchline_z: float = world_z_sign * clampf(half_z * 0.84, 4.0, half_z - 1.5)
			target_pos = Vector3(base_anchor.x, 0.0, touchline_z)
			intent_label = &"MID_WIDTH_STRETCH"
		elif is_cam:
			var pocket_base := Vector3(base_anchor.x + attack_dir_x * 2.5, 0.0, base_anchor.z)
			target_pos = _pick_open_triangle_point(pocket_base, carrier_pos, opps, ctx)
			intent_label = &"MID_OPEN_TRIANGLE"
		else:
			target_pos = _pick_open_triangle_point(base_anchor, carrier_pos, opps, ctx)
			intent_label = &"MID_OPEN_TRIANGLE"
		press_aggression = 0.85
	elif role == TeamCoordinator.TacticalRole.COVER and is_instance_valid(coord):
		target_pos = base_anchor
		intent_label = &"MID_COVER"
		press_aggression = 1.0
	else:
		# Defense: wide mids keep touchline corridor; central mids gently screen passing lanes from distance.
		if is_wide:
			var half_z_d: float = ctx.pitch_half_extents.y
			var side_sign_w: float = -1.0 if (slot_name == &"LM" or slot_name == &"LAM" or slot_name == &"LWB") else 1.0
			var world_w_sign: float = side_sign_w * attack_dir_x
			var tucked_z: float = base_anchor.z
			var ball_opposite: bool = (ctx.ball_pos.z * world_w_sign) < -8.0
			if not ball_opposite:
				tucked_z = world_w_sign * maxf(absf(base_anchor.z), minf(16.0, half_z_d * 0.48))
			else:
				tucked_z = world_w_sign * maxf(absf(base_anchor.z) * 0.78, minf(10.0, half_z_d * 0.30))
			target_pos = Vector3(base_anchor.x, 0.0, tucked_z)
			intent_label = &"MID_WIDTH_HOLD_DEF"
			press_aggression = 0.85
		else:
			var shadow_opp: CharacterBody3D = null
			var best_d: float = 12.0
			var carrier_ref: Node3D = ctx.carrier
			for opp: CharacterBody3D in opps:
				if not is_instance_valid(opp) or opp == carrier_ref:
					continue
				var d: float = flat_dist(base_anchor, opp.global_position)
				if d < best_d:
					best_d = d
					shadow_opp = opp
			if is_instance_valid(shadow_opp):
				var lane_pt: Vector3 = carrier_pos.lerp(shadow_opp.global_position, 0.55)
				target_pos = base_anchor.lerp(lane_pt, 0.28)
			else:
				target_pos = base_anchor
			var to_b_mid := Vector3(target_pos.x - ctx.ball_pos.x, 0.0, target_pos.z - ctx.ball_pos.z)
			if to_b_mid.length() < 9.5:
				var m_dir: Vector3 = to_b_mid.normalized() if to_b_mid.length_squared() > 0.001 else Vector3(-attack_dir_x, 0.0, 1.0 if base_anchor.z >= ctx.ball_pos.z else -1.0).normalized()
				target_pos = ctx.ball_pos + m_dir * 9.8
			intent_label = &"MID_SHADOW_LANE"
			press_aggression = 0.90 if is_dm else 0.85

	target_pos = clamp_pitch(target_pos, ctx, 1.2)
	var dist: float = flat_dist(actor.global_position, target_pos)
	return {
		"target_pos": target_pos,
		"desired_band": &"sprint" if (force_sprint and dist > 1.5) else band_for_dist(dist, 7.0, 2.0),
		"face_target": ctx.ball_pos,
		"press_aggression": press_aggression,
		"intent_label": intent_label,
	}


func _pick_open_triangle_point(
	base_anchor: Vector3,
	carrier_pos: Vector3,
	opps: Array[CharacterBody3D],
	ctx: MatchContext
) -> Vector3:
	var offsets: Array[Vector3] = [
		Vector3.ZERO,
		Vector3(SAMPLE_OFFSET, 0.0, 0.0),
		Vector3(-SAMPLE_OFFSET, 0.0, 0.0),
		Vector3(0.0, 0.0, SAMPLE_OFFSET),
		Vector3(0.0, 0.0, -SAMPLE_OFFSET),
	]
	var best_pt: Vector3 = clamp_pitch(base_anchor, ctx, 1.2)
	var best_score: float = -INF

	for off: Vector3 in offsets:
		var cand: Vector3 = clamp_pitch(base_anchor + off, ctx, 1.2)
		var min_lane_d: float = 6.0
		for opp: CharacterBody3D in opps:
			if not is_instance_valid(opp):
				continue
			min_lane_d = minf(min_lane_d, point_to_segment_dist(opp.global_position, carrier_pos, cand))
		var sep: float = minf(nearest_opp_dist(cand, opps), 8.0)
		var score: float = clampf(min_lane_d / 6.0, 0.0, 1.0) * 0.55 + (sep / 8.0) * 0.45
		if score > best_score:
			best_score = score
			best_pt = cand

	return best_pt
