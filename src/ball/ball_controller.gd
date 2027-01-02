extends RigidBody3D

signal dribble_touched(contact_world_pos: Vector3, push_dir: Vector3, touch_interval: float)
signal ball_received(contact_world_pos: Vector3, out_dir: Vector3, receive_speed: float)
signal kick_executed(contact_world_pos: Vector3, kick_dir: Vector3, kick_type: StringName, spin_vec: Vector3)
signal actor_dribble_touched(actor: Node3D, contact_world_pos: Vector3, push_dir: Vector3, touch_interval: float)
signal actor_ball_received(actor: Node3D, contact_world_pos: Vector3, out_dir: Vector3, receive_speed: float)
signal actor_kick_executed(actor: Node3D, contact_world_pos: Vector3, kick_dir: Vector3, kick_type: StringName, spin_vec: Vector3)
signal gk_ball_caught(keeper: Node3D, contact_world_pos: Vector3)
signal gk_ball_parried(keeper: Node3D, contact_world_pos: Vector3, deflect_dir: Vector3)
signal gk_ball_distributed(keeper: Node3D, release_world_pos: Vector3, launch_dir: Vector3, dist_type: StringName)
signal ball_out_of_bounds(boundary: StringName, exit_pos: Vector3, last_touch_actor: Node3D)
signal ball_net_hit(impact_speed: float)
signal ball_post_hit(impact_speed: float)

@export var player: Node3D
@export var west_goal_enabled: bool = false
@export var handle_reset_input: bool = true
@export var extra_actors: Array[NodePath] = []
@export var ball_radius: float = 0.20
@export var spawn_position: Vector3 = Vector3(2.0, 0.20, 0.0)
@export var restitution: float = 0.6
@export var grass_friction: float = 0.5
@export var ground_rolling_decel: float = 2.0
@export var ground_drag_coeff: float = 0.22
@export var rest_speed_threshold: float = 0.08
@export var grounded_height_tolerance: float = 0.03
@export var grounded_max_vy: float = 0.35

@export var pitch_half_x: float = 20.0
@export var pitch_half_z: float = 12.5
@export var goal_mouth_half_z: float = 3.66
@export var goal_mouth_height: float = 2.44
@export var goal_back_x: float = 21.5
@export var net_restitution: float = 0.16
@export var net_damping: float = 0.55
@export var out_of_bounds_enabled: bool = false
@export var apron_margin_x: float = 2.4
@export var apron_margin_z: float = 0.75

@export var touch_reach: float = 0.82
@export var carrier_turn_reach: float = 1.05
@export var carrier_pocket_close_dist: float = 0.52
@export var carrier_pocket_jog_dist: float = 0.60
@export var carrier_pocket_sprint_dist: float = 0.74
@export var pocket_guide_strength: float = 0.62
@export var foot_pocket_dribble_enabled: bool = true
@export var foot_pocket_spring_close: float = 16.0
@export var foot_pocket_spring_jog: float = 13.5
@export var foot_pocket_spring_sprint: float = 12.0
@export var stop_trap_reach: float = 0.95
@export var stop_trap_max_ball_speed: float = 5.8
@export var stop_trap_min_ball_speed: float = 0.35
@export var carrier_soft_bounce_age: float = 0.65
@export var carrier_protect_age: float = 0.85
@export var carrier_protect_dist: float = 1.55
@export var first_touch_shield_duration: float = 0.35
@export var touch_max_height: float = 0.85
@export var receive_max_height: float = 1.55
@export var touch_min_player_speed: float = 0.25
@export var close_touch_ref_speed: float = 3.3
@export var jog_touch_ref_speed: float = 5.2
@export var sprint_touch_ref_speed: float = 8.0
@export var close_touch_interval: float = 0.17
@export var jog_touch_interval: float = 0.27
@export var sprint_touch_interval: float = 0.30
@export var close_touch_push_bonus: float = 0.75
@export var jog_touch_push_bonus: float = 1.15
@export var sprint_touch_push_bonus: float = 1.35
@export var cut_redirect_min: float = 0.35
@export var cut_align_threshold: float = 0.707

@export var receive_reach: float = 1.05
@export var receive_min_ball_speed: float = 4.0
@export var receive_approach_dot_min: float = 0.15
@export var receive_cooldown: float = 0.28
@export var receive_close_ratio_headon: float = 0.12
@export var receive_close_ratio_angled: float = 0.22
@export var receive_close_max_speed: float = 2.2
@export var receive_jog_ratio_headon: float = 0.42
@export var receive_jog_ratio_aligned: float = 0.54
@export var receive_jog_max_speed: float = 7.2
@export var receive_jog_redirect_weight: float = 0.55
@export var receive_sprint_speed_ratio: float = 0.72
@export var receive_sprint_min_bonus: float = 2.2
@export var receive_sprint_max_speed: float = 12.0

@export var player_capsule_radius: float = 0.35
@export var player_capsule_height: float = 1.8
@export var body_bounce: float = 0.08
@export var lob_landing_bounce_scale: float = 0.45
@export var lob_backspin_horiz_check: float = 0.60
@export var air_drag_coeff: float = 0.016
@export var magnus_coeff: float = 0.012
@export var air_spin_decay: float = 0.75
@export var ground_side_spin_decel: float = 6.0

var _reset_pending: bool = false
var _grounded: bool = false
var _touch_cooldown_timer: float = 0.0
var _kick_grace_timer: float = 0.0
var _pending_kick: bool = false
var _pending_kick_vel: Vector3 = Vector3.ZERO
var _pending_kick_ang_vel: Vector3 = Vector3.ZERO
var _pending_kick_is_lob: bool = false
var _pending_kick_cooldown: float = 0.28
var _pending_kick_type: StringName = &""
var _pending_kick_actor: Node3D = null
var _pending_tackle: bool = false
var _pending_tackle_actor: Node3D = null
var _pending_tackle_vel: Vector3 = Vector3.ZERO
var _pending_tackle_ang_vel: Vector3 = Vector3.ZERO
var _pending_tackle_victim: Node3D = null
var _pending_tackle_victim_lockout: float = 0.45
var _pending_tackle_grace: float = 0.12
var _pending_tackle_emit_kick_signal: bool = true
var _pending_cutback: bool = false
var _pending_cutback_actor: Node3D = null
var _pending_cutback_dir: Vector3 = Vector3.RIGHT
var _pending_cutback_speed: float = 5.0
var _pending_skill: bool = false
var _pending_skill_actor: Node3D = null
var _pending_skill_dir: Vector3 = Vector3.RIGHT
var _pending_skill_speed: float = 4.2
var _registered_actors: Array[CharacterBody3D] = []
var _actor_lockout_timers: Dictionary = {}
var _actor_touch_cooldowns: Dictionary = {}
var _last_touch_actor: Node3D = null
var _carrier_shield_timer: float = 0.0
var _last_touch_age: float = 999.0
var _last_touch_was_kick: bool = false
var _pending_serve: bool = false
var _pending_serve_pos: Vector3 = Vector3.ZERO
var _pending_serve_vel: Vector3 = Vector3.ZERO
var _pending_serve_ang_vel: Vector3 = Vector3.ZERO
var _pending_serve_is_lob: bool = false
var _gk_holder: Node3D = null
var _pending_gk_catch: bool = false
var _pending_gk_catch_keeper: Node3D = null
var _pending_gk_release: bool = false
var _pending_gk_release_keeper: Node3D = null
var _pending_gk_release_pos: Vector3 = Vector3.ZERO
var _pending_gk_release_vel: Vector3 = Vector3.ZERO
var _pending_gk_release_ang_vel: Vector3 = Vector3.ZERO
var _pending_gk_release_is_lob: bool = false
var _pending_gk_release_type: StringName = &"throw"
var _pending_gk_parry: bool = false
var _pending_gk_parry_keeper: Node3D = null
var _pending_gk_parry_vel: Vector3 = Vector3.ZERO
var _pending_gk_parry_ang_vel: Vector3 = Vector3.ZERO
var _lob_soft_bounce_armed: bool = false
var _lob_has_left_ground: bool = false
var _prev_vel_y: float = 0.0
var _prev_ball_pos: Vector3 = Vector3.ZERO
var _has_prev_ball_pos: bool = false
var _oob_reported: bool = false
var _net_hit_cooldown: float = 0.0
var _post_hit_cooldown: float = 0.0
var _match_context: Node = null

func _ready() -> void:
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp = 0.0
	can_sleep = false
	contact_monitor = true
	max_contacts_reported = 4

	if physics_material_override == null:
		var mat := PhysicsMaterial.new()
		mat.bounce = restitution
		mat.friction = grass_friction
		physics_material_override = mat

func _physics_process(_delta: float) -> void:
	if handle_reset_input and Input.is_action_just_pressed("reset"):
		request_reset()

func register_actor(actor: CharacterBody3D) -> void:
	if actor == null or _registered_actors.has(actor):
		return
	_registered_actors.append(actor)

func unregister_actor(actor: CharacterBody3D) -> void:
	if actor == null:
		return
	_registered_actors.erase(actor)


func set_match_context(ctx: Node) -> void:
	_match_context = ctx

func set_actor_touch_lockout(actor: Node3D, duration: float) -> void:
	if actor == null or duration <= 0.0:
		return
	var id: int = actor.get_instance_id()
	var existing: float = float(_actor_lockout_timers.get(id, 0.0))
	_actor_lockout_timers[id] = maxf(existing, duration)

