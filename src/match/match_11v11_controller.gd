extends Node
class_name Match11v11Controller

enum MatchState { PLAYING, GOAL_PAUSE }

const PITCH_HALF_EXTENTS := Vector2(52.5, 34.0)
const GOAL_LINE_X: float = 52.5
const PENALTY_BOX_DEPTH: float = 16.5
const PENALTY_BOX_HALF_Z: float = 20.16

const HOME_AI_SLOTS: Array[int] = [0, 1, 2, 3, 4, 5, 6, 7, 9]
const PLAYER_START_SLOT: int = 8
const AWAY_AI_SLOTS: Array[int] = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9]

const HOME_KIT_JERSEY := Color(0.12, 0.34, 0.82, 1.0)
const HOME_KIT_SHORTS := Color(0.92, 0.94, 0.98, 1.0)
const HOME_KIT_SOCKS := Color(0.12, 0.34, 0.82, 1.0)

const AWAY_KIT_JERSEY := Color(0.82, 0.14, 0.16, 1.0)
const AWAY_KIT_SHORTS := Color(0.14, 0.15, 0.18, 1.0)
const AWAY_KIT_SOCKS := Color(0.82, 0.14, 0.16, 1.0)

const PLAYER_VISUAL_SCENE := preload("res://src/visual/player_visual.tscn")
const OPPONENT_SCRIPT := preload("res://src/ai/opponent_controller.gd")

@export var player_path: NodePath
@export var home_gk_path: NodePath
@export var away_gk_path: NodePath
@export var ball_path: NodePath
@export var east_goal_zone_path: NodePath
@export var west_goal_zone_path: NodePath
@export var camera_path: NodePath
@export var score_label_path: NodePath
@export var banner_label_path: NodePath
@export var status_label_path: NodePath

@export var pitch_half_extents: Vector2 = PITCH_HALF_EXTENTS
@export var goal_pause_duration: float = 1.6
@export var kickoff_banner_duration: float = 1.2
@export var save_banner_duration: float = 0.85
@export var home_gk_kickoff_pos: Vector3 = Vector3(-51.0, 0.0, 0.0)
@export var away_gk_kickoff_pos: Vector3 = Vector3(51.0, 0.0, 0.0)
@export var ball_kickoff_pos: Vector3 = Vector3(0.0, 0.20, 0.0)
@export var player_ball_secondary_weight: float = 0.40

var _player: CharacterBody3D = null
var _home_gk: CharacterBody3D = null
var _away_gk: CharacterBody3D = null
var _ball: RigidBody3D = null
var _east_goal_zone: Area3D = null
var _west_goal_zone: Area3D = null
var _camera: Camera3D = null
var _score_label: Label = null
var _banner_label: Label = null
var _status_label: Label = null

var _match_context: MatchContext = null
var _home_coordinator: TeamCoordinator = null
var _away_coordinator: TeamCoordinator = null

var _home_ai_teammates: Array[OpponentController] = []
var _away_ai_players: Array[OpponentController] = []
var _home_outfield: Array[CharacterBody3D] = []
var _away_outfield: Array[CharacterBody3D] = []
var _all_actors: Array[CharacterBody3D] = []

var _player_slot_index: int = PLAYER_START_SLOT
var _camera_mode_index: int = 0
var _is_spawned: bool = false
var _state: MatchState = MatchState.PLAYING
var _home_score: int = 0
var _away_score: int = 0
var _pause_timer: float = 0.0
var _banner_timer: float = 0.0


func _ready() -> void:
	_player = _resolve_node(player_path, "../Player") as CharacterBody3D
	_home_gk = _resolve_node(home_gk_path, "../HomeGK") as CharacterBody3D
	_away_gk = _resolve_node(away_gk_path, "../AwayGK") as CharacterBody3D
	_ball = _resolve_node(ball_path, "../Ball") as RigidBody3D
	_east_goal_zone = _resolve_node(east_goal_zone_path, "../EastGoal/GoalZone") as Area3D
	_west_goal_zone = _resolve_node(west_goal_zone_path, "../WestGoal/GoalZone") as Area3D
	_camera = _resolve_node(camera_path, "../Camera3D") as Camera3D
	_score_label = _resolve_node(score_label_path, "../HUD/ScoreLabel") as Label
	_banner_label = _resolve_node(banner_label_path, "../HUD/BannerLabel") as Label
	_status_label = _resolve_node(status_label_path, "../HUD/StatusLabel") as Label

	_setup_context_and_coordinators()
	_configure_existing_nodes()
	_connect_signals()
	_apply_camera_mode()

	_state = MatchState.PLAYING
	_home_score = 0
	_away_score = 0
	_pause_timer = 0.0
	_update_score_label()
	_update_status_label()
	_show_banner("KICKOFF", kickoff_banner_duration)
	call_deferred("_deferred_spawn_setup")


