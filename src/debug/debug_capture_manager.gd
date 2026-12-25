extends Node
class_name DebugCaptureManager

signal screenshot_captured(png_path: String, json_path: String, tag: String)

const MAX_RECENT_EVENTS: int = 10
const AUTO_CAPTURE_EVENTS: Array[String] = ["shot", "gk_dive", "gk_save", "goal"]

@export var auto_capture_enabled: bool = false
@export var auto_capture_cooldown: float = 1.0

var _match_ctrl: Node = null
var _ctx: MatchContext = null
var _home_coord: TeamCoordinator = null
var _away_coord: TeamCoordinator = null
var _ball: RigidBody3D = null
var _debug_drawer: TacticalDebugDrawer = null

var _recent_events: Array[Dictionary] = []
var _last_auto_capture_msec: int = -100000


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func bind(
	match_ctrl: Node,
	ctx: MatchContext,
	home_coord: TeamCoordinator,
	away_coord: TeamCoordinator,
	ball: RigidBody3D,
	debug_drawer: TacticalDebugDrawer
) -> void:
	_match_ctrl = match_ctrl
	_ctx = ctx
	_home_coord = home_coord
	_away_coord = away_coord
	_ball = ball
	_debug_drawer = debug_drawer


func record_event(event_type: String, detail: String = "") -> void:
	var now_msec: int = Time.get_ticks_msec()
	_recent_events.append({
		"time_ms": now_msec,
		"type": event_type,
		"detail": detail,
	})
	while _recent_events.size() > MAX_RECENT_EVENTS:
		_recent_events.remove_at(0)

	if auto_capture_enabled and AUTO_CAPTURE_EVENTS.has(event_type):
		var elapsed_sec: float = float(now_msec - _last_auto_capture_msec) / 1000.0
		if elapsed_sec >= auto_capture_cooldown:
			_last_auto_capture_msec = now_msec
			capture_snapshot("auto_" + event_type)


func get_recent_events() -> Array[Dictionary]:
	return _recent_events.duplicate(true)


func toggle_auto_capture() -> bool:
	auto_capture_enabled = not auto_capture_enabled
	return auto_capture_enabled


func is_auto_capture_enabled() -> bool:
	return auto_capture_enabled


func capture_snapshot(tag: String = "manual") -> Dictionary:
	var clean_tag: String = _sanitize_tag(tag)
	var dt: Dictionary = Time.get_datetime_dict_from_system()
	var ms: int = Time.get_ticks_msec() % 1000
	var timestamp_str: String = "%04d%02d%02d_%02d%02d%02d_%03d" % [
		int(dt.get("year", 2026)),
		int(dt.get("month", 1)),
		int(dt.get("day", 1)),
		int(dt.get("hour", 0)),
		int(dt.get("minute", 0)),
		int(dt.get("second", 0)),
		ms,
	]
	var out_dir: String = ProjectSettings.globalize_path("res://debug_screenshots")
	DirAccess.make_dir_recursive_absolute(out_dir)

	var base_name: String = "shot_%s_%s" % [timestamp_str, clean_tag]
	var png_path: String = out_dir.path_join(base_name + ".png")
	var json_path: String = out_dir.path_join(base_name + ".json")

	var png_saved: bool = false
	if DisplayServer.get_name() != "headless":
		var vp: Viewport = get_viewport()
		if vp != null:
			var tex: ViewportTexture = vp.get_texture()
			if tex != null:
				var img: Image = tex.get_image()
				if img != null and not img.is_empty():
					if img.save_png(png_path) == OK:
						png_saved = true

	var players_arr: Array[Dictionary] = _collect_players()
	var payload: Dictionary = _build_payload(timestamp_str, clean_tag, players_arr)
	var json_saved: bool = false
	var f: FileAccess = FileAccess.open(json_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(payload, "\t"))
		f.close()
		json_saved = true

	screenshot_captured.emit(png_path, json_path, clean_tag)
	return {
		"png_path": png_path,
		"json_path": json_path,
		"png_saved": png_saved,
		"json_saved": json_saved,
		"player_count": players_arr.size(),
	}


func _sanitize_tag(raw_tag: String) -> String:
	var out: String = ""
	for i: int in range(raw_tag.length()):
		var c: int = raw_tag.unicode_at(i)
		var is_alpha: bool = (c >= 65 and c <= 90) or (c >= 97 and c <= 122)
		var is_digit: bool = c >= 48 and c <= 57
		if is_alpha or is_digit or c == 95 or c == 45:
			out += raw_tag[i]
		elif c == 32:
			out += "_"
	return out if not out.is_empty() else "manual"


func _vec3_to_arr(v: Vector3) -> Array[float]:
	return [snappedf(v.x, 0.001), snappedf(v.y, 0.001), snappedf(v.z, 0.001)]


