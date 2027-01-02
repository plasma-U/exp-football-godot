extends Node
class_name TeamCoordinator

enum TacticalRole {
	BALL_CARRIER,
	CONTEST_LOOSE,
	SUPPORT_SHORT,
	RUN_IN_BEHIND,
	WIDTH_HOLD,
	REST_DEFENSE,
	PRESSER,
	COVER,
	ZONE_MARK,
	SUPPORT_GK_BUILDUP,
}

enum TeamMentality {
	DEFENSIVE = -1,
	BALANCED = 0,
	ATTACKING = 1,
}

enum TeamPhase {
	BUILDUP,
	COUNTER_ATTACK,
	COUNTER_PRESS,
	COMPACT_BLOCK,
}

@export var team_side: int = 1
@export var formation: FormationData.FormationType = FormationData.FormationType.ELEVEN_442
@export var auto_select_formation: bool = true
@export var mentality: TeamMentality = TeamMentality.BALANCED

var _ctx: MatchContext = null
var _roles: Dictionary = {}
var _anchors: Dictionary = {}
var _slot_indices: Dictionary = {}
var _mark_targets: Dictionary = {}
var _box_pattern_ids: Dictionary = {}
var _support_outlet_ids: Dictionary = {}
var team_phase: TeamPhase = TeamPhase.COMPACT_BLOCK
var _phase_timer: float = 0.0
var _poss_hysteresis_timer: float = 0.0
var _last_stable_has_ball: bool = false
var _phase_initialized: bool = false
var shared_def_line_x: float = 0.0
var third_man_runner: CharacterBody3D = null
var third_man_timer: float = 0.0
var forced_presser: CharacterBody3D = null
var triggered_runner: CharacterBody3D = null
var triggered_run_timer: float = 0.0
var triggered_support_actor: CharacterBody3D = null
var triggered_support_timer: float = 0.0


func _physics_process(delta: float) -> void:
	if triggered_run_timer > 0.0:
		triggered_run_timer = maxf(0.0, triggered_run_timer - delta)
		if triggered_run_timer <= 0.0:
			triggered_runner = null
	if triggered_support_timer > 0.0:
		triggered_support_timer = maxf(0.0, triggered_support_timer - delta)
		if triggered_support_timer <= 0.0:
			triggered_support_actor = null
	if third_man_timer > 0.0:
		third_man_timer = maxf(0.0, third_man_timer - delta)
		if third_man_timer <= 0.0:
			third_man_runner = null
	_update_team_phase(delta)
	update_assignments()


func _update_team_phase(delta: float) -> void:
	if not is_instance_valid(_ctx):
		return
	var explicit_own: bool = int(_ctx.possession) == team_side
	var explicit_opp: bool = int(_ctx.possession) == -team_side
	if not _phase_initialized:
		_phase_initialized = true
		_last_stable_has_ball = explicit_own
		team_phase = TeamPhase.BUILDUP if explicit_own else TeamPhase.COMPACT_BLOCK
		_phase_timer = 0.0
		_poss_hysteresis_timer = 0.0
		return

	var has_ball_now: bool = _last_stable_has_ball
	if explicit_own:
		has_ball_now = true
		_poss_hysteresis_timer = 0.0
	elif explicit_opp:
		has_ball_now = false
		_poss_hysteresis_timer = 0.0
	else:
		# Smooth loose-ball blips with 0.45s hysteresis before flipping collective phase.
		_poss_hysteresis_timer += delta
		if _poss_hysteresis_timer >= 0.45:
			_poss_hysteresis_timer = 0.0

	if has_ball_now != _last_stable_has_ball:
		_last_stable_has_ball = has_ball_now
		if has_ball_now:
			team_phase = TeamPhase.COUNTER_ATTACK
			_phase_timer = 3.5
		else:
			var att_dir_x: float = _ctx.get_attack_dir_x(team_side)
			if (_ctx.ball_pos.x * att_dir_x) >= -12.0:
				team_phase = TeamPhase.COUNTER_PRESS
				_phase_timer = 2.5
			else:
				team_phase = TeamPhase.COMPACT_BLOCK
				_phase_timer = 0.0
		return

	if _phase_timer > 0.0:
		_phase_timer = maxf(0.0, _phase_timer - delta)
		if _phase_timer <= 0.0:
			if _last_stable_has_ball:
				team_phase = TeamPhase.BUILDUP
			else:
				team_phase = TeamPhase.COMPACT_BLOCK


func get_team_phase() -> TeamPhase:
	return team_phase


func get_team_phase_name() -> StringName:
	match team_phase:
		TeamPhase.BUILDUP:
			return &"BUILDUP"
		TeamPhase.COUNTER_ATTACK:
			return &"COUNTER_ATTACK"
		TeamPhase.COUNTER_PRESS:
			return &"COUNTER_PRESS"
		_:
			return &"COMPACT_BLOCK"


func get_shared_def_line_x() -> float:
	return shared_def_line_x


func is_box_pattern_actor(actor: CharacterBody3D) -> bool:
	if actor == null or not is_instance_valid(actor):
		return false
	return _box_pattern_ids.has(actor.get_instance_id())


func is_support_outlet(actor: CharacterBody3D) -> bool:
	if actor == null or not is_instance_valid(actor):
		return false
	return _support_outlet_ids.has(actor.get_instance_id())


