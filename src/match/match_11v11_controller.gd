extends Node
class_name Match11v11Controller

enum MatchState { PLAYING, GOAL_PAUSE }

const PITCH_HALF_EXTENTS := Vector2(52.5, 34.0)
const GOAL_LINE_X: float = 52.5
const PENALTY_BOX_DEPTH: float = 16.5
const PENALTY_BOX_HALF_Z: float = 20.16

const PLAYER_START_SLOT: int = 8
const AWAY_AI_SLOTS: Array[int] = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9]
const PARK_POSITION := Vector3(0.0, -20.0, 0.0)
const PASS_AUTO_SWITCH_WINDOW: float = 2.2
const TIME_SCALES: Array[float] = [1.0, 0.5, 0.25, 2.0]
const TIME_SCALE_ORDERED: Array[float] = [0.25, 0.5, 1.0, 2.0]

const HOME_KIT_JERSEY := Color(0.12, 0.34, 0.82, 1.0)
const HOME_KIT_SHORTS := Color(0.92, 0.94, 0.98, 1.0)
const HOME_KIT_SOCKS := Color(0.12, 0.34, 0.82, 1.0)

const AWAY_KIT_JERSEY := Color(0.82, 0.14, 0.16, 1.0)
const AWAY_KIT_SHORTS := Color(0.14, 0.15, 0.18, 1.0)
const AWAY_KIT_SOCKS := Color(0.82, 0.14, 0.16, 1.0)

const PLAYER_VISUAL_SCENE := preload("res://src/visual/player_visual.tscn")
const OPPONENT_SCRIPT := preload("res://src/ai/opponent_controller.gd")
const DEBUG_DRAWER_SCRIPT := preload("res://src/debug/tactical_debug_drawer.gd")
const DEBUG_CAPTURE_SCRIPT := preload("res://src/debug/debug_capture_manager.gd")

@export var player_path: NodePath
@export var home_gk_path: NodePath
@export var away_gk_path: NodePath
@export var ball_path: NodePath
@export var east_goal_zone_path: NodePath
@export var west_goal_zone_path: NodePath
@export var camera_path: NodePath
@export var aim_reticle_path: NodePath
@export var score_label_path: NodePath
@export var banner_label_path: NodePath
@export var status_label_path: NodePath
@export var telemetry_panel_path: NodePath
@export var telemetry_label_path: NodePath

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
var _aim_reticle: Node3D = null
var _score_label: Label = null
var _banner_label: Label = null
var _status_label: Label = null
var _telemetry_panel: Control = null
var _telemetry_label: Label = null

var _match_context: MatchContext = null
var _home_coordinator: TeamCoordinator = null
var _away_coordinator: TeamCoordinator = null
var _debug_drawer: TacticalDebugDrawer = null
var _capture_manager: DebugCaptureManager = null

var _home_ai_pool: Array[OpponentController] = []
var _away_ai_players: Array[OpponentController] = []
var _home_outfield: Array[CharacterBody3D] = []
var _away_outfield: Array[CharacterBody3D] = []
var _all_actors: Array[CharacterBody3D] = []

var _human_slot_index: int = PLAYER_START_SLOT
var _auto_switch_on_pass: bool = true
var _human_passed_timer: float = 0.0
var _camera_mode_index: int = 0
var _time_scale_index: int = 0
var _is_spawned: bool = false
var _state: MatchState = MatchState.PLAYING
var _home_score: int = 0
var _away_score: int = 0
var _pause_timer: float = 0.0
var _banner_timer: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_player = _resolve_node(player_path, "../Player") as CharacterBody3D
	_home_gk = _resolve_node(home_gk_path, "../HomeGK") as CharacterBody3D
	_away_gk = _resolve_node(away_gk_path, "../AwayGK") as CharacterBody3D
	_ball = _resolve_node(ball_path, "../Ball") as RigidBody3D
	_east_goal_zone = _resolve_node(east_goal_zone_path, "../EastGoal/GoalZone") as Area3D
	_west_goal_zone = _resolve_node(west_goal_zone_path, "../WestGoal/GoalZone") as Area3D
	_camera = _resolve_node(camera_path, "../Camera3D") as Camera3D
	_aim_reticle = _resolve_node(aim_reticle_path, "../AimReticle") as Node3D
	_score_label = _resolve_node(score_label_path, "../HUD/ScoreLabel") as Label
	_banner_label = _resolve_node(banner_label_path, "../HUD/BannerLabel") as Label
	_status_label = _resolve_node(status_label_path, "../HUD/StatusLabel") as Label
	_telemetry_panel = _resolve_node(telemetry_panel_path, "../HUD/TelemetryPanel") as Control
	_telemetry_label = _resolve_node(telemetry_label_path, "../HUD/TelemetryPanel/TelemetryLabel") as Label

	_setup_context_and_coordinators()
	_setup_debug_tools()
	_configure_existing_nodes()
	_connect_signals()
	if _camera != null and _ball != null and _camera.has_method("set_ball_target"):
		_camera.call("set_ball_target", _ball)
	_apply_camera_mode()

	_state = MatchState.PLAYING
	_home_score = 0
	_away_score = 0
	_pause_timer = 0.0
	_update_score_label()
	_update_status_label()
	_show_banner("KICKOFF", kickoff_banner_duration)
	call_deferred("_deferred_spawn_setup")


