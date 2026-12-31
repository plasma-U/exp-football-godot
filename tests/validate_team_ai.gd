extends SceneTree

const MATCH_CTX_SCRIPT: Script = preload("res://src/ai/team/match_context.gd")
const FORMATION_SCRIPT: Script = preload("res://src/ai/team/formation_data.gd")
const TEAM_COORD_SCRIPT: Script = preload("res://src/ai/team/team_coordinator.gd")
const UTILITY_SCRIPT: Script = preload("res://src/ai/team/utility_brain.gd")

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


func _flat_dist(a: Vector3, b: Vector3) -> float:
	var dx: float = a.x - b.x
	var dz: float = a.z - b.z
	return sqrt(dx * dx + dz * dz)


func _make_actor(parent: Node, actor_name: String, pos: Vector3) -> CharacterBody3D:
	var body := CharacterBody3D.new()
	body.name = actor_name
	parent.add_child(body)
	body.global_position = pos
	return body


func _run_all() -> void:
	var holder := Node3D.new()
	holder.name = "TeamAITestRoot"
	root.add_child(holder)

	_test_formation_data()
	_test_match_context(holder)
	_test_team_coordinator_1v1(holder)
	_test_team_coordinator_11v11(holder)
	_test_utility_brain(holder)

	await _test_live_1v1_gk_kickoff()

	holder.queue_free()
	print("validate_team_ai summary: %d checks, %d failures" % [_checks, _failures.size()])
	if _failures.is_empty():
		quit(0)
	else:
		quit(1)


func _test_formation_data() -> void:
	_check(
		FormationData.get_default_formation_for_count(1) == FormationData.FormationType.ONE_PLUS_GK
		and FormationData.get_default_formation_for_count(4) == FormationData.FormationType.FIVE_A_SIDE
		and FormationData.get_default_formation_for_count(6) == FormationData.FormationType.SEVEN_A_SIDE
		and FormationData.get_default_formation_for_count(10) == FormationData.FormationType.ELEVEN_442,
		"FormationData maps player counts to expected defaults (11v11 = ELEVEN_442)"
	)

	var slots: Array[Dictionary] = FormationData.get_slots(FormationData.FormationType.ELEVEN_442)
	_check(slots.size() == 10, "ELEVEN_442 has 10 outfield slots (got %d)" % slots.size())

	var extents := Vector2(20.0, 12.5)
	var home_anchors: Array[Vector3] = []
	var away_anchors: Array[Vector3] = []
	var in_bounds: bool = true
	var mirrored_ok: bool = true
	var min_pair_dist: float = INF

	for i: int in range(slots.size()):
		var h: Vector3 = FormationData.get_dynamic_anchor(MatchContext.TeamSide.HOME, i, FormationData.FormationType.ELEVEN_442, Vector3.ZERO, false, extents)
		var a: Vector3 = FormationData.get_dynamic_anchor(MatchContext.TeamSide.AWAY, i, FormationData.FormationType.ELEVEN_442, Vector3.ZERO, false, extents)
		home_anchors.append(h)
		away_anchors.append(a)
		if absf(h.x) > extents.x - 1.59 or absf(h.z) > extents.y - 1.59:
			in_bounds = false
		if absf(h.x + a.x) > 0.01 or absf(h.z + a.z) > 0.01:
			mirrored_ok = false

	for i: int in range(home_anchors.size()):
		for j: int in range(i + 1, home_anchors.size()):
			min_pair_dist = minf(min_pair_dist, _flat_dist(home_anchors[i], home_anchors[j]))

	_check(in_bounds, "ELEVEN_442 anchors stay inside pitch bounds")
	_check(mirrored_ok, "ELEVEN_442 mirrors symmetrically between HOME and AWAY")
	_check(min_pair_dist >= 2.5, "ELEVEN_442 has 10 distinct non-overlapping slots (min_dist=%.2fm)" % min_pair_dist)

	var atk_st: Vector3 = FormationData.get_dynamic_anchor(MatchContext.TeamSide.HOME, 8, FormationData.FormationType.ELEVEN_442, Vector3.ZERO, true, extents)
	var def_st: Vector3 = FormationData.get_dynamic_anchor(MatchContext.TeamSide.HOME, 8, FormationData.FormationType.ELEVEN_442, Vector3.ZERO, false, extents)
	_check(atk_st.x > def_st.x + 3.0, "HOME attacker anchor shifts forward in attack (atk_x=%.2f > def_x=%.2f)" % [atk_st.x, def_st.x])

	var atk_lm: Vector3 = FormationData.get_dynamic_anchor(MatchContext.TeamSide.HOME, 4, FormationData.FormationType.ELEVEN_442, Vector3.ZERO, true, extents)
	var def_lm: Vector3 = FormationData.get_dynamic_anchor(MatchContext.TeamSide.HOME, 4, FormationData.FormationType.ELEVEN_442, Vector3.ZERO, false, extents)
	_check(absf(def_lm.z) < absf(atk_lm.z), "ELEVEN_442 compacts laterally out of possession (|def_z|=%.2f < |atk_z|=%.2f)" % [absf(def_lm.z), absf(atk_lm.z)])