func notify_team_pass(passer: CharacterBody3D, receiver: CharacterBody3D) -> void:
	if not is_instance_valid(_ctx) or not is_instance_valid(receiver):
		return
	var roster: Array[CharacterBody3D] = _ctx.get_team_outfield(team_side)
	var att_dir_x: float = _ctx.get_attack_dir_x(team_side)
	var best_third: CharacterBody3D = null
	var best_score: float = -INF
	for p: CharacterBody3D in roster:
		if not is_instance_valid(p) or p == passer or p == receiver:
			continue
		if _ctx.is_actor_offside(p, team_side):
			continue
		var dist_to_recv: float = _flat_dist(p.global_position, receiver.global_position)
		if dist_to_recv < 6.0 or dist_to_recv > 30.0:
			continue
		var line_nm: StringName = get_brain_line(p)
		var line_bonus: float = 2.5 if line_nm == &"FWD" else (1.5 if line_nm == &"MID" else -1.5)
		var prog: float = (p.global_position.x - receiver.global_position.x) * att_dir_x * 0.14
		var score: float = line_bonus + prog - absf(dist_to_recv - 14.0) * 0.08
		if score > best_score:
			best_score = score
			best_third = p
	if best_third != null:
		third_man_runner = best_third
		third_man_timer = 2.4


func trigger_run(actor: CharacterBody3D, duration: float = 2.8) -> void:
	if not is_instance_valid(actor):
		return
	triggered_runner = actor
	triggered_run_timer = maxf(0.5, duration)


func trigger_come_short(actor: CharacterBody3D, duration: float = 2.6) -> void:
	if not is_instance_valid(actor):
		return
	triggered_support_actor = actor
	triggered_support_timer = maxf(0.5, duration)


func set_match_context(ctx: MatchContext) -> void:
	_ctx = ctx


func set_mentality(m: TeamMentality) -> void:
	mentality = m


func get_mentality_label() -> String:
	match mentality:
		TeamMentality.DEFENSIVE:
			return "DEF"
		TeamMentality.ATTACKING:
			return "ATT"
		_:
			return "BAL"


func get_effective_formation() -> FormationData.FormationType:
	if auto_select_formation and is_instance_valid(_ctx):
		var count: int = _ctx.get_team_outfield(team_side).size()
		if count >= 7:
			if formation == FormationData.FormationType.ELEVEN_442 \
				or formation == FormationData.FormationType.ELEVEN_433 \
				or formation == FormationData.FormationType.ELEVEN_4231 \
				or formation == FormationData.FormationType.ELEVEN_352:
				return formation
			return FormationData.FormationType.ELEVEN_442
		return FormationData.get_default_formation_for_count(count)
	return formation


func get_role(actor: CharacterBody3D) -> TacticalRole:
	if actor == null or not is_instance_valid(actor):
		return TacticalRole.ZONE_MARK
	return int(_roles.get(actor.get_instance_id(), TacticalRole.ZONE_MARK)) as TacticalRole


func get_role_name(actor: CharacterBody3D) -> StringName:
	match get_role(actor):
		TacticalRole.BALL_CARRIER:
			return &"BALL_CARRIER"
		TacticalRole.CONTEST_LOOSE:
			return &"CONTEST_LOOSE"
		TacticalRole.SUPPORT_SHORT:
			return &"SUPPORT_SHORT"
		TacticalRole.RUN_IN_BEHIND:
			return &"RUN_IN_BEHIND"
		TacticalRole.WIDTH_HOLD:
			return &"WIDTH_HOLD"
		TacticalRole.REST_DEFENSE:
			return &"REST_DEFENSE"
		TacticalRole.PRESSER:
			return &"PRESSER"
		TacticalRole.COVER:
			return &"COVER"
		TacticalRole.ZONE_MARK:
			return &"ZONE_MARK"
		TacticalRole.SUPPORT_GK_BUILDUP:
			return &"SUPPORT_GK_BUILDUP"
	return &"ZONE_MARK"


func get_anchor(actor: CharacterBody3D) -> Vector3:
	if actor == null or not is_instance_valid(actor):
		return Vector3.ZERO
	var id: int = actor.get_instance_id()
	if _anchors.has(id):
		return _anchors[id]
	return actor.global_position


func get_slot_index(actor: CharacterBody3D) -> int:
	if actor == null or not is_instance_valid(actor):
		return 0
	return int(_slot_indices.get(actor.get_instance_id(), 0))


func get_slot_info(actor: CharacterBody3D) -> Dictionary:
	if actor == null or not is_instance_valid(actor):
		return {}
	var eff_form: FormationData.FormationType = get_effective_formation()
	var slots: Array[Dictionary] = FormationData.get_slots(eff_form)
	if slots.is_empty():
		return {}
	var idx: int = clampi(get_slot_index(actor), 0, slots.size() - 1)
	return slots[idx]


func get_brain_line(actor: CharacterBody3D) -> StringName:
	var info: Dictionary = get_slot_info(actor)
	if info.is_empty():
		return &"MID"
	return info.get("line", &"MID") as StringName


func get_mark_target(actor: CharacterBody3D) -> CharacterBody3D:
	if actor == null or not is_instance_valid(actor):
		return null
	var target: Variant = _mark_targets.get(actor.get_instance_id(), null)
	if is_instance_valid(target) and target is CharacterBody3D:
		return target as CharacterBody3D
	return null


