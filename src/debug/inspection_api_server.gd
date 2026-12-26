extends Node
class_name InspectionAPIServer

## Localhost loopback HTTP/1.1 inspection API for automated visual & biomechanical audits.
## Autoloaded as InspectionAPI. Defaults ON in GPU mode, OFF in --headless unless --inspect-api.

const DEFAULT_PORT: int = 19870
const PEER_TIMEOUT_MSEC: int = 15000
const MAX_REQUEST_BYTES: int = 4 * 1024 * 1024

const CAMERA_PRESETS: Dictionary = {
	"side_profile": {
		"rel_yaw_deg": 90.0,
		"pitch_deg": 10.0,
		"distance": 4.5,
		"height_offset": 0.95,
		"fov": 42.0,
		"absolute": false,
	},
	"front_3q": {
		"rel_yaw_deg": 35.0,
		"pitch_deg": 14.0,
		"distance": 4.8,
		"height_offset": 1.0,
		"fov": 42.0,
		"absolute": false,
	},
	"boot_closeup": {
		"rel_yaw_deg": 85.0,
		"pitch_deg": 8.0,
		"distance": 2.2,
		"height_offset": 0.32,
		"fov": 36.0,
		"absolute": false,
	},
	"back_follow": {
		"rel_yaw_deg": 180.0,
		"pitch_deg": 16.0,
		"distance": 5.2,
		"height_offset": 1.25,
		"fov": 48.0,
		"absolute": false,
	},
	"gk_goal_line": {
		"rel_yaw_deg": 120.0,
		"pitch_deg": 14.0,
		"distance": 7.5,
		"height_offset": 1.35,
		"fov": 50.0,
		"absolute": false,
	},
	"tactical_overhead": {
		"world_target": [0.0, 0.0, 0.0],
		"rel_yaw_deg": 0.0,
		"pitch_deg": 72.0,
		"distance": 74.0,
		"height_offset": 0.0,
		"fov": 56.0,
		"absolute": true,
	},
}

const VIRTUAL_ACTIONS: PackedStringArray = [
	"move_left",
	"move_right",
	"move_up",
	"move_down",
	"sprint",
	"close_control",
	"kick_pass",
	"kick_shot",
	"kick_lob",
	"spin_left",
	"spin_right",
	"tackle",
	"slide_tackle",
	"skill_move",
]

var _server := TCPServer.new()
var _listening: bool = false
var _port: int = DEFAULT_PORT
var _peers: Array[Dictionary] = []
var _async_busy: bool = false
var _sim_tick: int = 0

var _telemetry := BiomechTelemetry.new()
var _virtual_pressed: Dictionary = {}

var _inspect_cam: Camera3D = null
var _prev_cam: Camera3D = null
var _inspect_active: bool = false
var _inspect_cfg: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_inspect_cam()

	var cfg: Dictionary = _parse_activation_args()
	_port = int(cfg["port"])
	if bool(cfg["enabled"]):
		var err: int = start_server(_port)
		if err != OK:
			push_warning("InspectionAPIServer failed to listen on 127.0.0.1:%d (err=%d)" % [_port, err])


func _exit_tree() -> void:
	stop_server()
	clear_virtual_inputs()
	Engine.time_scale = 1.0
	var tree: SceneTree = get_tree()
	if tree != null:
		tree.paused = false


func _parse_activation_args() -> Dictionary:
	var all_args: Array[String] = []
	for a: String in OS.get_cmdline_args():
		all_args.append(a)
	for u: String in OS.get_cmdline_user_args():
		all_args.append(u)

	var force_enable: bool = false
	var force_disable: bool = false
	var port: int = DEFAULT_PORT
	var env_port: String = OS.get_environment("GODOT_INSPECT_PORT").strip_edges()
	if env_port.is_valid_int():
		port = clampi(env_port.to_int(), 1024, 65535)

	for arg: String in all_args:
		if arg == "--inspect-api":
			force_enable = true
		elif arg == "--no-inspect-api":
			force_disable = true
		elif arg.begins_with("--inspect-port="):
			var val: String = arg.trim_prefix("--inspect-port=").strip_edges()
			if val.is_valid_int():
				port = clampi(val.to_int(), 1024, 65535)

	var is_headless: bool = (DisplayServer.get_name() == "headless")
	var enabled: bool = (not force_disable) and (force_enable or not is_headless)
	return {"enabled": enabled, "port": port}


func start_server(port: int = DEFAULT_PORT) -> int:
	stop_server()
	_port = port
	var err: Error = _server.listen(port, "127.0.0.1")
	_listening = (err == OK)
	return int(err)


func stop_server() -> void:
	for p: Dictionary in _peers:
		var peer: StreamPeerTCP = p["peer"] as StreamPeerTCP
		if peer != null:
			peer.disconnect_from_host()
	_peers.clear()
	if _listening:
		_server.stop()
		_listening = false


func is_listening() -> bool:
	return _listening


func get_port() -> int:
	return _port


func _ensure_inspect_cam() -> void:
	if is_instance_valid(_inspect_cam):
		return
	_inspect_cam = Camera3D.new()
	_inspect_cam.name = "InspectionCam"
	_inspect_cam.process_mode = Node.PROCESS_MODE_ALWAYS
	_inspect_cam.current = false
	_inspect_cam.near = 0.08
	_inspect_cam.far = 300.0
	add_child(_inspect_cam)


func _process(_delta: float) -> void:
	if _inspect_active:
		_update_inspect_camera()
	if not _listening:
		return
	_accept_peers()
	_poll_peers()


func _accept_peers() -> void:
	while _server.is_connection_available():
		var peer: StreamPeerTCP = _server.take_connection()
		if peer == null:
			break
		peer.set_no_delay(true)
		_peers.append({
			"peer": peer,
			"buffer": PackedByteArray(),
			"started_msec": Time.get_ticks_msec(),
		})


