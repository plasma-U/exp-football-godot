extends RefCounted
class_name FootIKSolver

## Deterministic analytical two-bone procedural Foot IK solver for UpperLeg -> LowerLeg -> Foot.
## Operates purely in Skeleton3D pose space (glTF: +Z forward, +X left [.L], -X right [.R], +Y up)
## while accepting world-space targets aligned with Player (+X forward, -Z left, +Z right, Y=0 ground).

const SIDE_LEFT: StringName = &"L"
const SIDE_RIGHT: StringName = &"R"

const BONE_NAMES: Dictionary = {
	&"L": [&"UpperLeg.L", &"LowerLeg.L", &"Foot.L"],
	&"R": [&"UpperLeg.R", &"LowerLeg.R", &"Foot.R"],
}

const MAX_REACH_RATIO: float = 0.985
const MIN_REACH_MARGIN: float = 0.05
const DEFAULT_SOLE_OFFSET_Y: float = 0.086
const DEFAULT_POLE_LATERAL_BIAS: float = 0.15

var _last_foot: StringName = SIDE_LEFT
var _active_foot: StringName = &""
var _last_clamped_target_world: Vector3 = Vector3.ZERO
var _last_knee_world: Vector3 = Vector3.ZERO
var _last_weight: float = 0.0
var _last_leg_lengths: Dictionary = {
	SIDE_LEFT: Vector2.ZERO,
	SIDE_RIGHT: Vector2.ZERO,
}
var _cached_skeleton_id: int = 0
var _bone_indices: Dictionary = {}
var _rest_sole_offsets: Dictionary = {}


func reset() -> void:
	_last_foot = SIDE_LEFT
	_active_foot = &""
	_last_clamped_target_world = Vector3.ZERO
	_last_knee_world = Vector3.ZERO
	_last_weight = 0.0


func select_foot_for_ball(
	player_pos: Vector3,
	facing_forward: Vector3,
	ball_world_pos: Vector3,
	deadzone: float = 0.08,
) -> StringName:
	var fwd := Vector3(facing_forward.x, 0.0, facing_forward.z)
	fwd = fwd.normalized() if fwd.length_squared() > 0.0001 else Vector3.RIGHT
	# Player local +X = fwd, -Z = left (.L), +Z = right (.R).
	var right := Vector3(-fwd.z, 0.0, fwd.x)
	var offset := Vector3(ball_world_pos.x - player_pos.x, 0.0, ball_world_pos.z - player_pos.z)
	var lateral: float = offset.dot(right)
	var safe_deadzone: float = maxf(0.0, deadzone)

	var chosen: StringName
	if lateral < -safe_deadzone:
		chosen = SIDE_LEFT
	elif lateral > safe_deadzone:
		chosen = SIDE_RIGHT
	else:
		chosen = SIDE_RIGHT if _last_foot == SIDE_LEFT else SIDE_LEFT

	_last_foot = chosen
	return chosen


