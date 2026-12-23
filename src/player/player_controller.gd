extends CharacterBody3D

@export var jog_speed: float = 5.2
@export var jog_accel: float = 18.0
@export var jog_decel: float = 16.0
@export var jog_turn_rate_high: float = 7.5

@export var sprint_speed: float = 8.0
@export var sprint_accel: float = 15.0
@export var sprint_decel: float = 11.5
@export var sprint_turn_rate_high: float = 4.6

@export var close_control_speed: float = 3.3
@export var close_control_accel: float = 24.0
@export var close_control_decel: float = 26.0
@export var close_control_turn_rate_high: float = 14.0

@export var turn_brake_factor: float = 0.55
@export var turn_rate_low_speed: float = 16.0
@export var facing_turn_speed: float = 14.0
@export var close_control_facing_min_dist: float = 0.05
@export var aim_reticle_path: NodePath
@export var pitch_half_extents: Vector2 = Vector2(20.0, 12.5)
@export var body_radius: float = 0.35

@export var color_jog: Color = Color(0.12, 0.38, 0.85, 1.0)
@export var color_sprint: Color = Color(0.18, 0.78, 0.96, 1.0)
@export var color_close_control: Color = Color(0.06, 0.18, 0.42, 1.0)

var _body_mat: StandardMaterial3D
var _coast_decel: float = 16.0
var _aim_reticle: Node3D

func _ready() -> void:
	_coast_decel = jog_decel
	if not aim_reticle_path.is_empty():
		_aim_reticle = get_node_or_null(aim_reticle_path) as Node3D
	elif get_parent() != null:
		_aim_reticle = get_parent().get_node_or_null("AimReticle") as Node3D
	var body_mesh: MeshInstance3D = get_node_or_null("BodyMesh") as MeshInstance3D
	if body_mesh != null:
		var source_mat: Material = body_mesh.get_active_material(0)
		if source_mat is StandardMaterial3D:
			_body_mat = (source_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
			body_mesh.material_override = _body_mat
			_body_mat.albedo_color = color_jog

func _physics_process(delta: float) -> void:
	var is_close: bool = Input.is_action_pressed("close_control")
	var is_sprint: bool = not is_close and Input.is_action_pressed("sprint")

	var active_speed: float = jog_speed
	var active_accel: float = jog_accel
	var active_decel: float = jog_decel
	var active_turn_high: float = jog_turn_rate_high
	var active_color: Color = color_jog

	if is_close:
		active_speed = close_control_speed
		active_accel = close_control_accel
		active_decel = close_control_decel
		active_turn_high = close_control_turn_rate_high
		active_color = color_close_control
	elif is_sprint:
		active_speed = sprint_speed
		active_accel = sprint_accel
		active_decel = sprint_decel
		active_turn_high = sprint_turn_rate_high
		active_color = color_sprint

	if _body_mat != null and _body_mat.albedo_color != active_color:
		_body_mat.albedo_color = active_color

	var input_vec: Vector2 = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var desired_dir: Vector3 = Vector3(input_vec.x, 0.0, input_vec.y)
	if desired_dir.length_squared() > 1.0:
		desired_dir = desired_dir.normalized()

	var horiz_vel: Vector3 = Vector3(velocity.x, 0.0, velocity.z)
	var speed: float = horiz_vel.length()

	if desired_dir.length_squared() < 0.0001:
		var stop_decel: float = active_decel if (is_close or is_sprint) else _coast_decel
		horiz_vel = horiz_vel.move_toward(Vector3.ZERO, stop_decel * delta)
	elif speed < 0.25:
		_coast_decel = active_decel
		horiz_vel = horiz_vel.move_toward(desired_dir * active_speed, active_accel * delta)
	else:
		_coast_decel = active_decel
		var cur_dir: Vector3 = horiz_vel / speed
		var alignment: float = cur_dir.dot(desired_dir)
		var angle_diff: float = cur_dir.angle_to(desired_dir)
		var speed_ratio: float = clampf(speed / active_speed, 0.0, 1.0)

		if alignment < -0.5:
			var brake_rate: float = active_decel * (1.0 + turn_brake_factor)
			horiz_vel = horiz_vel.move_toward(desired_dir * active_speed, brake_rate * delta)
		else:
			var max_turn: float = lerpf(turn_rate_low_speed, active_turn_high, speed_ratio) * delta
			var new_dir: Vector3 = cur_dir
			if angle_diff > 0.0001:
				var rot_t: float = minf(1.0, max_turn / angle_diff)
				var turn_sign: float = 1.0 if cur_dir.cross(desired_dir).y >= 0.0 else -1.0
				new_dir = cur_dir.rotated(Vector3.UP, turn_sign * angle_diff * rot_t).normalized()

			var cut_factor: float = clampf(angle_diff / (PI * 0.5), 0.0, 1.0)
			var target_speed: float = active_speed * (1.0 - turn_brake_factor * 0.45 * cut_factor * speed_ratio)
			var speed_rate: float = active_accel if target_speed >= speed else active_decel
			var new_speed: float = move_toward(speed, target_speed, speed_rate * delta)
			horiz_vel = new_dir * new_speed

	velocity = Vector3(horiz_vel.x, 0.0, horiz_vel.z)
	move_and_slide()

	var max_x: float = pitch_half_extents.x - body_radius
	var max_z: float = pitch_half_extents.y - body_radius
	var clamped_x: float = clampf(position.x, -max_x, max_x)
	var clamped_z: float = clampf(position.z, -max_z, max_z)
	if clamped_x != position.x:
		velocity.x = 0.0
	if clamped_z != position.z:
		velocity.z = 0.0
	position = Vector3(clamped_x, 0.0, clamped_z)

	var has_face_dir: bool = false
	var face_dir: Vector3 = Vector3.ZERO
	if is_close and _aim_reticle != null:
		var reticle_world_var: Variant = _aim_reticle.get("aim_world_position")
		var reticle_pos: Vector3 = reticle_world_var as Vector3 if reticle_world_var is Vector3 else _aim_reticle.global_position
		var to_reticle := Vector3(reticle_pos.x - global_position.x, 0.0, reticle_pos.z - global_position.z)
		if to_reticle.length() >= close_control_facing_min_dist:
			face_dir = to_reticle
			has_face_dir = true
	else:
		face_dir = desired_dir if desired_dir.length_squared() >= 0.0001 else Vector3(velocity.x, 0.0, velocity.z)
		has_face_dir = face_dir.length_squared() > 0.001

	if has_face_dir:
		# Visual facing marker protrudes along local +X.
		var target_yaw: float = atan2(-face_dir.z, face_dir.x)
		var yaw_weight: float = 1.0 - exp(-facing_turn_speed * delta)
		rotation.y = lerp_angle(rotation.y, target_yaw, yaw_weight)

func reset_to_start() -> void:
	position = Vector3.ZERO
	velocity = Vector3.ZERO
	rotation = Vector3.ZERO
	_coast_decel = jog_decel
	if _body_mat != null:
		_body_mat.albedo_color = color_jog
	reset_physics_interpolation()