func _poll_peers() -> void:
	var now_msec: int = Time.get_ticks_msec()
	var i: int = _peers.size() - 1
	while i >= 0:
		var entry: Dictionary = _peers[i]
		var peer: StreamPeerTCP = entry["peer"] as StreamPeerTCP
		if peer == null:
			_peers.remove_at(i)
			i -= 1
			continue
		peer.poll()
		var status: int = peer.get_status()
		if status == StreamPeerTCP.STATUS_ERROR or status == StreamPeerTCP.STATUS_NONE:
			peer.disconnect_from_host()
			_peers.remove_at(i)
			i -= 1
			continue
		if status == StreamPeerTCP.STATUS_CONNECTING:
			if now_msec - int(entry["started_msec"]) > PEER_TIMEOUT_MSEC:
				peer.disconnect_from_host()
				_peers.remove_at(i)
			i -= 1
			continue

		var buf: PackedByteArray = entry["buffer"]
		if status == StreamPeerTCP.STATUS_CONNECTED:
			var avail: int = peer.get_available_bytes()
			if avail > 0:
				var chunk: Array = peer.get_partial_data(avail)
				if int(chunk[0]) == OK and chunk[1] is PackedByteArray:
					buf.append_array(chunk[1] as PackedByteArray)
					entry["buffer"] = buf

		if buf.size() > MAX_REQUEST_BYTES:
			_send_json_and_close(peer, 413, {"ok": false, "error": "Request body too large"})
			_peers.remove_at(i)
			i -= 1
			continue

		var parsed: Dictionary = _try_parse_http_request(buf)
		if bool(parsed.get("ready", false)):
			_peers.remove_at(i)
			_dispatch_request(peer, parsed)
			i -= 1
			continue
		if bool(parsed.get("error", false)):
			_send_json_and_close(peer, 400, {"ok": false, "error": str(parsed.get("detail", "Bad request"))})
			_peers.remove_at(i)
			i -= 1
			continue

		if now_msec - int(entry["started_msec"]) > PEER_TIMEOUT_MSEC:
			_send_json_and_close(peer, 408, {"ok": false, "error": "Request timeout"})
			_peers.remove_at(i)
		i -= 1


func _try_parse_http_request(buf: PackedByteArray) -> Dictionary:
	var header_end: int = _find_subarray(buf, PackedByteArray([13, 10, 13, 10]))
	if header_end < 0:
		return {"ready": false}

	var header_bytes: PackedByteArray = buf.slice(0, header_end)
	var header_text: String = header_bytes.get_string_from_utf8()
	var lines: PackedStringArray = header_text.split("\r\n")
	if lines.is_empty():
		return {"error": true, "detail": "Empty HTTP request"}

	var req_parts: PackedStringArray = lines[0].split(" ", false)
	if req_parts.size() < 2:
		return {"error": true, "detail": "Malformed HTTP request line"}

	var method: String = req_parts[0].to_upper()
	var raw_target: String = req_parts[1]
	var path: String = raw_target
	var query: Dictionary = {}
	var q_idx: int = raw_target.find("?")
	if q_idx >= 0:
		path = raw_target.substr(0, q_idx)
		var q_str: String = raw_target.substr(q_idx + 1)
		for pair: String in q_str.split("&", false):
			var eq_idx: int = pair.find("=")
			if eq_idx >= 0:
				var k: String = pair.substr(0, eq_idx).uri_decode()
				var v: String = pair.substr(eq_idx + 1).uri_decode()
				query[k] = v
			else:
				query[pair.uri_decode()] = ""

	var content_length: int = 0
	for li: int in range(1, lines.size()):
		var colon: int = lines[li].find(":")
		if colon < 0:
			continue
		var hname: String = lines[li].substr(0, colon).strip_edges().to_lower()
		var hval: String = lines[li].substr(colon + 1).strip_edges()
		if hname == "content-length" and hval.is_valid_int():
			content_length = maxi(0, hval.to_int())

	var body_start: int = header_end + 4
	if buf.size() - body_start < content_length:
		return {"ready": false}

	var body_dict: Dictionary = {}
	if content_length > 0:
		var body_str: String = buf.slice(body_start, body_start + content_length).get_string_from_utf8().strip_edges()
		if not body_str.is_empty():
			var json := JSON.new()
			var jerr: Error = json.parse(body_str)
			if jerr != OK:
				return {"error": true, "detail": "Invalid JSON body: %s" % json.get_error_message()}
			if json.data is Dictionary:
				body_dict = json.data as Dictionary
			else:
				return {"error": true, "detail": "JSON body must be an object"}

	return {
		"ready": true,
		"method": method,
		"path": path,
		"query": query,
		"body": body_dict,
	}


func _find_subarray(haystack: PackedByteArray, needle: PackedByteArray) -> int:
	var h_len: int = haystack.size()
	var n_len: int = needle.size()
	if n_len == 0 or h_len < n_len:
		return -1
	for i: int in range(0, h_len - n_len + 1):
		var matched: bool = true
		for j: int in range(n_len):
			if haystack[i + j] != needle[j]:
				matched = false
				break
		if matched:
			return i
	return -1


func _dispatch_request(peer: StreamPeerTCP, req: Dictionary) -> void:
	var method: String = str(req["method"])
	var path: String = str(req["path"])
	var query: Dictionary = req["query"]
	var body: Dictionary = req["body"]

	if method == "GET" and path == "/health":
		var scene_root: Node = get_tree().current_scene
		_send_json_and_close(peer, 200, {
			"ok": true,
			"port": _port,
			"headless": DisplayServer.get_name() == "headless",
			"display_server": DisplayServer.get_name(),
			"paused": get_tree().paused,
			"time_scale": Engine.time_scale,
			"sim_tick": _sim_tick,
			"scene_path": str(scene_root.scene_file_path) if is_instance_valid(scene_root) else "",
			"inspect_camera_active": _inspect_active,
			"busy": _async_busy,
		})
		return

	if method == "GET" and path == "/state":
		var actor_filter: String = str(query.get("actor", ""))
		var include_bones: bool = str(query.get("include_bones", "1")) != "0"
		var snap: Dictionary = _telemetry.collect_snapshot(
			get_tree().current_scene,
			_resolve_telemetry_filter(actor_filter),
			include_bones,
			_sim_tick
		)
		snap["ok"] = true
		snap["paused"] = get_tree().paused
		snap["time_scale"] = Engine.time_scale
		_send_json_and_close(peer, 200, snap)
		return

	if method == "POST" and path == "/input/set":
		_apply_input_dict(body)
		_send_json_and_close(peer, 200, {"ok": true, "pressed": _virtual_pressed.keys()})
		return

	if method == "POST" and path == "/input/clear":
		clear_virtual_inputs()
		_send_json_and_close(peer, 200, {"ok": true})
		return

	if method == "POST" and path == "/sim/pause":
		get_tree().paused = true
		_send_json_and_close(peer, 200, {"ok": true, "paused": true})
		return

	if method == "POST" and path == "/sim/resume":
		get_tree().paused = false
		_send_json_and_close(peer, 200, {"ok": true, "paused": false})
		return

	if method == "POST" and path == "/sim/time_scale":
		var scale: float = clampf(float(body.get("scale", 1.0)), 0.05, 8.0)
		Engine.time_scale = scale
		_send_json_and_close(peer, 200, {"ok": true, "time_scale": Engine.time_scale})
		return

	if method == "POST" and path == "/camera/inspect":
		var cam_res: Dictionary = _apply_inspect_camera(body)
		_send_json_and_close(peer, 200, cam_res)
		return

	if method == "POST" and path == "/camera/mode":
		var res: Dictionary = _set_broadcast_camera_mode(body)
		_send_json_and_close(peer, 200 if bool(res.get("ok", false)) else 400, res)
		return

	if method == "POST" and path == "/camera/release":
		_release_inspect_camera()
		_send_json_and_close(peer, 200, {"ok": true, "inspect_camera_active": false})
		return

	if method == "POST" and path == "/quit":
		_send_json_and_close(peer, 200, {"ok": true, "quitting": true})
		call_deferred("_deferred_quit")
		return

	# Async serialized endpoints.
	if method == "POST" and path in ["/scene/load", "/state/setup", "/sim/step", "/sim/sequence", "/capture/frame"]:
		if _async_busy:
			_send_json_and_close(peer, 503, {"ok": false, "error": "Inspection server is busy with another async operation"})
			return
		_async_busy = true
		if path == "/scene/load":
			_handle_scene_load(peer, body)
		elif path == "/state/setup":
			_handle_state_setup(peer, body)
		elif path == "/sim/step":
			_handle_sim_step(peer, body)
		elif path == "/sim/sequence":
			_handle_sim_sequence(peer, body)
		elif path == "/capture/frame":
			_handle_capture_frame(peer, body)
		return

	_send_json_and_close(peer, 404, {"ok": false, "error": "Unknown endpoint: %s %s" % [method, path]})


