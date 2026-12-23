extends RigidBody3D

@export var player: Node3D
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

var _reset_pending: bool = false
var _grounded: bool = false

func _ready() -> void:
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp = 0.0
	can_sleep = false

	if physics_material_override == null:
		var mat := PhysicsMaterial.new()
		mat.bounce = restitution
		mat.friction = grass_friction
		physics_material_override = mat

func _physics_process(_delta: float) -> void:
	if Input.is_action_just_pressed("reset"):
		request_reset()

func request_reset() -> void:
	_reset_pending = true
	sleeping = false
	if player != null and player.has_method("reset_to_start"):
		player.call("reset_to_start")

func is_grounded() -> bool:
	return _grounded

func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if _reset_pending:
		_reset_pending = false
		state.transform = Transform3D(Basis.IDENTITY, spawn_position)
		state.linear_velocity = Vector3.ZERO
		state.angular_velocity = Vector3.ZERO
		_grounded = true
		return

	var pos: Vector3 = state.transform.origin
	var vel: Vector3 = state.linear_velocity
	var ang_vel: Vector3 = state.angular_velocity
	var dt: float = state.step

	# Keep ball contained within playable pitch while leaving goal mouth open.
	var min_x: float = -pitch_half_x + ball_radius
	var max_x: float = pitch_half_x - ball_radius
	var max_z: float = pitch_half_z - ball_radius
	var in_goal_mouth: bool = absf(pos.z) < goal_mouth_half_z and pos.y < goal_mouth_height

	if pos.x < min_x:
		pos.x = min_x
		if vel.x < 0.0:
			vel.x = -vel.x * restitution

	if pos.x <= pitch_half_x:
		if pos.z < -max_z:
			pos.z = -max_z
			if vel.z < 0.0:
				vel.z = -vel.z * restitution
		elif pos.z > max_z:
			pos.z = max_z
			if vel.z > 0.0:
				vel.z = -vel.z * restitution

	if pos.x > max_x:
		if in_goal_mouth or pos.x > pitch_half_x:
			var max_goal_x: float = goal_back_x - ball_radius
			var max_goal_z: float = goal_mouth_half_z - ball_radius
			var max_goal_y: float = goal_mouth_height - ball_radius

			# Floor guard inside goal interior where PitchFloor ends at x = pitch_half_x.
			if pos.y < ball_radius:
				pos.y = ball_radius
				if vel.y < 0.0:
					vel.y = -vel.y * restitution if absf(vel.y) >= 0.15 else 0.0

			if pos.x > max_goal_x:
				pos.x = max_goal_x
				if vel.x > 0.0:
					vel.x = -vel.x * restitution

			if pos.x > pitch_half_x:
				if pos.z < -max_goal_z:
					pos.z = -max_goal_z
					if vel.z < 0.0:
						vel.z = -vel.z * restitution
				elif pos.z > max_goal_z:
					pos.z = max_goal_z
					if vel.z > 0.0:
						vel.z = -vel.z * restitution
				if pos.y > max_goal_y:
					pos.y = max_goal_y
					if vel.y > 0.0:
						vel.y = -vel.y * restitution
		else:
			pos.x = max_x
			if vel.x > 0.0:
				vel.x = -vel.x * restitution

	# Apply rolling resistance only when grounded; no artificial air drag in flight.
	_grounded = pos.y <= ball_radius + grounded_height_tolerance and absf(vel.y) <= grounded_max_vy
	if _grounded:
		var horiz := Vector2(vel.x, vel.z)
		var speed: float = horiz.length()
		if speed < rest_speed_threshold:
			vel.x = 0.0
			vel.z = 0.0
			ang_vel.x = 0.0
			ang_vel.z = 0.0
			ang_vel.y = move_toward(ang_vel.y, 0.0, 6.0 * dt)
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

	state.transform = Transform3D(state.transform.basis, pos)
	state.linear_velocity = vel
	state.angular_velocity = ang_vel
