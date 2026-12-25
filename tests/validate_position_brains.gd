extends SceneTree

const MATCH_CTX_SCRIPT: Script = preload("res://src/ai/team/match_context.gd")
const FORMATION_SCRIPT: Script = preload("res://src/ai/team/formation_data.gd")
const TEAM_COORD_SCRIPT: Script = preload("res://src/ai/team/team_coordinator.gd")
const UTILITY_SCRIPT: Script = preload("res://src/ai/team/utility_brain.gd")
const POSITION_BRAIN_SCRIPT: Script = preload("res://src/ai/team/brains/position_brain.gd")

var _failures: Array[String] = []
var _checks: int = 0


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
	_checks += 1
	if not cond:
		_failures.append(msg)
		push_error("FAIL: " + msg)
	else:
		print("[PASS] " + msg)


func _make_actor(parent: Node, actor_name: String, pos: Vector3) -> CharacterBody3D:
	var body := CharacterBody3D.new()
	body.name = actor_name
	parent.add_child(body)
	body.global_position = pos
	return body


func _make_ctx(parent: Node, half_extents: Vector2 = Vector2(52.5, 34.0)) -> Dictionary:
	var ball := MockBall.new()
	ball.name = "Ball"
	parent.add_child(ball)

	var ctx: Node = MATCH_CTX_SCRIPT.new()
	ctx.name = "MatchContext"
	ctx.set("pitch_half_extents", half_extents)
	ctx.set("goal_mouth_half_z", 3.66)
	parent.add_child(ctx)
	ctx.call("set_ball", ball)

	return {"ball": ball, "ctx": ctx}


func _run_all() -> void:
	_test_1_factory_mapping()
	_test_2_def_pressure_vs_fwd_attack()
	_test_3_mid_progressive_pass_and_triangle()
	_test_4_def_flat_line_and_goal_side_marking()
	_test_5_fwd_run_behind_and_stagger()
	_test_6_integration_helpers_and_backward_compat()

	print("")
	if _failures.is_empty():
		print("ALL %d POSITION BRAIN CHECKS PASSED." % _checks)
		quit(0)
	else:
		print("FAILED %d / %d POSITION BRAIN CHECKS:" % [_failures.size(), _checks])
		for f: String in _failures:
			print("  - " + f)
		quit(1)


func _test_1_factory_mapping() -> void:
	var b_def: RefCounted = POSITION_BRAIN_SCRIPT.call("for_line", &"DEF") as RefCounted
	var b_mid: RefCounted = POSITION_BRAIN_SCRIPT.call("for_line", &"MID") as RefCounted
	var b_fwd: RefCounted = POSITION_BRAIN_SCRIPT.call("for_line", &"FWD") as RefCounted
	var b_default: RefCounted = POSITION_BRAIN_SCRIPT.call("for_line", &"UNKNOWN") as RefCounted

	_check(b_def is DefenderBrain and b_def.call("get_brain_name") == &"DEF", "Factory maps &'DEF' to DefenderBrain")
	_check(b_mid is MidfielderBrain and b_mid.call("get_brain_name") == &"MID", "Factory maps &'MID' to MidfielderBrain")
	_check(b_fwd is ForwardBrain and b_fwd.call("get_brain_name") == &"FWD", "Factory maps &'FWD' to ForwardBrain")
	_check(b_default is MidfielderBrain, "Factory defaults unknown line to MidfielderBrain")


