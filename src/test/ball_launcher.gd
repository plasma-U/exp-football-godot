extends Node3D
class_name BallLauncher

enum ServeMode { MIXED, GROUND_PASS, AERIAL_CROSS, LEAD_PASS }

const GRAVITY: float = 9.8
const MIN_SAFE_DIST: float = 5.5
const ANGLE_OFFSETS_DEG: Array[float] = [35.0, -45.0, 75.0, -70.0, 15.0, -20.0, 100.0, -95.0]
const SERVE_DISTANCES: Array[float] = [9.5, 11.5, 10.5, 12.5]

@export var player: CharacterBody3D
@export var ball: RigidBody3D
@export var launcher_marker: Node3D
@export var status_label: Label
@export var auto_serve_enabled: bool = true
@export var auto_serve_interval: float = 3.5
@export var initial_serve_delay: float = 1.5
@export var serve_mode: ServeMode = ServeMode.MIXED
@export var pitch_safe_half_x: float = 18.5
@export var pitch_safe_half_z: float = 11.0
@export var min_serve_dist: float = 8.5
@export var max_serve_dist: float = 13.0

var _auto_timer: float = 0.0
var _serve_count: int = 0
var _mixed_index: int = 0
var _last_serve_info: Dictionary = {}

func _ready() -> void:
	_auto_timer = initial_serve_delay
	_update_status_label()

func _physics_process(delta: float) -> void:
	if Input.is_action_just_pressed("serve_ball"):
		serve_now()
	if Input.is_action_just_pressed("serve_toggle_auto"):
		toggle_auto_serve()
	if Input.is_action_just_pressed("serve_cycle_mode"):
		cycle_mode()
	if Input.is_action_just_pressed("reset"):
		reset_launcher()

	if auto_serve_enabled:
		_auto_timer -= delta
		if _auto_timer <= 0.0:
			serve_now()

func serve_now(forced_mode: int = -1) -> Dictionary:
	if player == null or ball == null:
		return {}

	var player_pos: Vector3 = player.global_position
	var player_horiz_vel := Vector3(player.velocity.x, 0.0, player.velocity.z)
	var player_speed: float = player_horiz_vel.length()
	var player_facing: Vector3 = _get_player_facing()

	var serve_idx: int = _serve_count
	var actual_mode: int = _resolve_serve_mode(forced_mode)
	var origin: Vector3 = _compute_origin(player_pos, player_facing, serve_idx)

	var target: Vector3 = player_pos
	var launch_vel: Vector3 = Vector3.ZERO
	var launch_ang_vel: Vector3 = Vector3.ZERO
	var is_lob: bool = false

	match actual_mode:
		ServeMode.GROUND_PASS:
			origin.y = 0.20
			target = _clamp_to_pitch(player_pos + player_horiz_vel * 0.20)
			target.y = 0.20
			var dir: Vector3 = _flat_dir(target - origin, player_facing)
			var target_dist: float = _flat_dist(origin, target)
			var horiz_speed: float = clampf(target_dist * 1.15, 10.5, 14.5)
			launch_vel = Vector3(dir.x * horiz_speed, 0.0, dir.z * horiz_speed)
			is_lob = false
			launch_ang_vel = Vector3(launch_vel.z / 0.20, 0.0, -launch_vel.x / 0.20)

		ServeMode.AERIAL_CROSS:
			origin.y = 0.45
			target = _clamp_to_pitch(player_pos + player_horiz_vel * 0.45)
			var target_y: float = 0.35
			target.y = target_y
			var dir: Vector3 = _flat_dir(target - origin, player_facing)
			var target_dist: float = _flat_dist(origin, target)
			var t_flight: float = clampf(target_dist / 9.2, 0.95, 1.45)
			var horiz_speed: float = (target_dist / t_flight) * 1.12
			var vy: float = (target_y - origin.y + 0.5 * GRAVITY * t_flight * t_flight) / t_flight
			launch_vel = Vector3(dir.x * horiz_speed, vy, dir.z * horiz_speed)
			is_lob = true
			var right_axis: Vector3 = dir.cross(Vector3.UP)
			right_axis = right_axis.normalized() if right_axis.length_squared() > 0.0001 else Vector3.FORWARD
			var curl_sign: float = 1.0 if (_serve_count % 2 == 0) else -1.0
			launch_ang_vel = right_axis * 12.0 + Vector3.UP * (4.0 * curl_sign)

		ServeMode.LEAD_PASS:
			var lead_dir: Vector3 = player_horiz_vel / player_speed if player_speed >= 0.4 else player_facing
			var lead_dist: float = clampf(player_speed * 0.65, 2.2, 4.5)
			target = _clamp_to_pitch(player_pos + lead_dir * lead_dist)
			origin.y = 0.20
			target.y = 0.20
			var dir: Vector3 = _flat_dir(target - origin, lead_dir)
			var target_dist: float = _flat_dist(origin, target)
			var horiz_speed: float = clampf(target_dist * 1.2, 11.0, 15.0)
			launch_vel = Vector3(dir.x * horiz_speed, 0.0, dir.z * horiz_speed)
			is_lob = false
			launch_ang_vel = Vector3(launch_vel.z / 0.20, 0.0, -launch_vel.x / 0.20)

	_serve_count += 1
	_auto_timer = auto_serve_interval
	_update_launcher_marker(origin, target)

	ball.call("request_serve", origin, launch_vel, launch_ang_vel, is_lob)

	var origin_to_player_dist: float = _flat_dist(origin, player_pos)
	_last_serve_info = {
		"mode": actual_mode,
		"mode_name": get_mode_name(actual_mode),
		"origin": origin,
		"target": target,
		"velocity": launch_vel,
		"ang_vel": launch_ang_vel,
		"is_lob": is_lob,
		"distance": origin_to_player_dist,
		"index": _serve_count,
	}
	_update_status_label()
	return _last_serve_info