func _deferred_spawn_setup() -> void:
	if _is_spawned:
		return
	_spawn_ai_teams()
	_wire_pass_targets_and_context()
	_is_spawned = true
	_update_status_label()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_event := event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return
	var code: Key = key_event.physical_keycode if key_event.physical_keycode != KEY_NONE else key_event.keycode
	if code == KEY_TAB:
		switch_to_nearest_teammate()
		var vp: Viewport = get_viewport()
		if vp != null:
			vp.set_input_as_handled()
	elif code == KEY_C:
		toggle_camera_mode()
		var vp: Viewport = get_viewport()
		if vp != null:
			vp.set_input_as_handled()


func _physics_process(delta: float) -> void:
	if not _is_spawned:
		return
	if Input.is_action_just_pressed("reset"):
		reset_match()
		return

	_update_player_nearest_opponent()
	_update_status_label()

	if _state == MatchState.GOAL_PAUSE:
		_pause_timer -= delta
		if _pause_timer <= 0.0:
			reset_for_kickoff()
	elif _banner_timer > 0.0:
		_banner_timer -= delta
		if _banner_timer <= 0.0:
			_banner_timer = 0.0
			if _banner_label != null:
				_banner_label.visible = false


func _setup_context_and_coordinators() -> void:
	_match_context = get_node_or_null("MatchContext") as MatchContext
	if _match_context == null:
		_match_context = MatchContext.new()
		_match_context.name = "MatchContext"
		add_child(_match_context)
	_match_context.pitch_half_extents = pitch_half_extents
	if _ball != null:
		var gmz: Variant = _ball.get("goal_mouth_half_z")
		if gmz is float or gmz is int:
			_match_context.goal_mouth_half_z = float(gmz)
		_match_context.set_ball(_ball)

	_home_coordinator = get_node_or_null("HomeCoordinator") as TeamCoordinator
	if _home_coordinator == null:
		_home_coordinator = TeamCoordinator.new()
		_home_coordinator.name = "HomeCoordinator"
		add_child(_home_coordinator)
	_home_coordinator.team_side = MatchContext.TeamSide.HOME
	_home_coordinator.formation = FormationData.FormationType.ELEVEN_442
	_home_coordinator.auto_select_formation = false
	_home_coordinator.set_match_context(_match_context)

	_away_coordinator = get_node_or_null("AwayCoordinator") as TeamCoordinator
	if _away_coordinator == null:
		_away_coordinator = TeamCoordinator.new()
		_away_coordinator.name = "AwayCoordinator"
		add_child(_away_coordinator)
	_away_coordinator.team_side = MatchContext.TeamSide.AWAY
	_away_coordinator.formation = FormationData.FormationType.ELEVEN_442
	_away_coordinator.auto_select_formation = false
	_away_coordinator.set_match_context(_match_context)


