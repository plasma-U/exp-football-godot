extends SceneTree

const BALL_SCRIPT_PATH: String = "res://src/ball/ball_controller.gd"

var _failures: Array[String] = []
var _checks: int = 0

var _root: Node3D = null
var _ball: RigidBody3D = null
var _actor_a: MockActor = null
var _actor_b: MockActor = null

var _dribble_events: Array[Dictionary] = []
var _receive_events: Array[Dictionary] = []
var _kick_events: Array[Dictionary] = []


class MockActor extends CharacterBody3D:
	var close_control: bool = false
	var sprint: bool = false
	var move_vel: Vector3 = Vector3.ZERO
	var manual_move: bool = false
	var hold_pos: Vector3 = Vector3(0.42, 1.15, 0.0)

	func is_close_control_active() -> bool:
		return close_control

	func is_sprint_active() -> bool:
		return sprint

	func get_ball_hold_world_position() -> Vector3:
		return global_position + hold_pos

	func reset_to_start() -> void:
		velocity = Vector3.ZERO
		move_vel = Vector3.ZERO
		close_control = false
		sprint = false

	func step_actor(dt: float) -> void:
		if not manual_move:
			velocity = move_vel
			global_position += velocity * dt
			var horiz := Vector3(velocity.x, 0.0, velocity.z)
			if horiz.length_squared() > 0.01:
				var yaw: float = atan2(-horiz.z, horiz.x)
				rotation = Vector3(0.0, yaw, 0.0)


func _init() -> void:
	call_deferred("_run_all")


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)
		push_error("FAIL: " + msg)
	else:
		print("[PASS] " + msg)


func _flat_dist(a: Vector3, b: Vector3) -> float:
	var dx: float = a.x - b.x
	var dz: float = a.z - b.z
	return sqrt(dx * dx + dz * dz)


func _horiz_speed(v: Vector3) -> float:
	return sqrt(v.x * v.x + v.z * v.z)


func _build_world() -> void:
	_root = Node3D.new()
	_root.name = "BallControlTestRoot"
	root.add_child(_root)

	# Static pitch floor.
	var floor_body := StaticBody3D.new()
	floor_body.name = "PitchFloor"
	var floor_col := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(60.0, 1.0, 40.0)
	floor_col.shape = floor_box
	floor_col.position = Vector3(0.0, -0.5, 0.0)
	floor_body.add_child(floor_col)
	_root.add_child(floor_body)

	_actor_a = MockActor.new()
	_actor_a.name = "ActorA"
	_root.add_child(_actor_a)

	_actor_b = MockActor.new()
	_actor_b.name = "ActorB"
	_root.add_child(_actor_b)

	_ball = RigidBody3D.new()
	_ball.name = "Ball"
	_ball.set_script(load(BALL_SCRIPT_PATH))
	var ball_col := CollisionShape3D.new()
	var ball_sphere := SphereShape3D.new()
	ball_sphere.radius = 0.20
	ball_col.shape = ball_sphere
	_ball.add_child(ball_col)
	_ball.set("handle_reset_input", false)
	_ball.set("player", _actor_a)
	_ball.set("pitch_half_x", 25.0)
	_ball.set("pitch_half_z", 15.0)
	_root.add_child(_ball)
	_ball.call("register_actor", _actor_b)

	_ball.connect("actor_dribble_touched", func(actor: Node3D, contact_pos: Vector3, push_dir: Vector3, interval: float) -> void:
		_dribble_events.append({"actor": actor, "pos": contact_pos, "dir": push_dir, "interval": interval})
	)
	_ball.connect("actor_ball_received", func(actor: Node3D, contact_pos: Vector3, out_dir: Vector3, speed: float) -> void:
		_receive_events.append({"actor": actor, "pos": contact_pos, "dir": out_dir, "speed": speed})
	)
	_ball.connect("actor_kick_executed", func(actor: Node3D, contact_pos: Vector3, kick_dir: Vector3, kick_type: StringName, spin_vec: Vector3) -> void:
		_kick_events.append({"actor": actor, "pos": contact_pos, "dir": kick_dir, "type": kick_type, "spin": spin_vec})
	)


func _reset_test(a_pos: Vector3, b_pos: Vector3, ball_pos: Vector3, ball_vel: Vector3 = Vector3.ZERO) -> void:
	_dribble_events.clear()
	_receive_events.clear()
	_kick_events.clear()
	_actor_a.reset_to_start()
	_actor_a.manual_move = false
	_actor_a.global_position = a_pos
	_actor_a.rotation = Vector3.ZERO
	_actor_b.reset_to_start()
	_actor_b.manual_move = false
	_actor_b.global_position = b_pos
	_actor_b.rotation = Vector3.ZERO
	_ball.call("request_serve", ball_pos, ball_vel, Vector3.ZERO, false)


func _step(frames: int) -> void:
	var dt: float = 1.0 / float(Engine.physics_ticks_per_second)
	for _i: int in range(frames):
		_actor_a.step_actor(dt)
		_actor_b.step_actor(dt)
		await physics_frame