func _test_2_def_pressure_vs_fwd_attack() -> void:
	var root_node := Node3D.new()
	root.add_child(root_node)
	var setup: Dictionary = _make_ctx(root_node)
	var ball: MockBall = setup["ball"]
	var ctx: MatchContext = setup["ctx"]

	# Away team (side = 1) defends +52.5, attacks -52.5.
	var defender: CharacterBody3D = _make_actor(root_node, "AwayCB", Vector3(40.0, 0.0, 0.0))
	var mid_mate: CharacterBody3D = _make_actor(root_node, "AwayCM", Vector3(28.0, 0.0, -8.0))
	mid_mate.set_meta(&"slot_info", {"slot_name": &"LCM", "line": &"MID"})
	var presser: CharacterBody3D = _make_actor(root_node, "HomeST", Vector3(38.0, 0.0, 0.4))
	var opp_gk: CharacterBody3D = _make_actor(root_node, "HomeGK", Vector3(-50.0, 0.0, 0.0))

	ctx.register_player(defender, 1, false)
	ctx.register_player(mid_mate, 1, false)
	ctx.register_player(presser, -1, false)
	ctx.register_player(opp_gk, -1, true)
	ball.global_position = Vector3(40.0, 0.2, 0.0)
	ball.mock_poss_actor = defender
	ctx.update_context(0.05)

	var def_brain: PositionBrain = PositionBrain.for_line(&"DEF")
	var def_dec: Dictionary = def_brain.evaluate_with_ball(defender, ctx, {"slot_name": &"LCB", "line": &"DEF"})
	var def_action: StringName = def_dec.get("action", &"") as StringName
	_check(
		def_action == &"CLEAR" or def_action == &"PASS",
		"DefenderBrain under own-third pressure picks CLEAR or PASS (got %s)" % [def_action]
	)
	_check(
		def_dec.get("intent_label", &"") == &"DEF_CLEAR" or def_dec.get("intent_label", &"") == &"DEF_BUILDUP_PASS",
		"DefenderBrain emits DEF_CLEAR or DEF_BUILDUP_PASS intent (got %s)" % [def_dec.get("intent_label", &"")]
	)

	# Heavy close pressure (< 2.5m) with blocked pass lane -> CLEAR.
	mid_mate.global_position = Vector3(35.0, 0.0, 0.0)
	presser.global_position = Vector3(38.4, 0.0, 0.0)
	ctx.update_context(0.05)
	var clear_dec: Dictionary = def_brain.evaluate_with_ball(defender, ctx, {"slot_name": &"LCB", "line": &"DEF"})
	_check(
		clear_dec.get("action", &"") == &"CLEAR" and clear_dec.get("intent_label", &"") == &"DEF_CLEAR",
		"DefenderBrain under heavy close pressure picks CLEAR with DEF_CLEAR (got %s / %s)" % [clear_dec.get("action", &""), clear_dec.get("intent_label", &"")]
	)

	# ForwardBrain in attacking third (near -38.0 attacking -52.5) chooses SHOOT or DRIBBLE.
	var fwd: CharacterBody3D = _make_actor(root_node, "AwayST", Vector3(-38.0, 0.0, 1.5))
	var fwd_def: CharacterBody3D = _make_actor(root_node, "HomeCB", Vector3(-42.0, 0.0, 6.0))
	var root2 := Node3D.new()
	root.add_child(root2)
	var setup2: Dictionary = _make_ctx(root2)
	var ball2: MockBall = setup2["ball"]
	var ctx2: MatchContext = setup2["ctx"]
	var fwd2: CharacterBody3D = _make_actor(root2, "AwayST2", Vector3(-38.0, 0.0, 1.5))
	var home_cb2: CharacterBody3D = _make_actor(root2, "HomeCB2", Vector3(-42.0, 0.0, 6.0))
	var home_gk2: CharacterBody3D = _make_actor(root2, "HomeGK2", Vector3(-51.0, 0.0, 0.5))
	ctx2.register_player(fwd2, 1, false)
	ctx2.register_player(home_cb2, -1, false)
	ctx2.register_player(home_gk2, -1, true)
	ball2.global_position = Vector3(-38.0, 0.2, 1.5)
	ball2.mock_poss_actor = fwd2
	ctx2.update_context(0.05)

	var fwd_brain: PositionBrain = PositionBrain.for_line(&"FWD")
	var fwd_dec: Dictionary = fwd_brain.evaluate_with_ball(fwd2, ctx2, {"slot_name": &"ST", "line": &"FWD"})
	var fwd_action: StringName = fwd_dec.get("action", &"") as StringName
	_check(
		fwd_action == &"SHOOT" or fwd_action == &"DRIBBLE",
		"ForwardBrain in attacking third picks SHOOT or DRIBBLE (got %s)" % [fwd_action]
	)
	_check(fwd_action == &"SHOOT", "ForwardBrain with clear lane inside 24m picks SHOOT (got %s)" % [fwd_action])
	fwd.queue_free()
	fwd_def.queue_free()
	root_node.queue_free()
	root2.queue_free()