func _deferred_quit() -> void:
	clear_virtual_inputs()
	Engine.time_scale = 1.0
	get_tree().paused = false
	get_tree().quit(0)


func _send_json_and_close(peer: StreamPeerTCP, status_code: int, payload: Dictionary) -> void:
	if peer == null:
		return
	var reason: String = _status_reason(status_code)
	var body_str: String = JSON.stringify(payload)
	var body_bytes: PackedByteArray = body_str.to_utf8_buffer()
	var header_str: String = (
		"HTTP/1.1 %d %s\r\n" % [status_code, reason]
		+ "Content-Type: application/json\r\n"
		+ "Content-Length: %d\r\n" % body_bytes.size()
		+ "Connection: close\r\n\r\n"
	)
	var packet: PackedByteArray = header_str.to_utf8_buffer()
	packet.append_array(body_bytes)

	var total: int = packet.size()
	var offset: int = 0
	var attempts: int = 0
	while offset < total and attempts < 64:
		peer.poll()
		var st: int = peer.get_status()
		if st != StreamPeerTCP.STATUS_CONNECTED:
			break
		var res: Array = peer.put_partial_data(packet.slice(offset, total))
		if int(res[0]) != OK:
			break
		var sent: int = int(res[1])
		if sent <= 0:
			attempts += 1
			OS.delay_usec(500)
			continue
		offset += sent
		attempts = 0
	peer.disconnect_from_host()


static func _status_reason(code: int) -> String:
	match code:
		200: return "OK"
		400: return "Bad Request"
		404: return "Not Found"
		408: return "Request Timeout"
		413: return "Payload Too Large"
		500: return "Internal Server Error"
		503: return "Service Unavailable"
		_: return "OK"


func _resolve_scene_path(scene_arg: String) -> String:
	var s: String = scene_arg.strip_edges()
	if s.begins_with("res://"):
		return s
	if s.ends_with(".tscn"):
		return "res://tests/" + s
	return "res://tests/" + s + ".tscn"


func _handle_scene_load(peer: StreamPeerTCP, body: Dictionary) -> void:
	var raw_scene: String = str(body.get("scene", ""))
	if raw_scene.is_empty():
		_async_busy = false
		_send_json_and_close(peer, 400, {"ok": false, "error": "Missing 'scene' field"})
		return
	var scene_path: String = _resolve_scene_path(raw_scene)
	if not ResourceLoader.exists(scene_path):
		_async_busy = false
		_send_json_and_close(peer, 404, {"ok": false, "error": "Scene not found: %s" % scene_path})
		return

	var start_paused: bool = bool(body.get("start_paused", false))
	clear_virtual_inputs()
	_release_inspect_camera()
	_prev_cam = null
	_telemetry.reset_tracking()
	_sim_tick = 0
	get_tree().paused = false

	var err: Error = get_tree().change_scene_to_file(scene_path)
	if err != OK:
		_async_busy = false
		_send_json_and_close(peer, 500, {"ok": false, "error": "change_scene_to_file failed (err=%d)" % err})
		return

	# Wait for deferred spawns (e.g., 11v11 AI teams) to complete.
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().physics_frame
	await get_tree().physics_frame
	if start_paused:
		get_tree().paused = true

	var loaded: Node = get_tree().current_scene
	_async_busy = false
	_send_json_and_close(peer, 200, {
		"ok": true,
		"scene_path": str(loaded.scene_file_path) if is_instance_valid(loaded) else scene_path,
		"paused": get_tree().paused,
	})