func is_actor_touch_locked(actor: Node3D) -> bool:
	if actor == null:
		return false
	return float(_actor_lockout_timers.get(actor.get_instance_id(), 0.0)) > 0.0

func is_actor_touch_on_cooldown(actor: Node3D) -> bool:
	if actor == null:
		return false
	return float(_actor_touch_cooldowns.get(actor.get_instance_id(), 0.0)) > 0.0

func _set_actor_touch_cooldown(actor: Node3D, duration: float) -> void:
	if actor == null or duration <= 0.0:
		return
	_actor_touch_cooldowns[actor.get_instance_id()] = duration

func is_ball_actively_dribbled(max_age: float = 0.55, max_dist: float = 1.65) -> bool:
	if is_held_by_gk() or not is_instance_valid(_last_touch_actor):
		return false
	if _last_touch_age > max_age:
		return false
	var dx: float = global_position.x - _last_touch_actor.global_position.x
	var dz: float = global_position.z - _last_touch_actor.global_position.z
	if dx * dx + dz * dz > max_dist * max_dist:
		return false
	var horiz_speed_sq: float = linear_velocity.x * linear_velocity.x + linear_velocity.z * linear_velocity.z
	return horiz_speed_sq <= 11.5 * 11.5

func _tick_timer_dict(timers: Dictionary, dt: float) -> void:
	if timers.is_empty():
		return
	var expired_ids: Array = []
	for actor_id: Variant in timers:
		var remaining: float = float(timers[actor_id]) - dt
		if remaining <= 0.0:
			expired_ids.append(actor_id)
		else:
			timers[actor_id] = remaining
	for expired_id: Variant in expired_ids:
		timers.erase(expired_id)

func is_out_of_bounds_reported() -> bool:
	return _oob_reported

func get_last_touch_actor() -> Node3D:
	return _last_touch_actor if is_instance_valid(_last_touch_actor) else null

func get_last_touch_age() -> float:
	return _last_touch_age

func transfer_actor_state(from_actor: Node3D, to_actor: Node3D) -> void:
	if not is_instance_valid(from_actor) or not is_instance_valid(to_actor):
		return
	if _last_touch_actor == from_actor:
		_last_touch_actor = to_actor
	var from_id: int = from_actor.get_instance_id()
	var to_id: int = to_actor.get_instance_id()
	if _actor_lockout_timers.has(from_id):
		_actor_lockout_timers[to_id] = _actor_lockout_timers[from_id]
		_actor_lockout_timers.erase(from_id)
	if _actor_touch_cooldowns.has(from_id):
		_actor_touch_cooldowns[to_id] = _actor_touch_cooldowns[from_id]
		_actor_touch_cooldowns.erase(from_id)

func get_possession_actor(max_dist: float = 1.6) -> Node3D:
	if is_held_by_gk():
		return _gk_holder
	if is_instance_valid(_last_touch_actor) and _last_touch_age <= 1.2:
		var last_dx: float = global_position.x - _last_touch_actor.global_position.x
		var last_dz: float = global_position.z - _last_touch_actor.global_position.z
		if sqrt(last_dx * last_dx + last_dz * last_dz) <= max_dist:
			return _last_touch_actor

	var best_actor: Node3D = null
	var best_dist: float = INF
	var second_dist: float = INF
	for actor: CharacterBody3D in _collect_actors():
		var dx: float = global_position.x - actor.global_position.x
		var dz: float = global_position.z - actor.global_position.z
		var d: float = sqrt(dx * dx + dz * dz)
		if d <= 1.05:
			if d < best_dist:
				second_dist = best_dist
				best_dist = d
				best_actor = actor
			elif d < second_dist:
				second_dist = d
	if best_actor != null and (second_dist == INF or second_dist - best_dist > 0.12):
		return best_actor
	return null

func request_reset() -> void:
	_reset_pending = true
	_touch_cooldown_timer = 0.0
	_kick_grace_timer = 0.0
	_pending_kick = false
	_pending_kick_vel = Vector3.ZERO
	_pending_kick_ang_vel = Vector3.ZERO
	_pending_kick_is_lob = false
	_pending_kick_type = &""
	_pending_kick_actor = null
	_pending_tackle = false
	_pending_tackle_actor = null
	_pending_tackle_victim = null
	_pending_cutback = false
	_pending_cutback_actor = null
	_pending_skill = false
	_pending_skill_actor = null
	_actor_lockout_timers.clear()
	_actor_touch_cooldowns.clear()
	_last_touch_actor = null
	_last_touch_age = 999.0
	_last_touch_was_kick = false
	_pending_serve = false
	_clear_gk_state()
	_lob_soft_bounce_armed = false
	_lob_has_left_ground = false
	_prev_vel_y = 0.0
	_has_prev_ball_pos = false
	_oob_reported = false
	_net_hit_cooldown = 0.0
	_post_hit_cooldown = 0.0
	sleeping = false
	if player != null and player.has_method("reset_to_start"):
		player.call("reset_to_start")
	if get_parent() != null:
		var goal_zone: Node = get_parent().get_node_or_null("Goal/GoalZone")
		if goal_zone != null and goal_zone.has_method("reset_flash"):
			goal_zone.call("reset_flash", true)

func request_kick(dir: Vector3, horiz_speed: float, vertical_vel: float, is_lob: bool = false, cooldown: float = 0.28, initial_ang_vel: Vector3 = Vector3.ZERO, kick_type: StringName = &"", kicker: Node3D = null) -> void:
	var flat_dir := Vector3(dir.x, 0.0, dir.z)
	if flat_dir.length_squared() < 0.0001:
		flat_dir = Vector3.RIGHT
	else:
		flat_dir = flat_dir.normalized()
	_pending_kick = true
	_pending_kick_vel = Vector3(flat_dir.x * horiz_speed, vertical_vel, flat_dir.z * horiz_speed)
	_pending_kick_ang_vel = initial_ang_vel
	_pending_kick_is_lob = is_lob
	_pending_kick_cooldown = maxf(0.0, cooldown)
	_pending_kick_type = kick_type if kick_type != &"" else (&"lob" if is_lob else &"kick")
	_pending_kick_actor = kicker if kicker != null else player
	_oob_reported = false
	sleeping = false

func request_tackle_impulse(
	tackler: Node3D,
	push_dir: Vector3,
	push_speed: float = 6.2,
	victim: Node3D = null,
	victim_lockout: float = 0.45,
	touch_grace: float = 0.12,
	emit_kick_signal: bool = true
) -> void:
	var flat_dir := Vector3(push_dir.x, 0.0, push_dir.z)
	if flat_dir.length_squared() < 0.0001:
		flat_dir = Vector3.RIGHT
	else:
		flat_dir = flat_dir.normalized()
	var safe_radius: float = maxf(0.05, ball_radius)
	_pending_tackle = true
	_pending_tackle_actor = tackler
	_pending_tackle_vel = Vector3(flat_dir.x * push_speed, 0.35, flat_dir.z * push_speed)
	_pending_tackle_ang_vel = Vector3(_pending_tackle_vel.z / safe_radius, 0.0, -_pending_tackle_vel.x / safe_radius)
	_pending_tackle_victim = victim
	_pending_tackle_victim_lockout = maxf(0.0, victim_lockout)
	_pending_tackle_grace = maxf(0.0, touch_grace)
	_pending_tackle_emit_kick_signal = emit_kick_signal
	sleeping = false

func request_cutback_touch(actor: Node3D, desired_dir: Vector3, target_speed: float = 5.8) -> void:
	if actor == null or not is_instance_valid(actor):
		return
	var flat_dir := Vector3(desired_dir.x, 0.0, desired_dir.z)
	if flat_dir.length_squared() < 0.0001:
		return
	_pending_cutback = true
	_pending_cutback_actor = actor
	_pending_cutback_dir = flat_dir.normalized()
	_pending_cutback_speed = clampf(target_speed, 3.8, 6.5)
	sleeping = false

func request_skill_touch(actor: Node3D, dir: Vector3, target_speed: float = 4.2) -> bool:
	if actor == null or not is_instance_valid(actor) or is_held_by_gk():
		return false
	var flat_dir := Vector3(dir.x, 0.0, dir.z)
	if flat_dir.length_squared() < 0.0001:
		return false
	var dx: float = global_position.x - actor.global_position.x
	var dz: float = global_position.z - actor.global_position.z
	if dx * dx + dz * dz > 1.35 * 1.35 or global_position.y > 0.65:
		return false
	_pending_skill = true
	_pending_skill_actor = actor
	_pending_skill_dir = flat_dir.normalized()
	_pending_skill_speed = clampf(target_speed, 1.5, 8.0)
	sleeping = false
	return true

func request_serve(spawn_pos: Vector3, launch_vel: Vector3, launch_ang_vel: Vector3 = Vector3.ZERO, is_lob: bool = false) -> void:
	_pending_serve = true
	_pending_serve_pos = spawn_pos
	_pending_serve_vel = launch_vel
	_pending_serve_ang_vel = launch_ang_vel
	_pending_serve_is_lob = is_lob
	_pending_kick = false
	_pending_kick_type = &""
	_pending_kick_actor = null
	_pending_skill = false
	_pending_skill_actor = null
	_actor_touch_cooldowns.clear()
	_oob_reported = false
	sleeping = false

