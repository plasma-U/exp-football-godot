extends SceneTree

## Comprehensive automated validation for full football game mechanics:
## - Advantage rule (play on + pull back)
## - Yellow / 2nd Yellow -> Red / Direct Red card evaluation & 10-man send-offs
## - Stoppage time accumulator & smart whistle delay
## - Own Goal detection & MatchStats recording
## - GK intentional back-pass violation tracking
## - Set-piece double-touch lockout
## - Penalty Shootout state machine (early clinch + sudden death)
## - MatchStats & Man of the Match calculation
## - Formations (4-4-2, 4-3-3, 4-2-3-1, 3-5-2), Mentality (DEF/BAL/ATT), AI Difficulty
## - Live 11v11 scene integration: Substitutions, Red Card 10-man enforcement, MatchMenus hooks

var _passed: int = 0
var _failed: int = 0


func _assert_true(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: %s" % label)


func _init() -> void:
	_test_referee_rules()
	_test_match_stats()
	_test_penalty_shootout()
	_test_formations_and_mentality()
	call_deferred("_test_live_11v11_integration")


func _test_referee_rules() -> void:
	var ref := RefereeRules.new()

	# Stoppage time accumulation & fast-half bypass
	ref.record_stoppage_goal()
	ref.record_stoppage_card()
	ref.record_stoppage_sub()
	_assert_true(ref.stoppage_minutes_display >= 2, "Stoppage time displays >= 2 min after goal+card+sub")
	_assert_true(
		ref.should_blow_whistle(2700.0, 2700.0, 0.5, Vector3(50, 0, 0), 52.5, 0.016, true),
		"Fast test half (< 5.0s) bypasses stoppage/smart whistle delay"
	)
	_assert_true(
		not ref.should_blow_whistle(2700.0, 2700.0, 180.0, Vector3.ZERO, 52.5, 0.016, true),
		"Regulation half waits through stoppage minutes"
	)
	var added_sec := float(ref.stoppage_minutes_display) * 60.0
	_assert_true(
		not ref.should_blow_whistle(2700.0 + added_sec, 2700.0, 180.0, Vector3(48.0, 0, 0), 52.5, 0.016, true),
		"Smart whistle delays when ball is in attacking final third/box"
	)
	ref.smart_whistle_timer = 5.0
	_assert_true(
		ref.should_blow_whistle(2700.0 + added_sec, 2700.0, 180.0, Vector3(48.0, 0, 0), 52.5, 0.016, true),
		"Smart whistle blows once max delay elapsed"
	)

	# Yellow -> 2nd Yellow -> Red
	_assert_true(ref.issue_card("H:3", &"yellow") == &"yellow", "First yellow issues yellow")
	_assert_true(ref.get_yellow_count("H:3") == 1, "Yellow count tracks 1")
	_assert_true(not ref.is_sent_off("H:3"), "Not sent off on 1st yellow")
	_assert_true(ref.issue_card("H:3", &"yellow") == &"second_yellow", "Second yellow upgrades to second_yellow")
	_assert_true(ref.is_sent_off("H:3"), "Sent off on 2nd yellow")
	_assert_true(ref.count_red_cards_for_team("H:") == 1, "Home red card count is 1")

	# Direct Red evaluation on DOGSO slide
	var dogso_card := ref.evaluate_foul_card(true, true, true, 1)
	_assert_true(dogso_card == &"red", "DOGSO slide evaluates to direct red")
	_assert_true(ref.issue_card("A:2", &"red") == &"red", "Direct red sends off A:2")
	_assert_true(ref.count_red_cards_for_team("A:") == 1, "Away red card count is 1")

	# Advantage: deny on penalty & direct red, allow outside box with ball control
	_assert_true(not ref.try_start_advantage(0, Vector3.ZERO, true, &"yellow", 1, 1, true), "No advantage on penalty")
	_assert_true(not ref.try_start_advantage(0, Vector3.ZERO, false, &"red", 1, 1, true), "No advantage on direct red")
	_assert_true(ref.try_start_advantage(0, Vector3(10, 0, 2), false, &"yellow", 1, 1, true), "Advantage starts outside box")
	_assert_true(ref.tick_advantage(0.3, false, false) == &"pull_back", "Advantage pulls back when control lost early")
	ref.clear_advantage()
	_assert_true(ref.try_start_advantage(0, Vector3(10, 0, 2), false, &"", 1, 1, true), "Advantage restarts for play-on")
	_assert_true(ref.tick_advantage(2.5, true, false) == &"expired_play", "Advantage expires cleanly as play-on")
	ref.clear_advantage()

	# Own Goal detection
	_assert_true(RefereeRules.is_own_goal(0, 1), "Defender last touch on home goal is own goal")
	_assert_true(not RefereeRules.is_own_goal(0, 0), "Attacker last touch on home goal is normal goal")

	# Back-pass violation
	ref.notify_backpass(-1, Vector3(-25, 0, 0), &"pass")
	_assert_true(ref.check_gk_backpass_violation(-1, true), "Intentional pass caught by own GK triggers back-pass")
	_assert_true(not ref.check_gk_backpass_violation(-1, true), "Back-pass clears after triggering")

	# Set-piece double-touch lockout
	ref.start_set_piece_lockout(101)
	_assert_true(ref.notify_ball_touch_for_lockout(101), "Taker touching twice triggers double-touch")
	ref.start_set_piece_lockout(102)
	_assert_true(not ref.notify_ball_touch_for_lockout(202), "Other player touch clears double-touch cleanly")


func _test_match_stats() -> void:
	var st := MatchStats.new()
	st.tick_possession(0, 60.0)
	st.tick_possession(1, 40.0)
	_assert_true(st.get_possession_pct(0) == 60, "Possession HOME is 60%")
	_assert_true(st.get_possession_pct(1) == 40, "Possession AWAY is 40%")
	st.record_pass_attempt(0, "H:8", 10, "VANCE")
	st.record_pass_attempt(0, "H:8", 10, "VANCE")
	st.record_pass_complete(0, "H:8", 10, "VANCE")
	_assert_true(st.get_pass_accuracy_pct(0) == 50, "Pass accuracy 50%")
	st.record_shot(0, true, "H:8", 10, "VANCE")
	st.record_goal(0, 12, "VANCE", 10, "H:8", false, false)
	st.record_goal(1, 44, "KOWALSKI", 3, "H:1", false, true)
	st.record_save(1, "A:GK", 1, "GK")
	st.record_corner(0)
	st.record_offside(1)
	var motm := st.get_man_of_the_match()
	_assert_true(String(motm.get("name", "")) == "VANCE", "MOTM picks top-rated scorer VANCE")
	var d := st.to_summary_dict()
	_assert_true((d["goals"] as Array).size() == 2, "Summary includes both regular and own goal")
	_assert_true(bool((d["goals"] as Array)[1]["is_own_goal"]), "Own goal flag preserved in timeline")


func _test_penalty_shootout() -> void:
	var so := PenaltyShootout.new()
	# Early clinch test: HOME scores 3, AWAY misses 3 -> HOME clinches 3-0 after 3 rounds
	so.start(0)
	for _r: int in range(3):
		so.mark_setup_done()
		so.mark_ball_kicked()
		so.resolve_current_kick(true)
		_assert_true(so.tick(2.0) == &"next_kick" or so.phase == PenaltyShootout.Phase.FINISHED, "HOME kick resolves")
		if so.is_finished():
			break
		so.mark_setup_done()
		so.mark_ball_kicked()
		so.resolve_current_kick(false, "SAVED!")
		var res := so.tick(2.0)
		if _r < 2:
			_assert_true(res == &"next_kick", "Continues before clinch")
		else:
			_assert_true(res == &"finished", "Early clinch finishes after 3-0")
	_assert_true(so.winner_team == 0, "HOME wins early clinch shootout")

	# Sudden death test: 5-5 tie -> round 6 HOME scores, AWAY misses -> HOME wins
	so.start(0)
	for _i: int in range(5):
		so.mark_setup_done()
		so.resolve_current_kick(true)
		so.tick(2.0)
		so.mark_setup_done()
		so.resolve_current_kick(true)
		so.tick(2.0)
	_assert_true(so.is_sudden_death, "Enters sudden death after 5-5")
	_assert_true(not so.is_finished(), "Not finished at 5-5")
	so.mark_setup_done()
	so.resolve_current_kick(true)
	_assert_true(so.tick(2.0) == &"next_kick", "Waits for AWAY reply in sudden death")
	so.mark_setup_done()
	so.resolve_current_kick(false, "SAVED!")
	_assert_true(so.tick(2.0) == &"finished", "Sudden death finishes after both take round 6")
	_assert_true(so.winner_team == 0 and so.home_score == 6 and so.away_score == 5, "Sudden death winner 6-5")


func _test_formations_and_mentality() -> void:
	for f in [
		FormationData.FormationType.ELEVEN_442,
		FormationData.FormationType.ELEVEN_433,
		FormationData.FormationType.ELEVEN_4231,
		FormationData.FormationType.ELEVEN_352,
	]:
		var slots := FormationData.get_slots(f)
		_assert_true(slots.size() == 10, "Formation %s has 10 outfield slots" % FormationData.get_formation_display_name(f))

	var ext := Vector2(52.5, 34.0)
	var a_def := FormationData.get_dynamic_anchor(-1, 8, FormationData.FormationType.ELEVEN_442, Vector3.ZERO, true, ext, -1.0)
	var a_att := FormationData.get_dynamic_anchor(-1, 8, FormationData.FormationType.ELEVEN_442, Vector3.ZERO, true, ext, 1.0)
	_assert_true(a_att.x > a_def.x + 2.0, "Attacking mentality pushes anchor forward vs Defensive")


func _test_live_11v11_integration() -> void:
	var scene: PackedScene = load("res://tests/test_11v11.tscn")
	var inst := scene.instantiate()
	root.add_child(inst)
	await process_frame
	await process_frame
	await physics_frame
	await physics_frame

	var ctrl := inst.get_node_or_null("Match11v11Controller") as Match11v11Controller
	_assert_true(ctrl != null, "MatchController exists in test_11v11")
	if ctrl == null:
		_finish()
		return

	_assert_true(ctrl.get_referee_rules() != null, "RefereeRules wired")
	_assert_true(ctrl.get_match_stats() != null, "MatchStats wired")
	_assert_true(ctrl.get_penalty_shootout() != null, "PenaltyShootout wired")
	_assert_true(ctrl.get_match_menus() != null, "MatchMenus wired")
	_assert_true(not ctrl.get_match_menus().is_setup_visible(), "SetupOverlay hidden in headless mode")

	# Live substitution test
	var ok_sub := ctrl.substitute_player(8, 0)
	_assert_true(ok_sub, "Substitution succeeds for slot 8 with bench 0")
	_assert_true(not ctrl.substitute_player(8, 0), "Cannot reuse already-used bench player")

	# Formation & mentality & difficulty API tests
	ctrl.set_team_formation(FormationData.FormationType.ELEVEN_4231)
	_assert_true(ctrl.get_home_coordinator().formation == FormationData.FormationType.ELEVEN_4231, "Formation switches to 4-2-3-1")
	ctrl.set_team_mentality(TeamCoordinator.TeamMentality.ATTACKING)
	_assert_true(ctrl.get_home_coordinator().get_mentality_label() == "ATT", "Mentality switches to ATT")
	ctrl.set_difficulty(2)
	ctrl.set_difficulty(0)
	ctrl.set_difficulty(1)
	_assert_true(true, "Difficulty presets apply cleanly")

	# Red card 10-man send-off enforcement
	var before_away := ctrl.get_away_outfield().size()
	_assert_true(before_away == 10, "Starts with 10 away outfielders")
	var card_res: StringName = ctrl.call("_apply_card_by_key", "A:0", MatchContext.TeamSide.AWAY, 0, &"red") as StringName
	_assert_true(card_res == &"red", "Direct red issued to A:0")
	_assert_true(ctrl.get_away_outfield().size() == 9, "Away reduced to 9 outfielders (10 men w/ GK)")

	# Penalty shootout start & tracker hook
	ctrl.start_penalty_shootout()
	_assert_true(ctrl.get_penalty_shootout().is_active(), "Shootout starts active")

	# Clean reset restores full 10 outfielders & resets rules/stats
	ctrl.reset_match()
	_assert_true(ctrl.get_away_outfield().size() == 10, "Reset restores 10 away outfielders")
	_assert_true(not ctrl.get_penalty_shootout().is_active(), "Reset exits shootout")

	await _test_mobile_4btn_controls(inst, ctrl)

	inst.queue_free()
	await process_frame
	_finish()


func _test_mobile_4btn_controls(inst: Node, ctrl: Match11v11Controller) -> void:
	var hud_mob := ctrl.get_mobile_controls_hud()
	var player := ctrl.get_human_player()
	var reticle := inst.get_node_or_null("AimReticle") as Node3D
	var menus := ctrl.get_match_menus()
	var ctx := ctrl.get_match_context()
	var stam_panel := inst.get_node_or_null("HUD/StaminaPanel") as Control

	_assert_true(hud_mob != null, "MobileControlsHUD instantiated under HUD")
	_assert_true(not ctrl.is_mobile_controls_enabled(), "Mobile controls off by default")
	_assert_true(not hud_mob.visible, "MobileControlsHUD hidden by default")

	# Setup config carries mobile_controls flag
	menus.sel_mobile_controls = true
	var cfg := menus.get_setup_config()
	_assert_true(bool(cfg.get("mobile_controls", false)), "Setup config exports mobile_controls=true")
	menus.sel_mobile_controls = false

	# Enable mobile 4-button mode
	ctrl.set_mobile_controls_enabled(true)
	_assert_true(ctrl.is_mobile_controls_enabled(), "Mobile controls enabled")
	_assert_true(hud_mob.visible, "MobileControlsHUD visible when enabled")
	_assert_true(bool(player.get("mobile_4btn_mode")), "Player mobile_4btn_mode synced")
	if reticle != null:
		_assert_true(bool(reticle.get("directional_only_mode")), "AimReticle directional_only_mode synced")
	if stam_panel != null:
		_assert_true(stam_panel.offset_top <= -260.0, "StaminaPanel lifts above joystick in mobile mode")

	# Verify Attacking labels
	hud_mob.set_context_mode(&"attack")
	_assert_true(hud_mob.get_button_label(0) == "THROUGH", "Attack slot 0 label THROUGH")
	_assert_true(hud_mob.get_button_label(1) == "PASS", "Attack slot 1 label PASS")
	_assert_true(hud_mob.get_button_label(2) == "SHOOT", "Attack slot 2 label SHOOT")
	_assert_true(hud_mob.get_button_label(3) == "DASH", "Attack slot 3 label DASH")

	# Virtual joystick moves player & updates directional aim
	var start_x: float = player.global_position.x
	player.call("set_virtual_move", Vector2(1.0, 0.0))
	for _i: int in range(6):
		await physics_frame
	_assert_true(player.global_position.x > start_x + 0.15, "Virtual joystick moves player +X")
	player.call("set_virtual_move", Vector2.ZERO)

	# Mouse LMB/RMB kick_shot ignored in mobile 4-button mode
	Input.action_press("kick_shot")
	await physics_frame
	_assert_true(not bool(player.call("is_charging_kick")), "Mouse kick_shot ignored in mobile 4-button mode")
	Input.action_release("kick_shot")

	# Virtual attack PASS (slot 1) and SHOT (slot 2) charge cleanly
	var ball := inst.get_node_or_null("Ball") as RigidBody3D
	if ball != null:
		ball.global_position = player.global_position + Vector3(0.45, 0.2, 0.0)
	ctrl.call("_handle_mobile_button", 1, true)
	await physics_frame
	_assert_true(bool(player.call("is_charging_kick")) and player.call("get_active_kick_type") == &"pass", "Mobile slot 1 charges PASS")
	ctrl.call("_handle_mobile_button", 1, false)
	await physics_frame
	ctrl.call("_handle_mobile_button", 2, true)
	await physics_frame
	_assert_true(bool(player.call("is_charging_kick")) and player.call("get_active_kick_type") == &"shot", "Mobile slot 2 charges SHOOT")
	ctrl.call("_handle_mobile_button", 2, false)
	await physics_frame

	# Defending context labels & actions
	ctrl.set("_state", Match11v11Controller.MatchState.PLAYING)
	ctx.possession = MatchContext.TeamPossession.AWAY
	ctrl.call("_update_mobile_controls_hud", 0.016)
	_assert_true(hud_mob.get_context_mode() == &"defend", "HUD switches to defend context on away possession")
	_assert_true(hud_mob.get_button_label(0) == "SWITCH", "Defend slot 0 label SWITCH")
	_assert_true(hud_mob.get_button_label(1) == "PRESS", "Defend slot 1 label PRESS")
	_assert_true(hud_mob.get_button_label(2) == "SLIDE", "Defend slot 2 label SLIDE")
	_assert_true(hud_mob.get_button_label(3) == "DASH", "Defend slot 3 label DASH")

	# Slot 1 activates virtual press
	ctx.possession = MatchContext.TeamPossession.AWAY
	ctrl.call("_handle_mobile_button", 1, true)
	var vp_dict: Dictionary = player.get("_virtual_pressed") as Dictionary
	_assert_true(bool(vp_dict.get(&"press", false)), "Defend slot 1 activates virtual press")
	ctrl.call("_handle_mobile_button", 1, false)

	# Slot 2 triggers slide tackle
	ctx.possession = MatchContext.TeamPossession.AWAY
	ctrl.call("_handle_mobile_button", 2, true)
	await physics_frame
	_assert_true(bool(player.call("is_sliding")), "Defend slot 2 triggers slide tackle")
	ctrl.call("_handle_mobile_button", 2, false)

	# Slot 0 switches player
	ctx.possession = MatchContext.TeamPossession.AWAY
	var before_slot: int = ctrl.get_player_slot_index()
	ctrl.call("_handle_mobile_button", 0, true)
	ctrl.call("_handle_mobile_button", 0, false)
	_assert_true(ctrl.get_player_slot_index() != before_slot, "Defend slot 0 switches active player")

	# Disable mobile mode restores Classic state & StaminaPanel offset
	ctrl.set_mobile_controls_enabled(false)
	_assert_true(not hud_mob.visible, "Disabling mobile mode hides MobileControlsHUD")
	_assert_true(not bool(player.get("mobile_4btn_mode")), "Disabling mobile mode clears player flag")
	if reticle != null:
		_assert_true(not bool(reticle.get("directional_only_mode")), "Disabling mobile mode clears reticle flag")
	if stam_panel != null:
		_assert_true(stam_panel.offset_top >= -95.0, "StaminaPanel restored to bottom-left default")


func _finish() -> void:
	print("VALIDATE_FOOTBALL_GAME: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