func solve_leg(
	skeleton: Skeleton3D,
	side: StringName,
	target_world_pos: Vector3,
	weight: float,
	target_is_sole: bool = true,
	sole_offset_y: float = -1.0,
) -> bool:
	if skeleton == null or not BONE_NAMES.has(side):
		return false
	if not _is_finite_vec3(target_world_pos):
		return false

	_ensure_bone_cache(skeleton)
	var indices: PackedInt32Array = _bone_indices[side]
	var hip_idx: int = indices[0]
	var knee_idx: int = indices[1]
	var foot_idx: int = indices[2]
	if hip_idx < 0 or knee_idx < 0 or foot_idx < 0:
		return false

	var w: float = clampf(weight, 0.0, 1.0)
	if not is_finite(w):
		return false

	var hip_global: Transform3D = skeleton.get_bone_global_pose(hip_idx)
	var knee_global: Transform3D = skeleton.get_bone_global_pose(knee_idx)
	var foot_global: Transform3D = skeleton.get_bone_global_pose(foot_idx)

	var hip_pos: Vector3 = hip_global.origin
	var knee_pos: Vector3 = knee_global.origin
	var foot_pos: Vector3 = foot_global.origin

	var l1: float = hip_pos.distance_to(knee_pos)
	var l2: float = knee_pos.distance_to(foot_pos)
	if l1 < 0.001 or l2 < 0.001:
		return false
	_last_leg_lengths[side] = Vector2(l1, l2)

	var rest_sole: float = float(_rest_sole_offsets.get(side, DEFAULT_SOLE_OFFSET_Y))
	var active_sole_y: float = sole_offset_y if sole_offset_y >= 0.0 else rest_sole
	var skel_xform: Transform3D = skeleton.global_transform
	var skel_inv: Transform3D = skel_xform.affine_inverse()
	var scale_y: float = maxf(0.001, skel_xform.basis.y.length())
	var world_sole_clearance: float = active_sole_y * scale_y

	# Enforce ground sole clamp so boot sole never drops below world Y = 0.0.
	var desired_ankle_world: Vector3 = target_world_pos
	if target_is_sole:
		desired_ankle_world.y += world_sole_clearance
	desired_ankle_world.y = maxf(world_sole_clearance, desired_ankle_world.y)

	var target_skel: Vector3 = skel_inv * desired_ankle_world
	var min_ankle_skel_y: float = (skel_inv * Vector3(desired_ankle_world.x, world_sole_clearance, desired_ankle_world.z)).y

	var min_reach: float = maxf(0.05, absf(l1 - l2) + MIN_REACH_MARGIN)
	var max_reach: float = (l1 + l2) * MAX_REACH_RATIO
	if min_reach > max_reach:
		min_reach = max_reach * 0.5

	var to_target: Vector3 = target_skel - hip_pos
	var raw_dist: float = to_target.length()
	if raw_dist < 0.0001:
		to_target = Vector3(0.0, -1.0, 0.0)
	else:
		to_target /= raw_dist

	var clamped_d: float = clampf(raw_dist, min_reach, max_reach)
	var target_clamped: Vector3 = hip_pos + to_target * clamped_d

	# Re-enforce sole ground floor if reach clamping pushed the target slightly downward.
	if target_clamped.y < min_ankle_skel_y:
		target_clamped.y = min_ankle_skel_y
		var re_vec: Vector3 = target_clamped - hip_pos
		var re_dist: float = re_vec.length()
		if re_dist > 0.0001:
			to_target = re_vec / re_dist
			clamped_d = clampf(re_dist, min_reach, max_reach)
			target_clamped = hip_pos + to_target * clamped_d
			if target_clamped.y < min_ankle_skel_y:
				target_clamped.y = min_ankle_skel_y

	# Law of cosines with strict [-1, 1] clamp to prevent NaN.
	var denom: float = maxf(0.0001, 2.0 * l1 * clamped_d)
	var cos_hip: float = clampf((l1 * l1 + clamped_d * clamped_d - l2 * l2) / denom, -1.0, 1.0)
	var sin_hip: float = sqrt(maxf(0.0, 1.0 - cos_hip * cos_hip))

	# Forward knee pole in Skeleton3D space (+Z forward, +X left, -X right).
	var pole_bias: float = DEFAULT_POLE_LATERAL_BIAS if side == SIDE_LEFT else -DEFAULT_POLE_LATERAL_BIAS
	var pole_dir := Vector3(pole_bias, 0.0, 1.0).normalized()
	var bend_dir: Vector3 = pole_dir - to_target * pole_dir.dot(to_target)
	if bend_dir.length_squared() < 0.0001:
		var fallback_pole := Vector3(0.0, 0.0, 1.0)
		bend_dir = fallback_pole - to_target * fallback_pole.dot(to_target)
	if bend_dir.length_squared() < 0.0001:
		var side_pole := Vector3(1.0 if side == SIDE_LEFT else -1.0, 0.0, 0.0)
		bend_dir = side_pole - to_target * side_pole.dot(to_target)
	bend_dir = bend_dir.normalized()

	var knee_target: Vector3 = hip_pos + to_target * (l1 * cos_hip) + bend_dir * (l1 * sin_hip)

	_active_foot = side
	_last_weight = w
	_last_clamped_target_world = skel_xform * target_clamped
	_last_knee_world = skel_xform * knee_target

	if w <= 0.00001:
		return true

	var cur_thigh_dir: Vector3 = (knee_pos - hip_pos).normalized()
	var tgt_thigh_dir: Vector3 = (knee_target - hip_pos).normalized()
	var fallback_axis: Vector3 = Vector3.RIGHT
	var q_thigh_delta: Quaternion = _quat_from_to(cur_thigh_dir, tgt_thigh_dir, fallback_axis)

	var hip_parent_idx: int = skeleton.get_bone_parent(hip_idx)
	var hip_parent_q: Quaternion = Quaternion.IDENTITY
	if hip_parent_idx >= 0:
		hip_parent_q = skeleton.get_bone_global_pose(hip_parent_idx).basis.get_rotation_quaternion().normalized()

	var cur_hip_global_q: Quaternion = hip_global.basis.get_rotation_quaternion().normalized()
	var orig_hip_local_q: Quaternion = skeleton.get_bone_pose_rotation(hip_idx).normalized()
	var full_hip_global_q: Quaternion = (q_thigh_delta * cur_hip_global_q).normalized()
	var full_hip_local_q: Quaternion = (hip_parent_q.inverse() * full_hip_global_q).normalized()

	var cur_knee_global_q: Quaternion = knee_global.basis.get_rotation_quaternion().normalized()
	var orig_knee_local_q: Quaternion = skeleton.get_bone_pose_rotation(knee_idx).normalized()
	var knee_global_after_hip: Quaternion = (q_thigh_delta * cur_knee_global_q).normalized()
	var shin_dir_after_hip: Vector3 = (q_thigh_delta * (foot_pos - knee_pos)).normalized()
	var tgt_shin_dir: Vector3 = (target_clamped - knee_target).normalized()
	var q_shin_delta: Quaternion = _quat_from_to(shin_dir_after_hip, tgt_shin_dir, fallback_axis)
	var full_knee_global_q: Quaternion = (q_shin_delta * knee_global_after_hip).normalized()
	var full_knee_local_q: Quaternion = (full_hip_global_q.inverse() * full_knee_global_q).normalized()

	if not _is_finite_quat(full_hip_local_q) or not _is_finite_quat(full_knee_local_q):
		return false

	var out_hip_q: Quaternion = orig_hip_local_q.slerp(full_hip_local_q, w).normalized()
	var out_knee_q: Quaternion = orig_knee_local_q.slerp(full_knee_local_q, w).normalized()

	skeleton.set_bone_pose_rotation(hip_idx, out_hip_q)
	skeleton.set_bone_pose_rotation(knee_idx, out_knee_q)
	return true