func _exit_tree() -> void:
	Engine.time_scale = 1.0
	var tree: SceneTree = get_tree()
	if tree != null:
		tree.paused = false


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
	var handled: bool = false
	if code == KEY_TAB:
		switch_to_nearest_teammate()
		handled = true
	elif code == KEY_F:
		switch_directional()
		handled = true
	elif code == KEY_V or code == KEY_F4:
		toggle_spectator_mode()
		handled = true
	elif code == KEY_C:
		toggle_camera_mode()
		handled = true
	elif code >= KEY_1 and code <= KEY_5:
		set_camera_mode(int(code - KEY_1))
		handled = true
	elif code == KEY_P:
		toggle_pause()
		handled = true
	elif code == KEY_F8:
		cycle_time_scale()
		handled = true
	elif code == KEY_BRACKETLEFT:
		_step_time_scale(-1)
		handled = true
	elif code == KEY_BRACKETRIGHT:
		_step_time_scale(1)
		handled = true
	elif code == KEY_F3:
		cycle_debug_level()
		handled = true
	elif code == KEY_F12:
		capture_debug_snapshot("manual")
		handled = true
	elif code == KEY_F10:
		toggle_auto_capture()
		handled = true
	if handled:
		var vp: Viewport = get_viewport()
		if vp != null:
			vp.set_input_as_handled()


func _physics_process(delta: float) -> void:
	if not _is_spawned:
		return
	if Input.is_action_just_pressed("reset"):
		reset_match()
		return

	if _camera != null and _match_context != null and _camera.has_method("set_carrier_target"):
		_camera.call("set_carrier_target", _match_context.carrier)
	_update_status_label()
	_update_telemetry_panel()

	if is_match_paused():
		return

	if _human_passed_timer > 0.0:
		_human_passed_timer = maxf(0.0, _human_passed_timer - delta)

	_update_player_nearest_opponent()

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