func _test_match_context(parent: Node) -> void:
	var ctx := MatchContext.new()
	parent.add_child(ctx)
	var ball := MockBall.new()
	ball.freeze = true
	parent.add_child(ball)
	ctx.set_ball(ball)

	var h_gk: CharacterBody3D = _make_actor(parent, "MC_HGK", Vector3(-18.6, 0.0, 0.0))
	var h_att: CharacterBody3D = _make_actor(parent, "MC_HATT", Vector3(0.0, 0.0, 0.0))
	var a_gk: CharacterBody3D = _make_actor(parent, "MC_AGK", Vector3(18.6, 0.0, 0.0))
	var a_att: CharacterBody3D = _make_actor(parent, "MC_AATT", Vector3(6.0, 0.0, 0.0))
	ctx.register_player(h_gk, MatchContext.TeamSide.HOME, true)
	ctx.register_player(h_att, MatchContext.TeamSide.HOME, false)
	ctx.register_player(a_gk, MatchContext.TeamSide.AWAY, true)
	ctx.register_player(a_att, MatchContext.TeamSide.AWAY, false)

	# 1.9m sprint dribble carrier hysteresis -> HOME
	ball.global_position = Vector3(1.9, 0.2, 0.0)
	ball.linear_velocity = Vector3(7.0, 0.0, 0.0)
	ball.mock_last_touch_actor = h_att
	ball.mock_last_touch_age = 0.25
	ctx.update_context(1.0 / 60.0)
	_check(ctx.possession == MatchContext.TeamPossession.HOME and ctx.carrier == h_att, "MatchContext keeps HOME carrier during 1.9m sprint dribble push")

	# AWAY possession via GK hold
	ball.mock_held_by_gk = true
	ball.mock_gk_holder = a_gk
	ctx.update_context(1.0 / 60.0)
	_check(ctx.possession == MatchContext.TeamPossession.AWAY and ctx.carrier == a_gk, "MatchContext detects AWAY possession when AwayGK holds ball")

	# LOOSE possession on fast ball moving away
	ball.mock_held_by_gk = false
	ball.mock_gk_holder = null
	ball.global_position = Vector3(2.5, 0.2, 0.0)
	ball.linear_velocity = Vector3(14.0, 0.0, 0.0)
	ball.mock_last_touch_actor = h_att
	ball.mock_last_touch_age = 0.10
	ctx.update_context(1.0 / 60.0)
	_check(ctx.possession == MatchContext.TeamPossession.LOOSE and ctx.carrier == null, "MatchContext detects LOOSE on fast kick moving away (>8.5 m/s)")

	# Friction-aware prediction (5.0 m/s grounded stops well before 10m in 2.0s)
	ball.global_position = Vector3(-5.0, 0.2, 0.0)
	ball.linear_velocity = Vector3(5.0, 0.0, 0.0)
	ball.mock_last_touch_actor = null
	ball.mock_poss_actor = null
	ctx.update_context(1.0 / 60.0)
	var rest_dx: float = ctx.ball_rest_pos.x - ball.global_position.x
	var p_half: Vector3 = ctx.ball_pos_at(0.5)
	_check(p_half.x > ball.global_position.x and rest_dx > 2.5 and rest_dx < 7.0, "MatchContext predicts friction-aware ball trajectory (rest_dx=%.2fm)" % rest_dx)

	# Intercept ETA picks closer actor
	h_att.global_position = Vector3(-2.0, 0.0, 0.0)
	a_att.global_position = Vector3(10.0, 0.0, 0.0)
	ctx.update_context(1.0 / 60.0)
	_check(ctx.get_intercept_eta(h_att) < ctx.get_intercept_eta(a_att), "MatchContext intercept ETA favors closer actor")

	ctx.queue_free()
	ball.queue_free()
	h_gk.queue_free()
	h_att.queue_free()
	a_gk.queue_free()
	a_att.queue_free()