func _test_3_mid_progressive_pass_and_triangle() -> void:
	var root_node := Node3D.new()
	root.add_child(root_node)
	var setup: Dictionary = _make_ctx(root_node)
	var ball: MockBall = setup["ball"]
	var ctx: MatchContext = setup["ctx"]

	# Away MID at midfield (x=0, z=0), attacking -52.5.
	var mid_actor: CharacterBody3D = _make_actor(root_node, "AwayCM", Vector3(0.0, 0.0, 0.0))
	var fwd_mate: CharacterBody3D = _make_actor(root_node, "AwayST", Vector3(-12.0, 0.0, -3.5))
	fwd_mate.set_meta(&"slot_info", {"slot_name": &"LST", "line": &"FWD"})
	var def_mate: CharacterBody3D = _make_actor(root_node, "AwayCB", Vector3(12.0, 0.0, 2.0))
	def_mate.set_meta(&"slot_info", {"slot_name": &"LCB", "line": &"DEF"})
	var opp_blocker: CharacterBody3D = _make_actor(root_node, "HomeDM", Vector3(-2.0, 0.0, 3.0))

	ctx.register_player(mid_actor, 1, false)
	ctx.register_player(fwd_mate, 1, false)
	ctx.register_player(def_mate, 1, false)
	ctx.register_player(opp_blocker, -1, false)
	ball.global_position = Vector3(0.0, 0.2, 0.0)
	ball.mock_poss_actor = mid_actor
	ctx.update_context(0.05)

	var mid_brain: PositionBrain = PositionBrain.for_line(&"MID")
	var dec: Dictionary = mid_brain.evaluate_with_ball(mid_actor, ctx, {"slot_name": &"LCM", "line": &"MID"})
	_check(dec.get("action", &"") == &"PASS", "MidfielderBrain chooses PASS with open FWD option (got %s)" % [dec.get("action", &"")])
	_check(dec.get("target_actor", null) == fwd_mate, "MidfielderBrain targets progressive open FWD over back DEF")
	_check(dec.get("intent_label", &"") == &"MID_THROUGH_PASS", "MidfielderBrain emits MID_THROUGH_PASS intent (got %s)" % [dec.get("intent_label", &"")])

	# Off-ball open triangle: carrier at (12, 0, 0), CM base anchor near (0, 0, 0), defender blocks center pass lane.
	var coord: TeamCoordinator = TEAM_COORD_SCRIPT.new()
	coord.team_side = 1
	coord.formation = FormationData.FormationType.ELEVEN_442
	coord.auto_select_formation = false
	root_node.add_child(coord)
	coord.set_match_context(ctx)

	var carrier: CharacterBody3D = _make_actor(root_node, "CarrierCB", Vector3(12.0, 0.0, 0.0))
	ctx.register_player(carrier, 1, false)
	ball.global_position = Vector3(12.0, 0.2, 0.0)
	ball.mock_poss_actor = carrier
	ctx.update_context(0.05)
	coord.update_assignments()

	var base_anchor: Vector3 = coord.get_anchor(mid_actor)
	opp_blocker.global_position = base_anchor.lerp(carrier.global_position, 0.45)
	ctx.update_context(0.05)

	var offball: Dictionary = mid_brain.evaluate_off_ball(mid_actor, ctx, coord, {"slot_name": &"LCM", "line": &"MID"})
	var target_pos: Vector3 = offball.get("target_pos", base_anchor) as Vector3
	var shift_dist: float = PositionBrain.flat_dist(target_pos, base_anchor)
	var lane_dist_base: float = PositionBrain.point_to_segment_dist(opp_blocker.global_position, carrier.global_position, base_anchor)
	var lane_dist_chosen: float = PositionBrain.point_to_segment_dist(opp_blocker.global_position, carrier.global_position, target_pos)
	var sep_base: float = PositionBrain.flat_dist(base_anchor, opp_blocker.global_position)
	var sep_chosen: float = PositionBrain.flat_dist(target_pos, opp_blocker.global_position)
	_check(offball.get("intent_label", &"") == &"MID_OPEN_TRIANGLE", "Central MID in possession emits MID_OPEN_TRIANGLE")
	_check(
		shift_dist >= 3.0 and lane_dist_chosen > 1.1 and lane_dist_chosen > lane_dist_base + 1.0 and sep_chosen > sep_base,
		"MidfielderBrain moves off blocked center anchor to open triangle lane (shift=%.2f, lane %.2f -> %.2f, sep %.2f -> %.2f)" % [shift_dist, lane_dist_base, lane_dist_chosen, sep_base, sep_chosen]
	)
	root_node.queue_free()


