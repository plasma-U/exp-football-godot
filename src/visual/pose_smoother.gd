extends RefCounted
class_name PoseSmoother

## Runtime frame-to-frame pose smoother applied immediately after AnimationTree evaluation
## and before procedural lean, FootIKSolver, ArmSyncSolver, and sole floor clamping.
## Eliminates micro-jitter across animation transitions and quantized playback frames.

const STIFFNESS_LOCOMOTION: float = 20.0
const STIFFNESS_IMPACT: float = 42.0

var _prev_rots: Array[Quaternion] = []
var _prev_hips_pos: Vector3 = Vector3.ZERO
var _initialized: bool = false
var _enabled: bool = true
var _last_max_delta_deg: float = 0.0


func set_enabled(enabled: bool) -> void:
	_enabled = enabled
	if not _enabled:
		_initialized = false
		_last_max_delta_deg = 0.0


func reset() -> void:
	_prev_rots.clear()
	_prev_hips_pos = Vector3.ZERO
	_initialized = false
	_last_max_delta_deg = 0.0


func get_last_max_delta_deg() -> float:
	return _last_max_delta_deg


func _is_finite_quat(q: Quaternion) -> bool:
	return is_finite(q.x) and is_finite(q.y) and is_finite(q.z) and is_finite(q.w) and q.length_squared() > 1e-10


func _is_finite_vec3(v: Vector3) -> bool:
	return is_finite(v.x) and is_finite(v.y) and is_finite(v.z)


func smooth_skeleton(skeleton: Skeleton3D, delta: float, is_impact: bool, hips_idx: int) -> float:
	if not _enabled or skeleton == null:
		_last_max_delta_deg = 0.0
		return 0.0

	var bone_count: int = skeleton.get_bone_count()
	if bone_count <= 0:
		_last_max_delta_deg = 0.0
		return 0.0

	if not _initialized or delta <= 0.0 or _prev_rots.size() != bone_count:
		_prev_rots.resize(bone_count)
		for i in bone_count:
			var q: Quaternion = skeleton.get_bone_pose_rotation(i)
			_prev_rots[i] = q.normalized() if _is_finite_quat(q) else Quaternion.IDENTITY
		if hips_idx >= 0 and hips_idx < bone_count:
			var hp: Vector3 = skeleton.get_bone_pose_position(hips_idx)
			_prev_hips_pos = hp if _is_finite_vec3(hp) else Vector3.ZERO
		else:
			_prev_hips_pos = Vector3.ZERO
		_initialized = true
		_last_max_delta_deg = 0.0
		return 0.0

	var stiffness: float = STIFFNESS_IMPACT if is_impact else STIFFNESS_LOCOMOTION
	var w: float = clampf(1.0 - exp(-stiffness * maxf(0.0, delta)), 0.0, 1.0)
	var max_delta_deg: float = 0.0

	for i in bone_count:
		var cur_q: Quaternion = skeleton.get_bone_pose_rotation(i)
		if not _is_finite_quat(cur_q):
			continue
		cur_q = cur_q.normalized()

		var prev_q: Quaternion = _prev_rots[i]
		if not _is_finite_quat(prev_q):
			_prev_rots[i] = cur_q
			continue
		prev_q = prev_q.normalized()

		if prev_q.dot(cur_q) < 0.0:
			prev_q = -prev_q

		var smoothed_q: Quaternion = prev_q.slerp(cur_q, w)
		if not _is_finite_quat(smoothed_q):
			_prev_rots[i] = cur_q
			continue
		smoothed_q = smoothed_q.normalized()

		var delta_deg: float = rad_to_deg(prev_q.angle_to(smoothed_q))
		if is_finite(delta_deg) and delta_deg > max_delta_deg:
			max_delta_deg = delta_deg

		skeleton.set_bone_pose_rotation(i, smoothed_q)
		_prev_rots[i] = smoothed_q

	if hips_idx >= 0 and hips_idx < bone_count:
		var cur_hips: Vector3 = skeleton.get_bone_pose_position(hips_idx)
		if _is_finite_vec3(cur_hips):
			if _is_finite_vec3(_prev_hips_pos):
				var smoothed_hips: Vector3 = _prev_hips_pos.lerp(cur_hips, w)
				if _is_finite_vec3(smoothed_hips):
					skeleton.set_bone_pose_position(hips_idx, smoothed_hips)
					_prev_hips_pos = smoothed_hips
				else:
					_prev_hips_pos = cur_hips
			else:
				_prev_hips_pos = cur_hips

	_last_max_delta_deg = max_delta_deg
	return max_delta_deg
