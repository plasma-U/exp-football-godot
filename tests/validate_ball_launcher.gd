extends SceneTree

const BallLauncherScript := preload("res://src/test/ball_launcher.gd")

const EXPECTED_MAIN_SCENE: String = "res://tests/test_ball_launcher.tscn"
const REQUIRED_ACTIONS: Array[String] = [
	"serve_ball",
	"serve_toggle_auto",
	"serve_cycle_mode",
]

var _failures: Array[String] = []
var _checks: int = 0
var _received_signal_fired: bool = false
var _saw_receive_cushion: bool = false

func _initialize() -> void:
	call_deferred("_run_all")

func _assert_true(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)
		printerr("[FAIL] %s" % msg)
	else:
		print("[PASS] %s" % msg)

func _is_finite_vec3(v: Vector3) -> bool:
	return is_finite(v.x) and is_finite(v.y) and is_finite(v.z)

func _flat_dist(a: Vector3, b: Vector3) -> float:
	var dx: float = a.x - b.x
	var dz: float = a.z - b.z
	return sqrt(dx * dx + dz * dz)

func _step_physics(frames: int) -> void:
	for _i in range(frames):
		await physics_frame

func _on_ball_received(_contact_pos: Vector3, _out_dir: Vector3, _speed: float) -> void:
	_received_signal_fired = true