func _handle_state_setup(peer: StreamPeerTCP, body: Dictionary) -> void:
	var scene_root: Node = get_tree().current_scene
	if not is_instance_valid(scene_root):
		_async_busy = false
		_send_json_and_close(peer, 400, {"ok": false, "error": "No active scene"})
		return

	var nodes: Dictionary = BiomechTelemetry.find_scene_nodes(scene_root)
	var match_ctrl: Node = nodes["match_controller"] as Node
	var ball: RigidBody3D = nodes["ball"] as RigidBody3D
	var launcher: Node = nodes["ball_launcher"] as Node
	var drawer: Node = nodes["debug_drawer"] as Node
	var was_paused: bool = get_tree().paused
	var needs_physics_flush: bool = false

	if bool(body.get("reset_match", false)):
		if is_instance_valid(match_ctrl) and match_ctrl.has_method("reset_match"):
			match_ctrl.call("reset_match")
		else:
			if is_instance_valid(ball) and ball.has_method("request_reset"):
				ball.call("request_reset")
				needs_physics_flush = true
			for actor_var: Variant in nodes["actors"]:
				var act := actor_var as Node
				if is_instance_valid(act) and act.has_method("reset_to_start"):
					act.call("reset_to_start")
		_telemetry.reset_tracking()

	if body.has("spectator_mode") and is_instance_valid(match_ctrl) and match_ctrl.has_method("set_spectator_mode"):
		match_ctrl.call("set_spectator_mode", bool(body["spectator_mode"]))

	if body.has("human_slot") and is_instance_valid(match_ctrl) and match_ctrl.has_method("switch_to_slot"):
		match_ctrl.call("switch_to_slot", int(body["human_slot"]))

	if body.has("debug_overlay") and is_instance_valid(drawer) and drawer.has_method("set_debug_level"):
		var ov: Variant = body["debug_overlay"]
		var lvl: int = 0
		if ov is String:
			var s: String = (ov as String).to_upper()
			if s == "TACTICAL":
				lvl = 1
			elif s == "FULL_VECTORS" or s == "FULL":
				lvl = 2
			else:
				lvl = 0
		elif ov is int or ov is float:
			lvl = clampi(int(ov), 0, 2)
		drawer.call("set_debug_level", lvl)

	if body.has("launcher_auto_serve") and is_instance_valid(launcher):
		launcher.set("auto_serve_enabled", bool(body["launcher_auto_serve"]))

	if body.has("launcher_serve_mode") and is_instance_valid(launcher) and launcher.has_method("set_serve_mode"):
		var mode_val: Variant = body["launcher_serve_mode"]
		var mode_idx: int = 0
		if mode_val is String:
			match (mode_val as String).to_upper():
				"GROUND_PASS": mode_idx = 1
				"AERIAL_CROSS": mode_idx = 2
				"LEAD_PASS": mode_idx = 3
				_: mode_idx = 0
		else:
			mode_idx = int(mode_val)
		launcher.call("set_serve_mode", mode_idx)

	if body.has("actors") and body["actors"] is Array:
		nodes = BiomechTelemetry.find_scene_nodes(scene_root)
		for item_var: Variant in body["actors"]:
			if not (item_var is Dictionary):
				continue
			var item: Dictionary = item_var as Dictionary
			var target_name: String = str(item.get("name", ""))
			var actor: CharacterBody3D = _find_actor_by_name(nodes["actors"], target_name)
			if actor == null:
				continue
			var want_reset_state: bool = bool(item.get("reset_visual", false)) or bool(item.get("reset_state", false))
			if want_reset_state and actor.has_method("reset_to_start"):
				actor.call("reset_to_start")
			if item.has("pos"):
				actor.global_position = _parse_vec3(item["pos"], actor.global_position)
			if item.has("yaw_deg"):
				actor.rotation.y = deg_to_rad(float(item["yaw_deg"]))
			if item.has("vel"):
				actor.velocity = _parse_vec3(item["vel"], Vector3.ZERO)
			if bool(item.get("reset_visual", false)):
				var pv: Node = actor.get_node_or_null("PlayerVisual")
				if pv == null:
					pv = actor.get_node_or_null("GoalkeeperVisual")
				if is_instance_valid(pv) and pv.has_method("reset_visual"):
					pv.call("reset_visual")

	if body.has("ball") and body["ball"] is Dictionary and is_instance_valid(ball) and ball.has_method("request_serve"):
		var bcfg: Dictionary = body["ball"] as Dictionary
		var bpos: Vector3 = _parse_vec3(bcfg.get("pos", null), ball.global_position)
		var bvel: Vector3 = _parse_vec3(bcfg.get("vel", null), Vector3.ZERO)
		var bang: Vector3 = _parse_vec3(bcfg.get("ang_vel", null), Vector3.ZERO)
		var is_lob: bool = bool(bcfg.get("is_lob", false))
		ball.call("request_serve", bpos, bvel, bang, is_lob)
		needs_physics_flush = true

	if body.has("launcher_serve_now") and is_instance_valid(launcher) and launcher.has_method("serve_now"):
		var sn: Variant = body["launcher_serve_now"]
		if (sn is bool and bool(sn)) or (sn is int or sn is float):
			var forced_mode: int = -1 if sn is bool else int(sn)
			launcher.call("serve_now", forced_mode)
			needs_physics_flush = true

	if needs_physics_flush:
		get_tree().paused = false
		await get_tree().physics_frame
		_sim_tick += 1
		if was_paused:
			get_tree().paused = true

	if _inspect_active:
		_update_inspect_camera()

	var snap: Dictionary = _telemetry.collect_snapshot(scene_root, "", false, _sim_tick)
	_async_busy = false
	_send_json_and_close(peer, 200, {
		"ok": true,
		"paused": get_tree().paused,
		"sim_tick": _sim_tick,
		"ball": snap["ball"],
		"possession": snap["possession"],
		"carrier_name": snap["carrier_name"],
	})