func update_assignments() -> void:
	_roles.clear()
	_anchors.clear()
	_slot_indices.clear()
	_mark_targets.clear()
	_box_pattern_ids.clear()
	_support_outlet_ids.clear()

	if not is_instance_valid(_ctx):
		return

	var roster: Array[CharacterBody3D] = _ctx.get_team_outfield(team_side)
	if roster.is_empty():
		return

	var eff_form: FormationData.FormationType = get_effective_formation()
	var slots: Array[Dictionary] = FormationData.get_slots(eff_form)
	var team_has_ball: bool = int(_ctx.possession) == team_side
	var own_gk: CharacterBody3D = _ctx.get_team_gk(team_side)
	var own_gk_holding: bool = _ctx.ball_held_by_gk and is_instance_valid(own_gk) and _ctx.gk_holder == own_gk
	shared_def_line_x = _compute_shared_def_line_x()

	var eff_side: int = team_side * (_ctx.attack_flip if is_instance_valid(_ctx) else 1)
	for i: int in range(roster.size()):
		var actor: CharacterBody3D = roster[i]
		var slot_idx: int = i % maxi(1, slots.size())
		var id: int = actor.get_instance_id()
		_slot_indices[id] = slot_idx
		_anchors[id] = FormationData.get_dynamic_anchor(
			eff_side,
			slot_idx,
			eff_form,
			_ctx.ball_pos,
			team_has_ball,
			_ctx.pitch_half_extents,
			float(mentality)
		)

	if own_gk_holding:
		_assign_gk_buildup(roster, own_gk)
	elif team_has_ball:
		_assign_attacking(roster, slots)
	elif _ctx.possession == MatchContext.TeamPossession.LOOSE:
		_assign_loose_ball(roster, slots)
	else:
		_assign_defending(roster)


func _flat_dist(a: Vector3, b: Vector3) -> float:
	var dx: float = a.x - b.x
	var dz: float = a.z - b.z
	return sqrt(dx * dx + dz * dz)


func _clamp_pitch(pt: Vector3) -> Vector3:
	var mx: float = maxf(1.0, _ctx.pitch_half_extents.x - 1.2)
	var mz: float = maxf(1.0, _ctx.pitch_half_extents.y - 1.2)
	return Vector3(clampf(pt.x, -mx, mx), 0.0, clampf(pt.z, -mz, mz))


func _point_to_segment_dist(p: Vector3, a: Vector3, b: Vector3) -> float:
	var p2 := Vector2(p.x, p.z)
	var a2 := Vector2(a.x, a.z)
	var b2 := Vector2(b.x, b.z)
	var ab: Vector2 = b2 - a2
	var len_sq: float = ab.length_squared()
	if len_sq < 0.0001:
		return p2.distance_to(a2)
	var t: float = clampf((p2 - a2).dot(ab) / len_sq, 0.0, 1.0)
	return p2.distance_to(a2 + ab * t)


func _compute_shared_def_line_x() -> float:
	var own_goal_x: float = _ctx.get_defend_goal_x(team_side)
	var attack_dir_x: float = _ctx.get_attack_dir_x(team_side)
	var half_x: float = _ctx.pitch_half_extents.x
	var pitch_len: float = maxf(1.0, half_x * 2.0)
	var ball_dist_own: float = absf(_ctx.ball_pos.x - own_goal_x)
	var push_bonus: float = 2.5 if team_phase == TeamPhase.COUNTER_PRESS else 0.0
	var ment_shift: float = float(mentality) * 2.0
	var line_dist: float = clampf(
		ball_dist_own - minf(13.0, pitch_len * 0.20) + push_bonus + ment_shift,
		minf(6.0, half_x * 0.22),
		half_x * 0.85
	)
	var opps: Array[CharacterBody3D] = _ctx.get_team_outfield(-team_side)
	if not opps.is_empty():
		var deepest_dist: float = INF
		for opp: CharacterBody3D in opps:
			if is_instance_valid(opp):
				deepest_dist = minf(deepest_dist, absf(opp.global_position.x - own_goal_x))
		if deepest_dist < half_x + 4.0:
			var goal_side_dist: float = maxf(3.0, deepest_dist - 2.2)
			line_dist = minf(line_dist, goal_side_dist)
	return own_goal_x + attack_dir_x * line_dist


func _pick_open_triangle_outlet(
	carrier_pos: Vector3,
	base_dir: Vector3,
	radius: float,
	opps: Array[CharacterBody3D],
	existing_pts: Array[Vector3]
) -> Vector3:
	var angles_deg: Array[float] = [35.0, -35.0, 75.0, -75.0, 125.0, -125.0]
	var best_pt: Vector3 = _clamp_pitch(carrier_pos + base_dir * radius)
	var best_score: float = -INF
	for deg: float in angles_deg:
		var cand: Vector3 = _clamp_pitch(carrier_pos + base_dir.rotated(Vector3.UP, deg_to_rad(deg)) * radius)
		var min_lane_d: float = 6.0
		var min_opp_d: float = 8.0
		for opp: CharacterBody3D in opps:
			if not is_instance_valid(opp):
				continue
			min_lane_d = minf(min_lane_d, _point_to_segment_dist(opp.global_position, carrier_pos, cand))
			min_opp_d = minf(min_opp_d, _flat_dist(cand, opp.global_position))
		var crowd_pen: float = 0.0
		for ex: Vector3 in existing_pts:
			var ed: float = _flat_dist(cand, ex)
			if ed < 9.0:
				crowd_pen += (9.0 - ed) * 0.16
		var fwd_bias: float = 0.15 if absf(deg) <= 80.0 else 0.0
		var score: float = clampf(min_lane_d / 5.0, 0.0, 1.0) * 0.55 + clampf(min_opp_d / 7.5, 0.0, 1.0) * 0.45 + fwd_bias - crowd_pen
		if score > best_score:
			best_score = score
			best_pt = cand
	return best_pt


