extends SceneTree

const TEST_PORT: int = 19879

var _passed: int = 0
var _failed: int = 0
var _server: InspectionAPIServer = null


func _init() -> void:
	call_deferred("_run_all")


func _check(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		_passed += 1
		print("[PASS] %s" % label)
	else:
		_failed += 1
		print("[FAIL] %s%s" % [label, (" :: " + detail) if not detail.is_empty() else ""])


func _run_all() -> void:
	await _test_aim_reticle()
	await _test_biomech_telemetry_scenes()
	_test_biomech_anomaly_calibration()
	_test_filmstrip_composer()
	await _test_http_server_loopback()

	print("Validation complete: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _test_aim_reticle() -> void:
	var reticle_script: GDScript = load("res://src/aim/aim_reticle.gd") as GDScript
	var reticle := MeshInstance3D.new()
	reticle.set_script(reticle_script)
	reticle.set("half_pitch_x", 20.0)
	reticle.set("half_pitch_z", 12.5)
	reticle.set("reticle_y", 0.04)
	root.add_child(reticle)
	await process_frame

	reticle.call("set_aim_override", Vector3(35.0, 2.0, -25.0))
	var pos: Vector3 = reticle.get("aim_world_position")
	_check(absf(pos.x - 20.0) < 0.001 and absf(pos.z + 12.5) < 0.001, "AimReticle override clamps to pitch extents", str(pos))
	_check(absf(reticle.global_position.y - 0.04) < 0.001, "AimReticle override sets reticle_y")

	reticle.call("set_aim_override", Vector3(5.5, 0.0, -3.25))
	await process_frame
	pos = reticle.get("aim_world_position")
	_check(absf(pos.x - 5.5) < 0.001 and absf(pos.z + 3.25) < 0.001, "AimReticle override persists in _process", str(pos))

	reticle.call("clear_aim_override")
	_check(not bool(reticle.get("_aim_override_active")), "AimReticle clear_aim_override disables override")

	reticle.queue_free()
	await process_frame


func _test_biomech_telemetry_scenes() -> void:
	var tel := BiomechTelemetry.new()

	for scene_path: String in ["res://tests/test_ball_launcher.tscn", "res://tests/test_1v1_gk.tscn"]:
		var err: Error = change_scene_to_file(scene_path)
		_check(err == OK, "Loaded scene %s" % scene_path)
		await process_frame
		await process_frame
		await physics_frame
		await physics_frame

		tel.reset_tracking()
		var snap: Dictionary = tel.collect_snapshot(current_scene, "", true, 1)
		var players: Array = snap.get("players", [])
		_check(players.size() >= 1, "Telemetry finds actors in %s" % scene_path.get_file(), "count=%d" % players.size())

		var found_bone_actor: bool = false
		for p_var: Variant in players:
			var pd: Dictionary = p_var as Dictionary
			var bones: Dictionary = pd.get("bones", {})
			var met: Dictionary = pd.get("metrics", {})
			if bones.has("Foot.L") and bones.has("Foot.R"):
				found_bone_actor = true
				_check(pd.has("yaw_rate_deg_s") and is_finite(float(pd["yaw_rate_deg_s"])), "yaw_rate_deg_s present and finite for %s" % str(pd.get("name", "")))
				_check(not bool(met.get("nan_pose_detected", true)), "No NaN pose for %s in %s" % [str(pd.get("name", "")), scene_path.get_file()])
				_check(met.has("min_sole_y") and is_finite(float(met["min_sole_y"])), "min_sole_y finite for %s" % str(pd.get("name", "")))
				_check(met.has("min_foot_ball_dist") and is_finite(float(met["min_foot_ball_dist"])), "min_foot_ball_dist finite for %s" % str(pd.get("name", "")))
				_check(met.has("knee_bend_l_deg") and float(met["knee_bend_l_deg"]) >= 0.0, "knee_bend_l_deg valid for %s" % str(pd.get("name", "")), str(met.get("knee_bend_l_deg")))
		_check(found_bone_actor, "Extracted Foot.L/Foot.R bones in %s" % scene_path.get_file())


func _test_biomech_anomaly_calibration() -> void:
	var tel := BiomechTelemetry.new()
	var base_metrics: Dictionary = {
		"nan_pose_detected": false,
		"min_sole_y": 0.0,
		"knee_bend_l_deg": 25.0,
		"knee_bend_r_deg": 25.0,
		"min_foot_ball_dist": 1.1,
	}

	var out: Array[Dictionary] = []
	tel._check_anomalies(out, "Test", false, "RUN", 5.0, true, 180.0, false, "", 0, {"foot_ik_weight": 0.0}, base_metrics, Vector3.ZERO, 0.0)
	_check(out.is_empty(), "YAW_SPIN_JITTER ignores <= 620 deg/s")

	out.clear()
	tel._check_anomalies(out, "Test", false, "RUN", 5.0, true, 750.0, false, "", 0, {"foot_ik_weight": 0.0}, base_metrics, Vector3.ZERO, 0.0)
	_check(out.size() == 1 and str(out[0].get("code", "")) == "YAW_SPIN_JITTER", "YAW_SPIN_JITTER flags > 620 deg/s when moving")

	out.clear()
	tel._check_anomalies(out, "Test", false, "RUN", 5.0, true, 750.0, false, "PivotTurn", 0, {"foot_ik_weight": 0.0}, base_metrics, Vector3.ZERO, 0.0)
	_check(out.is_empty(), "YAW_SPIN_JITTER exempts PivotTurn")

	out.clear()
	tel._check_anomalies(out, "Test", false, "RUN", 5.0, true, 750.0, true, "", 0, {"foot_ik_weight": 0.0}, base_metrics, Vector3.ZERO, 0.0)
	_check(out.is_empty(), "YAW_SPIN_JITTER exempts tackle")

	out.clear()
	tel._check_anomalies(out, "Test", false, "KICK", 2.0, true, 0.0, false, "KickShot", 1, {"foot_ik_weight": 0.8}, base_metrics, Vector3.ZERO, 0.0)
	_check(out.size() == 1 and str(out[0].get("code", "")) == "KICK_FOOT_MISS", "KICK_FOOT_MISS flags inside contact window (age<=1, dist>0.85)")

	out.clear()
	var near_metrics: Dictionary = base_metrics.duplicate()
	near_metrics["min_foot_ball_dist"] = 0.82
	tel._check_anomalies(out, "Test", false, "KICK", 2.0, true, 0.0, false, "KickShot", 1, {"foot_ik_weight": 0.8}, near_metrics, Vector3.ZERO, 0.0)
	_check(out.is_empty(), "KICK_FOOT_MISS ignores dist<=0.85 inside contact window")

	out.clear()
	tel._check_anomalies(out, "Test", false, "KICK", 2.0, true, 0.0, false, "KickShot", 2, {"foot_ik_weight": 0.8}, base_metrics, Vector3.ZERO, 0.0)
	_check(out.is_empty(), "KICK_FOOT_MISS ignores post-launch flight (age>1)")


func _test_filmstrip_composer() -> void:
	var tmp_dir: String = ProjectSettings.globalize_path("res://debug_screenshots/audits/_tmp_validate")
	var out_path: String = tmp_dir.path_join("test_strip.png")
	var frames: Array[Dictionary] = []
	var colors: Array[Color] = [
		Color(0.2, 0.5, 0.8, 1.0),
		Color(0.2, 0.7, 0.4, 1.0),
		Color(0.8, 0.6, 0.2, 1.0),
		Color(0.8, 0.2, 0.2, 1.0),
	]
	for i: int in range(4):
		var img: Image = Image.create(320, 180, false, Image.FORMAT_RGBA8)
		img.fill(colors[i])
		frames.append({
			"image": img,
			"label_top": "FRAME %d TEST 100%%" % i,
			"label_bottom": "V:5.2 SY:-0.01 FB:0.12",
			"has_anomaly": (i == 3),
		})

	var res: Dictionary = FilmstripComposer.compose_and_save(frames, out_path, 4, 426, 240)
	_check(bool(res.get("saved", false)), "FilmstripComposer saved PNG")
	_check(int(res.get("width", 0)) == 4 * 426, "FilmstripComposer exact width", str(res.get("width")))
	_check(int(res.get("height", 0)) == 240 + 28, "FilmstripComposer exact height", str(res.get("height")))
	_check(FileAccess.file_exists(out_path), "Filmstrip PNG exists on disk")

	var loaded := Image.new()
	var lerr: Error = loaded.load(out_path)
	_check(lerr == OK and loaded.get_width() == 1704 and loaded.get_height() == 268, "Loaded filmstrip matches expected 1704x268")

	# Clean up temp dir.
	if FileAccess.file_exists(out_path):
		DirAccess.remove_absolute(out_path)
	DirAccess.remove_absolute(tmp_dir)


func _test_http_server_loopback() -> void:
	change_scene_to_file("res://tests/test_1v1_gk.tscn")
	await process_frame
	await process_frame
	await physics_frame

	_server = InspectionAPIServer.new()
	root.add_child(_server)
	await process_frame
	var listen_err: int = _server.start_server(TEST_PORT)
	_check(listen_err == OK and _server.is_listening(), "InspectionAPIServer listens on 127.0.0.1:%d" % TEST_PORT, "err=%d" % listen_err)

	var r_health: Dictionary = await _http_json("GET", "/health")
	_check(int(r_health["status"]) == 200 and bool(r_health["body"].get("ok", false)), "GET /health returns 200 ok", str(r_health))

	var r_state: Dictionary = await _http_json("GET", "/state?include_bones=1")
	_check(int(r_state["status"]) == 200 and bool(r_state["body"].get("ok", false)), "GET /state returns 200 ok")
	_check((r_state["body"].get("players", []) as Array).size() >= 1, "GET /state contains players")

	var r_pause: Dictionary = await _http_json("POST", "/sim/pause", {})
	_check(int(r_pause["status"]) == 200 and bool(r_pause["body"].get("paused", false)), "POST /sim/pause pauses simulation")

	var r_input: Dictionary = await _http_json("POST", "/input/set", {"move": [1.0, 0.0], "sprint": true, "aim_world": [10.0, 0.0, 2.0]})
	_check(int(r_input["status"]) == 200 and bool(r_input["body"].get("ok", false)), "POST /input/set returns 200 ok")

	var r_step: Dictionary = await _http_json("POST", "/sim/step", {"ticks": 6, "sample_every": 3, "capture_every": 0, "return_paused": true})
	_check(int(r_step["status"]) == 200 and int(r_step["body"].get("ticks_run", 0)) == 6, "POST /sim/step ran 6 ticks", str(r_step.get("status")))

	var r_seq: Dictionary = await _http_json("POST", "/sim/sequence", {
		"segments": [
			{"ticks": 4, "input": {"move": [1.0, 0.0]}, "sample_every": 2, "label": "S1"},
			{"ticks": 4, "input": {"move": [-1.0, 0.0]}, "sample_every": 2, "label": "S2"},
		],
		"return_paused": true,
	})
	_check(int(r_seq["status"]) == 200 and int(r_seq["body"].get("ticks_run", 0)) == 8, "POST /sim/sequence ran 8 ticks")

	var r_cam: Dictionary = await _http_json("POST", "/camera/inspect", {"target": "Player", "preset": "side_profile"})
	_check(int(r_cam["status"]) == 200 and bool(r_cam["body"].get("inspect_camera_active", false)), "POST /camera/inspect activates camera")

	var r_rel: Dictionary = await _http_json("POST", "/camera/release", {})
	_check(int(r_rel["status"]) == 200 and not bool(r_rel["body"].get("inspect_camera_active", true)), "POST /camera/release releases camera")

	var r_clr: Dictionary = await _http_json("POST", "/input/clear", {})
	_check(int(r_clr["status"]) == 200 and bool(r_clr["body"].get("ok", false)), "POST /input/clear returns 200 ok")

	# Verify focus_actor="carrier" selects active carrier or closest outfield player (never GK when outfield exists).
	var mock_snap: Dictionary = {
		"ball": {"pos": [5.0, 0.2, 0.0], "speed": 1.0},
		"carrier_name": "AwayAI_3",
		"players": [
			{"name": "HomeGK", "is_gk": true, "pos": [-50.0, 0.0, 0.0]},
			{"name": "HomeAI_1", "is_gk": false, "pos": [4.0, 0.0, 0.0]},
			{"name": "AwayAI_3", "is_gk": false, "pos": [6.0, 0.0, 0.0]},
		],
	}
	var picked_carrier: Dictionary = _server._select_focus_player(mock_snap, "carrier")
	_check(str(picked_carrier.get("name", "")) == "AwayAI_3", "focus_actor='carrier' picks explicit carrier_name")
	mock_snap["carrier_name"] = ""
	var picked_closest: Dictionary = _server._select_focus_player(mock_snap, "carrier")
	_check(str(picked_closest.get("name", "")) == "HomeAI_1", "focus_actor='carrier' falls back to closest outfield player")
	var picked_empty: Dictionary = _server._select_focus_player(mock_snap, "")
	_check(str(picked_empty.get("name", "")) == "HomeAI_1", "empty focus_actor picks closest outfield player instead of GK")

	_server.stop_server()
	_server.queue_free()
	paused = false
	await process_frame


func _http_json(method: String, path: String, body_dict: Dictionary = {}) -> Dictionary:
	var peer := StreamPeerTCP.new()
	var cerr: Error = peer.connect_to_host("127.0.0.1", TEST_PORT)
	if cerr != OK:
		return {"status": 0, "body": {"error": "connect failed %d" % cerr}}

	var wait_ticks: int = 0
	while wait_ticks < 60:
		peer.poll()
		if peer.get_status() == StreamPeerTCP.STATUS_CONNECTED:
			break
		await process_frame
		wait_ticks += 1

	var body_str: String = JSON.stringify(body_dict) if method == "POST" else ""
	var body_bytes: PackedByteArray = body_str.to_utf8_buffer()
	var req_str: String = (
		"%s %s HTTP/1.1\r\nHost: 127.0.0.1:%d\r\nConnection: close\r\n" % [method, path, TEST_PORT]
		+ "Content-Type: application/json\r\n"
		+ "Content-Length: %d\r\n\r\n" % body_bytes.size()
	)
	var req_bytes: PackedByteArray = req_str.to_utf8_buffer()
	req_bytes.append_array(body_bytes)
	peer.put_data(req_bytes)

	var resp_bytes := PackedByteArray()
	var poll_loops: int = 0
	while poll_loops < 240:
		await process_frame
		peer.poll()
		var st: int = peer.get_status()
		if st == StreamPeerTCP.STATUS_CONNECTED:
			var avail: int = peer.get_available_bytes()
			if avail > 0:
				var chunk: Array = peer.get_partial_data(avail)
				if int(chunk[0]) == OK and chunk[1] is PackedByteArray:
					resp_bytes.append_array(chunk[1] as PackedByteArray)
		elif st == StreamPeerTCP.STATUS_NONE or st == StreamPeerTCP.STATUS_ERROR:
			if resp_bytes.size() > 0:
				break
		poll_loops += 1

	peer.disconnect_from_host()
	var full: String = resp_bytes.get_string_from_utf8()
	var sep: int = full.find("\r\n\r\n")
	if sep < 0:
		return {"status": 0, "body": {"error": "no HTTP response", "raw": full.substr(0, 120)}}

	var header_line: String = full.substr(0, sep).split("\r\n")[0]
	var parts: PackedStringArray = header_line.split(" ", false)
	var status_code: int = int(parts[1]) if parts.size() >= 2 else 0
	var body_text: String = full.substr(sep + 4)
	var parsed: Variant = JSON.parse_string(body_text)
	return {
		"status": status_code,
		"body": parsed if parsed is Dictionary else {},
	}
