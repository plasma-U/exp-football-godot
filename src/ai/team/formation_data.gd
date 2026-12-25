extends RefCounted
class_name FormationData

enum FormationType {
	ONE_PLUS_GK,
	FIVE_A_SIDE,
	SEVEN_A_SIDE,
	ELEVEN_442,
	ELEVEN_433,
}


static func get_default_formation_for_count(outfield_count: int) -> FormationType:
	if outfield_count <= 1:
		return FormationType.ONE_PLUS_GK
	if outfield_count <= 4:
		return FormationType.FIVE_A_SIDE
	if outfield_count <= 6:
		return FormationType.SEVEN_A_SIDE
	return FormationType.ELEVEN_442


static func _make_slot(
	slot_name: StringName,
	line: StringName,
	base_x: float,
	base_z: float,
	attack_shift_x: float,
	defend_shift_x: float
) -> Dictionary:
	return {
		"slot_name": slot_name,
		"line": line,
		"base_x": base_x,
		"base_z": base_z,
		"attack_shift_x": attack_shift_x,
		"defend_shift_x": defend_shift_x,
	}


static func get_slots(formation: FormationType) -> Array[Dictionary]:
	match formation:
		FormationType.ONE_PLUS_GK:
			return [
				_make_slot(&"ST", &"FWD", 0.50, 0.00, 0.14, -0.10),
			]
		FormationType.FIVE_A_SIDE:
			return [
				_make_slot(&"CB", &"DEF", 0.24, 0.00, 0.10, -0.08),
				_make_slot(&"LM", &"MID", 0.48, -0.58, 0.12, -0.09),
				_make_slot(&"RM", &"MID", 0.48, 0.58, 0.12, -0.09),
				_make_slot(&"ST", &"FWD", 0.70, 0.00, 0.12, -0.12),
			]
		FormationType.SEVEN_A_SIDE:
			return [
				_make_slot(&"LCB", &"DEF", 0.24, -0.35, 0.09, -0.08),
				_make_slot(&"RCB", &"DEF", 0.24, 0.35, 0.09, -0.08),
				_make_slot(&"LM", &"MID", 0.48, -0.68, 0.12, -0.09),
				_make_slot(&"CM", &"MID", 0.46, 0.00, 0.10, -0.09),
				_make_slot(&"RM", &"MID", 0.48, 0.68, 0.12, -0.09),
				_make_slot(&"ST", &"FWD", 0.72, 0.00, 0.12, -0.12),
			]
		FormationType.ELEVEN_433:
			return [
				_make_slot(&"LB", &"DEF", 0.24, -0.72, 0.14, -0.07),
				_make_slot(&"LCB", &"DEF", 0.20, -0.25, 0.09, -0.06),
				_make_slot(&"RCB", &"DEF", 0.20, 0.25, 0.09, -0.06),
				_make_slot(&"RB", &"DEF", 0.24, 0.72, 0.14, -0.07),
				_make_slot(&"LCM", &"MID", 0.46, -0.36, 0.12, -0.09),
				_make_slot(&"CDM", &"MID", 0.38, 0.00, 0.08, -0.08),
				_make_slot(&"RCM", &"MID", 0.46, 0.36, 0.12, -0.09),
				_make_slot(&"LW", &"FWD", 0.68, -0.72, 0.12, -0.14),
				_make_slot(&"ST", &"FWD", 0.74, 0.00, 0.10, -0.14),
				_make_slot(&"RW", &"FWD", 0.68, 0.72, 0.12, -0.14),
			]
		_:
			# Default 11v11 formation: 4-4-2 (ELEVEN_442).
			return [
				_make_slot(&"LB", &"DEF", 0.24, -0.72, 0.13, -0.07),
				_make_slot(&"LCB", &"DEF", 0.20, -0.25, 0.09, -0.06),
				_make_slot(&"RCB", &"DEF", 0.20, 0.25, 0.09, -0.06),
				_make_slot(&"RB", &"DEF", 0.24, 0.72, 0.13, -0.07),
				_make_slot(&"LM", &"MID", 0.48, -0.78, 0.12, -0.09),
				_make_slot(&"LCM", &"MID", 0.45, -0.24, 0.10, -0.09),
				_make_slot(&"RCM", &"MID", 0.45, 0.24, 0.10, -0.09),
				_make_slot(&"RM", &"MID", 0.48, 0.78, 0.12, -0.09),
				_make_slot(&"LST", &"FWD", 0.70, -0.24, 0.11, -0.14),
				_make_slot(&"RST", &"FWD", 0.70, 0.24, 0.11, -0.14),
			]


static func get_dynamic_anchor(
	side: int,
	slot_index: int,
	formation: FormationType,
	ball_pos: Vector3,
	team_has_ball: bool,
	pitch_half_extents: Vector2
) -> Vector3:
	var slots: Array[Dictionary] = get_slots(formation)
	if slots.is_empty():
		return Vector3.ZERO
	var idx: int = clampi(slot_index, 0, slots.size() - 1)
	var slot: Dictionary = slots[idx]

	var own_goal_x: float = float(side) * pitch_half_extents.x
	var opp_goal_x: float = -float(side) * pitch_half_extents.x
	var pitch_len: float = maxf(1.0, absf(opp_goal_x - own_goal_x))
	var ball_norm_x: float = clampf(absf(ball_pos.x - own_goal_x) / pitch_len, 0.0, 1.0)

	var shift_x: float = float(slot["attack_shift_x"]) if team_has_ball else float(slot["defend_shift_x"])
	var norm_x: float = clampf(float(slot["base_x"]) + shift_x + (ball_norm_x - 0.5) * 0.26, 0.08, 0.92)
	var world_x: float = lerpf(own_goal_x, opp_goal_x, norm_x)

	var z_sign: float = -float(side)
	var width_scale: float = 1.05 if team_has_ball else 0.80
	var base_world_z: float = float(slot["base_z"]) * z_sign * pitch_half_extents.y * width_scale
	var world_z: float = base_world_z + ball_pos.z * 0.28

	var margin: float = 1.6
	var safe_max_x: float = maxf(0.5, pitch_half_extents.x - margin)
	var safe_max_z: float = maxf(0.5, pitch_half_extents.y - margin)
	world_x = clampf(world_x, -safe_max_x, safe_max_x)
	world_z = clampf(world_z, -safe_max_z, safe_max_z)
	return Vector3(world_x, 0.0, world_z)