func _test_4_def_flat_line_and_goal_side_marking() -> void:
	var root_node := Node3D.new()
	root.add_child(root_node)
	var setup: Dictionary = _make_ctx(root_node)
	var ball: MockBall = setup["ball"]
	var ctx: MatchContext = setup["ctx"]

	var coord: TeamCoordinator = TEAM_COORD_SCRIPT.new()
	coord.team_side = 1
	coord.formation = FormationData.FormationType.ELEVEN_442
	coord.auto_select_formation = false
	root_node.add_child(coord)
	coord.set_match_context(ctx)

	# Register full 10 away outfielders so slots match ELEVEN_442 indices: 0=LB, 1=LCB, 2=RCB, 3=RB.
	var away_actors: Array[CharacterBody3D] = []
	for i: int in range(10):
		var a: CharacterBody3D = _make_actor(root_node, "Away_%d" % i, Vector3(28.0, 0.0, float(i - 5) * 4.0))
		ctx.register_player(a, 1, false)
		away_actors.append(a)

	var opp_carrier: CharacterBody3D = _make_actor(root_node, "HomeCM", Vector3(14.0, 0.0, 0.0))
	var opp_st_l: CharacterBody3D = _make_actor(root_node, "HomeST_L", Vector3(31.0, 0.0, -7.0))
	var opp_st_r: CharacterBody3D = _make_actor(root_node, "HomeST_R", Vector3(30.5, 0.0, 7.0))
	ctx.register_player(opp_carrier, -1, false)
	ctx.register_player(opp_st_l, -1, false)
	ctx.register_player(opp_st_r, -1, false)

	ball.global_position = Vector3(14.0, 0.2, 0.0)
	ball.mock_poss_actor = opp_carrier
	ctx.update_context(0.05)
	coord.update_assignments()

	var def_brain: PositionBrain = PositionBrain.for_line(&"DEF")
	var lcb: CharacterBody3D = away_actors[1]
	var rcb: CharacterBody3D = away_actors[2]
	var lcb_info: Dictionary = coord.get_slot_info(lcb)
	var rcb_info: Dictionary = coord.get_slot_info(rcb)

	var lcb_dec: Dictionary = def_brain.evaluate_off_ball(lcb, ctx, coord, lcb_info)
	var rcb_dec: Dictionary = def_brain.evaluate_off_ball(rcb, ctx, coord, rcb_info)
	var lcb_pos: Vector3 = lcb_dec["target_pos"] as Vector3
	var rcb_pos: Vector3 = rcb_dec["target_pos"] as Vector3

	_check(
		absf(lcb_pos.x - rcb_pos.x) <= 2.0,
		"DefenderBrain keeps flat back-4 CB line within +/-2.0m (LCB x=%.2f, RCB x=%.2f)" % [lcb_pos.x, rcb_pos.x]
	)

	var lcb_mark: CharacterBody3D = coord.get_mark_target(lcb)
	if is_instance_valid(lcb_mark):
		var own_goal_x: float = ctx.get_defend_goal_x(1)
		_check(
			absf(lcb_pos.x - own_goal_x) < absf(lcb_mark.global_position.x - own_goal_x),
			"DefenderBrain marks strictly goal-side of attacker (def x=%.2f, att x=%.2f, goal x=%.2f)" % [lcb_pos.x, lcb_mark.global_position.x, own_goal_x]
		)
	else:
		_check(
			absf(lcb_pos.x - ctx.get_defend_goal_x(1)) < absf(opp_st_l.global_position.x - ctx.get_defend_goal_x(1)),
			"DefenderBrain line holds strictly goal-side of deepest opposing attacker"
		)

	# Own-third danger recovery forces sprint band.
	ball.global_position = Vector3(36.0, 0.2, 2.0)
	opp_carrier.global_position = Vector3(36.0, 0.0, 2.0)
	lcb.global_position = Vector3(26.0, 0.0, -5.0)
	ctx.update_context(0.05)
	coord.update_assignments()
	var danger_dec: Dictionary = def_brain.evaluate_off_ball(lcb, ctx, coord, lcb_info)
	_check(
		danger_dec.get("desired_band", &"") == &"sprint",
		"DefenderBrain sprints in box-danger recovery when ball enters own third (got %s)" % [danger_dec.get("desired_band", &"")]
	)
	root_node.queue_free()