func _test_straight_jog_dribble() -> void:
	_reset_test(Vector3(-8.0, 0.0, 0.0), Vector3(0.0, 0.0, 10.0), Vector3(-7.35, 0.20, 0.0))
	await _step(2)
	_actor_a.move_vel = Vector3(5.2, 0.0, 0.0)

	var max_dist: float = 0.0
	var min_vx: float = INF
	var dt: float = 1.0 / float(Engine.physics_ticks_per_second)
	var frames: int = int(2.0 * Engine.physics_ticks_per_second)
	for _i: int in range(frames):
		_actor_a.step_actor(dt)
		await physics_frame
		var d: float = _flat_dist(_ball.global_position, _actor_a.global_position)
		if d > max_dist:
			max_dist = d
		if _ball.linear_velocity.x < min_vx:
			min_vx = _ball.linear_velocity.x

	_check(max_dist <= 1.4, "Straight jog dribble keeps ball within 1.4m (max=%.3fm)" % max_dist)
	_check(min_vx >= -0.05, "Straight jog dribble has zero backward velocity spikes (min_vx=%.3fm/s)" % min_vx)
	_check(_dribble_events.size() >= 3, "Straight jog dribble emitted multiple touches (count=%d)" % _dribble_events.size())


func _test_sharp_turns() -> void:
	# 90-degree turn: +X -> +Z
	_reset_test(Vector3(-8.0, 0.0, -4.0), Vector3(0.0, 0.0, 12.0), Vector3(-7.35, 0.20, -4.0))
	await _step(2)
	_actor_a.move_vel = Vector3(5.0, 0.0, 0.0)
	await _step(36) # 0.6s
	var turn_pos_90: Vector3 = _ball.global_position
	_actor_a.move_vel = Vector3(0.0, 0.0, 5.0)
	var max_dist_90: float = 0.0
	var dt: float = 1.0 / float(Engine.physics_ticks_per_second)
	for _i: int in range(72): # 1.2s
		_actor_a.step_actor(dt)
		await physics_frame
		max_dist_90 = maxf(max_dist_90, _flat_dist(_ball.global_position, _actor_a.global_position))
	var gained_z: float = _ball.global_position.z - turn_pos_90.z
	_check(max_dist_90 <= 1.5, "90-degree turn retains ball within 1.5m (max=%.3fm)" % max_dist_90)
	_check(gained_z > 1.5, "90-degree turn redirects ball along +Z (gained_z=%.3fm)" % gained_z)

	# 180-degree turn: +X -> -X
	_reset_test(Vector3(-6.0, 0.0, 0.0), Vector3(0.0, 0.0, 12.0), Vector3(-5.35, 0.20, 0.0))
	await _step(2)
	_actor_a.move_vel = Vector3(5.0, 0.0, 0.0)
	await _step(36) # 0.6s
	var turn_pos_180: Vector3 = _ball.global_position
	_actor_a.move_vel = Vector3(-5.0, 0.0, 0.0)
	var max_dist_180: float = 0.0
	for _i: int in range(72): # 1.2s
		_actor_a.step_actor(dt)
		await physics_frame
		max_dist_180 = maxf(max_dist_180, _flat_dist(_ball.global_position, _actor_a.global_position))
	var gained_neg_x: float = turn_pos_180.x - _ball.global_position.x
	_check(max_dist_180 <= 1.5, "180-degree turn retains ball within 1.5m (max=%.3fm)" % max_dist_180)
	_check(gained_neg_x > 1.5, "180-degree turn redirects ball along -X (gained_neg_x=%.3fm)" % gained_neg_x)


func _test_lateral_offset_recovery() -> void:
	_reset_test(Vector3(-6.0, 0.0, 0.0), Vector3(0.0, 0.0, 12.0), Vector3(-5.55, 0.20, 0.45))
	await _step(2)
	_actor_a.move_vel = Vector3(5.0, 0.0, 0.0)
	await _step(60) # 1.0s
	var final_lat: float = absf(_ball.global_position.z)
	_check(final_lat < 0.22, "Lateral offset (0.45m) pulled back toward center line within 1.0s (final_z=%.3fm)" % final_lat)


func _test_stop_trap() -> void:
	_reset_test(Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.0, 12.0), Vector3(0.85, 0.20, 0.0), Vector3(-2.5, 0.0, 0.0))
	await _step(2)
	_actor_a.move_vel = Vector3.ZERO
	await _step(18) # 0.3s
	var final_speed: float = _horiz_speed(_ball.linear_velocity)
	var final_dist: float = _flat_dist(_ball.global_position, _actor_a.global_position)
	_check(_receive_events.size() >= 1, "Stop-trap emitted ball_received event (count=%d)" % _receive_events.size())
	_check(final_speed < 1.0, "Stop-trap settles slow ball below 1.0 m/s (speed=%.3fm/s)" % final_speed)
	_check(final_dist < 1.0, "Stop-trap keeps ball within 1.0m (dist=%.3fm)" % final_dist)