func toggle_auto_serve() -> bool:
	auto_serve_enabled = not auto_serve_enabled
	if auto_serve_enabled:
		_auto_timer = auto_serve_interval
	_update_status_label()
	return auto_serve_enabled

func cycle_mode() -> int:
	serve_mode = ((int(serve_mode) + 1) % 4) as ServeMode
	_update_status_label()
	return int(serve_mode)

func set_serve_mode(mode: int) -> void:
	serve_mode = clampi(mode, int(ServeMode.MIXED), int(ServeMode.LEAD_PASS)) as ServeMode
	_update_status_label()

func get_serve_mode() -> int:
	return int(serve_mode)

func get_mode_name(mode: int = -1) -> String:
	var target_mode: int = int(serve_mode) if mode < 0 else mode
	match target_mode:
		ServeMode.MIXED:
			return "MIXED"
		ServeMode.GROUND_PASS:
			return "GROUND PASS"
		ServeMode.AERIAL_CROSS:
			return "AERIAL CROSS"
		ServeMode.LEAD_PASS:
			return "LEAD PASS"
		_:
			return "UNKNOWN"

func is_auto_serve_enabled() -> bool:
	return auto_serve_enabled

func get_serve_count() -> int:
	return _serve_count

func get_last_serve_info() -> Dictionary:
	return _last_serve_info

func reset_launcher() -> void:
	_serve_count = 0
	_mixed_index = 0
	_last_serve_info = {}
	_auto_timer = initial_serve_delay
	if launcher_marker != null:
		launcher_marker.global_position = Vector3(6.0, 0.0, 0.0)
		launcher_marker.look_at(Vector3.ZERO, Vector3.UP)
	_update_status_label()

func _resolve_serve_mode(forced_mode: int) -> int:
	if forced_mode >= int(ServeMode.GROUND_PASS) and forced_mode <= int(ServeMode.LEAD_PASS):
		return forced_mode
	if serve_mode == ServeMode.MIXED:
		var concrete: int = int(ServeMode.GROUND_PASS) + (_mixed_index % 3)
		_mixed_index += 1
		return concrete
	return int(serve_mode)

func _get_player_facing() -> Vector3:
	var facing: Vector3 = Vector3.RIGHT
	if player.has_method("get_facing_direction"):
		facing = player.call("get_facing_direction")
	else:
		facing = player.global_transform.basis.x
	facing.y = 0.0
	return facing.normalized() if facing.length_squared() > 0.0001 else Vector3.RIGHT

