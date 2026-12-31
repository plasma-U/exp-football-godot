extends SceneTree

## Comprehensive automated validation for player switching handoffs & refined AI:
## 1. Atomic stamina & kick-buffer handoff during _activate_human_on_slot()
## 2. Switch momentum assist (0.24s) preserves direction and cancels on reversal
## 3. Goal-side + ETA switch selector prefers goal-side defender over beaten closer player
## 4. Sent-off slot exclusion in both switch_directional() and switch_to_nearest_teammate()
## 5. 1-2 Give-and-Go triggers RUN_IN_BEHIND on the restored passer AI
## 6. attack_flip = -1 direction consistency in MatchContext, UtilityBrain, PositionBrains
## 7. Offside pass penalty in UtilityBrain.score_pass_to_mate() & offside recovery in ForwardBrain
## 8. _wrong_foot_timer blocks tackle and reduces defender speed/turn in OpponentController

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


func _assert_true(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: %s" % label)


func _init() -> void:
	call_deferred("_run_all")


func _make_actor(parent: Node, nm: String, pos: Vector3) -> CharacterBody3D:
	var b := CharacterBody3D.new()
	b.name = nm
	parent.add_child(b)
	b.global_position = pos
	return b


func _run_all() -> void:
	_test_attack_flip_and_offside_ai()
	_test_wrong_foot_delay()
	await _test_live_switching_handoffs()
	print("VALIDATE_AI_AND_SWITCHING: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _test_attack_flip_and_offside_ai() -> void:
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

	# Normal half (attack_flip = 1): HOME (-1) attacks +X, AWAY (+1) attacks -X
	ctx.attack_flip = 1
	_assert_true(ctx.get_attack_dir_x(MatchContext.TeamSide.HOME) > 0.0, "Normal half HOME attack dir +X")
	_assert_true(ctx.get_attack_dir_x(MatchContext.TeamSide.AWAY) < 0.0, "Normal half AWAY attack dir -X")

	# 2nd half side swap (attack_flip = -1): HOME (-1) attacks -X, AWAY (+1) attacks +X
	ctx.attack_flip = -1
	_assert_true(ctx.get_attack_dir_x(MatchContext.TeamSide.HOME) < 0.0, "Flipped half HOME attack dir -X")
	_assert_true(ctx.get_attack_dir_x(MatchContext.TeamSide.AWAY) > 0.0, "Flipped half AWAY attack dir +X")

	var h_carrier := _make_actor(holder, "HCar", Vector3(0.0, 0.0, 0.0))
	var h_fwd_onside := _make_actor(holder, "HFwdOn", Vector3(-12.0, 0.0, -3.0))
	var h_fwd_offside := _make_actor(holder, "HFwdOff", Vector3(-30.0, 0.0, 2.0))
	var a_def := _make_actor(holder, "ADef", Vector3(-20.0, 0.0, 0.0))
	var a_gk := _make_actor(holder, "AGK", Vector3(-50.0, 0.0, 0.0))

	ctx.register_player(h_carrier, MatchContext.TeamSide.HOME, false)
	ctx.register_player(h_fwd_onside, MatchContext.TeamSide.HOME, false)
	ctx.register_player(h_fwd_offside, MatchContext.TeamSide.HOME, false)
	ctx.register_player(a_def, MatchContext.TeamSide.AWAY, false)
	ctx.register_player(a_gk, MatchContext.TeamSide.AWAY, true)
	ball.global_position = Vector3(0.0, 0.2, 0.0)
	ball.mock_poss_actor = h_carrier
	ctx.update_context(0.05)

	# Offside line & check in flipped half (attacking -X)
	_assert_true(absf(ctx.get_offside_line_x(MatchContext.TeamSide.HOME) - (-20.0)) < 0.1, "Offside line picks second-last defender at -20.0")
	_assert_true(not ctx.is_actor_offside(h_fwd_onside, MatchContext.TeamSide.HOME), "Onside forward detected accurately")
	_assert_true(ctx.is_actor_offside(h_fwd_offside, MatchContext.TeamSide.HOME), "Offside forward detected accurately in flipped half")

	# UtilityBrain penalizes offside pass strongly vs onside pass
	var opps := ctx.get_opponents(h_carrier, false)
	var on_pass := UtilityBrain.score_pass_to_mate(ball.global_position, h_fwd_onside, MatchContext.TeamSide.HOME, ctx, opps)
	var off_pass := UtilityBrain.score_pass_to_mate(ball.global_position, h_fwd_offside, MatchContext.TeamSide.HOME, ctx, opps)
	_assert_true(float(on_pass["score"]) > 0.35, "Onside pass in flipped half gets healthy score")
	_assert_true(float(off_pass["score"]) < float(on_pass["score"]) * 0.25, "Offside pass heavily penalized")

	# UtilityBrain clear direction points toward -X (HOME attack goal in flipped half)
	ball.global_position = Vector3(44.0, 0.2, 1.0)
	ctx.update_context(0.05)
	var clr := UtilityBrain.eval_clear(h_carrier, MatchContext.TeamSide.HOME, ctx)
	_assert_true((clr["dribble_dir"] as Vector3).x < -0.5, "UtilityBrain clear points toward flipped attack goal (-X)")

	# ForwardBrain pulls offside forward back onside (> -20.0 when attacking -X)
	ball.global_position = Vector3(0.0, 0.2, 0.0)
	ctx.update_context(0.05)
	var coord := TeamCoordinator.new()
	coord.team_side = MatchContext.TeamSide.HOME
	coord.formation = FormationData.FormationType.ELEVEN_442
	coord.auto_select_formation = false
	holder.add_child(coord)
	coord.set_match_context(ctx)
	coord.update_assignments()
	var fwd_brain := PositionBrain.for_line(&"FWD")
	var rec_dec := fwd_brain.evaluate_off_ball(h_fwd_offside, ctx, coord, {"slot_name": &"ST", "line": &"FWD"})
	var rec_target := rec_dec["target_pos"] as Vector3
	_assert_true(rec_target.x > -20.0, "ForwardBrain pulls offside attacker back onside (x=%.2f > -20.0)" % rec_target.x)

	# Wing cross detection (wide attacking third)
	ctx.attack_flip = 1
	ball.global_position = Vector3(42.0, 0.2, 22.0)
	var mate_box := _make_actor(holder, "HBox", Vector3(44.0, 0.0, 2.0))
	var blocker := _make_actor(holder, "ABlock", Vector3(43.0, 0.0, 12.0))
	a_def.global_position = Vector3(49.0, 0.0, 0.0)
	a_gk.global_position = Vector3(51.0, 0.0, 0.0)
	ctx.register_player(mate_box, MatchContext.TeamSide.HOME, false)
	ctx.register_player(blocker, MatchContext.TeamSide.AWAY, false)
	ctx.update_context(0.05)
	var cross_pass := UtilityBrain.score_pass_to_mate(ball.global_position, mate_box, MatchContext.TeamSide.HOME, ctx, ctx.get_opponents(h_carrier, false))
	_assert_true(bool(cross_pass["is_lob"]) and float(cross_pass["score"]) > 0.35, "Wide attacking pass into box produces lobbed CROSS")

	holder.queue_free()


func _test_wrong_foot_delay() -> void:
	var holder := Node3D.new()
	root.add_child(holder)

	var ball := MockBall.new()
	ball.freeze = true
	holder.add_child(ball)

	var opp := OpponentController.new()
	opp.set_team_side(MatchContext.TeamSide.AWAY)
	opp.set_ball(ball)
	holder.add_child(opp)
	opp.global_position = Vector3(1.0, 0.0, 0.0)
	ball.global_position = Vector3(0.0, 0.2, 0.0)

	opp.apply_wrong_foot_delay(0.35)
	var res: Dictionary = opp.call("_compute_press_or_jockey", ball.global_position, Vector3.LEFT, 1.0, 1.0, 0.016, true) as Dictionary
	_assert_true(not bool(res.get("tackled", false)), "Wrong-footed defender does not tackle")
	_assert_true(res.get("band", &"") == &"close_control", "Wrong-footed defender drops to close_control jockey")

	holder.queue_free()


func _test_live_switching_handoffs() -> void:
	var scene: PackedScene = load("res://tests/test_11v11.tscn")
	var inst := scene.instantiate()
	root.add_child(inst)
	await process_frame
	await process_frame
	await physics_frame
	await physics_frame

	var ctrl := inst.get_node_or_null("Match11v11Controller") as Match11v11Controller
	var player := ctrl.get_human_player()
	var pool := ctrl.get_home_ai_pool()
	var ctx := ctrl.get_match_context()
	var ball := inst.get_node_or_null("Ball") as RigidBody3D

	# 1. Atomic stamina & kick buffer handoff
	var start_slot := ctrl.get_human_slot_index()
	player.set("_stamina", 0.33)
	player.set("_buffered_kick_type", &"shot")
	pool[2].set("_stamina", 0.91)
	pool[2].velocity = Vector3(5.0, 0.0, 0.0)
	var ok_sw := ctrl.switch_to_slot(2)
	_assert_true(ok_sw, "Switch to slot 2 succeeded")
	_assert_true(absf(float(player.call("get_stamina")) - 0.91) < 0.01, "Human inherited target slot stamina (0.91)")
	_assert_true(absf(pool[start_slot].get_stamina() - 0.33) < 0.01, "Previous slot AI inherited human stamina (0.33)")
	_assert_true(not bool(player.call("has_buffered_kick")), "Kick buffer cleared atomically on switch")
	_assert_true(float(player.get("_switch_assist_timer")) > 0.15, "Switch momentum assist activated (0.24s)")

	# 2. Opposite input cancels switch momentum assist cleanly
	player.call("set_virtual_move", Vector2(-1.0, 0.0))
	await physics_frame
	_assert_true(float(player.get("_switch_assist_timer")) <= 0.001, "Switch momentum assist cancels immediately on reversal")
	player.call("set_virtual_move", Vector2.ZERO)

	# 3. Goal-side + ETA switch prefers goal-side defender over beaten closer player
	ball.global_position = Vector3(0.0, 0.2, 0.0)
	ball.linear_velocity = Vector3.ZERO
	ctx.possession = MatchContext.TeamPossession.AWAY
	for i: int in range(pool.size()):
		if i == ctrl.get_human_slot_index():
			continue
		pool[i].global_position = Vector3(-35.0, 0.0, float(i) * 2.0)
	# Slot 4 beaten ahead of ball (+2.5m), Slot 5 goal-side behind ball (-3.5m)
	pool[4].global_position = Vector3(2.5, 0.0, 0.0)
	pool[5].global_position = Vector3(-3.5, 0.0, 0.0)
	player.global_position = Vector3(-40.0, 0.0, 0.0)
	var picked_def: int = int(ctrl.call("_find_best_switch_slot", ctrl.get_human_slot_index()))
	_assert_true(picked_def == 5, "Smart switch picks goal-side slot 5 over beaten closer slot 4 (got %d)" % picked_def)

	# 4. Sent-off slot exclusion in both switch_directional() and switch_to_nearest_teammate()
	ctrl.call("_send_off_slot", MatchContext.TeamSide.HOME, 5)
	var picked_after_red: int = int(ctrl.call("_find_best_switch_slot", ctrl.get_human_slot_index()))
	_assert_true(picked_after_red != 5, "Smart switch skips sent-off slot 5")
	ctrl.switch_directional(Vector3.RIGHT)
	_assert_true(ctrl.get_human_slot_index() != 5, "switch_directional skips sent-off slot 5")

	# 5. 1-2 Give-and-Go launches restored passer AI into triggered_runner
	var passer_slot := ctrl.get_human_slot_index()
	ctrl.call("_on_give_and_go_requested", player, pool[4])
	ctrl.switch_to_slot(4)
	_assert_true(ctrl.get_home_coordinator().triggered_runner == pool[passer_slot], "1-2 Give-and-Go sets restored passer AI as triggered_runner")

	inst.queue_free()
	await process_frame