func _slot_line(slots: Array[Dictionary], actor: CharacterBody3D) -> StringName:
	if slots.is_empty():
		return &"MID"
	var idx: int = clampi(get_slot_index(actor), 0, slots.size() - 1)
	return slots[idx].get("line", &"MID") as StringName


func _assign_gk_buildup(roster: Array[CharacterBody3D], own_gk: CharacterBody3D) -> void:
	var sorted: Array[CharacterBody3D] = roster.duplicate()
	var gk_pos: Vector3 = own_gk.global_position
	sorted.sort_custom(func(a: CharacterBody3D, b: CharacterBody3D) -> bool:
		return _flat_dist(a.global_position, gk_pos) < _flat_dist(b.global_position, gk_pos)
	)
	var buildup_count: int = mini(2, sorted.size())
	var def_dir_x: float = _ctx.get_defend_dir_x(team_side)
	for i: int in range(sorted.size()):
		var actor: CharacterBody3D = sorted[i]
		var id: int = actor.get_instance_id()
		if i < buildup_count:
			_roles[id] = TacticalRole.SUPPORT_GK_BUILDUP
			var lane_z: float = -4.2 if i == 0 else 4.2
			if sorted.size() == 1:
				var opp_z: float = 0.0
				var opps: Array[CharacterBody3D] = _ctx.get_team_outfield(-team_side)
				if not opps.is_empty():
					opp_z = opps[0].global_position.z
				lane_z = -5.5 if opp_z >= 0.0 else 5.5
			var out_x: float = gk_pos.x - def_dir_x * 8.5
			_anchors[id] = _clamp_pitch(Vector3(out_x, 0.0, clampf(lane_z, -7.5, 7.5)))
		else:
			_roles[id] = TacticalRole.WIDTH_HOLD