func _setup_debug_tools() -> void:
	var scene_root: Node = get_parent()
	if scene_root != null:
		_debug_drawer = scene_root.get_node_or_null("TacticalDebugDrawer") as TacticalDebugDrawer
		if _debug_drawer == null:
			_debug_drawer = DEBUG_DRAWER_SCRIPT.new() as TacticalDebugDrawer
			_debug_drawer.name = "TacticalDebugDrawer"
			scene_root.call_deferred("add_child", _debug_drawer)
	_debug_drawer.bind(_match_context, _home_coordinator, _away_coordinator, _ball)

	_capture_manager = get_node_or_null("DebugCaptureManager") as DebugCaptureManager
	if _capture_manager == null:
		_capture_manager = DEBUG_CAPTURE_SCRIPT.new() as DebugCaptureManager
		_capture_manager.name = "DebugCaptureManager"
		add_child(_capture_manager)
	_capture_manager.bind(self, _match_context, _home_coordinator, _away_coordinator, _ball, _debug_drawer)
	if _telemetry_panel != null:
		_telemetry_panel.visible = false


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

	_home_ai_pool.clear()
	_away_ai_players.clear()
	_home_outfield.clear()
	_away_outfield.clear()
	_all_actors.clear()

	# Spawn full 10-slot Home AI pool (0..9, Royal Blue kit).
	for slot_idx: int in range(10):
		var ai: OpponentController = _create_ai_player(
			"HomeAI_%d" % slot_idx,
			MatchContext.TeamSide.HOME,
			slot_idx,
			_home_coordinator,
			HOME_KIT_JERSEY,
			HOME_KIT_SHORTS,
			HOME_KIT_SOCKS,
			scene_root
		)
		_home_ai_pool.append(ai)

	# Register Home outfield in exact slot order 0..9; human takes _human_slot_index.
	_human_slot_index = PLAYER_START_SLOT if _player != null else -1
	for s: int in range(10):
		if s == _human_slot_index and _player != null:
			_park_actor(_home_ai_pool[s])
			_home_outfield.append(_player)
			_match_context.register_player(_player, MatchContext.TeamSide.HOME, false)
		else:
			_home_outfield.append(_home_ai_pool[s])
			_match_context.register_player(_home_ai_pool[s], MatchContext.TeamSide.HOME, false)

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
		_match_context.register_player(ai, MatchContext.TeamSide.AWAY, false)

	if _home_gk != null:
		_match_context.register_player(_home_gk, MatchContext.TeamSide.HOME, true)
	if _away_gk != null:
		_match_context.register_player(_away_gk, MatchContext.TeamSide.AWAY, true)

	_rebuild_active_actor_lists()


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
	if ai.has_signal(&"standing_tackle_started"):
		ai.connect(&"standing_tackle_started", Callable(self, "_on_actor_tackle_started").bind(ai))

	if vis.has_method("apply_kit_colors"):
		vis.call("apply_kit_colors", jersey_color, shorts_color, socks_color)
	if vis.has_method("bind_ball") and _ball != null:
		vis.call("bind_ball", _ball)

	ai.reset_physics_interpolation()
	return ai


func _wire_pass_targets_and_context() -> void:
	_update_player_pass_targets()

	if _match_context != null:
		_match_context.update_context(0.0)
	if _home_coordinator != null:
		_home_coordinator.update_assignments()
	if _away_coordinator != null:
		_away_coordinator.update_assignments()

	_update_player_nearest_opponent()


func _update_player_pass_targets() -> void:
	if _player == null or not _player.has_method("set_pass_targets"):
		return
	var targets: Array[Node3D] = []
	for i: int in range(_home_ai_pool.size()):
		if i == _human_slot_index:
			continue
		var mate: OpponentController = _home_ai_pool[i]
		if is_instance_valid(mate):
			targets.append(mate)
	_player.call("set_pass_targets", targets)


func _rebuild_active_actor_lists() -> void:
	_home_outfield.clear()
	_all_actors.clear()
	for i: int in range(_home_ai_pool.size()):
		if i == _human_slot_index and _player != null:
			_home_outfield.append(_player)
			_all_actors.append(_player)
		elif is_instance_valid(_home_ai_pool[i]):
			_home_outfield.append(_home_ai_pool[i])
			_all_actors.append(_home_ai_pool[i])
	if _home_gk != null:
		_all_actors.append(_home_gk)
	for opp: OpponentController in _away_ai_players:
		if is_instance_valid(opp):
			_all_actors.append(opp)
	if _away_gk != null:
		_all_actors.append(_away_gk)


func _park_actor(actor: CharacterBody3D) -> void:
	if not is_instance_valid(actor):
		return
	if actor is OpponentController:
		(actor as OpponentController).set_ai_enabled(false)
	actor.visible = false
	actor.process_mode = Node.PROCESS_MODE_DISABLED
	actor.velocity = Vector3.ZERO
	actor.global_position = PARK_POSITION
	if _ball != null and _ball.has_method("unregister_actor"):
		_ball.call("unregister_actor", actor)
	actor.reset_physics_interpolation()


func _unpark_actor(actor: CharacterBody3D, pos: Vector3, vel: Vector3, yaw: float) -> void:
	if not is_instance_valid(actor):
		return
	actor.global_position = pos
	actor.velocity = vel
	actor.rotation = Vector3(0.0, yaw, 0.0)
	actor.visible = true
	actor.process_mode = Node.PROCESS_MODE_INHERIT
	if actor is OpponentController:
		(actor as OpponentController).set_ai_enabled(_state == MatchState.PLAYING)
	if _ball != null and _ball.has_method("register_actor"):
		_ball.call("register_actor", actor)
	actor.reset_physics_interpolation()