func _handle_sim_step(peer: StreamPeerTCP, body: Dictionary) -> void:
	var ticks: int = clampi(int(body.get("ticks", 1)), 1, 1800)
	var sample_every: int = maxi(0, int(body.get("sample_every", 10)))
	var capture_every: int = maxi(0, int(body.get("capture_every", 0)))
	var return_paused: bool = bool(body.get("return_paused", true))
	var session: String = _sanitize_token(str(body.get("session", "default")))
	var tag: String = _sanitize_token(str(body.get("tag", "step")))
	var focus_actor: String = str(body.get("focus_actor", ""))
	var make_filmstrip: bool = bool(body.get("filmstrip", true))
	var filmstrip_cols: int = clampi(int(body.get("filmstrip_cols", 4)), 1, 12)
	var save_individual: bool = bool(body.get("save_individual_frames", false))
	var include_bones: bool = bool(body.get("include_bones", false))

	if body.has("input") and body["input"] is Dictionary:
		_apply_input_dict(body["input"] as Dictionary)

	var out_dir: String = _audit_dir(session)
	var samples: Array[Dictionary] = []
	var all_anomalies: Array[Dictionary] = []
	var frames: Array[Dictionary] = []
	var individual_paths: Array[String] = []
	var can_capture: bool = (DisplayServer.get_name() != "headless")

	get_tree().paused = false
	for t: int in range(1, ticks + 1):
		await get_tree().physics_frame
		_sim_tick += 1

		var need_sample: bool = (sample_every > 0 and (t % sample_every == 0 or t == ticks))
		var need_cap: bool = (capture_every > 0 and can_capture and (t % capture_every == 0 or t == ticks))
		if need_sample or need_cap:
			var snap: Dictionary = _telemetry.collect_snapshot(
				get_tree().current_scene,
				_resolve_telemetry_filter(focus_actor),
				include_bones,
				_sim_tick
			)
			var frame_anoms: Array = snap.get("anomalies", [])
			for a: Variant in frame_anoms:
				var ad: Dictionary = (a as Dictionary).duplicate()
				ad["sim_tick"] = _sim_tick
				all_anomalies.append(ad)
			if need_sample:
				samples.append(_compact_sample(snap))
			if need_cap:
				var img: Image = await _grab_viewport_image()
				if img != null:
					var lbls: Dictionary = _make_frame_labels(tag, t, snap, focus_actor)
					frames.append({
						"image": img,
						"label_top": lbls["top"],
						"label_bottom": lbls["bottom"],
						"has_anomaly": bool(lbls.get("has_anomaly", false)),
					})
					if save_individual:
						DirAccess.make_dir_recursive_absolute(out_dir)
						var fp: String = out_dir.path_join("%s_t%04d.png" % [tag, _sim_tick])
						if img.save_png(fp) == OK:
							individual_paths.append(fp)
		else:
			_telemetry.observe_actions(get_tree().current_scene, _sim_tick)

	var filmstrip_info: Dictionary = {}
	if make_filmstrip and not frames.is_empty():
		var strip_path: String = out_dir.path_join("%s_filmstrip.png" % tag)
		filmstrip_info = FilmstripComposer.compose_and_save(frames, strip_path, filmstrip_cols)

	clear_virtual_inputs()
	if return_paused:
		get_tree().paused = true

	var final_snap: Dictionary = _telemetry.collect_snapshot(
		get_tree().current_scene,
		_resolve_telemetry_filter(focus_actor),
		include_bones,
		_sim_tick
	)
	_async_busy = false
	_send_json_and_close(peer, 200, {
		"ok": true,
		"ticks_run": ticks,
		"sim_tick": _sim_tick,
		"paused": get_tree().paused,
		"samples": samples,
		"anomalies": all_anomalies,
		"filmstrip": filmstrip_info,
		"frames_saved": individual_paths,
		"final_state": final_snap,
	})


func _handle_sim_sequence(peer: StreamPeerTCP, body: Dictionary) -> void:
	var segments_var: Variant = body.get("segments", [])
	if not (segments_var is Array) or (segments_var as Array).is_empty():
		_async_busy = false
		_send_json_and_close(peer, 400, {"ok": false, "error": "Missing non-empty 'segments' array"})
		return

	var segments: Array = segments_var as Array
	var return_paused: bool = bool(body.get("return_paused", true))
	var session: String = _sanitize_token(str(body.get("session", "default")))
	var tag: String = _sanitize_token(str(body.get("tag", "sequence")))
	var focus_actor: String = str(body.get("focus_actor", ""))
	var make_filmstrip: bool = bool(body.get("filmstrip", true))
	var filmstrip_cols: int = clampi(int(body.get("filmstrip_cols", 4)), 1, 12)
	var save_individual: bool = bool(body.get("save_individual_frames", false))
	var include_bones: bool = bool(body.get("include_bones", false))

	var out_dir: String = _audit_dir(session)
	var samples: Array[Dictionary] = []
	var all_anomalies: Array[Dictionary] = []
	var frames: Array[Dictionary] = []
	var individual_paths: Array[String] = []
	var can_capture: bool = (DisplayServer.get_name() != "headless")
	var total_ticks: int = 0

	clear_virtual_inputs()
	get_tree().paused = false
	for si: int in range(segments.size()):
		if not (segments[si] is Dictionary):
			continue
		var seg: Dictionary = segments[si] as Dictionary
		var seg_ticks: int = clampi(int(seg.get("ticks", 1)), 1, 1200)
		var seg_label: String = str(seg.get("label", "SEG%d" % si))
		var sample_every: int = maxi(0, int(seg.get("sample_every", 10)))
		var capture_every: int = maxi(0, int(seg.get("capture_every", 0)))

		if seg.has("input") and seg["input"] is Dictionary:
			clear_virtual_inputs()
			_apply_input_dict(seg["input"] as Dictionary)
		if seg.has("camera") and seg["camera"] is Dictionary:
			_apply_inspect_camera(seg["camera"] as Dictionary)

		for t: int in range(1, seg_ticks + 1):
			await get_tree().physics_frame
			_sim_tick += 1
			total_ticks += 1

			var need_sample: bool = (sample_every > 0 and (t % sample_every == 0 or t == seg_ticks))
			var need_cap: bool = (capture_every > 0 and can_capture and (t % capture_every == 0 or t == seg_ticks))
			if need_sample or need_cap:
				var snap: Dictionary = _telemetry.collect_snapshot(
					get_tree().current_scene,
					_resolve_telemetry_filter(focus_actor),
					include_bones,
					_sim_tick
				)
				var frame_anoms: Array = snap.get("anomalies", [])
				for a: Variant in frame_anoms:
					var ad: Dictionary = (a as Dictionary).duplicate()
					ad["sim_tick"] = _sim_tick
					ad["segment"] = seg_label
					all_anomalies.append(ad)
				if need_sample:
					var compact: Dictionary = _compact_sample(snap)
					compact["segment"] = seg_label
					samples.append(compact)
				if need_cap:
					var img: Image = await _grab_viewport_image()
					if img != null:
						var lbls: Dictionary = _make_frame_labels(seg_label, t, snap, focus_actor)
						frames.append({
							"image": img,
							"label_top": lbls["top"],
							"label_bottom": lbls["bottom"],
							"has_anomaly": bool(lbls.get("has_anomaly", false)),
						})
						if save_individual:
							DirAccess.make_dir_recursive_absolute(out_dir)
							var fp: String = out_dir.path_join("%s_%s_t%04d.png" % [tag, _sanitize_token(seg_label), _sim_tick])
							if img.save_png(fp) == OK:
								individual_paths.append(fp)
			else:
				_telemetry.observe_actions(get_tree().current_scene, _sim_tick)

	var filmstrip_info: Dictionary = {}
	if make_filmstrip and not frames.is_empty():
		var strip_path: String = out_dir.path_join("%s_filmstrip.png" % tag)
		filmstrip_info = FilmstripComposer.compose_and_save(frames, strip_path, filmstrip_cols)

	clear_virtual_inputs()
	if return_paused:
		get_tree().paused = true

	var final_snap: Dictionary = _telemetry.collect_snapshot(
		get_tree().current_scene,
		_resolve_telemetry_filter(focus_actor),
		include_bones,
		_sim_tick
	)
	_async_busy = false
	_send_json_and_close(peer, 200, {
		"ok": true,
		"ticks_run": total_ticks,
		"sim_tick": _sim_tick,
		"paused": get_tree().paused,
		"samples": samples,
		"anomalies": all_anomalies,
		"filmstrip": filmstrip_info,
		"frames_saved": individual_paths,
		"final_state": final_snap,
	})