func is_held_by_gk() -> bool:
	return is_instance_valid(_gk_holder)

func get_gk_holder() -> Node3D:
	return _gk_holder if is_instance_valid(_gk_holder) else null

func request_gk_catch(keeper: Node3D) -> void:
	if keeper == null or not is_instance_valid(keeper):
		return
	_pending_gk_catch = true
	_pending_gk_catch_keeper = keeper
	_pending_kick = false
	_pending_tackle = false
	_pending_gk_release = false
	_pending_gk_parry = false
	_pending_cutback = false
	_pending_cutback_actor = null
	_pending_skill = false
	_pending_skill_actor = null
	_actor_touch_cooldowns.clear()
	_oob_reported = false
	sleeping = false

func request_gk_release(keeper: Node3D, release_pos: Vector3, launch_vel: Vector3, launch_ang_vel: Vector3 = Vector3.ZERO, is_lob: bool = false, dist_type: StringName = &"throw") -> void:
	_pending_gk_release = true
	_pending_gk_release_keeper = keeper
	_pending_gk_release_pos = release_pos
	_pending_gk_release_vel = launch_vel
	_pending_gk_release_ang_vel = launch_ang_vel
	_pending_gk_release_is_lob = is_lob
	_pending_gk_release_type = dist_type
	_pending_gk_catch = false
	_oob_reported = false
	sleeping = false

func request_gk_parry(keeper: Node3D, deflect_vel: Vector3, deflect_ang_vel: Vector3 = Vector3.ZERO) -> void:
	_pending_gk_parry = true
	_pending_gk_parry_keeper = keeper
	_pending_gk_parry_vel = deflect_vel
	_pending_gk_parry_ang_vel = deflect_ang_vel
	_pending_gk_catch = false
	_pending_kick = false
	_pending_tackle = false
	sleeping = false

func _clear_gk_state() -> void:
	_gk_holder = null
	_pending_gk_catch = false
	_pending_gk_catch_keeper = null
	_pending_gk_release = false
	_pending_gk_release_keeper = null
	_pending_gk_release_pos = Vector3.ZERO
	_pending_gk_release_vel = Vector3.ZERO
	_pending_gk_release_ang_vel = Vector3.ZERO
	_pending_gk_release_is_lob = false
	_pending_gk_release_type = &"throw"
	_pending_gk_parry = false
	_pending_gk_parry_keeper = null
	_pending_gk_parry_vel = Vector3.ZERO
	_pending_gk_parry_ang_vel = Vector3.ZERO
	gravity_scale = 1.0

func _get_gk_hold_pos(keeper: Node3D, fallback_pos: Vector3) -> Vector3:
	if keeper != null and is_instance_valid(keeper) and keeper.has_method("get_ball_hold_world_position"):
		var p: Variant = keeper.call("get_ball_hold_world_position")
		if p is Vector3:
			return p as Vector3
	if keeper != null and is_instance_valid(keeper):
		return keeper.global_position + keeper.global_transform.basis.x * 0.42 + Vector3(0.0, 1.15, 0.0)
	return fallback_pos

func get_ball_radius() -> float:
	return ball_radius

func is_lob_bounce_armed() -> bool:
	return _lob_soft_bounce_armed

func get_kick_grace_timer() -> float:
	return _kick_grace_timer

func is_grounded() -> bool:
	return _grounded

