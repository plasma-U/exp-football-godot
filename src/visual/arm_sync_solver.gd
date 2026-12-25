extends RefCounted
class_name ArmSyncSolver

## Live runtime foot-to-arm synchronization solver (Phase V5).
## Operates in Skeleton3D glTF local space:
##   +Z = forward (Player +X), +Y = up, +X = left (.L), -X = right (.R).
## Right-hand rule verification (X x Y = Z):
##   - Rotating downward arm (0, -1, 0) around +X by +theta swings BACKWARD (-Z);
##     by -theta swings FORWARD (+Z).
##   - Rotating downward arm (0, -1, 0) around +Z by +theta flares .L OUTWARD (+X)
##     and tucks .R inward; by -theta flares .R OUTWARD (-X) and tucks .L inward.
##   - Rotating forward (+Z) around +Y by +theta moves .R shoulder forward / .L back.

const SIDE_LEFT: StringName = &"L"
const SIDE_RIGHT: StringName = &"R"

const IK_SMOOTH_RATE: float = 14.0
const BALANCE_SMOOTH_RATE: float = 9.0
const LEAN_ROLL_NORM_RAD: float = 0.13962634 # 8 deg (matches PlayerVisual.LEAN_ROLL_MAX_RAD)

const MIN_FOOT_LIFT_BASE_Y: float = 0.10
const HIGH_LIFT_START_M: float = 0.10
const HIGH_LIFT_FULL_RAMP_M: float = 0.15
const HIGH_LIFT_SPAN_M: float = 0.45
const HIGH_ABD_MIN_RAD: float = 0.20943951   # 12 deg
const HIGH_ABD_MAX_RAD: float = 0.48869219   # 28 deg
const HIGH_LIFT_PITCH_MAX_RAD: float = 0.13962634 # 8 deg forward lift

const IK_OPP_PITCH_MAX_RAD: float = 0.34906585    # 20 deg backward counter-swing
const IK_SAME_PITCH_SHARE: float = -0.45
const IK_OPP_ABD_MAX_RAD: float = 0.24434610      # 14 deg reach abduction
const IK_SAME_ABD_SHARE: float = 0.35
const IK_ELBOW_OPEN_MAX_RAD: float = 0.24434610   # 14 deg
const IK_HAND_EXTEND_MAX_RAD: float = 0.17453293  # 10 deg
const IK_SHOULDER_FOLLOW_SHARE: float = 0.30
const IK_CHEST_YAW_MAX_RAD: float = 0.15707963    # 9 deg

const DIFF_PITCH_MAX_RAD: float = 0.12217305      # 7 deg
const DIFF_ELBOW_MAX_RAD: float = 0.08726646      # 5 deg
const DIFF_HAND_MAX_RAD: float = 0.06981317       # 4 deg

const CUT_OUTSIDE_ABD_MAX_RAD: float = 0.27925268 # 16 deg outside arm flare
const CUT_INSIDE_TUCK_MAX_RAD: float = 0.10471976 # 6 deg inside arm tuck
const STRAFE_THRESHOLD: float = 0.35
const STRAFE_ABD_MAX_RAD: float = 0.24434610      # 14 deg
const STRAFE_ELBOW_STEADY_RAD: float = 0.10471976 # 6 deg

const TOTAL_PITCH_CLAMP_RAD: float = 0.55850536   # +/-32 deg
const TOTAL_ABD_CLAMP_RAD: float = 0.61086524     # +/-35 deg
const TOTAL_ELBOW_CLAMP_RAD: float = 0.43633231   # +/-25 deg
const TOTAL_HAND_CLAMP_RAD: float = 0.31415927    # +/-18 deg
const MAX_ARM_ELEV_RAD: float = -0.08726646       # -5 deg (never push arm overhead above shoulder level)