func _connect_signals() -> void:
	if _ball != null:
		if _ball.has_signal(&"gk_ball_parried"):
			_ball.connect(&"gk_ball_parried", Callable(self, "_on_gk_ball_parried"))
		if _ball.has_signal(&"gk_ball_caught"):
			_ball.connect(&"gk_ball_caught", Callable(self, "_on_gk_ball_caught"))
		if _ball.has_signal(&"actor_kick_executed"):
			_ball.connect(&"actor_kick_executed", Callable(self, "_on_actor_kick_executed"))
		if _ball.has_signal(&"actor_ball_received"):
			_ball.connect(&"actor_ball_received", Callable(self, "_on_actor_ball_touched_raw"))
		if _ball.has_signal(&"actor_dribble_touched"):
			_ball.connect(&"actor_dribble_touched", Callable(self, "_on_actor_ball_touched_raw"))

	if _east_goal_zone != null and _east_goal_zone.has_signal(&"goal_scored"):
		_east_goal_zone.connect(&"goal_scored", Callable(self, "_on_goal_scored"))
	if _west_goal_zone != null and _west_goal_zone.has_signal(&"goal_scored"):
		_west_goal_zone.connect(&"goal_scored", Callable(self, "_on_goal_scored"))
	if _player != null and _player.has_signal(&"standing_tackle_started"):
		_player.connect(&"standing_tackle_started", Callable(self, "_on_actor_tackle_started").bind(_player))
	if _home_gk != null and _home_gk.has_signal(&"gk_dive_started"):
		_home_gk.connect(&"gk_dive_started", Callable(self, "_on_gk_dive_started").bind("HomeGK"))
	if _away_gk != null and _away_gk.has_signal(&"gk_dive_started"):
		_away_gk.connect(&"gk_dive_started", Callable(self, "_on_gk_dive_started").bind("AwayGK"))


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
	for i: int in range(_home_ai_pool.size()):
		if i == _human_slot_index:
			continue
		var mate: OpponentController = _home_ai_pool[i]
		if is_instance_valid(mate):
			mate.set_ai_enabled(enabled)
	for opp: OpponentController in _away_ai_players:
		if is_instance_valid(opp):
			opp.set_ai_enabled(enabled)
	if _home_gk != null and _home_gk.has_method("set_ai_enabled"):
		_home_gk.call("set_ai_enabled", enabled)
	if _away_gk != null and _away_gk.has_method("set_ai_enabled"):
		_away_gk.call("set_ai_enabled", enabled)


func _on_actor_kick_executed(actor: Node3D, _contact_world_pos: Vector3, _kick_dir: Vector3, kick_type: StringName, _spin_vec: Vector3) -> void:
	if _capture_manager != null:
		var actor_name: String = actor.name if is_instance_valid(actor) else "unknown"
		var ev_type: String = "pass"
		if kick_type == &"shot":
			ev_type = "shot"
		elif kick_type == &"lob":
			ev_type = "lob"
		_capture_manager.record_event(ev_type, actor_name)
	if _auto_switch_on_pass and not is_spectator_mode() and actor == _player and kick_type == &"pass":
		_human_passed_timer = PASS_AUTO_SWITCH_WINDOW


func _on_actor_tackle_started(_lunge_dir: Vector3, actor: Node3D) -> void:
	if _capture_manager != null:
		_capture_manager.record_event("tackle", actor.name if is_instance_valid(actor) else "unknown")


func _on_gk_dive_started(side: StringName, _is_high: bool, _target_world_pos: Vector3, gk_name: String) -> void:
	if _capture_manager != null:
		_capture_manager.record_event("gk_dive", "%s (%s)" % [gk_name, str(side)])


func _on_actor_ball_touched_raw(actor: Node3D, _contact_world_pos: Vector3, _dir: Vector3, _metric: float) -> void:
	if not _auto_switch_on_pass or _human_passed_timer <= 0.0 or is_spectator_mode():
		return
	if actor == null or actor == _player or not (actor is OpponentController):
		return
	var slot_idx: int = _home_ai_pool.find(actor as OpponentController)
	if slot_idx >= 0 and slot_idx != _human_slot_index:
		_human_passed_timer = 0.0
		_activate_human_on_slot(slot_idx)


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
	if _capture_manager != null:
		_capture_manager.record_event("goal", str(scoring_side).to_upper())
	_show_banner(banner_text, 0.0)


