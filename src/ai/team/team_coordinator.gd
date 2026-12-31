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

@export var team_side: int = 1
@export var formation: FormationData.FormationType = FormationData.FormationType.ELEVEN_442
@export var auto_select_formation: bool = true
@export var mentality: TeamMentality = TeamMentality.BALANCED

var _ctx: MatchContext = null
var _roles: Dictionary = {}
var _anchors: Dictionary = {}
var _slot_indices: Dictionary = {}
var _mark_targets: Dictionary = {}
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
	update_assignments()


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
		assigned[ts_id] = true
		var to_mate := Vector3(triggered_support_actor.global_position.x - ball_pos.x, 0.0, triggered_support_actor.global_position.z - ball_pos.z)
		var m_dir: Vector3 = to_mate.normalized() if to_mate.length_squared() > 0.05 else Vector3(attack_dir_x, 0.0, 1.0 if ball_pos.z < 0.0 else -1.0).normalized()
		_anchors[ts_id] = _clamp_pitch(ball_pos + m_dir * 5.8)

	# Best nearby open teammate -> SUPPORT_SHORT
	var support_actor: CharacterBody3D = null
	var best_support_score: float = -INF
	for p: CharacterBody3D in roster:
		var pid: int = p.get_instance_id()
		if assigned.has(pid):
			continue
		var dist: float = _flat_dist(p.global_position, ball_pos)
		var dist_score: float = -absf(dist - 8.5)
		var fwd_bonus: float = (p.global_position.x - ball_pos.x) * attack_dir_x * 0.25
		var score: float = dist_score + fwd_bonus
		if score > best_support_score:
			best_support_score = score
			support_actor = p

	if support_actor != null:
		var sid: int = support_actor.get_instance_id()
		_roles[sid] = TacticalRole.SUPPORT_SHORT
		assigned[sid] = true
		var lat_side: float = -1.0 if ball_pos.z >= 0.0 else 1.0
		var support_pt := Vector3(ball_pos.x + attack_dir_x * 5.0, 0.0, ball_pos.z + lat_side * 6.0)
		var to_sup := Vector3(support_pt.x - ball_pos.x, 0.0, support_pt.z - ball_pos.z)
		if to_sup.length() < 5.5 and to_sup.length_squared() > 0.001:
			support_pt = ball_pos + to_sup.normalized() * 5.5
		_anchors[sid] = _clamp_pitch(support_pt)

	# Best forward/wide teammate with space -> RUN_IN_BEHIND (when >= 3 outfielders)
	if roster.size() >= 3:
		var runner_actor: CharacterBody3D = null
		var best_runner_score: float = -INF
		for p: CharacterBody3D in roster:
			var pid: int = p.get_instance_id()
			if assigned.has(pid):
				continue
			var line: StringName = _slot_line(slots, p)
			var line_bonus: float = 3.0 if line == &"FWD" else (1.0 if line == &"MID" else -2.0)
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
			_anchors[rid] = _clamp_pitch(Vector3(maxf(base_a.x, ball_pos.x + 8.0) if attack_dir_x > 0.0 else minf(base_a.x, ball_pos.x - 8.0), 0.0, base_a.z))

	# Remaining DEF -> REST_DEFENSE (push ball-side fullback/wingback into overlap).
	# Also assign a 2nd support safety pivot (CDM/LDM/RDM/CM) & wide box crasher in attacking third.
	var ball_prog_norm: float = clampf((ball_pos.x * attack_dir_x + _ctx.pitch_half_extents.x) / maxf(1.0, _ctx.pitch_half_extents.x * 2.0), 0.0, 1.0)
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
			_anchors[piv_id] = _clamp_pitch(Vector3(ball_pos.x - attack_dir_x * 6.5, 0.0, clampf(ball_pos.z - opp_lat * 4.5, -14.0, 14.0)))

	# Box crasher when ball is wide in attacking third
	if roster.size() >= 6 and absf(ball_pos.z) > 14.0 and ball_prog_norm >= 0.65:
		var crasher: CharacterBody3D = null
		var best_crash_d: float = INF
		var crash_pt := _clamp_pitch(Vector3(att_goal_x - attack_dir_x * 10.5, 0.0, clampf(-signf(ball_pos.z) * 5.2, -7.5, 7.5)))
		for p: CharacterBody3D in roster:
			var pid: int = p.get_instance_id()
			if assigned.has(pid):
				continue
			var s_inf: Dictionary = get_slot_info(p)
			var s_nm: StringName = s_inf.get("slot_name", &"") as StringName
			var l_nm: StringName = s_inf.get("line", &"") as StringName
			if l_nm == &"FWD" or s_nm == &"CAM" or s_nm == &"LAM" or s_nm == &"RAM" or s_nm == &"LM" or s_nm == &"RM":
				var dc: float = _flat_dist(p.global_position, crash_pt)
				if dc < best_crash_d:
					best_crash_d = dc
					crasher = p
		if crasher != null:
			var cr_id: int = crasher.get_instance_id()
			_roles[cr_id] = TacticalRole.RUN_IN_BEHIND
			_anchors[cr_id] = crash_pt
			assigned[cr_id] = true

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
		if from_ball.length() < 5.6:
			var push_d: Vector3 = from_ball.normalized() if from_ball.length_squared() > 0.001 else Vector3(-attack_dir_x, 0.0, 1.0 if p.global_position.z >= ball_pos.z else -1.0).normalized()
			_anchors[pid] = _clamp_pitch(ball_pos + push_d * 6.0)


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
		_anchors[cid] = _clamp_pitch(_ctx.ball_pos + g_dir * 4.5)

	for p: CharacterBody3D in roster:
		var pid: int = p.get_instance_id()
		if assigned.has(pid):
			continue
		if _flat_dist(p.global_position, _ctx.ball_pos) <= 10.0:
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

	# Exactly 1 PRESSER (goal-side weighted ETA to ball).
	var presser: CharacterBody3D = null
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

	# Exactly 1 COVER when roster >= 2 (positioned 5.2m behind presser toward own goal).
	if roster.size() >= 2 and presser != null:
		var to_goal: Vector3 = own_goal - ball_pos
		to_goal.y = 0.0
		var g_dir: Vector3 = to_goal.normalized() if to_goal.length_squared() > 0.01 else Vector3(def_dir_x, 0.0, 0.0)
		var cover_pos: Vector3 = _clamp_pitch(ball_pos + g_dir * 5.2)
		var cover_actor: CharacterBody3D = null
		var best_cover_dist: float = INF
		for p: CharacterBody3D in roster:
			var id: int = p.get_instance_id()
			if assigned.has(id):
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

	# Remaining players -> ZONE_MARK (compact ball-side shift + blend with nearest unmarked opponent).
	var unmarked_opps: Array[CharacterBody3D] = _ctx.get_team_outfield(-team_side).duplicate()
	if is_instance_valid(_ctx.carrier):
		unmarked_opps.erase(_ctx.carrier)

	for p: CharacterBody3D in roster:
		var id: int = p.get_instance_id()
		if assigned.has(id):
			continue
		_roles[id] = TacticalRole.ZONE_MARK
		var base_anchor: Vector3 = _anchors[id]
		# Ball-side compact lateral shift to close central channels
		if (base_anchor.z * ball_pos.z) < 0.0 and absf(ball_pos.z) > 6.0:
			base_anchor.z = lerpf(base_anchor.z, ball_pos.z, 0.22)
		var best_opp: CharacterBody3D = null
		var best_opp_dist: float = INF
		for opp: CharacterBody3D in unmarked_opps:
			if not is_instance_valid(opp):
				continue
			var d: float = _flat_dist(base_anchor, opp.global_position)
			if d < best_opp_dist and d <= 9.0:
				best_opp_dist = d
				best_opp = opp
		if best_opp != null:
			_mark_targets[id] = best_opp
			unmarked_opps.erase(best_opp)
			var to_own_goal: Vector3 = own_goal - best_opp.global_position
			to_own_goal.y = 0.0
			var gs_dir: Vector3 = to_own_goal.normalized() if to_own_goal.length_squared() > 0.01 else Vector3(def_dir_x, 0.0, 0.0)
			var goal_side_pt: Vector3 = best_opp.global_position + gs_dir * 1.4
			var blended_a: Vector3 = base_anchor.lerp(goal_side_pt, 0.45)
			var dist_to_ball: Vector3 = Vector3(blended_a.x - ball_pos.x, 0.0, blended_a.z - ball_pos.z)
			if dist_to_ball.length() < 4.8:
				var sep_dir: Vector3 = dist_to_ball.normalized() if dist_to_ball.length_squared() > 0.001 else gs_dir
				blended_a = ball_pos + sep_dir * 4.8
			_anchors[id] = _clamp_pitch(blended_a)
		else:
			var dist_to_ball2 := Vector3(base_anchor.x - ball_pos.x, 0.0, base_anchor.z - ball_pos.z)
			if dist_to_ball2.length() < 4.8:
				var sep_dir2: Vector3 = dist_to_ball2.normalized() if dist_to_ball2.length_squared() > 0.001 else Vector3(def_dir_x, 0.0, 0.0)
				_anchors[id] = _clamp_pitch(ball_pos + sep_dir2 * 4.8)
			else:
				_anchors[id] = _clamp_pitch(base_anchor)