func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if _reset_pending:
		_reset_pending = false
		_touch_cooldown_timer = 0.0
		_kick_grace_timer = 0.0
		_pending_kick = false
		_pending_kick_vel = Vector3.ZERO
		_pending_kick_ang_vel = Vector3.ZERO
		_pending_kick_is_lob = false
		_pending_kick_type = &""
		_pending_kick_actor = null
		_pending_tackle = false
		_pending_tackle_actor = null
		_pending_tackle_victim = null
		_pending_cutback = false
		_pending_cutback_actor = null
		_pending_skill = false
		_pending_skill_actor = null
		_actor_lockout_timers.clear()
		_actor_touch_cooldowns.clear()
		_last_touch_actor = null
		_last_touch_age = 999.0
		_pending_serve = false
		_clear_gk_state()
		_lob_soft_bounce_armed = false
		_lob_has_left_ground = false
		_prev_vel_y = 0.0
		_prev_ball_pos = spawn_position
		_has_prev_ball_pos = false
		_oob_reported = false
		_net_hit_cooldown = 0.0
		_post_hit_cooldown = 0.0
		state.transform = Transform3D(Basis.IDENTITY, spawn_position)
		state.linear_velocity = Vector3.ZERO
		state.angular_velocity = Vector3.ZERO
		_grounded = true
		reset_physics_interpolation()
		return

	if _pending_serve:
		_pending_serve = false
		_clear_gk_state()
		_touch_cooldown_timer = 0.0
		_kick_grace_timer = 0.0
		var keep_queued_kick: bool = _pending_kick
		_pending_tackle = false
		_pending_tackle_actor = null
		_pending_tackle_victim = null
		_pending_cutback = false
		_pending_cutback_actor = null
		_pending_skill = false
		_pending_skill_actor = null
		_actor_lockout_timers.clear()
		_actor_touch_cooldowns.clear()
		if keep_queued_kick and is_instance_valid(_pending_kick_actor):
			_last_touch_actor = _pending_kick_actor
			_last_touch_age = 0.0
		else:
			_last_touch_actor = null
			_last_touch_age = 999.0
		_lob_soft_bounce_armed = _pending_serve_is_lob
		_lob_has_left_ground = false
		_prev_vel_y = _pending_serve_vel.y
		_prev_ball_pos = _pending_serve_pos
		_has_prev_ball_pos = false
		_oob_reported = false
		state.transform = Transform3D(Basis.IDENTITY, _pending_serve_pos)
		state.linear_velocity = _pending_serve_vel
		state.angular_velocity = _pending_serve_ang_vel
		_grounded = _pending_serve_pos.y <= ball_radius + grounded_height_tolerance and absf(_pending_serve_vel.y) <= grounded_max_vy
		reset_physics_interpolation()
		if not keep_queued_kick:
			return

	if _pending_gk_release:
		var release_keeper: Node3D = _pending_gk_release_keeper if is_instance_valid(_pending_gk_release_keeper) else (_gk_holder if is_instance_valid(_gk_holder) else null)
		var release_pos: Vector3 = _pending_gk_release_pos
		var release_vel: Vector3 = _pending_gk_release_vel
		var release_ang_vel: Vector3 = _pending_gk_release_ang_vel
		var release_is_lob: bool = _pending_gk_release_is_lob
		var release_type: StringName = _pending_gk_release_type
		_pending_gk_release = false
		_pending_gk_release_keeper = null
		_pending_gk_catch = false
		_pending_gk_catch_keeper = null
		_gk_holder = null
		gravity_scale = 1.0
		_pending_kick = false
		_pending_tackle = false
		_pending_skill = false
		_pending_skill_actor = null
		_lob_soft_bounce_armed = release_is_lob
		_lob_has_left_ground = false
		_touch_cooldown_timer = 0.18
		_kick_grace_timer = 0.18
		if release_keeper != null:
			set_actor_touch_lockout(release_keeper, 0.25)
		_last_touch_actor = release_keeper
		_last_touch_age = 0.0
		state.transform = Transform3D(Basis.IDENTITY, release_pos)
		state.linear_velocity = release_vel
		state.angular_velocity = release_ang_vel
		_prev_vel_y = release_vel.y
		_prev_ball_pos = release_pos
		_has_prev_ball_pos = false
		_grounded = release_pos.y <= ball_radius + grounded_height_tolerance and absf(release_vel.y) <= grounded_max_vy
		reset_physics_interpolation()
		var launch_dir_flat := Vector3(release_vel.x, 0.0, release_vel.z)
		if launch_dir_flat.length_squared() > 0.0001:
			launch_dir_flat = launch_dir_flat.normalized()
		elif release_vel.length_squared() > 0.0001:
			launch_dir_flat = release_vel.normalized()
		else:
			launch_dir_flat = Vector3.RIGHT
		gk_ball_distributed.emit(release_keeper, release_pos, launch_dir_flat, release_type)
		return

	if _pending_gk_catch:
		_pending_gk_catch = false
		var catch_keeper: Node3D = _pending_gk_catch_keeper
		_pending_gk_catch_keeper = null
		if is_instance_valid(catch_keeper):
			_gk_holder = catch_keeper
			_pending_kick = false
			_pending_tackle = false
			_pending_skill = false
			_pending_skill_actor = null
			_lob_soft_bounce_armed = false
			_lob_has_left_ground = false
			_actor_touch_cooldowns.clear()
			gravity_scale = 0.0
			var catch_hold_pos: Vector3 = _get_gk_hold_pos(_gk_holder, state.transform.origin)
			_last_touch_actor = _gk_holder
			_last_touch_age = 0.0
			state.transform = Transform3D(state.transform.basis, catch_hold_pos)
			state.linear_velocity = Vector3.ZERO
			state.angular_velocity = Vector3.ZERO
			_prev_vel_y = 0.0
			_prev_ball_pos = catch_hold_pos
			_has_prev_ball_pos = true
			_grounded = false
			reset_physics_interpolation()
			gk_ball_caught.emit(_gk_holder, catch_hold_pos)
			return

	if is_instance_valid(_gk_holder):
		var hold_dt: float = state.step
		_last_touch_age += hold_dt
		_tick_timer_dict(_actor_lockout_timers, hold_dt)
		_tick_timer_dict(_actor_touch_cooldowns, hold_dt)
		var hold_pos: Vector3 = _get_gk_hold_pos(_gk_holder, state.transform.origin)
		state.transform = Transform3D(state.transform.basis, hold_pos)
		state.linear_velocity = Vector3.ZERO
		state.angular_velocity = Vector3.ZERO
		gravity_scale = 0.0
		_prev_vel_y = 0.0
		_prev_ball_pos = hold_pos
		_has_prev_ball_pos = true
		_grounded = false
		return
	elif _gk_holder != null:
		_clear_gk_state()

	var pos: Vector3 = state.transform.origin
	var vel: Vector3 = state.linear_velocity
	var ang_vel: Vector3 = state.angular_velocity
	var dt: float = state.step
	_net_hit_cooldown = maxf(0.0, _net_hit_cooldown - dt)
	_post_hit_cooldown = maxf(0.0, _post_hit_cooldown - dt)

	# Keep ball contained within playable pitch while leaving goal mouth open (or reporting OOB).
	var min_x: float = -pitch_half_x + ball_radius
	var max_x: float = pitch_half_x - ball_radius
	var max_z: float = pitch_half_z - ball_radius
	var in_goal_mouth: bool = absf(pos.z) < goal_mouth_half_z and pos.y < goal_mouth_height
	var prev_in_goal_mouth: bool = _has_prev_ball_pos and absf(_prev_ball_pos.z) < goal_mouth_half_z and _prev_ball_pos.y < goal_mouth_height

	# Detect solid goalpost / crossbar contact for audio feedback.
	if _post_hit_cooldown <= 0.0 and state.get_contact_count() > 0:
		for ci: int in range(state.get_contact_count()):
			var collider: Object = state.get_contact_collider_object(ci)
			if collider is Node and str((collider as Node).name) == "GoalFrame":
				var hit_spd: float = vel.length()
				if hit_spd >= 2.0:
					_post_hit_cooldown = 0.25
					ball_post_hit.emit(hit_spd)
					break

	if pos.x < min_x:
		var entering_west_goal: bool = in_goal_mouth and ((not _has_prev_ball_pos) or _prev_ball_pos.x >= -pitch_half_x)
		var already_in_west_goal: bool = prev_in_goal_mouth and _prev_ball_pos.x < -pitch_half_x
		if west_goal_enabled and (not _oob_reported) and (entering_west_goal or already_in_west_goal):
			var min_goal_x: float = -goal_back_x + ball_radius
			var max_goal_z_w: float = goal_mouth_half_z - ball_radius
			var max_goal_y_w: float = goal_mouth_height - ball_radius

			if pos.y < ball_radius:
				pos.y = ball_radius
				if vel.y < 0.0:
					vel.y = -vel.y * restitution if absf(vel.y) >= 0.15 else 0.0

			if pos.x < min_goal_x:
				var imp_w: float = absf(vel.x)
				pos.x = min_goal_x
				if vel.x < 0.0:
					vel.x = -vel.x * net_restitution
					vel.y *= net_damping
					vel.z *= net_damping
					if _net_hit_cooldown <= 0.0 and imp_w >= 1.2:
						_net_hit_cooldown = 0.30
						ball_net_hit.emit(imp_w)

			if pos.x < -pitch_half_x:
				if pos.z < -max_goal_z_w:
					var imp_wn: float = absf(vel.z)
					pos.z = -max_goal_z_w
					if vel.z < 0.0:
						vel.z = -vel.z * net_restitution
						vel.x *= net_damping
						if _net_hit_cooldown <= 0.0 and imp_wn >= 1.2:
							_net_hit_cooldown = 0.30
							ball_net_hit.emit(imp_wn)
				elif pos.z > max_goal_z_w:
					var imp_ws: float = absf(vel.z)
					pos.z = max_goal_z_w
					if vel.z > 0.0:
						vel.z = -vel.z * net_restitution
						vel.x *= net_damping
						if _net_hit_cooldown <= 0.0 and imp_ws >= 1.2:
							_net_hit_cooldown = 0.30
							ball_net_hit.emit(imp_ws)
				if pos.y > max_goal_y_w:
					var imp_wt: float = absf(vel.y)
					pos.y = max_goal_y_w
					if vel.y > 0.0:
						vel.y = -vel.y * net_restitution
						vel.x *= net_damping
						if _net_hit_cooldown <= 0.0 and imp_wt >= 1.2:
							_net_hit_cooldown = 0.30
							ball_net_hit.emit(imp_wt)
		elif out_of_bounds_enabled:
			if not _oob_reported and pos.x < -pitch_half_x - ball_radius:
				_oob_reported = true
				ball_out_of_bounds.emit(&"endline_west", pos, get_last_touch_actor())
			var outer_min_x: float = -(pitch_half_x + apron_margin_x - ball_radius)
			if pos.x < -pitch_half_x - ball_radius:
				vel.x *= 0.90
				vel.z *= 0.92
			if pos.x < outer_min_x:
				pos.x = outer_min_x
				if vel.x < 0.0:
					vel.x = -vel.x * 0.25
		else:
			pos.x = min_x
			if vel.x < 0.0:
				vel.x = -vel.x * restitution

	if (absf(pos.x) <= pitch_half_x) if west_goal_enabled else (pos.x <= pitch_half_x):
		if out_of_bounds_enabled:
			if pos.z < -pitch_half_z - ball_radius:
				if not _oob_reported:
					_oob_reported = true
					ball_out_of_bounds.emit(&"touchline_north", pos, get_last_touch_actor())
				vel.x *= 0.92
				vel.z *= 0.88
				var outer_min_z: float = -(pitch_half_z + apron_margin_z - ball_radius)
				if pos.z < outer_min_z:
					pos.z = outer_min_z
					if vel.z < 0.0:
						vel.z = -vel.z * 0.2
			elif pos.z > pitch_half_z + ball_radius:
				if not _oob_reported:
					_oob_reported = true
					ball_out_of_bounds.emit(&"touchline_south", pos, get_last_touch_actor())
				vel.x *= 0.92
				vel.z *= 0.88
				var outer_max_z: float = pitch_half_z + apron_margin_z - ball_radius
				if pos.z > outer_max_z:
					pos.z = outer_max_z
					if vel.z > 0.0:
						vel.z = -vel.z * 0.2
		else:
			if pos.z < -max_z:
				pos.z = -max_z
				if vel.z < 0.0:
					vel.z = -vel.z * restitution
			elif pos.z > max_z:
				pos.z = max_z
				if vel.z > 0.0:
					vel.z = -vel.z * restitution

	if pos.x > max_x:
		var entering_east_goal: bool = in_goal_mouth and ((not _has_prev_ball_pos) or _prev_ball_pos.x <= pitch_half_x)
		var already_in_east_goal: bool = prev_in_goal_mouth and _prev_ball_pos.x > pitch_half_x
		if (not _oob_reported) and (entering_east_goal or already_in_east_goal):
			var max_goal_x: float = goal_back_x - ball_radius
			var max_goal_z: float = goal_mouth_half_z - ball_radius
			var max_goal_y: float = goal_mouth_height - ball_radius

			# Floor guard inside goal interior where PitchFloor ends at x = pitch_half_x.
			if pos.y < ball_radius:
				pos.y = ball_radius
				if vel.y < 0.0:
					vel.y = -vel.y * restitution if absf(vel.y) >= 0.15 else 0.0

			if pos.x > max_goal_x:
				var imp_e: float = absf(vel.x)
				pos.x = max_goal_x
				if vel.x > 0.0:
					vel.x = -vel.x * net_restitution
					vel.y *= net_damping
					vel.z *= net_damping
					if _net_hit_cooldown <= 0.0 and imp_e >= 1.2:
						_net_hit_cooldown = 0.30
						ball_net_hit.emit(imp_e)

			if pos.x > pitch_half_x:
				if pos.z < -max_goal_z:
					var imp_en: float = absf(vel.z)
					pos.z = -max_goal_z
					if vel.z < 0.0:
						vel.z = -vel.z * net_restitution
						vel.x *= net_damping
						if _net_hit_cooldown <= 0.0 and imp_en >= 1.2:
							_net_hit_cooldown = 0.30
							ball_net_hit.emit(imp_en)
				elif pos.z > max_goal_z:
					var imp_es: float = absf(vel.z)
					pos.z = max_goal_z
					if vel.z > 0.0:
						vel.z = -vel.z * net_restitution
						vel.x *= net_damping
						if _net_hit_cooldown <= 0.0 and imp_es >= 1.2:
							_net_hit_cooldown = 0.30
							ball_net_hit.emit(imp_es)
				if pos.y > max_goal_y:
					var imp_et: float = absf(vel.y)
					pos.y = max_goal_y
					if vel.y > 0.0:
						vel.y = -vel.y * net_restitution
						vel.x *= net_damping
						if _net_hit_cooldown <= 0.0 and imp_et >= 1.2:
							_net_hit_cooldown = 0.30
							ball_net_hit.emit(imp_et)
		elif out_of_bounds_enabled:
			if not _oob_reported and pos.x > pitch_half_x + ball_radius:
				_oob_reported = true
				ball_out_of_bounds.emit(&"endline_east", pos, get_last_touch_actor())
			var outer_max_x: float = pitch_half_x + apron_margin_x - ball_radius
			if pos.x > pitch_half_x + ball_radius:
				vel.x *= 0.90
				vel.z *= 0.92
			if pos.x > outer_max_x:
				pos.x = outer_max_x
				if vel.x > 0.0:
					vel.x = -vel.x * 0.25
		else:
			pos.x = max_x
			if vel.x > 0.0:
				vel.x = -vel.x * restitution

	# Soften only the first ground contact bounce after a lob kick.
	if _lob_soft_bounce_armed:
		if pos.y > ball_radius + 0.25:
			_lob_has_left_ground = true
		elif _lob_has_left_ground and pos.y <= ball_radius + 0.18 and _prev_vel_y < -0.5 and vel.y >= 0.0:
			if vel.y > 0.1:
				vel.y *= lob_landing_bounce_scale
			vel.x *= lob_backspin_horiz_check
			vel.z *= lob_backspin_horiz_check
			_lob_soft_bounce_armed = false
			_lob_has_left_ground = false

	# Apply rolling resistance only when grounded; quadratic aerodynamic drag in flight.
	_grounded = pos.y <= ball_radius + grounded_height_tolerance and absf(vel.y) <= grounded_max_vy
	if _grounded:
		var horiz := Vector2(vel.x, vel.z)
		var speed: float = horiz.length()
		if speed < rest_speed_threshold:
			vel.x = 0.0
			vel.z = 0.0
			ang_vel.x = 0.0
			ang_vel.z = 0.0
			ang_vel.y = move_toward(ang_vel.y, 0.0, ground_side_spin_decel * dt)
		else:
			var decel: float = ground_rolling_decel + ground_drag_coeff * speed
			var new_speed: float = maxf(0.0, speed - decel * dt)
			if new_speed < rest_speed_threshold:
				vel.x = 0.0
				vel.z = 0.0
				ang_vel.x = 0.0
				ang_vel.z = 0.0
			else:
				var scale: float = new_speed / speed
				vel.x *= scale
				vel.z *= scale
				ang_vel.x = vel.z / ball_radius
				ang_vel.z = -vel.x / ball_radius
			ang_vel.y = move_toward(ang_vel.y, 0.0, ground_side_spin_decel * dt)
	else:
		var air_speed: float = vel.length()
		if air_speed > 0.0001:
			if air_drag_coeff > 0.0:
				var drag_decel: float = air_drag_coeff * air_speed * air_speed
				var new_air_speed: float = maxf(0.0, air_speed - drag_decel * dt)
				vel *= new_air_speed / air_speed
			if magnus_coeff > 0.0 and ang_vel.length_squared() > 0.0001:
				var magnus_accel: Vector3 = magnus_coeff * ang_vel.cross(vel)
				vel += magnus_accel * dt
		if air_spin_decay > 0.0 and ang_vel.length_squared() > 0.0001:
			ang_vel *= exp(-air_spin_decay * dt)

	_touch_cooldown_timer = maxf(0.0, _touch_cooldown_timer - dt)
	_kick_grace_timer = maxf(0.0, _kick_grace_timer - dt)
	_carrier_shield_timer = maxf(0.0, _carrier_shield_timer - dt)
	_last_touch_age += dt
	_tick_timer_dict(_actor_lockout_timers, dt)
	_tick_timer_dict(_actor_touch_cooldowns, dt)

	if _pending_kick:
		_pending_kick = false
		_carrier_shield_timer = 0.0
		vel = _pending_kick_vel
		ang_vel = _pending_kick_ang_vel
		_lob_soft_bounce_armed = _pending_kick_is_lob
		_lob_has_left_ground = false
		_touch_cooldown_timer = _pending_kick_cooldown
		_kick_grace_timer = _pending_kick_cooldown
		_grounded = pos.y <= ball_radius + grounded_height_tolerance and absf(vel.y) <= grounded_max_vy
		var kick_dir_flat := Vector3(vel.x, 0.0, vel.z)
		if kick_dir_flat.length_squared() > 0.0001:
			kick_dir_flat = kick_dir_flat.normalized()
		else:
			kick_dir_flat = Vector3.RIGHT
		var kick_contact_pos: Vector3 = pos - kick_dir_flat * ball_radius
		var executed_kick_type: StringName = _pending_kick_type
		_pending_kick_type = &""
		var effective_kicker: Node3D = _pending_kick_actor if is_instance_valid(_pending_kick_actor) else player
		_pending_kick_actor = null
		_last_touch_actor = effective_kicker
		_last_touch_age = 0.0
		_last_touch_was_kick = true
		if is_instance_valid(effective_kicker):
			set_actor_touch_lockout(effective_kicker, 0.24)
		actor_kick_executed.emit(effective_kicker, kick_contact_pos, kick_dir_flat, executed_kick_type, ang_vel)
		if effective_kicker == player or player == null:
			kick_executed.emit(kick_contact_pos, kick_dir_flat, executed_kick_type, ang_vel)

	if _pending_tackle:
		_pending_tackle = false
		_carrier_shield_timer = 0.0
		vel = _pending_tackle_vel
		ang_vel = _pending_tackle_ang_vel
		_lob_soft_bounce_armed = false
		_lob_has_left_ground = false
		_touch_cooldown_timer = _pending_tackle_grace
		_kick_grace_timer = _pending_tackle_grace
		_grounded = pos.y <= ball_radius + grounded_height_tolerance and absf(vel.y) <= grounded_max_vy
		if is_instance_valid(_pending_tackle_victim) and _pending_tackle_victim_lockout > 0.0:
			set_actor_touch_lockout(_pending_tackle_victim, _pending_tackle_victim_lockout)
		var effective_tackler: Node3D = _pending_tackle_actor if is_instance_valid(_pending_tackle_actor) else player
		_last_touch_actor = effective_tackler
		_last_touch_age = 0.0
		_last_touch_was_kick = true
		var tackle_dir_flat := Vector3(vel.x, 0.0, vel.z)
		if tackle_dir_flat.length_squared() > 0.0001:
			tackle_dir_flat = tackle_dir_flat.normalized()
		else:
			tackle_dir_flat = Vector3.RIGHT
		if _pending_tackle_emit_kick_signal:
			var tackle_contact_pos: Vector3 = pos - tackle_dir_flat * ball_radius
			actor_kick_executed.emit(effective_tackler, tackle_contact_pos, tackle_dir_flat, &"tackle", ang_vel)
			if effective_tackler == player or player == null:
				kick_executed.emit(tackle_contact_pos, tackle_dir_flat, &"tackle", ang_vel)
		_pending_tackle_emit_kick_signal = true
		_pending_tackle_actor = null
		_pending_tackle_victim = null

	if _pending_gk_parry:
		_pending_gk_parry = false
		var parry_keeper: Node3D = _pending_gk_parry_keeper if is_instance_valid(_pending_gk_parry_keeper) else null
		_pending_gk_parry_keeper = null
		vel = _pending_gk_parry_vel
		ang_vel = _pending_gk_parry_ang_vel
		_lob_soft_bounce_armed = false
		_lob_has_left_ground = false
		_touch_cooldown_timer = 0.16
		_kick_grace_timer = 0.16
		gravity_scale = 1.0
		_grounded = pos.y <= ball_radius + grounded_height_tolerance and absf(vel.y) <= grounded_max_vy
		if parry_keeper != null:
			set_actor_touch_lockout(parry_keeper, 0.22)
		_last_touch_actor = parry_keeper
		_last_touch_age = 0.0
		_last_touch_was_kick = true
		var deflect_dir := Vector3(vel.x, 0.0, vel.z)
		if deflect_dir.length_squared() > 0.0001:
			deflect_dir = deflect_dir.normalized()
		elif vel.length_squared() > 0.0001:
			deflect_dir = vel.normalized()
		else:
			deflect_dir = Vector3.RIGHT
		gk_ball_parried.emit(parry_keeper, pos, deflect_dir)

	var actors: Array[CharacterBody3D] = _collect_actors()

	if _pending_cutback:
		_pending_cutback = false
		var cb_actor: Node3D = _pending_cutback_actor
		var cb_dir: Vector3 = _pending_cutback_dir
		var cb_speed: float = _pending_cutback_speed
		_pending_cutback_actor = null
		if (
			is_instance_valid(cb_actor)
			and cb_actor == _last_touch_actor
			and _last_touch_age <= 0.85
			and not is_actor_touch_locked(cb_actor)
			and _kick_grace_timer <= 0.0
		):
			var cb_rel_y: float = pos.y - cb_actor.global_position.y
			var cb_flat := Vector3(pos.x - cb_actor.global_position.x, 0.0, pos.z - cb_actor.global_position.z)
			var cb_dist: float = cb_flat.length()
			var cb_ball_horiz := Vector3(vel.x, 0.0, vel.z)
			var cb_ball_speed: float = cb_ball_horiz.length()
			if (
				cb_rel_y >= 0.0
				and cb_rel_y <= touch_max_height
				and cb_dist <= 1.65
				and cb_ball_speed >= 0.5
				and (cb_ball_horiz / cb_ball_speed).dot(cb_dir) <= -0.25
			):
				var pocket_pt := Vector3(cb_actor.global_position.x, 0.0, cb_actor.global_position.z) + cb_dir * 0.60
				var to_pocket := pocket_pt - Vector3(pos.x, 0.0, pos.z)
				var push_dir: Vector3 = to_pocket.normalized() if to_pocket.length_squared() > 0.0001 else cb_dir
				vel.x = push_dir.x * cb_speed
				vel.z = push_dir.z * cb_speed
				_set_actor_touch_cooldown(cb_actor, 0.14)
				_last_touch_actor = cb_actor
				_last_touch_age = 0.0
				_last_touch_was_kick = false
				var cb_contact: Vector3 = pos - (cb_flat / cb_dist) * ball_radius if cb_dist > 0.0001 else pos
				actor_dribble_touched.emit(cb_actor, cb_contact, push_dir, 0.14)
				if cb_actor == player:
					dribble_touched.emit(cb_contact, push_dir, 0.14)

	if _pending_skill:
		_pending_skill = false
		var sk_actor: Node3D = _pending_skill_actor
		var sk_dir: Vector3 = _pending_skill_dir
		var sk_speed: float = _pending_skill_speed
		_pending_skill_actor = null
		if is_instance_valid(sk_actor) and not is_actor_touch_locked(sk_actor) and not is_held_by_gk():
			var sk_flat := Vector3(pos.x - sk_actor.global_position.x, 0.0, pos.z - sk_actor.global_position.z)
			var sk_dist: float = sk_flat.length()
			if sk_dist <= 1.35 and pos.y <= 0.65:
				vel.x = sk_dir.x * sk_speed
				vel.z = sk_dir.z * sk_speed
				var safe_r: float = maxf(0.05, ball_radius)
				ang_vel.x = vel.z / safe_r
				ang_vel.z = -vel.x / safe_r
				_set_actor_touch_cooldown(sk_actor, 0.14)
				_last_touch_actor = sk_actor
				_last_touch_age = 0.0
				_last_touch_was_kick = false
				var sk_contact: Vector3 = pos - (sk_flat / sk_dist) * ball_radius if sk_dist > 0.0001 else pos
				actor_dribble_touched.emit(sk_actor, sk_contact, sk_dir, 0.14)
				if sk_actor == player:
					dribble_touched.emit(sk_contact, sk_dir, 0.14)

	if _touch_cooldown_timer <= 0.0 and not actors.is_empty():
		var sorted_actors: Array[CharacterBody3D] = actors.duplicate()
		sorted_actors.sort_custom(func(a: CharacterBody3D, b: CharacterBody3D) -> bool:
			var adx: float = pos.x - a.global_position.x
			var adz: float = pos.z - a.global_position.z
			var bdx: float = pos.x - b.global_position.x
			var bdz: float = pos.z - b.global_position.z
			return adx * adx + adz * adz < bdx * bdx + bdz * bdz
		)
		for actor_body: CharacterBody3D in sorted_actors:
			if is_actor_touch_locked(actor_body) or is_actor_touch_on_cooldown(actor_body):
				continue
			# Teammate no-steal & pass-in-flight protection (opt-in via _match_context in 11v11).
			if is_instance_valid(_match_context) and _match_context.has_method("get_team_side"):
				var actor_side: int = int(_match_context.call("get_team_side", actor_body))
				if actor_side != 0:
					var pass_recv: Variant = _match_context.get("pass_receiver")
					var pass_fl_t: float = float(_match_context.get("pass_flight_timer"))
					var pass_t_side: int = int(_match_context.get("pass_team"))
					if pass_fl_t > 0.0 and is_instance_valid(pass_recv) and pass_recv is CharacterBody3D and actor_side == pass_t_side and actor_body != pass_recv:
						var recv_node := pass_recv as CharacterBody3D
						var rdx: float = pos.x - recv_node.global_position.x
						var rdz: float = pos.z - recv_node.global_position.z
						if rdx * rdx + rdz * rdz <= 6.5 * 6.5:
							continue
					if is_instance_valid(_last_touch_actor) and _last_touch_actor != actor_body and _last_touch_age <= 0.75:
						var last_side: int = int(_match_context.call("get_team_side", _last_touch_actor))
						if last_side == actor_side:
							var ldx: float = pos.x - _last_touch_actor.global_position.x
							var ldz: float = pos.z - _last_touch_actor.global_position.z
							if ldx * ldx + ldz * ldz <= 1.65 * 1.65:
								continue
					# Active carrier protection: opponents cannot passively strip a controlled ball without tackling.
					if is_instance_valid(_last_touch_actor) and _last_touch_actor != actor_body and not is_actor_touch_locked(_last_touch_actor):
						var opp_last_side: int = int(_match_context.call("get_team_side", _last_touch_actor))
						if opp_last_side != 0 and opp_last_side != actor_side:
							var odx_p: float = pos.x - _last_touch_actor.global_position.x
							var odz_p: float = pos.z - _last_touch_actor.global_position.z
							var o_dist_p: float = sqrt(odx_p * odx_p + odz_p * odz_p)
							var carrier_has_control: bool = (
								(_last_touch_age <= carrier_protect_age and o_dist_p <= carrier_protect_dist)
								or (_carrier_shield_timer > 0.0 and o_dist_p <= carrier_protect_dist + 0.25)
							)
							var pass_in_fl: bool = pass_fl_t > 0.0
							var ball_is_pass_or_shot: bool = _last_touch_was_kick or pass_in_fl
							if carrier_has_control and not ball_is_pass_or_shot:
								continue
			var player_pos: Vector3 = actor_body.global_position
			var rel_y: float = pos.y - player_pos.y
			if rel_y < 0.0 or rel_y > receive_max_height:
				continue
			var player_horiz_vel := Vector3(actor_body.velocity.x, 0.0, actor_body.velocity.z)
			var player_speed: float = player_horiz_vel.length()
			var to_ball_horiz := Vector3(pos.x - player_pos.x, 0.0, pos.z - player_pos.z)
			var horiz_dist: float = to_ball_horiz.length()
			var ball_horiz := Vector3(vel.x, 0.0, vel.z)
			var ball_speed: float = ball_horiz.length()
			var is_active_carrier: bool = (_last_touch_actor == actor_body and _last_touch_age <= 0.85 and not is_actor_touch_locked(actor_body))
			var actor_fwd: Vector3 = actor_body.global_transform.basis.x
			actor_fwd.y = 0.0
			actor_fwd = actor_fwd.normalized() if actor_fwd.length_squared() > 0.0001 else Vector3.RIGHT

			var received_ball: bool = false
			if horiz_dist > 0.0001 and horiz_dist <= receive_reach and ball_speed >= receive_min_ball_speed:
				var ball_dir: Vector3 = ball_horiz / ball_speed
				var to_player_dir: Vector3 = -to_ball_horiz / horiz_dist
				var approach_dot: float = ball_dir.dot(to_player_dir)
				var move_dir_recv: Vector3 = player_horiz_vel / player_speed if player_speed >= touch_min_player_speed else Vector3.ZERO
				var is_own_carry_chase: bool = (
					is_active_carrier
					and ball_speed < player_speed + 4.5
				)
				if approach_dot > receive_approach_dot_min and not is_own_carry_chase:
					var is_close: bool = _actor_is_close_control(actor_body)
					var is_sprint: bool = not is_close and _actor_is_sprint(actor_body)
					var move_dir: Vector3 = move_dir_recv
					var player_fwd: Vector3 = actor_fwd

					var out_dir: Vector3 = player_fwd
					var out_speed: float = 0.0
					if is_close or move_dir.length_squared() < 0.0001:
						var head_on: float = clampf(approach_dot, 0.0, 1.0)
						var cushion_ratio: float = lerpf(receive_close_ratio_angled, receive_close_ratio_headon, head_on)
						out_speed = clampf(ball_speed * cushion_ratio, 0.4, receive_close_max_speed)
						if move_dir.length_squared() < 0.0001:
							out_dir = player_fwd if ball_dir.dot(player_fwd) < 0.0 else ball_dir
						else:
							var blended_close: Vector3 = ball_dir.lerp(move_dir, 0.75)
							out_dir = blended_close.normalized() if blended_close.length_squared() > 0.0001 else move_dir
					elif is_sprint:
						out_speed = minf(maxf(ball_speed * receive_sprint_speed_ratio, player_speed + receive_sprint_min_bonus), receive_sprint_max_speed)
						out_dir = move_dir
					else:
						var travel_dot: float = ball_dir.dot(move_dir)
						var dir_align: float = clampf((travel_dot + 1.0) * 0.5, 0.0, 1.0)
						var jog_ratio: float = lerpf(receive_jog_ratio_headon, receive_jog_ratio_aligned, dir_align)
						out_speed = clampf(ball_speed * jog_ratio, 1.5, receive_jog_max_speed)
						if travel_dot < -0.5:
							out_dir = move_dir
						else:
							var blended_jog: Vector3 = ball_dir.lerp(move_dir, receive_jog_redirect_weight)
							out_dir = blended_jog.normalized() if blended_jog.length_squared() > 0.0001 else move_dir

					vel.x = out_dir.x * out_speed
					vel.z = out_dir.z * out_speed
					_set_actor_touch_cooldown(actor_body, receive_cooldown)
					received_ball = true
					_last_touch_actor = actor_body
					_last_touch_age = 0.0
					_last_touch_was_kick = false
					_carrier_shield_timer = first_touch_shield_duration
					var recv_contact_pos: Vector3 = pos - (to_ball_horiz / horiz_dist) * ball_radius
					actor_ball_received.emit(actor_body, recv_contact_pos, out_dir, out_speed)
					if actor_body == player:
						if player.has_method("notify_first_touch"):
							player.call("notify_first_touch")
						ball_received.emit(recv_contact_pos, out_dir, out_speed)
					break

			if not received_ball and rel_y <= touch_max_height and player_speed < touch_min_player_speed and horiz_dist <= stop_trap_reach and ball_speed >= stop_trap_min_ball_speed and ball_speed <= stop_trap_max_ball_speed:
				var trap_approach_ok: bool = true if horiz_dist <= 0.0001 else ball_horiz.dot(-to_ball_horiz) > -0.2
				var other_active_dribble: bool = false
				if is_instance_valid(_last_touch_actor) and _last_touch_actor != actor_body and _last_touch_age <= 0.85:
					var odx: float = pos.x - _last_touch_actor.global_position.x
					var odz: float = pos.z - _last_touch_actor.global_position.z
					other_active_dribble = (odx * odx + odz * odz) <= 1.25 * 1.25
				if is_active_carrier or (trap_approach_ok and not other_active_dribble):
					vel.x *= 0.22
					vel.z *= 0.22
					if horiz_dist < 0.45:
						var trap_target := Vector3(player_pos.x, pos.y, player_pos.z) + actor_fwd * 0.56
						trap_target.x = clampf(trap_target.x, min_x, max_x)
						trap_target.z = clampf(trap_target.z, -max_z, max_z)
						pos.x = lerpf(pos.x, trap_target.x, 0.55)
						pos.z = lerpf(pos.z, trap_target.z, 0.55)
					_set_actor_touch_cooldown(actor_body, 0.22)
					_last_touch_actor = actor_body
					_last_touch_age = 0.0
					_last_touch_was_kick = false
					_carrier_shield_timer = first_touch_shield_duration
					var trap_contact_pos: Vector3 = pos - (to_ball_horiz / horiz_dist) * ball_radius if horiz_dist > 0.0001 else pos
					var trapped_horiz := Vector3(vel.x, 0.0, vel.z)
					var trap_speed: float = trapped_horiz.length()
					var trap_dir: Vector3 = trapped_horiz / trap_speed if trap_speed > 0.0001 else actor_fwd
					actor_ball_received.emit(actor_body, trap_contact_pos, trap_dir, trap_speed)
					if actor_body == player:
						ball_received.emit(trap_contact_pos, trap_dir, trap_speed)
					break

			if not received_ball and rel_y <= touch_max_height and player_speed >= touch_min_player_speed:
				if actor_body.has_method("is_preparing_kick") and bool(actor_body.call("is_preparing_kick")) and horiz_dist <= 1.05:
					continue
				var move_dir: Vector3 = player_horiz_vel / player_speed
				var ball_dir_dot: float = (to_ball_horiz / horiz_dist).dot(move_dir) if horiz_dist > 0.0001 else 1.0
				var can_normal_touch: bool = horiz_dist <= touch_reach and ball_dir_dot > -0.15
				var can_turn_touch: bool = is_active_carrier and horiz_dist <= carrier_turn_reach and ball_dir_dot <= 0.35
				if can_normal_touch or can_turn_touch:
					var touch_interval: float = close_touch_interval
					var push_bonus: float = close_touch_push_bonus
					var pocket_dist: float = carrier_pocket_close_dist
					if player_speed <= jog_touch_ref_speed:
						var low_t: float = clampf(
							(player_speed - close_touch_ref_speed) / maxf(0.001, jog_touch_ref_speed - close_touch_ref_speed),
							0.0,
							1.0
						)
						touch_interval = lerpf(close_touch_interval, jog_touch_interval, low_t)
						push_bonus = lerpf(close_touch_push_bonus, jog_touch_push_bonus, low_t)
						pocket_dist = lerpf(carrier_pocket_close_dist, carrier_pocket_jog_dist, low_t)
					else:
						var high_t: float = clampf(
							(player_speed - jog_touch_ref_speed) / maxf(0.001, sprint_touch_ref_speed - jog_touch_ref_speed),
							0.0,
							1.0
						)
						touch_interval = lerpf(jog_touch_interval, sprint_touch_interval, high_t)
						push_bonus = lerpf(jog_touch_push_bonus, sprint_touch_push_bonus, high_t)
						pocket_dist = lerpf(carrier_pocket_jog_dist, carrier_pocket_sprint_dist, high_t)

					var pocket_pos := Vector3(player_pos.x, 0.0, player_pos.z) + move_dir * pocket_dist
					if _actor_is_close_control(actor_body) and actor_body.has_method("get_shield_offset_dir"):
						var shield_var: Variant = actor_body.call("get_shield_offset_dir")
						if shield_var is Vector3 and (shield_var as Vector3).length_squared() > 0.01:
							pocket_pos += (shield_var as Vector3).normalized() * 0.22
					var to_pocket := pocket_pos - Vector3(pos.x, 0.0, pos.z)
					var is_sprint_knock: bool = (not _actor_is_close_control(actor_body)) and _actor_is_sprint(actor_body) and player_speed > jog_touch_ref_speed
					var fwd_err: float = to_pocket.dot(move_dir)
					var effective_push_bonus: float = push_bonus
					if fwd_err < 0.0 and not is_sprint_knock:
						effective_push_bonus = push_bonus * clampf(1.0 + fwd_err / 0.32, 0.15, 1.0)
					var target_speed: float = player_speed + effective_push_bonus
					var push_dir: Vector3 = move_dir
					var lat_vec: Vector3 = to_pocket - move_dir * fwd_err
					var safe_guide_vec: Vector3 = move_dir * maxf(0.0, fwd_err) + lat_vec
					var safe_guide_len: float = safe_guide_vec.length()
					if safe_guide_len > 0.05:
						var guide_strength: float = pocket_guide_strength
						if is_active_carrier and ball_dir_dot <= 0.1:
							guide_strength = 0.70
						elif is_sprint_knock:
							guide_strength = 0.32
						var expected_step: float = maxf(0.35, target_speed * touch_interval * 0.85)
						var mag_scale: float = clampf(safe_guide_len / expected_step, 0.0, 1.0)
						var blended_push: Vector3 = move_dir.lerp(safe_guide_vec / safe_guide_len, guide_strength * mag_scale)
						push_dir = blended_push.normalized() if blended_push.length_squared() > 0.0001 else move_dir

					var vel_align: float = (ball_horiz / ball_speed).dot(move_dir) if ball_speed >= 0.5 else 1.0
					var is_sharp_turn: bool = is_active_carrier and (ball_dir_dot <= 0.1 or (ball_speed >= 0.5 and vel_align <= 0.1))
					if is_sharp_turn and is_sprint_knock:
						effective_push_bonus = minf(effective_push_bonus, 1.1)
						target_speed = player_speed + effective_push_bonus
					var along_speed: float = ball_horiz.dot(move_dir)
					if along_speed < target_speed or is_sharp_turn:
						var desired_vel: Vector3 = push_dir * target_speed
						if not is_sharp_turn and ball_speed >= 0.5 and vel_align < cut_align_threshold:
							var redirect_t: float = clampf(vel_align / maxf(0.001, cut_align_threshold), 0.0, 1.0)
							var redirect_weight: float = lerpf(cut_redirect_min, 1.0, redirect_t)
							desired_vel = ball_horiz.lerp(desired_vel, redirect_weight)
						vel.x = desired_vel.x
						vel.z = desired_vel.z
						_set_actor_touch_cooldown(actor_body, touch_interval)
						_last_touch_actor = actor_body
						_last_touch_age = 0.0
						_last_touch_was_kick = false
						var touch_contact_pos: Vector3 = pos - (to_ball_horiz / horiz_dist) * ball_radius if horiz_dist > 0.0001 else pos
						actor_dribble_touched.emit(actor_body, touch_contact_pos, push_dir, touch_interval)
						if actor_body == player:
							dribble_touched.emit(touch_contact_pos, push_dir, touch_interval)
						break

	# Continuous hybrid foot-pocket spring: keeps the ball smoothly coupled around turns between stride taps.
	if (
		foot_pocket_dribble_enabled
		and _kick_grace_timer <= 0.0
		and not _pending_kick
		and is_instance_valid(_last_touch_actor)
		and _last_touch_actor is CharacterBody3D
		and _last_touch_age <= 0.55
		and pos.y <= ball_radius + 0.28
		and not is_actor_touch_locked(_last_touch_actor)
		and not is_held_by_gk()
	):
		var fp_actor := _last_touch_actor as CharacterBody3D
		if not (fp_actor.has_method("is_preparing_kick") and bool(fp_actor.call("is_preparing_kick"))):
			var fp_pos: Vector3 = fp_actor.global_position
			var fp_flat := Vector3(pos.x - fp_pos.x, 0.0, pos.z - fp_pos.z)
			var fp_dist: float = fp_flat.length()
			var fp_vel := Vector3(fp_actor.velocity.x, 0.0, fp_actor.velocity.z)
			var fp_spd: float = fp_vel.length()
			if fp_dist <= 1.45 and fp_spd > 0.35 and vel.length() < fp_spd + 5.2:
				var fp_dir: Vector3 = fp_vel / fp_spd
				var fp_close: bool = _actor_is_close_control(fp_actor)
				var fp_sprint: bool = (not fp_close) and _actor_is_sprint(fp_actor) and fp_spd > jog_touch_ref_speed
				var pocket_dist_c: float = carrier_pocket_close_dist if fp_close else (carrier_pocket_sprint_dist if fp_sprint else carrier_pocket_jog_dist)
				var spring_gain: float = foot_pocket_spring_close if fp_close else (foot_pocket_spring_sprint if fp_sprint else foot_pocket_spring_jog)
				var pocket_pt_c := Vector3(fp_pos.x, 0.0, fp_pos.z) + fp_dir * pocket_dist_c
				if fp_close and fp_actor.has_method("get_shield_offset_dir"):
					var sh_v: Variant = fp_actor.call("get_shield_offset_dir")
					if sh_v is Vector3 and (sh_v as Vector3).length_squared() > 0.01:
						pocket_pt_c += (sh_v as Vector3).normalized() * 0.24
				var err_c := Vector3(pocket_pt_c.x - pos.x, 0.0, pocket_pt_c.z - pos.z)
				var desired_v_c: Vector3 = fp_vel + err_c * spring_gain
				var blend_w: float = clampf((12.0 if fp_close else (8.0 if fp_sprint else 8.2)) * dt, 0.0, 0.45)
				vel.x = lerpf(vel.x, desired_v_c.x, blend_w)
				vel.z = lerpf(vel.z, desired_v_c.z, blend_w)
				var max_post_spd: float = fp_spd + (1.4 if fp_close else (2.0 if fp_sprint else 2.2))
				var post_h := Vector2(vel.x, vel.z)
				var post_spd: float = post_h.length()
				if post_spd > max_post_spd:
					var scale_c: float = max_post_spd / post_spd
					vel.x *= scale_c
					vel.z *= scale_c
				var safe_r_c: float = maxf(0.05, ball_radius)
				ang_vel.x = vel.z / safe_r_c
				ang_vel.z = -vel.x / safe_r_c

	# Soft capsule-sphere depenetration & body-block resolver (keeps Player/Ball layers separated).
	if _kick_grace_timer <= 0.0 and not actors.is_empty():
		var min_dist: float = player_capsule_radius + ball_radius
		for player_body: CharacterBody3D in actors:
			var player_pos: Vector3 = player_body.global_position
			var player_vel: Vector3 = player_body.velocity
			var seg_bottom_y: float = player_pos.y + player_capsule_radius
			var seg_top_y: float = player_pos.y + maxf(player_capsule_radius, player_capsule_height - player_capsule_radius)

			var resolved_contact: bool = false
			var contact_normal: Vector3 = Vector3.ZERO
			var contact_pos: Vector3 = pos

			# Guard against single-frame tunneling on fast incoming balls (skip on teleports).
			if _has_prev_ball_pos:
				var move_vec: Vector3 = pos - _prev_ball_pos
				var move_len: float = move_vec.length()
				var max_sweep_len: float = maxf(vel.length() * dt * 2.0, min_dist)
				if move_len > 0.0001 and move_len <= max_sweep_len:
					var d_xz := Vector2(move_vec.x, move_vec.z)
					var d_xz_len_sq: float = d_xz.length_squared()
					if d_xz_len_sq > 0.000001:
						var f_xz := Vector2(_prev_ball_pos.x - player_pos.x, _prev_ball_pos.z - player_pos.z)
						var t_closest: float = clampf(-f_xz.dot(d_xz) / d_xz_len_sq, 0.0, 1.0)
						if t_closest > 0.0:
							var closest_ball: Vector3 = _prev_ball_pos + move_vec * t_closest
							var c_ground: bool = closest_ball.y <= ball_radius + 0.05 and player_pos.y <= 0.1
							var c_axis_y: float = closest_ball.y if c_ground else clampf(closest_ball.y, seg_bottom_y, seg_top_y)
							var c_offset: Vector3 = closest_ball - Vector3(player_pos.x, c_axis_y, player_pos.z)
							var c_dist_sq: float = c_offset.length_squared()
							if c_dist_sq < min_dist * min_dist:
								var c_prev_xz := Vector2(_prev_ball_pos.x - player_pos.x, _prev_ball_pos.z - player_pos.z)
								var c_curr_xz := Vector2(pos.x - player_pos.x, pos.z - player_pos.z)
								var crossed_center: bool = c_prev_xz.dot(c_curr_xz) < 0.0 or (c_curr_xz.length_squared() >= min_dist * min_dist and c_prev_xz.length_squared() >= min_dist * min_dist)
								if crossed_center:
									var d_xz_len: float = sqrt(d_xz_len_sq)
									var perp_dist_sq: float = maxf(0.0, (f_xz + d_xz * t_closest).length_squared())
									var back_dist: float = sqrt(maxf(0.0, min_dist * min_dist - perp_dist_sq))
									var t_entry: float = maxf(0.0, t_closest - back_dist / d_xz_len)
									var entry_pos: Vector3 = _prev_ball_pos + move_vec * t_entry
									var e_ground: bool = entry_pos.y <= ball_radius + 0.05 and player_pos.y <= 0.1
									var e_axis_y: float = entry_pos.y if e_ground else clampf(entry_pos.y, seg_bottom_y, seg_top_y)
									var e_offset: Vector3 = entry_pos - Vector3(player_pos.x, e_axis_y, player_pos.z)
									if e_ground:
										e_offset.y = 0.0
									var e_len: float = e_offset.length()
									if e_len > 0.0001:
										contact_normal = e_offset / e_len
									else:
										var move_fb: Vector3 = -move_vec
										move_fb.y = 0.0
										contact_normal = move_fb.normalized() if move_fb.length_squared() > 0.0001 else Vector3.RIGHT
									contact_pos = Vector3(player_pos.x, e_axis_y, player_pos.z) + contact_normal * min_dist
									resolved_contact = true

			# Standard capsule-sphere depenetration check at current position.
			if not resolved_contact:
				var is_ground_contact: bool = pos.y <= ball_radius + 0.05 and player_pos.y <= 0.1
				var closest_y: float = pos.y if is_ground_contact else clampf(pos.y, seg_bottom_y, seg_top_y)
				var closest_pt := Vector3(player_pos.x, closest_y, player_pos.z)
				var offset: Vector3 = pos - closest_pt
				if is_ground_contact:
					offset.y = 0.0
				var dist: float = offset.length()
				if dist < min_dist:
					if dist > 0.0001:
						contact_normal = offset / dist
					else:
						var player_fwd: Vector3 = player_body.global_transform.basis.x
						player_fwd.y = 0.0
						contact_normal = player_fwd.normalized() if player_fwd.length_squared() > 0.0001 else Vector3.RIGHT
					contact_pos = closest_pt + contact_normal * min_dist
					resolved_contact = true

			if resolved_contact:
				pos = contact_pos
				if pos.y < ball_radius:
					pos.y = ball_radius
					if vel.y < 0.0:
						vel.y = 0.0
				var is_carrier_cushion: bool = (
					player_body == _last_touch_actor
					and _last_touch_age <= carrier_soft_bounce_age
					and vel.length() < 9.5
				)
				var effective_bounce: float = 0.0 if is_carrier_cushion else body_bounce
				var rel_vel: Vector3 = vel - player_vel
				var rel_dot: float = rel_vel.dot(contact_normal)
				if rel_dot < 0.0:
					vel -= (1.0 + effective_bounce) * rel_dot * contact_normal
				if is_carrier_cushion:
					var p_horiz := Vector3(player_vel.x, 0.0, player_vel.z)
					var p_speed: float = p_horiz.length()
					if p_speed > 0.25:
						var carry_dir: Vector3 = p_horiz / p_speed
						var v_horiz := Vector3(vel.x, 0.0, vel.z)
						var forward_speed: float = maxf(v_horiz.dot(carry_dir), p_speed * 0.95)
						vel.x = carry_dir.x * forward_speed + (v_horiz.x - carry_dir.x * v_horiz.dot(carry_dir)) * 0.35
						vel.z = carry_dir.z * forward_speed + (v_horiz.z - carry_dir.z * v_horiz.dot(carry_dir)) * 0.35

	_prev_vel_y = vel.y
	_prev_ball_pos = pos
	_has_prev_ball_pos = true

	state.transform = Transform3D(state.transform.basis, pos)
	state.linear_velocity = vel
	state.angular_velocity = ang_vel

func _collect_actors() -> Array[CharacterBody3D]:
	var result: Array[CharacterBody3D] = []
	if is_instance_valid(player) and player is CharacterBody3D:
		result.append(player as CharacterBody3D)
	for path: NodePath in extra_actors:
		if path.is_empty():
			continue
		var node: Node = get_node_or_null(path)
		if is_instance_valid(node) and node is CharacterBody3D:
			var body: CharacterBody3D = node as CharacterBody3D
			if not result.has(body):
				result.append(body)
	for i: int in range(_registered_actors.size() - 1, -1, -1):
		var reg: CharacterBody3D = _registered_actors[i]
		if not is_instance_valid(reg):
			_registered_actors.remove_at(i)
		elif not result.has(reg):
			result.append(reg)
	return result

func _actor_is_close_control(actor: CharacterBody3D) -> bool:
	if actor.has_method("is_close_control_active"):
		return bool(actor.call("is_close_control_active"))
	if actor == player:
		return Input.is_action_pressed("close_control")
	return false

func _actor_is_sprint(actor: CharacterBody3D) -> bool:
	if actor.has_method("is_sprint_active"):
		return bool(actor.call("is_sprint_active"))
	if actor == player:
		return Input.is_action_pressed("sprint")
	return false
