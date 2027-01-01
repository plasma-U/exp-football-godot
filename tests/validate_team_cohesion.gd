extends SceneTree

## Headless validation suite for collective 11v11 team-play cohesion:
## 1. Team phase state machine (COMPACT_BLOCK -> COUNTER_ATTACK -> BUILDUP -> COUNTER_PRESS -> COMPACT_BLOCK)
## 2. Elastic compact team block depth & CB push-up when attacking
## 3. Shared defensive line synchronization (LCB / RCB X spread <= 2.0m)
## 4. Active passing triangle network (>= 2 unblocked support outlets around carrier)
## 5. Role-respecting position brains (COVER, third-man run, 3-point box crash pattern)
## 6. Third-man run trigger on notify_team_pass()
## 7. Spatial Z-sorted marking preserves left-to-right defender order (no LB/LCB cross-over)

var _passed: int = 0
var _failed: int = 0


class MockBall extends RigidBody3D:
	var mock_last_touch_actor: Node3D = null
	var mock_last_touch_age: float = 999.0
	var mock_held_by_gk: bool = false
	var mock_gk_holder: Node3D = null
	var mock_poss_actor: Node3D = null
	var ground_rolling_decel: float = 2.0
	var ground_drag_coeff: float = 0.22
	var ball_radius: float = 0.20

	func get_last_touch_actor() -> Node3D:
		return mock_last_touch_actor

	func get_last_touch_age() -> float:
		return mock_last_touch_age

	func is_held_by_gk() -> bool:
		return mock_held_by_gk

	func get_gk_holder() -> Node3D:
		return mock_gk_holder

	func get_possession_actor(_max_dist: float = 1.6) -> Node3D:
		return mock_poss_actor


func _init() -> void:
	call_deferred("_run_all")


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("[PASS] " + msg)
	else:
		_failed += 1
		push_error("FAIL: " + msg)


func _make_actor(parent: Node, nm: String, pos: Vector3) -> CharacterBody3D:
	var b := CharacterBody3D.new()
	b.name = nm
	parent.add_child(b)
	b.global_position = pos
	return b


func _make_full_team_world() -> Dictionary:
	var holder := Node3D.new()
	root.add_child(holder)

	var ball := MockBall.new()
	ball.freeze = true
	holder.add_child(ball)

	var ctx := MatchContext.new()
	ctx.pitch_half_extents = Vector2(52.5, 34.0)
	ctx.goal_mouth_half_z = 3.66
	holder.add_child(ctx)
	ctx.set_ball(ball)

	var home_coord := TeamCoordinator.new()
	home_coord.team_side = MatchContext.TeamSide.HOME
	home_coord.formation = FormationData.FormationType.ELEVEN_442
	home_coord.auto_select_formation = false
	holder.add_child(home_coord)
	home_coord.set_match_context(ctx)

	var away_coord := TeamCoordinator.new()
	away_coord.team_side = MatchContext.TeamSide.AWAY
	away_coord.formation = FormationData.FormationType.ELEVEN_442
	away_coord.auto_select_formation = false
	holder.add_child(away_coord)
	away_coord.set_match_context(ctx)

	var home_players: Array[CharacterBody3D] = []
	var away_players: Array[CharacterBody3D] = []
	for i: int in range(10):
		var hp_pos: Vector3 = FormationData.get_dynamic_anchor(MatchContext.TeamSide.HOME, i, FormationData.FormationType.ELEVEN_442, Vector3.ZERO, true, ctx.pitch_half_extents)
		var hp := _make_actor(holder, "Home_%d" % i, hp_pos)
		ctx.register_player(hp, MatchContext.TeamSide.HOME, false)
		home_players.append(hp)

		var ap_pos: Vector3 = FormationData.get_dynamic_anchor(MatchContext.TeamSide.AWAY, i, FormationData.FormationType.ELEVEN_442, Vector3.ZERO, false, ctx.pitch_half_extents)
		var ap := _make_actor(holder, "Away_%d" % i, ap_pos)
		ctx.register_player(ap, MatchContext.TeamSide.AWAY, false)
		away_players.append(ap)

	var h_gk := _make_actor(holder, "HomeGK", Vector3(-50.0, 0.0, 0.0))
	var a_gk := _make_actor(holder, "AwayGK", Vector3(50.0, 0.0, 0.0))
	ctx.register_player(h_gk, MatchContext.TeamSide.HOME, true)
	ctx.register_player(a_gk, MatchContext.TeamSide.AWAY, true)

	return {
		"holder": holder,
		"ball": ball,
		"ctx": ctx,
		"home_coord": home_coord,
		"away_coord": away_coord,
		"home": home_players,
		"away": away_players,
	}