func _handle_capture_frame(peer: StreamPeerTCP, body: Dictionary) -> void:
	var session: String = _sanitize_token(str(body.get("session", "default")))
	var tag: String = _sanitize_token(str(body.get("tag", "frame")))
	var focus_actor: String = str(body.get("focus_actor", ""))
	var snap: Dictionary = _telemetry.collect_snapshot(get_tree().current_scene, _resolve_telemetry_filter(focus_actor), false, _sim_tick)

	var saved_path: String = ""
	var saved: bool = false
	if DisplayServer.get_name() != "headless":
		var img: Image = await _grab_viewport_image()
		if img != null:
			var out_dir: String = _audit_dir(session)
			DirAccess.make_dir_recursive_absolute(out_dir)
			saved_path = out_dir.path_join("%s_t%04d.png" % [tag, _sim_tick])
			saved = (img.save_png(saved_path) == OK)

	_async_busy = false
	_send_json_and_close(peer, 200, {
		"ok": true,
		"saved": saved,
		"path": saved_path,
		"headless": DisplayServer.get_name() == "headless",
		"sim_tick": _sim_tick,
		"state": snap,
	})


func _grab_viewport_image() -> Image:
	if DisplayServer.get_name() == "headless":
		return null
	if _inspect_active:
		_update_inspect_camera()
	await RenderingServer.frame_post_draw
	var vp: Viewport = get_viewport()
	if vp == null:
		return null
	var tex: Texture2D = vp.get_texture()
	if tex == null:
		return null
	return tex.get_image()


func _resolve_telemetry_filter(focus_actor: String) -> String:
	var trimmed: String = focus_actor.strip_edges()
	if trimmed.to_lower() == "carrier":
		return ""
	return trimmed


func _select_focus_player(snap: Dictionary, focus_actor: String) -> Dictionary:
	var players: Array = snap.get("players", [])
	if players.is_empty():
		return {}
	var trimmed: String = focus_actor.strip_edges().to_lower()
	if not trimmed.is_empty() and trimmed != "carrier":
		for p: Variant in players:
			var pd: Dictionary = p as Dictionary
			if str(pd.get("name", "")).to_lower() == trimmed:
				return pd

	var carrier_name: String = str(snap.get("carrier_name", "")).strip_edges().to_lower()
	if not carrier_name.is_empty():
		for p: Variant in players:
			var pd: Dictionary = p as Dictionary
			if str(pd.get("name", "")).to_lower() == carrier_name:
				return pd

	var ball_pos_arr: Array = (snap.get("ball", {}) as Dictionary).get("pos", [0.0, 0.0, 0.0]) as Array
	var bx: float = float(ball_pos_arr[0]) if ball_pos_arr.size() >= 1 else 0.0
	var bz: float = float(ball_pos_arr[2]) if ball_pos_arr.size() >= 3 else 0.0
	var best_outfield: Dictionary = {}
	var best_outfield_dist_sq: float = INF
	var best_any: Dictionary = players[0] as Dictionary
	var best_any_dist_sq: float = INF
	for p: Variant in players:
		var pd: Dictionary = p as Dictionary
		var p_arr: Array = pd.get("pos", [0.0, 0.0, 0.0]) as Array
		var px: float = float(p_arr[0]) if p_arr.size() >= 1 else 0.0
		var pz: float = float(p_arr[2]) if p_arr.size() >= 3 else 0.0
		var d_sq: float = (px - bx) * (px - bx) + (pz - bz) * (pz - bz)
		if d_sq < best_any_dist_sq:
			best_any_dist_sq = d_sq
			best_any = pd
		if not bool(pd.get("is_gk", false)) and d_sq < best_outfield_dist_sq:
			best_outfield_dist_sq = d_sq
			best_outfield = pd
	return best_outfield if not best_outfield.is_empty() else best_any


func _make_frame_labels(tag: String, tick_in_seg: int, snap: Dictionary, focus_actor: String) -> Dictionary:
	var top: String = "%s T%d" % [tag, tick_in_seg]
	var bottom: String = "B:%.1fM/S" % float((snap.get("ball", {}) as Dictionary).get("speed", 0.0))
	var chosen: Dictionary = _select_focus_player(snap, focus_actor)
	var chosen_name_lc: String = str(chosen.get("name", "")).strip_edges().to_lower()
	if not chosen.is_empty():
		var vis: Dictionary = chosen.get("visual", {})
		var act: String = str(vis.get("active_action", ""))
		var st: String = act if not act.is_empty() else str(vis.get("locomotion_state", chosen.get("state", "")))
		var met: Dictionary = chosen.get("metrics", {})
		top = "%s T%d %s" % [tag, tick_in_seg, st]
		bottom = "V:%.1f SY:%.2f FB:%.2f" % [
			float(chosen.get("speed", 0.0)),
			float(met.get("min_sole_y", 0.0)),
			float(met.get("min_foot_ball_dist", 0.0)),
		]
	var anoms: Array = snap.get("anomalies", [])
	var has_border_anomaly: bool = false
	if not anoms.is_empty():
		var has_focus_filter: bool = not focus_actor.strip_edges().is_empty() and not chosen_name_lc.is_empty()
		var focus_anom: Dictionary = {}
		for a: Variant in anoms:
			var ad: Dictionary = a as Dictionary
			if str(ad.get("actor", "")).strip_edges().to_lower() == chosen_name_lc:
				focus_anom = ad
				break
		if not focus_anom.is_empty():
			has_border_anomaly = true
			bottom += " !%s" % str(focus_anom.get("code", "ERR"))
		else:
			has_border_anomaly = not has_focus_filter
			var first_anom: Dictionary = anoms[0] as Dictionary
			var bg_actor: String = str(first_anom.get("actor", "")).strip_edges()
			var bg_code: String = str(first_anom.get("code", "ERR"))
			if not bg_actor.is_empty():
				bottom += " !%s[%s]" % [bg_code, bg_actor]
			else:
				bottom += " !%s" % bg_code
	return {"top": top, "bottom": bottom, "has_anomaly": has_border_anomaly}