func _on_gk_ball_parried(keeper: Node3D, _contact_world_pos: Vector3, _deflect_dir: Vector3) -> void:
	if _capture_manager != null:
		_capture_manager.record_event("gk_save", "parry %s" % (keeper.name if is_instance_valid(keeper) else "GK"))
	if _state == MatchState.PLAYING:
		_show_banner("SAVE!", save_banner_duration)


func _on_gk_ball_caught(keeper: Node3D, _contact_world_pos: Vector3) -> void:
	if _capture_manager != null:
		_capture_manager.record_event("gk_save", "catch %s" % (keeper.name if is_instance_valid(keeper) else "GK"))
	if _state == MatchState.PLAYING:
		_show_banner("SAVE!", save_banner_duration)


func _activate_human_on_slot(slot_idx: int) -> bool:
	if _player == null or _home_ai_pool.size() < 10 or _match_context == null:
		return false
	if slot_idx < 0 or slot_idx >= _home_ai_pool.size():
		return false
	if slot_idx == _human_slot_index:
		return false

	var target_ai: OpponentController = _home_ai_pool[slot_idx]
	if not is_instance_valid(target_ai):
		return false

	var target_pos: Vector3 = target_ai.global_position
	var target_vel: Vector3 = target_ai.velocity
	var target_yaw: float = target_ai.rotation.y
	var old_slot: int = _human_slot_index

	if old_slot >= 0 and old_slot < _home_ai_pool.size():
		var restore_ai: OpponentController = _home_ai_pool[old_slot]
		if is_instance_valid(restore_ai):
			_unpark_actor(restore_ai, _player.global_position, _player.velocity, _player.rotation.y)
			_match_context.set_slot_actor(MatchContext.TeamSide.HOME, old_slot, restore_ai)
			if _match_context.carrier == _player:
				_match_context.carrier = restore_ai

	_park_actor(target_ai)
	_unpark_actor(_player, target_pos, target_vel, target_yaw)
	_human_slot_index = slot_idx
	_match_context.set_slot_actor(MatchContext.TeamSide.HOME, slot_idx, _player)
	if _match_context.carrier == target_ai:
		_match_context.carrier = _player

	if is_instance_valid(_aim_reticle):
		_aim_reticle.visible = true

	_rebuild_active_actor_lists()
	_update_player_pass_targets()
	if _home_coordinator != null:
		_home_coordinator.update_assignments()
	if _capture_manager != null:
		_capture_manager.record_event("switch", "slot %d" % slot_idx)
	_update_status_label()
	return true


func set_spectator_mode(enabled: bool) -> void:
	if _player == null or _home_ai_pool.size() < 10 or _match_context == null:
		return
	if enabled:
		if _human_slot_index < 0:
			if _camera_mode_index != 1:
				_camera_mode_index = 1
				_apply_camera_mode()
			_update_status_label()
			return
		var old_slot: int = _human_slot_index
		var restore_ai: OpponentController = _home_ai_pool[old_slot]
		if is_instance_valid(restore_ai):
			_unpark_actor(restore_ai, _player.global_position, _player.velocity, _player.rotation.y)
			_match_context.set_slot_actor(MatchContext.TeamSide.HOME, old_slot, restore_ai)
			if _match_context.carrier == _player:
				_match_context.carrier = restore_ai
		_park_actor(_player)
		_human_slot_index = -1
		_human_passed_timer = 0.0
		if is_instance_valid(_aim_reticle):
			_aim_reticle.visible = false
		_rebuild_active_actor_lists()
		if _home_coordinator != null:
			_home_coordinator.update_assignments()
		if _camera_mode_index == 0:
			_camera_mode_index = 1
			_apply_camera_mode()
		_update_status_label()
	else:
		if _human_slot_index >= 0:
			return
		var best_slot: int = _find_closest_home_slot_to_ball(-1)
		if best_slot < 0:
			best_slot = PLAYER_START_SLOT
		_activate_human_on_slot(best_slot)
		_camera_mode_index = 0
		_apply_camera_mode()
		_update_status_label()