var _bone_cache_skel: Skeleton3D = null
var _idx_hips: int = -1
var _idx_chest: int = -1
var _idx_foot_l: int = -1
var _idx_foot_r: int = -1
var _idx_sh_l: int = -1
var _idx_sh_r: int = -1
var _idx_ua_l: int = -1
var _idx_ua_r: int = -1
var _idx_la_l: int = -1
var _idx_la_r: int = -1
var _idx_ha_l: int = -1
var _idx_ha_r: int = -1

var _pending_dt: float = 0.0

# Smoothed IK counterbalance state.
var _ik_abd_l: float = 0.0
var _ik_abd_r: float = 0.0
var _ik_pitch_l: float = 0.0
var _ik_pitch_r: float = 0.0
var _ik_elbow_l: float = 0.0
var _ik_elbow_r: float = 0.0
var _ik_hand_l: float = 0.0
var _ik_hand_r: float = 0.0
var _ik_sh_l: float = 0.0
var _ik_sh_r: float = 0.0
var _ik_chest_yaw: float = 0.0

# Smoothed locomotion / cut / strafe balance state.
var _bal_abd_l: float = 0.0
var _bal_abd_r: float = 0.0
var _bal_pitch_l: float = 0.0
var _bal_pitch_r: float = 0.0
var _bal_elbow_l: float = 0.0
var _bal_elbow_r: float = 0.0
var _bal_hand_l: float = 0.0
var _bal_hand_r: float = 0.0

# Last applied totals (read-only inspection).
var _last_abd_l: float = 0.0
var _last_abd_r: float = 0.0
var _last_pitch_l: float = 0.0
var _last_pitch_r: float = 0.0
var _last_chest_yaw: float = 0.0


func update(delta: float) -> void:
	if is_finite(delta) and delta > 0.0:
		_pending_dt += minf(delta, 0.25)


func reset() -> void:
	_pending_dt = 0.0
	_ik_abd_l = 0.0
	_ik_abd_r = 0.0
	_ik_pitch_l = 0.0
	_ik_pitch_r = 0.0
	_ik_elbow_l = 0.0
	_ik_elbow_r = 0.0
	_ik_hand_l = 0.0
	_ik_hand_r = 0.0
	_ik_sh_l = 0.0
	_ik_sh_r = 0.0
	_ik_chest_yaw = 0.0
	_bal_abd_l = 0.0
	_bal_abd_r = 0.0
	_bal_pitch_l = 0.0
	_bal_pitch_r = 0.0
	_bal_elbow_l = 0.0
	_bal_elbow_r = 0.0
	_bal_hand_l = 0.0
	_bal_hand_r = 0.0
	_last_abd_l = 0.0
	_last_abd_r = 0.0
	_last_pitch_l = 0.0
	_last_pitch_r = 0.0
	_last_chest_yaw = 0.0