func _compact_sample(snap: Dictionary) -> Dictionary:
	var compact_players: Array[Dictionary] = []
	for p: Variant in snap.get("players", []):
		var pd: Dictionary = p as Dictionary
		var vis: Dictionary = pd.get("visual", {})
		var met: Dictionary = pd.get("metrics", {})
		compact_players.append({
			"name": pd.get("name", ""),
			"team": pd.get("team", ""),
			"is_gk": pd.get("is_gk", false),
			"brain": pd.get("brain", ""),
			"role": pd.get("role", ""),
			"state": pd.get("state", ""),
			"pos": pd.get("pos", [0.0, 0.0, 0.0]),
			"speed": pd.get("speed", 0.0),
			"yaw_deg": pd.get("yaw_deg", 0.0),
			"yaw_delta_deg": pd.get("yaw_delta_deg", 0.0),
			"locomotion_state": vis.get("locomotion_state", ""),
			"active_action": vis.get("active_action", ""),
			"foot_ik_weight": vis.get("foot_ik_weight", 0.0),
			"min_sole_y": met.get("min_sole_y", 0.0),
			"min_foot_ball_dist": met.get("min_foot_ball_dist", 0.0),
			"knee_bend_l_deg": met.get("knee_bend_l_deg", -1.0),
			"knee_bend_r_deg": met.get("knee_bend_r_deg", -1.0),
		})
	return {
		"sim_tick": snap.get("sim_tick", 0),
		"ball": snap.get("ball", {}),
		"possession": snap.get("possession", "LOOSE"),
		"carrier_name": snap.get("carrier_name", ""),
		"players": compact_players,
		"anomaly_count": (snap.get("anomalies", []) as Array).size(),
	}


func _apply_input_dict(cfg: Dictionary) -> void:
	if cfg.has("move") and cfg["move"] is Array:
		var mv: Array = cfg["move"] as Array
		var mx: float = float(mv[0]) if mv.size() >= 1 else 0.0
		var mz: float = float(mv[1]) if mv.size() >= 2 else 0.0
		_set_action_strength("move_right", maxf(0.0, mx))
		_set_action_strength("move_left", maxf(0.0, -mx))
		_set_action_strength("move_down", maxf(0.0, mz))
		_set_action_strength("move_up", maxf(0.0, -mz))

	for action_name: String in ["sprint", "close_control", "kick_pass", "kick_shot", "kick_lob", "spin_left", "spin_right", "tackle", "slide_tackle", "skill_move"]:
		if cfg.has(action_name):
			if action_name == "tackle" and not InputMap.has_action("tackle"):
				if bool(cfg[action_name]):
					_trigger_human_tackle()
			else:
				_set_action_bool(action_name, bool(cfg[action_name]))

	if cfg.has("aim_world"):
		var aw: Variant = cfg["aim_world"]
		var reticle: Node = _find_aim_reticle()
		if is_instance_valid(reticle):
			if aw == null:
				reticle.call("clear_aim_override")
			else:
				reticle.call("set_aim_override", _parse_vec3(aw, Vector3.ZERO))


func _set_action_bool(action_name: String, pressed: bool) -> void:
	if not InputMap.has_action(action_name):
		return
	if pressed:
		Input.action_press(action_name)
		_virtual_pressed[action_name] = true
	else:
		if _virtual_pressed.has(action_name):
			Input.action_release(action_name)
			_virtual_pressed.erase(action_name)


func _set_action_strength(action_name: String, strength: float) -> void:
	if not InputMap.has_action(action_name):
		return
	var s: float = clampf(strength, 0.0, 1.0)
	if s > 0.05:
		Input.action_press(action_name, s)
		_virtual_pressed[action_name] = true
	else:
		if _virtual_pressed.has(action_name):
			Input.action_release(action_name)
			_virtual_pressed.erase(action_name)


func clear_virtual_inputs() -> void:
	for action_name: String in VIRTUAL_ACTIONS:
		if InputMap.has_action(action_name) and _virtual_pressed.has(action_name):
			Input.action_release(action_name)
	_virtual_pressed.clear()
	var reticle: Node = _find_aim_reticle()
	if is_instance_valid(reticle) and reticle.has_method("clear_aim_override"):
		reticle.call("clear_aim_override")


func _find_aim_reticle() -> Node:
	var scene_root: Node = get_tree().current_scene
	if not is_instance_valid(scene_root):
		return null
	var nodes: Dictionary = BiomechTelemetry.find_scene_nodes(scene_root)
	return nodes["aim_reticle"] as Node


func _trigger_human_tackle() -> void:
	var scene_root: Node = get_tree().current_scene
	if not is_instance_valid(scene_root):
		return
	var nodes: Dictionary = BiomechTelemetry.find_scene_nodes(scene_root)
	for act_var: Variant in nodes["actors"]:
		var act := act_var as Node
		if is_instance_valid(act) and act.has_method("try_standing_tackle"):
			act.call("try_standing_tackle")
			return


func _apply_inspect_camera(body: Dictionary) -> Dictionary:
	_ensure_inspect_cam()
	if not _inspect_active:
		var vp: Viewport = get_viewport()
		var cur_cam: Camera3D = vp.get_camera_3d() if vp != null else null
		if cur_cam != null and cur_cam != _inspect_cam:
			_prev_cam = cur_cam

	var preset_name: String = str(body.get("preset", "")).strip_edges().to_lower()
	var preset: Dictionary = CAMERA_PRESETS.get(preset_name, CAMERA_PRESETS["side_profile"])
	var cfg: Dictionary = {
		"target": str(body.get("target", "Player")),
		"preset": preset_name if CAMERA_PRESETS.has(preset_name) else "side_profile",
		"rel_yaw_deg": float(body.get("yaw_deg", preset.get("rel_yaw_deg", 90.0))),
		"pitch_deg": float(body.get("pitch_deg", preset.get("pitch_deg", 12.0))),
		"distance": float(body.get("distance", preset.get("distance", 4.5))),
		"height_offset": float(body.get("height_offset", preset.get("height_offset", 0.95))),
		"fov": float(body.get("fov", preset.get("fov", 45.0))),
		"track_target": bool(body.get("track_target", true)),
		"absolute": bool(body.get("absolute", preset.get("absolute", false))),
	}
	if body.has("world_target"):
		cfg["world_target"] = _parse_vec3(body["world_target"], Vector3.ZERO)
		cfg["has_world_target"] = true
	elif preset.has("world_target"):
		cfg["world_target"] = _parse_vec3(preset["world_target"], Vector3.ZERO)
		cfg["has_world_target"] = true
	else:
		cfg["has_world_target"] = false

	_inspect_cfg = cfg
	_inspect_active = true
	_inspect_cam.current = true
	_update_inspect_camera()

	return {
		"ok": true,
		"inspect_camera_active": true,
		"preset": cfg["preset"],
		"cam_pos": BiomechTelemetry._vec3_arr(_inspect_cam.global_position),
		"fov": _inspect_cam.fov,
	}