func _configure_existing_nodes() -> void:
	if _player != null:
		var player_kickoff: Vector3 = _compute_kickoff_pos(MatchContext.TeamSide.HOME, PLAYER_START_SLOT)
		_player.set("pitch_half_extents", pitch_half_extents)
		_player.set("goal_mouth_x", GOAL_LINE_X)
		_player.set("spawn_position", player_kickoff)
		_player.set("spawn_yaw_rad", 0.0)
		_player.position = player_kickoff
		_player.rotation = Vector3.ZERO
		_player.velocity = Vector3.ZERO
		_player.reset_physics_interpolation()
		var pvis: Node = _player.get_node_or_null("PlayerVisual")
		if pvis != null and pvis.has_method("apply_kit_colors"):
			pvis.call("apply_kit_colors", HOME_KIT_JERSEY, HOME_KIT_SHORTS, HOME_KIT_SOCKS)
		if pvis != null and pvis.has_method("bind_ball") and _ball != null:
			pvis.call("bind_ball", _ball)

	if _home_gk != null:
		_home_gk.set("team_side", MatchContext.TeamSide.HOME)
		_home_gk.set("goal_side", -1)
		_home_gk.set("is_home_keeper", true)
		_home_gk.set("goal_line_x", GOAL_LINE_X)
		_home_gk.set("penalty_box_depth", PENALTY_BOX_DEPTH)
		_home_gk.set("penalty_box_half_z", PENALTY_BOX_HALF_Z)
		_home_gk.set("spawn_position", home_gk_kickoff_pos)
		_home_gk.set("spawn_yaw_rad", 0.0)
		_home_gk.position = home_gk_kickoff_pos
		_home_gk.rotation = Vector3.ZERO
		_home_gk.velocity = Vector3.ZERO
		if _home_gk.has_method("set_match_context"):
			_home_gk.call("set_match_context", _match_context)
		_home_gk.reset_physics_interpolation()

	if _away_gk != null:
		_away_gk.set("team_side", MatchContext.TeamSide.AWAY)
		_away_gk.set("goal_side", 1)
		_away_gk.set("is_home_keeper", false)
		_away_gk.set("goal_line_x", GOAL_LINE_X)
		_away_gk.set("penalty_box_depth", PENALTY_BOX_DEPTH)
		_away_gk.set("penalty_box_half_z", PENALTY_BOX_HALF_Z)
		_away_gk.set("spawn_position", away_gk_kickoff_pos)
		_away_gk.set("spawn_yaw_rad", PI)
		_away_gk.position = away_gk_kickoff_pos
		_away_gk.rotation = Vector3(0.0, PI, 0.0)
		_away_gk.velocity = Vector3.ZERO
		if _away_gk.has_method("set_match_context"):
			_away_gk.call("set_match_context", _match_context)
		_away_gk.reset_physics_interpolation()

	if _ball != null:
		_ball.set("spawn_position", ball_kickoff_pos)


func _spawn_ai_teams() -> void:
	var scene_root: Node = get_parent()
	if scene_root == null:
		return

	_home_ai_teammates.clear()
	_away_ai_players.clear()
	_home_outfield.clear()
	_away_outfield.clear()
	_all_actors.clear()

	# Spawn 9 Home AI teammates (slots 0..7 and 9; Human Player holds slot 8 LST).
	for i: int in range(HOME_AI_SLOTS.size()):
		var slot_idx: int = HOME_AI_SLOTS[i]
		var ai: OpponentController = _create_ai_player(
			"HomeAI_%d" % i,
			MatchContext.TeamSide.HOME,
			slot_idx,
			_home_coordinator,
			HOME_KIT_JERSEY,
			HOME_KIT_SHORTS,
			HOME_KIT_SOCKS,
			scene_root
		)
		_home_ai_teammates.append(ai)

	# Register Home outfield in exact slot order 0..9 so TeamCoordinator assigns matching 4-4-2 slots.
	var home_idx: int = 0
	for s: int in range(10):
		if s == PLAYER_START_SLOT:
			if _player != null:
				_home_outfield.append(_player)
				_all_actors.append(_player)
				_match_context.register_player(_player, MatchContext.TeamSide.HOME, false)
		else:
			var home_ai: OpponentController = _home_ai_teammates[home_idx]
			home_idx += 1
			_home_outfield.append(home_ai)
			_all_actors.append(home_ai)
			_match_context.register_player(home_ai, MatchContext.TeamSide.HOME, false)

	if _home_gk != null:
		_all_actors.append(_home_gk)
		_match_context.register_player(_home_gk, MatchContext.TeamSide.HOME, true)

	# Spawn 10 Away AI opponents (slots 0..9).
	for i: int in range(AWAY_AI_SLOTS.size()):
		var slot_idx: int = AWAY_AI_SLOTS[i]
		var ai: OpponentController = _create_ai_player(
			"AwayAI_%d" % i,
			MatchContext.TeamSide.AWAY,
			slot_idx,
			_away_coordinator,
			AWAY_KIT_JERSEY,
			AWAY_KIT_SHORTS,
			AWAY_KIT_SOCKS,
			scene_root
		)
		_away_ai_players.append(ai)
		_away_outfield.append(ai)
		_all_actors.append(ai)
		_match_context.register_player(ai, MatchContext.TeamSide.AWAY, false)

	if _away_gk != null:
		_all_actors.append(_away_gk)
		_match_context.register_player(_away_gk, MatchContext.TeamSide.AWAY, true)