func _test_team_coordinator_1v1(parent: Node) -> void:
	var ctx := MatchContext.new()
	parent.add_child(ctx)
	var ball := MockBall.new()
	ball.freeze = true
	parent.add_child(ball)
	ctx.set_ball(ball)

	var h_gk: CharacterBody3D = _make_actor(parent, "C1_HGK", Vector3(-18.6, 0.0, 0.0))
	var h_att: CharacterBody3D = _make_actor(parent, "C1_HATT", Vector3(-4.0, 0.0, 0.0))
	var a_gk: CharacterBody3D = _make_actor(parent, "C1_AGK", Vector3(18.6, 0.0, 0.0))
	var a_att: CharacterBody3D = _make_actor(parent, "C1_AATT", Vector3(4.0, 0.0, 0.0))
	ctx.register_player(h_gk, MatchContext.TeamSide.HOME, true)
	ctx.register_player(h_att, MatchContext.TeamSide.HOME, false)
	ctx.register_player(a_gk, MatchContext.TeamSide.AWAY, true)
	ctx.register_player(a_att, MatchContext.TeamSide.AWAY, false)

	var coord := TeamCoordinator.new()
	coord.team_side = MatchContext.TeamSide.AWAY
	coord.set_match_context(ctx)
	parent.add_child(coord)

	ball.global_position = Vector3(0.0, 0.2, 0.0)
	ball.linear_velocity = Vector3.ZERO
	ctx.update_context(1.0 / 60.0)
	coord.update_assignments()
	_check(coord.get_effective_formation() == FormationData.FormationType.ONE_PLUS_GK, "1+GK auto-selects ONE_PLUS_GK formation")
	_check(coord.get_role(a_att) == TeamCoordinator.TacticalRole.CONTEST_LOOSE, "1+GK loose ball assigns CONTEST_LOOSE to single outfielder")

	ball.mock_held_by_gk = true
	ball.mock_gk_holder = a_gk
	ctx.update_context(1.0 / 60.0)
	coord.update_assignments()
	_check(coord.get_role(a_att) == TeamCoordinator.TacticalRole.SUPPORT_GK_BUILDUP, "1+GK own GK hold assigns SUPPORT_GK_BUILDUP")

	coord.queue_free()
	ctx.queue_free()
	ball.queue_free()
	h_gk.queue_free()
	h_att.queue_free()
	a_gk.queue_free()
	a_att.queue_free()


func _count_roles(coord: TeamCoordinator, roster: Array[CharacterBody3D]) -> Dictionary:
	var counts: Dictionary = {}
	for p: CharacterBody3D in roster:
		var r: StringName = coord.get_role_name(p)
		counts[r] = int(counts.get(r, 0)) + 1
	return counts


