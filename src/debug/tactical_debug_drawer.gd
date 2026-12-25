extends Node3D
class_name TacticalDebugDrawer

enum DebugLevel {
	OFF,
	TACTICAL,
	FULL_VECTORS,
}

const MAX_LABELS: int = 22
const LINE_Y_BASE: float = 0.10
const LINE_Y_HIGH: float = 0.18
const LABEL_HEIGHT: float = 2.45

const COLOR_HOME := Color(0.22, 0.56, 1.0, 1.0)
const COLOR_AWAY := Color(1.0, 0.25, 0.25, 1.0)
const COLOR_HOME_LINE := Color(0.18, 0.72, 1.0, 1.0)
const COLOR_AWAY_LINE := Color(1.0, 0.42, 0.22, 1.0)
const COLOR_BALL_PATH := Color(1.0, 0.92, 0.15, 1.0)
const COLOR_PASS := Color(0.20, 0.95, 0.35, 1.0)
const COLOR_SHOOT := Color(1.0, 0.90, 0.15, 1.0)
const COLOR_DRIBBLE := Color(0.15, 0.90, 1.0, 1.0)
const COLOR_CLEAR := Color(1.0, 0.52, 0.12, 1.0)
const COLOR_VEL_HOME := Color(0.70, 0.90, 1.0, 1.0)
const COLOR_VEL_AWAY := Color(1.0, 0.74, 0.70, 1.0)
const COLOR_GK_TARGET := Color(1.0, 0.22, 0.90, 1.0)

var _ctx: MatchContext = null
var _home_coord: TeamCoordinator = null
var _away_coord: TeamCoordinator = null
var _ball: RigidBody3D = null

var _debug_level: DebugLevel = DebugLevel.OFF
var _mesh_instance: MeshInstance3D = null
var _immediate_mesh: ImmediateMesh = null
var _labels: Array[Label3D] = []

var _seg_pts: Array[Vector3] = []
var _seg_cols: Array[Color] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_immediate_mesh = ImmediateMesh.new()
	_mesh_instance = MeshInstance3D.new()
	_mesh_instance.name = "DebugMesh"
	_mesh_instance.mesh = _immediate_mesh
	_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.no_depth_test = false
	_mesh_instance.material_override = mat
	add_child(_mesh_instance)

	_labels.clear()
	for i: int in range(MAX_LABELS):
		var lbl := Label3D.new()
		lbl.name = "DebugLabel_%d" % i
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.no_depth_test = true
		lbl.font_size = 24
		lbl.pixel_size = 0.012
		lbl.outline_size = 4
		lbl.modulate = Color(1.0, 1.0, 1.0, 0.95)
		lbl.visible = false
		add_child(lbl)
		_labels.append(lbl)


func bind(
	ctx: MatchContext,
	home_coord: TeamCoordinator,
	away_coord: TeamCoordinator,
	ball: RigidBody3D
) -> void:
	_ctx = ctx
	_home_coord = home_coord
	_away_coord = away_coord
	_ball = ball


func set_debug_level(level: DebugLevel) -> void:
	_debug_level = level
	if _debug_level == DebugLevel.OFF:
		_clear_all()


func cycle_debug_level() -> DebugLevel:
	var next_idx: int = (int(_debug_level) + 1) % 3
	set_debug_level(next_idx as DebugLevel)
	return _debug_level


func get_debug_level() -> DebugLevel:
	return _debug_level


func get_debug_level_name() -> String:
	match _debug_level:
		DebugLevel.TACTICAL:
			return "TACTICAL"
		DebugLevel.FULL_VECTORS:
			return "FULL"
		_:
			return "OFF"


func _process(_delta: float) -> void:
	if _debug_level == DebugLevel.OFF:
		return
	_redraw()


func _clear_all() -> void:
	if _immediate_mesh != null:
		_immediate_mesh.clear_surfaces()
	for lbl: Label3D in _labels:
		if is_instance_valid(lbl):
			lbl.visible = false


func _add_line(a: Vector3, b: Vector3, col: Color) -> void:
	_seg_pts.append(a)
	_seg_pts.append(b)
	_seg_cols.append(col)
	_seg_cols.append(col)


func _add_cross(center: Vector3, radius: float, col: Color) -> void:
	_add_line(center + Vector3(-radius, 0.0, 0.0), center + Vector3(radius, 0.0, 0.0), col)
	_add_line(center + Vector3(0.0, 0.0, -radius), center + Vector3(0.0, 0.0, radius), col)


