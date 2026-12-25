extends SceneTree

const SCENE_PATH: String = "res://tests/test_1v1.tscn"

var _failures: Array[String] = []
var _checks: int = 0

var _scene_root: Node3D = null
var _player: CharacterBody3D = null
var _player_vis: Node = null
var _opponent: OpponentController = null
var _opponent_vis: Node = null
var _ball: RigidBody3D = null
var _east_goal_zone: Area3D = null
var _west_goal_zone: Area3D = null
var _camera: Camera3D = null
var _match_ctrl: Match1v1Controller = null
var _score_label: Label = null
var _banner_label: Label = null


func _init() -> void:
	call_deferred("_run_all")


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)
		push_error("FAIL: " + msg)
	else:
		print("[PASS] " + msg)


func _step_physics(frames: int) -> void:
	for _i: int in range(frames):
		await physics_frame


func _step_process(frames: int) -> void:
	for _i: int in range(frames):
		await process_frame


func _flat_dist(a: Vector3, b: Vector3) -> float:
	var dx: float = a.x - b.x
	var dz: float = a.z - b.z
	return sqrt(dx * dx + dz * dz)


func _basis_close(a: Basis, b: Basis, tol: float = 0.001) -> bool:
	return a.x.distance_to(b.x) <= tol and a.y.distance_to(b.y) <= tol and a.z.distance_to(b.z) <= tol


func _get_part_albedo(vis: Node, part_name: String) -> Color:
	var mesh := vis.call("get_part_mesh", part_name) as MeshInstance3D
	if mesh == null:
		return Color(-1.0, -1.0, -1.0, -1.0)
	var mat := mesh.get_active_material(0) as StandardMaterial3D
	if mat == null:
		return Color(-1.0, -1.0, -1.0, -1.0)
	return mat.albedo_color


func _colors_close(a: Color, b: Color, tol: float = 0.02) -> bool:
	return absf(a.r - b.r) <= tol and absf(a.g - b.g) <= tol and absf(a.b - b.b) <= tol


func _reset_scenario(player_pos: Vector3, player_yaw: float, opp_pos: Vector3, opp_yaw: float, ball_pos: Vector3, ball_vel: Vector3 = Vector3.ZERO, ai_on: bool = true) -> void:
	_player.set("spawn_position", player_pos)
	_player.set("spawn_yaw_rad", player_yaw)
	_player.call("reset_to_start")
	_player.velocity = Vector3.ZERO

	_opponent.spawn_position = opp_pos
	_opponent.spawn_yaw_rad = opp_yaw
	_opponent.set_ai_enabled(ai_on)
	_opponent.reset_to_start()
	_opponent.velocity = Vector3.ZERO

	_ball.call("request_serve", ball_pos, ball_vel, Vector3.ZERO, false)


func _restore_kickoff_spawns() -> void:
	_player.set("spawn_position", _match_ctrl.player_kickoff_pos)
	_player.set("spawn_yaw_rad", 0.0)
	_opponent.spawn_position = _match_ctrl.opponent_kickoff_pos
	_opponent.spawn_yaw_rad = PI
	_ball.set("spawn_position", _match_ctrl.ball_kickoff_pos)


