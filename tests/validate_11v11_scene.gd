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
	var old_slot: int = ctrl.get_human_slot_index()
	var old_player_pos: Vector3 = player.global_position
	var switched: bool = ctrl.switch_to_nearest_teammate()
	var new_slot: int = ctrl.get_human_slot_index()
	all_actors = ctrl.get_all_actors()
	home_out = ctrl.get_home_outfield()
	var ctx_ref: MatchContext = ctrl.get_match_context()
	_check(switched, "switch_to_nearest_teammate() returns true when teammate is closer")
	_check(new_slot != old_slot, "switch_to_nearest_teammate() changed human slot (%d -> %d)" % [old_slot, new_slot])
	_check(home_out.size() == 10 and ctx_ref.home_outfield.size() == 10 and ctx_ref.home_outfield[new_slot] == player, "home_outfield keeps size 10 in exact slot order after nearest switch")
	_check(_is_finite_vec3(player.global_position), "Player position finite after teammate switch")
	_check(player.global_position.distance_to(old_player_pos) > 1.0, "Player moved to nearest teammate spot")

	var dup_pos: bool = false
	for i: int in range(all_actors.size()):
		for j: int in range(i + 1, all_actors.size()):
			if all_actors[i].global_position.distance_to(all_actors[j].global_position) < 0.05:
				dup_pos = true
	_check(not dup_pos, "No duplicate actor positions after teammate switch")

	# Test switch_to_slot(0) -> LB (DEF brain).
	var home_pool: Array[OpponentController] = ctrl.get_home_ai_pool()
	_check(home_pool.size() == 10, "Home AI pool has all 10 slot actors (got %d)" % home_pool.size())
	var took_lb: bool = ctrl.switch_to_slot(0)
	await _step_physics(2)
	_check(took_lb and ctrl.get_human_slot_index() == 0, "switch_to_slot(0) switches human to slot 0 (LB)")
	_check(home_coord.get_brain_line(player) == &"DEF", "Slot 0 maps to DEF brain line (got %s)" % [home_coord.get_brain_line(player)])
	_check(
		ctx_ref.home_outfield[0] == player and not home_pool[0].visible and home_pool[0].process_mode == Node.PROCESS_MODE_DISABLED,
		"Slot 0 AI is parked/disabled/hidden while human owns LB"
	)
	_check(
		home_pool[new_slot].visible and home_pool[new_slot].process_mode == Node.PROCESS_MODE_INHERIT,
		"Previous human slot AI (%d) restored cleanly" % new_slot
	)

	# Test switch_directional() switches cleanly to another teammate.
	var dir_slot_before: int = ctrl.get_human_slot_index()
	var dir_switched: bool = ctrl.switch_directional()
	var dir_slot_after: int = ctrl.get_human_slot_index()
	_check(dir_switched and dir_slot_after != dir_slot_before, "switch_directional() switches cleanly (%d -> %d)" % [dir_slot_before, dir_slot_after])
	_check(ctx_ref.home_outfield.size() == 10 and ctx_ref.home_outfield[dir_slot_after] == player, "Slot order preserved after switch_directional()")

	# Test all 5 smart camera modes (direct set_camera_mode + toggle_camera_mode cycle).
	var expected_cams: Array[String] = ["Player+Ball", "Ball TV", "Tactical TopDown", "Follow Carrier", "Free Roam"]
	_check(ctrl.get_camera_mode_name() == "Player+Ball", "Initial camera mode is Player+Ball (got %s)" % ctrl.get_camera_mode_name())
	_check(cam.process_mode == Node.PROCESS_MODE_ALWAYS, "11v11 Camera3D runs PROCESS_MODE_ALWAYS")

	ctrl.toggle_camera_mode()
	_check(ctrl.get_camera_mode_name() == "Ball TV", "Cycled camera mode 0->1 is Ball TV")
	_check(cam.get("target") == ball and cam.get("secondary_target") == null, "Ball TV targets Ball only")

	var cycle_ok: bool = true
	var seen_names: Array[String] = ["Player+Ball", "Ball TV"]
	for step_idx: int in range(2, 5):
		ctrl.toggle_camera_mode()
		var cname: String = ctrl.get_camera_mode_name()
		seen_names.append(cname)
		if cname != expected_cams[step_idx]:
			cycle_ok = false
	ctrl.toggle_camera_mode()
	if ctrl.get_camera_mode_name() != "Player+Ball":
		cycle_ok = false
	_check(cycle_ok, "toggle_camera_mode() cycles all 5 modes cleanly (%s)" % [str(seen_names)])

	# Direct set_camera_mode(2) -> Tactical TopDown moves overhead above pitch.
	ctrl.set_camera_mode(2)
	await _step_physics(15)
	var tac_y: float = cam.global_position.y
	_check(ctrl.get_camera_mode_name() == "Tactical TopDown" and tac_y > 30.0, "Tactical TopDown moves camera overhead (name=%s, y=%.2f)" % [ctrl.get_camera_mode_name(), tac_y])

	# Direct set_camera_mode(3) -> Follow Carrier moves lower than Tactical TopDown.
	ctrl.set_camera_mode(3)
	await _step_physics(15)
	_check(ctrl.get_camera_mode_name() == "Follow Carrier" and cam.global_position.y < tac_y - 5.0, "Follow Carrier drops close to action (y=%.2f)" % cam.global_position.y)

	# Direct set_camera_mode(4) -> Free Roam active.
	ctrl.set_camera_mode(4)
	_check(ctrl.get_camera_mode_name() == "Free Roam", "Direct set_camera_mode(4) activates Free Roam")

	# Back to Player+Ball.
	ctrl.set_camera_mode(0)
	_check(ctrl.get_camera_mode_name() == "Player+Ball" and cam.get("target") == player and cam.get("secondary_target") == ball, "set_camera_mode(0) restores Player+Ball")

	# Test pause toggle.
	ctrl.toggle_pause()
	_check(ctrl.is_match_paused() and paused, "toggle_pause() freezes scene tree")
	ctrl.toggle_pause()
	_check(not ctrl.is_match_paused() and not paused, "toggle_pause() cleanly unpauses scene tree")

	# Test time scale cycling: 1.0 -> 0.5 -> 0.25 -> 2.0 -> 1.0.
	var scale_seq: Array[float] = [ctrl.get_time_scale()]
	for _s: int in range(4):
		ctrl.cycle_time_scale()
		scale_seq.append(ctrl.get_time_scale())
	var expected_scales: Array[float] = [1.0, 0.5, 0.25, 2.0, 1.0]
	var scales_ok: bool = scale_seq.size() == expected_scales.size()
	if scales_ok:
		for k: int in range(expected_scales.size()):
			if absf(scale_seq[k] - expected_scales[k]) > 0.001:
				scales_ok = false
	_check(scales_ok, "cycle_time_scale() cycles 1.0->0.5->0.25->2.0->1.0 (got %s)" % [str(scale_seq)])

	# Test toggle_spectator_mode() (22 autonomous AI, Player parked/disabled/unregistered).
	ctrl.toggle_spectator_mode()
	var spec_actors: Array[CharacterBody3D] = ctrl.get_all_actors()
	var ball_reg: Variant = ball.get("_registered_actors")
	var player_unreg: bool = (ball_reg is Array) and not (ball_reg as Array).has(player)
	_check(
		ctrl.is_spectator_mode() and ctrl.get_human_slot_index() == -1 and not player.visible and player.process_mode == Node.PROCESS_MODE_DISABLED and player_unreg,
		"Spectator mode parks/disables/unregisters Player and sets slot -1"
	)
	_check(ctrl.get_camera_mode_name() == "Ball TV", "Spectator mode auto-switches camera to Ball TV")
	_check(spec_actors.size() == 22 and not spec_actors.has(player), "Spectator mode runs 22 active AI actors")

	var spec_nan: bool = false
	var spec_oob: bool = false
	for _sframe: int in range(60):
		await physics_frame
		if not _is_finite_vec3(ball.global_position):
			spec_nan = true
		if absf(ball.global_position.x) > PITCH_HALF_X + 3.0 or absf(ball.global_position.z) > PITCH_HALF_Z + 1.0:
			spec_oob = true
		for actor: CharacterBody3D in spec_actors:
			if not _is_finite_vec3(actor.global_position) or not _is_finite_vec3(actor.velocity):
				spec_nan = true
			if absf(actor.global_position.x) > PITCH_HALF_X + 0.5 or absf(actor.global_position.z) > PITCH_HALF_Z + 0.5:
				spec_oob = true
	_check(not spec_nan and not spec_oob, "Spectator mode steps 60 frames with zero NaN/OOB")

	ctrl.toggle_spectator_mode()
	await _step_physics(2)
	_check(
		not ctrl.is_spectator_mode() and ctrl.get_human_slot_index() >= 0 and player.visible and player.process_mode == Node.PROCESS_MODE_INHERIT and ctrl.get_camera_mode_name() == "Player+Ball",
		"Exiting spectator mode restores human control and Player+Ball camera (slot=%d)" % ctrl.get_human_slot_index()
	)

	# Test auto-switch on pass reception.
	var pass_from_slot: int = ctrl.get_human_slot_index()
	var recv_slot: int = (pass_from_slot + 3) % 10
	var recv_mate: OpponentController = home_pool[recv_slot]
	ball.emit_signal(&"actor_kick_executed", player, player.global_position, Vector3.RIGHT, &"pass", Vector3.ZERO)
	ball.emit_signal(&"actor_ball_received", recv_mate, recv_mate.global_position, Vector3.RIGHT, 8.0)
	await _step_physics(2)
	_check(
		ctrl.get_human_slot_index() == recv_slot,
		"Pass reception auto-switches human control to receiving teammate (%d -> %d)" % [pass_from_slot, recv_slot]
	)

	# Test reset_for_kickoff().
	ctrl.reset_for_kickoff()
	await _step_physics(3)
	all_actors = ctrl.get_all_actors()
	var reset_ok: bool = _is_finite_vec3(ball.global_position) and ball.global_position.distance_to(ctrl.ball_kickoff_pos) < 0.5
	for actor: CharacterBody3D in all_actors:
		var sp: Variant = actor.get("spawn_position")
		if sp is Vector3:
			if actor.global_position.distance_to(sp as Vector3) > 1.5:
				reset_ok = false
	_check(reset_ok, "reset_for_kickoff() resets all 22 actors and ball cleanly")

	if status_label != null:
		_check(
			status_label.text.contains("4-4-2") and status_label.text.contains("Poss:") and status_label.text.contains("Cam:") and status_label.text.contains("Speed:") and status_label.text.contains("Slot:"),
			"StatusLabel formatted properly (%s)" % status_label.text
		)

	# Test Step 004: Debug overlay cycle (OFF -> TACTICAL -> FULL -> OFF).
	var dbg_drawer: TacticalDebugDrawer = ctrl.get_debug_drawer()
	var cap_mgr: DebugCaptureManager = ctrl.get_capture_manager()
	_check(dbg_drawer != null and cap_mgr != null, "TacticalDebugDrawer and DebugCaptureManager initialized")
	if dbg_drawer != null and cap_mgr != null:
		var dbg_seq: Array[String] = [dbg_drawer.get_debug_level_name()]
		ctrl.cycle_debug_level()
		await process_frame
		dbg_seq.append(dbg_drawer.get_debug_level_name())
		ctrl.cycle_debug_level()
		await process_frame
		dbg_seq.append(dbg_drawer.get_debug_level_name())
		ctrl.cycle_debug_level()
		await process_frame
		dbg_seq.append(dbg_drawer.get_debug_level_name())
		_check(
			dbg_seq == ["OFF", "TACTICAL", "FULL", "OFF"],
			"cycle_debug_level() transitions OFF->TACTICAL->FULL->OFF (got %s)" % [str(dbg_seq)]
		)

		# Test toggle_auto_capture().
		var ac_init: bool = cap_mgr.is_auto_capture_enabled()
		var ac_on: bool = ctrl.toggle_auto_capture()
		var ac_off: bool = ctrl.toggle_auto_capture()
		_check(not ac_init and ac_on and not ac_off, "toggle_auto_capture() toggles cleanly off->on->off")

		# Test capture_debug_snapshot("test_verify") JSON schema & cleanup.
		var snap: Dictionary = ctrl.capture_debug_snapshot("test_verify")
		var json_path: String = str(snap.get("json_path", ""))
		var png_path: String = str(snap.get("png_path", ""))
		var json_ok: bool = bool(snap.get("json_saved", false)) and FileAccess.file_exists(json_path)
		var schema_ok: bool = false
		if json_ok:
			var raw_text: String = FileAccess.get_file_as_string(json_path)
			var parsed: Variant = JSON.parse_string(raw_text)
			if parsed is Dictionary:
				var d: Dictionary = parsed as Dictionary
				var has_core: bool = d.has("ball") and d.has("possession") and d.has("players") and d.has("recent_events") and (d["recent_events"] is Array)
				var players: Array = d.get("players", []) if (d.get("players", []) is Array) else []
				var seen_brains: Dictionary = {}
				for p: Variant in players:
					if p is Dictionary:
						seen_brains[str((p as Dictionary).get("brain", ""))] = true
				schema_ok = has_core and players.size() == 22 and seen_brains.has("DEF") and seen_brains.has("MID") and seen_brains.has("FWD") and seen_brains.has("GK")
		_check(
			json_ok and int(snap.get("player_count", 0)) == 22 and schema_ok,
			"capture_debug_snapshot JSON valid with 22 players covering DEF/MID/FWD/GK"
		)

		# Cleanup generated test files so debug_screenshots/ stays clean.
		if not json_path.is_empty() and FileAccess.file_exists(json_path):
			DirAccess.remove_absolute(json_path)
		if not png_path.is_empty() and FileAccess.file_exists(png_path):
			DirAccess.remove_absolute(png_path)

	# Verify _exit_tree() restores Engine.time_scale and paused state.
	ctrl.cycle_time_scale()
	ctrl.toggle_pause()
	scene_root.queue_free()
	await process_frame
	await process_frame
	_check(absf(Engine.time_scale - 1.0) < 0.001 and not paused, "_exit_tree() restores time_scale=1.0 and paused=false")
	_finish()


func _finish() -> void:
	print("=== validate_11v11_scene DONE: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