func _add_arrow(origin: Vector3, target: Vector3, col: Color) -> void:
	var diff: Vector3 = target - origin
	diff.y = 0.0
	var length: float = diff.length()
	if length < 0.05:
		return
	_add_line(origin, target, col)
	var dir: Vector3 = diff / length
	var head_len: float = clampf(length * 0.25, 0.35, 1.1)
	var left: Vector3 = target - dir.rotated(Vector3.UP, 0.45) * head_len
	var right: Vector3 = target - dir.rotated(Vector3.UP, -0.45) * head_len
	_add_line(target, left, col)
	_add_line(target, right, col)


func _redraw() -> void:
	if _immediate_mesh == null:
		return
	_immediate_mesh.clear_surfaces()
	_seg_pts.clear()
	_seg_cols.clear()

	for lbl: Label3D in _labels:
		if is_instance_valid(lbl):
			lbl.visible = false

	if not is_instance_valid(_ctx):
		return

	_draw_team_tactical(_ctx.get_team_outfield(MatchContext.TeamSide.HOME), _home_coord, COLOR_HOME, COLOR_HOME_LINE)
	_draw_team_tactical(_ctx.get_team_outfield(MatchContext.TeamSide.AWAY), _away_coord, COLOR_AWAY, COLOR_AWAY_LINE)
	_draw_ball_prediction()
	_draw_carrier_intent()

	if _debug_level == DebugLevel.FULL_VECTORS:
		_draw_full_vectors_and_labels()

	if _seg_pts.is_empty():
		return

	_immediate_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	for i: int in range(_seg_pts.size()):
		_immediate_mesh.surface_set_color(_seg_cols[i])
		_immediate_mesh.surface_add_vertex(_seg_pts[i])
	_immediate_mesh.surface_end()


func _draw_team_tactical(
	roster: Array[CharacterBody3D],
	coord: TeamCoordinator,
	col: Color,
	line_col: Color
) -> void:
	if not is_instance_valid(coord):
		return
	var def_sum_x: float = 0.0
	var def_count: int = 0

	for actor: CharacterBody3D in roster:
		if not is_instance_valid(actor):
			continue
		var anchor: Vector3 = coord.get_anchor(actor)
		var a_pt := Vector3(anchor.x, LINE_Y_BASE, anchor.z)
		var p_pt := Vector3(actor.global_position.x, LINE_Y_BASE, actor.global_position.z)
		_add_cross(a_pt, 0.55, col)
		_add_line(p_pt, a_pt, col)
		if coord.get_brain_line(actor) == &"DEF":
			def_sum_x += actor.global_position.x
			def_count += 1

	if def_count > 0:
		var avg_x: float = def_sum_x / float(def_count)
		var half_z: float = maxf(2.0, _ctx.pitch_half_extents.y - 2.0)
		_add_line(Vector3(avg_x, LINE_Y_BASE + 0.02, -half_z), Vector3(avg_x, LINE_Y_BASE + 0.02, half_z), line_col)


func _draw_ball_prediction() -> void:
	var b_pos: Vector3 = _ctx.ball_pos
	var times: Array[float] = [0.25, 0.5, 0.9, 1.4]
	var prev_pt := Vector3(b_pos.x, LINE_Y_HIGH, b_pos.z)
	for t: float in times:
		var fp: Vector3 = _ctx.ball_pos_at(t)
		var cur_pt := Vector3(fp.x, LINE_Y_HIGH, fp.z)
		_add_line(prev_pt, cur_pt, COLOR_BALL_PATH)
		prev_pt = cur_pt
	var rest_pt := Vector3(_ctx.ball_rest_pos.x, LINE_Y_HIGH, _ctx.ball_rest_pos.z)
	_add_line(prev_pt, rest_pt, COLOR_BALL_PATH)
	_add_cross(rest_pt, 0.45, COLOR_BALL_PATH)


func _draw_carrier_intent() -> void:
	var carrier: CharacterBody3D = _ctx.carrier
	if not is_instance_valid(carrier) or not (carrier is OpponentController):
		return
	var opp := carrier as OpponentController
	var dec: Dictionary = opp.get_last_decision()
	if dec.is_empty():
		return
	var action: StringName = dec.get("action", &"") as StringName
	var col: Color = COLOR_DRIBBLE
	match action:
		&"PASS":
			col = COLOR_PASS
		&"SHOOT":
			col = COLOR_SHOOT
		&"CLEAR":
			col = COLOR_CLEAR
		_:
			col = COLOR_DRIBBLE
	var origin := Vector3(carrier.global_position.x, LINE_Y_HIGH, carrier.global_position.z)
	var target_var: Variant = dec.get("target_pos", carrier.global_position)
	var tgt := origin
	if target_var is Vector3:
		var tv: Vector3 = target_var as Vector3
		tgt = Vector3(tv.x, LINE_Y_HIGH, tv.z)
	_add_arrow(origin, tgt, col)