func _test_5_fwd_run_behind_and_stagger() -> void:
	var root_node := Node3D.new()
	root.add_child(root_node)
	var setup: Dictionary = _make_ctx(root_node)
	var ball: MockBall = setup["ball"]
	var ctx: MatchContext = setup["ctx"]

	var coord: TeamCoordinator = TEAM_COORD_SCRIPT.new()
	coord.team_side = 1
	coord.formation = FormationData.FormationType.ELEVEN_442
	coord.auto_select_formation = false
	root_node.add_child(coord)
	coord.set_match_context(ctx)

	var carrier_mid: CharacterBody3D = _make_actor(root_node, "AwayCM", Vector3(0.0, 0.0, 0.0))
	var lst: CharacterBody3D = _make_actor(root_node, "AwayLST", Vector3(-18.0, 0.0, -8.0))
	var rst: CharacterBody3D = _make_actor(root_node, "AwayRST", Vector3(-18.0, 0.0, 8.0))
	var home_cb: CharacterBody3D = _make_actor(root_node, "HomeCB", Vector3(-28.0, 0.0, 0.0))

	ctx.register_player(carrier_mid, 1, false)
	ctx.register_player(lst, 1, false)
	ctx.register_player(rst, 1, false)
	ctx.register_player(home_cb, -1, false)
	ball.global_position = Vector3(0.0, 0.2, 0.0)
	ball.mock_poss_actor = carrier_mid
	ctx.update_context(0.05)
	coord.update_assignments()

	var fwd_brain: PositionBrain = PositionBrain.for_line(&"FWD")
	var lst_dec: Dictionary = fwd_brain.evaluate_off_ball(lst, ctx, coord, {"slot_name": &"LST", "line": &"FWD"})
	var rst_dec: Dictionary = fwd_brain.evaluate_off_ball(rst, ctx, coord, {"slot_name": &"RST", "line": &"FWD"})
	var solo_dec: Dictionary = fwd_brain.evaluate_off_ball(rst, ctx, coord, {"slot_name": &"ST", "line": &"FWD"})

	var lst_pos: Vector3 = lst_dec["target_pos"] as Vector3
	var rst_pos: Vector3 = rst_dec["target_pos"] as Vector3
	var solo_pos: Vector3 = solo_dec["target_pos"] as Vector3

	_check(
		lst_dec.get("intent_label", &"") == &"FWD_LINK_DROP" and rst_dec.get("intent_label", &"") == &"FWD_STRETCH_LINE",
		"ForwardBrain staggers LST/RST intents (got %s / %s)" % [lst_dec.get("intent_label", &""), rst_dec.get("intent_label", &"")]
	)
	_check(
		lst_pos.x > home_cb.global_position.x and rst_pos.x < home_cb.global_position.x,
		"ForwardBrain places LST short of opp line and RST in behind (line=%.2f, LST=%.2f, RST=%.2f)" % [home_cb.global_position.x, lst_pos.x, rst_pos.x]
	)
	_check(
		solo_pos.x < home_cb.global_position.x - 1.5 and solo_dec.get("intent_label", &"") == &"FWD_RUN_BEHIND",
		"ForwardBrain solo ST runs in behind opposing defensive line (line=%.2f, target=%.2f)" % [home_cb.global_position.x, solo_pos.x]
	)

	# High press trap in attacking half.
	ball.global_position = Vector3(-24.0, 0.2, 5.0)
	ball.mock_poss_actor = home_cb
	ctx.update_context(0.05)
	var press_dec: Dictionary = fwd_brain.evaluate_off_ball(rst, ctx, coord, {"slot_name": &"RST", "line": &"FWD"})
	_check(
		float(press_dec.get("press_aggression", 0.0)) >= 1.25 and press_dec.get("intent_label", &"") == &"FWD_HIGH_PRESS",
		"ForwardBrain triggers high press in attacking half (aggression=%.2f, intent=%s)" % [float(press_dec.get("press_aggression", 0.0)), press_dec.get("intent_label", &"")]
	)
	root_node.queue_free()


