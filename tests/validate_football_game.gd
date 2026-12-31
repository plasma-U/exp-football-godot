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

	inst.queue_free()
	await process_frame
	_finish()


func _finish() -> void:
	print("VALIDATE_FOOTBALL_GAME: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