func _run_all() -> void:
	_test_phase_transitions()
	_test_elastic_compact_block()
	_test_shared_defensive_line()
	_test_passing_network_and_third_man()
	_test_box_pattern_and_role_respect()
	_test_spatial_sorted_marking()
	_test_human_defer_and_pitch_spacing()

	print("VALIDATE_TEAM_COHESION: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _test_phase_transitions() -> void:
	var w: Dictionary = _make_full_team_world()
	var ctx: MatchContext = w["ctx"]
	var hc: TeamCoordinator = w["home_coord"]
	var home: Array[CharacterBody3D] = w["home"]
	var away: Array[CharacterBody3D] = w["away"]

	# Initialize in AWAY possession -> HOME COMPACT_BLOCK.
	ctx.possession = MatchContext.TeamPossession.AWAY
	ctx.carrier = away[5]
	ctx.ball_pos = Vector3(15.0, 0.2, 0.0)
	hc.call("_update_team_phase", 0.05)
	_check(hc.get_team_phase() == TeamCoordinator.TeamPhase.COMPACT_BLOCK, "Initial defending phase is COMPACT_BLOCK")

	# Win possession -> COUNTER_ATTACK.
	ctx.possession = MatchContext.TeamPossession.HOME
	ctx.carrier = home[5]
	hc.call("_update_team_phase", 0.05)
	_check(hc.get_team_phase() == TeamCoordinator.TeamPhase.COUNTER_ATTACK, "Winning ball transitions to COUNTER_ATTACK")

	# Advance past counter window -> BUILDUP.
	hc.call("_update_team_phase", 3.6)
	_check(hc.get_team_phase() == TeamCoordinator.TeamPhase.BUILDUP, "After 3.5s COUNTER_ATTACK settles to BUILDUP")

	# Lose ball in attacking half -> COUNTER_PRESS.
	ctx.possession = MatchContext.TeamPossession.AWAY
	ctx.carrier = away[2]
	ctx.ball_pos = Vector3(20.0, 0.2, 0.0)
	hc.call("_update_team_phase", 0.05)
	_check(hc.get_team_phase() == TeamCoordinator.TeamPhase.COUNTER_PRESS, "Losing ball in attacking half triggers COUNTER_PRESS")

	# Advance past press window -> COMPACT_BLOCK.
	hc.call("_update_team_phase", 2.6)
	_check(hc.get_team_phase() == TeamCoordinator.TeamPhase.COMPACT_BLOCK, "After 2.5s COUNTER_PRESS settles to COMPACT_BLOCK")

	(w["holder"] as Node).queue_free()


func _test_elastic_compact_block() -> void:
	var half := Vector2(52.5, 34.0)
	var ball_att := Vector3(38.0, 0.2, 4.0)
	var min_x: float = INF
	var max_x: float = -INF
	for i: int in range(10):
		var a: Vector3 = FormationData.get_dynamic_anchor(MatchContext.TeamSide.HOME, i, FormationData.FormationType.ELEVEN_442, ball_att, true, half)
		min_x = minf(min_x, a.x)
		max_x = maxf(max_x, a.x)
	var depth: float = max_x - min_x
	var cb_anchor: Vector3 = FormationData.get_dynamic_anchor(MatchContext.TeamSide.HOME, 1, FormationData.FormationType.ELEVEN_442, ball_att, true, half)
	_check(depth <= 44.0, "Attacking team block stays compact <= 44m (depth=%.2fm)" % depth)
	_check(cb_anchor.x > -10.0, "CB pushes up with attacking block past x=-10m (cb_x=%.2fm)" % cb_anchor.x)

	# Lateral shift check: ball on south flank (+26m) shifts defensive block south.
	var anchor_center: Vector3 = FormationData.get_dynamic_anchor(MatchContext.TeamSide.HOME, 5, FormationData.FormationType.ELEVEN_442, Vector3(0.0, 0.2, 0.0), false, half)
	var anchor_south: Vector3 = FormationData.get_dynamic_anchor(MatchContext.TeamSide.HOME, 5, FormationData.FormationType.ELEVEN_442, Vector3(0.0, 0.2, 26.0), false, half)
	_check(anchor_south.z - anchor_center.z >= 8.0, "Defensive block shifts laterally with ball flank (dz=%.2fm)" % (anchor_south.z - anchor_center.z))


func _test_shared_defensive_line() -> void:
	var w: Dictionary = _make_full_team_world()
	var ctx: MatchContext = w["ctx"]
	var ac: TeamCoordinator = w["away_coord"]
	var ball: MockBall = w["ball"]
	var home: Array[CharacterBody3D] = w["home"]
	var away: Array[CharacterBody3D] = w["away"]

	home[8].global_position = Vector3(26.0, 0.0, -6.0)
	home[9].global_position = Vector3(26.5, 0.0, 6.0)
	home[5].global_position = Vector3(8.0, 0.0, 0.0)
	ball.global_position = Vector3(8.0, 0.2, 0.0)
	ball.mock_poss_actor = home[5]
	ctx.update_context(0.05)
	ac.update_assignments()

	var def_brain := PositionBrain.for_line(&"DEF")
	var lcb_dec: Dictionary = def_brain.evaluate_off_ball(away[1], ctx, ac, ac.get_slot_info(away[1]))
	var rcb_dec: Dictionary = def_brain.evaluate_off_ball(away[2], ctx, ac, ac.get_slot_info(away[2]))
	var spread: float = absf((lcb_dec["target_pos"] as Vector3).x - (rcb_dec["target_pos"] as Vector3).x)
	_check(spread <= 2.0, "Shared defensive line keeps LCB/RCB aligned <= 2.0m (spread=%.2fm)" % spread)
	(w["holder"] as Node).queue_free()


func _test_passing_network_and_third_man() -> void:
	var w: Dictionary = _make_full_team_world()
	var ctx: MatchContext = w["ctx"]
	var hc: TeamCoordinator = w["home_coord"]
	var ball: MockBall = w["ball"]
	var home: Array[CharacterBody3D] = w["home"]

	ball.global_position = Vector3(5.0, 0.2, 0.0)
	home[5].global_position = Vector3(5.0, 0.0, 0.0)
	ball.mock_poss_actor = home[5]
	ctx.update_context(0.05)
	hc.update_assignments()

	var outlet_count: int = 0
	for p: CharacterBody3D in home:
		if p != home[5] and (hc.is_support_outlet(p) or hc.get_role(p) == TeamCoordinator.TacticalRole.SUPPORT_SHORT):
			outlet_count += 1
	_check(outlet_count >= 2, "Live passing network assigns >= 2 support outlets around carrier (got %d)" % outlet_count)

	# Third-man run trigger on team pass.
	hc.notify_team_pass(home[5], home[6])
	_check(
		is_instance_valid(hc.third_man_runner) and hc.third_man_runner != home[5] and hc.third_man_runner != home[6],
		"notify_team_pass launches distinct third-man runner"
	)
	hc.update_assignments()
	var mid_brain := PositionBrain.for_line(&"MID")
	var tm_runner: CharacterBody3D = hc.third_man_runner
	var tm_anchor: Vector3 = hc.get_anchor(tm_runner)
	var tm_brain: PositionBrain = PositionBrain.for_line(hc.get_brain_line(tm_runner))
	var tm_dec: Dictionary = tm_brain.evaluate_off_ball(tm_runner, ctx, hc, hc.get_slot_info(tm_runner))
	_check(
		PositionBrain.flat_dist(tm_dec["target_pos"] as Vector3, tm_anchor) <= 2.0,
		"PositionBrain honors third-man runner anchor (diff=%.2fm)" % PositionBrain.flat_dist(tm_dec["target_pos"] as Vector3, tm_anchor)
	)
	mid_brain = null
	(w["holder"] as Node).queue_free()


func _test_box_pattern_and_role_respect() -> void:
	var w: Dictionary = _make_full_team_world()
	var ctx: MatchContext = w["ctx"]
	var hc: TeamCoordinator = w["home_coord"]
	var ball: MockBall = w["ball"]
	var home: Array[CharacterBody3D] = w["home"]

	# Ball wide in attacking third -> coordinated 3-point box crash pattern.
	ball.global_position = Vector3(38.0, 0.2, 22.0)
	home[7].global_position = Vector3(38.0, 0.0, 22.0)
	ball.mock_poss_actor = home[7]
	ctx.update_context(0.05)
	hc.update_assignments()

	var box_actors: Array[CharacterBody3D] = []
	for p: CharacterBody3D in home:
		if hc.is_box_pattern_actor(p):
			box_actors.append(p)
	_check(box_actors.size() == 3, "Wide attacking third triggers 3-point box crash pattern (got %d)" % box_actors.size())
	if box_actors.size() >= 2:
		var min_sep: float = INF
		for i: int in range(box_actors.size()):
			for j: int in range(i + 1, box_actors.size()):
				min_sep = minf(min_sep, PositionBrain.flat_dist(hc.get_anchor(box_actors[i]), hc.get_anchor(box_actors[j])))
		_check(min_sep >= 4.0, "Box crash targets stay distinct >= 4.0m apart (min_sep=%.2fm)" % min_sep)

	# COVER role respect in DefenderBrain.
	var ac: TeamCoordinator = w["away_coord"]
	var away: Array[CharacterBody3D] = w["away"]
	ac.update_assignments()
	var cover_actor: CharacterBody3D = null
	for p: CharacterBody3D in away:
		if ac.get_role(p) == TeamCoordinator.TacticalRole.COVER:
			cover_actor = p
			break
	_check(cover_actor != null, "Defending team assigns dedicated COVER teammate")
	if cover_actor != null:
		var c_brain: PositionBrain = PositionBrain.for_line(ac.get_brain_line(cover_actor))
		var c_dec: Dictionary = c_brain.evaluate_off_ball(cover_actor, ctx, ac, ac.get_slot_info(cover_actor))
		_check(
			PositionBrain.flat_dist(c_dec["target_pos"] as Vector3, ac.get_anchor(cover_actor)) <= 1.5,
			"PositionBrain honors COVER anchor behind presser"
		)
	(w["holder"] as Node).queue_free()


func _test_spatial_sorted_marking() -> void:
	var w: Dictionary = _make_full_team_world()
	var ctx: MatchContext = w["ctx"]
	var ac: TeamCoordinator = w["away_coord"]
	var ball: MockBall = w["ball"]
	var home: Array[CharacterBody3D] = w["home"]
	var away: Array[CharacterBody3D] = w["away"]

	ball.global_position = Vector3(10.0, 0.2, 0.0)
	ball.mock_poss_actor = home[5]
	# Place two HOME attackers at distinct Z lanes so AWAY LB and LCB don't cross over.
	home[8].global_position = Vector3(26.0, 0.0, -14.0)
	home[9].global_position = Vector3(26.0, 0.0, 14.0)
	ctx.update_context(0.05)
	ac.update_assignments()

	var lcb: CharacterBody3D = away[1]
	var rcb: CharacterBody3D = away[2]
	var lcb_mark: CharacterBody3D = ac.get_mark_target(lcb)
	var rcb_mark: CharacterBody3D = ac.get_mark_target(rcb)
	var order_ok: bool = true
	if is_instance_valid(lcb_mark) and is_instance_valid(rcb_mark):
		order_ok = lcb_mark.global_position.z <= rcb_mark.global_position.z + 1.0
	_check(order_ok, "Spatial-sorted marking prevents defender cross-over swaps")
	(w["holder"] as Node).queue_free()


func _test_human_defer_and_pitch_spacing() -> void:
	var w: Dictionary = _make_full_team_world()
	var ctx: MatchContext = w["ctx"]
	var hc: TeamCoordinator = w["home_coord"]
	var ac: TeamCoordinator = w["away_coord"]
	var ball: MockBall = w["ball"]
	var home: Array[CharacterBody3D] = w["home"]
	var away: Array[CharacterBody3D] = w["away"]

	# 1. Pitch de-crowding check: <= 3 non-carrier players across both teams anchored within 7.5m of ball.
	ball.global_position = Vector3(0.0, 0.2, 0.0)
	home[5].global_position = Vector3(0.0, 0.0, 0.0)
	ball.mock_poss_actor = home[5]
	ctx.update_context(0.05)
	hc.update_assignments()
	ac.update_assignments()
	var close_non_carrier: int = 0
	for p: CharacterBody3D in home:
		if p != home[5] and PositionBrain.flat_dist(hc.get_anchor(p), ball.global_position) < 7.5:
			close_non_carrier += 1
	for p: CharacterBody3D in away:
		if PositionBrain.flat_dist(ac.get_anchor(p), ball.global_position) < 7.5:
			close_non_carrier += 1
	_check(close_non_carrier <= 3, "Pitch stays de-crowded (<= 3 non-carrier anchors within 7.5m, got %d)" % close_non_carrier)

	# 2. human_team_defer_on_ball prevents autonomous HOME AI passing/shooting.
	var opp_ctrl := OpponentController.new()
	opp_ctrl.name = "HomeDeferTest"
	(w["holder"] as Node).add_child(opp_ctrl)
	opp_ctrl.set_team_side(MatchContext.TeamSide.HOME)
	opp_ctrl.set_ball(ball)
	opp_ctrl.set_match_context(ctx)
	opp_ctrl.set_team_coordinator(hc)
	opp_ctrl.human_team_defer_on_ball = true
	opp_ctrl.global_position = Vector3(0.0, 0.0, 0.0)
	ctx.set_slot_actor(MatchContext.TeamSide.HOME, 5, opp_ctrl)
	ball.mock_poss_actor = opp_ctrl
	ctx.update_context(0.05)
	hc.update_assignments()
	opp_ctrl.call("_process_coordinated_ai", 0.016, ball.global_position, Vector3.RIGHT, 0.4, away[5], 5.0, false)
	_check(opp_ctrl.get_intent_label() == &"DEFER_TO_HUMAN", "HOME AI defers on ball to human without passing (intent=%s)" % [opp_ctrl.get_intent_label()])
	(w["holder"] as Node).queue_free()