func _create_ai_player(
	node_name: String,
	side: int,
	slot_idx: int,
	coordinator: TeamCoordinator,
	jersey_color: Color,
	shorts_color: Color,
	socks_color: Color,
	scene_root: Node
) -> OpponentController:
	var ai := OPPONENT_SCRIPT.new() as OpponentController
	ai.name = node_name
	ai.collision_layer = 2
	ai.collision_mask = 3
	ai.team_side = side
	ai.formation_slot_index = slot_idx

	var kickoff_pos: Vector3 = _compute_kickoff_pos(side, slot_idx)
	var yaw: float = 0.0 if side < 0 else PI
	ai.spawn_position = kickoff_pos
	ai.spawn_yaw_rad = yaw
	ai.position = kickoff_pos
	ai.rotation = Vector3(0.0, yaw, 0.0)

	var col := CollisionShape3D.new()
	col.name = "CollisionShape3D"
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.8
	col.shape = capsule
	col.position = Vector3(0.0, 0.9, 0.0)
	ai.add_child(col)

	var vis := PLAYER_VISUAL_SCENE.instantiate() as Node3D
	vis.name = "PlayerVisual"
	ai.add_child(vis)

	var bar := MeshInstance3D.new()
	bar.name = "ChargeBar"
	var bar_mesh := BoxMesh.new()
	bar_mesh.size = Vector3(0.18, 1.0, 0.18)
	var bar_mat := StandardMaterial3D.new()
	bar_mat.albedo_color = Color(1.0, 0.92, 0.12, 1.0)
	bar_mat.roughness = 0.5
	bar_mesh.material = bar_mat
	bar.mesh = bar_mesh
	bar.position = Vector3(0.0, 2.55, 0.0)
	bar.visible = false
	ai.add_child(bar)

	scene_root.add_child(ai)

	ai.set_pitch_half_extents(pitch_half_extents)
	ai.set_team_side(side)
	ai.set_home_gk(_home_gk)
	ai.set_away_gk(_away_gk)
	if side == MatchContext.TeamSide.AWAY and _player != null:
		ai.set_player(_player)
	ai.set_ball(_ball)
	ai.set_match_context(_match_context)
	ai.set_team_coordinator(coordinator)

	if _ball != null and _ball.has_method("register_actor"):
		_ball.call("register_actor", ai)

	if vis.has_method("apply_kit_colors"):
		vis.call("apply_kit_colors", jersey_color, shorts_color, socks_color)
	if vis.has_method("bind_ball") and _ball != null:
		vis.call("bind_ball", _ball)

	ai.reset_physics_interpolation()
	return ai


func _wire_pass_targets_and_context() -> void:
	if _player != null and _player.has_method("set_pass_targets"):
		var targets: Array[Node3D] = []
		for mate: OpponentController in _home_ai_teammates:
			targets.append(mate)
		_player.call("set_pass_targets", targets)

	if _match_context != null:
		_match_context.update_context(0.0)
	if _home_coordinator != null:
		_home_coordinator.update_assignments()
	if _away_coordinator != null:
		_away_coordinator.update_assignments()

	_update_player_nearest_opponent()


func _connect_signals() -> void:
	if _ball != null:
		if _ball.has_signal(&"gk_ball_parried"):
			_ball.connect(&"gk_ball_parried", Callable(self, "_on_gk_ball_parried"))
		if _ball.has_signal(&"gk_ball_caught"):
			_ball.connect(&"gk_ball_caught", Callable(self, "_on_gk_ball_caught"))

	if _east_goal_zone != null and _east_goal_zone.has_signal(&"goal_scored"):
		_east_goal_zone.connect(&"goal_scored", Callable(self, "_on_goal_scored"))
	if _west_goal_zone != null and _west_goal_zone.has_signal(&"goal_scored"):
		_west_goal_zone.connect(&"goal_scored", Callable(self, "_on_goal_scored"))