func _test_team_coordinator_11v11(parent: Node) -> void:
	var ctx := MatchContext.new()
	parent.add_child(ctx)
	var ball := MockBall.new()
	ball.freeze = true
	parent.add_child(ball)
	ctx.set_ball(ball)

	var h_gk: CharacterBody3D = _make_actor(parent, "C11_HGK", Vector3(-18.6, 0.0, 0.0))
	var a_gk: CharacterBody3D = _make_actor(parent, "C11_AGK", Vector3(18.6, 0.0, 0.0))
	ctx.register_player(h_gk, MatchContext.TeamSide.HOME, true)
	ctx.register_player(a_gk, MatchContext.TeamSide.AWAY, true)

	var home_list: Array[CharacterBody3D] = []
	var away_list: Array[CharacterBody3D] = []
	for i: int in range(10):
		var h_pos: Vector3 = FormationData.get_dynamic_anchor(MatchContext.TeamSide.HOME, i, FormationData.FormationType.ELEVEN_442, Vector3.ZERO, false, ctx.pitch_half_extents)
		var a_pos: Vector3 = FormationData.get_dynamic_anchor(MatchContext.TeamSide.AWAY, i, FormationData.FormationType.ELEVEN_442, Vector3.ZERO, false, ctx.pitch_half_extents)
		var hp: CharacterBody3D = _make_actor(parent, "H_%d" % i, h_pos)
		var ap: CharacterBody3D = _make_actor(parent, "A_%d" % i, a_pos)
		ctx.register_player(hp, MatchContext.TeamSide.HOME, false)
		ctx.register_player(ap, MatchContext.TeamSide.AWAY, false)
		home_list.append(hp)
		away_list.append(ap)

	var away_coord := TeamCoordinator.new()
	away_coord.team_side = MatchContext.TeamSide.AWAY
	away_coord.set_match_context(ctx)
	parent.add_child(away_coord)

	# Default 11v11 formation is ELEVEN_442
	_check(away_coord.get_effective_formation() == FormationData.FormationType.ELEVEN_442, "11v11 default formation is ELEVEN_442")

	# Attacking state: 1 BALL_CARRIER
	ball.global_position = away_list[9].global_position + Vector3(-0.5, 0.2, 0.0)
	ball.mock_last_touch_actor = away_list[9]
	ball.mock_last_touch_age = 0.1
	ctx.update_context(1.0 / 60.0)
	away_coord.update_assignments()
	var atk_counts: Dictionary = _count_roles(away_coord, away_list)
	_check(int(atk_counts.get(&"BALL_CARRIER", 0)) == 1 and int(atk_counts.get(&"SUPPORT_SHORT", 0)) == 1, "11v11 attack assigns exactly 1 BALL_CARRIER and 1 SUPPORT_SHORT (counts=%s)" % str(atk_counts))

	# Loose ball state: 1 CONTEST_LOOSE
	ball.global_position = Vector3(0.0, 0.2, 0.0)
	ball.linear_velocity = Vector3.ZERO
	ball.mock_last_touch_actor = null
	ball.mock_poss_actor = null
	ctx.update_context(1.0 / 60.0)
	away_coord.update_assignments()
	var loose_counts: Dictionary = _count_roles(away_coord, away_list)
	_check(int(loose_counts.get(&"CONTEST_LOOSE", 0)) == 1, "11v11 loose ball assigns exactly 1 CONTEST_LOOSE (counts=%s)" % str(loose_counts))

	# Defending state: 1 PRESSER + 1 COVER + 8 ZONE_MARK
	ball.global_position = home_list[8].global_position + Vector3(0.5, 0.2, 0.0)
	ball.mock_last_touch_actor = home_list[8]
	ball.mock_last_touch_age = 0.1
	ctx.update_context(1.0 / 60.0)
	away_coord.update_assignments()
	var def_counts: Dictionary = _count_roles(away_coord, away_list)
	_check(
		int(def_counts.get(&"PRESSER", 0)) == 1
		and int(def_counts.get(&"COVER", 0)) == 1
		and int(def_counts.get(&"ZONE_MARK", 0)) == 8,
		"11v11 defense assigns 1 PRESSER + 1 COVER + 8 ZONE_MARK (counts=%s)" % str(def_counts)
	)

	away_coord.queue_free()
	ctx.queue_free()
	ball.queue_free()
	h_gk.queue_free()
	a_gk.queue_free()
	for p: CharacterBody3D in home_list:
		p.queue_free()
	for p: CharacterBody3D in away_list:
		p.queue_free()


