extends SceneTree

const SCENE_PATH: String = "res://tests/test_11v11.tscn"
const PITCH_HALF_X: float = 52.5
const PITCH_HALF_Z: float = 34.0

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


func _is_finite_vec3(v: Vector3) -> bool:
	return is_finite(v.x) and is_finite(v.y) and is_finite(v.z)


func _step_physics(frames: int) -> void:
	for _i: int in range(frames):
		await physics_frame


func _run_all() -> void:
	print("=== validate_11v11_scene ===")

	var main_scene: String = str(ProjectSettings.get_setting("application/run/main_scene", ""))
	_check(main_scene == SCENE_PATH, "run/main_scene is %s (got %s)" % [SCENE_PATH, main_scene])

	var packed := load(SCENE_PATH) as PackedScene
	_check(packed != null, "Loaded %s" % SCENE_PATH)
	if packed == null:
		_finish()
		return

	var scene_root := packed.instantiate() as Node3D
	root.add_child(scene_root)
	await _step_physics(4)

	var ctrl := scene_root.get_node_or_null("Match11v11Controller") as Match11v11Controller
	var player := scene_root.get_node_or_null("Player") as CharacterBody3D
	var home_gk := scene_root.get_node_or_null("HomeGK") as GoalkeeperController
	var away_gk := scene_root.get_node_or_null("AwayGK") as GoalkeeperController
	var ball := scene_root.get_node_or_null("Ball") as RigidBody3D
	var cam := scene_root.get_node_or_null("Camera3D") as Camera3D
	var status_label := scene_root.get_node_or_null("HUD/StatusLabel") as Label

	_check(ctrl != null, "Match11v11Controller present")
	_check(player != null and home_gk != null and away_gk != null and ball != null and cam != null, "Core scene nodes present")
	_check(status_label != null, "HUD/StatusLabel present")
	if ctrl == null or player == null or home_gk == null or away_gk == null or ball == null or cam == null:
		_finish()
		return

	var home_out: Array[CharacterBody3D] = ctrl.get_home_outfield()
	var away_out: Array[CharacterBody3D] = ctrl.get_away_outfield()
	var all_actors: Array[CharacterBody3D] = ctrl.get_all_actors()
	_check(home_out.size() == 10, "10 Home outfield players (got %d)" % home_out.size())
	_check(away_out.size() == 10, "10 Away outfield players (got %d)" % away_out.size())
	_check(all_actors.size() == 22, "22 total actors spawned (got %d)" % all_actors.size())
	_check(home_out.has(player), "Human Player included in Home outfield")

	var visuals_ok: bool = true
	for actor: CharacterBody3D in all_actors:
		if actor is GoalkeeperController:
			var gvis := actor.get_node_or_null("GoalkeeperVisual")
			if gvis == null or (gvis.has_method("get_bound_ball") and gvis.call("get_bound_ball") != ball):
				visuals_ok = false
		else:
			var pvis := actor.get_node_or_null("PlayerVisual")
			if pvis == null or (pvis.has_method("get_bound_ball") and pvis.call("get_bound_ball") != ball):
				visuals_ok = false
	_check(visuals_ok, "All 22 actors have PlayerVisual/GoalkeeperVisual bound to Ball")

	var home_coord: TeamCoordinator = ctrl.get_home_coordinator()
	var away_coord: TeamCoordinator = ctrl.get_away_coordinator()
	_check(home_coord != null and home_coord.get_effective_formation() == FormationData.FormationType.ELEVEN_442, "HomeCoordinator uses ELEVEN_442")
	_check(away_coord != null and away_coord.get_effective_formation() == FormationData.FormationType.ELEVEN_442, "AwayCoordinator uses ELEVEN_442")

	# Step 180 physics frames (3.0 s) and monitor bounds, NaN, and false GK dives.
	var any_oob: bool = false
	var any_nan: bool = false
	var any_gk_dive: bool = false
	for _frame: int in range(180):
		await physics_frame
		if not _is_finite_vec3(ball.global_position):
			any_nan = true
		if absf(ball.global_position.x) > PITCH_HALF_X + 3.0 or absf(ball.global_position.z) > PITCH_HALF_Z + 1.0:
			any_oob = true
		for actor: CharacterBody3D in all_actors:
			if not _is_finite_vec3(actor.global_position) or not _is_finite_vec3(actor.velocity):
				any_nan = true
			if absf(actor.global_position.x) > PITCH_HALF_X + 0.5 or absf(actor.global_position.z) > PITCH_HALF_Z + 0.5:
				any_oob = true
		var hs: int = int(home_gk.get_gk_state())
		var aws: int = int(away_gk.get_gk_state())
		if hs == GoalkeeperController.GKState.DIVE_LOW or hs == GoalkeeperController.GKState.DIVE_HIGH:
			any_gk_dive = true
		if aws == GoalkeeperController.GKState.DIVE_LOW or aws == GoalkeeperController.GKState.DIVE_HIGH:
			any_gk_dive = true

	_check(not any_nan, "Zero NaN actor/ball positions over 180 frames")
	_check(not any_oob, "Zero OOB actor/ball positions over 180 frames")
	_check(not any_gk_dive, "Zero false GK dives during initial 3.0 s")

	# Test switch_to_nearest_teammate() after moving Player far away from Ball.
	player.global_position = Vector3(-40.0, 0.0, -25.0)
	player.velocity = Vector3.ZERO
	await _step_physics(2)
	var old_player_pos: Vector3 = player.global_position
	var switched: bool = ctrl.switch_to_nearest_teammate()
	_check(switched, "switch_to_nearest_teammate() returns true when teammate is closer")
	_check(_is_finite_vec3(player.global_position), "Player position finite after teammate switch")
	_check(player.global_position.distance_to(old_player_pos) > 1.0, "Player moved to nearest teammate spot")

	var dup_pos: bool = false
	for i: int in range(all_actors.size()):
		for j: int in range(i + 1, all_actors.size()):
			if all_actors[i].global_position.distance_to(all_actors[j].global_position) < 0.05:
				dup_pos = true
	_check(not dup_pos, "No duplicate actor positions after teammate switch")

	# Test toggle_camera_mode().
	_check(ctrl.get_camera_mode_name() == "Player + Ball", "Initial camera mode is Player + Ball")
	ctrl.toggle_camera_mode()
	_check(ctrl.get_camera_mode_name() == "Ball TV", "Toggled camera mode is Ball TV")
	_check(cam.get("target") == ball and cam.get("secondary_target") == null, "Ball TV targets Ball only")
	ctrl.toggle_camera_mode()
	_check(ctrl.get_camera_mode_name() == "Player + Ball", "Toggled back to Player + Ball")
	_check(cam.get("target") == player and cam.get("secondary_target") == ball, "Player + Ball targets Player + Ball")

	# Test reset_for_kickoff().
	ctrl.reset_for_kickoff()
	await _step_physics(3)
	var reset_ok: bool = _is_finite_vec3(ball.global_position) and ball.global_position.distance_to(ctrl.ball_kickoff_pos) < 0.5
	for actor: CharacterBody3D in all_actors:
		var sp: Variant = actor.get("spawn_position")
		if sp is Vector3:
			if actor.global_position.distance_to(sp as Vector3) > 1.5:
				reset_ok = false
	_check(reset_ok, "reset_for_kickoff() resets all 22 actors and ball cleanly")

	if status_label != null:
		_check(status_label.text.contains("4-4-2") and status_label.text.contains("Poss:") and status_label.text.contains("Cam:") and status_label.text.contains("Slot:"), "StatusLabel formatted properly (%s)" % status_label.text)

	scene_root.queue_free()
	_finish()


func _finish() -> void:
	print("=== validate_11v11_scene DONE: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