func _compute_kickoff_pos(side: int, slot_idx: int) -> Vector3:
	var pos: Vector3 = FormationData.get_dynamic_anchor(
		side,
		slot_idx,
		FormationData.FormationType.ELEVEN_442,
		Vector3.ZERO,
		false,
		pitch_half_extents
	)
	if side < 0:
		pos.x = minf(pos.x, -2.5)
	else:
		pos.x = maxf(pos.x, 2.5)
	pos.y = 0.0
	return pos


func _update_player_nearest_opponent() -> void:
	if _player == null or _ball == null or not _player.has_method("set_opponent"):
		return
	var ball_pos: Vector3 = _ball.global_position
	var nearest: CharacterBody3D = null
	var best_dist_sq: float = INF
	for opp: OpponentController in _away_ai_players:
		if not is_instance_valid(opp):
			continue
		var dx: float = opp.global_position.x - ball_pos.x
		var dz: float = opp.global_position.z - ball_pos.z
		var d_sq: float = dx * dx + dz * dz
		if d_sq < best_dist_sq:
			best_dist_sq = d_sq
			nearest = opp
	_player.call("set_opponent", nearest)


func _set_all_ai_enabled(enabled: bool) -> void:
	for mate: OpponentController in _home_ai_teammates:
		if is_instance_valid(mate):
			mate.set_ai_enabled(enabled)
	for opp: OpponentController in _away_ai_players:
		if is_instance_valid(opp):
			opp.set_ai_enabled(enabled)
	if _home_gk != null and _home_gk.has_method("set_ai_enabled"):
		_home_gk.call("set_ai_enabled", enabled)
	if _away_gk != null and _away_gk.has_method("set_ai_enabled"):
		_away_gk.call("set_ai_enabled", enabled)


func _on_goal_scored(scoring_side: StringName) -> void:
	if _state != MatchState.PLAYING:
		return

	var banner_text: String = "AWAY SCORES!"
	if scoring_side == &"home":
		_home_score += 1
		banner_text = "HOME SCORES!"
	else:
		_away_score += 1

	_state = MatchState.GOAL_PAUSE
	_pause_timer = maxf(0.0, goal_pause_duration)
	_set_all_ai_enabled(false)
	_update_score_label()
	_show_banner(banner_text, 0.0)


func _on_gk_ball_parried(_keeper: Node3D, _contact_world_pos: Vector3, _deflect_dir: Vector3) -> void:
	if _state == MatchState.PLAYING:
		_show_banner("SAVE!", save_banner_duration)


func _on_gk_ball_caught(_keeper: Node3D, _contact_world_pos: Vector3) -> void:
	if _state == MatchState.PLAYING:
		_show_banner("SAVE!", save_banner_duration)


func switch_to_nearest_teammate() -> bool:
	if _player == null or _ball == null or _home_ai_teammates.is_empty():
		return false

	var ball_pos: Vector3 = _ball.global_position
	var p_dx: float = _player.global_position.x - ball_pos.x
	var p_dz: float = _player.global_position.z - ball_pos.z
	var player_dist_sq: float = p_dx * p_dx + p_dz * p_dz

	var nearest: OpponentController = null
	var best_dist_sq: float = INF
	for mate: OpponentController in _home_ai_teammates:
		if not is_instance_valid(mate):
			continue
		var dx: float = mate.global_position.x - ball_pos.x
		var dz: float = mate.global_position.z - ball_pos.z
		var d_sq: float = dx * dx + dz * dz
		if d_sq < best_dist_sq:
			best_dist_sq = d_sq
			nearest = mate

	if nearest == null or best_dist_sq >= player_dist_sq - 0.001:
		return false

	var tmp_pos: Vector3 = _player.global_position
	var tmp_vel: Vector3 = _player.velocity
	var tmp_yaw: float = _player.rotation.y
	var tmp_slot: int = _player_slot_index

	_player.global_position = nearest.global_position
	_player.velocity = nearest.velocity
	_player.rotation.y = nearest.rotation.y
	_player_slot_index = nearest.formation_slot_index

	nearest.global_position = tmp_pos
	nearest.velocity = tmp_vel
	nearest.rotation.y = tmp_yaw
	nearest.formation_slot_index = tmp_slot

	_player.reset_physics_interpolation()
	nearest.reset_physics_interpolation()
	_update_status_label()
	return true


func toggle_camera_mode() -> void:
	_camera_mode_index = (_camera_mode_index + 1) % 2
	_apply_camera_mode()
	_update_status_label()