func _test_utility_brain(parent: Node) -> void:
	var ctx := MatchContext.new()
	parent.add_child(ctx)
	var ball := MockBall.new()
	ball.freeze = true
	parent.add_child(ball)
	ctx.set_ball(ball)

	var h_gk: CharacterBody3D = _make_actor(parent, "UB_HGK", Vector3(-18.6, 0.0, 0.0))
	var a_gk: CharacterBody3D = _make_actor(parent, "UB_AGK", Vector3(18.6, 0.0, 0.0))
	var carrier: CharacterBody3D = _make_actor(parent, "UB_CARRIER", Vector3(8.0, 0.0, 0.0))
	var mate: CharacterBody3D = _make_actor(parent, "UB_MATE", Vector3(11.0, 0.0, 6.0))
	var blocker: CharacterBody3D = _make_actor(parent, "UB_BLOCK", Vector3(14.0, 0.0, 0.0))
	ctx.register_player(h_gk, MatchContext.TeamSide.HOME, true)
	ctx.register_player(a_gk, MatchContext.TeamSide.AWAY, true)
	ctx.register_player(carrier, MatchContext.TeamSide.HOME, false)
	ctx.register_player(mate, MatchContext.TeamSide.HOME, false)
	ctx.register_player(blocker, MatchContext.TeamSide.AWAY, false)

	# 1. Open scoring range -> SHOOT
	blocker.global_position = Vector3(-10.0, 0.0, -8.0)
	carrier.global_position = Vector3(10.0, 0.0, 0.0)
	ball.global_position = Vector3(10.5, 0.2, 0.0)
	ctx.update_context(1.0 / 60.0)
	var shoot_dec: Dictionary = UtilityBrain.evaluate(carrier, ctx)
	_check(shoot_dec["action"] == &"SHOOT" and not bool(shoot_dec["is_lob"]), "UtilityBrain picks SHOOT in open scoring range (action=%s)" % str(shoot_dec["action"]))

	# 2. Rushed GK (>4.0m off line) -> SHOOT with is_lob = true
	a_gk.global_position = Vector3(13.5, 0.0, 0.0)
	ctx.update_context(1.0 / 60.0)
	var lob_dec: Dictionary = UtilityBrain.evaluate(carrier, ctx)
	_check(lob_dec["action"] == &"SHOOT" and bool(lob_dec["is_lob"]), "UtilityBrain picks chip lob (is_lob=true) vs rushed-out GK (action=%s, lob=%s)" % [str(lob_dec["action"]), str(lob_dec["is_lob"])])

	# 3. Blocked shooting lane with open onside forward teammate -> PASS
	a_gk.global_position = Vector3(18.6, 0.0, 0.0)
	carrier.global_position = Vector3(2.0, 0.0, 0.0)
	ball.global_position = Vector3(2.5, 0.2, 0.0)
	blocker.global_position = Vector3(5.0, 0.0, -0.2)
	var far_def: CharacterBody3D = _make_actor(parent, "UB_FARDEF", Vector3(12.5, 0.0, -4.5))
	ctx.register_player(far_def, MatchContext.TeamSide.AWAY, false)
	mate.global_position = Vector3(11.0, 0.0, 5.5)
	ctx.update_context(1.0 / 60.0)
	var pass_dec: Dictionary = UtilityBrain.evaluate(carrier, ctx)
	_check(pass_dec["action"] == &"PASS" and pass_dec["target_actor"] == mate, "UtilityBrain picks PASS to open forward teammate when lane blocked (action=%s, score=%.2f)" % [str(pass_dec["action"]), float(pass_dec["score"])])
	ctx.unregister_player(far_def)
	far_def.queue_free()

	# 4. Open space far from goal -> DRIBBLE with use_sprint = true
	ctx.unregister_player(mate)
	carrier.global_position = Vector3(-12.0, 0.0, 0.0)
	ball.global_position = Vector3(-11.5, 0.2, 0.0)
	blocker.global_position = Vector3(4.0, 0.0, -5.0)
	ctx.update_context(1.0 / 60.0)
	var drib_dec: Dictionary = UtilityBrain.evaluate(carrier, ctx)
	_check(drib_dec["action"] == &"DRIBBLE" and bool(drib_dec["use_sprint"]), "UtilityBrain picks DRIBBLE with use_sprint=true in open space (action=%s, sprint=%s)" % [str(drib_dec["action"]), str(drib_dec["use_sprint"])])

	ctx.queue_free()
	ball.queue_free()
	h_gk.queue_free()
	a_gk.queue_free()
	carrier.queue_free()
	mate.queue_free()
	blocker.queue_free()


