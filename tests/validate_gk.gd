extends SceneTree

const SCENE_PATH: String = "res://tests/test_1v1_gk.tscn"
const EXPECTED_GK_PARTS: Array[String] = [
	"Mesh_Body",
	"Mesh_Hair",
	"Mesh_Jersey",
	"Mesh_Shorts",
	"Mesh_Socks",
	"Mesh_Boots",
	"Mesh_Gloves",
]

var _failures: Array[String] = []
var _checks: int = 0

var _scene_root: Node3D = null
var _player: CharacterBody3D = null
var _opponent: OpponentController = null
var _home_gk: GoalkeeperController = null
var _away_gk: GoalkeeperController = null
var _home_gk_vis: GoalkeeperVisual = null
var _away_gk_vis: GoalkeeperVisual = null
var _ball: RigidBody3D = null
var _east_goal_zone: Area3D = null
var _west_goal_zone: Area3D = null
var _match_ctrl: Match1v1Controller = null
var _score_label: Label = null
var _banner_label: Label = null

var _events: Dictionary = {
	"caught_by": null,
	"parried_by": null,
	"distributed_by": null,
	"distributed_type": &"",
	"dive_started_home": false,
	"dive_started_away": false,
	"dive_state_away": &"",
}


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


func _get_part_albedo(vis: Node, part_name: String) -> Color:
	var mesh := vis.call("get_part_mesh", part_name) as MeshInstance3D
	if mesh == null:
		return Color(-1.0, -1.0, -1.0, -1.0)
	var mat := mesh.get_active_material(0) as StandardMaterial3D
	if mat == null:
		return Color(-1.0, -1.0, -1.0, -1.0)
	return mat.albedo_color


func _colors_close(a: Color, b: Color, tol: float = 0.03) -> bool:
	return absf(a.r - b.r) <= tol and absf(a.g - b.g) <= tol and absf(a.b - b.b) <= tol


func _clear_events() -> void:
	_events["caught_by"] = null
	_events["parried_by"] = null
	_events["distributed_by"] = null
	_events["distributed_type"] = &""
	_events["dive_started_home"] = false
	_events["dive_started_away"] = false
	_events["dive_state_away"] = &""


func _reset_actors(
	player_pos: Vector3,
	player_yaw: float,
	opp_pos: Vector3,
	opp_yaw: float,
	home_gk_pos: Vector3,
	away_gk_pos: Vector3,
	ball_pos: Vector3,
	ball_vel: Vector3 = Vector3.ZERO,
	ball_ang_vel: Vector3 = Vector3.ZERO,
	opp_ai: bool = false,
	home_gk_ai: bool = true,
	away_gk_ai: bool = true
) -> void:
	_player.set("spawn_position", player_pos)
	_player.set("spawn_yaw_rad", player_yaw)
	_player.call("reset_to_start")
	_player.velocity = Vector3.ZERO

	_opponent.spawn_position = opp_pos
	_opponent.spawn_yaw_rad = opp_yaw
	_opponent.set_ai_enabled(opp_ai)
	_opponent.reset_to_start()
	_opponent.velocity = Vector3.ZERO

	_home_gk.spawn_position = home_gk_pos
	_home_gk.spawn_yaw_rad = 0.0
	_home_gk.set_ai_enabled(home_gk_ai)
	_home_gk.reset_to_start()
	_home_gk.velocity = Vector3.ZERO

	_away_gk.spawn_position = away_gk_pos
	_away_gk.spawn_yaw_rad = PI
	_away_gk.set_ai_enabled(away_gk_ai)
	_away_gk.reset_to_start()
	_away_gk.velocity = Vector3.ZERO

	_ball.call("request_serve", ball_pos, ball_vel, ball_ang_vel, false)


func _restore_kickoff_spawns() -> void:
	_player.set("spawn_position", _match_ctrl.player_kickoff_pos)
	_player.set("spawn_yaw_rad", 0.0)
	_opponent.spawn_position = _match_ctrl.opponent_kickoff_pos
	_opponent.spawn_yaw_rad = PI
	_home_gk.spawn_position = _match_ctrl.home_gk_kickoff_pos
	_home_gk.spawn_yaw_rad = 0.0
	_away_gk.spawn_position = _match_ctrl.away_gk_kickoff_pos
	_away_gk.spawn_yaw_rad = PI
	_ball.set("spawn_position", _match_ctrl.ball_kickoff_pos)