func _draw_full_vectors_and_labels() -> void:
	var label_idx: int = 0
	label_idx = _draw_team_full(_ctx.get_team_outfield(MatchContext.TeamSide.HOME), _home_coord, COLOR_VEL_HOME, COLOR_HOME, label_idx)
	label_idx = _draw_team_full(_ctx.get_team_outfield(MatchContext.TeamSide.AWAY), _away_coord, COLOR_VEL_AWAY, COLOR_AWAY, label_idx)
	label_idx = _draw_gk_full(_ctx.get_team_gk(MatchContext.TeamSide.HOME), COLOR_VEL_HOME, COLOR_HOME, label_idx)
	label_idx = _draw_gk_full(_ctx.get_team_gk(MatchContext.TeamSide.AWAY), COLOR_VEL_AWAY, COLOR_AWAY, label_idx)


func _draw_team_full(
	roster: Array[CharacterBody3D],
	coord: TeamCoordinator,
	vel_col: Color,
	lbl_col: Color,
	start_label_idx: int
) -> int:
	var label_idx: int = start_label_idx
	for actor: CharacterBody3D in roster:
		if not is_instance_valid(actor):
			continue
		var horiz_vel := Vector3(actor.velocity.x, 0.0, actor.velocity.z)
		if horiz_vel.length() >= 0.15:
			var o := Vector3(actor.global_position.x, LINE_Y_BASE + 0.05, actor.global_position.z)
			_add_arrow(o, o + horiz_vel * 0.45, vel_col)

		if label_idx < _labels.size():
			var lbl: Label3D = _labels[label_idx]
			label_idx += 1
			var role_str: String = str(coord.get_role_name(actor)) if is_instance_valid(coord) else ""
			var brain_str: String = str(coord.get_brain_line(actor)) if is_instance_valid(coord) else "MID"
			if actor is OpponentController:
				var opp := actor as OpponentController
				var intent_str: String = str(opp.get_intent_label())
				var text: String = "[%s] %s" % [brain_str, role_str]
				if not intent_str.is_empty():
					text += " / %s" % intent_str
				lbl.text = text
			else:
				lbl.text = "[HUMAN:%s] %s" % [brain_str, role_str]
			lbl.global_position = Vector3(actor.global_position.x, LABEL_HEIGHT, actor.global_position.z)
			lbl.modulate = lbl_col.lerp(Color.WHITE, 0.55)
			lbl.visible = true
	return label_idx


func _draw_gk_full(gk: CharacterBody3D, vel_col: Color, lbl_col: Color, label_idx: int) -> int:
	if not is_instance_valid(gk):
		return label_idx
	var horiz_vel := Vector3(gk.velocity.x, 0.0, gk.velocity.z)
	if horiz_vel.length() >= 0.15:
		var o := Vector3(gk.global_position.x, LINE_Y_BASE + 0.05, gk.global_position.z)
		_add_arrow(o, o + horiz_vel * 0.45, vel_col)

	var state_str: String = "SET_POSITION"
	if gk.has_method("get_gk_state_name"):
		state_str = str(gk.call("get_gk_state_name"))

	if state_str == "INTERCEPT_CATCH" or state_str == "DIVE_LOW" or state_str == "DIVE_HIGH":
		var save_tgt_var: Variant = gk.get("_save_target_pos")
		if save_tgt_var is Vector3:
			var st: Vector3 = save_tgt_var as Vector3
			var marker := Vector3(st.x, LINE_Y_HIGH, st.z)
			var gk_pt := Vector3(gk.global_position.x, LINE_Y_HIGH, gk.global_position.z)
			_add_line(gk_pt, marker, COLOR_GK_TARGET)
			_add_cross(marker, 0.55, COLOR_GK_TARGET)

	if label_idx < _labels.size():
		var lbl: Label3D = _labels[label_idx]
		lbl.text = "[GK] %s" % state_str
		lbl.global_position = Vector3(gk.global_position.x, LABEL_HEIGHT, gk.global_position.z)
		lbl.modulate = lbl_col.lerp(Color(1.0, 0.95, 0.45), 0.55)
		lbl.visible = true
		return label_idx + 1
	return label_idx