func get_active_foot() -> StringName:
	return _active_foot


func get_last_clamped_target_world() -> Vector3:
	return _last_clamped_target_world


func get_last_knee_world() -> Vector3:
	return _last_knee_world


func get_last_weight() -> float:
	return _last_weight


func get_leg_lengths(side: StringName) -> Vector2:
	if _last_leg_lengths.has(side):
		return _last_leg_lengths[side] as Vector2
	return Vector2.ZERO


func get_sole_offset_y(skeleton: Skeleton3D, side: StringName) -> float:
	if skeleton == null or not BONE_NAMES.has(side):
		return DEFAULT_SOLE_OFFSET_Y
	_ensure_bone_cache(skeleton)
	return float(_rest_sole_offsets.get(side, DEFAULT_SOLE_OFFSET_Y))


func _ensure_bone_cache(skeleton: Skeleton3D) -> void:
	var skel_id: int = skeleton.get_instance_id()
	if _cached_skeleton_id == skel_id and not _bone_indices.is_empty():
		return
	_cached_skeleton_id = skel_id
	_bone_indices.clear()
	_rest_sole_offsets.clear()
	for side_var: Variant in BONE_NAMES.keys():
		var side: StringName = side_var as StringName
		var names: Array = BONE_NAMES[side] as Array
		var hip_idx: int = skeleton.find_bone(names[0] as StringName)
		var knee_idx: int = skeleton.find_bone(names[1] as StringName)
		var foot_idx: int = skeleton.find_bone(names[2] as StringName)
		_bone_indices[side] = PackedInt32Array([hip_idx, knee_idx, foot_idx])
		if foot_idx >= 0:
			var rest_foot_y: float = skeleton.get_bone_global_rest(foot_idx).origin.y
			_rest_sole_offsets[side] = rest_foot_y if rest_foot_y > 0.01 else DEFAULT_SOLE_OFFSET_Y
		else:
			_rest_sole_offsets[side] = DEFAULT_SOLE_OFFSET_Y


func _quat_from_to(from_dir: Vector3, to_dir: Vector3, fallback_axis: Vector3) -> Quaternion:
	var f: Vector3 = from_dir.normalized()
	var t: Vector3 = to_dir.normalized()
	var d: float = clampf(f.dot(t), -1.0, 1.0)
	if d > 0.999999:
		return Quaternion.IDENTITY
	if d < -0.999999:
		var ortho: Vector3 = fallback_axis - f * fallback_axis.dot(f)
		if ortho.length_squared() < 0.0001:
			ortho = Vector3.UP.cross(f)
		if ortho.length_squared() < 0.0001:
			ortho = Vector3.FORWARD
		return Quaternion(ortho.normalized(), PI)
	var axis: Vector3 = f.cross(t)
	var q := Quaternion(axis.x, axis.y, axis.z, 1.0 + d)
	return q.normalized()


func _is_finite_vec3(v: Vector3) -> bool:
	return is_finite(v.x) and is_finite(v.y) and is_finite(v.z)


func _is_finite_quat(q: Quaternion) -> bool:
	return is_finite(q.x) and is_finite(q.y) and is_finite(q.z) and is_finite(q.w)
