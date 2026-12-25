extends Camera3D

@export var target: Node3D
@export var follow_offset: Vector3 = Vector3(0.0, 6.5, 10.5)
@export var max_focus_x: float = 17.5
@export var max_focus_z: float = 10.5
@export var smooth_speed: float = 8.0

var _fixed_basis: Basis

func _ready() -> void:
	_fixed_basis = global_transform.basis

func _physics_process(delta: float) -> void:
	if target == null:
		return

	var clamped_x: float = clampf(target.global_position.x, -max_focus_x, max_focus_x)
	var clamped_z: float = clampf(target.global_position.z, -max_focus_z, max_focus_z)
	var desired_pos: Vector3 = Vector3(clamped_x, 0.0, clamped_z) + follow_offset

	var weight: float = 1.0 - exp(-smooth_speed * delta)
	global_position = global_position.lerp(desired_pos, weight)
	global_transform.basis = _fixed_basis