func _assign_attacking(roster: Array[CharacterBody3D], slots: Array[Dictionary]) -> void:
	var carrier_actor: CharacterBody3D = _ctx.carrier if (is_instance_valid(_ctx.carrier) and roster.has(_ctx.carrier)) else null
	if carrier_actor == null:
		var best_dist: float = INF
		for p: CharacterBody3D in roster:
			var d: float = _flat_dist(p.global_position, _ctx.ball_pos)
			if d < best_dist:
				best_dist = d
				carrier_actor = p

	var assigned: Dictionary = {}
	if carrier_actor != null:
		var cid: int = carrier_actor.get_instance_id()
		_roles[cid] = TacticalRole.BALL_CARRIER
		_anchors[cid] = Vector3(_ctx.ball_pos.x, 0.0, _ctx.ball_pos.z)
		assigned[cid] = true

	var attack_dir_x: float = _ctx.get_attack_dir_x(team_side)
	var att_goal_x: float = _ctx.get_attack_goal_x(team_side)
	var ball_pos: Vector3 = _ctx.ball_pos

	# Dedicated pass receiver lock-on while a team pass is in flight.
	if _ctx.is_pass_in_flight() and _ctx.pass_team == team_side and is_instance_valid(_ctx.pass_receiver) and roster.has(_ctx.pass_receiver):
		var rec_id: int = _ctx.pass_receiver.get_instance_id()
		_roles[rec_id] = TacticalRole.CONTEST_LOOSE
		_anchors[rec_id] = _ctx.get_intercept_point(_ctx.pass_receiver)
		assigned[rec_id] = true

	# Manual trigger-run override (E key while attacking).
	if is_instance_valid(triggered_runner) and roster.has(triggered_runner) and not assigned.has(triggered_runner.get_instance_id()):
		var tr_id: int = triggered_runner.get_instance_id()
		_roles[tr_id] = TacticalRole.RUN_IN_BEHIND
		assigned[tr_id] = true
		var base_tr: Vector3 = _anchors[tr_id]
		var tr_x: float = base_tr.x + attack_dir_x * 9.0
		_anchors[tr_id] = _clamp_pitch(Vector3(tr_x, 0.0, base_tr.z))

	# Manual Come-Short override (Ctrl+E while attacking).
	if is_instance_valid(triggered_support_actor) and roster.has(triggered_support_actor) and not assigned.has(triggered_support_actor.get_instance_id()):
		var ts_id: int = triggered_support_actor.get_instance_id()
		_roles[ts_id] = TacticalRole.SUPPORT_SHORT
		_support_outlet_ids[ts_id] = true
		assigned[ts_id] = true
		var to_mate := Vector3(triggered_support_actor.global_position.x - ball_pos.x, 0.0, triggered_support_actor.global_position.z - ball_pos.z)
		var m_dir: Vector3 = to_mate.normalized() if to_mate.length_squared() > 0.05 else Vector3(attack_dir_x, 0.0, 1.0 if ball_pos.z < 0.0 else -1.0).normalized()
		_anchors[ts_id] = _clamp_pitch(ball_pos + m_dir * 7.5)

	var opps_att: Array[CharacterBody3D] = _ctx.get_team_outfield(-team_side)
	var carrier_pos_att: Vector3 = carrier_actor.global_position if is_instance_valid(carrier_actor) else ball_pos
	var att_base_dir := Vector3(attack_dir_x, 0.0, 0.0)
	var offside_line_x: float = _ctx.get_offside_line_x(team_side)
	var chosen_outlets: Array[Vector3] = []

	# Third-man runner (automatically launched on team pass).
	if is_instance_valid(third_man_runner) and roster.has(third_man_runner) and not assigned.has(third_man_runner.get_instance_id()):
		var tm_id: int = third_man_runner.get_instance_id()
		_roles[tm_id] = TacticalRole.RUN_IN_BEHIND
		assigned[tm_id] = true
		var base_tm: Vector3 = _anchors[tm_id]
		var target_tm_x: float = base_tm.x + attack_dir_x * 9.5
		if (target_tm_x - offside_line_x) * attack_dir_x > -0.8:
			target_tm_x = offside_line_x - attack_dir_x * 0.8
		var tm_pt := _clamp_pitch(Vector3(target_tm_x, 0.0, base_tm.z))
		_anchors[tm_id] = tm_pt
		chosen_outlets.append(tm_pt)

	# Primary short support triangle outlet (unblocked lane scan at 12.5m).
	var support_actor: CharacterBody3D = null
	var best_support_score: float = -INF
	for p: CharacterBody3D in roster:
		var pid: int = p.get_instance_id()
		if assigned.has(pid):
			continue
		var dist: float = _flat_dist(p.global_position, carrier_pos_att)
		if dist < 3.5 or dist > 26.0:
			continue
		var dist_score: float = -absf(dist - 12.5)
		var fwd_bonus: float = (p.global_position.x - carrier_pos_att.x) * attack_dir_x * 0.22
		var score: float = dist_score + fwd_bonus
		if score > best_support_score:
			best_support_score = score
			support_actor = p

	if support_actor != null:
		var sid: int = support_actor.get_instance_id()
		_roles[sid] = TacticalRole.SUPPORT_SHORT
		_support_outlet_ids[sid] = true
		assigned[sid] = true
		var sup_pt: Vector3 = _pick_open_triangle_outlet(carrier_pos_att, att_base_dir, 12.5, opps_att, chosen_outlets)
		_anchors[sid] = sup_pt
		chosen_outlets.append(sup_pt)

	# Secondary progressive half-space pocket outlet (when >= 6 outfielders).
	if roster.size() >= 6:
		var sup2_actor: CharacterBody3D = null
		var best_sup2_score: float = -INF
		for p: CharacterBody3D in roster:
			var pid: int = p.get_instance_id()
			if assigned.has(pid):
				continue
			var s_info: Dictionary = get_slot_info(p)
			var s_nm: StringName = s_info.get("slot_name", &"") as StringName
			var l_nm: StringName = s_info.get("line", &"") as StringName
			if l_nm == &"DEF" and s_nm != &"LB" and s_nm != &"RB":
				continue
			var dist2: float = _flat_dist(p.global_position, carrier_pos_att)
			var role_b2: float = 1.8 if (s_nm == &"CAM" or s_nm == &"LCM" or s_nm == &"RCM" or l_nm == &"FWD") else 0.4
			var sc2: float = -absf(dist2 - 13.5) + role_b2 + (p.global_position.x - carrier_pos_att.x) * attack_dir_x * 0.28
			if sc2 > best_sup2_score:
				best_sup2_score = sc2
				sup2_actor = p
		if sup2_actor != null:
			var s2_id: int = sup2_actor.get_instance_id()
			_roles[s2_id] = TacticalRole.WIDTH_HOLD
			_support_outlet_ids[s2_id] = true
			assigned[s2_id] = true
			var sup2_pt: Vector3 = _pick_open_triangle_outlet(carrier_pos_att, att_base_dir, 18.0, opps_att, chosen_outlets)
			_anchors[s2_id] = sup2_pt
			chosen_outlets.append(sup2_pt)

	# Coordinated 3-point box crash pattern when ball is wide in attacking third.
	var ball_prog_norm: float = clampf((ball_pos.x * attack_dir_x + _ctx.pitch_half_extents.x) / maxf(1.0, _ctx.pitch_half_extents.x * 2.0), 0.0, 1.0)
	if roster.size() >= 6 and absf(ball_pos.z) > 13.0 and ball_prog_norm >= 0.62:
		var ball_side_sign: float = 1.0 if ball_pos.z >= 0.0 else -1.0
		var box_targets: Array[Vector3] = [
			_clamp_pitch(Vector3(att_goal_x - attack_dir_x * 6.5, 0.0, ball_side_sign * 3.2)),
			_clamp_pitch(Vector3(att_goal_x - attack_dir_x * 7.5, 0.0, -ball_side_sign * 4.0)),
			_clamp_pitch(Vector3(att_goal_x - attack_dir_x * 12.0, 0.0, 0.0)),
		]
		for bt: Vector3 in box_targets:
			var crasher: CharacterBody3D = null
			var best_crash_d: float = INF
			for p: CharacterBody3D in roster:
				var pid: int = p.get_instance_id()
				if assigned.has(pid):
					continue
				var s_inf: Dictionary = get_slot_info(p)
				var s_nm: StringName = s_inf.get("slot_name", &"") as StringName
				var l_nm: StringName = s_inf.get("line", &"") as StringName
				if l_nm == &"FWD" or s_nm == &"CAM" or s_nm == &"LAM" or s_nm == &"RAM" or s_nm == &"LM" or s_nm == &"RM" or s_nm == &"LCM" or s_nm == &"RCM":
					var dc: float = _flat_dist(p.global_position, bt)
					if dc < best_crash_d:
						best_crash_d = dc
						crasher = p
			if crasher != null:
				var cr_id: int = crasher.get_instance_id()
				_roles[cr_id] = TacticalRole.RUN_IN_BEHIND
				_anchors[cr_id] = bt
				_box_pattern_ids[cr_id] = true
				assigned[cr_id] = true

	# Best forward/wide teammate with space -> RUN_IN_BEHIND (2 runners during COUNTER_ATTACK).
	if roster.size() >= 3:
		var max_runners: int = 2 if (team_phase == TeamPhase.COUNTER_ATTACK and roster.size() >= 6) else 1
		for r_idx: int in range(max_runners):
			var runner_actor: CharacterBody3D = null
			var best_runner_score: float = -INF
			for p: CharacterBody3D in roster:
				var pid: int = p.get_instance_id()
				if assigned.has(pid):
					continue
				var line: StringName = _slot_line(slots, p)
				var line_bonus: float = 3.0 if line == &"FWD" else (1.2 if line == &"MID" else -2.0)
				var prog: float = (p.global_position.x - ball_pos.x) * attack_dir_x * 0.4
				var score: float = line_bonus + prog
				if score > best_runner_score:
					best_runner_score = score
					runner_actor = p
			if runner_actor != null:
				var rid: int = runner_actor.get_instance_id()
				_roles[rid] = TacticalRole.RUN_IN_BEHIND
				assigned[rid] = true
				var base_a: Vector3 = _anchors[rid]
				var run_x: float = maxf(base_a.x, ball_pos.x + 8.0) if attack_dir_x > 0.0 else minf(base_a.x, ball_pos.x - 8.0)
				if (run_x - offside_line_x) * attack_dir_x > -0.8:
					run_x = offside_line_x - attack_dir_x * 0.8
				var run_z: float = base_a.z if r_idx == 0 else (-signf(ball_pos.z if absf(ball_pos.z) > 1.0 else 1.0) * minf(12.0, _ctx.pitch_half_extents.y * 0.45))
				_anchors[rid] = _clamp_pitch(Vector3(run_x, 0.0, run_z))

	# Remaining DEF -> REST_DEFENSE (push ball-side fullback/wingback into overlap).
	# Also assign a safety pivot (CDM/LDM/RDM/CM).
	if roster.size() >= 6:
		var pivot_actor: CharacterBody3D = null
		var best_pivot_score: float = -INF
		for p: CharacterBody3D in roster:
			var pid: int = p.get_instance_id()
			if assigned.has(pid):
				continue
			var s_nm: StringName = get_slot_info(p).get("slot_name", &"") as StringName
			if s_nm != &"CDM" and s_nm != &"LDM" and s_nm != &"RDM" and s_nm != &"LCM" and s_nm != &"RCM":
				continue
			var d_p: float = _flat_dist(p.global_position, ball_pos)
			var role_bonus: float = 2.0 if (s_nm == &"CDM" or s_nm == &"LDM" or s_nm == &"RDM") else 0.6
			var sc: float = -absf(d_p - 9.0) + role_bonus
			if sc > best_pivot_score:
				best_pivot_score = sc
				pivot_actor = p
		if pivot_actor != null:
			var piv_id: int = pivot_actor.get_instance_id()
			_roles[piv_id] = TacticalRole.WIDTH_HOLD
			assigned[piv_id] = true
			var opp_lat: float = 1.0 if ball_pos.z >= 0.0 else -1.0
			_anchors[piv_id] = _clamp_pitch(Vector3(ball_pos.x - attack_dir_x * 12.5, 0.0, clampf(ball_pos.z - opp_lat * 5.0, -16.0, 16.0)))

	var overlap_thresh: float = 0.56 if mentality == TeamMentality.DEFENSIVE else (0.28 if mentality == TeamMentality.ATTACKING else 0.42)
	for p: CharacterBody3D in roster:
		var pid: int = p.get_instance_id()
		if assigned.has(pid):
			continue
		var slot_inf: Dictionary = get_slot_info(p)
		var slot_nm: StringName = slot_inf.get("slot_name", &"") as StringName
		var line_nm: StringName = slot_inf.get("line", &"MID") as StringName
		if line_nm == &"DEF" or slot_nm == &"LWB" or slot_nm == &"RWB":
			_roles[pid] = TacticalRole.REST_DEFENSE
			if (slot_nm == &"LB" or slot_nm == &"RB" or slot_nm == &"LWB" or slot_nm == &"RWB") and ball_prog_norm >= overlap_thresh:
				var same_flank: bool = (ball_pos.z * p.global_position.z) >= -2.0
				if same_flank:
					var ov_a: Vector3 = _anchors[pid]
					ov_a.x += attack_dir_x * (12.5 if (slot_nm == &"LWB" or slot_nm == &"RWB") else 11.0)
					_anchors[pid] = _clamp_pitch(ov_a)
					_roles[pid] = TacticalRole.WIDTH_HOLD
		else:
			_roles[pid] = TacticalRole.WIDTH_HOLD
			if slot_nm == &"CAM" or slot_nm == &"LAM" or slot_nm == &"RAM":
				var pocket_a: Vector3 = _anchors[pid]
				pocket_a.x += attack_dir_x * 3.0
				_anchors[pid] = _clamp_pitch(pocket_a)
		var cur_a: Vector3 = _anchors[pid]
		var from_ball := Vector3(cur_a.x - ball_pos.x, 0.0, cur_a.z - ball_pos.z)
		if from_ball.length() < 13.0:
			var push_d: Vector3 = from_ball.normalized() if from_ball.length_squared() > 0.001 else Vector3(-attack_dir_x, 0.0, 1.0 if p.global_position.z >= ball_pos.z else -1.0).normalized()
			_anchors[pid] = _clamp_pitch(ball_pos + push_d * 13.5)


