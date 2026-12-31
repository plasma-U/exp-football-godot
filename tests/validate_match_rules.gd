extends SceneTree

const SCENE_PATH: String = "res://tests/test_11v11.tscn"

var _passed: int = 0
var _failed: int = 0


func _init() -> void:
	call_deferred("_run_all")


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("  PASS: %s" % msg)
	else:
		_failed += 1
		printerr("  FAIL: %s" % msg)


func _step_physics(frames: int) -> void:
	for _i: int in range(frames):
		await physics_frame


func _send_key(root_node: Node, key: Key) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = key
	ev.keycode = key
	ev.pressed = true
	root_node.call("_unhandled_input", ev)


func _run_all() -> void:
	print("=== validate_match_rules ===")
	var packed := load(SCENE_PATH) as PackedScene
	_check(packed != null, "Loaded %s" % SCENE_PATH)
	if packed == null:
		_finish()
		return

	var scene_root := packed.instantiate() as Node3D
	root.add_child(scene_root)
	await _step_physics(5)

	var ctrl := scene_root.get_node_or_null("Match11v11Controller") as Match11v11Controller
	var player := scene_root.get_node_or_null("Player") as CharacterBody3D
	var ball := scene_root.get_node_or_null("Ball") as RigidBody3D
	var east_gz := scene_root.get_node_or_null("EastGoal/GoalZone") as Area3D
	var west_gz := scene_root.get_node_or_null("WestGoal/GoalZone") as Area3D
	var radar := scene_root.get_node_or_null("HUD/PitchRadar") as Control
	var shadow := scene_root.get_node_or_null("Ball/BallGroundShadow") as MeshInstance3D
	var clock_lbl := scene_root.get_node_or_null("HUD/ScorePanel/ClockLabel") as Label
	var stamina_bar := scene_root.get_node_or_null("HUD/StaminaPanel/StaminaBar") as ProgressBar
	var audio: MatchAudio = ctrl.get_match_audio() if ctrl != null else null

	_check(ctrl != null and player != null and ball != null, "Core nodes present")
	_check(east_gz != null and absf(float(east_gz.get("goal_line_x")) - 52.5) < 0.01, "EastGoal goal_line_x == 52.5")
	_check(west_gz != null and absf(float(west_gz.get("goal_line_x")) - 52.5) < 0.01, "WestGoal goal_line_x == 52.5")
	_check(bool(ball.get("out_of_bounds_enabled")), "11v11 Ball has out_of_bounds_enabled=true")
	_check(radar != null and shadow != null and clock_lbl != null and stamina_bar != null, "PitchRadar, BallGroundShadow, ClockLabel, and StaminaBar present")

	# 1. Procedural MatchAudio verification.
	_check(audio != null and audio.get_available_sounds().size() >= 10, "MatchAudio synthesized >= 10 procedural WAV clips")
	if audio != null:
		var w: AudioStreamWAV = audio.get_stream(&"whistle_short")
		var k: AudioStreamWAV = audio.get_stream(&"kick_shot")
		_check(w != null and w.data.size() > 1000 and k != null and k.data.size() > 500, "Procedural WAV streams contain PCM data")
		audio.play_whistle_short()
		audio.play_kick(&"shot")
		audio.play_net_hit(10.0)
		audio.play_post_hit(10.0)
		_check(not audio.is_muted(), "MatchAudio starts unmuted and handles headless playback safely")

	# 2. Kickoff state & center circle clearance.
	_check(ctrl.get_match_state_name() == &"KICKOFF_WAIT", "Initial match state is KICKOFF_WAIT (got %s)" % str(ctrl.get_match_state_name()))
	var away_circle_ok: bool = true
	for opp: CharacterBody3D in ctrl.get_away_outfield():
		var d: float = Vector2(opp.global_position.x, opp.global_position.z).length()
		if d < 9.15:
			away_circle_ok = false
	_check(away_circle_ok, "All Away players start outside center circle (>= 9.15m) at kickoff")

	# 3. Key conflict check: C must NOT change camera; F2 MUST change camera.
	var cam_before: String = ctrl.get_camera_mode_name()
	_send_key(ctrl, KEY_C)
	_check(ctrl.get_camera_mode_name() == cam_before, "KEY_C does NOT cycle camera mode (freed for skill_move)")
	_send_key(ctrl, KEY_F2)
	_check(ctrl.get_camera_mode_name() != cam_before, "KEY_F2 cycles camera mode (%s -> %s)" % [cam_before, ctrl.get_camera_mode_name()])
	ctrl.set_camera_mode(0)

	# Kickoff pass starts PLAYING.
	ball.call("request_kick", Vector3.LEFT, 10.0, 0.0, false, 0.25, Vector3.ZERO, &"pass", player)
	await _step_physics(4)
	_check(ctrl.get_match_state_name() == &"PLAYING", "Kickoff kick transitions match to PLAYING (got %s)" % str(ctrl.get_match_state_name()))

	# 4. Phantom goal regression guard (x=25 and x=50 must NOT score; x=52.8 MUST score).
	ball.call("request_serve", Vector3(25.0, 0.3, 0.0), Vector3.ZERO, Vector3.ZERO, false)
	await _step_physics(6)
	_check(ctrl.get_home_score() == 0 and ctrl.get_away_score() == 0, "No phantom goal at x=25.0 (score=%d-%d)" % [ctrl.get_home_score(), ctrl.get_away_score()])

	ball.call("request_serve", Vector3(50.0, 0.3, 0.0), Vector3.ZERO, Vector3.ZERO, false)
	await _step_physics(6)
	_check(ctrl.get_home_score() == 0 and ctrl.get_away_score() == 0, "No phantom goal at x=50.0 (score=%d-%d)" % [ctrl.get_home_score(), ctrl.get_away_score()])

	ball.call("request_serve", Vector3(-25.0, 0.3, 0.0), Vector3.ZERO, Vector3.ZERO, false)
	await _step_physics(6)
	_check(ctrl.get_home_score() == 0 and ctrl.get_away_score() == 0, "No phantom goal at x=-25.0 (score=%d-%d)" % [ctrl.get_home_score(), ctrl.get_away_score()])

	# Move AwayGK aside so ball crosses real East goal line cleanly.
	var away_gk := scene_root.get_node_or_null("AwayGK") as CharacterBody3D
	away_gk.global_position = Vector3(51.0, 0.0, 8.0)
	ball.call("request_serve", Vector3(52.9, 0.5, 0.0), Vector3(2.0, 0.0, 0.0), Vector3.ZERO, false)
	await _step_physics(6)
	_check(ctrl.get_home_score() == 1 and ctrl.get_away_score() == 0, "Real goal at x=52.9 increments Home score to 1-0 (got %d-%d)" % [ctrl.get_home_score(), ctrl.get_away_score()])
	_check(ctrl.get_match_state_name() == &"GOAL_PAUSE", "Match enters GOAL_PAUSE after valid goal")

	# Clock stops during GOAL_PAUSE.
	var clock_paused_a: float = ctrl.get_match_clock_seconds()
	await _step_physics(10)
	var clock_paused_b: float = ctrl.get_match_clock_seconds()
	_check(absf(clock_paused_b - clock_paused_a) < 0.001, "Match clock pauses during GOAL_PAUSE")

	# 5. Match reset and set pieces (THROW_IN, GOAL_KICK, CORNER_KICK).
	ctrl.reset_match()
	await _step_physics(4)
	_check(ctrl.get_home_score() == 0 and ctrl.get_away_score() == 0 and ctrl.get_match_half() == 1, "reset_match() resets score and half")

	# Enter PLAYING via kickoff pass.
	ball.call("request_kick", Vector3.LEFT, 8.0, 0.0, false, 0.25, Vector3.ZERO, &"pass", player)
	await _step_physics(4)
	var clk_a: float = ctrl.get_match_clock_seconds()
	await _step_physics(15)
	var clk_b: float = ctrl.get_match_clock_seconds()
	_check(clk_b > clk_a + 0.1, "Match clock advances during PLAYING (%.2f -> %.2f)" % [clk_a, clk_b])

	# Touchline north -> THROW_IN.
	ball.emit_signal(&"ball_out_of_bounds", &"touchline_north", Vector3(12.0, 0.2, -34.5), player)
	await _step_physics(2)
	_check(ctrl.get_match_state_name() == &"SET_PIECE_WAIT" and ctrl.get_active_set_piece_name() == &"THROW_IN", "North touchline triggers THROW_IN")

	# Endline east by HOME -> GOAL_KICK for AWAY.
	ctrl.call("_begin_play_from_restart")
	ball.emit_signal(&"ball_out_of_bounds", &"endline_east", Vector3(53.0, 0.2, 14.0), player)
	await _step_physics(2)
	_check(ctrl.get_active_set_piece_name() == &"GOAL_KICK", "East endline by Home triggers GOAL_KICK")

	# Endline east by AWAY -> CORNER_KICK for HOME.
	ctrl.call("_begin_play_from_restart")
	var away_player: CharacterBody3D = ctrl.get_away_outfield()[0]
	ball.emit_signal(&"ball_out_of_bounds", &"endline_east", Vector3(53.0, 0.2, -14.0), away_player)
	await _step_physics(2)
	_check(ctrl.get_active_set_piece_name() == &"CORNER_KICK", "East endline by Away triggers CORNER_KICK")

	# 5b. Regression: wide shot and high shot over crossbar MUST NOT be pulled into GoalZone or count as goals.
	ctrl.reset_match()
	await _step_physics(4)
	ctrl.call("_begin_play_from_restart")
	away_gk.set_ai_enabled(false)
	away_gk.global_position = Vector3(51.0, 0.0, -10.0)
	ball.call("request_serve", Vector3(51.0, 0.5, 8.0), Vector3(18.0, 0.0, 0.0), Vector3.ZERO, false)
	await _step_physics(25)
	_check(
		ctrl.get_home_score() == 0 and ctrl.get_match_state_name() == &"SET_PIECE_WAIT" and (ctrl.get_active_set_piece_name() == &"GOAL_KICK" or ctrl.get_active_set_piece_name() == &"CORNER_KICK"),
		"Wide shot crossing east endline triggers goal/corner kick, NOT goal (score=%d, state=%s, sp=%s)" % [ctrl.get_home_score(), str(ctrl.get_match_state_name()), str(ctrl.get_active_set_piece_name())]
	)

	ctrl.reset_match()
	await _step_physics(4)
	ctrl.call("_begin_play_from_restart")
	away_gk.set_ai_enabled(false)
	away_gk.global_position = Vector3(51.0, 0.0, -10.0)
	ball.call("request_serve", Vector3(51.0, 3.2, 0.0), Vector3(16.0, 0.0, 0.0), Vector3.ZERO, false)
	await _step_physics(30)
	_check(
		ctrl.get_home_score() == 0 and ctrl.get_match_state_name() == &"SET_PIECE_WAIT" and (ctrl.get_active_set_piece_name() == &"GOAL_KICK" or ctrl.get_active_set_piece_name() == &"CORNER_KICK"),
		"High shot over crossbar triggers goal/corner kick, NOT goal (score=%d, state=%s, sp=%s)" % [ctrl.get_home_score(), str(ctrl.get_match_state_name()), str(ctrl.get_active_set_piece_name())]
	)
	away_gk.set_ai_enabled(true)

	# 6. Foul -> FREE_KICK & Penalty inside box -> PENALTY_KICK.
	ctrl.call("_begin_play_from_restart")
	player.emit_signal(&"foul_committed", player, away_player, Vector3(0.0, 0.0, 5.0), true)
	await _step_physics(2)
	_check(ctrl.get_active_set_piece_name() == &"FREE_KICK", "Midfield foul triggers FREE_KICK")

	ctrl.call("_begin_play_from_restart")
	player.emit_signal(&"foul_committed", player, away_player, Vector3(-45.0, 0.0, 4.0), true)
	await _step_physics(2)
	_check(ctrl.get_active_set_piece_name() == &"PENALTY_KICK", "Foul inside Home box triggers PENALTY_KICK")

	# 7. Offside detection.
	ctrl.reset_match()
	await _step_physics(4)
	ctrl.call("_begin_play_from_restart")
	# Put all Away defenders near x=20, AwayGK at x=51, HomeAI_9 ahead of everyone at x=36!
	for opp: CharacterBody3D in ctrl.get_away_outfield():
		opp.global_position = Vector3(20.0, 0.0, opp.global_position.z)
	away_gk.global_position = Vector3(51.0, 0.0, 0.0)
	player.global_position = Vector3(10.0, 0.0, 0.0)
	var offside_mate: CharacterBody3D = ctrl.get_home_ai_pool()[9]
	offside_mate.global_position = Vector3(36.0, 0.0, 2.0)
	ball.call("request_serve", Vector3(10.5, 0.2, 0.0), Vector3.ZERO, Vector3.ZERO, false)
	await _step_physics(2)
	ball.emit_signal(&"actor_kick_executed", player, player.global_position, Vector3.RIGHT, &"pass", Vector3.ZERO)
	await _step_physics(1)
	ball.emit_signal(&"actor_ball_received", offside_mate, offside_mate.global_position, Vector3.RIGHT, 8.0)
	await _step_physics(2)
	_check(ctrl.get_match_state_name() == &"SET_PIECE_WAIT" and ctrl.get_active_set_piece_name() == &"FREE_KICK", "Offside pass touch awards indirect FREE_KICK")

	# 8. Stamina drain & recovery.
	ctrl.reset_match()
	await _step_physics(4)
	ctrl.call("_begin_play_from_restart")
	var stam_start: float = float(player.call("get_stamina"))
	Input.action_press("move_right")
	Input.action_press("sprint")
	await _step_physics(120) # 2.0 s sprint
	Input.action_release("sprint")
	Input.action_release("move_right")
	var stam_after_sprint: float = float(player.call("get_stamina"))
	await _step_physics(60) # 1.0 s idle recovery
	var stam_after_rest: float = float(player.call("get_stamina"))
	_check(stam_after_sprint < stam_start - 0.10, "Stamina drains during continuous sprint (%.2f -> %.2f)" % [stam_start, stam_after_sprint])
	_check(stam_after_rest > stam_after_sprint + 0.05, "Stamina recovers when idle (%.2f -> %.2f)" % [stam_after_sprint, stam_after_rest])

	# 9. Half-time & Full-time transitions (short test half duration).
	ctrl.half_duration_real_sec = 0.5
	ctrl.half_time_duration = 0.25
	ctrl.reset_match()
	await _step_physics(4)
	ctrl.call("_begin_play_from_restart")
	await _step_physics(40) # > 0.5 s
	_check(ctrl.get_match_state_name() == &"HALF_TIME", "1st half elapsed triggers HALF_TIME (got %s)" % str(ctrl.get_match_state_name()))
	await _step_physics(30) # wait out HT -> 2nd half KICKOFF_WAIT
	_check(ctrl.get_match_half() == 2, "2nd half starts after HALF_TIME (half=%d)" % ctrl.get_match_half())
	ctrl.call("_begin_play_from_restart")
	await _step_physics(40)
	_check(ctrl.get_match_state_name() == &"FULL_TIME", "2nd half elapsed triggers FULL_TIME (got %s)" % str(ctrl.get_match_state_name()))

	scene_root.queue_free()
	await process_frame
	_finish()


func _finish() -> void:
	print("=== validate_match_rules DONE: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