func _build_payload(timestamp_str: String, clean_tag: String, players_arr: Array[Dictionary]) -> Dictionary:
	var home_score: int = int(_match_ctrl.call("get_home_score")) if (is_instance_valid(_match_ctrl) and _match_ctrl.has_method("get_home_score")) else 0
	var away_score: int = int(_match_ctrl.call("get_away_score")) if (is_instance_valid(_match_ctrl) and _match_ctrl.has_method("get_away_score")) else 0
	var cam_name: String = str(_match_ctrl.call("get_camera_mode_name")) if (is_instance_valid(_match_ctrl) and _match_ctrl.has_method("get_camera_mode_name")) else ""
	var spec_mode: bool = bool(_match_ctrl.call("is_spectator_mode")) if (is_instance_valid(_match_ctrl) and _match_ctrl.has_method("is_spectator_mode")) else false
	var human_slot: int = int(_match_ctrl.call("get_human_slot_index")) if (is_instance_valid(_match_ctrl) and _match_ctrl.has_method("get_human_slot_index")) else -1
	var dbg_name: String = _debug_drawer.get_debug_level_name() if is_instance_valid(_debug_drawer) else "OFF"
	var tree: SceneTree = get_tree()
	var is_paused: bool = tree != null and tree.paused

	var poss_str: String = "LOOSE"
	var carrier_name: String = ""
	var b_pos := Vector3.ZERO
	var b_vel := Vector3.ZERO
	var b_speed: float = 0.0
	var held_by_gk: bool = false
	if is_instance_valid(_ctx):
		match _ctx.possession:
			MatchContext.TeamPossession.HOME:
				poss_str = "HOME"
			MatchContext.TeamPossession.AWAY:
				poss_str = "AWAY"
			_:
				poss_str = "LOOSE"
		if is_instance_valid(_ctx.carrier):
			carrier_name = _ctx.carrier.name
		b_pos = _ctx.ball_pos
		b_vel = _ctx.ball_vel
		b_speed = _ctx.ball_speed
		held_by_gk = _ctx.ball_held_by_gk
	elif is_instance_valid(_ball):
		b_pos = _ball.global_position
		b_vel = _ball.linear_velocity
		b_speed = b_vel.length()

	return {
		"timestamp": timestamp_str,
		"tag": clean_tag,
		"score": {"home": home_score, "away": away_score},
		"time_scale": snappedf(Engine.time_scale, 0.001),
		"paused": is_paused,
		"camera_mode": cam_name,
		"debug_level": dbg_name,
		"spectator_mode": spec_mode,
		"human_slot": human_slot,
		"possession": poss_str,
		"carrier_name": carrier_name,
		"ball": {
			"pos": _vec3_to_arr(b_pos),
			"vel": _vec3_to_arr(b_vel),
			"speed": snappedf(b_speed, 0.001),
			"held_by_gk": held_by_gk,
		},
		"players": players_arr,
		"recent_events": get_recent_events(),
	}


func _collect_players() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not is_instance_valid(_ctx):
		return out
	_append_team_entries(out, _ctx.get_team_outfield(MatchContext.TeamSide.HOME), "HOME", _home_coord)
	_append_team_entries(out, _ctx.get_team_outfield(MatchContext.TeamSide.AWAY), "AWAY", _away_coord)
	_append_gk_entry(out, _ctx.get_team_gk(MatchContext.TeamSide.HOME), "HOME")
	_append_gk_entry(out, _ctx.get_team_gk(MatchContext.TeamSide.AWAY), "AWAY")
	return out


func _append_team_entries(
	out: Array[Dictionary],
	roster: Array[CharacterBody3D],
	team_label: String,
	coord: TeamCoordinator
) -> void:
	for actor: CharacterBody3D in roster:
		if not is_instance_valid(actor):
			continue
		var slot_idx: int = coord.get_slot_index(actor) if is_instance_valid(coord) else 0
		var slot_info: Dictionary = coord.get_slot_info(actor) if is_instance_valid(coord) else {}
		var slot_name: String = str(slot_info.get("slot_name", &""))
		var brain_str: String = str(coord.get_brain_line(actor)) if is_instance_valid(coord) else "MID"
		var role_str: String = str(coord.get_role_name(actor)) if is_instance_valid(coord) else ""
		var state_str: String = "HUMAN"
		var intent_str: String = ""
		if actor is OpponentController:
			var opp := actor as OpponentController
			state_str = str(opp.get_ai_state_name())
			intent_str = str(opp.get_intent_label())
			var bname: String = str(opp.get_brain_name())
			if not bname.is_empty() and bname != "STANDALONE":
				brain_str = bname
		out.append({
			"name": actor.name,
			"team": team_label,
			"is_gk": false,
			"slot_index": slot_idx,
			"slot_name": slot_name,
			"brain": brain_str,
			"role": role_str,
			"state": state_str,
			"intent": intent_str,
			"pos": _vec3_to_arr(actor.global_position),
			"vel": _vec3_to_arr(actor.velocity),
			"yaw_deg": snappedf(rad_to_deg(actor.rotation.y), 0.1),
		})


func _append_gk_entry(out: Array[Dictionary], gk: CharacterBody3D, team_label: String) -> void:
	if not is_instance_valid(gk):
		return
	var state_str: String = "SET_POSITION"
	if gk.has_method("get_gk_state_name"):
		state_str = str(gk.call("get_gk_state_name"))
	out.append({
		"name": gk.name,
		"team": team_label,
		"is_gk": true,
		"slot_index": -1,
		"slot_name": "GK",
		"brain": "GK",
		"role": "GK",
		"state": state_str,
		"intent": state_str,
		"pos": _vec3_to_arr(gk.global_position),
		"vel": _vec3_to_arr(gk.velocity),
		"yaw_deg": snappedf(rad_to_deg(gk.rotation.y), 0.1),
	})