func _assign_loose_ball(roster: Array[CharacterBody3D], slots: Array[Dictionary]) -> void:
	var best_actor: CharacterBody3D = null
	var best_eta: float = INF
	for p: CharacterBody3D in roster:
		var eta: float = _ctx.get_intercept_eta(p)
		if eta < best_eta:
			best_eta = eta
			best_actor = p

	var assigned: Dictionary = {}
	if best_actor != null:
		var bid: int = best_actor.get_instance_id()
		_roles[bid] = TacticalRole.CONTEST_LOOSE
		_anchors[bid] = _ctx.get_intercept_point(best_actor)
		assigned[bid] = true

	var own_goal := Vector3(_ctx.get_defend_goal_x(team_side), 0.0, 0.0)
	var cover_actor: CharacterBody3D = null
	var best_cover_score: float = INF
	for p: CharacterBody3D in roster:
		var pid: int = p.get_instance_id()
		if assigned.has(pid):
			continue
		var line_penalty: float = 0.0 if _slot_line(slots, p) == &"DEF" else 6.0
		var score: float = _flat_dist(p.global_position, own_goal) + line_penalty
		if score < best_cover_score:
			best_cover_score = score
			cover_actor = p

	if cover_actor != null and roster.size() >= 2:
		var cid: int = cover_actor.get_instance_id()
		_roles[cid] = TacticalRole.COVER
		assigned[cid] = true
		var to_goal: Vector3 = own_goal - _ctx.ball_pos
		to_goal.y = 0.0
		var g_dir: Vector3 = to_goal.normalized() if to_goal.length_squared() > 0.01 else Vector3(float(team_side), 0.0, 0.0)
		_anchors[cid] = _clamp_pitch(_ctx.ball_pos + g_dir * 8.0)

	for p: CharacterBody3D in roster:
		var pid: int = p.get_instance_id()
		if assigned.has(pid):
			continue
		var from_bl := Vector3(_anchors[pid].x - _ctx.ball_pos.x, 0.0, _anchors[pid].z - _ctx.ball_pos.z)
		if from_bl.length() < 10.5:
			var bl_dir: Vector3 = from_bl.normalized() if from_bl.length_squared() > 0.001 else Vector3(float(team_side), 0.0, 1.0 if p.global_position.z >= _ctx.ball_pos.z else -1.0).normalized()
			_anchors[pid] = _clamp_pitch(_ctx.ball_pos + bl_dir * 10.8)
		if _flat_dist(p.global_position, _ctx.ball_pos) <= 13.0:
			_roles[pid] = TacticalRole.SUPPORT_SHORT
		else:
			_roles[pid] = TacticalRole.WIDTH_HOLD