func _measure_band_avg_speed(speed: float, is_close: bool, is_sprint: bool) -> float:
	_reset_test(Vector3(-10.0, 0.0, 0.0), Vector3(0.0, 0.0, 12.0), Vector3(-9.35, 0.20, 0.0))
	await _step(2)
	_actor_a.close_control = is_close
	_actor_a.sprint = is_sprint
	_actor_a.move_vel = Vector3(speed, 0.0, 0.0)
	var sum_speed: float = 0.0
	var frames: int = 108 # 1.8s
	var dt: float = 1.0 / float(Engine.physics_ticks_per_second)
	for _i: int in range(frames):
		_actor_a.step_actor(dt)
		await physics_frame
		sum_speed += _horiz_speed(_ball.linear_velocity)
	return sum_speed / float(frames)


func _test_speed_band_separation() -> void:
	var close_avg: float = await _measure_band_avg_speed(3.3, true, false)
	var jog_avg: float = await _measure_band_avg_speed(5.2, false, false)
	var sprint_avg: float = await _measure_band_avg_speed(8.0, false, true)
	_check(
		sprint_avg > jog_avg and jog_avg > close_avg,
		"Speed-band avg ball speeds ordered sprint > jog > close (%.2f > %.2f > %.2f)" % [sprint_avg, jog_avg, close_avg]
	)


func _test_per_actor_cooldown_independence() -> void:
	# Place Actor A right behind the ball moving +X, Actor B slightly further away initially.
	_reset_test(Vector3(-0.60, 0.0, 0.0), Vector3(0.0, 0.0, 12.0), Vector3(0.0, 0.20, 0.0))
	await _step(2)
	_actor_a.manual_move = true
	_actor_a.velocity = Vector3(4.5, 0.0, 0.0)
	_actor_b.manual_move = true
	_actor_b.velocity = Vector3.ZERO
	await _step(1)

	var a_on_cd: bool = bool(_ball.call("is_actor_touch_on_cooldown", _actor_a))
	var b_on_cd: bool = bool(_ball.call("is_actor_touch_on_cooldown", _actor_b))
	_check(a_on_cd, "Actor A enters per-actor touch cooldown immediately after dribbling")
	_check(not b_on_cd, "Actor B is NOT locked out by Actor A's dribble cooldown")

	# Move Actor B right into reach on the very next frame while Actor A is still on cooldown.
	var ball_pos: Vector3 = _ball.global_position
	_actor_b.global_position = Vector3(ball_pos.x - 0.55, 0.0, ball_pos.z)
	_actor_b.velocity = Vector3(5.0, 0.0, 0.0)
	_actor_a.velocity = Vector3.ZERO
	await _step(2)

	var b_touched_immediately: bool = false
	for ev: Dictionary in _dribble_events:
		if ev.get("actor") == _actor_b:
			b_touched_immediately = true
			break
	var a_still_cd: bool = bool(_ball.call("is_actor_touch_on_cooldown", _actor_a))
	_check(b_touched_immediately and a_still_cd, "Actor B touches ball while Actor A is still on cooldown")


func _test_is_ball_actively_dribbled() -> void:
	_reset_test(Vector3(-5.0, 0.0, 0.0), Vector3(0.0, 0.0, 12.0), Vector3(-4.35, 0.20, 0.0))
	await _step(2)
	_actor_a.move_vel = Vector3(5.0, 0.0, 0.0)
	await _step(10)
	var dribbled_active: bool = bool(_ball.call("is_ball_actively_dribbled"))
	_check(dribbled_active, "is_ball_actively_dribbled() returns true during active dribble")

	# Fast kick > 12 m/s.
	_ball.call("request_kick", Vector3.RIGHT, 15.0, 0.5, false, 0.25, Vector3.ZERO, &"shot", _actor_a)
	await _step(2)
	var dribbled_after_kick: bool = bool(_ball.call("is_ball_actively_dribbled"))
	_check(not dribbled_after_kick, "is_ball_actively_dribbled() returns false after fast kick (>12 m/s)")

	# Held by GK.
	_ball.call("request_gk_catch", _actor_b)
	await _step(2)
	var dribbled_during_gk: bool = bool(_ball.call("is_ball_actively_dribbled"))
	_check(not dribbled_during_gk, "is_ball_actively_dribbled() returns false while held by GK")

	# Backward-compatibility sanity check for get_possession_actor().
	var poss_actor: Node3D = _ball.call("get_possession_actor") as Node3D
	_check(poss_actor == _actor_b, "get_possession_actor() returns GK holder when caught")


func _run_all() -> void:
	_build_world()
	await _step(2)

	await _test_straight_jog_dribble()
	await _test_sharp_turns()
	await _test_lateral_offset_recovery()
	await _test_stop_trap()
	await _test_speed_band_separation()
	await _test_per_actor_cooldown_independence()
	await _test_is_ball_actively_dribbled()

	print("validate_ball_control summary: %d checks, %d failures" % [_checks, _failures.size()])
	if _failures.is_empty():
		quit(0)
	else:
		quit(1)