func toggle_spectator_mode() -> void:
	set_spectator_mode(not is_spectator_mode())


func is_spectator_mode() -> bool:
	return _human_slot_index < 0


func get_human_slot_index() -> int:
	return _human_slot_index


func switch_to_slot(slot_idx: int) -> bool:
	var was_spectator: bool = is_spectator_mode()
	var ok: bool = _activate_human_on_slot(slot_idx)
	if ok and was_spectator:
		_camera_mode_index = 0
		_apply_camera_mode()
		_update_status_label()
	return ok


func _find_closest_home_slot_to_ball(exclude_slot: int) -> int:
	if _ball == null or _home_ai_pool.is_empty():
		return -1
	var ball_pos: Vector3 = _ball.global_position
	var best_slot: int = -1
	var best_dist_sq: float = INF
	for i: int in range(_home_ai_pool.size()):
		if i == exclude_slot:
			continue
		var actor: CharacterBody3D = _player if (i == _human_slot_index and _player != null) else _home_ai_pool[i]
		if not is_instance_valid(actor):
			continue
		var dx: float = actor.global_position.x - ball_pos.x
		var dz: float = actor.global_position.z - ball_pos.z
		var d_sq: float = dx * dx + dz * dz
		if d_sq < best_dist_sq:
			best_dist_sq = d_sq
			best_slot = i
	return best_slot


func switch_to_nearest_teammate() -> bool:
	if _player == null or _ball == null or _home_ai_pool.size() < 10:
		return false

	var was_spectator: bool = is_spectator_mode()
	var best_slot: int = _find_closest_home_slot_to_ball(-1)
	if not was_spectator and best_slot == _human_slot_index:
		# If human is already closest to the ball, pick 2nd closest so Tab always visibly switches.
		best_slot = _find_closest_home_slot_to_ball(_human_slot_index)
	if best_slot < 0:
		return false

	var ok: bool = _activate_human_on_slot(best_slot)
	if ok and was_spectator:
		_camera_mode_index = 0
		_apply_camera_mode()
		_update_status_label()
	return ok


func switch_directional() -> bool:
	if _home_ai_pool.size() < 10:
		return false
	if is_spectator_mode() or _player == null:
		return switch_to_slot(0)

	var aim_dir := Vector3.ZERO
	if is_instance_valid(_aim_reticle):
		var to_reticle := Vector3(
			_aim_reticle.global_position.x - _player.global_position.x,
			0.0,
			_aim_reticle.global_position.z - _player.global_position.z
		)
		if to_reticle.length() > 0.35:
			aim_dir = to_reticle.normalized()

	var best_slot: int = -1
	if aim_dir.length_squared() > 0.001:
		var best_score: float = -INF
		for i: int in range(_home_ai_pool.size()):
			if i == _human_slot_index:
				continue
			var mate: OpponentController = _home_ai_pool[i]
			if not is_instance_valid(mate):
				continue
			var rel := Vector3(
				mate.global_position.x - _player.global_position.x,
				0.0,
				mate.global_position.z - _player.global_position.z
			)
			var dist: float = rel.length()
			if dist < 0.2:
				continue
			var dot: float = (rel / dist).dot(aim_dir)
			if dot > 0.25:
				var score: float = dot - dist * 0.012
				if score > best_score:
					best_score = score
					best_slot = i

	if best_slot < 0:
		best_slot = (_human_slot_index + 1) % _home_ai_pool.size()

	return _activate_human_on_slot(best_slot)


func toggle_camera_mode() -> void:
	set_camera_mode((_camera_mode_index + 1) % 5)


func set_camera_mode(idx: int) -> void:
	_camera_mode_index = clampi(idx, 0, 4)
	_apply_camera_mode()
	_update_status_label()


func _apply_camera_mode() -> void:
	if _camera == null:
		return
	if _camera.has_method("set_camera_mode"):
		_camera.call("set_camera_mode", _camera_mode_index)
	if _camera.has_method("set_ball_target") and _ball != null:
		_camera.call("set_ball_target", _ball)
	if _camera_mode_index == 0 and _player != null and not is_spectator_mode():
		_camera.set("target", _player)
		_camera.set("secondary_target", _ball)
		_camera.set("secondary_weight", player_ball_secondary_weight)
	elif _camera_mode_index == 1:
		_camera.set("target", _ball)
		_camera.set("secondary_target", null)