func apply_sync(skeleton: Skeleton3D, params: Dictionary, instant: bool = false) -> void:
	if skeleton == null:
		return
	_ensure_bone_indices(skeleton)
	if _idx_hips < 0 or _idx_foot_l < 0 or _idx_foot_r < 0:
		return

	var hips_pos: Vector3 = skeleton.get_bone_global_pose(_idx_hips).origin
	var foot_l_pos: Vector3 = skeleton.get_bone_global_pose(_idx_foot_l).origin
	var foot_r_pos: Vector3 = skeleton.get_bone_global_pose(_idx_foot_r).origin
	if not _is_finite_v3(hips_pos) or not _is_finite_v3(foot_l_pos) or not _is_finite_v3(foot_r_pos):
		return

	var ik_active: bool = bool(params.get("ik_active", false))
	var ik_foot: StringName = params.get("ik_foot", &"") as StringName
	var ik_weight: float = clampf(float(params.get("ik_weight", 0.0)), 0.0, 1.0)
	var pre_ik_foot_pos: Vector3 = params.get("pre_ik_foot_pos", Vector3.ZERO) as Vector3
	var lean_rad: Vector2 = params.get("lean_rad", Vector2.ZERO) as Vector2
	var lateral_ratio: float = clampf(float(params.get("lateral_ratio", 0.0)), -1.0, 1.0)
	var speed_ratio: float = clampf(float(params.get("speed_ratio", 0.0)), 0.0, 1.0)
	var is_moving: bool = bool(params.get("is_moving", false))

	if not is_finite(lean_rad.x):
		lean_rad.x = 0.0
	if not is_finite(lean_rad.y):
		lean_rad.y = 0.0

	# 1. Compute Foot-IK reactive counterbalance targets.
	var t_ik_abd_l: float = 0.0
	var t_ik_abd_r: float = 0.0
	var t_ik_pitch_l: float = 0.0
	var t_ik_pitch_r: float = 0.0
	var t_ik_elbow_l: float = 0.0
	var t_ik_elbow_r: float = 0.0
	var t_ik_hand_l: float = 0.0
	var t_ik_hand_r: float = 0.0
	var t_ik_sh_l: float = 0.0
	var t_ik_sh_r: float = 0.0
	var t_ik_chest_yaw: float = 0.0

	if ik_active and ik_weight > 0.001 and (ik_foot == SIDE_LEFT or ik_foot == SIDE_RIGHT):
		var post_ik_foot: Vector3 = foot_l_pos if ik_foot == SIDE_LEFT else foot_r_pos
		var ik_delta: Vector3 = Vector3.ZERO
		if _is_finite_v3(pre_ik_foot_pos):
			ik_delta = post_ik_foot - pre_ik_foot_pos

		var reach_z: float = post_ik_foot.z - hips_pos.z
		var reach_x: float = post_ik_foot.x - hips_pos.x
		var foot_lift: float = maxf(0.0, post_ik_foot.y - MIN_FOOT_LIFT_BASE_Y)

		var fwd_drive: float = clampf(maxf(0.0, reach_z - 0.10) * 1.45 + maxf(0.0, ik_delta.z) * 2.2, 0.0, 1.0)
		var back_drive: float = clampf(maxf(0.0, -reach_z - 0.12) * 1.2 + maxf(0.0, -ik_delta.z) * 1.8, 0.0, 1.0)
		var signed_drive: float = fwd_drive - back_drive * 0.7

		var opp_pitch: float = signed_drive * IK_OPP_PITCH_MAX_RAD
		var same_pitch: float = opp_pitch * IK_SAME_PITCH_SHARE

		var reach_abd_factor: float = clampf(foot_lift * 1.4 + absf(reach_x) * 0.6, 0.0, 0.55)
		var opp_reach_abd: float = (reach_abd_factor / 0.55) * IK_OPP_ABD_MAX_RAD
		var same_reach_abd: float = opp_reach_abd * IK_SAME_ABD_SHARE

		var high_ramp: float = clampf((foot_lift - HIGH_LIFT_START_M) / maxf(0.01, HIGH_LIFT_FULL_RAMP_M - HIGH_LIFT_START_M), 0.0, 1.0)
		var high_ratio: float = clampf((foot_lift - HIGH_LIFT_START_M) / HIGH_LIFT_SPAN_M, 0.0, 1.0)
		var high_abd: float = high_ramp * lerpf(HIGH_ABD_MIN_RAD, HIGH_ABD_MAX_RAD, high_ratio)
		var high_pitch_lift: float = -HIGH_LIFT_PITCH_MAX_RAD * high_ramp * high_ratio

		var opp_abd: float = opp_reach_abd + high_abd
		var same_abd: float = same_reach_abd + high_abd
		opp_pitch += high_pitch_lift
		same_pitch += high_pitch_lift * 0.75

		var opp_elbow: float = (fwd_drive * 0.7 + high_ratio * 0.3) * IK_ELBOW_OPEN_MAX_RAD
		var same_elbow: float = (-fwd_drive * 0.35 + high_ratio * 0.25) * IK_ELBOW_OPEN_MAX_RAD
		var opp_hand: float = (fwd_drive * 0.6 + high_ratio * 0.4) * IK_HAND_EXTEND_MAX_RAD
		var same_hand: float = (high_ratio * 0.3) * IK_HAND_EXTEND_MAX_RAD
		var opp_sh: float = opp_pitch * IK_SHOULDER_FOLLOW_SHARE
		var same_sh: float = same_pitch * IK_SHOULDER_FOLLOW_SHARE

		# Counter-yaw turns opposite shoulder back (+Y rotates .L back / .R forward).
		var opp_yaw_sign: float = 1.0 if ik_foot == SIDE_RIGHT else -1.0
		t_ik_chest_yaw = opp_yaw_sign * signed_drive * IK_CHEST_YAW_MAX_RAD * ik_weight

		if ik_foot == SIDE_RIGHT:
			t_ik_abd_l = opp_abd * ik_weight
			t_ik_abd_r = same_abd * ik_weight
			t_ik_pitch_l = opp_pitch * ik_weight
			t_ik_pitch_r = same_pitch * ik_weight
			t_ik_elbow_l = opp_elbow * ik_weight
			t_ik_elbow_r = same_elbow * ik_weight
			t_ik_hand_l = opp_hand * ik_weight
			t_ik_hand_r = same_hand * ik_weight
			t_ik_sh_l = opp_sh * ik_weight
			t_ik_sh_r = same_sh * ik_weight
		else:
			t_ik_abd_r = opp_abd * ik_weight
			t_ik_abd_l = same_abd * ik_weight
			t_ik_pitch_r = opp_pitch * ik_weight
			t_ik_pitch_l = same_pitch * ik_weight
			t_ik_elbow_r = opp_elbow * ik_weight
			t_ik_elbow_l = same_elbow * ik_weight
			t_ik_hand_r = opp_hand * ik_weight
			t_ik_hand_l = same_hand * ik_weight
			t_ik_sh_r = opp_sh * ik_weight
			t_ik_sh_l = same_sh * ik_weight

	# 2. Compute live locomotion foot-differential + cut/turn + strafe guard targets.
	var foot_z_diff: float = (foot_l_pos.z - hips_pos.z) - (foot_r_pos.z - hips_pos.z)
	var foot_y_diff: float = foot_l_pos.y - foot_r_pos.y
	var diff_gain: float = 1.0 if is_moving else 0.25
	var diff_pitch_l: float = clampf((foot_z_diff * 0.22 + foot_y_diff * 0.12) * diff_gain, -DIFF_PITCH_MAX_RAD, DIFF_PITCH_MAX_RAD)
	var diff_pitch_r: float = -diff_pitch_l
	var diff_elbow_l: float = clampf(foot_z_diff * 0.16 * diff_gain, -DIFF_ELBOW_MAX_RAD, DIFF_ELBOW_MAX_RAD)
	var diff_elbow_r: float = -diff_elbow_l
	var diff_hand_l: float = clampf(foot_z_diff * 0.12 * diff_gain, -DIFF_HAND_MAX_RAD, DIFF_HAND_MAX_RAD)
	var diff_hand_r: float = -diff_hand_l

	# Sharp cut / turn balance: cutting right (lean_rad.y > 0) flares .L (outside) and tucks .R (inside).
	var cut_ratio: float = clampf(lean_rad.y / LEAN_ROLL_NORM_RAD, -1.0, 1.0)
	var cut_abd_l: float = maxf(0.0, cut_ratio) * CUT_OUTSIDE_ABD_MAX_RAD - maxf(0.0, -cut_ratio) * CUT_INSIDE_TUCK_MAX_RAD
	var cut_abd_r: float = maxf(0.0, -cut_ratio) * CUT_OUTSIDE_ABD_MAX_RAD - maxf(0.0, cut_ratio) * CUT_INSIDE_TUCK_MAX_RAD

	# CloseControl lateral strafe guard.
	var strafe_w: float = 0.0
	if is_moving and absf(lateral_ratio) > STRAFE_THRESHOLD:
		strafe_w = clampf((absf(lateral_ratio) - STRAFE_THRESHOLD) / (1.0 - STRAFE_THRESHOLD), 0.0, 1.0)
		strafe_w *= (1.0 - clampf(speed_ratio * 0.45, 0.0, 0.35))
	var strafe_abd: float = strafe_w * STRAFE_ABD_MAX_RAD
	var strafe_elbow: float = -strafe_w * STRAFE_ELBOW_STEADY_RAD

	var t_bal_abd_l: float = cut_abd_l + strafe_abd
	var t_bal_abd_r: float = cut_abd_r + strafe_abd
	var t_bal_pitch_l: float = diff_pitch_l
	var t_bal_pitch_r: float = diff_pitch_r
	var t_bal_elbow_l: float = diff_elbow_l + strafe_elbow
	var t_bal_elbow_r: float = diff_elbow_r + strafe_elbow
	var t_bal_hand_l: float = diff_hand_l
	var t_bal_hand_r: float = diff_hand_r

	# 3. Exponential temporal smoothing.
	var dt: float = _pending_dt
	_pending_dt = 0.0
	if instant:
		_ik_abd_l = t_ik_abd_l
		_ik_abd_r = t_ik_abd_r
		_ik_pitch_l = t_ik_pitch_l
		_ik_pitch_r = t_ik_pitch_r
		_ik_elbow_l = t_ik_elbow_l
		_ik_elbow_r = t_ik_elbow_r
		_ik_hand_l = t_ik_hand_l
		_ik_hand_r = t_ik_hand_r
		_ik_sh_l = t_ik_sh_l
		_ik_sh_r = t_ik_sh_r
		_ik_chest_yaw = t_ik_chest_yaw
		_bal_abd_l = t_bal_abd_l
		_bal_abd_r = t_bal_abd_r
		_bal_pitch_l = t_bal_pitch_l
		_bal_pitch_r = t_bal_pitch_r
		_bal_elbow_l = t_bal_elbow_l
		_bal_elbow_r = t_bal_elbow_r
		_bal_hand_l = t_bal_hand_l
		_bal_hand_r = t_bal_hand_r
	elif dt > 0.0:
		var w_ik: float = 1.0 - exp(-IK_SMOOTH_RATE * dt)
		var w_bal: float = 1.0 - exp(-BALANCE_SMOOTH_RATE * dt)
		_ik_abd_l = lerpf(_ik_abd_l, t_ik_abd_l, w_ik)
		_ik_abd_r = lerpf(_ik_abd_r, t_ik_abd_r, w_ik)
		_ik_pitch_l = lerpf(_ik_pitch_l, t_ik_pitch_l, w_ik)
		_ik_pitch_r = lerpf(_ik_pitch_r, t_ik_pitch_r, w_ik)
		_ik_elbow_l = lerpf(_ik_elbow_l, t_ik_elbow_l, w_ik)
		_ik_elbow_r = lerpf(_ik_elbow_r, t_ik_elbow_r, w_ik)
		_ik_hand_l = lerpf(_ik_hand_l, t_ik_hand_l, w_ik)
		_ik_hand_r = lerpf(_ik_hand_r, t_ik_hand_r, w_ik)
		_ik_sh_l = lerpf(_ik_sh_l, t_ik_sh_l, w_ik)
		_ik_sh_r = lerpf(_ik_sh_r, t_ik_sh_r, w_ik)
		_ik_chest_yaw = lerpf(_ik_chest_yaw, t_ik_chest_yaw, w_ik)
		_bal_abd_l = lerpf(_bal_abd_l, t_bal_abd_l, w_bal)
		_bal_abd_r = lerpf(_bal_abd_r, t_bal_abd_r, w_bal)
		_bal_pitch_l = lerpf(_bal_pitch_l, t_bal_pitch_l, w_bal)
		_bal_pitch_r = lerpf(_bal_pitch_r, t_bal_pitch_r, w_bal)
		_bal_elbow_l = lerpf(_bal_elbow_l, t_bal_elbow_l, w_bal)
		_bal_elbow_r = lerpf(_bal_elbow_r, t_bal_elbow_r, w_bal)
		_bal_hand_l = lerpf(_bal_hand_l, t_bal_hand_l, w_bal)
		_bal_hand_r = lerpf(_bal_hand_r, t_bal_hand_r, w_bal)

	# 4. Combine & clamp final additive deltas.
	var total_abd_l: float = clampf(_ik_abd_l + _bal_abd_l, -TOTAL_ABD_CLAMP_RAD, TOTAL_ABD_CLAMP_RAD)
	var total_abd_r: float = clampf(_ik_abd_r + _bal_abd_r, -TOTAL_ABD_CLAMP_RAD, TOTAL_ABD_CLAMP_RAD)
	var total_pitch_l: float = clampf(_ik_pitch_l + _bal_pitch_l, -TOTAL_PITCH_CLAMP_RAD, TOTAL_PITCH_CLAMP_RAD)
	var total_pitch_r: float = clampf(_ik_pitch_r + _bal_pitch_r, -TOTAL_PITCH_CLAMP_RAD, TOTAL_PITCH_CLAMP_RAD)
	var total_elbow_l: float = clampf(_ik_elbow_l + _bal_elbow_l, -TOTAL_ELBOW_CLAMP_RAD, TOTAL_ELBOW_CLAMP_RAD)
	var total_elbow_r: float = clampf(_ik_elbow_r + _bal_elbow_r, -TOTAL_ELBOW_CLAMP_RAD, TOTAL_ELBOW_CLAMP_RAD)
	var total_hand_l: float = clampf(_ik_hand_l + _bal_hand_l, -TOTAL_HAND_CLAMP_RAD, TOTAL_HAND_CLAMP_RAD)
	var total_hand_r: float = clampf(_ik_hand_r + _bal_hand_r, -TOTAL_HAND_CLAMP_RAD, TOTAL_HAND_CLAMP_RAD)
	var total_sh_l: float = clampf(_ik_sh_l, -0.20, 0.20)
	var total_sh_r: float = clampf(_ik_sh_r, -0.20, 0.20)
	var total_chest_yaw: float = clampf(_ik_chest_yaw, -IK_CHEST_YAW_MAX_RAD, IK_CHEST_YAW_MAX_RAD)

	# Prevent high-lift abduction from stacking onto an already-raised arm (e.g. SideVolley) and spiking overhead.
	total_abd_l = _clamp_abduction_below_shoulder(skeleton, _idx_ua_l, _idx_la_l, total_abd_l)
	total_abd_r = _clamp_abduction_below_shoulder(skeleton, _idx_ua_r, _idx_la_r, total_abd_r)

	_last_abd_l = total_abd_l
	_last_abd_r = total_abd_r
	_last_pitch_l = total_pitch_l
	_last_pitch_r = total_pitch_r
	_last_chest_yaw = total_chest_yaw

	# 5. Apply additive global-space rotations in parent-to-child order using Godot 4 total-local pose convention.
	if absf(total_chest_yaw) > 1e-5:
		_apply_additive_global_rot(skeleton, _idx_chest, Quaternion(Vector3.UP, total_chest_yaw))
	if absf(total_sh_l) > 1e-5:
		_apply_additive_global_rot(skeleton, _idx_sh_l, Quaternion(Vector3.RIGHT, total_sh_l))
	if absf(total_sh_r) > 1e-5:
		_apply_additive_global_rot(skeleton, _idx_sh_r, Quaternion(Vector3.RIGHT, total_sh_r))

	# .L abduction flares toward +X (+Z rotation); .R abduction flares toward -X (-Z rotation).
	if absf(total_pitch_l) > 1e-5 or absf(total_abd_l) > 1e-5:
		var q_ua_l := (Quaternion(Vector3.BACK, total_abd_l) * Quaternion(Vector3.RIGHT, total_pitch_l)).normalized()
		_apply_additive_global_rot(skeleton, _idx_ua_l, q_ua_l)
	if absf(total_pitch_r) > 1e-5 or absf(total_abd_r) > 1e-5:
		var q_ua_r := (Quaternion(Vector3.BACK, -total_abd_r) * Quaternion(Vector3.RIGHT, total_pitch_r)).normalized()
		_apply_additive_global_rot(skeleton, _idx_ua_r, q_ua_r)

	if absf(total_elbow_l) > 1e-5:
		_apply_additive_global_rot(skeleton, _idx_la_l, Quaternion(Vector3.RIGHT, total_elbow_l))
	if absf(total_elbow_r) > 1e-5:
		_apply_additive_global_rot(skeleton, _idx_la_r, Quaternion(Vector3.RIGHT, total_elbow_r))
	if absf(total_hand_l) > 1e-5:
		_apply_additive_global_rot(skeleton, _idx_ha_l, Quaternion(Vector3.RIGHT, total_hand_l))
	if absf(total_hand_r) > 1e-5:
		_apply_additive_global_rot(skeleton, _idx_ha_r, Quaternion(Vector3.RIGHT, total_hand_r))