func _assign_defending(roster: Array[CharacterBody3D]) -> void:
	var own_goal := Vector3(_ctx.get_defend_goal_x(team_side), 0.0, 0.0)
	var def_dir_x: float = _ctx.get_defend_dir_x(team_side)
	var ball_pos: Vector3 = _ctx.ball_pos

	var assigned: Dictionary = {}

	# Pass interception priority: if opposing pass is in flight, send fastest defender to cut lane.
	if _ctx.is_pass_in_flight() and _ctx.pass_team != team_side:
		var interceptor: CharacterBody3D = null
		var best_int_eta: float = INF
		for p: CharacterBody3D in roster:
			var eta_i: float = _ctx.get_intercept_eta(p)
			if eta_i < best_int_eta:
				best_int_eta = eta_i
				interceptor = p
		if interceptor != null and best_int_eta < 1.35:
			var int_id: int = interceptor.get_instance_id()
			_roles[int_id] = TacticalRole.CONTEST_LOOSE
			_anchors[int_id] = _ctx.get_intercept_point(interceptor)
			assigned[int_id] = true

	# Exactly 1 PRESSER (if human is actively defending close to the ball, human IS the presser!).
	var human_presser: CharacterBody3D = null
	if team_side == MatchContext.TeamSide.HOME:
		for p: CharacterBody3D in roster:
			if p.name == "Player" and not assigned.has(p.get_instance_id()) and _flat_dist(p.global_position, ball_pos) <= 8.5:
				human_presser = p
				break

	var presser: CharacterBody3D = null
	if human_presser != null:
		presser = human_presser
		var hpid: int = human_presser.get_instance_id()
		_roles[hpid] = TacticalRole.PRESSER
		_anchors[hpid] = Vector3(ball_pos.x, 0.0, ball_pos.z)
		assigned[hpid] = true
	else:
		var best_press_score: float = INF
		for p: CharacterBody3D in roster:
			if assigned.has(p.get_instance_id()):
				continue
			var eta: float = _ctx.get_intercept_eta(p)
			var is_goal_side: bool = (p.global_position.x - ball_pos.x) * def_dir_x >= -0.5
			var side_penalty: float = 0.0 if is_goal_side else 0.45
			var score: float = eta + side_penalty
			if score < best_press_score:
				best_press_score = score
				presser = p

		if presser != null:
			var pid: int = presser.get_instance_id()
			_roles[pid] = TacticalRole.PRESSER
			_anchors[pid] = Vector3(ball_pos.x, 0.0, ball_pos.z)
			assigned[pid] = true

	# Optional Second-Man Press (Q key while defending off-ball).
	if is_instance_valid(forced_presser) and roster.has(forced_presser) and not assigned.has(forced_presser.get_instance_id()):
		var fp_id: int = forced_presser.get_instance_id()
		_roles[fp_id] = TacticalRole.PRESSER
		_anchors[fp_id] = Vector3(ball_pos.x, 0.0, ball_pos.z)
		assigned[fp_id] = true

	# Exactly 1 COVER when roster >= 2 (tighter in COUNTER_PRESS; supports human pressing).
	var human_pressing: bool = false
	if team_side == MatchContext.TeamSide.HOME:
		for p: CharacterBody3D in roster:
			if p.name == "Player" and _flat_dist(p.global_position, ball_pos) <= 6.5:
				human_pressing = true
				break
	if roster.size() >= 2 and (presser != null or human_pressing):
		var cover_dist: float = 5.5 if team_phase == TeamPhase.COUNTER_PRESS else 8.0
		var to_goal: Vector3 = own_goal - ball_pos
		to_goal.y = 0.0
		var g_dir: Vector3 = to_goal.normalized() if to_goal.length_squared() > 0.01 else Vector3(def_dir_x, 0.0, 0.0)
		var cover_pos: Vector3 = _clamp_pitch(ball_pos + g_dir * cover_dist)
		var cover_actor: CharacterBody3D = null
		var best_cover_dist: float = INF
		for p: CharacterBody3D in roster:
			var id: int = p.get_instance_id()
			if assigned.has(id) or p.name == "Player":
				continue
			var d: float = _flat_dist(p.global_position, cover_pos)
			if d < best_cover_dist:
				best_cover_dist = d
				cover_actor = p
		if cover_actor != null:
			var cid: int = cover_actor.get_instance_id()
			_roles[cid] = TacticalRole.COVER
			_anchors[cid] = cover_pos
			assigned[cid] = true

	# Remaining players -> ZONE_MARK (spatial Z-sorted matching prevents LB/LCB cross-overs).
	var unmarked_opps: Array[CharacterBody3D] = _ctx.get_team_outfield(-team_side).duplicate()
	if is_instance_valid(_ctx.carrier):
		unmarked_opps.erase(_ctx.carrier)
	unmarked_opps.sort_custom(func(a: CharacterBody3D, b: CharacterBody3D) -> bool:
		return a.global_position.z < b.global_position.z
	)

	var remaining_defs: Array[CharacterBody3D] = []
	for p: CharacterBody3D in roster:
		if not assigned.has(p.get_instance_id()):
			remaining_defs.append(p)
	remaining_defs.sort_custom(func(a: CharacterBody3D, b: CharacterBody3D) -> bool:
		return _anchors[a.get_instance_id()].z < _anchors[b.get_instance_id()].z
	)

	for p: CharacterBody3D in remaining_defs:
		var id: int = p.get_instance_id()
		_roles[id] = TacticalRole.ZONE_MARK
		var base_anchor: Vector3 = _anchors[id]
		# Ball-side compact lateral shift to close central channels
		if (base_anchor.z * ball_pos.z) < 0.0 and absf(ball_pos.z) > 6.0:
			base_anchor.z = lerpf(base_anchor.z, ball_pos.z, 0.28)
		var best_opp: CharacterBody3D = null
		var best_opp_score: float = INF
		for opp: CharacterBody3D in unmarked_opps:
			if not is_instance_valid(opp):
				continue
			var d: float = _flat_dist(base_anchor, opp.global_position)
			var z_gap: float = absf(opp.global_position.z - base_anchor.z)
			var cross_pen: float = 8.0 if z_gap > 10.0 else 0.0
			var sc: float = d + cross_pen
			if sc < best_opp_score and d <= 7.5:
				best_opp_score = sc
				best_opp = opp
		if best_opp != null:
			_mark_targets[id] = best_opp
			unmarked_opps.erase(best_opp)
			var to_own_goal: Vector3 = own_goal - best_opp.global_position
			to_own_goal.y = 0.0
			var gs_dir: Vector3 = to_own_goal.normalized() if to_own_goal.length_squared() > 0.01 else Vector3(def_dir_x, 0.0, 0.0)
			var goal_side_pt: Vector3 = best_opp.global_position + gs_dir * 1.6
			var blended_a: Vector3 = base_anchor.lerp(goal_side_pt, 0.30)
			var dist_to_ball: Vector3 = Vector3(blended_a.x - ball_pos.x, 0.0, blended_a.z - ball_pos.z)
			if dist_to_ball.length() < 10.5:
				var sep_dir: Vector3 = dist_to_ball.normalized() if dist_to_ball.length_squared() > 0.001 else gs_dir
				blended_a = ball_pos + sep_dir * 10.5
			_anchors[id] = _clamp_pitch(blended_a)
		else:
			var dist_to_ball2 := Vector3(base_anchor.x - ball_pos.x, 0.0, base_anchor.z - ball_pos.z)
			if dist_to_ball2.length() < 10.5:
				var sep_dir2: Vector3 = dist_to_ball2.normalized() if dist_to_ball2.length_squared() > 0.001 else Vector3(def_dir_x, 0.0, 0.0)
				_anchors[id] = _clamp_pitch(ball_pos + sep_dir2 * 10.5)
			else:
				_anchors[id] = _clamp_pitch(base_anchor)