func get_camera_mode_name() -> String:
	if _camera != null and _camera.has_method("get_camera_mode_name"):
		return str(_camera.call("get_camera_mode_name"))
	match _camera_mode_index:
		0:
			return "Player+Ball"
		1:
			return "Ball TV"
		2:
			return "Tactical TopDown"
		3:
			return "Follow Carrier"
		4:
			return "Free Roam"
	return "Player+Ball"


func toggle_pause() -> void:
	var tree: SceneTree = get_tree()
	if tree != null:
		tree.paused = not tree.paused
		_update_status_label()


func is_match_paused() -> bool:
	var tree: SceneTree = get_tree()
	return tree != null and tree.paused


func cycle_time_scale() -> void:
	_time_scale_index = (_time_scale_index + 1) % TIME_SCALES.size()
	Engine.time_scale = TIME_SCALES[_time_scale_index]
	_update_status_label()


func _step_time_scale(step_dir: int) -> void:
	var cur: float = Engine.time_scale
	var best_idx: int = 0
	var best_diff: float = INF
	for i: int in range(TIME_SCALE_ORDERED.size()):
		var diff: float = absf(TIME_SCALE_ORDERED[i] - cur)
		if diff < best_diff:
			best_diff = diff
			best_idx = i
	var next_idx: int = clampi(best_idx + step_dir, 0, TIME_SCALE_ORDERED.size() - 1)
	var next_scale: float = TIME_SCALE_ORDERED[next_idx]
	Engine.time_scale = next_scale
	var cycle_match: int = TIME_SCALES.find(next_scale)
	if cycle_match >= 0:
		_time_scale_index = cycle_match
	_update_status_label()


func get_time_scale() -> float:
	return Engine.time_scale


func get_debug_drawer() -> TacticalDebugDrawer:
	return _debug_drawer


func get_capture_manager() -> DebugCaptureManager:
	return _capture_manager


func cycle_debug_level() -> int:
	if _debug_drawer == null:
		return 0
	var lvl: TacticalDebugDrawer.DebugLevel = _debug_drawer.cycle_debug_level()
	if _telemetry_panel != null:
		_telemetry_panel.visible = (lvl != TacticalDebugDrawer.DebugLevel.OFF)
	_update_telemetry_panel()
	_update_status_label()
	return int(lvl)


func capture_debug_snapshot(tag: String = "manual") -> Dictionary:
	if _capture_manager == null:
		return {}
	var res: Dictionary = _capture_manager.capture_snapshot(tag)
	var jpath: String = str(res.get("json_path", ""))
	if not jpath.is_empty():
		_show_banner("CAPTURE SAVED: %s" % jpath.get_file(), 1.8)
	return res


func toggle_auto_capture() -> bool:
	if _capture_manager == null:
		return false
	var enabled: bool = _capture_manager.toggle_auto_capture()
	_show_banner("AUTO-CAPTURE: %s" % ("ON" if enabled else "OFF"), 1.2)
	_update_telemetry_panel()
	return enabled