func _test_6_integration_helpers_and_backward_compat() -> void:
	var root_node := Node3D.new()
	root.add_child(root_node)
	var setup: Dictionary = _make_ctx(root_node)
	var ball: MockBall = setup["ball"]
	var ctx: MatchContext = setup["ctx"]

	var coord: TeamCoordinator = TEAM_COORD_SCRIPT.new()
	coord.team_side = 1
	coord.formation = FormationData.FormationType.ELEVEN_442
	coord.auto_select_formation = false
	root_node.add_child(coord)
	coord.set_match_context(ctx)

	var actor := OpponentController.new()
	actor.name = "TestOpp"
	root_node.add_child(actor)
	actor.set_team_side(1)
	actor.set_match_context(ctx)
	actor.set_team_coordinator(coord)
	ctx.register_player(actor, 1, false)
	ball.global_position = Vector3(10.0, 0.2, 0.0)
	ctx.update_context(0.05)
	coord.update_assignments()

	var slot_info: Dictionary = coord.get_slot_info(actor)
	_check(not slot_info.is_empty() and slot_info.has("line") and slot_info.has("slot_name"), "TeamCoordinator.get_slot_info returns valid slot dictionary")
	_check(coord.get_brain_line(actor) == &"DEF", "TeamCoordinator.get_brain_line maps slot 0 (LB) to &'DEF'")
	_check(actor.get_brain_name() == &"DEF", "OpponentController.get_brain_name exposes active brain line")
	_check(actor.get_last_decision() is Dictionary, "OpponentController.get_last_decision returns Dictionary")

	# Backward-compatible UtilityBrain.evaluate with and without line_hint.
	var old_dec: Dictionary = UTILITY_SCRIPT.call("evaluate", actor, ctx, &"") as Dictionary
	var hint_dec: Dictionary = UTILITY_SCRIPT.call("evaluate", actor, ctx, &"", &"DEF") as Dictionary
	_check(old_dec.has("action") and old_dec.has("score"), "UtilityBrain.evaluate 3-arg call remains backward compatible")
	_check(hint_dec.has("intent_label") and str(hint_dec["intent_label"]).begins_with("DEF_"), "UtilityBrain.evaluate 4-arg line_hint delegates to PositionBrain")
	root_node.queue_free()