func _compute_origin(player_pos: Vector3, player_facing: Vector3, serve_idx: int) -> Vector3:
	var angle_deg: float = ANGLE_OFFSETS_DEG[serve_idx % ANGLE_OFFSETS_DEG.size()]
	var dist: float = clampf(SERVE_DISTANCES[serve_idx % SERVE_DISTANCES.size()], min_serve_dist, max_serve_dist)
	var candidate_dir: Vector3 = player_facing.rotated(Vector3.UP, deg_to_rad(angle_deg))
	var candidate: Vector3 = _clamp_to_pitch(player_pos + candidate_dir * dist)
	if _flat_dist(candidate, player_pos) >= MIN_SAFE_DIST:
		return candidate

	var to_center := Vector3(-player_pos.x, 0.0, -player_pos.z)
	var inward_dir: Vector3 = to_center.normalized() if to_center.length_squared() > 0.0001 else Vector3.LEFT
	var nudge_deg: float = 25.0 if (serve_idx % 2 == 0) else -25.0
	var fallback_dir: Vector3 = inward_dir.rotated(Vector3.UP, deg_to_rad(nudge_deg))
	var fallback: Vector3 = _clamp_to_pitch(player_pos + fallback_dir * dist)
	if _flat_dist(fallback, player_pos) >= MIN_SAFE_DIST:
		return fallback

	var corners: Array[Vector3] = [
		Vector3(-pitch_safe_half_x, 0.0, -pitch_safe_half_z),
		Vector3(pitch_safe_half_x, 0.0, -pitch_safe_half_z),
		Vector3(-pitch_safe_half_x, 0.0, pitch_safe_half_z),
		Vector3(pitch_safe_half_x, 0.0, pitch_safe_half_z),
	]
	var best_corner: Vector3 = corners[0]
	var best_dist: float = -1.0
	for corner in corners:
		var d: float = _flat_dist(corner, player_pos)
		if d > best_dist:
			best_dist = d
			best_corner = corner
	var corner_dir: Vector3 = _flat_dir(best_corner - player_pos, Vector3.LEFT)
	return _clamp_to_pitch(player_pos + corner_dir * minf(dist, best_dist))

func _clamp_to_pitch(p: Vector3) -> Vector3:
	return Vector3(
		clampf(p.x, -pitch_safe_half_x, pitch_safe_half_x),
		p.y,
		clampf(p.z, -pitch_safe_half_z, pitch_safe_half_z)
	)

func _flat_dir(v: Vector3, fallback: Vector3) -> Vector3:
	var flat := Vector3(v.x, 0.0, v.z)
	if flat.length_squared() > 0.0001:
		return flat.normalized()
	var fb := Vector3(fallback.x, 0.0, fallback.z)
	return fb.normalized() if fb.length_squared() > 0.0001 else Vector3.RIGHT

func _flat_dist(a: Vector3, b: Vector3) -> float:
	var dx: float = a.x - b.x
	var dz: float = a.z - b.z
	return sqrt(dx * dx + dz * dz)

func _update_launcher_marker(origin: Vector3, target: Vector3) -> void:
	if launcher_marker == null:
		return
	var marker_pos := Vector3(origin.x, 0.0, origin.z)
	var look_target := Vector3(target.x, 0.0, target.z)
	launcher_marker.global_position = marker_pos
	if _flat_dist(marker_pos, look_target) > 0.01:
		launcher_marker.look_at(look_target, Vector3.UP)

func _update_status_label() -> void:
	if status_label == null:
		return
	var auto_text: String = "ON" if auto_serve_enabled else "OFF"
	var last_name: String = str(_last_serve_info.get("mode_name", "None"))
	status_label.text = "Ball Launcher Test | Mode: %s | Auto: %s (%.1fs) | Last: %s (#%d)\n[F] Serve Now   [G] Auto ON/OFF   [V] Cycle Mode   [R] Reset" % [
		get_mode_name(),
		auto_text,
		auto_serve_interval,
		last_name,
		_serve_count,
	]