func _run_all() -> void:
	print("=== validate_1v1 ===")

	# 1. Main scene setting & instantiation.
	var main_scene_path: String = str(ProjectSettings.get_setting("application/run/main_scene", ""))
	_check(main_scene_path == SCENE_PATH, "run/main_scene is %s (got %s)" % [SCENE_PATH, main_scene_path])

	var packed := load(SCENE_PATH) as PackedScene
	_check(packed != null, "Loaded %s" % SCENE_PATH)
	if packed == null:
		_finish()
		return

	_scene_root = packed.instantiate() as Node3D
	root.add_child(_scene_root)
	await _step_physics(4)
	await _step_process(2)

	_player = _scene_root.get_node_or_null("Player") as CharacterBody3D
	_player_vis = _scene_root.get_node_or_null("Player/PlayerVisual")
	_opponent = _scene_root.get_node_or_null("Opponent") as OpponentController
	_opponent_vis = _scene_root.get_node_or_null("Opponent/PlayerVisual")
	_ball = _scene_root.get_node_or_null("Ball") as RigidBody3D
	_east_goal_zone = _scene_root.get_node_or_null("EastGoal/GoalZone") as Area3D
	_west_goal_zone = _scene_root.get_node_or_null("WestGoal/GoalZone") as Area3D
	_camera = _scene_root.get_node_or_null("Camera3D") as Camera3D
	_match_ctrl = _scene_root.get_node_or_null("Match1v1Controller") as Match1v1Controller
	_score_label = _scene_root.get_node_or_null("HUD/ScoreLabel") as Label
	_banner_label = _scene_root.get_node_or_null("HUD/BannerLabel") as Label

	_check(_player != null, "Player node present")
	_check(_player_vis != null, "Player/PlayerVisual node present")
	_check(_opponent != null, "Opponent node present")
	_check(_opponent_vis != null, "Opponent/PlayerVisual node present")
	_check(_ball != null, "Ball node present")
	_check(_east_goal_zone != null, "EastGoal/GoalZone node present")
	_check(_west_goal_zone != null, "WestGoal/GoalZone node present")
	_check(_camera != null, "Camera3D node present")
	_check(_match_ctrl != null, "Match1v1Controller node present")
	_check(_score_label != null, "HUD/ScoreLabel node present")
	_check(_banner_label != null, "HUD/BannerLabel node present")

	if _player == null or _player_vis == null or _opponent == null or _opponent_vis == null or _ball == null or _east_goal_zone == null or _west_goal_zone == null or _camera == null or _match_ctrl == null or _score_label == null or _banner_label == null:
		_finish()
		return

	# Check initial HUD & tree order / bindings.
	_check(_score_label.text == "Player 0 - 0 Opponent", "Initial score text is 'Player 0 - 0 Opponent' (got '%s')" % _score_label.text)
	_check(_banner_label.text == "KICKOFF", "Initial banner text is 'KICKOFF' (got '%s')" % _banner_label.text)
	_check(_ball.get_index() < _player.get_index() and _ball.get_index() < _opponent.get_index(), "Ball appears before Player and Opponent in tree")
	_check(_player_vis.call("get_bound_ball") == _ball, "PlayerVisual auto-bound to Ball on frame 0")
	_check(_opponent_vis.call("get_bound_ball") == _ball, "Opponent PlayerVisual auto-bound to Ball on frame 0")

	var home_jersey: Color = _get_part_albedo(_player_vis, "Mesh_Jersey")
	var away_jersey: Color = _get_part_albedo(_opponent_vis, "Mesh_Jersey")
	_check(not _colors_close(home_jersey, away_jersey, 0.1), "Home and away kit jerseys are visually distinct (home=%s, away=%s)" % [home_jersey, away_jersey])

	# 2. Signal isolation (no cross-talk).
	_reset_scenario(Vector3(0.0, 0.0, 0.0), 0.0, Vector3(10.0, 0.0, 8.0), PI, Vector3(0.6, 0.2, 0.0), Vector3.ZERO, false)
	_player_vis.call("reset_visual")
	_opponent_vis.call("reset_visual")
	await _step_physics(2)
	await _step_process(1)
	_ball.call("request_kick", Vector3.RIGHT, 8.0, 0.0, false, 0.25, Vector3.ZERO, &"pass", _player)
	await _step_physics(2)
	await _step_process(1)
	_check(_player_vis.call("get_active_action_name") == &"KickPass", "Player kick activates PlayerVisual KickPass")
	_check(_opponent_vis.call("get_active_action_name") == &"", "Player kick does not cross-talk to Opponent PlayerVisual")

	_reset_scenario(Vector3(-10.0, 0.0, 8.0), 0.0, Vector3(0.0, 0.0, 0.0), PI, Vector3(-0.6, 0.2, 0.0), Vector3.ZERO, false)
	_player_vis.call("reset_visual")
	_opponent_vis.call("reset_visual")
	await _step_physics(2)
	await _step_process(1)
	_ball.call("request_kick", Vector3.LEFT, 9.0, 0.0, false, 0.25, Vector3.ZERO, &"shot", _opponent)
	await _step_physics(2)
	await _step_process(1)
	_check(_opponent_vis.call("get_active_action_name") == &"KickShot", "Opponent kick activates Opponent PlayerVisual KickShot")
	_check(_player_vis.call("get_active_action_name") == &"", "Opponent kick does not cross-talk to PlayerVisual")

	# 3. Shoulder-to-shoulder collision.
	_check(_player.collision_layer == 2 and _player.collision_mask == 3, "Player collision layer=2, mask=3")
	_check(_opponent.collision_layer == 2 and _opponent.collision_mask == 3, "Opponent collision layer=2, mask=3")
	_reset_scenario(Vector3(-2.0, 0.0, 0.0), 0.0, Vector3(2.0, 0.0, 0.0), PI, Vector3(12.0, 0.2, 8.0), Vector3.ZERO, false)
	_opponent.set_ai_enabled(true)
	await _step_physics(1)
	_opponent.set_ai_enabled(false)
	_reset_scenario(Vector3(-2.0, 0.0, 0.0), 0.0, Vector3(2.0, 0.0, 0.0), PI, Vector3(12.0, 0.2, 8.0), Vector3.ZERO, false)
	Input.action_press("move_right")
	var col_metrics: Dictionary = {"min_dist": INF, "max_y": 0.0}
	for _i: int in range(60):
		await physics_frame
		col_metrics["min_dist"] = minf(float(col_metrics["min_dist"]), _flat_dist(_player.global_position, _opponent.global_position))
		col_metrics["max_y"] = maxf(float(col_metrics["max_y"]), maxf(absf(_player.position.y), absf(_opponent.position.y)))
	Input.action_release("move_right")
	_check(float(col_metrics["min_dist"]) < 0.90, "Player and Opponent collided closely (min_dist=%.3f)" % float(col_metrics["min_dist"]))
	_check(float(col_metrics["min_dist"]) >= 0.65, "Player and Opponent separated without tunneling (min_dist=%.3f)" % float(col_metrics["min_dist"]))
	_check(float(col_metrics["max_y"]) < 0.01, "Actors remained grounded during collision (max_y=%.4f)" % float(col_metrics["max_y"]))

	# 4. Context-sensitive tackle check, standing tackle hit, and miss recovery penalty.
	_reset_scenario(Vector3(0.0, 0.0, 0.0), 0.0, Vector3(1.1, 0.0, 0.0), PI, Vector3(0.9, 0.2, 0.0), Vector3.ZERO, false)
	await _step_physics(2)
	_ball.call("request_kick", Vector3.LEFT, 0.1, 0.0, false, 0.05, Vector3.ZERO, &"pass", _opponent)
	await _step_physics(2)
	_check(bool(_player.call("should_tackle_instead_of_kick")) == true, "should_tackle_instead_of_kick() true when Opponent owns ball nearby")

	_player_vis.call("reset_visual")
	await _step_process(1)
	var hit_started: bool = bool(_player.call("try_standing_tackle"))
	await _step_physics(2)
	await _step_process(1)
	var ball_spd: float = Vector2(_ball.linear_velocity.x, _ball.linear_velocity.z).length()
	_check(hit_started, "Player standing tackle HIT started")
	_check(ball_spd >= 4.0 and _ball.linear_velocity.x > 3.5, "Standing tackle HIT dislodged ball eastward (vx=%.2f, spd=%.2f)" % [_ball.linear_velocity.x, ball_spd])
	_check(bool(_ball.call("is_actor_touch_locked", _opponent)), "Standing tackle HIT locked Opponent touches")
	_check(_opponent.is_staggered(), "Standing tackle HIT staggered Opponent")
	_check(_player_vis.call("get_active_action_name") == &"StandingTackle", "Standing tackle HIT played PlayerVisual StandingTackle")

	# Miss recovery penalty.
	_reset_scenario(Vector3(-4.0, 0.0, 0.0), 0.0, Vector3(12.0, 0.0, 2.0), PI, Vector3(12.0, 0.2, 0.0), Vector3.ZERO, false)
	await _step_physics(2)
	_player_vis.call("reset_visual")
	await _step_process(1)
	var miss_started: bool = bool(_player.call("try_standing_tackle"))
	await _step_process(1)
	_check(_player_vis.call("get_active_action_name") == &"StandingTackle", "Standing tackle MISS played PlayerVisual StandingTackle")
	await _step_physics(14)
	_check(miss_started and bool(_player.call("is_tackle_recovering")), "Standing tackle MISS entered recovery penalty")
	Input.action_press("move_right")
	await _step_physics(6)
	var miss_metrics: Dictionary = {"peak_speed": 0.0}
	for _i: int in range(10):
		await physics_frame
		miss_metrics["peak_speed"] = maxf(float(miss_metrics["peak_speed"]), Vector2(_player.velocity.x, _player.velocity.z).length())
	Input.action_release("move_right")
	_check(float(miss_metrics["peak_speed"]) < 2.5, "Tackle miss recovery speed capped < 2.5 m/s (got %.2f)" % float(miss_metrics["peak_speed"]))

	# 5. Opponent AI states: DEFEND_JOCKEY, PRESS_CONTEST -> TACKLE_LUNGE, CHASE_LOOSE, ATTACK_DRIBBLE, ATTACK_SHOOT.
	_reset_scenario(Vector3(-6.45, 0.0, 2.0), 0.0, Vector3(4.0, 0.0, -2.0), PI, Vector3(-6.0, 0.20, 2.0), Vector3.ZERO, true)
	var ai_flags: Dictionary = {
		"jockey": false,
		"press": false,
		"tackle": false,
		"chase": false,
		"dribble": false,
		"shoot": false,
		"shot_vx": 0.0,
	}
	for _i: int in range(45):
		await physics_frame
		if _opponent.get_ai_state() == OpponentController.AIState.DEFEND_JOCKEY:
			ai_flags["jockey"] = true
	_check(bool(ai_flags["jockey"]), "Opponent AI entered DEFEND_JOCKEY")

	_reset_scenario(Vector3(1.55, 0.0, 0.0), 0.0, Vector3(3.2, 0.0, 0.0), PI, Vector3(2.0, 0.20, 0.0), Vector3.ZERO, true)
	for _i: int in range(45):
		await physics_frame
		var st: OpponentController.AIState = _opponent.get_ai_state()
		if st == OpponentController.AIState.PRESS_CONTEST:
			ai_flags["press"] = true
		if st == OpponentController.AIState.TACKLE_LUNGE:
			ai_flags["tackle"] = true
	_check(bool(ai_flags["press"]), "Opponent AI entered PRESS_CONTEST")
	_check(bool(ai_flags["tackle"]), "Opponent AI transitioned PRESS_CONTEST -> TACKLE_LUNGE")

	_reset_scenario(Vector3(-12.0, 0.0, -6.0), 0.0, Vector3(6.0, 0.0, 0.0), PI, Vector3(0.0, 0.20, 3.0), Vector3.ZERO, true)
	for _i: int in range(90):
		await physics_frame
		if _opponent.get_ai_state() == OpponentController.AIState.CHASE_LOOSE:
			ai_flags["chase"] = true
		if (_ball.call("get_last_touch_actor") as Node3D) == _opponent:
			break
	_check(bool(ai_flags["chase"]), "Opponent AI entered CHASE_LOOSE")

	_reset_scenario(Vector3(8.0, 0.0, 6.0), 0.0, Vector3(5.55, 0.0, 0.0), PI, Vector3(5.0, 0.20, 0.0), Vector3.ZERO, true)
	for _i: int in range(60):
		await physics_frame
		if _opponent.get_ai_state() == OpponentController.AIState.ATTACK_DRIBBLE:
			ai_flags["dribble"] = true
			break
	_check(bool(ai_flags["dribble"]), "Opponent AI entered ATTACK_DRIBBLE")

	_reset_scenario(Vector3(8.0, 0.0, 6.0), 0.0, Vector3(-5.35, 0.0, 1.0), PI, Vector3(-6.0, 0.20, 1.0), Vector3.ZERO, true)
	for _i: int in range(60):
		await physics_frame
		if _opponent.get_ai_state() == OpponentController.AIState.ATTACK_SHOOT:
			ai_flags["shoot"] = true
		if _ball.linear_velocity.x < float(ai_flags["shot_vx"]):
			ai_flags["shot_vx"] = _ball.linear_velocity.x
	_check(bool(ai_flags["shoot"]), "Opponent AI entered ATTACK_SHOOT")
	_check(float(ai_flags["shot_vx"]) < -10.0, "Opponent AI shot West with vel.x < -10.0 (got %.2f)" % float(ai_flags["shot_vx"]))

	# 6. Dual-goal scoring loop & Match1v1Controller state transitions.
	_restore_kickoff_spawns()
	_match_ctrl.reset_match()
	await _step_physics(4)
	_check(_match_ctrl.get_match_state() == Match1v1Controller.MatchState.PLAYING, "Match starts in PLAYING after reset_match")

	# East goal (Player scores).
	_ball.call("request_serve", Vector3(18.5, 0.2, 0.0), Vector3(16.0, 0.0, 0.0), Vector3.ZERO, false)
	var east_flags: Dictionary = {"scored": false}
	for _i: int in range(45):
		await physics_frame
		if _match_ctrl.get_match_state() == Match1v1Controller.MatchState.GOAL_PAUSE:
			east_flags["scored"] = true
			break
	_check(bool(east_flags["scored"]), "East goal entered GOAL_PAUSE")
	_check(_match_ctrl.get_player_score() == 1 and _match_ctrl.get_opponent_score() == 0, "East goal updated score to 1-0")
	_check(_match_ctrl.get_score_text() == "Player 1 - 0 Opponent", "HUD ScoreLabel shows 'Player 1 - 0 Opponent'")
	_check(_match_ctrl.get_banner_text() == "PLAYER SCORES!" and _banner_label.visible, "HUD BannerLabel shows 'PLAYER SCORES!'")
	_check(not _opponent.is_ai_enabled(), "Opponent AI disabled during GOAL_PAUSE")

	# Wait for goal pause to elapse and auto-reset to kickoff, checking on the exact transition frame.
	var pause_frames: int = int(ceil(_match_ctrl.goal_pause_duration * 60.0)) + 20
	var returned_east: Dictionary = {"ok": false}
	for _i: int in range(pause_frames):
		await physics_frame
		if _match_ctrl.get_match_state() == Match1v1Controller.MatchState.PLAYING:
			returned_east["ok"] = true
			break
	_check(bool(returned_east["ok"]), "Returned to PLAYING after East goal pause")
	_check(_opponent.is_ai_enabled(), "Opponent AI re-enabled after kickoff reset")
	_check(_player.position.distance_to(_match_ctrl.player_kickoff_pos) < 0.05, "Player reset to kickoff position")
	_check(_opponent.position.distance_to(_match_ctrl.opponent_kickoff_pos) < 0.05, "Opponent reset to kickoff position")
	await _step_physics(2)
	_check(_flat_dist(_ball.global_position, _match_ctrl.ball_kickoff_pos) < 0.15, "Ball reset to kickoff position")

	# West goal (Opponent scores).
	_ball.call("request_serve", Vector3(-18.5, 0.2, 0.0), Vector3(-16.0, 0.0, 0.0), Vector3.ZERO, false)
	var west_flags: Dictionary = {"scored": false}
	for _i: int in range(45):
		await physics_frame
		if _match_ctrl.get_match_state() == Match1v1Controller.MatchState.GOAL_PAUSE:
			west_flags["scored"] = true
			break
	_check(bool(west_flags["scored"]), "West goal entered GOAL_PAUSE")
	_check(_match_ctrl.get_player_score() == 1 and _match_ctrl.get_opponent_score() == 1, "West goal updated score to 1-1")
	_check(_match_ctrl.get_score_text() == "Player 1 - 1 Opponent", "HUD ScoreLabel shows 'Player 1 - 1 Opponent'")
	_check(_match_ctrl.get_banner_text() == "OPPONENT SCORES!" and _banner_label.visible, "HUD BannerLabel shows 'OPPONENT SCORES!'")

	var returned_west: Dictionary = {"ok": false}
	for _i: int in range(pause_frames):
		await physics_frame
		if _match_ctrl.get_match_state() == Match1v1Controller.MatchState.PLAYING:
			returned_west["ok"] = true
			break
	_check(bool(returned_west["ok"]), "Returned to PLAYING after West goal pause")

	# reset_match() zeroes score and restores kickoff positions.
	_match_ctrl.reset_match()
	await _step_physics(4)
	_check(_match_ctrl.get_player_score() == 0 and _match_ctrl.get_opponent_score() == 0, "reset_match() zeroed scores")
	_check(_match_ctrl.get_score_text() == "Player 0 - 0 Opponent", "reset_match() restored score label")
	_check(_player.position.distance_to(_match_ctrl.player_kickoff_pos) < 0.05, "reset_match() restored Player kickoff pos")
	_check(_opponent.position.distance_to(_match_ctrl.opponent_kickoff_pos) < 0.05, "reset_match() restored Opponent kickoff pos")
	_check(_flat_dist(_ball.global_position, _match_ctrl.ball_kickoff_pos) < 0.15, "reset_match() restored Ball kickoff pos")

	# 7. Dynamic BroadcastCamera zoom & fixed basis lock.
	var expected_basis: Basis = _camera.global_transform.basis
	_reset_scenario(Vector3(-12.0, 0.0, 0.0), 0.0, Vector3(12.0, 0.0, 8.0), PI, Vector3(8.0, 0.2, 0.0), Vector3.ZERO, false)
	await _step_physics(90)
	var zoom_scale: float = float(_camera.call("get_current_zoom_scale"))
	_check(zoom_scale > 1.25, "BroadcastCamera zoomed out when Player & Ball separated (zoom=%.3f)" % zoom_scale)
	_check(_basis_close(_camera.global_transform.basis, expected_basis), "BroadcastCamera kept fixed basis locked")

	# 8. AI anti-spin stability test (ATTACK_DRIBBLE around blocker & DEFEND_JOCKEY near jockey_pt).
	_reset_scenario(Vector3(0.5, 0.0, 0.0), 0.0, Vector3(3.8, 0.0, 0.0), PI, Vector3(3.2, 0.2, 0.0), Vector3.ZERO, true)
	await _step_physics(2)
	var spin_metrics: Dictionary = {
		"prev_yaw": _opponent.rotation.y,
		"max_step": 0.0,
		"prev_sign": 0,
		"reversals": 0,
	}
	for _i: int in range(90):
		await physics_frame
		var cur_yaw: float = _opponent.rotation.y
		var step: float = angle_difference(float(spin_metrics["prev_yaw"]), cur_yaw)
		spin_metrics["prev_yaw"] = cur_yaw
		spin_metrics["max_step"] = maxf(float(spin_metrics["max_step"]), absf(step))
		if absf(step) > 0.08:
			var cur_sign: int = 1 if step > 0.0 else -1
			var prev_sign: int = int(spin_metrics["prev_sign"])
			if prev_sign != 0 and cur_sign != prev_sign:
				spin_metrics["reversals"] = int(spin_metrics["reversals"]) + 1
			spin_metrics["prev_sign"] = cur_sign
	_check(float(spin_metrics["max_step"]) <= 0.16, "AI dribble anti-spin max_frame_yaw_step <= 0.16 (got %.4f)" % float(spin_metrics["max_step"]))
	_check(int(spin_metrics["reversals"]) <= 4, "AI dribble anti-spin yaw_sign_reversals <= 4 (got %d)" % int(spin_metrics["reversals"]))

	# DEFEND_JOCKEY stability near jockey_pt.
	_reset_scenario(Vector3(-8.45, 0.0, 2.0), 0.0, Vector3(-4.8, 0.0, 1.75), PI, Vector3(-8.0, 0.2, 2.0), Vector3.ZERO, true)
	await _step_physics(2)
	var jockey_metrics: Dictionary = {
		"prev_yaw": _opponent.rotation.y,
		"max_step": 0.0,
	}
	for _i: int in range(40):
		await physics_frame
		var cur_yaw_j: float = _opponent.rotation.y
		var step_j: float = angle_difference(float(jockey_metrics["prev_yaw"]), cur_yaw_j)
		jockey_metrics["prev_yaw"] = cur_yaw_j
		jockey_metrics["max_step"] = maxf(float(jockey_metrics["max_step"]), absf(step_j))
	_check(float(jockey_metrics["max_step"]) <= 0.16, "AI DEFEND_JOCKEY stability max_frame_yaw_step <= 0.16 (got %.4f)" % float(jockey_metrics["max_step"]))

	_finish()


func _finish() -> void:
	if _scene_root != null:
		_scene_root.queue_free()
	if _failures.is_empty():
		print("VALIDATION PASSED: %d checks succeeded." % _checks)
		quit(0)
	else:
		printerr("VALIDATION FAILED: %d/%d checks failed." % [_failures.size(), _checks])
		for f: String in _failures:
			printerr("  - " + f)
		quit(1)
