extends Area3D

signal goal_scored(scoring_side: StringName)

@export var flash_color: Color = Color(0.15, 1.0, 0.25, 0.65)
@export var flash_duration: float = 0.9
@export var goal_line_x: float = 20.0
@export var goal_depth: float = 2.6
@export var goal_side: int = 1
@export var scoring_side: StringName = &"player"
@export var ball_radius: float = 0.2
@export var inner_post_z: float = 3.57
@export var crossbar_bottom_y: float = 2.44
@export var hide_volume_when_idle: bool = false

var _volume_mesh: MeshInstance3D
var _zone_mat: StandardMaterial3D
var _default_color: Color = Color(0.95, 0.15, 0.15, 0.28)
var _flash_timer: float = 0.0
var _goal_latched: bool = false
var _overlapping_bodies: Array[Node3D] = []
var _tracked_ball: Node3D

func _ready() -> void:
	_volume_mesh = get_node_or_null("GoalVolumeMesh") as MeshInstance3D
	if _volume_mesh != null:
		var source_mat: Material = _volume_mesh.get_active_material(0)
		if source_mat is StandardMaterial3D:
			_zone_mat = (source_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
			_volume_mesh.material_override = _zone_mat
			_default_color = _zone_mat.albedo_color
		if hide_volume_when_idle:
			_volume_mesh.visible = false
	var goal_node: Node = get_parent()
	if goal_node != null and goal_node.get_parent() != null:
		_tracked_ball = goal_node.get_parent().get_node_or_null("Ball") as Node3D
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)

func _physics_process(delta: float) -> void:
	if _flash_timer > 0.0:
		_flash_timer = maxf(0.0, _flash_timer - delta)
		if _flash_timer <= 0.0:
			_apply_color(_default_color)
			if hide_volume_when_idle and _volume_mesh != null:
				_volume_mesh.visible = false

	_prune_overlapping_bodies()
	if _has_valid_goal_ball():
		if not _goal_latched:
			_trigger_flash()
	elif _overlapping_bodies.is_empty():
		_goal_latched = false

func is_flashing() -> bool:
	return _flash_timer > 0.0

func reset_flash(suppress_current_ball: bool = false) -> void:
	_flash_timer = 0.0
	_apply_color(_default_color)
	if hide_volume_when_idle and _volume_mesh != null:
		_volume_mesh.visible = false
	_prune_overlapping_bodies()
	_goal_latched = _has_valid_goal_ball() if suppress_current_ball else false

func _on_body_entered(body: Node3D) -> void:
	if not _is_ball_body(body):
		return
	if not _overlapping_bodies.has(body):
		_overlapping_bodies.append(body)
	if not _goal_latched and _is_whole_ball_in_goal(body):
		_trigger_flash()

func _on_body_exited(body: Node3D) -> void:
	_overlapping_bodies.erase(body)
	_prune_overlapping_bodies()
	if _overlapping_bodies.is_empty() and not _has_valid_goal_ball():
		_goal_latched = false

func _trigger_flash() -> void:
	_goal_latched = true
	_flash_timer = flash_duration
	_apply_color(flash_color)
	if _volume_mesh != null:
		_volume_mesh.visible = true
	goal_scored.emit(scoring_side)

func _is_ball_body(body: Node3D) -> bool:
	return body != null and (body is RigidBody3D or body.name == "Ball")

func _is_whole_ball_in_goal(body: Node3D) -> bool:
	if body.has_method("is_out_of_bounds_reported") and bool(body.call("is_out_of_bounds_reported")):
		return false
	var pos: Vector3 = body.global_position
	var past_line: bool = pos.x >= goal_line_x + ball_radius if goal_side >= 0 else pos.x <= -goal_line_x - ball_radius
	var within_depth: bool = pos.x <= goal_line_x + goal_depth if goal_side >= 0 else pos.x >= -goal_line_x - goal_depth
	return (
		past_line
		and within_depth
		and absf(pos.z) <= inner_post_z
		and pos.y <= crossbar_bottom_y
	)

func _has_valid_goal_ball() -> bool:
	for body: Node3D in _overlapping_bodies:
		if _is_whole_ball_in_goal(body):
			return true
	if is_instance_valid(_tracked_ball) and _is_whole_ball_in_goal(_tracked_ball):
		return true
	return false

func _prune_overlapping_bodies() -> void:
	for i: int in range(_overlapping_bodies.size() - 1, -1, -1):
		if not is_instance_valid(_overlapping_bodies[i]):
			_overlapping_bodies.remove_at(i)

func _apply_color(color: Color) -> void:
	if _zone_mat != null:
		_zone_mat.albedo_color = color