func _run_all() -> void:
	print("=== validate_gk ===")

	# 1. Scene & visual setup.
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
	_opponent = _scene_root.get_node_or_null("Opponent") as OpponentController
	_home_gk = _scene_root.get_node_or_null("HomeGK") as GoalkeeperController
	_away_gk = _scene_root.get_node_or_null("AwayGK") as GoalkeeperController
	_home_gk_vis = _scene_root.get_node_or_null("HomeGK/GoalkeeperVisual") as GoalkeeperVisual
	_away_gk_vis = _scene_root.get_node_or_null("AwayGK/GoalkeeperVisual") as GoalkeeperVisual
	_ball = _scene_root.get_node_or_null("Ball") as RigidBody3D
	_east_goal_zone = _scene_root.get_node_or_null("EastGoal/GoalZone") as Area3D
	_west_goal_zone = _scene_root.get_node_or_null("WestGoal/GoalZone") as Area3D
	_match_ctrl = _scene_root.get_node_or_null("Match1v1Controller") as Match1v1Controller
	_score_label = _scene_root.get_node_or_null("HUD/ScoreLabel") as Label
	_banner_label = _scene_root.get_node_or_null("HUD/BannerLabel") as Label

	_check(_player != null, "Player node present")
	_check(_opponent != null, "Opponent node present")
	_check(_home_gk != null, "HomeGK node present")
	_check(_away_gk != null, "AwayGK node present")
	_check(_home_gk_vis != null, "HomeGK/GoalkeeperVisual node present")
	_check(_away_gk_vis != null, "AwayGK/GoalkeeperVisual node present")
	_check(_ball != null, "Ball node present")
	_check(_east_goal_zone != null, "EastGoal/GoalZone node present")
	_check(_west_goal_zone != null, "WestGoal/GoalZone node present")
	_check(_match_ctrl != null, "Match1v1Controller node present")
	_check(_score_label != null and _banner_label != null, "HUD labels present")

	if _player == null or _opponent == null or _home_gk == null or _away_gk == null or _home_gk_vis == null or _away_gk_vis == null or _ball == null or _east_goal_zone == null or _west_goal_zone == null or _match_ctrl == null or _score_label == null or _banner_label == null:
		_finish()
		return

	_check(_ball.get_index() < _player.get_index() and _ball.get_index() < _opponent.get_index() and _ball.get_index() < _home_gk.get_index() and _ball.get_index() < _away_gk.get_index(), "Ball appears before all 4 actors in scene tree")
	_check(_home_gk_vis.get_bound_ball() == _ball, "HomeGK GoalkeeperVisual auto-bound to Ball")
	_check(_away_gk_vis.get_bound_ball() == _ball, "AwayGK GoalkeeperVisual auto-bound to Ball")

	var home_parts_ok: bool = true
	var away_parts_ok: bool = true
	for part_name: String in EXPECTED_GK_PARTS:
		if _home_gk_vis.get_part_mesh(part_name) == null:
			home_parts_ok = false
		if _away_gk_vis.get_part_mesh(part_name) == null:
			away_parts_ok = false
	_check(home_parts_ok, "HomeGK rig has all 7 modular meshes including Mesh_Gloves")
	_check(away_parts_ok, "AwayGK rig has all 7 modular meshes including Mesh_Gloves")

	var home_jersey: Color = _get_part_albedo(_home_gk_vis, "Mesh_Jersey")
	var away_jersey: Color = _get_part_albedo(_away_gk_vis, "Mesh_Jersey")
	var home_gloves: Color = _get_part_albedo(_home_gk_vis, "Mesh_Gloves")
	var away_gloves: Color = _get_part_albedo(_away_gk_vis, "Mesh_Gloves")
	_check(not _colors_close(home_jersey, away_jersey, 0.15), "HomeGK and AwayGK jerseys are distinct (home=%s, away=%s)" % [home_jersey, away_jersey])
	_check(not _colors_close(home_gloves, away_gloves, 0.15), "HomeGK and AwayGK gloves are distinct (home=%s, away=%s)" % [home_gloves, away_gloves])

	# Connect event spies (using Dictionary for GDScript 4 lambda mutability).
	_ball.connect(&"gk_ball_caught", func(keeper: Node3D, _pos: Vector3) -> void:
		_events["caught_by"] = keeper
	)
	_ball.connect(&"gk_ball_parried", func(keeper: Node3D, _pos: Vector3, _dir: Vector3) -> void:
		_events["parried_by"] = keeper
	)
	_ball.connect(&"gk_ball_distributed", func(keeper: Node3D, _pos: Vector3, _dir: Vector3, dist_type: StringName) -> void:
		_events["distributed_by"] = keeper
		_events["distributed_type"] = dist_type
	)
	_home_gk.connect(&"gk_dive_started", func(_side: StringName, _is_high: bool, _target: Vector3) -> void:
		_events["dive_started_home"] = true
	)
	_away_gk.connect(&"gk_dive_started", func(_side: StringName, is_high: bool, _target: Vector3) -> void:
		_events["dive_started_away"] = true
		_events["dive_state_away"] = &"DIVE_HIGH" if is_high else &"DIVE_LOW"
	)

	# 2. 20-step trajectory predictor (predict_goal_crossing).
	var pred_straight: Dictionary = _away_gk.predict_goal_crossing(Vector3(8.0, 0.5, 0.5), Vector3(18.0, 2.0, 0.0), Vector3.ZERO)
	_check(bool(pred_straight.get("will_cross", false)), "Predictor detects straight shot toward East goal")
	_check(absf(float(pred_straight.get("cross_z", 99.0)) - 0.5) < 0.25, "Predictor straight cross_z accurate (got %.3f)" % float(pred_straight.get("cross_z", 99.0)))
	var cross_y: float = float(pred_straight.get("cross_y", -1.0))
	_check(cross_y > 0.0 and cross_y < 2.44, "Predictor straight cross_y within goal height (got %.3f)" % cross_y)

	var pred_curl: Dictionary = _away_gk.predict_goal_crossing(Vector3(8.0, 0.5, 0.5), Vector3(18.0, 2.0, 0.0), Vector3(0.0, 18.0, 0.0))
	var curl_dz: float = absf(float(pred_curl.get("cross_z", 0.0)) - float(pred_straight.get("cross_z", 0.0)))
	_check(bool(pred_curl.get("will_cross", false)) and curl_dz > 0.15, "Predictor captures Magnus spin deflection (dz=%.3f m)" % curl_dz)

	var pred_wide: Dictionary = _away_gk.predict_goal_crossing(Vector3(8.0, 0.5, 0.0), Vector3(18.0, 1.0, 12.0), Vector3.ZERO)
	_check(not bool(pred_wide.get("will_cross", true)), "Predictor rejects wide shot missing East goal")

	# 3a. AwayGK catch, glove hold, Opponent SUPPORT_GK_BUILDUP & natural distribution.
	_clear_events()
	_reset_actors(Vector3(-8.0, 0.0, 0.0), 0.0, Vector3(6.0, 0.0, 0.0), PI, Vector3(-18.6, 0.0, 0.0), Vector3(18.6, 0.0, 0.0), Vector3(9.0, 0.5, 0.0), Vector3(13.5, 0.8, 0.0), Vector3.ZERO, true, true, true)
	var catch_away: Dictionary = {
		"held_seen": false,
		"hold_scan_seen": false,
		"support_seen": false,
		"hold_pos_err": 999.0,
		"save_banner_seen": false,
		"dist_action": &"",
	}
	for _i: int in range(210):
		await physics_frame
		if _events["caught_by"] == _away_gk and bool(_ball.call("is_held_by_gk")):
			catch_away["held_seen"] = true
			if _away_gk.get_gk_state() == GoalkeeperController.GKState.HOLD_SCAN:
				catch_away["hold_scan_seen"] = true
				var err: float = _ball.global_position.distance_to(_away_gk.get_ball_hold_world_position())
				catch_away["hold_pos_err"] = minf(float(catch_away["hold_pos_err"]), err)
			if _opponent.get_ai_state() == OpponentController.AIState.SUPPORT_GK_BUILDUP:
				catch_away["support_seen"] = true
			if _match_ctrl.get_banner_text() == "SAVE!" and _banner_label.visible:
				catch_away["save_banner_seen"] = true
		if _away_gk_vis.get_active_action_name() == &"GK_ThrowPass" or _away_gk_vis.get_active_action_name() == &"GK_DropKick":
			catch_away["dist_action"] = _away_gk_vis.get_active_action_name()
		if _events["distributed_by"] == _away_gk:
			break
	_check(_events["caught_by"] == _away_gk, "AwayGK caught moderate central shot")
	_check(bool(catch_away["held_seen"]) and bool(catch_away["hold_scan_seen"]), "AwayGK entered HOLD_SCAN with ball held")
	_check(float(catch_away["hold_pos_err"]) < 0.35, "Ball stayed physically near AwayGK hold position (min_err=%.3f m)" % float(catch_away["hold_pos_err"]))
	_check(bool(catch_away["support_seen"]), "Opponent entered SUPPORT_GK_BUILDUP during AwayGK hold")
	_check(bool(catch_away["save_banner_seen"]), "Match1v1Controller displayed SAVE! banner on catch")
	_check(_events["distributed_by"] == _away_gk, "AwayGK naturally distributed ball to Opponent (type=%s)" % str(_events["distributed_type"]))

	# 3b. HomeGK catch, unstealable hold vs Opponent & distribution to Player.
	_clear_events()
	_reset_actors(Vector3(-6.0, 0.0, 3.0), 0.0, Vector3(-14.5, 0.0, 4.5), PI, Vector3(-18.6, 0.0, 0.0), Vector3(18.6, 0.0, 0.0), Vector3(-9.0, 0.5, 0.0), Vector3(-13.5, 0.8, 0.0), Vector3.ZERO, true, true, true)
	var catch_home: Dictionary = {"held_seen": false, "stolen": false}
	for _i: int in range(210):
		await physics_frame
		if _events["caught_by"] == _home_gk and _events["distributed_by"] != _home_gk:
			catch_home["held_seen"] = true
			if not bool(_ball.call("is_held_by_gk")) or _ball.call("get_gk_holder") != _home_gk:
				catch_home["stolen"] = true
		if _events["distributed_by"] == _home_gk:
			break
	_check(_events["caught_by"] == _home_gk, "HomeGK caught moderate central shot")
	_check(bool(catch_home["held_seen"]) and not bool(catch_home["stolen"]), "HomeGK held ball cleanly without Opponent stealing")
	_check(_events["distributed_by"] == _home_gk, "HomeGK distributed ball toward Player (type=%s)" % str(_events["distributed_type"]))

	# 4. Hard corner dive & flank parry.
	_clear_events()
	_reset_actors(Vector3(-8.0, 0.0, 0.0), 0.0, Vector3(12.0, 0.0, 6.0), PI, Vector3(-18.6, 0.0, 0.0), Vector3(18.6, 0.0, 0.0), Vector3(11.0, 0.45, 0.0), Vector3(22.0, 0.8, 5.2), Vector3.ZERO, false, true, true)
	var parry_info: Dictionary = {"deflect_vx": 0.0, "deflect_abs_vz": 0.0, "dive_seen": false, "max_x": 0.0, "end_state": &""}
	for _i: int in range(90):
		await physics_frame
		parry_info["max_x"] = maxf(float(parry_info["max_x"]), _ball.global_position.x)
		parry_info["end_state"] = _away_gk.get_gk_state_name()
		if _away_gk.is_diving() or bool(_events["dive_started_away"]):
			parry_info["dive_seen"] = true
		if _events["parried_by"] == _away_gk:
			await physics_frame
			parry_info["deflect_vx"] = _ball.linear_velocity.x
			parry_info["deflect_abs_vz"] = absf(_ball.linear_velocity.z)
			break
	_check(bool(parry_info["dive_seen"]), "AwayGK initiated dive on hard corner shot (state=%s, end=%s, max_x=%.2f)" % [str(_events["dive_state_away"]), str(parry_info["end_state"]), float(parry_info["max_x"])])
	_check(_events["parried_by"] == _away_gk, "AwayGK parried hard corner shot (caught_by=%s, end=%s, ball=%s, gk=%s)" % [str(_events["caught_by"]), str(parry_info["end_state"]), _ball.global_position, _away_gk.global_position])
	_check(float(parry_info["deflect_vx"]) < 0.0 or float(parry_info["deflect_abs_vz"]) > 3.0, "Parried ball deflected outward away from goal (vx=%.2f, |vz|=%.2f)" % [float(parry_info["deflect_vx"]), float(parry_info["deflect_abs_vz"])])

	# 5. Scoreability / fair beatable GK (upper-90 unstoppable shot).
	_restore_kickoff_spawns()
	_match_ctrl.reset_match()
	await _step_physics(4)
	_clear_events()
	_ball.call("request_serve", Vector3(13.5, 0.55, 0.8), Vector3(26.0, 6.2, 8.2), Vector3.ZERO, false)
	var upper90: Dictionary = {"scored": false, "max_x": 0.0, "cross_y": 0.0, "cross_z": 0.0}
	for _i: int in range(60):
		await physics_frame
		if _ball.global_position.x > float(upper90["max_x"]):
			upper90["max_x"] = _ball.global_position.x
			upper90["cross_y"] = _ball.global_position.y
			upper90["cross_z"] = _ball.global_position.z
		if _match_ctrl.get_match_state() == Match1v1Controller.MatchState.GOAL_PAUSE:
			upper90["scored"] = true
			break
	_check(bool(upper90["scored"]), "Extreme upper-90 shot beat AwayGK and entered GOAL_PAUSE (max_x=%.2f, y=%.2f, z=%.2f, caught=%s, parried=%s)" % [float(upper90["max_x"]), float(upper90["cross_y"]), float(upper90["cross_z"]), str(_events["caught_by"]), str(_events["parried_by"])])
	_check(_match_ctrl.get_player_score() == 1, "Player score incremented to 1 after upper-90 goal")
	_check(not _opponent.is_ai_enabled() and not _home_gk.is_ai_enabled() and not _away_gk.is_ai_enabled(), "Opponent, HomeGK, and AwayGK disabled during GOAL_PAUSE")

	var pause_frames: int = int(ceil(_match_ctrl.goal_pause_duration * 60.0)) + 20
	var resumed: Dictionary = {"ok": false}
	for _i: int in range(pause_frames):
		await physics_frame
		if _match_ctrl.get_match_state() == Match1v1Controller.MatchState.PLAYING:
			resumed["ok"] = true
			break
	_check(bool(resumed["ok"]), "Match returned to PLAYING after GOAL_PAUSE")
	_check(_opponent.is_ai_enabled() and _home_gk.is_ai_enabled() and _away_gk.is_ai_enabled(), "All AI actors re-enabled after kickoff reset")
	_check(_home_gk.position.distance_to(_match_ctrl.home_gk_kickoff_pos) < 0.05, "HomeGK reset to kickoff position (got %s)" % _home_gk.position)
	_check(_away_gk.position.distance_to(_match_ctrl.away_gk_kickoff_pos) < 0.05, "AwayGK reset to kickoff position (got %s)" % _away_gk.position)
	_check(_player.position.distance_to(_match_ctrl.player_kickoff_pos) < 0.05 and _opponent.position.distance_to(_match_ctrl.opponent_kickoff_pos) < 0.05, "Outfield actors reset to kickoff positions")

	# 6a. Opponent far-corner aiming vs HomeGK shifted to z = +2.2.
	_reset_actors(Vector3(10.0, 0.0, 8.0), 0.0, Vector3(-5.35, 0.0, 0.0), PI, Vector3(-18.6, 0.0, 2.2), Vector3(18.6, 0.0, 0.0), Vector3(-6.0, 0.2, 0.0), Vector3.ZERO, Vector3.ZERO, true, false, false)
	var opp_corner: Dictionary = {"shot_vz": 0.0, "shot_vx": 0.0, "fired": false}
	for _i: int in range(60):
		await physics_frame
		if _ball.linear_velocity.x < -10.0:
			opp_corner["shot_vx"] = _ball.linear_velocity.x
			opp_corner["shot_vz"] = _ball.linear_velocity.z
			opp_corner["fired"] = true
			break
	_check(bool(opp_corner["fired"]), "Opponent fired shot vs off-center HomeGK (vx=%.2f)" % float(opp_corner["shot_vx"]))
	_check(float(opp_corner["shot_vz"]) < 0.0, "Opponent aimed away from shifted HomeGK (+Z) toward far corner (vz=%.2f)" % float(opp_corner["shot_vz"]))

	# 6b. Opponent chip vs rushed-out HomeGK (x = -13.0).
	_reset_actors(Vector3(10.0, 0.0, 8.0), 0.0, Vector3(-5.35, 0.0, 0.0), PI, Vector3(-13.0, 0.0, 0.0), Vector3(18.6, 0.0, 0.0), Vector3(-6.0, 0.2, 0.0), Vector3.ZERO, Vector3.ZERO, true, false, false)
	var opp_chip: Dictionary = {"chip_vy": 0.0, "lob_seen": false}
	for _i: int in range(60):
		await physics_frame
		if _opponent.get_active_kick_type() == &"lob":
			opp_chip["lob_seen"] = true
		if _ball.linear_velocity.y > float(opp_chip["chip_vy"]):
			opp_chip["chip_vy"] = _ball.linear_velocity.y
		if _ball.linear_velocity.y > 4.5 and _ball.linear_velocity.x < -5.0:
			opp_chip["lob_seen"] = true
			break
	_check(bool(opp_chip["lob_seen"]) or float(opp_chip["chip_vy"]) > 4.0, "Opponent attempted chip lob vs rushed-out HomeGK (max_vy=%.2f)" % float(opp_chip["chip_vy"]))

	# 7. Anti-spin stability for both GKs in SET_POSITION watching oscillating lateral ball.
	_reset_actors(Vector3(-4.0, 0.0, 8.0), 0.0, Vector3(4.0, 0.0, -8.0), PI, Vector3(-18.6, 0.0, 0.0), Vector3(18.6, 0.0, 0.0), Vector3(0.0, 0.2, 0.0), Vector3.ZERO, Vector3.ZERO, false, true, true)
	await _step_physics(2)
	var stab: Dictionary = {
		"home_prev": _home_gk.rotation.y,
		"away_prev": _away_gk.rotation.y,
		"home_max_step": 0.0,
		"away_max_step": 0.0,
	}
	for i: int in range(60):
		var osc_z: float = sin(float(i) * 0.28) * 6.0
		_ball.call("request_serve", Vector3(0.0, 0.2, osc_z), Vector3.ZERO, Vector3.ZERO, false)
		await physics_frame
		var h_step: float = absf(angle_difference(float(stab["home_prev"]), _home_gk.rotation.y))
		var a_step: float = absf(angle_difference(float(stab["away_prev"]), _away_gk.rotation.y))
		stab["home_prev"] = _home_gk.rotation.y
		stab["away_prev"] = _away_gk.rotation.y
		stab["home_max_step"] = maxf(float(stab["home_max_step"]), h_step)
		stab["away_max_step"] = maxf(float(stab["away_max_step"]), a_step)
	_check(float(stab["home_max_step"]) <= 0.16, "HomeGK anti-spin stability max_frame_yaw_step <= 0.16 (got %.4f)" % float(stab["home_max_step"]))
	_check(float(stab["away_max_step"]) <= 0.16, "AwayGK anti-spin stability max_frame_yaw_step <= 0.16 (got %.4f)" % float(stab["away_max_step"]))

	# 8. Full match reset (reset_match()).
	_restore_kickoff_spawns()
	_match_ctrl.reset_match()
	_check(_home_gk.position.distance_to(_match_ctrl.home_gk_kickoff_pos) < 0.05 and _away_gk.position.distance_to(_match_ctrl.away_gk_kickoff_pos) < 0.05, "reset_match() restored both GK positions")
	_check(_player.position.distance_to(_match_ctrl.player_kickoff_pos) < 0.05 and _opponent.position.distance_to(_match_ctrl.opponent_kickoff_pos) < 0.05, "reset_match() restored both outfield positions")
	await _step_physics(4)
	_check(_match_ctrl.get_player_score() == 0 and _match_ctrl.get_opponent_score() == 0, "reset_match() zeroed both scores")
	_check(_match_ctrl.get_score_text() == "Player 0 - 0 Opponent", "reset_match() restored HUD score text")
	_check(not bool(_ball.call("is_held_by_gk")), "reset_match() cleared GK ball hold")
	_check(_home_gk.is_ai_enabled() and _away_gk.is_ai_enabled() and _opponent.is_ai_enabled(), "reset_match() cleared all AI pause flags")
	_check(_flat_dist(_ball.global_position, _match_ctrl.ball_kickoff_pos) < 0.15, "reset_match() restored ball kickoff position")

	# 9. Smart GK 4-gate anti-false-dive assertions.
	# 9a. Slow ground roll from midfield (3.5 m/s toward East goal).
	var pred_slow: Dictionary = _away_gk.predict_goal_crossing(Vector3(0.0, 0.2, 0.0), Vector3(3.5, 0.0, 0.0), Vector3.ZERO)
	_check(pred_slow.is_empty(), "Predictor returns {} for slow midfield ground roll (3.5 m/s)")
	_clear_events()
	_reset_actors(Vector3(-12.0, 0.0, 6.0), 0.0, Vector3(12.0, 0.0, -8.0), PI, Vector3(-18.6, 0.0, 0.0), Vector3(18.6, 0.0, 0.0), Vector3(0.0, 0.2, 0.0), Vector3(3.5, 0.0, 0.0), Vector3.ZERO, false, true, true)
	for _i: int in range(90):
		await physics_frame
	_check(not bool(_events["dive_started_away"]), "AwayGK triggers 0 dives on slow midfield ground roll (3.5 m/s)")

	# 9b. Attacker actively dribbling toward HomeGK at 6.0 m/s.
	_clear_events()
	_reset_actors(Vector3(10.0, 0.0, 8.0), 0.0, Vector3(-4.0, 0.0, 0.0), PI, Vector3(-18.6, 0.0, 0.0), Vector3(18.6, 0.0, 0.0), Vector3(-4.65, 0.2, 0.0), Vector3.ZERO, Vector3.ZERO, false, true, false)
	await _step_physics(2)
	var drib_state_ok: bool = true
	var drib_dt: float = 1.0 / 60.0
	for _i: int in range(60):
		_opponent.velocity = Vector3(-6.0, 0.0, 0.0)
		_opponent.global_position += _opponent.velocity * drib_dt
		await physics_frame
		var st_h: GoalkeeperController.GKState = _home_gk.get_gk_state()
		if st_h != GoalkeeperController.GKState.SET_POSITION and st_h != GoalkeeperController.GKState.NARROW_ANGLE:
			drib_state_ok = false
	_check(not bool(_events["dive_started_home"]) and drib_state_ok, "HomeGK stays in SET_POSITION/NARROW_ANGLE with 0 dives vs active dribble")

	# 9c. Moderate distant shot where GK has ample time to shuffle laterally.
	_clear_events()
	_reset_actors(Vector3(-10.0, 0.0, 6.0), 0.0, Vector3(10.0, 0.0, -8.0), PI, Vector3(-18.6, 0.0, 0.0), Vector3(18.6, 0.0, 0.0), Vector3(4.0, 0.5, 0.0), Vector3(12.0, 1.8, 1.5), Vector3.ZERO, false, true, true)
	var stand_info: Dictionary = {"intercept_seen": false, "caught": false}
	for _i: int in range(130):
		await physics_frame
		if _away_gk.get_gk_state() == GoalkeeperController.GKState.INTERCEPT_CATCH:
			stand_info["intercept_seen"] = true
		if _events["caught_by"] == _away_gk:
			stand_info["caught"] = true
			break
	_check(not bool(_events["dive_started_away"]), "AwayGK triggers 0 dives on moderate distant shot")
	_check(bool(stand_info["intercept_seen"]) or bool(stand_info["caught"]), "AwayGK handles moderate distant shot standing (intercept=%s, caught=%s)" % [str(stand_info["intercept_seen"]), str(stand_info["caught"])])

	# 9d. Fast corner shot (16-20 m/s, cross_z ~= +2.4 m) triggers real dive & save/parry.
	_clear_events()
	_reset_actors(Vector3(-10.0, 0.0, 6.0), 0.0, Vector3(10.0, 0.0, -8.0), PI, Vector3(-18.6, 0.0, 0.0), Vector3(18.6, 0.0, 0.0), Vector3(11.0, 0.45, 0.0), Vector3(18.5, 0.8, 5.6), Vector3.ZERO, false, true, true)
	for _i: int in range(80):
		await physics_frame
		if _events["caught_by"] == _away_gk or _events["parried_by"] == _away_gk:
			break
	_check(bool(_events["dive_started_away"]), "AwayGK genuinely dives on fast corner shot (state=%s)" % str(_events["dive_state_away"]))
	_check(_events["caught_by"] == _away_gk or _events["parried_by"] == _away_gk, "AwayGK saved/parried fast corner shot (caught=%s, parried=%s)" % [str(_events["caught_by"]), str(_events["parried_by"])])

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
