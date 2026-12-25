extends Camera3D

@export var target: Node3D
@export var secondary_target: Node3D
@export var secondary_weight: float = 0.35
@export var follow_offset: Vector3 = Vector3(0.0, 6.5, 10.5)
@export var max_focus_x: float = 17.5
@export var max_focus_z: float = 10.5
@export var smooth_speed: float = 8.0
@export var dynamic_zoom_enabled: bool = false
@export var zoom_start_dist: float = 6.0
@export var zoom_max_dist: float = 20.0
@export var max_zoom_scale: float = 1.65
@export var zoom_smooth_speed: float = 5.0

var _fixed_basis: Basis
var _current_zoom_scale: float = 1.0

func _ready() -> void:
	_fixed_basis = global_transform.basis

func get_current_zoom_scale() -> float:
	return _current_zoom_scale

func _physics_process(delta: float) -> void:
	if target == null:
		return

	var focus_pos: Vector3 = target.global_position
	var target_zoom: float = 1.0
	if secondary_target != null and is_instance_valid(secondary_target):
		focus_pos = target.global_position.lerp(secondary_target.global_position, clampf(secondary_weight, 0.0, 1.0))
		if dynamic_zoom_enabled:
			var dx: float = target.global_position.x - secondary_target.global_position.x
			var dz: float = target.global_position.z - secondary_target.global_position.z
			var d: float = sqrt(dx * dx + dz * dz)
			var zoom_t: float = clampf((d - zoom_start_dist) / maxf(0.1, zoom_max_dist - zoom_start_dist), 0.0, 1.0)
			target_zoom = lerpf(1.0, maxf(1.0, max_zoom_scale), zoom_t)

	var zoom_weight: float = 1.0 - exp(-zoom_smooth_speed * delta)
	_current_zoom_scale = lerpf(_current_zoom_scale, target_zoom, zoom_weight)

	var clamped_x: float = clampf(focus_pos.x, -max_focus_x, max_focus_x)
	var clamped_z: float = clampf(focus_pos.z, -max_focus_z, max_focus_z)
	var desired_pos: Vector3 = Vector3(clamped_x, 0.0, clamped_z) + follow_offset * _current_zoom_scale

	var weight: float = 1.0 - exp(-smooth_speed * delta)
	global_position = global_position.lerp(desired_pos, weight)
	global_transform.basis = _fixed_basis