func _update_inspect_camera() -> void:
	if not is_instance_valid(_inspect_cam):
		return
	var scene_root: Node = get_tree().current_scene
	if not is_instance_valid(scene_root):
		return

	var focus_pos: Vector3 = Vector3.ZERO
	var base_yaw_rad: float = 0.0
	var is_abs: bool = bool(_inspect_cfg.get("absolute", false))

	if bool(_inspect_cfg.get("has_world_target", false)):
		focus_pos = _inspect_cfg["world_target"] as Vector3
	else:
		var target_name: String = str(_inspect_cfg.get("target", "Player"))
		var target_node: Node3D = _find_target_node(scene_root, target_name)
		if target_node != null:
			focus_pos = target_node.global_position
			if not is_abs:
				base_yaw_rad = target_node.rotation.y

	var height_offset: float = float(_inspect_cfg.get("height_offset", 0.95))
	var look_at_pt: Vector3 = focus_pos + Vector3(0.0, height_offset, 0.0)
	var dist: float = maxf(0.4, float(_inspect_cfg.get("distance", 4.5)))
	var pitch_rad: float = deg_to_rad(clampf(float(_inspect_cfg.get("pitch_deg", 12.0)), -80.0, 88.0))
	var rel_yaw_rad: float = deg_to_rad(float(_inspect_cfg.get("rel_yaw_deg", 90.0)))
	var total_yaw: float = rel_yaw_rad if is_abs else (base_yaw_rad - rel_yaw_rad)

	# When facing +X (base_yaw=0) and rel_yaw=90 deg, offset points along +Z (side broadcast).
	var horiz_dir: Vector3
	if is_abs:
		horiz_dir = Vector3(sin(total_yaw), 0.0, cos(total_yaw)).normalized()
	else:
		var fwd := Vector3(cos(base_yaw_rad), 0.0, -sin(base_yaw_rad))
		horiz_dir = fwd.rotated(Vector3.UP, -rel_yaw_rad).normalized()

	var cam_offset: Vector3 = horiz_dir * (dist * cos(pitch_rad)) + Vector3(0.0, dist * sin(pitch_rad), 0.0)
	_inspect_cam.fov = clampf(float(_inspect_cfg.get("fov", 45.0)), 15.0, 110.0)
	_inspect_cam.global_position = look_at_pt + cam_offset
	var up_vec: Vector3 = Vector3.FORWARD if absf(pitch_rad) > 1.48 else Vector3.UP
	_inspect_cam.look_at(look_at_pt, up_vec)


func _release_inspect_camera() -> void:
	_inspect_active = false
	if is_instance_valid(_inspect_cam):
		_inspect_cam.current = false
	if is_instance_valid(_prev_cam):
		_prev_cam.current = true
	_prev_cam = null


func _set_broadcast_camera_mode(body: Dictionary) -> Dictionary:
	var scene_root: Node = get_tree().current_scene
	if not is_instance_valid(scene_root):
		return {"ok": false, "error": "No active scene"}
	var nodes: Dictionary = BiomechTelemetry.find_scene_nodes(scene_root)
	var cam: Node = nodes["camera"] as Node
	if not is_instance_valid(cam):
		cam = scene_root.get_node_or_null("Camera3D")
	if not is_instance_valid(cam) or not cam.has_method("set_camera_mode"):
		return {"ok": false, "error": "Active scene has no BroadcastCamera"}

	var mode_val: Variant = body.get("mode", 0)
	var mode_idx: int = 0
	if mode_val is String:
		match (mode_val as String).to_upper():
			"PLAYER_BALL": mode_idx = 0
			"BALL_TV": mode_idx = 1
			"TACTICAL_TOPDOWN": mode_idx = 2
			"FOLLOW_CARRIER": mode_idx = 3
			"FREE_ROAM": mode_idx = 4
			_: mode_idx = 0
	else:
		mode_idx = clampi(int(mode_val), 0, 4)

	_release_inspect_camera()
	cam.call("set_camera_mode", mode_idx)
	(cam as Camera3D).current = true
	return {
		"ok": true,
		"camera_mode": mode_idx,
		"camera_mode_name": str(cam.call("get_camera_mode_name")) if cam.has_method("get_camera_mode_name") else "",
	}


func _find_target_node(scene_root: Node, target_name: String) -> Node3D:
	var nodes: Dictionary = BiomechTelemetry.find_scene_nodes(scene_root)
	var lc: String = target_name.strip_edges().to_lower()
	if lc == "ball" and is_instance_valid(nodes["ball"]):
		return nodes["ball"] as Node3D
	var act: CharacterBody3D = _find_actor_by_name(nodes["actors"], target_name)
	if act != null:
		return act
	var named: Node = scene_root.find_child(target_name, true, false)
	if named is Node3D:
		return named as Node3D
	return null


func _find_actor_by_name(actors: Array, actor_name: String) -> CharacterBody3D:
	var lc: String = actor_name.strip_edges().to_lower()
	for a_var: Variant in actors:
		var act := a_var as CharacterBody3D
		if is_instance_valid(act) and str(act.name).to_lower() == lc:
			return act
	return null


static func _parse_vec3(raw: Variant, fallback: Vector3) -> Vector3:
	if raw is Vector3:
		return raw as Vector3
	if raw is Array:
		var arr: Array = raw as Array
		if arr.size() >= 3:
			return Vector3(float(arr[0]), float(arr[1]), float(arr[2]))
		if arr.size() == 2:
			return Vector3(float(arr[0]), 0.0, float(arr[1]))
	if raw is Dictionary:
		var d: Dictionary = raw as Dictionary
		return Vector3(float(d.get("x", fallback.x)), float(d.get("y", fallback.y)), float(d.get("z", fallback.z)))
	return fallback


static func _sanitize_token(raw: String) -> String:
	var out: String = ""
	for i: int in range(raw.length()):
		var ch: String = raw.substr(i, 1)
		if ch.is_valid_identifier() or ch.is_valid_int() or ch == "-" or ch == "_":
			out += ch
	return out if not out.is_empty() else "default"


static func _audit_dir(session: String) -> String:
	return ProjectSettings.globalize_path("res://debug_screenshots/audits/" + session)