func _ensure_bone_indices(skeleton: Skeleton3D) -> void:
	if _bone_cache_skel == skeleton:
		return
	_bone_cache_skel = skeleton
	_idx_hips = skeleton.find_bone("Hips")
	_idx_chest = skeleton.find_bone("Chest")
	_idx_foot_l = skeleton.find_bone("Foot.L")
	_idx_foot_r = skeleton.find_bone("Foot.R")
	_idx_sh_l = skeleton.find_bone("Shoulder.L")
	_idx_sh_r = skeleton.find_bone("Shoulder.R")
	_idx_ua_l = skeleton.find_bone("UpperArm.L")
	_idx_ua_r = skeleton.find_bone("UpperArm.R")
	_idx_la_l = skeleton.find_bone("LowerArm.L")
	_idx_la_r = skeleton.find_bone("LowerArm.R")
	_idx_ha_l = skeleton.find_bone("Hand.L")
	_idx_ha_r = skeleton.find_bone("Hand.R")


func _clamp_abduction_below_shoulder(skeleton: Skeleton3D, ua_idx: int, la_idx: int, abd_rad: float) -> float:
	if abd_rad <= 0.0 or ua_idx < 0 or la_idx < 0:
		return abd_rad
	var arm_vec: Vector3 = skeleton.get_bone_global_pose(la_idx).origin - skeleton.get_bone_global_pose(ua_idx).origin
	if not _is_finite_v3(arm_vec) or arm_vec.length_squared() < 1e-6:
		return abd_rad
	var cur_elev_rad: float = asin(clampf(arm_vec.normalized().y, -1.0, 1.0))
	var max_extra_abd: float = maxf(0.0, MAX_ARM_ELEV_RAD - cur_elev_rad)
	return minf(abd_rad, max_extra_abd)


func _apply_additive_global_rot(skeleton: Skeleton3D, bone_idx: int, q_delta: Quaternion) -> void:
	if bone_idx < 0:
		return
	var parent_idx: int = skeleton.get_bone_parent(bone_idx)
	var parent_q: Quaternion = Quaternion.IDENTITY
	if parent_idx >= 0:
		parent_q = skeleton.get_bone_global_pose(parent_idx).basis.get_rotation_quaternion()
	var cur_global_q: Quaternion = skeleton.get_bone_global_pose(bone_idx).basis.get_rotation_quaternion()
	var new_local_q: Quaternion = (parent_q.inverse() * q_delta * cur_global_q).normalized()
	skeleton.set_bone_pose_rotation(bone_idx, new_local_q)


func _is_finite_v3(v: Vector3) -> bool:
	return is_finite(v.x) and is_finite(v.y) and is_finite(v.z)


func get_last_abduction_l() -> float:
	return _last_abd_l


func get_last_abduction_r() -> float:
	return _last_abd_r


func get_last_pitch_l() -> float:
	return _last_pitch_l


func get_last_pitch_r() -> float:
	return _last_pitch_r


func get_last_chest_yaw_delta() -> float:
	return _last_chest_yaw