func _update_telemetry_panel() -> void:
	if _telemetry_panel == null or _telemetry_label == null or _debug_drawer == null:
		return
	var is_on: bool = _debug_drawer.get_debug_level() != TacticalDebugDrawer.DebugLevel.OFF
	_telemetry_panel.visible = is_on
	if not is_on:
		return

	var poss_str: String = "LOOSE"
	var carrier_str: String = "-"
	if _match_context != null:
		match _match_context.possession:
			MatchContext.TeamPossession.HOME:
				poss_str = "HOME"
			MatchContext.TeamPossession.AWAY:
				poss_str = "AWAY"
			_:
				poss_str = "LOOSE"
		if is_instance_valid(_match_context.carrier):
			carrier_str = _match_context.carrier.name

	var home_gk_state: String = str(_home_gk.call("get_gk_state_name")) if (is_instance_valid(_home_gk) and _home_gk.has_method("get_gk_state_name")) else "-"
	var away_gk_state: String = str(_away_gk.call("get_gk_state_name")) if (is_instance_valid(_away_gk) and _away_gk.has_method("get_gk_state_name")) else "-"
	var auto_str: String = "ON" if (_capture_manager != null and _capture_manager.is_auto_capture_enabled()) else "OFF"

	var lines: Array[String] = [
		"DBG:%s | CAP:%s | POSS:%s" % [_debug_drawer.get_debug_level_name(), auto_str, poss_str],
		"CAR:%s | H:4-4-2 A:4-4-2" % carrier_str,
		"GK: H=%s | A=%s" % [home_gk_state, away_gk_state],
		"EVENTS:",
	]
	if _capture_manager != null:
		var evs: Array[Dictionary] = _capture_manager.get_recent_events()
		var start_i: int = maxi(0, evs.size() - 4)
		for i: int in range(evs.size() - 1, start_i - 1, -1):
			var ev: Dictionary = evs[i]
			lines.append("  - %s %s" % [str(ev.get("type", "")), str(ev.get("detail", ""))])
	_telemetry_label.text = "\n".join(lines)
	var line_h: float = 17.0
	var content_h: float = maxf(68.0, float(lines.size()) * line_h + 10.0)
	_telemetry_label.offset_bottom = content_h + 4.0
	_telemetry_panel.offset_bottom = _telemetry_panel.offset_top + content_h + 10.0


func reset_for_kickoff() -> void:
	_state = MatchState.PLAYING
	_pause_timer = 0.0
	_human_passed_timer = 0.0
	var keep_spectator: bool = is_spectator_mode()

	for i: int in range(_home_ai_pool.size()):
		var mate: OpponentController = _home_ai_pool[i]
		if is_instance_valid(mate):
			mate.formation_slot_index = i
			mate.spawn_position = _compute_kickoff_pos(MatchContext.TeamSide.HOME, i)
			mate.reset_to_start()
			_unpark_actor(mate, mate.spawn_position, Vector3.ZERO, 0.0)
			if _match_context != null:
				_match_context.set_slot_actor(MatchContext.TeamSide.HOME, i, mate)

	if keep_spectator:
		_human_slot_index = -1
		if _player != null:
			_park_actor(_player)
	else:
		_human_slot_index = PLAYER_START_SLOT if _player != null else -1
		if _human_slot_index >= 0 and _human_slot_index < _home_ai_pool.size():
			_park_actor(_home_ai_pool[_human_slot_index])
		if _player != null:
			var player_kickoff: Vector3 = _compute_kickoff_pos(MatchContext.TeamSide.HOME, PLAYER_START_SLOT)
			_player.set("spawn_position", player_kickoff)
			if _player.has_method("reset_to_start"):
				_player.call("reset_to_start")
			_unpark_actor(_player, player_kickoff, Vector3.ZERO, 0.0)
			if _match_context != null:
				_match_context.set_slot_actor(MatchContext.TeamSide.HOME, _human_slot_index, _player)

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

	_rebuild_active_actor_lists()
	_update_player_pass_targets()
	if _home_coordinator != null:
		_home_coordinator.update_assignments()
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


func get_home_ai_pool() -> Array[OpponentController]:
	return _home_ai_pool


func get_human_player() -> CharacterBody3D:
	return _player


func get_player_slot_index() -> int:
	return _human_slot_index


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
	var ts: float = Engine.time_scale
	var speed_str: String = ("%.2fx" % ts) if absf(ts - 0.25) < 0.01 else ("%.1fx" % ts)
	var paused_str: String = " | PAUSED" if is_match_paused() else ""
	var spec_tag: String = " [SPEC]" if is_spectator_mode() else ""
	var slot_name: String = "SPECTATOR"
	if not is_spectator_mode():
		var slots: Array[Dictionary] = FormationData.get_slots(FormationData.FormationType.ELEVEN_442)
		if not slots.is_empty():
			var idx: int = clampi(_human_slot_index, 0, slots.size() - 1)
			slot_name = str(slots[idx].get("slot_name", &"LST"))
	_status_label.text = "4-4-2 | Poss: %s | Cam: %s | Speed: %s%s | Slot: %s%s" % [
		poss_text, get_camera_mode_name(), speed_str, paused_str, slot_name, spec_tag
	]


func _show_banner(text: String, duration: float) -> void:
	if _banner_label != null:
		_banner_label.text = text
		_banner_label.visible = true
	_banner_timer = maxf(0.0, duration)