func _run_all() -> void:
	# 1. Project settings and InputMap checks.
	var main_scene_path: String = str(ProjectSettings.get_setting("application/run/main_scene", ""))
	_assert_true(
		main_scene_path == EXPECTED_MAIN_SCENE,
		"run/main_scene is %s (got %s)" % [EXPECTED_MAIN_SCENE, main_scene_path]
	)
	for action_name in REQUIRED_ACTIONS:
		_assert_true(InputMap.has_action(action_name), "InputMap has action '%s'" % action_name)

	# 2. Scene instantiation and node wiring checks.
	var packed := load(EXPECTED_MAIN_SCENE) as PackedScene
	_assert_true(packed != null, "Loaded %s" % EXPECTED_MAIN_SCENE)
	if packed == null:
		_finish()
		return

	var scene_root: Node = packed.instantiate()
	root.add_child(scene_root)
	await _step_physics(3)

	var player := scene_root.get_node_or_null("Player") as CharacterBody3D
	var player_visual := scene_root.get_node_or_null("Player/PlayerVisual") as Node
	var ball := scene_root.get_node_or_null("Ball") as RigidBody3D
	var launcher := scene_root.get_node_or_null("BallLauncher") as Node3D
	var marker := scene_root.get_node_or_null("LauncherMarker") as Node3D
	var status_label := scene_root.get_node_or_null("HUD/StatusLabel") as Label

	_assert_true(player != null, "Scene contains Player")
	_assert_true(player_visual != null, "Scene contains Player/PlayerVisual")
	_assert_true(ball != null, "Scene contains Ball")
	_assert_true(launcher != null, "Scene contains BallLauncher")
	_assert_true(marker != null, "Scene contains LauncherMarker")
	_assert_true(status_label != null, "Scene contains HUD/StatusLabel")

	if player == null or player_visual == null or ball == null or launcher == null or marker == null or status_label == null:
		_finish()
		return

	ball.connect("ball_received", Callable(self, "_on_ball_received"))
	launcher.set("auto_serve_enabled", false)
	launcher.call("reset_launcher")

	# 3. Mode cycling & toggle controls checks.
	_assert_true(int(launcher.call("get_serve_mode")) == BallLauncherScript.ServeMode.MIXED, "Initial serve mode is MIXED")
	var cycled1: int = int(launcher.call("cycle_mode"))
	var cycled2: int = int(launcher.call("cycle_mode"))
	var cycled3: int = int(launcher.call("cycle_mode"))
	var cycled4: int = int(launcher.call("cycle_mode"))
	_assert_true(
		cycled1 == BallLauncherScript.ServeMode.GROUND_PASS
		and cycled2 == BallLauncherScript.ServeMode.AERIAL_CROSS
		and cycled3 == BallLauncherScript.ServeMode.LEAD_PASS
		and cycled4 == BallLauncherScript.ServeMode.MIXED,
		"cycle_mode() wraps cleanly through MIXED -> GROUND_PASS -> AERIAL_CROSS -> LEAD_PASS -> MIXED"
	)

	var toggled_on: bool = bool(launcher.call("toggle_auto_serve"))
	var toggled_off: bool = bool(launcher.call("toggle_auto_serve"))
	_assert_true(toggled_on == true and toggled_off == false, "toggle_auto_serve() flips state cleanly")

	# 4. MIXED concrete sequence check.
	launcher.call("set_serve_mode", BallLauncherScript.ServeMode.MIXED)
	launcher.call("reset_launcher")
	var m1: int = int((launcher.call("serve_now") as Dictionary).get("mode", -1))
	var m2: int = int((launcher.call("serve_now") as Dictionary).get("mode", -1))
	var m3: int = int((launcher.call("serve_now") as Dictionary).get("mode", -1))
	_assert_true(
		m1 == BallLauncherScript.ServeMode.GROUND_PASS
		and m2 == BallLauncherScript.ServeMode.AERIAL_CROSS
		and m3 == BallLauncherScript.ServeMode.LEAD_PASS,
		"MIXED mode cycles GROUND_PASS -> AERIAL_CROSS -> LEAD_PASS"
	)

	# 5. Bounds & minimum distance checks across modes and pitch corners.
	var half_x: float = float(launcher.get("pitch_safe_half_x"))
	var half_z: float = float(launcher.get("pitch_safe_half_z"))
	var test_positions: Array[Vector3] = [
		Vector3(0.0, 0.0, 0.0),
		Vector3(-18.0, 0.0, -11.0),
		Vector3(18.0, 0.0, 11.0),
	]
	var test_modes: Array[int] = [
		BallLauncherScript.ServeMode.GROUND_PASS,
		BallLauncherScript.ServeMode.AERIAL_CROSS,
		BallLauncherScript.ServeMode.LEAD_PASS,
		BallLauncherScript.ServeMode.MIXED,
	]
	var bounds_ok: bool = true
	var dist_ok: bool = true
	var finite_ok: bool = true
	for p in test_positions:
		player.global_position = p
		player.velocity = Vector3.ZERO
		for mode in test_modes:
			launcher.call("set_serve_mode", mode)
			for _k in range(4):
				var info: Dictionary = launcher.call("serve_now")
				var origin: Vector3 = info.get("origin", Vector3.ZERO)
				var vel: Vector3 = info.get("velocity", Vector3.ZERO)
				var ang: Vector3 = info.get("ang_vel", Vector3.ZERO)
				if not (_is_finite_vec3(origin) and _is_finite_vec3(vel) and _is_finite_vec3(ang)):
					finite_ok = false
				if absf(origin.x) > half_x + 0.001 or absf(origin.z) > half_z + 0.001:
					bounds_ok = false
				if _flat_dist(origin, p) < 5.0:
					dist_ok = false
					printerr("[DEBUG] Low dist %.2f at player=%s origin=%s mode=%d" % [_flat_dist(origin, p), p, origin, mode])
	_assert_true(finite_ok, "All serve modes produce finite origins, linear velocities, and angular velocities")
	_assert_true(bounds_ok, "All serve origins are clamped inside pitch_safe_half_x/z")
	_assert_true(dist_ok, "All serve origins stay >= 5.0 m from player including corners (-18,0,-11) and (18,0,11)")

	# 6. Live physics check: GROUND_PASS triggers Ball.ball_received + PlayerVisual ReceiveCushion.
	launcher.call("reset_launcher")
	player.global_position = Vector3.ZERO
	player.velocity = Vector3.ZERO
	ball.call("request_reset")
	await _step_physics(4)
	# Ensure player stays stationary during receive check.
	player.global_position = Vector3.ZERO
	player.velocity = Vector3.ZERO
	_received_signal_fired = false
	_saw_receive_cushion = false

	var ground_info: Dictionary = launcher.call("serve_now", BallLauncherScript.ServeMode.GROUND_PASS)
	_assert_true(int(ground_info.get("mode", -1)) == BallLauncherScript.ServeMode.GROUND_PASS, "GROUND_PASS serve fired")
	for _f in range(180):
		await physics_frame
		if player_visual.has_method("get_active_action_name"):
			var act_name: StringName = player_visual.call("get_active_action_name")
			if act_name == &"ReceiveCushion":
				_saw_receive_cushion = true
		if _received_signal_fired and _saw_receive_cushion:
			break
	_assert_true(_received_signal_fired, "GROUND_PASS triggered Ball.ball_received on stationary player")
	_assert_true(_saw_receive_cushion, "GROUND_PASS triggered PlayerVisual ReceiveCushion action")

	# 7. Live physics check: AERIAL_CROSS climbs above 1.5 m apex and descends toward player.
	launcher.call("reset_launcher")
	player.global_position = Vector3.ZERO
	player.velocity = Vector3.ZERO
	await _step_physics(3)
	var aerial_info: Dictionary = launcher.call("serve_now", BallLauncherScript.ServeMode.AERIAL_CROSS)
	var aerial_origin: Vector3 = aerial_info.get("origin", Vector3.ZERO)
	var start_dist_aerial: float = _flat_dist(aerial_origin, player.global_position)
	var max_y: float = aerial_origin.y
	var descended_after_apex: bool = false
	var min_dist_aerial: float = start_dist_aerial
	for _f in range(150):
		await physics_frame
		var by: float = ball.global_position.y
		if by > max_y:
			max_y = by
		elif max_y > 1.5 and by < max_y - 0.35:
			descended_after_apex = true
		var cur_d: float = _flat_dist(ball.global_position, player.global_position)
		if cur_d < min_dist_aerial:
			min_dist_aerial = cur_d
		if descended_after_apex and cur_d < start_dist_aerial * 0.5:
			break
	_assert_true(max_y > 1.5, "AERIAL_CROSS climbed above 1.5 m apex (got %.2f m)" % max_y)
	_assert_true(descended_after_apex, "AERIAL_CROSS descended after reaching apex")
	_assert_true(min_dist_aerial < start_dist_aerial * 0.5, "AERIAL_CROSS traveled toward player (start=%.2f m, min=%.2f m)" % [start_dist_aerial, min_dist_aerial])

	# 8. Live check: LEAD_PASS target sits strictly ahead of moving player's velocity vector.
	player.global_position = Vector3.ZERO
	player.velocity = Vector3(5.0, 0.0, 0.0)
	var lead_info: Dictionary = launcher.call("serve_now", BallLauncherScript.ServeMode.LEAD_PASS)
	var lead_target: Vector3 = lead_info.get("target", Vector3.ZERO)
	var lead_offset: Vector3 = lead_target - player.global_position
	lead_offset.y = 0.0
	var ahead_dot: float = lead_offset.dot(Vector3.RIGHT)
	_assert_true(ahead_dot > 1.0, "LEAD_PASS target sits strictly ahead of moving player's velocity (ahead=%.2f m)" % ahead_dot)

	# 9. reset_launcher() and auto-serve timer check.
	launcher.call("reset_launcher")
	_assert_true(int(launcher.call("get_serve_count")) == 0, "reset_launcher() resets serve count to 0")
	_assert_true((launcher.call("get_last_serve_info") as Dictionary).is_empty(), "reset_launcher() clears last serve info")
	_assert_true(status_label.text.contains("Ball Launcher Test"), "HUD StatusLabel displays launcher HUD text")

	launcher.set("auto_serve_interval", 0.25)
	launcher.set("initial_serve_delay", 0.25)
	launcher.set("auto_serve_enabled", true)
	launcher.call("reset_launcher")
	player.global_position = Vector3.ZERO
	player.velocity = Vector3.ZERO
	for _f in range(60):
		await physics_frame
		if int(launcher.call("get_serve_count")) >= 1:
			break
	_assert_true(int(launcher.call("get_serve_count")) >= 1, "Auto-serve timer fires serve_now() automatically")

	_finish()

func _finish() -> void:
	if _failures.is_empty():
		print("VALIDATION PASSED: %d checks succeeded." % _checks)
		quit(0)
	else:
		printerr("VALIDATION FAILED: %d/%d checks failed." % [_failures.size(), _checks])
		quit(1)
