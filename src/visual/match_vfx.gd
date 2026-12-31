extends Node3D
class_name MatchVFX

## Lightweight pooled procedural turf kick-up bursts and rocket-shot ball speed trail.

const TURF_POOL_SIZE: int = 48
const TRAIL_POOL_SIZE: int = 12
const GRAVITY: float = 13.5

var _turf_nodes: Array[MeshInstance3D] = []
var _turf_vels: Array[Vector3] = []
var _turf_life: Array[float] = []
var _turf_max_life: Array[float] = []
var _turf_cursor: int = 0

var _trail_nodes: Array[MeshInstance3D] = []
var _trail_mats: Array[StandardMaterial3D] = []
var _trail_life: Array[float] = []
var _trail_cursor: int = 0
var _trail_spawn_acc: float = 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	var blade_mesh := BoxMesh.new()
	blade_mesh.size = Vector3(0.06, 0.025, 0.14)
	var turf_mat := StandardMaterial3D.new()
	turf_mat.albedo_color = Color(0.16, 0.36, 0.12, 1.0)
	turf_mat.roughness = 0.92
	blade_mesh.material = turf_mat

	for i: int in range(TURF_POOL_SIZE):
		var m := MeshInstance3D.new()
		m.name = "TurfBlade_%d" % i
		m.mesh = blade_mesh
		m.visible = false
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(m)
		_turf_nodes.append(m)
		_turf_vels.append(Vector3.ZERO)
		_turf_life.append(0.0)
		_turf_max_life.append(0.45)

	var trail_mesh := SphereMesh.new()
	trail_mesh.radius = 0.16
	trail_mesh.height = 0.32
	trail_mesh.radial_segments = 10
	trail_mesh.rings = 6
	for i: int in range(TRAIL_POOL_SIZE):
		var t := MeshInstance3D.new()
		t.name = "ShotTrail_%d" % i
		t.mesh = trail_mesh
		var tmat := StandardMaterial3D.new()
		tmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		tmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		tmat.albedo_color = Color(1.0, 0.96, 0.80, 0.34)
		t.material_override = tmat
		t.visible = false
		t.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(t)
		_trail_nodes.append(t)
		_trail_mats.append(tmat)
		_trail_life.append(0.0)


func spawn_turf_burst(world_pos: Vector3, dir: Vector3, intensity: float = 1.0) -> void:
	if _turf_nodes.is_empty():
		return
	var flat_dir := Vector3(dir.x, 0.0, dir.z)
	if flat_dir.length_squared() < 0.001:
		flat_dir = Vector3.RIGHT
	else:
		flat_dir = flat_dir.normalized()
	var count: int = clampi(int(round(8.0 * intensity)), 4, 14)
	for _k: int in range(count):
		var idx: int = _turf_cursor
		_turf_cursor = (_turf_cursor + 1) % _turf_nodes.size()
		var m: MeshInstance3D = _turf_nodes[idx]
		m.visible = true
		m.global_position = Vector3(
			world_pos.x + _rng.randf_range(-0.20, 0.20),
			0.05,
			world_pos.z + _rng.randf_range(-0.20, 0.20)
		)
		var spread: Vector3 = flat_dir.rotated(Vector3.UP, _rng.randf_range(-0.85, 0.85))
		var spd: float = _rng.randf_range(1.6, 4.2) * clampf(intensity, 0.5, 1.5)
		_turf_vels[idx] = Vector3(spread.x * spd, _rng.randf_range(2.2, 4.4) * clampf(intensity, 0.6, 1.4), spread.z * spd)
		var life: float = _rng.randf_range(0.32, 0.52)
		_turf_life[idx] = life
		_turf_max_life[idx] = life
		m.rotation = Vector3(_rng.randf_range(-1.5, 1.5), _rng.randf_range(-PI, PI), 0.0)


func update_ball_trail(ball_pos: Vector3, ball_vel: Vector3, delta: float) -> void:
	if ball_vel.length() >= 18.0:
		_trail_spawn_acc += delta
		if _trail_spawn_acc >= 0.022:
			_trail_spawn_acc = 0.0
			var idx: int = _trail_cursor
			_trail_cursor = (_trail_cursor + 1) % _trail_nodes.size()
			var t: MeshInstance3D = _trail_nodes[idx]
			t.visible = true
			t.global_position = ball_pos
			t.scale = Vector3.ONE
			_trail_life[idx] = 0.24
	else:
		_trail_spawn_acc = 0.0


func _process(delta: float) -> void:
	var dt: float = clampf(delta, 0.0, 0.05)
	for i: int in range(_turf_nodes.size()):
		if _turf_life[i] <= 0.0:
			continue
		_turf_life[i] -= dt
		var m: MeshInstance3D = _turf_nodes[i]
		if _turf_life[i] <= 0.0:
			m.visible = false
			continue
		_turf_vels[i].y -= GRAVITY * dt
		m.global_position += _turf_vels[i] * dt
		if m.global_position.y < 0.02:
			m.global_position.y = 0.02
			_turf_vels[i] *= 0.45
		m.rotation.x += 9.5 * dt
		var frac: float = clampf(_turf_life[i] / maxf(0.05, _turf_max_life[i]), 0.0, 1.0)
		m.scale = Vector3.ONE * lerpf(0.35, 1.1, frac)

	for i: int in range(_trail_nodes.size()):
		if _trail_life[i] <= 0.0:
			continue
		_trail_life[i] -= dt
		var t: MeshInstance3D = _trail_nodes[i]
		if _trail_life[i] <= 0.0:
			t.visible = false
			continue
		var frac: float = clampf(_trail_life[i] / 0.24, 0.0, 1.0)
		t.scale = Vector3.ONE * lerpf(0.25, 0.92, frac)
		var col: Color = _trail_mats[i].albedo_color
		col.a = 0.34 * frac
		_trail_mats[i].albedo_color = col