func _apply_camera_mode() -> void:
	if _camera == null:
		return
	if _camera_mode_index == 0:
		_camera.set("target", _player)
		_camera.set("secondary_target", _ball)
		_camera.set("secondary_weight", player_ball_secondary_weight)
	else:
		_camera.set("target", _ball)
		_camera.set("secondary_target", null)


func get_camera_mode_name() -> String:
	return "Player + Ball" if _camera_mode_index == 0 else "Ball TV"


func reset_for_kickoff() -> void:
	_state = MatchState.PLAYING
	_pause_timer = 0.0
	_player_slot_index = PLAYER_START_SLOT

	if _player != null and _player.has_method("reset_to_start"):
		_player.call("reset_to_start")
	for i: int in range(_home_ai_teammates.size()):
		var mate: OpponentController = _home_ai_teammates[i]
		if is_instance_valid(mate):
			mate.formation_slot_index = HOME_AI_SLOTS[i]
			mate.reset_to_start()
			mate.set_ai_enabled(true)
	for opp: OpponentController in _away_ai_players:
		if is_instance_valid(opp):
			opp.reset_to_start()
			opp.set_ai_enabled(true)
	if _home_gk != null:
		if _home_gk.has_method("reset_to_start"):
			_home_gk.call("reset_to_start")
		if _home_gk.has_method("set_ai_enabled"):
			_home_gk.call("set_ai_enabled", true)
	if _away_gk != null:
		if _away_gk.has_method("reset_to_start"):
			_away_gk.call("reset_to_start")
		if _away_gk.has_method("set_ai_enabled"):
			_away_gk.call("set_ai_enabled", true)
	if _ball != null and _ball.has_method("request_reset"):
		_ball.call("request_reset")

	if _east_goal_zone != null and _east_goal_zone.has_method("reset_flash"):
		_east_goal_zone.call("reset_flash", true)
	if _west_goal_zone != null and _west_goal_zone.has_method("reset_flash"):
		_west_goal_zone.call("reset_flash", true)

	_update_status_label()
	_show_banner("KICKOFF", kickoff_banner_duration)


func reset_match() -> void:
	_home_score = 0
	_away_score = 0
	reset_for_kickoff()
	_update_score_label()


func get_home_outfield() -> Array[CharacterBody3D]:
	return _home_outfield


func get_away_outfield() -> Array[CharacterBody3D]:
	return _away_outfield


func get_all_actors() -> Array[CharacterBody3D]:
	return _all_actors


func get_match_context() -> MatchContext:
	return _match_context


func get_home_coordinator() -> TeamCoordinator:
	return _home_coordinator


func get_away_coordinator() -> TeamCoordinator:
	return _away_coordinator


func get_home_score() -> int:
	return _home_score


func get_away_score() -> int:
	return _away_score


func get_player_slot_index() -> int:
	return _player_slot_index


func _resolve_node(explicit_path: NodePath, fallback_path: String) -> Node:
	if not explicit_path.is_empty():
		return get_node_or_null(explicit_path)
	return get_node_or_null(fallback_path)


func _update_score_label() -> void:
	if _score_label != null:
		_score_label.text = "Home %d - %d Away" % [_home_score, _away_score]


func _update_status_label() -> void:
	if _status_label == null:
		return
	var poss_text: String = "LOOSE"
	if _match_context != null:
		match _match_context.possession:
			MatchContext.TeamPossession.HOME:
				poss_text = "HOME"
			MatchContext.TeamPossession.AWAY:
				poss_text = "AWAY"
			_:
				poss_text = "LOOSE"
	var slot_name: String = "LST"
	var slots: Array[Dictionary] = FormationData.get_slots(FormationData.FormationType.ELEVEN_442)
	if not slots.is_empty():
		var idx: int = clampi(_player_slot_index, 0, slots.size() - 1)
		slot_name = str(slots[idx].get("slot_name", &"LST"))
	_status_label.text = "4-4-2 | Poss: %s | Cam: %s | Slot: %s" % [poss_text, get_camera_mode_name(), slot_name]


func _show_banner(text: String, duration: float) -> void:
	if _banner_label != null:
		_banner_label.text = text
		_banner_label.visible = true
	_banner_timer = maxf(0.0, duration)