func _test_live_1v1_gk_kickoff() -> void:
	var packed := load("res://tests/test_1v1_gk.tscn") as PackedScene
	_check(packed != null, "Loaded live scene res://tests/test_1v1_gk.tscn")
	if packed == null:
		return

	var scene_root := packed.instantiate() as Node3D
	root.add_child(scene_root)
	for _i: int in range(4):
		await physics_frame

	var match_ctrl := scene_root.get_node_or_null("Match1v1Controller") as Match1v1Controller
	var player := scene_root.get_node_or_null("Player") as CharacterBody3D
	var opp := scene_root.get_node_or_null("Opponent") as OpponentController
	var home_gk := scene_root.get_node_or_null("HomeGK") as GoalkeeperController
	var ball := scene_root.get_node_or_null("Ball") as RigidBody3D

	_check(match_ctrl != null and match_ctrl.get_match_context() != null and match_ctrl.get_away_coordinator() != null, "Match1v1Controller wired MatchContext and AwayCoordinator")
	if match_ctrl == null or player == null or opp == null or home_gk == null or ball == null:
		scene_root.queue_free()
		return

	# Place Player idle & backed off so Opponent wins kickoff loose ball and attacks Home goal.
	player.set("spawn_position", Vector3(-12.0, 0.0, 7.5))
	player.set("spawn_yaw_rad", 0.0)
	player.call("reset_to_start")
	player.velocity = Vector3.ZERO
	opp.spawn_position = Vector3(6.0, 0.0, 0.0)
	opp.spawn_yaw_rad = PI
	opp.set_ai_enabled(true)
	opp.reset_to_start()
	opp.velocity = Vector3.ZERO
	home_gk.reset_to_start()
	home_gk.set_ai_enabled(true)
	ball.call("request_serve", Vector3(0.0, 0.2, 0.0), Vector3.ZERO, Vector3.ZERO, false)

	var stats: Dictionary = {
		"chase_seen": false,
		"dribble_seen": false,
		"crossed_midfield": false,
		"shot_seen": false,
		"premature_dive": false,
		"home_gk_dived": false,
		"max_yaw_step": 0.0,
		"prev_yaw": opp.rotation.y,
	}
	home_gk.connect(&"gk_dive_started", func(_side: StringName, _is_high: bool, _target: Vector3) -> void:
		stats["home_gk_dived"] = true
		if ball.global_position.x > -2.0 or not bool(stats["shot_seen"]):
			stats["premature_dive"] = true
	)

	for _i: int in range(360): # 6.0 s
		await physics_frame
		var st: OpponentController.AIState = opp.get_ai_state()
		if st == OpponentController.AIState.CHASE_LOOSE:
			stats["chase_seen"] = true
		elif st == OpponentController.AIState.ATTACK_DRIBBLE:
			stats["dribble_seen"] = true
		elif st == OpponentController.AIState.ATTACK_SHOOT:
			stats["shot_seen"] = true
		if ball.global_position.x < -1.0:
			stats["crossed_midfield"] = true
		if ball.linear_velocity.x < -10.0 and ball.global_position.x < 4.0:
			stats["shot_seen"] = true
		var cur_yaw: float = opp.rotation.y
		var y_step: float = absf(angle_difference(float(stats["prev_yaw"]), cur_yaw))
		stats["prev_yaw"] = cur_yaw
		if st != OpponentController.AIState.TACKLE_LUNGE:
			stats["max_yaw_step"] = maxf(float(stats["max_yaw_step"]), y_step)
		if bool(stats["shot_seen"]) and ball.linear_velocity.x < -10.0:
			break

	_check(bool(stats["chase_seen"]), "Live 1v1+GK: Opponent immediately enters CHASE_LOOSE on idle kickoff")
	_check(bool(stats["dribble_seen"]) and bool(stats["crossed_midfield"]), "Live 1v1+GK: Opponent dribbles into Home's half (dribble=%s, mid=%s)" % [str(stats["dribble_seen"]), str(stats["crossed_midfield"])])
	_check(bool(stats["shot_seen"]), "Live 1v1+GK: Opponent fires a shot on goal within 6.0s")
	_check(not bool(stats["premature_dive"]), "Live 1v1+GK: HomeGK performs 0 premature dives during midfield approach (dived=%s)" % str(stats["home_gk_dived"]))
	_check(float(stats["max_yaw_step"]) <= 0.16, "Live 1v1+GK: Opponent yaw step stays bounded <= 0.16 (got %.4f)" % float(stats["max_yaw_step"]))

	scene_root.queue_free()
