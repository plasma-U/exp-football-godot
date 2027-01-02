extends Node
class_name Match11v11Controller

enum MatchState {
	KICKOFF_WAIT,
	PLAYING,
	GOAL_PAUSE,
	SET_PIECE_WAIT,
	HALF_TIME,
	FULL_TIME,
}

enum SetPieceType {
	NONE,
	THROW_IN,
	GOAL_KICK,
	CORNER_KICK,
	FREE_KICK,
	PENALTY_KICK,
}

const PITCH_HALF_EXTENTS := Vector2(52.5, 34.0)
const GOAL_LINE_X: float = 52.5
const PENALTY_BOX_DEPTH: float = 16.5
const PENALTY_BOX_HALF_Z: float = 20.16
const CENTER_CIRCLE_CLEARANCE: float = 9.6
const SET_PIECE_AI_DELAY: float = 0.72
const KICKOFF_AI_DELAY: float = 0.35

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

const HOME_ROSTER_NAMES: Array[String] = [
	"ALVAREZ", "KOWALSKI", "OKAFOR", "BRENNAN",
	"SANTOS", "MOREAU", "LINDQVIST", "TANAKA",
	"VANCE", "REYES", "HARTMANN",
]
const AWAY_ROSTER_NAMES: Array[String] = [
	"DIALLO", "PETROV", "MORETTI", "GALLAGHER",
	"COSTA", "HANSEN", "NAKAMURA", "BAPTISTE",
	"NOVAK", "DELGADO", "MARSHALL",
]
const SKIN_PALETTE: Array[Color] = [
	Color(0.92, 0.76, 0.64, 1.0),
	Color(0.83, 0.65, 0.50, 1.0),
	Color(0.68, 0.48, 0.34, 1.0),
	Color(0.45, 0.30, 0.21, 1.0),
]
const HAIR_PALETTE: Array[Color] = [
	Color(0.10, 0.08, 0.07, 1.0),
	Color(0.24, 0.16, 0.10, 1.0),
	Color(0.42, 0.28, 0.15, 1.0),
	Color(0.72, 0.58, 0.32, 1.0),
	Color(0.32, 0.15, 0.10, 1.0),
]
const BOOT_PALETTE: Array[Color] = [
	Color(0.10, 0.10, 0.12, 1.0),
	Color(0.92, 0.94, 0.96, 1.0),
	Color(0.88, 0.18, 0.18, 1.0),
	Color(0.82, 0.92, 0.16, 1.0),
	Color(0.16, 0.78, 0.95, 1.0),
]

const PLAYER_VISUAL_SCENE := preload("res://src/visual/player_visual.tscn")
const OPPONENT_SCRIPT := preload("res://src/ai/opponent_controller.gd")
const DEBUG_DRAWER_SCRIPT := preload("res://src/debug/tactical_debug_drawer.gd")
const DEBUG_CAPTURE_SCRIPT := preload("res://src/debug/debug_capture_manager.gd")
const MATCH_AUDIO_SCRIPT := preload("res://src/audio/match_audio.gd")
const PLAYER_GROUND_SHADOW_SCRIPT := preload("res://src/visual/player_ground_shadow.gd")
const MATCH_VFX_SCRIPT := preload("res://src/visual/match_vfx.gd")
const REFEREE_RULES_SCRIPT := preload("res://src/match/referee_rules.gd")
const MATCH_STATS_SCRIPT := preload("res://src/match/match_stats.gd")
const PENALTY_SHOOTOUT_SCRIPT := preload("res://src/match/penalty_shootout.gd")
const MATCH_MENUS_SCRIPT := preload("res://src/ui/match_menus.gd")
const MOBILE_CONTROLS_SCRIPT := preload("res://src/ui/mobile_controls_hud.gd")

const BENCH_ROSTER_NAMES: Array[String] = ["FOSTER", "IBRAHIM", "KOZAK", "MENDES", "PARK"]
const BENCH_ROLES: Array[String] = ["DEF", "MID", "MID", "FWD", "FWD"]
const MAX_SUBS_PER_TEAM: int = 5

@export var player_path: NodePath
@export var home_gk_path: NodePath
@export var away_gk_path: NodePath
@export var ball_path: NodePath
@export var east_goal_zone_path: NodePath
@export var west_goal_zone_path: NodePath
@export var camera_path: NodePath
@export var aim_reticle_path: NodePath
@export var score_label_path: NodePath
@export var clock_label_path: NodePath
@export var banner_label_path: NodePath
@export var status_label_path: NodePath
@export var telemetry_panel_path: NodePath
@export var telemetry_label_path: NodePath
@export var stamina_bar_path: NodePath
@export var stamina_role_label_path: NodePath
@export var pitch_radar_path: NodePath

@export var pitch_half_extents: Vector2 = PITCH_HALF_EXTENTS
@export var half_duration_real_sec: float = 180.0
@export var half_time_duration: float = 2.2
@export var goal_pause_duration: float = 2.4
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
var _clock_label: Label = null
var _banner_label: Label = null
var _status_label: Label = null
var _telemetry_panel: Control = null
var _telemetry_label: Label = null
var _stamina_bar: ProgressBar = null
var _stamina_role_label: Label = null
var _pitch_radar: Control = null

var _match_context: MatchContext = null
var _home_coordinator: TeamCoordinator = null
var _away_coordinator: TeamCoordinator = null
var _debug_drawer: TacticalDebugDrawer = null
var _capture_manager: DebugCaptureManager = null
var _match_audio: MatchAudio = null

var _home_ai_pool: Array[OpponentController] = []
var _away_ai_players: Array[OpponentController] = []
var _home_outfield: Array[CharacterBody3D] = []
var _away_outfield: Array[CharacterBody3D] = []
var _all_actors: Array[CharacterBody3D] = []

var _human_slot_index: int = PLAYER_START_SLOT
var _auto_switch_on_pass: bool = true
var _human_passed_timer: float = 0.0
var _pending_receiver_switch_slot: int = -1
var _pending_receiver_switch_elapsed: float = 0.0
var _pending_receiver_pass_origin: Vector3 = Vector3.ZERO
var _pending_give_and_go_slot: int = -1
var _right_stick_switch_cd: float = 0.0
var _auto_defend_switch_cd: float = 0.0
var _carrier_switch_cooldown: float = 0.0
var _last_switched_from_slot: int = -1
var _overhead_cursor: MeshInstance3D = null
var _pass_target_ring: MeshInstance3D = null
var _next_switch_ring: MeshInstance3D = null
var _ball_ground_shadow: MeshInstance3D = null
var _next_switch_mat: StandardMaterial3D = null
var _ground_charge_ring: MeshInstance3D = null
var _ground_charge_mat: StandardMaterial3D = null
var _fk_preview_dots: Array[MeshInstance3D] = []
var _penalty_target_ring: MeshInstance3D = null
var _power_bar: ProgressBar = null
var _controls_hint_label: Label = null
var _controls_help_visible: bool = false
var _home_identities: Array[Dictionary] = []
var _away_identities: Array[Dictionary] = []
var _home_bench: Array[Dictionary] = []
var _subs_remaining: int = MAX_SUBS_PER_TEAM
var _active_home_jersey: Color = HOME_KIT_JERSEY
var _active_home_shorts: Color = HOME_KIT_SHORTS
var _active_home_socks: Color = HOME_KIT_SOCKS
var _active_away_jersey: Color = AWAY_KIT_JERSEY
var _active_away_shorts: Color = AWAY_KIT_SHORTS
var _active_away_socks: Color = AWAY_KIT_SOCKS
var _match_mode: int = 0          # 0=Quick Match, 1=Cup Final, 2=Penalty Shootout
var _difficulty_level: int = 1    # 0=AMATEUR, 1=PRO, 2=WORLD_CLASS
var _side_swap_enabled: bool = false
var _selected_formation: int = FormationData.FormationType.ELEVEN_442
var _ref_rules: RefereeRules = null
var _match_stats: MatchStats = null
var _shootout: PenaltyShootout = null
var _match_menus: MatchMenus = null
var _mobile_controls_hud: MobileControlsHUD = null
var _mobile_controls_enabled: bool = false
var _mobile_dash_down_elapsed: float = 0.0
var _mobile_dash_is_down: bool = false
var _mobile_gk_high_held: bool = false
var _mobile_key_down: PackedByteArray = PackedByteArray([0, 0, 0, 0])
var _foul_counts: Dictionary = {}
var _sent_off_home_slots: Dictionary = {}
var _sent_off_away_slots: Dictionary = {}
var _shootout_ai_kick_timer: float = 0.0
var _shootout_gk_dived: bool = false
var _menus_interactive_mode: bool = false
var _goal_scorer: CharacterBody3D = null
var _last_kicker_actor: Node3D = null
var _celebration_dir := Vector3(0.0, 0.0, 1.0)
var _banner_tween: Tween = null
var _match_vfx: MatchVFX = null
var _east_net_mat: ShaderMaterial = null
var _west_net_mat: ShaderMaterial = null
var _east_ripple_time: float = 10.0
var _west_ripple_time: float = 10.0
var _camera_mode_index: int = 0
var _time_scale_index: int = 0
var _is_spawned: bool = false
var _state: MatchState = MatchState.KICKOFF_WAIT
var _kickoff_team: int = MatchContext.TeamSide.HOME
var _kickoff_auto_timer: float = 0.0
var _kickoff_grace_timer: float = 0.0
var _set_piece_type: SetPieceType = SetPieceType.NONE
var _set_piece_team: int = MatchContext.TeamSide.HOME
var _set_piece_spot: Vector3 = Vector3.ZERO
var _set_piece_taker: CharacterBody3D = null
var _set_piece_auto_timer: float = 0.0
var _set_piece_grace_timer: float = 0.0
var _offside_candidates: Array[Node3D] = []
var _offside_pass_team: int = 0
var _match_half: int = 1
var _half_elapsed_real: float = 0.0
var _half_time_timer: float = 0.0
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
	_score_label = _resolve_node(score_label_path, "../HUD/ScorePanel/ScoreLabel") as Label
	if _score_label == null:
		_score_label = _resolve_node(score_label_path, "../HUD/ScoreLabel") as Label
	_clock_label = _resolve_node(clock_label_path, "../HUD/ScorePanel/ClockLabel") as Label
	_banner_label = _resolve_node(banner_label_path, "../HUD/BannerLabel") as Label
	_status_label = _resolve_node(status_label_path, "../HUD/StatusLabel") as Label
	_telemetry_panel = _resolve_node(telemetry_panel_path, "../HUD/TelemetryPanel") as Control
	_telemetry_label = _resolve_node(telemetry_label_path, "../HUD/TelemetryPanel/TelemetryLabel") as Label
	_stamina_bar = _resolve_node(stamina_bar_path, "../HUD/StaminaPanel/StaminaBar") as ProgressBar
	_stamina_role_label = _resolve_node(stamina_role_label_path, "../HUD/StaminaPanel/RoleLabel") as Label
	_pitch_radar = _resolve_node(pitch_radar_path, "../HUD/PitchRadar") as Control
	_controls_hint_label = _resolve_node(NodePath(""), "../HUD/ControlsHintLabel") as Label

	_build_roster_identities()
	_ref_rules = REFEREE_RULES_SCRIPT.new()
	_match_stats = MATCH_STATS_SCRIPT.new()
	_shootout = PENALTY_SHOOTOUT_SCRIPT.new()
	_menus_interactive_mode = (DisplayServer.get_name() != "headless" and not OS.get_cmdline_user_args().has("--inspect-api"))
	_setup_broadcast_hud_styles()
	_setup_match_menus()
	_setup_pitch_atmosphere()
	_setup_goal_net_materials()
	_setup_vfx()
	_setup_context_and_coordinators()
	_setup_debug_tools()
	_setup_audio()
	_setup_tactical_indicators()
	_configure_existing_nodes()
	_connect_signals()
	if _camera != null and _ball != null and _camera.has_method("set_ball_target"):
		_camera.call("set_ball_target", _ball)
	_apply_camera_mode()

	_state = MatchState.KICKOFF_WAIT
	_kickoff_team = MatchContext.TeamSide.HOME
	_kickoff_auto_timer = KICKOFF_AI_DELAY
	_match_half = 1
	_half_elapsed_real = 0.0
	_home_score = 0
	_away_score = 0
	_pause_timer = 0.0
	_update_score_label()
	_update_clock_label()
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
	if _pitch_radar != null and _pitch_radar.has_method("bind"):
		_pitch_radar.call("bind", _match_context, _player, _ball, pitch_half_extents)
	_apply_kickoff_formation()
	_update_status_label()
	_update_stamina_hud()
	if _menus_interactive_mode and _match_menus != null:
		get_tree().paused = true
		_match_menus.show_setup(true)


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_event := event as InputEventKey
	var code: Key = key_event.physical_keycode if key_event.physical_keycode != KEY_NONE else key_event.keycode

	# 4-Button Mobile mirror keys (I / J / K / L) handle both press and release edges.
	if _mobile_controls_enabled and not is_match_paused() and (_match_menus == null or (not _match_menus.is_setup_visible() and not _match_menus.is_summary_visible())):
		var mob_slot: int = -1
		if code == KEY_I:
			mob_slot = 0
		elif code == KEY_J:
			mob_slot = 1
		elif code == KEY_K:
			mob_slot = 2
		elif code == KEY_L:
			mob_slot = 3
		if mob_slot >= 0 and not key_event.echo:
			var now_down: bool = key_event.pressed
			if (_mobile_key_down[mob_slot] != 0) != now_down:
				_mobile_key_down[mob_slot] = 1 if now_down else 0
				if _mobile_controls_hud != null:
					_mobile_controls_hud.set_button_pressed_visual(mob_slot, now_down)
				_handle_mobile_button(mob_slot, now_down)
			var vp_m: Viewport = get_viewport()
			if vp_m != null:
				vp_m.set_input_as_handled()
			return

	if not key_event.pressed or key_event.echo:
		return
	var handled: bool = false
	if code == KEY_F:
		switch_directional()
		handled = true
	elif code == KEY_V or code == KEY_F4:
		toggle_spectator_mode()
		handled = true
	elif code == KEY_F2:
		toggle_camera_mode()
		handled = true
	elif code == KEY_M:
		if _match_audio != null:
			var muted: bool = _match_audio.toggle_mute()
			_show_banner("AUDIO: %s" % ("MUTED" if muted else "ON"), 1.0)
		handled = true
	elif code >= KEY_1 and code <= KEY_5:
		set_camera_mode(int(code - KEY_1))
		handled = true
	elif code == KEY_P or code == KEY_ESCAPE:
		if _match_menus != null and _match_menus.is_setup_visible():
			handled = true
		elif _match_menus != null and _match_menus.is_summary_visible():
			handled = true
		else:
			toggle_pause()
			handled = true
	elif code == KEY_ENTER or code == KEY_KP_ENTER:
		if _match_menus != null and _match_menus.is_setup_visible():
			_on_setup_kickoff_requested(_match_menus.get_setup_config())
			handled = true
	elif code == KEY_F5:
		set_team_mentality(TeamCoordinator.TeamMentality.DEFENSIVE)
		handled = true
	elif code == KEY_F6:
		set_team_mentality(TeamCoordinator.TeamMentality.BALANCED)
		handled = true
	elif code == KEY_F7:
		set_team_mentality(TeamCoordinator.TeamMentality.ATTACKING)
		handled = true
	elif code == KEY_F9:
		set_mobile_controls_enabled(not _mobile_controls_enabled)
		if _match_menus != null:
			_match_menus.show_ticker(
				"CONTROLS: %s" % ("4-BUTTON MOBILE" if _mobile_controls_enabled else "CLASSIC"),
				Color(0.24, 0.72, 1.0, 0.92),
				2.0
			)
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
	elif code == KEY_H:
		_controls_help_visible = not _controls_help_visible
		if _controls_hint_label != null:
			_controls_hint_label.visible = _controls_help_visible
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
	_update_clock_label()
	_update_stamina_hud()
	_update_telemetry_panel()

	if is_match_paused():
		return

	_update_mobile_controls_hud(delta)

	if _shootout != null and _shootout.is_active():
		_process_penalty_shootout(delta)
		return

	if _ref_rules != null:
		_ref_rules.tick_backpass(delta)
		if _ref_rules.advantage_active and _match_context != null:
			var adv_team: int = _ref_rules.advantage_team
			var has_ball: bool = int(_match_context.possession) == adv_team
			var danger: bool = absf(_ball.global_position.x) > GOAL_LINE_X - PENALTY_BOX_DEPTH if _ball != null else false
			var adv_res: StringName = _ref_rules.tick_advantage(delta, has_ball, danger)
			if adv_res == &"pull_back":
				var pending_card: StringName = _ref_rules.advantage_card_kind
				var off_id: int = _ref_rules.advantage_offender_id
				var off_t: int = _ref_rules.advantage_offender_team
				var f_pos: Vector3 = _ref_rules.advantage_foul_pos
				_ref_rules.clear_advantage()
				if pending_card != &"" and off_id >= 0:
					_apply_card_by_key(_slot_key_for_index(off_t, off_id), off_t, off_id, pending_card)
				_start_set_piece(SetPieceType.FREE_KICK, adv_team, f_pos, "FREE KICK (NO ADV)")
			elif adv_res == &"expired_play":
				var pending_card2: StringName = _ref_rules.advantage_card_kind
				var off_id2: int = _ref_rules.advantage_offender_id
				var off_t2: int = _ref_rules.advantage_offender_team
				_ref_rules.clear_advantage()
				if pending_card2 != &"" and off_id2 >= 0:
					_apply_card_by_key(_slot_key_for_index(off_t2, off_id2), off_t2, off_id2, pending_card2)

	if _match_menus != null and _ref_rules != null:
		var ment_tag: String = _home_coordinator.get_mentality_label() if _home_coordinator != null else "BAL"
		_match_menus.update_live_badges(
			_ref_rules.stoppage_minutes_display if (_state == MatchState.PLAYING or _state == MatchState.SET_PIECE_WAIT) else 0,
			_ref_rules.advantage_active,
			ment_tag,
			_ref_rules.count_red_cards_for_team("H:"),
			_ref_rules.count_red_cards_for_team("A:")
		)

	if _state == MatchState.PLAYING and _match_stats != null and _match_context != null:
		if _match_context.possession == MatchContext.TeamPossession.HOME:
			_match_stats.tick_possession(0, delta)
		elif _match_context.possession == MatchContext.TeamPossession.AWAY:
			_match_stats.tick_possession(1, delta)

	if _east_net_mat != null and _east_ripple_time < 4.0:
		_east_ripple_time += delta
		_east_net_mat.set_shader_parameter("impact_time", _east_ripple_time)
	if _west_net_mat != null and _west_ripple_time < 4.0:
		_west_ripple_time += delta
		_west_net_mat.set_shader_parameter("impact_time", _west_ripple_time)
	if _match_vfx != null and _ball != null:
		_match_vfx.update_ball_trail(_ball.global_position, _ball.linear_velocity, delta)

	if Input.is_action_just_pressed("switch_player"):
		switch_to_nearest_teammate()

	if _human_passed_timer > 0.0:
		_human_passed_timer = maxf(0.0, _human_passed_timer - delta)
	if _carrier_switch_cooldown > 0.0:
		_carrier_switch_cooldown = maxf(0.0, _carrier_switch_cooldown - delta)
	if _right_stick_switch_cd > 0.0:
		_right_stick_switch_cd = maxf(0.0, _right_stick_switch_cd - delta)
	if _auto_defend_switch_cd > 0.0:
		_auto_defend_switch_cd = maxf(0.0, _auto_defend_switch_cd - delta)

	# Gamepad Right-Stick flick directional player switch.
	if _state == MatchState.PLAYING and not is_spectator_mode() and _right_stick_switch_cd <= 0.0:
		var rs := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
		if rs.length() >= 0.65:
			_right_stick_switch_cd = 0.24
			switch_directional(Vector3(rs.x, 0.0, rs.y).normalized())

	# Responsive automatic defensive / loose-ball switching (keeps manual feel during close duels).
	if (
		_state == MatchState.PLAYING
		and not is_spectator_mode()
		and _auto_defend_switch_cd <= 0.0
		and _match_context != null
		and is_instance_valid(_player)
		and is_instance_valid(_ball)
	):
		var poss_now: int = int(_match_context.possession)
		if poss_now == MatchContext.TeamPossession.AWAY or poss_now == MatchContext.TeamPossession.LOOSE:
			var hp_dist: float = Vector2(_player.global_position.x - _ball.global_position.x, _player.global_position.z - _ball.global_position.z).length()
			var best_def_slot: int = _find_best_switch_slot(_human_slot_index)
			var best_def_dist: float = INF
			var best_def_goal_side: bool = false
			var def_gx_s: float = _match_context.get_defend_goal_x(MatchContext.TeamSide.HOME)
			if best_def_slot >= 0 and best_def_slot < _home_ai_pool.size() and is_instance_valid(_home_ai_pool[best_def_slot]):
				var bd_pos: Vector3 = _home_ai_pool[best_def_slot].global_position
				best_def_dist = Vector2(bd_pos.x - _ball.global_position.x, bd_pos.z - _ball.global_position.z).length()
				best_def_goal_side = absf(bd_pos.x - def_gx_s) <= absf(_ball.global_position.x - def_gx_s) + 1.2
			var should_auto_sw: bool = false
			if poss_now == MatchContext.TeamPossession.AWAY:
				var is_aerial_far: bool = _ball.global_position.y > 2.2 and best_def_dist + 2.5 < hp_dist
				var is_opp_passed_away: bool = hp_dist > 9.5 and best_def_dist + 3.0 < hp_dist
				var is_beaten_past: bool = (absf(_player.global_position.x - def_gx_s) > absf(_ball.global_position.x - def_gx_s) + 3.5) and hp_dist > 5.0 and best_def_dist < 8.0 and best_def_goal_side
				should_auto_sw = is_aerial_far or is_opp_passed_away or is_beaten_past
			elif not _match_context.is_pass_in_flight():
				var loose_far: bool = (_ball.linear_velocity.length() > 3.0 or hp_dist > 11.0) and best_def_dist + 4.0 < hp_dist and best_def_dist < 7.0
				should_auto_sw = loose_far
			if should_auto_sw and best_def_slot >= 0:
				_auto_defend_switch_cd = 0.75
				_activate_human_on_slot(best_def_slot)

	# Auto-schedule receiver switch when HomeGK distributes a pass to a HOME teammate.
	if (
		_state == MatchState.PLAYING
		and not is_spectator_mode()
		and _pending_receiver_switch_slot < 0
		and _match_context != null
		and _match_context.is_pass_in_flight()
		and _match_context.pass_team == MatchContext.TeamSide.HOME
		and is_instance_valid(_match_context.pass_receiver)
		and _match_context.pass_receiver is OpponentController
		and is_instance_valid(_ball)
		and _ball.has_method("get_last_touch_actor")
		and _ball.call("get_last_touch_actor") == _home_gk
	):
		var gk_rec_slot: int = _home_ai_pool.find(_match_context.pass_receiver as OpponentController)
		if gk_rec_slot >= 0 and gk_rec_slot != _human_slot_index:
			_pending_receiver_switch_slot = gk_rec_slot
			_pending_receiver_switch_elapsed = 0.0
			_pending_receiver_pass_origin = _ball.global_position if is_instance_valid(_ball) else _match_context.pass_receiver.global_position

	# Flight-validated receiver auto-switch after human releases a targeted pass.
	if _pending_receiver_switch_slot >= 0:
		_pending_receiver_switch_elapsed += delta
		var cancel_switch: bool = false
		var commit_switch: bool = false
		if _state != MatchState.PLAYING or is_spectator_mode() or _pending_receiver_switch_elapsed >= 1.4 or _match_context == null or not is_instance_valid(_ball):
			cancel_switch = true
		elif _pending_receiver_switch_slot >= _home_ai_pool.size() or not is_instance_valid(_home_ai_pool[_pending_receiver_switch_slot]):
			cancel_switch = true
		else:
			var target_recv: OpponentController = _home_ai_pool[_pending_receiver_switch_slot]
			var last_t: Node3D = _ball.call("get_last_touch_actor") as Node3D if _ball.has_method("get_last_touch_actor") else null
			var last_side: int = _match_context.get_team_side(last_t) if is_instance_valid(last_t) else 0
			if _match_context.possession == MatchContext.TeamPossession.AWAY or last_side == MatchContext.TeamSide.AWAY:
				cancel_switch = true
			elif _match_context.carrier == target_recv or last_t == target_recv:
				commit_switch = true
			else:
				var b_pos: Vector3 = _ball.global_position
				var b_vel: Vector3 = _ball.linear_velocity
				var b_vel_xz := Vector2(b_vel.x, b_vel.z)
				var b_spd: float = b_vel_xz.length()
				var dist_from_origin: float = Vector2(b_pos.x - _pending_receiver_pass_origin.x, b_pos.z - _pending_receiver_pass_origin.z).length()
				var to_recv := Vector2(target_recv.global_position.x - b_pos.x, target_recv.global_position.z - b_pos.z)
				var dist_to_recv: float = to_recv.length()
				if b_spd < 2.0 and dist_to_recv > 5.0 and _pending_receiver_switch_elapsed > 0.25:
					cancel_switch = true
				elif dist_from_origin >= 0.95 and b_spd >= 2.0 and dist_to_recv > 0.01:
					var travel_dot: float = (b_vel_xz / b_spd).dot(to_recv / dist_to_recv)
					var eta_recv: float = dist_to_recv / maxf(1.0, b_spd)
					if travel_dot > 0.35 and (dist_to_recv <= 14.0 or eta_recv <= 0.55):
						commit_switch = true
		if cancel_switch:
			_pending_receiver_switch_slot = -1
			_pending_receiver_switch_elapsed = 0.0
		elif commit_switch:
			var sw_slot: int = _pending_receiver_switch_slot
			_pending_receiver_switch_slot = -1
			_pending_receiver_switch_elapsed = 0.0
			if sw_slot != _human_slot_index:
				_activate_human_on_slot(sw_slot)

	# Always-control-carrier rule when attacking (instant 0ms handoff so HOME AI never plays without human).
	if (
		_state == MatchState.PLAYING
		and not is_spectator_mode()
		and _pending_receiver_switch_slot < 0
		and _match_context != null
		and not _match_context.is_pass_in_flight()
		and is_instance_valid(_ball)
	):
		var poss_actor_cand: Node3D = null
		if _match_context.possession == MatchContext.TeamPossession.HOME and is_instance_valid(_match_context.carrier):
			poss_actor_cand = _match_context.carrier
		elif _ball.has_method("get_last_touch_actor") and _ball.has_method("get_last_touch_age"):
			var lt_actor: Node3D = _ball.call("get_last_touch_actor") as Node3D
			var lt_age: float = float(_ball.call("get_last_touch_age"))
			if is_instance_valid(lt_actor) and lt_age <= 0.35 and _match_context.get_team_side(lt_actor) == MatchContext.TeamSide.HOME:
				poss_actor_cand = lt_actor
		if is_instance_valid(poss_actor_cand) and poss_actor_cand != _player and poss_actor_cand is OpponentController:
			var c_pos: Vector3 = poss_actor_cand.global_position
			var c_ball_dist: float = Vector2(c_pos.x - _ball.global_position.x, c_pos.z - _ball.global_position.z).length()
			if c_ball_dist <= 1.6:
				var c_slot: int = _home_ai_pool.find(poss_actor_cand as OpponentController)
				var blocked_bounce_back: bool = (c_slot == _last_switched_from_slot and _carrier_switch_cooldown > 0.0)
				if c_slot >= 0 and c_slot != _human_slot_index and not blocked_bounce_back:
					_activate_human_on_slot(c_slot)

	# Second-man press (Q / RB held off-ball while defending) & manual trigger run (E / L3) / Come Short (Ctrl+E).
	if _home_coordinator != null:
		var press_held: bool = Input.is_action_pressed("spin_left") or Input.is_action_pressed("second_man_press")
		if _state == MatchState.PLAYING and not is_spectator_mode() and _match_context != null and _match_context.possession == MatchContext.TeamPossession.AWAY and press_held:
			var press_slot: int = _find_best_presser_slot(_human_slot_index)
			_home_coordinator.forced_presser = _home_ai_pool[press_slot] if (press_slot >= 0 and press_slot < _home_ai_pool.size()) else null
		else:
			_home_coordinator.forced_presser = null
		var trigger_pressed: bool = Input.is_action_just_pressed("spin_right") or Input.is_action_just_pressed("trigger_run")
		if _state == MatchState.PLAYING and not is_spectator_mode() and _match_context != null and _match_context.possession == MatchContext.TeamPossession.HOME and trigger_pressed:
			var charging: bool = _player != null and _player.has_method("is_charging_kick") and bool(_player.call("is_charging_kick"))
			if not charging and _player != null and is_instance_valid(_aim_reticle):
				var aim_d := Vector3(_aim_reticle.global_position.x - _player.global_position.x, 0.0, _aim_reticle.global_position.z - _player.global_position.z)
				if aim_d.length_squared() > 0.1:
					aim_d = aim_d.normalized()
					var best_run: OpponentController = null
					var best_run_dot: float = 0.35
					for i: int in range(_home_ai_pool.size()):
						if i == _human_slot_index or bool(_sent_off_home_slots.get(i, false)):
							continue
						var m: OpponentController = _home_ai_pool[i]
						if not is_instance_valid(m):
							continue
						var to_m := Vector3(m.global_position.x - _player.global_position.x, 0.0, m.global_position.z - _player.global_position.z)
						if to_m.length() > 1.5:
							var dot_m: float = (to_m.normalized()).dot(aim_d)
							if dot_m > best_run_dot:
								best_run_dot = dot_m
								best_run = m
					if best_run != null:
						if Input.is_action_pressed("close_control"):
							_home_coordinator.trigger_come_short(best_run, 2.6)
						else:
							_home_coordinator.trigger_run(best_run, 2.8)

	_update_tactical_indicators()
	_update_player_nearest_opponent()

	match _state:
		MatchState.KICKOFF_WAIT:
			_process_kickoff_wait(delta)
		MatchState.SET_PIECE_WAIT:
			_process_set_piece_wait(delta)
		MatchState.GOAL_PAUSE:
			_process_goal_celebration(delta)
			_pause_timer -= delta
			if _pause_timer <= 0.0:
				_stop_goal_celebration()
				reset_for_kickoff()
		MatchState.HALF_TIME:
			if _match_menus != null and _match_menus.is_summary_visible():
				return
			_half_time_timer -= delta
			if _half_time_timer <= 0.0:
				_begin_second_half()
		MatchState.FULL_TIME:
			pass
		_:
			# MatchState.PLAYING
			_half_elapsed_real += delta
			var half_target_sec: float = half_duration_real_sec
			var match_clock_sec: float = (_half_elapsed_real / maxf(0.05, half_duration_real_sec)) * (45.0 * 60.0)
			var should_blow: bool = false
			if _ref_rules != null and _ball != null:
				should_blow = _ref_rules.should_blow_whistle(
					match_clock_sec,
					45.0 * 60.0,
					half_target_sec,
					_ball.global_position,
					pitch_half_extents.x,
					delta,
					_state == MatchState.PLAYING
				)
			else:
				should_blow = (_half_elapsed_real >= half_target_sec)
			if should_blow:
				if _match_half == 1:
					_state = MatchState.HALF_TIME
					_half_time_timer = maxf(0.5, half_time_duration)
					_set_all_ai_enabled(false)
					_clear_offside()
					if _ref_rules != null:
						_ref_rules.clear_advantage()
					if _match_audio != null:
						_match_audio.play_whistle_long()
					_show_banner("HALF TIME", 0.0)
					if _menus_interactive_mode and _match_menus != null and _match_stats != null:
						_match_menus.show_summary("HALF TIME", _home_score, _away_score, _match_stats.to_summary_dict(), false, false)
				else:
					_state = MatchState.FULL_TIME
					_set_all_ai_enabled(false)
					_clear_offside()
					if _ref_rules != null:
						_ref_rules.clear_advantage()
					if _match_audio != null:
						_match_audio.play_whistle_fulltime()
					if _match_mode == 1 and _home_score == _away_score:
						_show_banner("FULL TIME DRAW — PENALTIES!", 1.4)
						start_penalty_shootout()
					else:
						_show_banner("FULL TIME  Home %d - %d Away  (R: Rematch)" % [_home_score, _away_score], 0.0)
						if _menus_interactive_mode and _match_menus != null and _match_stats != null:
							_match_menus.show_summary("FULL TIME", _home_score, _away_score, _match_stats.to_summary_dict(), true, _home_score == _away_score)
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


func _setup_audio() -> void:
	_match_audio = get_node_or_null("MatchAudio") as MatchAudio
	if _match_audio == null:
		_match_audio = MATCH_AUDIO_SCRIPT.new() as MatchAudio
		_match_audio.name = "MatchAudio"
		add_child(_match_audio)


func _setup_tactical_indicators() -> void:
	var scene_root: Node = get_parent()
	if scene_root == null:
		return
	if _overhead_cursor == null:
		_overhead_cursor = MeshInstance3D.new()
		_overhead_cursor.name = "OverheadCursor"
		var cone := CylinderMesh.new()
		cone.top_radius = 0.22
		cone.bottom_radius = 0.01
		cone.height = 0.30
		cone.radial_segments = 4
		_overhead_cursor.mesh = cone
		var c_mat := StandardMaterial3D.new()
		c_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		c_mat.albedo_color = Color(1.0, 0.92, 0.14, 1.0)
		_overhead_cursor.material_override = c_mat
		_overhead_cursor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		scene_root.call_deferred("add_child", _overhead_cursor)
	if _ball_ground_shadow == null:
		_ball_ground_shadow = MeshInstance3D.new()
		_ball_ground_shadow.name = "BallGroundShadow"
		var bs_mesh := CylinderMesh.new()
		bs_mesh.top_radius = 0.30
		bs_mesh.bottom_radius = 0.30
		bs_mesh.height = 0.006
		bs_mesh.radial_segments = 16
		_ball_ground_shadow.mesh = bs_mesh
		var bs_mat := StandardMaterial3D.new()
		bs_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bs_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		bs_mat.albedo_color = Color(0.02, 0.05, 0.02, 0.58)
		_ball_ground_shadow.material_override = bs_mat
		_ball_ground_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		scene_root.call_deferred("add_child", _ball_ground_shadow)
	if _pass_target_ring == null:
		_pass_target_ring = MeshInstance3D.new()
		_pass_target_ring.name = "PassTargetRing"
		var pt := TorusMesh.new()
		pt.inner_radius = 0.56
		pt.outer_radius = 0.68
		pt.rings = 24
		pt.ring_segments = 4
		_pass_target_ring.mesh = pt
		var p_mat := StandardMaterial3D.new()
		p_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		p_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		p_mat.albedo_color = Color(0.32, 0.95, 1.0, 0.78)
		_pass_target_ring.material_override = p_mat
		_pass_target_ring.scale = Vector3(1.0, 0.12, 1.0)
		_pass_target_ring.visible = false
		_pass_target_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		scene_root.call_deferred("add_child", _pass_target_ring)
	if _next_switch_ring == null:
		_next_switch_ring = MeshInstance3D.new()
		_next_switch_ring.name = "NextSwitchRing"
		var nt := TorusMesh.new()
		nt.inner_radius = 0.50
		nt.outer_radius = 0.60
		nt.rings = 20
		nt.ring_segments = 4
		_next_switch_ring.mesh = nt
		_next_switch_mat = StandardMaterial3D.new()
		_next_switch_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_next_switch_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_next_switch_mat.albedo_color = Color(1.0, 0.78, 0.22, 0.42)
		_next_switch_ring.material_override = _next_switch_mat
		_next_switch_ring.scale = Vector3(1.0, 0.12, 1.0)
		_next_switch_ring.visible = false
		_next_switch_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		scene_root.call_deferred("add_child", _next_switch_ring)
	if _ground_charge_ring == null:
		_ground_charge_ring = MeshInstance3D.new()
		_ground_charge_ring.name = "GroundChargeRing"
		var gt := TorusMesh.new()
		gt.inner_radius = 0.68
		gt.outer_radius = 0.80
		gt.rings = 32
		gt.ring_segments = 4
		_ground_charge_ring.mesh = gt
		_ground_charge_mat = StandardMaterial3D.new()
		_ground_charge_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_ground_charge_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_ground_charge_mat.albedo_color = Color(0.22, 0.96, 0.50, 0.82)
		_ground_charge_ring.material_override = _ground_charge_mat
		_ground_charge_ring.scale = Vector3(1.0, 0.12, 1.0)
		_ground_charge_ring.visible = false
		_ground_charge_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		scene_root.call_deferred("add_child", _ground_charge_ring)
	if _penalty_target_ring == null:
		_penalty_target_ring = MeshInstance3D.new()
		_penalty_target_ring.name = "PenaltyTargetRing"
		var pr := TorusMesh.new()
		pr.inner_radius = 0.24
		pr.outer_radius = 0.32
		pr.rings = 24
		pr.ring_segments = 6
		_penalty_target_ring.mesh = pr
		var pr_mat := StandardMaterial3D.new()
		pr_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		pr_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		pr_mat.albedo_color = Color(1.0, 0.94, 0.24, 0.92)
		_penalty_target_ring.material_override = pr_mat
		_penalty_target_ring.rotation = Vector3(0.0, 0.0, PI * 0.5)
		_penalty_target_ring.visible = false
		_penalty_target_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		scene_root.call_deferred("add_child", _penalty_target_ring)
	if _fk_preview_dots.is_empty():
		var dot_mesh := SphereMesh.new()
		dot_mesh.radius = 0.11
		dot_mesh.height = 0.22
		var dot_mat := StandardMaterial3D.new()
		dot_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		dot_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		dot_mat.albedo_color = Color(1.0, 0.96, 0.52, 0.72)
		for di: int in range(6):
			var d := MeshInstance3D.new()
			d.name = "FKPreviewDot_%d" % di
			d.mesh = dot_mesh
			d.material_override = dot_mat
			d.visible = false
			d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			scene_root.call_deferred("add_child", d)
			_fk_preview_dots.append(d)


func _build_roster_identities() -> void:
	_home_identities.clear()
	_away_identities.clear()
	for i: int in range(10):
		var num: int = i + 2
		var height_scale: float = 1.02 if i <= 3 else (0.98 if (i == 4 or i == 7) else 1.0)
		_home_identities.append({
			"number": num,
			"name": HOME_ROSTER_NAMES[i % HOME_ROSTER_NAMES.size()],
			"skin_color": SKIN_PALETTE[(i * 3) % SKIN_PALETTE.size()],
			"hair_color": HAIR_PALETTE[(i * 2 + 1) % HAIR_PALETTE.size()],
			"boot_color": BOOT_PALETTE[i % BOOT_PALETTE.size()],
			"height_scale": height_scale,
			"build_scale": height_scale,
			"number_color": Color(0.96, 0.98, 1.0, 1.0),
		})
		_away_identities.append({
			"number": num,
			"name": AWAY_ROSTER_NAMES[i % AWAY_ROSTER_NAMES.size()],
			"skin_color": SKIN_PALETTE[(i * 2 + 1) % SKIN_PALETTE.size()],
			"hair_color": HAIR_PALETTE[(i * 3) % HAIR_PALETTE.size()],
			"boot_color": BOOT_PALETTE[(i + 2) % BOOT_PALETTE.size()],
			"height_scale": height_scale,
			"build_scale": height_scale,
			"number_color": Color(0.98, 0.96, 0.92, 1.0),
		})
	_home_bench.clear()
	for bi: int in range(MAX_SUBS_PER_TEAM):
		_home_bench.append({
			"number": 12 + bi,
			"name": BENCH_ROSTER_NAMES[bi % BENCH_ROSTER_NAMES.size()],
			"role": BENCH_ROLES[bi % BENCH_ROLES.size()],
			"used": false,
			"skin_color": SKIN_PALETTE[(bi + 1) % SKIN_PALETTE.size()],
			"hair_color": HAIR_PALETTE[(bi * 2) % HAIR_PALETTE.size()],
			"boot_color": BOOT_PALETTE[(bi + 3) % BOOT_PALETTE.size()],
			"height_scale": 1.0,
			"build_scale": 1.0,
			"number_color": Color(0.96, 0.98, 1.0, 1.0),
		})
	_subs_remaining = MAX_SUBS_PER_TEAM


func _setup_broadcast_hud_styles() -> void:
	var hud: Node = _resolve_node(NodePath(""), "../HUD")
	if hud == null:
		return
	var score_panel := hud.get_node_or_null("ScorePanel") as Control
	if score_panel != null:
		score_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
		score_panel.offset_left = 18.0
		score_panel.offset_top = 14.0
		score_panel.offset_right = 278.0
		score_panel.offset_bottom = 72.0
		if score_panel is ColorRect:
			(score_panel as ColorRect).color = Color(0.0, 0.0, 0.0, 0.0)
		var sp_bg := Panel.new()
		sp_bg.name = "BroadcastScoreBg"
		sp_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
		sp_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.05, 0.08, 0.13, 0.86)
		sb.border_color = Color(0.88, 0.93, 1.0, 0.25)
		sb.set_border_width_all(1)
		sb.border_width_top = 3
		sb.set_corner_radius_all(6)
		sp_bg.add_theme_stylebox_override("panel", sb)
		score_panel.add_child(sp_bg)
		score_panel.move_child(sp_bg, 0)
		# Team color accent bars.
		var home_bar := ColorRect.new()
		home_bar.color = HOME_KIT_JERSEY
		home_bar.position = Vector2(0, 3)
		home_bar.size = Vector2(6, 55)
		home_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		score_panel.add_child(home_bar)
		var away_bar := ColorRect.new()
		away_bar.color = AWAY_KIT_JERSEY
		away_bar.position = Vector2(254, 3)
		away_bar.size = Vector2(6, 55)
		away_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		score_panel.add_child(away_bar)
		if _score_label != null:
			_score_label.offset_left = 10.0
			_score_label.offset_top = 4.0
			_score_label.offset_right = 250.0
			_score_label.offset_bottom = 36.0
		if _clock_label != null:
			_clock_label.offset_left = 10.0
			_clock_label.offset_top = 35.0
			_clock_label.offset_right = 250.0
			_clock_label.offset_bottom = 55.0

	var stam_panel := hud.get_node_or_null("StaminaPanel") as Control
	if stam_panel != null:
		stam_panel.offset_left = 18.0
		stam_panel.offset_top = -92.0
		stam_panel.offset_right = 252.0
		stam_panel.offset_bottom = -16.0
		if stam_panel is ColorRect:
			(stam_panel as ColorRect).color = Color(0.0, 0.0, 0.0, 0.0)
		var pbg := Panel.new()
		pbg.name = "PlayerCardBg"
		pbg.set_anchors_preset(Control.PRESET_FULL_RECT)
		pbg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var psb := StyleBoxFlat.new()
		psb.bg_color = Color(0.05, 0.08, 0.13, 0.84)
		psb.border_color = Color(0.24, 0.62, 1.0, 0.55)
		psb.set_border_width_all(1)
		psb.border_width_left = 4
		psb.set_corner_radius_all(6)
		pbg.add_theme_stylebox_override("panel", psb)
		stam_panel.add_child(pbg)
		stam_panel.move_child(pbg, 0)
		if _stamina_role_label != null:
			_stamina_role_label.offset_left = 12.0
			_stamina_role_label.offset_top = 6.0
			_stamina_role_label.offset_right = 222.0
			_stamina_role_label.offset_bottom = 26.0
		if _stamina_bar != null:
			_stamina_bar.offset_left = 12.0
			_stamina_bar.offset_top = 31.0
			_stamina_bar.offset_right = 222.0
			_stamina_bar.offset_bottom = 41.0
			var st_bg := StyleBoxFlat.new()
			st_bg.bg_color = Color(0.14, 0.18, 0.24, 0.90)
			st_bg.set_corner_radius_all(3)
			var st_fill := StyleBoxFlat.new()
			st_fill.bg_color = Color(0.95, 0.98, 1.0, 1.0)
			st_fill.set_corner_radius_all(3)
			_stamina_bar.add_theme_stylebox_override("background", st_bg)
			_stamina_bar.add_theme_stylebox_override("fill", st_fill)
		_power_bar = ProgressBar.new()
		_power_bar.name = "PowerBar"
		_power_bar.show_percentage = false
		_power_bar.offset_left = 12.0
		_power_bar.offset_top = 46.0
		_power_bar.offset_right = 222.0
		_power_bar.offset_bottom = 55.0
		_power_bar.value = 0.0
		var pw_bg := StyleBoxFlat.new()
		pw_bg.bg_color = Color(0.12, 0.16, 0.22, 0.85)
		pw_bg.set_corner_radius_all(3)
		var pw_fill := StyleBoxFlat.new()
		pw_fill.bg_color = Color(1.0, 1.0, 1.0, 1.0)
		pw_fill.set_corner_radius_all(3)
		_power_bar.add_theme_stylebox_override("background", pw_bg)
		_power_bar.add_theme_stylebox_override("fill", pw_fill)
		stam_panel.add_child(_power_bar)
		var help_hint := Label.new()
		help_hint.text = "[H] Controls   [F3] Debug"
		help_hint.offset_left = 12.0
		help_hint.offset_top = 56.0
		help_hint.offset_right = 222.0
		help_hint.offset_bottom = 72.0
		var ls := LabelSettings.new()
		ls.font_size = 10
		ls.font_color = Color(0.76, 0.84, 0.94, 0.72)
		help_hint.label_settings = ls
		stam_panel.add_child(help_hint)

	if _status_label != null:
		_status_label.visible = false
	if _controls_hint_label != null:
		_controls_hint_label.visible = false


func _setup_pitch_atmosphere() -> void:
	var scene_root: Node = get_parent()
	if scene_root == null:
		return
	var env_props := scene_root.get_node_or_null("PitchDetails") as Node3D
	if env_props != null:
		return
	env_props = Node3D.new()
	env_props.name = "PitchDetails"
	scene_root.call_deferred("add_child", env_props)

	# 4 slender white corner flags with bright pennants.
	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = 0.03
	pole_mesh.bottom_radius = 0.035
	pole_mesh.height = 1.55
	pole_mesh.radial_segments = 8
	var pole_mat := StandardMaterial3D.new()
	pole_mat.albedo_color = Color(0.96, 0.97, 0.98, 1.0)
	pole_mesh.material = pole_mat

	var flag_mesh := BoxMesh.new()
	flag_mesh.size = Vector3(0.45, 0.30, 0.03)
	var flag_mat := StandardMaterial3D.new()
	flag_mat.albedo_color = Color(0.96, 0.78, 0.14, 1.0)
	flag_mesh.material = flag_mat

	var corners: Array[Vector3] = [
		Vector3(-pitch_half_extents.x, 0.0, -pitch_half_extents.y),
		Vector3(pitch_half_extents.x, 0.0, -pitch_half_extents.y),
		Vector3(-pitch_half_extents.x, 0.0, pitch_half_extents.y),
		Vector3(pitch_half_extents.x, 0.0, pitch_half_extents.y),
	]
	for ci: int in range(corners.size()):
		var c: Vector3 = corners[ci]
		var pole := MeshInstance3D.new()
		pole.name = "CornerPole_%d" % ci
		pole.mesh = pole_mesh
		pole.position = c + Vector3(0.0, 0.775, 0.0)
		env_props.add_child(pole)
		var pennant := MeshInstance3D.new()
		pennant.name = "CornerFlag_%d" % ci
		pennant.mesh = flag_mesh
		pennant.position = c + Vector3(0.22 if c.x < 0.0 else -0.22, 1.38, 0.0)
		env_props.add_child(pennant)

	# Low-profile unbranded perimeter boards for broadcast depth and framing.
	var board_mat := StandardMaterial3D.new()
	board_mat.albedo_color = Color(0.07, 0.11, 0.18, 1.0)
	board_mat.roughness = 0.55
	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = Color(0.22, 0.48, 0.82, 1.0)
	trim_mat.roughness = 0.45

	var side_board_mesh := BoxMesh.new()
	side_board_mesh.size = Vector3(114.0, 0.95, 0.25)
	side_board_mesh.material = board_mat
	var side_trim_mesh := BoxMesh.new()
	side_trim_mesh.size = Vector3(114.0, 0.14, 0.28)
	side_trim_mesh.material = trim_mat

	for z_sign: float in [-1.0, 1.0]:
		var b := MeshInstance3D.new()
		b.mesh = side_board_mesh
		b.position = Vector3(0.0, 0.475, z_sign * (pitch_half_extents.y + 4.8))
		env_props.add_child(b)
		var tr := MeshInstance3D.new()
		tr.mesh = side_trim_mesh
		tr.position = Vector3(0.0, 0.88, z_sign * (pitch_half_extents.y + 4.8))
		env_props.add_child(tr)

	var end_board_mesh := BoxMesh.new()
	end_board_mesh.size = Vector3(0.25, 0.95, 78.0)
	end_board_mesh.material = board_mat
	for x_sign: float in [-1.0, 1.0]:
		var eb := MeshInstance3D.new()
		eb.mesh = end_board_mesh
		eb.position = Vector3(x_sign * (pitch_half_extents.x + 6.5), 0.475, 0.0)
		env_props.add_child(eb)

	# Authentic penalty D-arcs (radius 9.15m around penalty spots +/-41.5m) & 4 corner quadrant arcs.
	var arc_mat := StandardMaterial3D.new()
	arc_mat.albedo_color = Color(0.95, 0.96, 0.95, 1.0)
	arc_mat.roughness = 0.85
	env_props.add_child(_build_arc_strip(Vector3(41.5, 0.018, 0.0), 9.15, PI - 0.927, PI + 0.927, 24, 0.16, arc_mat, "EastPenaltyArc"))
	env_props.add_child(_build_arc_strip(Vector3(-41.5, 0.018, 0.0), 9.15, -0.927, 0.927, 24, 0.16, arc_mat, "WestPenaltyArc"))
	env_props.add_child(_build_arc_strip(Vector3(-52.42, 0.018, -33.92), 1.0, 0.0, PI * 0.5, 10, 0.14, arc_mat, "CornerArcNW"))
	env_props.add_child(_build_arc_strip(Vector3(52.42, 0.018, -33.92), 1.0, PI * 0.5, PI, 10, 0.14, arc_mat, "CornerArcNE"))
	env_props.add_child(_build_arc_strip(Vector3(52.42, 0.018, 33.92), 1.0, PI, PI * 1.5, 10, 0.14, arc_mat, "CornerArcSE"))
	env_props.add_child(_build_arc_strip(Vector3(-52.42, 0.018, 33.92), 1.0, PI * 1.5, TAU, 10, 0.14, arc_mat, "CornerArcSW"))

	# Minimalist low-poly stadium bowl silhouette (north, east, west only — south left open for broadcast camera) + 4 floodlights.
	var stadium_root := Node3D.new()
	stadium_root.name = "StadiumBackdrop"
	env_props.add_child(stadium_root)

	var concrete_mat := StandardMaterial3D.new()
	concrete_mat.albedo_color = Color(0.18, 0.21, 0.26, 1.0)
	concrete_mat.roughness = 0.88
	var seat_band_a := StandardMaterial3D.new()
	seat_band_a.albedo_color = Color(0.13, 0.26, 0.44, 1.0)
	seat_band_a.roughness = 0.72
	var seat_band_b := StandardMaterial3D.new()
	seat_band_b.albedo_color = Color(0.16, 0.22, 0.30, 1.0)
	seat_band_b.roughness = 0.78
	var roof_mat := StandardMaterial3D.new()
	roof_mat.albedo_color = Color(0.14, 0.16, 0.20, 1.0)
	roof_mat.roughness = 0.65

	# North grandstand (3 stepped tiers + overhanging roof canopy).
	for tier: int in range(3):
		var t_mesh := BoxMesh.new()
		t_mesh.size = Vector3(132.0, 3.2, 4.2)
		t_mesh.material = seat_band_a if (tier % 2 == 0) else seat_band_b
		var t_node := MeshInstance3D.new()
		t_node.mesh = t_mesh
		t_node.position = Vector3(0.0, 1.6 + float(tier) * 2.8, -(pitch_half_extents.y + 9.2 + float(tier) * 3.8))
		t_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		stadium_root.add_child(t_node)
	var n_roof := MeshInstance3D.new()
	var n_roof_m := BoxMesh.new()
	n_roof_m.size = Vector3(136.0, 0.8, 12.0)
	n_roof_m.material = roof_mat
	n_roof.mesh = n_roof_m
	n_roof.position = Vector3(0.0, 13.8, -(pitch_half_extents.y + 13.8))
	n_roof.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stadium_root.add_child(n_roof)

	# East and West behind-goal stands.
	for x_sign: float in [-1.0, 1.0]:
		for tier: int in range(3):
			var et_mesh := BoxMesh.new()
			et_mesh.size = Vector3(4.2, 3.0, 88.0)
			et_mesh.material = seat_band_b if (tier % 2 == 0) else concrete_mat
			var et_node := MeshInstance3D.new()
			et_node.mesh = et_mesh
			et_node.position = Vector3(x_sign * (pitch_half_extents.x + 11.2 + float(tier) * 3.8), 1.5 + float(tier) * 2.6, 0.0)
			et_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			stadium_root.add_child(et_node)

	# 4 corner floodlight towers with soft emissive lamp banks.
	var tower_mat := StandardMaterial3D.new()
	tower_mat.albedo_color = Color(0.28, 0.31, 0.36, 1.0)
	tower_mat.metallic = 0.55
	tower_mat.roughness = 0.42
	var lamp_mat := StandardMaterial3D.new()
	lamp_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lamp_mat.albedo_color = Color(1.0, 0.97, 0.88, 1.0)
	var tower_mesh := CylinderMesh.new()
	tower_mesh.top_radius = 0.35
	tower_mesh.bottom_radius = 0.65
	tower_mesh.height = 28.0
	tower_mesh.radial_segments = 8
	tower_mesh.material = tower_mat
	var bank_mesh := BoxMesh.new()
	bank_mesh.size = Vector3(4.2, 2.2, 0.6)
	bank_mesh.material = lamp_mat

	for cx: float in [-1.0, 1.0]:
		for cz: float in [-1.0, 1.0]:
			var tx: float = cx * (pitch_half_extents.x + 13.5)
			var tz: float = cz * (pitch_half_extents.y + 11.5)
			var pole := MeshInstance3D.new()
			pole.mesh = tower_mesh
			pole.position = Vector3(tx, 14.0, tz)
			pole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			stadium_root.add_child(pole)
			var bank := MeshInstance3D.new()
			bank.mesh = bank_mesh
			bank.position = Vector3(tx, 27.6, tz)
			bank.look_at_from_position(bank.position, Vector3(0.0, 0.0, 0.0), Vector3.UP)
			bank.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			stadium_root.add_child(bank)


func _build_arc_strip(center: Vector3, radius: float, start_angle: float, end_angle: float, segments: int, width: float, mat: Material, node_name: String) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half_w: float = width * 0.5
	for i: int in range(segments):
		var a0: float = lerpf(start_angle, end_angle, float(i) / float(segments))
		var a1: float = lerpf(start_angle, end_angle, float(i + 1) / float(segments))
		var p0_in := center + Vector3(cos(a0) * (radius - half_w), 0.0, sin(a0) * (radius - half_w))
		var p0_out := center + Vector3(cos(a0) * (radius + half_w), 0.0, sin(a0) * (radius + half_w))
		var p1_in := center + Vector3(cos(a1) * (radius - half_w), 0.0, sin(a1) * (radius - half_w))
		var p1_out := center + Vector3(cos(a1) * (radius + half_w), 0.0, sin(a1) * (radius + half_w))
		st.set_normal(Vector3.UP)
		st.add_vertex(p0_in)
		st.add_vertex(p0_out)
		st.add_vertex(p1_out)
		st.add_vertex(p0_in)
		st.add_vertex(p1_out)
		st.add_vertex(p1_in)
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _setup_goal_net_materials() -> void:
	var scene_root: Node = get_parent()
	if scene_root == null:
		return
	var east_net: Node = scene_root.get_node_or_null("EastGoal/GoalNet")
	if east_net != null:
		for ch: Node in east_net.get_children():
			if ch is MeshInstance3D:
				var mi := ch as MeshInstance3D
				if _east_net_mat == null:
					var base_m: Material = mi.get_active_material(0)
					if base_m is ShaderMaterial:
						_east_net_mat = (base_m as ShaderMaterial).duplicate() as ShaderMaterial
				if _east_net_mat != null:
					mi.material_override = _east_net_mat
	var west_net: Node = scene_root.get_node_or_null("WestGoal/GoalNet")
	if west_net != null:
		for ch: Node in west_net.get_children():
			if ch is MeshInstance3D:
				var mi := ch as MeshInstance3D
				if _west_net_mat == null:
					var base_m: Material = mi.get_active_material(0)
					if base_m is ShaderMaterial:
						_west_net_mat = (base_m as ShaderMaterial).duplicate() as ShaderMaterial
				if _west_net_mat != null:
					mi.material_override = _west_net_mat


func _setup_vfx() -> void:
	var scene_root: Node = get_parent()
	if scene_root == null:
		return
	_match_vfx = scene_root.get_node_or_null("MatchVFX") as MatchVFX
	if _match_vfx == null:
		_match_vfx = MATCH_VFX_SCRIPT.new() as MatchVFX
		_match_vfx.name = "MatchVFX"
		scene_root.call_deferred("add_child", _match_vfx)


func _ensure_ground_shadow(actor: Node3D) -> void:
	if actor == null or actor.get_node_or_null("PlayerGroundShadow") != null:
		return
	var sh := PLAYER_GROUND_SHADOW_SCRIPT.new() as MeshInstance3D
	sh.name = "PlayerGroundShadow"
	actor.add_child(sh)


func _update_tactical_indicators() -> void:
	if is_instance_valid(_ball_ground_shadow) and is_instance_valid(_ball):
		var bp: Vector3 = _ball.global_position
		var h_norm: float = clampf((bp.y - 0.20) / 4.0, 0.0, 1.0)
		var sh_scale: float = lerpf(1.05, 0.55, h_norm)
		_ball_ground_shadow.visible = true
		_ball_ground_shadow.global_position = Vector3(bp.x, 0.02, bp.z)
		_ball_ground_shadow.scale = Vector3(sh_scale, 1.0, sh_scale)
	if is_instance_valid(_overhead_cursor):
		var show_cur: bool = (not is_spectator_mode()) and is_instance_valid(_player) and _player.visible
		_overhead_cursor.visible = show_cur
		if show_cur:
			var bob: float = sin(float(Time.get_ticks_msec()) * 0.006) * 0.05
			_overhead_cursor.global_position = Vector3(_player.global_position.x, 2.20 + bob, _player.global_position.z)

	if is_instance_valid(_ground_charge_ring):
		var charging_now: bool = (not is_spectator_mode()) and is_instance_valid(_player) and _player.has_method("is_charging_kick") and bool(_player.call("is_charging_kick"))
		_ground_charge_ring.visible = charging_now
		if charging_now:
			var ch_val: float = clampf(float(_player.call("get_kick_charge")), 0.0, 1.0)
			_ground_charge_ring.global_position = Vector3(_player.global_position.x, 0.032, _player.global_position.z)
			var rs: float = lerpf(0.85, 1.38, ch_val)
			_ground_charge_ring.scale = Vector3(rs, 0.12, rs)
			if _ground_charge_mat != null:
				var g_col: Color = Color(0.22, 0.96, 0.48, 0.78).lerp(Color(1.0, 0.74, 0.12, 0.88), minf(1.0, ch_val * 1.4)) if ch_val < 0.7 else Color(1.0, 0.74, 0.12, 0.88).lerp(Color(1.0, 0.22, 0.20, 0.94), (ch_val - 0.7) / 0.3)
				_ground_charge_mat.albedo_color = g_col

	# Free-kick curved trajectory preview dots & penalty goal target marker.
	var show_fk_arc: bool = (_state == MatchState.SET_PIECE_WAIT and _set_piece_type == SetPieceType.FREE_KICK and _set_piece_team == MatchContext.TeamSide.HOME and not is_spectator_mode() and is_instance_valid(_aim_reticle))
	for di: int in range(_fk_preview_dots.size()):
		var dot: MeshInstance3D = _fk_preview_dots[di]
		if not is_instance_valid(dot):
			continue
		dot.visible = show_fk_arc
		if show_fk_arc:
			var t: float = float(di + 1) / float(_fk_preview_dots.size())
			var aim_p := Vector3(_aim_reticle.global_position.x, 0.0, _aim_reticle.global_position.z)
			var d_vec: Vector3 = aim_p - _set_piece_spot
			var d_len: float = minf(d_vec.length(), 14.0)
			var f_dir: Vector3 = d_vec.normalized() if d_vec.length_squared() > 0.05 else Vector3.RIGHT
			var right_f: Vector3 = f_dir.cross(Vector3.UP).normalized()
			var spin_v: float = (1.0 if Input.is_action_pressed("spin_left") else 0.0) - (1.0 if Input.is_action_pressed("spin_right") else 0.0)
			var curve_off: Vector3 = right_f * (-spin_v * 1.4 * sin(t * PI))
			var arc_y: float = 0.24 + sin(t * PI) * 2.2
			dot.global_position = _set_piece_spot + f_dir * (d_len * t) + curve_off + Vector3(0.0, arc_y, 0.0)

	if is_instance_valid(_penalty_target_ring):
		var show_pen_ret: bool = (_state == MatchState.SET_PIECE_WAIT and _set_piece_type == SetPieceType.PENALTY_KICK and _set_piece_team == MatchContext.TeamSide.HOME and not is_spectator_mode() and is_instance_valid(_aim_reticle))
		_penalty_target_ring.visible = show_pen_ret
		if show_pen_ret:
			var pen_z: float = clampf(_aim_reticle.global_position.z, -3.1, 3.1)
			var ch_y: float = float(_player.call("get_kick_charge")) if (is_instance_valid(_player) and _player.has_method("get_kick_charge")) else 0.35
			var pen_y: float = lerpf(0.55, 2.05, clampf(ch_y, 0.0, 1.0))
			_penalty_target_ring.global_position = Vector3(GOAL_LINE_X - 0.15, pen_y, pen_z)

	if is_instance_valid(_pass_target_ring):
		var target: Node3D = null
		var away_has_ball: bool = _match_context != null and _match_context.possession == MatchContext.TeamPossession.AWAY
		if not away_has_ball and not is_spectator_mode() and is_instance_valid(_player) and _player.has_method("get_locked_pass_target"):
			target = _player.call("get_locked_pass_target") as Node3D
		if is_instance_valid(target) and target != _player:
			_pass_target_ring.visible = true
			_pass_target_ring.global_position = Vector3(target.global_position.x, 0.035, target.global_position.z)
		else:
			_pass_target_ring.visible = false

	if is_instance_valid(_next_switch_ring):
		var show_next: bool = (not is_spectator_mode()) and _match_context != null and _match_context.possession == MatchContext.TeamPossession.AWAY
		if show_next:
			var is_pressing: bool = _home_coordinator != null and is_instance_valid(_home_coordinator.forced_presser)
			var mate: CharacterBody3D = _home_coordinator.forced_presser if is_pressing else null
			if mate == null:
				var ns_slot: int = _find_closest_home_slot_to_ball(_human_slot_index)
				if ns_slot >= 0 and ns_slot < _home_ai_pool.size():
					mate = _home_ai_pool[ns_slot]
			if is_instance_valid(mate):
				_next_switch_ring.visible = true
				_next_switch_ring.global_position = Vector3(mate.global_position.x, 0.03, mate.global_position.z)
				if _next_switch_mat != null:
					_next_switch_mat.albedo_color = Color(1.0, 0.45, 0.12, 0.88) if is_pressing else Color(1.0, 0.82, 0.28, 0.40)
			else:
				_next_switch_ring.visible = false
		else:
			_next_switch_ring.visible = false


func _configure_existing_nodes() -> void:
	if _east_goal_zone != null:
		_east_goal_zone.set("goal_line_x", GOAL_LINE_X)
		_east_goal_zone.set("hide_volume_when_idle", true)
	if _west_goal_zone != null:
		_west_goal_zone.set("goal_line_x", GOAL_LINE_X)
		_west_goal_zone.set("hide_volume_when_idle", true)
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
		if pvis != null and pvis.has_method("apply_player_identity") and PLAYER_START_SLOT < _home_identities.size():
			pvis.call("apply_player_identity", _home_identities[PLAYER_START_SLOT])
		_ensure_ground_shadow(_player)
		if pvis != null and pvis.has_method("bind_ball") and _ball != null:
			pvis.call("bind_ball", _ball)
		if _player.has_method("set_match_context"):
			_player.call("set_match_context", _match_context)
	if _aim_reticle != null and _aim_reticle.has_method("set_match_context"):
		_aim_reticle.call("set_match_context", _match_context)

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
		_ensure_ground_shadow(_home_gk)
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
		_ensure_ground_shadow(_away_gk)
		_away_gk.reset_physics_interpolation()

	if _ball != null:
		_ball.set("spawn_position", ball_kickoff_pos)
		_ball.set("out_of_bounds_enabled", true)
		if _ball.has_method("set_match_context"):
			_ball.call("set_match_context", _match_context)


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
	ai.collision_mask = 1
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
	if ai.has_signal(&"foul_committed"):
		ai.connect(&"foul_committed", Callable(self, "_on_foul_committed"))

	if vis.has_method("apply_kit_colors"):
		vis.call("apply_kit_colors", jersey_color, shorts_color, socks_color)
	if vis.has_method("apply_player_identity"):
		var id_list: Array[Dictionary] = _home_identities if side == MatchContext.TeamSide.HOME else _away_identities
		if slot_idx >= 0 and slot_idx < id_list.size():
			vis.call("apply_player_identity", id_list[slot_idx])
	_ensure_ground_shadow(ai)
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
	_away_outfield.clear()
	_all_actors.clear()
	for i: int in range(_home_ai_pool.size()):
		if bool(_sent_off_home_slots.get(i, false)):
			continue
		if i == _human_slot_index and _player != null:
			_home_outfield.append(_player)
			_all_actors.append(_player)
		elif is_instance_valid(_home_ai_pool[i]):
			_home_outfield.append(_home_ai_pool[i])
			_all_actors.append(_home_ai_pool[i])
	if _home_gk != null:
		_all_actors.append(_home_gk)
	for j: int in range(_away_ai_players.size()):
		if bool(_sent_off_away_slots.get(j, false)):
			continue
		var opp: OpponentController = _away_ai_players[j]
		if is_instance_valid(opp):
			_away_outfield.append(opp)
			_all_actors.append(opp)
	if _away_gk != null:
		_all_actors.append(_away_gk)
	_sync_home_ai_human_defer()


func _sync_home_ai_human_defer() -> void:
	var should_defer: bool = not is_spectator_mode()
	for mate: OpponentController in _home_ai_pool:
		if is_instance_valid(mate):
			mate.human_team_defer_on_ball = should_defer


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
		if _ball.has_signal(&"ball_out_of_bounds"):
			_ball.connect(&"ball_out_of_bounds", Callable(self, "_on_ball_out_of_bounds"))
		if _ball.has_signal(&"ball_net_hit"):
			_ball.connect(&"ball_net_hit", Callable(self, "_on_ball_net_hit"))
		if _ball.has_signal(&"ball_post_hit"):
			_ball.connect(&"ball_post_hit", Callable(self, "_on_ball_post_hit"))

	if _east_goal_zone != null and _east_goal_zone.has_signal(&"goal_scored"):
		_east_goal_zone.connect(&"goal_scored", Callable(self, "_on_goal_scored"))
	if _west_goal_zone != null and _west_goal_zone.has_signal(&"goal_scored"):
		_west_goal_zone.connect(&"goal_scored", Callable(self, "_on_goal_scored"))
	if _player != null and _player.has_signal(&"standing_tackle_started"):
		_player.connect(&"standing_tackle_started", Callable(self, "_on_actor_tackle_started").bind(_player))
	if _player != null and _player.has_signal(&"foul_committed"):
		_player.connect(&"foul_committed", Callable(self, "_on_foul_committed"))
	if _player != null and _player.has_signal(&"pass_targeted"):
		_player.connect(&"pass_targeted", Callable(self, "_on_human_pass_targeted"))
	if _player != null and _player.has_signal(&"give_and_go_requested"):
		_player.connect(&"give_and_go_requested", Callable(self, "_on_give_and_go_requested"))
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
		pos.x = minf(pos.x, -1.6)
	else:
		pos.x = maxf(pos.x, 1.6)
	pos.y = 0.0
	# Keep non-kicking players outside the center circle on kickoff.
	var r: float = sqrt(pos.x * pos.x + pos.z * pos.z)
	if side != _kickoff_team and r < CENTER_CIRCLE_CLEARANCE:
		var push_x: float = float(side) * sqrt(maxf(0.0, CENTER_CIRCLE_CLEARANCE * CENTER_CIRCLE_CLEARANCE - pos.z * pos.z))
		pos.x = push_x if absf(push_x) > 1.6 else float(side) * CENTER_CIRCLE_CLEARANCE
	elif side == _kickoff_team and slot_idx == PLAYER_START_SLOT:
		pos = Vector3(float(side) * 0.78, 0.0, 0.0)
	elif side == _kickoff_team and slot_idx == 9:
		pos = Vector3(float(side) * 1.6, 0.0, 3.2 if side < 0 else -3.2)
	elif side == _kickoff_team and r < CENTER_CIRCLE_CLEARANCE and slot_idx != PLAYER_START_SLOT and slot_idx != 9:
		pos.x = float(side) * maxf(absf(pos.x), CENTER_CIRCLE_CLEARANCE)
	return pos


func _update_player_nearest_opponent() -> void:
	if _player == null or _ball == null or not _player.has_method("set_opponent"):
		return
	var ball_pos: Vector3 = _ball.global_position
	var player_pos: Vector3 = _player.global_position
	var nearest: CharacterBody3D = null
	var best_dist_sq: float = INF
	var sorted_opps: Array[CharacterBody3D] = []
	for opp: OpponentController in _away_ai_players:
		if not is_instance_valid(opp):
			continue
		sorted_opps.append(opp)
		var dx: float = opp.global_position.x - ball_pos.x
		var dz: float = opp.global_position.z - ball_pos.z
		var d_sq: float = dx * dx + dz * dz
		if d_sq < best_dist_sq:
			best_dist_sq = d_sq
			nearest = opp
	_player.call("set_opponent", nearest)
	if _player.has_method("set_nearby_opponents"):
		sorted_opps.sort_custom(func(a: CharacterBody3D, b: CharacterBody3D) -> bool:
			var adx: float = a.global_position.x - player_pos.x
			var adz: float = a.global_position.z - player_pos.z
			var bdx: float = b.global_position.x - player_pos.x
			var bdz: float = b.global_position.z - player_pos.z
			return adx * adx + adz * adz < bdx * bdx + bdz * bdz
		)
		var nearby: Array[CharacterBody3D] = []
		for k: int in range(mini(3, sorted_opps.size())):
			nearby.append(sorted_opps[k])
		_player.call("set_nearby_opponents", nearby)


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


func _on_human_pass_targeted(_passer: Node3D, receiver: Node3D, _kick_type: StringName) -> void:
	if not is_instance_valid(receiver) or not (receiver is CharacterBody3D):
		return
	var rec_body := receiver as CharacterBody3D
	if _match_context != null:
		_match_context.set_pass_in_flight(rec_body, MatchContext.TeamSide.HOME)
	if _home_coordinator != null:
		_home_coordinator.notify_team_pass(_player, rec_body)
	if _auto_switch_on_pass and not is_spectator_mode() and receiver is OpponentController:
		var slot_idx: int = _home_ai_pool.find(receiver as OpponentController)
		if slot_idx >= 0 and slot_idx != _human_slot_index:
			_pending_receiver_switch_slot = slot_idx
			_pending_receiver_switch_elapsed = 0.0
			_pending_receiver_pass_origin = _ball.global_position if is_instance_valid(_ball) else _passer.global_position
			_human_passed_timer = 0.0


func _on_give_and_go_requested(_passer: Node3D, _receiver: Node3D) -> void:
	if _human_slot_index >= 0:
		_pending_give_and_go_slot = _human_slot_index


func _on_actor_kick_executed(actor: Node3D, _contact_world_pos: Vector3, _kick_dir: Vector3, kick_type: StringName, _spin_vec: Vector3) -> void:
	if is_instance_valid(actor):
		_last_kicker_actor = actor
	if _shootout != null and _shootout.is_active() and _shootout.phase == PenaltyShootout.Phase.WAIT_SHOT:
		_shootout.mark_ball_kicked()
	if _match_stats != null and _match_context != null and is_instance_valid(actor):
		var kt_side: int = _match_context.get_team_side(actor)
		var st_idx: int = 0 if kt_side == MatchContext.TeamSide.HOME else 1
		var k_meta: Dictionary = _actor_meta(actor)
		if kick_type == &"shot":
			var goal_x: float = _match_context.get_attack_goal_x(kt_side)
			var to_goal_x: float = goal_x - _contact_world_pos.x
			var on_tgt: bool = false
			if _kick_dir.x * to_goal_x > 0.1 and absf(_kick_dir.x) > 0.08:
				var t_hit: float = to_goal_x / _kick_dir.x
				var hit_z: float = _contact_world_pos.z + _kick_dir.z * t_hit
				on_tgt = absf(hit_z) <= _match_context.goal_mouth_half_z + 0.35
			_match_stats.record_shot(st_idx, on_tgt, str(k_meta["key"]), int(k_meta["number"]), str(k_meta["name"]))
		elif kick_type == &"pass" or kick_type == &"lob" or kick_type == &"through":
			_match_stats.record_pass_attempt(st_idx, str(k_meta["key"]), int(k_meta["number"]), str(k_meta["name"]))
			if _ref_rules != null and _state == MatchState.PLAYING:
				var own_gx: float = _match_context.get_defend_goal_x(kt_side)
				if (_kick_dir.x * (own_gx - _contact_world_pos.x)) > 0.25 and absf(_contact_world_pos.x - own_gx) < 28.0:
					_ref_rules.notify_backpass(kt_side, _contact_world_pos, kick_type)
	if _match_audio != null:
		_match_audio.play_kick(kick_type)
	if kick_type == &"shot" and _camera != null and _camera.has_method("add_impact_shake"):
		_camera.call("add_impact_shake", 0.24, 0.18)
	if _match_vfx != null and kick_type == &"shot":
		_match_vfx.spawn_turf_burst(_contact_world_pos, _kick_dir, 1.1)
	if _capture_manager != null:
		var actor_name: String = actor.name if is_instance_valid(actor) else "unknown"
		var ev_type: String = "pass"
		if kick_type == &"shot":
			ev_type = "shot"
		elif kick_type == &"lob":
			ev_type = "lob"
		_capture_manager.record_event(ev_type, actor_name)
	if _state == MatchState.KICKOFF_WAIT:
		_begin_play_from_restart()
		return
	if _state == MatchState.SET_PIECE_WAIT:
		var was_throw_in: bool = (_set_piece_type == SetPieceType.THROW_IN)
		var was_direct_restart: bool = (was_throw_in or _set_piece_type == SetPieceType.CORNER_KICK or _set_piece_type == SetPieceType.GOAL_KICK)
		if was_throw_in and _ball != null and _ball.has_method("request_serve"):
			if is_instance_valid(actor):
				var t_vis: Node = actor.get_node_or_null("PlayerVisual")
				if t_vis != null and t_vis.has_method("on_throw_in_started"):
					t_vis.call("on_throw_in_started")
			var t_pos: Vector3 = _ball.global_position
			var throw_dir := Vector3(_kick_dir.x, 0.0, _kick_dir.z)
			throw_dir = throw_dir.normalized() if throw_dir.length_squared() > 0.001 else Vector3.FORWARD
			_ball.call("request_serve", Vector3(t_pos.x, 1.85, t_pos.z), throw_dir * 9.5 + Vector3(0.0, 4.6, 0.0), Vector3.ZERO, true)
		if _ref_rules != null and _state == MatchState.PLAYING and is_instance_valid(actor):
			_ref_rules.start_set_piece_lockout(actor.get_instance_id())
		_begin_play_from_restart()
		if was_direct_restart:
			_clear_offside()
			return
	if _state == MatchState.PLAYING and (kick_type == &"pass" or kick_type == &"lob" or kick_type == &"shot"):
		_record_offside_snapshot(actor)
	if _auto_switch_on_pass and not is_spectator_mode() and actor == _player and kick_type == &"pass":
		_human_passed_timer = PASS_AUTO_SWITCH_WINDOW


func _on_actor_tackle_started(_lunge_dir: Vector3, actor: Node3D) -> void:
	if _match_audio != null:
		_match_audio.play_tackle()
	if _match_stats != null and _match_context != null and is_instance_valid(actor):
		var t_side: int = _match_context.get_team_side(actor)
		var t_meta: Dictionary = _actor_meta(actor)
		_match_stats.record_tackle(0 if t_side == MatchContext.TeamSide.HOME else 1, str(t_meta["key"]), int(t_meta["number"]), str(t_meta["name"]))
	if _match_vfx != null and is_instance_valid(actor):
		_match_vfx.spawn_turf_burst(actor.global_position, _lunge_dir, 1.0)
	if _capture_manager != null:
		_capture_manager.record_event("tackle", actor.name if is_instance_valid(actor) else "unknown")


func _on_gk_dive_started(side: StringName, _is_high: bool, _target_world_pos: Vector3, gk_name: String) -> void:
	if _capture_manager != null:
		_capture_manager.record_event("gk_dive", "%s (%s)" % [gk_name, str(side)])


func _on_ball_net_hit(impact_speed: float) -> void:
	if _match_audio != null:
		_match_audio.play_net_hit(impact_speed)
	if _ball != null:
		var bp: Vector3 = _ball.global_position
		var strength: float = clampf(impact_speed * 0.042, 0.16, 0.65)
		if bp.x >= 0.0 and _east_net_mat != null:
			_east_ripple_time = 0.0
			_east_net_mat.set_shader_parameter("impact_pos", bp)
			_east_net_mat.set_shader_parameter("impact_time", 0.0)
			_east_net_mat.set_shader_parameter("impact_strength", strength)
		elif bp.x < 0.0 and _west_net_mat != null:
			_west_ripple_time = 0.0
			_west_net_mat.set_shader_parameter("impact_pos", bp)
			_west_net_mat.set_shader_parameter("impact_time", 0.0)
			_west_net_mat.set_shader_parameter("impact_strength", strength)


func _on_ball_post_hit(impact_speed: float) -> void:
	if _match_audio != null:
		_match_audio.play_post_hit(impact_speed)
	if _camera != null and _camera.has_method("add_impact_shake"):
		_camera.call("add_impact_shake", clampf(impact_speed * 0.025, 0.16, 0.55), 0.28)


func _on_actor_ball_touched_raw(actor: Node3D, _contact_world_pos: Vector3, _dir: Vector3, _metric: float) -> void:
	if _match_audio != null:
		_match_audio.play_dribble()
	if _state == MatchState.KICKOFF_WAIT:
		_begin_play_from_restart()
	elif _state == MatchState.SET_PIECE_WAIT and actor != null and actor != _set_piece_taker:
		_begin_play_from_restart()
	elif _state == MatchState.PLAYING and actor != null and _match_context != null:
		var actor_team: int = _match_context.get_team_side(actor)
		if _ref_rules != null and _ref_rules.set_piece_awaiting_other_touch:
			if _ref_rules.notify_ball_touch_for_lockout(actor.get_instance_id()):
				_start_set_piece(SetPieceType.FREE_KICK, -actor_team, actor.global_position, "DOUBLE TOUCH — FK")
				return
		if _match_stats != null and is_instance_valid(_last_kicker_actor) and _last_kicker_actor != actor:
			var lk_team: int = _match_context.get_team_side(_last_kicker_actor)
			if lk_team == actor_team and lk_team != 0:
				var lm: Dictionary = _actor_meta(_last_kicker_actor)
				_match_stats.record_pass_complete(0 if lk_team == MatchContext.TeamSide.HOME else 1, str(lm["key"]), int(lm["number"]), str(lm["name"]))
		if _offside_pass_team != 0:
			if actor_team == -_offside_pass_team:
				_clear_offside()
			elif actor_team == _offside_pass_team and _offside_candidates.has(actor):
				_clear_offside()
				if _match_stats != null:
					_match_stats.record_offside(0 if actor_team == MatchContext.TeamSide.HOME else 1)
				if _capture_manager != null:
					_capture_manager.record_event("offside", actor.name)
				_start_set_piece(SetPieceType.FREE_KICK, -actor_team, actor.global_position, "OFFSIDE!")
				return
	if not _auto_switch_on_pass or _human_passed_timer <= 0.0 or is_spectator_mode():
		return
	if actor == null or actor == _player or not (actor is OpponentController):
		return
	var slot_idx: int = _home_ai_pool.find(actor as OpponentController)
	if slot_idx >= 0 and slot_idx != _human_slot_index:
		_human_passed_timer = 0.0
		_pending_receiver_switch_slot = -1
		_pending_receiver_switch_elapsed = 0.0
		_activate_human_on_slot(slot_idx)


func _on_goal_scored(scoring_side: StringName) -> void:
	if _shootout != null and _shootout.is_active():
		if _shootout.phase == PenaltyShootout.Phase.BALL_IN_FLIGHT or _shootout.phase == PenaltyShootout.Phase.WAIT_SHOT:
			_shootout.resolve_current_kick(true, "GOAL!")
			if _match_audio != null:
				_match_audio.play_goal_stinger()
			_show_banner("PENALTY GOAL!", 1.2)
		return
	if _state != MatchState.PLAYING:
		return

	var banner_text: String = "GOAL!"
	var eff_scoring_side: StringName = scoring_side
	var scoring_team: int = MatchContext.TeamSide.HOME if eff_scoring_side == &"home" else MatchContext.TeamSide.AWAY
	var s_idx: int = 0 if scoring_team == MatchContext.TeamSide.HOME else 1
	var last_touch_team_idx: int = -1
	if is_instance_valid(_last_kicker_actor) and _match_context != null:
		var lt_side: int = _match_context.get_team_side(_last_kicker_actor)
		if lt_side != 0:
			last_touch_team_idx = 0 if lt_side == MatchContext.TeamSide.HOME else 1
	var is_og: bool = RefereeRules.is_own_goal(s_idx, last_touch_team_idx)
	var was_pen: bool = (_set_piece_type == SetPieceType.PENALTY_KICK)

	if scoring_team == MatchContext.TeamSide.HOME:
		_home_score += 1
		_kickoff_team = MatchContext.TeamSide.AWAY
	else:
		_away_score += 1
		_kickoff_team = MatchContext.TeamSide.HOME

	_goal_scorer = null
	if is_og and is_instance_valid(_last_kicker_actor) and _last_kicker_actor is CharacterBody3D:
		_goal_scorer = _last_kicker_actor as CharacterBody3D
	elif is_instance_valid(_last_kicker_actor) and _last_kicker_actor is CharacterBody3D and _match_context != null and _match_context.get_team_side(_last_kicker_actor) == scoring_team:
		_goal_scorer = _last_kicker_actor as CharacterBody3D
	elif _match_context != null:
		var list: Array[CharacterBody3D] = _match_context.get_team_outfield(scoring_team)
		if not list.is_empty():
			_goal_scorer = list[list.size() - 1]
	var scorer_tag: String = "HOME" if scoring_team == MatchContext.TeamSide.HOME else "AWAY"
	var sc_num: int = 0
	var sc_name: String = scorer_tag
	var sc_key: String = ""
	if is_instance_valid(_goal_scorer):
		var sm: Dictionary = _actor_meta(_goal_scorer)
		sc_num = int(sm["number"])
		sc_name = str(sm["name"])
		sc_key = str(sm["key"])
		if sc_num > 0 and not sc_name.is_empty():
			scorer_tag = "#%d %s" % [sc_num, sc_name]
		var vis: Node = _goal_scorer.get_node_or_null("PlayerVisual")
		if vis != null and vis.has_method("set_celebrating") and not is_og:
			vis.call("set_celebrating", true)
		var sc_z: float = -1.0 if _goal_scorer.global_position.z >= 0.0 else 1.0
		_celebration_dir = Vector3(-float(scoring_team) * 0.35, 0.0, sc_z).normalized()
		if _camera != null and _camera.has_method("start_goal_celebration"):
			_camera.call("start_goal_celebration", _goal_scorer)
	if is_og:
		banner_text = "OWN GOAL!  %s" % scorer_tag
	else:
		banner_text = "GOAL!  %s" % scorer_tag

	if _ref_rules != null:
		_ref_rules.record_stoppage_goal()
		_ref_rules.clear_advantage()
	if _match_stats != null:
		var match_min: int = _get_display_minute()
		_match_stats.record_goal(s_idx, match_min, sc_name, sc_num, sc_key, was_pen, is_og)
	if _match_menus != null:
		_match_menus.show_ticker(banner_text, Color(0.22, 0.90, 0.44, 0.92), 3.6)

	_state = MatchState.GOAL_PAUSE
	_pause_timer = maxf(0.0, goal_pause_duration)
	_set_all_ai_enabled(false)
	_clear_offside()
	_update_score_label()
	if _camera != null and _camera.has_method("add_impact_shake"):
		_camera.call("add_impact_shake", 0.42, 0.34)
	if _match_audio != null:
		_match_audio.play_goal_stinger()
	if _capture_manager != null:
		_capture_manager.record_event("goal", str(scoring_side).to_upper())
	_show_banner(banner_text, 0.0)


func _process_goal_celebration(delta: float) -> void:
	if not is_instance_valid(_goal_scorer):
		return
	_goal_scorer.velocity = _celebration_dir * 3.8
	_goal_scorer.move_and_slide()
	_goal_scorer.global_position.x = clampf(_goal_scorer.global_position.x, -pitch_half_extents.x + 1.0, pitch_half_extents.x - 1.0)
	_goal_scorer.global_position.z = clampf(_goal_scorer.global_position.z, -pitch_half_extents.y + 1.0, pitch_half_extents.y - 1.0)
	var target_yaw: float = atan2(-_celebration_dir.z, _celebration_dir.x)
	_goal_scorer.rotation.y = wrapf(lerp_angle(_goal_scorer.rotation.y, target_yaw, clampf(delta * 6.0, 0.0, 1.0)), -PI, PI)


func _stop_goal_celebration() -> void:
	if is_instance_valid(_goal_scorer):
		var vis: Node = _goal_scorer.get_node_or_null("PlayerVisual")
		if vis != null and vis.has_method("set_celebrating"):
			vis.call("set_celebrating", false)
		_goal_scorer.velocity = Vector3.ZERO
	_goal_scorer = null
	if _camera != null and _camera.has_method("stop_goal_celebration"):
		_camera.call("stop_goal_celebration")


func _on_gk_ball_parried(keeper: Node3D, _contact_world_pos: Vector3, _deflect_dir: Vector3) -> void:
	if _shootout != null and _shootout.is_active():
		_shootout.resolve_current_kick(false, "SAVED!")
		if _match_audio != null:
			_match_audio.play_gk_save()
		_show_banner("SAVED!", 1.2)
		return
	_clear_offside()
	if _match_stats != null and _match_context != null and is_instance_valid(keeper):
		var ks: int = _match_context.get_team_side(keeper)
		_match_stats.record_save(0 if ks == MatchContext.TeamSide.HOME else 1, "H:GK" if ks == MatchContext.TeamSide.HOME else "A:GK", 1, "GK")
	if _match_audio != null:
		_match_audio.play_gk_save()
	if _capture_manager != null:
		_capture_manager.record_event("gk_save", "parry %s" % (keeper.name if is_instance_valid(keeper) else "GK"))
	if _state == MatchState.PLAYING:
		_show_banner("SAVE!", save_banner_duration)


func _on_gk_ball_caught(keeper: Node3D, _contact_world_pos: Vector3) -> void:
	if _shootout != null and _shootout.is_active():
		_shootout.resolve_current_kick(false, "CAUGHT!")
		if _match_audio != null:
			_match_audio.play_gk_save()
		_show_banner("SAVED!", 1.2)
		return
	_clear_offside()
	if _match_stats != null and _match_context != null and is_instance_valid(keeper):
		var ks: int = _match_context.get_team_side(keeper)
		_match_stats.record_save(0 if ks == MatchContext.TeamSide.HOME else 1, "H:GK" if ks == MatchContext.TeamSide.HOME else "A:GK", 1, "GK")
		if _ref_rules != null and _state == MatchState.PLAYING and _ref_rules.check_gk_backpass_violation(ks, true):
			var box_edge_x: float = (-GOAL_LINE_X + PENALTY_BOX_DEPTH + 0.5) if ks == MatchContext.TeamSide.HOME else (GOAL_LINE_X - PENALTY_BOX_DEPTH - 0.5)
			if _match_menus != null:
				_match_menus.show_ticker("BACK-PASS! Indirect Free Kick", Color(0.96, 0.72, 0.16, 0.92), 3.4)
			_start_set_piece(SetPieceType.FREE_KICK, -ks, Vector3(box_edge_x, 0.0, clampf(keeper.global_position.z, -10.0, 10.0)), "BACK-PASS — FK")
			return
	if _match_audio != null:
		_match_audio.play_gk_save()
	if _capture_manager != null:
		_capture_manager.record_event("gk_save", "catch %s" % (keeper.name if is_instance_valid(keeper) else "GK"))
	if _state == MatchState.PLAYING:
		_show_banner("SAVE!", save_banner_duration)


func _on_ball_out_of_bounds(boundary: StringName, exit_pos: Vector3, last_touch_actor: Node3D) -> void:
	if _shootout != null and _shootout.is_active():
		if _shootout.phase == PenaltyShootout.Phase.BALL_IN_FLIGHT or _shootout.phase == PenaltyShootout.Phase.WAIT_SHOT:
			_shootout.resolve_current_kick(false, "MISSED!")
			_show_banner("MISSED!", 1.2)
		return
	if _state != MatchState.PLAYING:
		return
	_clear_offside()
	var last_team: int = MatchContext.TeamSide.HOME
	if _match_context != null:
		if is_instance_valid(last_touch_actor):
			last_team = _match_context.get_team_side(last_touch_actor)
		elif _match_context.possession == MatchContext.TeamPossession.AWAY:
			last_team = MatchContext.TeamSide.AWAY
		elif _match_context.possession == MatchContext.TeamPossession.HOME:
			last_team = MatchContext.TeamSide.HOME
	var award_team: int = -last_team
	var z_sign: float = 1.0 if exit_pos.z >= 0.0 else -1.0

	match boundary:
		&"touchline_north":
			var spot_n := Vector3(clampf(exit_pos.x, -GOAL_LINE_X + 1.0, GOAL_LINE_X - 1.0), 0.0, -pitch_half_extents.y + 0.45)
			_start_set_piece(SetPieceType.THROW_IN, award_team, spot_n, "THROW-IN")
		&"touchline_south":
			var spot_s := Vector3(clampf(exit_pos.x, -GOAL_LINE_X + 1.0, GOAL_LINE_X - 1.0), 0.0, pitch_half_extents.y - 0.45)
			_start_set_piece(SetPieceType.THROW_IN, award_team, spot_s, "THROW-IN")
		&"endline_east":
			if last_team == MatchContext.TeamSide.HOME:
				_start_set_piece(SetPieceType.GOAL_KICK, MatchContext.TeamSide.AWAY, Vector3(47.0, 0.0, z_sign * 4.5), "GOAL KICK")
			else:
				if _match_stats != null:
					_match_stats.record_corner(0)
				_start_set_piece(SetPieceType.CORNER_KICK, MatchContext.TeamSide.HOME, Vector3(GOAL_LINE_X - 0.65, 0.0, z_sign * (pitch_half_extents.y - 0.65)), "CORNER KICK")
		&"endline_west":
			if last_team == MatchContext.TeamSide.AWAY:
				_start_set_piece(SetPieceType.GOAL_KICK, MatchContext.TeamSide.HOME, Vector3(-47.0, 0.0, z_sign * 4.5), "GOAL KICK")
			else:
				if _match_stats != null:
					_match_stats.record_corner(1)
				_start_set_piece(SetPieceType.CORNER_KICK, MatchContext.TeamSide.AWAY, Vector3(-GOAL_LINE_X + 0.65, 0.0, z_sign * (pitch_half_extents.y - 0.65)), "CORNER KICK")


func _on_foul_committed(offender: Node3D, _victim: Node3D, foul_pos: Vector3, is_slide: bool) -> void:
	if _state != MatchState.PLAYING or _match_context == null or not is_instance_valid(offender):
		return
	var off_team: int = _match_context.get_team_side(offender)
	var award_team: int = -off_team
	var off_slot: int = _find_slot_for_actor(offender, off_team)
	var off_key: String = _slot_key_for_index(off_team, off_slot)
	var off_fouls: int = int(_foul_counts.get(off_key, 0)) + 1
	_foul_counts[off_key] = off_fouls
	var off_meta: Dictionary = _actor_meta(offender)

	if _match_stats != null:
		_match_stats.record_foul(0 if off_team == MatchContext.TeamSide.HOME else 1, off_key, int(off_meta["number"]), str(off_meta["name"]))

	var def_gx: float = _match_context.get_defend_goal_x(off_team)
	var in_own_box: bool = absf(foul_pos.x - def_gx) <= PENALTY_BOX_DEPTH and absf(foul_pos.z) <= PENALTY_BOX_HALF_Z
	var is_dogso: bool = absf(foul_pos.x - def_gx) <= 22.0 and absf(foul_pos.z) <= 13.0 and is_slide
	var is_reckless: bool = is_slide or (off_fouls >= 3)

	var card_req: StringName = &""
	if _ref_rules != null:
		card_req = _ref_rules.evaluate_foul_card(is_slide, is_dogso, is_reckless, off_fouls)

	# Advantage check (never on penalty or direct red)
	var award_has_ball: bool = int(_match_context.possession) == award_team
	if _ref_rules != null and _ref_rules.try_start_advantage(award_team, foul_pos, in_own_box, card_req, off_slot, off_team, award_has_ball):
		if _match_menus != null:
			_match_menus.show_ticker("ADVANTAGE — PLAY ON", Color(0.96, 0.78, 0.14, 0.92), 2.2)
		return

	_clear_offside()
	if card_req != &"" and off_slot >= 0:
		_apply_card_by_key(off_key, off_team, off_slot, card_req)
	if _ref_rules != null:
		_ref_rules.record_stoppage_set_piece()

	if in_own_box:
		var pen_x: float = (def_gx - signf(def_gx) * 11.0)
		if _capture_manager != null:
			_capture_manager.record_event("penalty", offender.name)
		_start_set_piece(SetPieceType.PENALTY_KICK, award_team, Vector3(pen_x, 0.0, 0.0), "PENALTY!")
	else:
		var fk_spot := Vector3(clampf(foul_pos.x, -GOAL_LINE_X + 2.0, GOAL_LINE_X - 2.0), 0.0, clampf(foul_pos.z, -pitch_half_extents.y + 1.5, pitch_half_extents.y - 1.5))
		if _capture_manager != null:
			_capture_manager.record_event("foul", offender.name)
		_start_set_piece(SetPieceType.FREE_KICK, award_team, fk_spot, "FREE KICK")


func _apply_kickoff_formation() -> void:
	_state = MatchState.KICKOFF_WAIT
	_kickoff_auto_timer = KICKOFF_AI_DELAY
	_kickoff_grace_timer = 0.16
	_pending_receiver_switch_slot = -1
	_set_all_ai_enabled(false)
	_clear_offside()
	if _match_context != null:
		_match_context.reset_possession_state()
	if _home_coordinator != null:
		_home_coordinator.forced_presser = null
		_home_coordinator.triggered_runner = null
	if _camera != null and _camera.has_method("set_set_piece_focus"):
		_camera.call("set_set_piece_focus", false)
	if _ball != null and _ball.has_method("request_serve"):
		_ball.call("request_serve", ball_kickoff_pos, Vector3.ZERO, Vector3.ZERO, false)
	if _home_gk != null and _home_gk.has_method("set_ai_enabled"):
		_home_gk.call("set_ai_enabled", true)
	if _away_gk != null and _away_gk.has_method("set_ai_enabled"):
		_away_gk.call("set_ai_enabled", true)
	if _pitch_radar != null and _pitch_radar.has_method("bind"):
		_pitch_radar.call("bind", _match_context, _player, _ball, pitch_half_extents)


func _begin_play_from_restart() -> void:
	_state = MatchState.PLAYING
	_set_piece_type = SetPieceType.NONE
	_set_piece_taker = null
	_set_all_ai_enabled(true)
	if _camera != null and _camera.has_method("set_set_piece_focus"):
		_camera.call("set_set_piece_focus", false)
	if _camera != null and _camera.has_method("set_penalty_camera"):
		_camera.call("set_penalty_camera", false)
	if _match_audio != null:
		_match_audio.play_whistle_short()
	_show_banner("PLAY!", 0.6)


func _process_kickoff_wait(delta: float) -> void:
	if _kickoff_grace_timer > 0.0:
		_kickoff_grace_timer = maxf(0.0, _kickoff_grace_timer - delta)
	elif _ball != null:
		var dx: float = _ball.global_position.x - ball_kickoff_pos.x
		var dz: float = _ball.global_position.z - ball_kickoff_pos.z
		if dx * dx + dz * dz > 0.35 * 0.35:
			_begin_play_from_restart()
			return
	var is_ai_kickoff: bool = (_kickoff_team == MatchContext.TeamSide.AWAY) or is_spectator_mode()
	if is_ai_kickoff:
		_kickoff_auto_timer -= delta
		if _kickoff_auto_timer <= 0.0:
			var pass_dir := Vector3(float(_kickoff_team) * 0.85, 0.0, -0.52 if _kickoff_team < 0 else 0.52).normalized()
			var taker: Node3D = _away_ai_players[PLAYER_START_SLOT] if (_kickoff_team == MatchContext.TeamSide.AWAY and _away_ai_players.size() > PLAYER_START_SLOT) else (_home_ai_pool[PLAYER_START_SLOT] if _home_ai_pool.size() > PLAYER_START_SLOT else null)
			if _ball != null and _ball.has_method("request_kick"):
				_ball.call("request_kick", pass_dir, 10.5, 0.0, false, 0.25, Vector3.ZERO, &"pass", taker)
			_begin_play_from_restart()


func _start_set_piece(sp_type: SetPieceType, team_side: int, spot: Vector3, banner_text: String) -> void:
	_state = MatchState.SET_PIECE_WAIT
	_set_piece_type = sp_type
	_set_piece_team = team_side
	_set_piece_spot = Vector3(spot.x, 0.0, spot.z)
	_set_piece_auto_timer = SET_PIECE_AI_DELAY
	_set_piece_grace_timer = 0.18
	_pending_receiver_switch_slot = -1
	_human_passed_timer = 0.0
	if _match_context != null:
		_match_context.reset_possession_state()
	if _camera != null and _camera.has_method("set_set_piece_focus"):
		if sp_type == SetPieceType.CORNER_KICK or sp_type == SetPieceType.FREE_KICK or sp_type == SetPieceType.PENALTY_KICK:
			var box_x: float = GOAL_LINE_X - 9.0 if team_side == MatchContext.TeamSide.HOME else -GOAL_LINE_X + 9.0
			_camera.call("set_set_piece_focus", true, Vector3(box_x, 0.0, 0.0))
		else:
			_camera.call("set_set_piece_focus", false)
	_set_all_ai_enabled(false)

	if _ball != null and _ball.has_method("request_serve"):
		_ball.call("request_serve", Vector3(_set_piece_spot.x, 0.20, _set_piece_spot.z), Vector3.ZERO, Vector3.ZERO, false)

	var attack_dir_x: float = -float(team_side)
	var taker: CharacterBody3D = null
	if sp_type == SetPieceType.GOAL_KICK:
		taker = _home_gk if team_side == MatchContext.TeamSide.HOME else _away_gk
	else:
		var pool: Array[CharacterBody3D] = _home_outfield if team_side == MatchContext.TeamSide.HOME else _away_outfield
		var best_d: float = INF
		for cand: CharacterBody3D in pool:
			if not is_instance_valid(cand):
				continue
			var d: float = cand.global_position.distance_to(_set_piece_spot)
			if d < best_d:
				best_d = d
				taker = cand
		if team_side == MatchContext.TeamSide.HOME and not is_spectator_mode() and taker != null and taker != _player:
			var slot_idx: int = _home_ai_pool.find(taker as OpponentController)
			if slot_idx >= 0:
				_activate_human_on_slot(slot_idx)
				taker = _player

	_set_piece_taker = taker
	if is_instance_valid(taker):
		var offset_x: float = -attack_dir_x * 0.65
		var tp := Vector3(clampf(_set_piece_spot.x + offset_x, -GOAL_LINE_X + 0.5, GOAL_LINE_X - 0.5), 0.0, _set_piece_spot.z)
		taker.global_position = tp
		taker.velocity = Vector3.ZERO
		taker.rotation.y = atan2(0.0, attack_dir_x)
		taker.reset_physics_interpolation()

	if _camera != null and _camera.has_method("set_penalty_camera"):
		if sp_type == SetPieceType.PENALTY_KICK and is_instance_valid(taker):
			var p_gx: float = GOAL_LINE_X if team_side == MatchContext.TeamSide.HOME else -GOAL_LINE_X
			_camera.call("set_penalty_camera", true, taker, p_gx)
		else:
			_camera.call("set_penalty_camera", false)

	# Push opposing players back to legal distance.
	var min_opp_dist: float = 2.8 if sp_type == SetPieceType.THROW_IN else 9.15
	var opps: Array[CharacterBody3D] = _away_outfield if team_side == MatchContext.TeamSide.HOME else _home_outfield
	for opp: CharacterBody3D in opps:
		if not is_instance_valid(opp):
			continue
		var diff := Vector3(opp.global_position.x - _set_piece_spot.x, 0.0, opp.global_position.z - _set_piece_spot.z)
		var d: float = diff.length()
		var push_needed: bool = d < min_opp_dist
		if sp_type == SetPieceType.GOAL_KICK or sp_type == SetPieceType.PENALTY_KICK:
			var def_x: float = -GOAL_LINE_X if team_side == MatchContext.TeamSide.HOME else GOAL_LINE_X
			var in_box: bool = absf(opp.global_position.x - def_x) < PENALTY_BOX_DEPTH + 0.8 and absf(opp.global_position.z) < PENALTY_BOX_HALF_Z + 0.8
			if sp_type == SetPieceType.PENALTY_KICK:
				var opp_def_x: float = GOAL_LINE_X if team_side == MatchContext.TeamSide.HOME else -GOAL_LINE_X
				in_box = absf(opp.global_position.x - opp_def_x) < PENALTY_BOX_DEPTH + 0.8 and absf(opp.global_position.z) < PENALTY_BOX_HALF_Z + 0.8
			if in_box:
				push_needed = true
		if push_needed:
			var pdir: Vector3 = (diff / d) if d > 0.05 else Vector3(attack_dir_x, 0.0, 0.0)
			var pushed: Vector3 = _set_piece_spot + pdir * (min_opp_dist + 0.6)
			if sp_type == SetPieceType.PENALTY_KICK:
				var att_side_f: float = float(team_side)
				pushed.x = clampf(att_side_f * maxf(absf(pushed.x), 35.0) * -1.0, -GOAL_LINE_X + 1.5, GOAL_LINE_X - 1.5)
				if team_side == MatchContext.TeamSide.HOME:
					pushed.x = minf(opp.global_position.x, GOAL_LINE_X - PENALTY_BOX_DEPTH - 1.2)
				else:
					pushed.x = maxf(opp.global_position.x, -GOAL_LINE_X + PENALTY_BOX_DEPTH + 1.2)
			opp.global_position = Vector3(clampf(pushed.x, -GOAL_LINE_X + 1.0, GOAL_LINE_X - 1.0), 0.0, clampf(pushed.z, -pitch_half_extents.y + 1.0, pitch_half_extents.y - 1.0))
			opp.velocity = Vector3.ZERO
			opp.reset_physics_interpolation()

	# Build compact 3-player defensive wall for attacking free kicks (placed after opponent clearance).
	if sp_type == SetPieceType.FREE_KICK and absf(_set_piece_spot.x) > 16.0:
		var wall_goal_x: float = GOAL_LINE_X if team_side == MatchContext.TeamSide.HOME else -GOAL_LINE_X
		var to_goal := Vector3(wall_goal_x - _set_piece_spot.x, 0.0, -_set_piece_spot.z)
		if to_goal.length_squared() > 1.0:
			var g_dir: Vector3 = to_goal.normalized()
			var w_perp: Vector3 = g_dir.cross(Vector3.UP).normalized()
			var wall_center: Vector3 = _set_piece_spot + g_dir * 7.8
			var wall_pool: Array[CharacterBody3D] = _away_outfield if team_side == MatchContext.TeamSide.HOME else _home_outfield
			var wall_candidates: Array[CharacterBody3D] = []
			for wp: CharacterBody3D in wall_pool:
				if is_instance_valid(wp) and not (wp is GoalkeeperController):
					wall_candidates.append(wp)
			wall_candidates.sort_custom(func(a: CharacterBody3D, b: CharacterBody3D) -> bool:
				return a.global_position.distance_squared_to(wall_center) < b.global_position.distance_squared_to(wall_center)
			)
			for wi: int in range(mini(3, wall_candidates.size())):
				var wm: CharacterBody3D = wall_candidates[wi]
				var lat_off: float = float(wi - 1) * 0.85
				var wp_pos: Vector3 = wall_center + w_perp * lat_off
				wm.global_position = Vector3(clampf(wp_pos.x, -GOAL_LINE_X + 1.0, GOAL_LINE_X - 1.0), 0.0, clampf(wp_pos.z, -pitch_half_extents.y + 1.0, pitch_half_extents.y - 1.0))
				wm.velocity = Vector3.ZERO
				wm.rotation.y = atan2(g_dir.z, -g_dir.x)
				wm.reset_physics_interpolation()

	if _match_audio != null:
		_match_audio.play_whistle_short()
	if _capture_manager != null:
		_capture_manager.record_event("set_piece", "%s (%s)" % [banner_text, "HOME" if team_side == MatchContext.TeamSide.HOME else "AWAY"])
	_show_banner(banner_text, 0.0)


func _process_set_piece_wait(delta: float) -> void:
	if _set_piece_grace_timer > 0.0:
		_set_piece_grace_timer = maxf(0.0, _set_piece_grace_timer - delta)
	elif _ball != null:
		var dx: float = _ball.global_position.x - _set_piece_spot.x
		var dz: float = _ball.global_position.z - _set_piece_spot.z
		if dx * dx + dz * dz > 0.65 * 0.65:
			_begin_play_from_restart()
			return
	var is_ai_restart: bool = (_set_piece_team == MatchContext.TeamSide.AWAY) or is_spectator_mode() or (_set_piece_type == SetPieceType.GOAL_KICK)
	if is_ai_restart:
		_set_piece_auto_timer -= delta
		if _set_piece_auto_timer <= 0.0:
			_execute_ai_set_piece()


func _execute_ai_set_piece() -> void:
	var attack_dir_x: float = -float(_set_piece_team)
	var target_dir := Vector3(attack_dir_x, 0.0, 0.0)
	var horiz_speed: float = 12.0
	var vy: float = 0.0
	var is_lob: bool = false
	var kick_type: StringName = &"pass"

	match _set_piece_type:
		SetPieceType.PENALTY_KICK:
			target_dir = Vector3(attack_dir_x, 0.0, 0.16 if _match_half == 1 else -0.16).normalized()
			horiz_speed = 21.5
			vy = 1.6
			kick_type = &"shot"
		SetPieceType.CORNER_KICK:
			var pen_x: float = attack_dir_x * (GOAL_LINE_X - 9.5)
			var to_box := Vector3(pen_x - _set_piece_spot.x, 0.0, -_set_piece_spot.z)
			target_dir = to_box.normalized() if to_box.length_squared() > 0.01 else Vector3(attack_dir_x, 0.0, -signf(_set_piece_spot.z)).normalized()
			horiz_speed = 13.5
			vy = 7.6
			is_lob = true
			kick_type = &"lob"
		SetPieceType.GOAL_KICK:
			target_dir = Vector3(attack_dir_x, 0.0, -0.25 if _set_piece_spot.z > 0.0 else 0.25).normalized()
			horiz_speed = 15.5
			vy = 7.2
			is_lob = true
			kick_type = &"lob"
		_:
			# THROW_IN / FREE_KICK: pick nearest open teammate toward center.
			var mates: Array[CharacterBody3D] = _home_outfield if _set_piece_team == MatchContext.TeamSide.HOME else _away_outfield
			var best_mate: CharacterBody3D = null
			var best_d: float = INF
			for m: CharacterBody3D in mates:
				if not is_instance_valid(m) or m == _set_piece_taker:
					continue
				var d: float = m.global_position.distance_to(_set_piece_spot)
				if d > 2.5 and d < best_d:
					best_d = d
					best_mate = m
			if best_mate != null:
				var to_m := Vector3(best_mate.global_position.x - _set_piece_spot.x, 0.0, best_mate.global_position.z - _set_piece_spot.z)
				if to_m.length_squared() > 0.01:
					target_dir = to_m.normalized()
					horiz_speed = clampf(best_d * 0.95, 9.0, 15.5)

	if _ball != null and _ball.has_method("request_kick"):
		if _set_piece_type == SetPieceType.THROW_IN:
			_ball.call("request_serve", Vector3(_set_piece_spot.x, 1.85, _set_piece_spot.z), target_dir * 9.5 + Vector3(0.0, 4.6, 0.0), Vector3.ZERO, true)
		else:
			_ball.call("request_kick", target_dir, horiz_speed, vy, is_lob, 0.25, Vector3.ZERO, kick_type, _set_piece_taker)
	_begin_play_from_restart()


func _record_offside_snapshot(kicker: Node3D) -> void:
	_clear_offside()
	if _match_context == null or _ball == null or not is_instance_valid(kicker):
		return
	var team_side: int = _match_context.get_team_side(kicker)
	if team_side == 0:
		return
	var attack_dir: float = -float(team_side)
	var ball_x: float = _ball.global_position.x
	var opp_list: Array[CharacterBody3D] = _match_context.get_team_players(-team_side)
	if opp_list.size() < 2:
		return
	var opp_xs: Array[float] = []
	for opp: CharacterBody3D in opp_list:
		if is_instance_valid(opp):
			opp_xs.append(opp.global_position.x * attack_dir)
	opp_xs.sort()
	# Second-last opponent along attacking direction.
	var second_last_x_proj: float = opp_xs[opp_xs.size() - 2]

	for mate: CharacterBody3D in _match_context.get_team_outfield(team_side):
		if not is_instance_valid(mate) or mate == kicker:
			continue
		var mate_x_proj: float = mate.global_position.x * attack_dir
		if mate_x_proj > 0.0 and mate_x_proj > ball_x * attack_dir + 0.25 and mate_x_proj > second_last_x_proj + 0.25:
			_offside_candidates.append(mate)
	if not _offside_candidates.is_empty():
		_offside_pass_team = team_side


func _clear_offside() -> void:
	_offside_candidates.clear()
	_offside_pass_team = 0


func _activate_human_on_slot(slot_idx: int) -> bool:
	if _player == null or _home_ai_pool.size() < 10 or _match_context == null:
		return false
	if slot_idx < 0 or slot_idx >= _home_ai_pool.size():
		return false
	if bool(_sent_off_home_slots.get(slot_idx, false)):
		return false
	if slot_idx == _human_slot_index:
		return false

	var target_ai: OpponentController = _home_ai_pool[slot_idx]
	if not is_instance_valid(target_ai):
		return false

	var target_pos: Vector3 = target_ai.global_position
	var target_vel: Vector3 = target_ai.velocity
	var target_yaw: float = target_ai.rotation.y
	var target_stamina: float = target_ai.get_stamina()
	var old_slot: int = _human_slot_index
	var player_handoff: Dictionary = _player.call("export_handoff_state") as Dictionary if _player.has_method("export_handoff_state") else {"stamina": 1.0}

	var restored_for_give_and_go: OpponentController = null
	if old_slot >= 0 and old_slot < _home_ai_pool.size():
		var restore_ai: OpponentController = _home_ai_pool[old_slot]
		if is_instance_valid(restore_ai):
			restore_ai.set("_stamina", clampf(float(player_handoff.get("stamina", 1.0)), 0.0, 1.0))
			_unpark_actor(restore_ai, _player.global_position, _player.velocity, _player.rotation.y)
			_match_context.set_slot_actor(MatchContext.TeamSide.HOME, old_slot, restore_ai)
			if _match_context.carrier == _player:
				_match_context.carrier = restore_ai
			if _pending_give_and_go_slot == old_slot:
				restored_for_give_and_go = restore_ai
			if _ball != null and _ball.has_method("transfer_actor_state") and _ball.has_method("get_last_touch_actor") and _ball.call("get_last_touch_actor") == _player:
				_ball.call("transfer_actor_state", _player, restore_ai)

	if _ball != null and _ball.has_method("transfer_actor_state"):
		_ball.call("transfer_actor_state", target_ai, _player)
	_park_actor(target_ai)
	_unpark_actor(_player, target_pos, target_vel, target_yaw)
	if _player.has_method("apply_handoff_state"):
		_player.call("apply_handoff_state", {"stamina": target_stamina, "velocity": target_vel, "yaw": target_yaw}, 0.24)
	_last_switched_from_slot = old_slot
	_human_slot_index = slot_idx
	if _match_context == null or not _match_context.is_pass_in_flight():
		_pending_receiver_switch_slot = -1
		_pending_receiver_switch_elapsed = 0.0
	_auto_defend_switch_cd = maxf(_auto_defend_switch_cd, 0.75)
	_carrier_switch_cooldown = maxf(_carrier_switch_cooldown, 0.35)
	if restored_for_give_and_go != null and _home_coordinator != null:
		_home_coordinator.trigger_run(restored_for_give_and_go, 2.8)
		_pending_give_and_go_slot = -1
	if _player != null and slot_idx >= 0 and slot_idx < _home_identities.size():
		var pvis: Node = _player.get_node_or_null("PlayerVisual")
		if pvis != null and pvis.has_method("apply_player_identity"):
			pvis.call("apply_player_identity", _home_identities[slot_idx])
	_match_context.set_slot_actor(MatchContext.TeamSide.HOME, slot_idx, _player)
	if _match_context.carrier == target_ai:
		_match_context.carrier = _player

	if is_instance_valid(_aim_reticle):
		_aim_reticle.visible = true

	_rebuild_active_actor_lists()
	_update_player_pass_targets()
	if _home_coordinator != null:
		_home_coordinator.update_assignments()
	if _pitch_radar != null and _pitch_radar.has_method("bind"):
		_pitch_radar.call("bind", _match_context, _player, _ball, pitch_half_extents)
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


func _find_best_switch_slot(exclude_slot: int) -> int:
	if _ball == null or _home_ai_pool.is_empty():
		return -1
	var ball_pos: Vector3 = _ball.global_position
	var ball_vel: Vector3 = _ball.linear_velocity
	var pred_ball := Vector3(ball_pos.x + ball_vel.x * 0.35, 0.0, ball_pos.z + ball_vel.z * 0.35)
	var is_defending: bool = _match_context != null and _match_context.possession == MatchContext.TeamPossession.AWAY
	var def_gx: float = _match_context.get_defend_goal_x(MatchContext.TeamSide.HOME) if _match_context != null else -GOAL_LINE_X
	var to_goal_vec := Vector2(def_gx - pred_ball.x, -pred_ball.z)
	var b2g_dir: Vector2 = to_goal_vec.normalized() if to_goal_vec.length_squared() > 0.01 else Vector2(-1.0, 0.0)
	var best_slot: int = -1
	var best_score: float = INF
	for i: int in range(_home_ai_pool.size()):
		if i == exclude_slot or bool(_sent_off_home_slots.get(i, false)):
			continue
		var actor: CharacterBody3D = _player if (i == _human_slot_index and _player != null) else _home_ai_pool[i]
		if not is_instance_valid(actor):
			continue
		var dx: float = actor.global_position.x - pred_ball.x
		var dz: float = actor.global_position.z - pred_ball.z
		var dist: float = sqrt(dx * dx + dz * dz)
		var eta: float = _match_context.get_intercept_eta(actor) if _match_context != null else (dist / 8.0)
		var score: float = dist * 0.9 + eta * 3.8
		if is_defending:
			var actor_goal_dist: float = absf(actor.global_position.x - def_gx)
			var ball_goal_dist: float = absf(pred_ball.x - def_gx)
			if actor_goal_dist <= ball_goal_dist + 1.2:
				score -= 4.5
			elif actor_goal_dist > ball_goal_dist + 1.5:
				score += 3.0
			# Prefer defenders sitting inside the goal corridor over distant touchline wingers.
			var rel_b := Vector2(actor.global_position.x - pred_ball.x, actor.global_position.z - pred_ball.z)
			var proj_g: float = rel_b.dot(b2g_dir)
			var perp_vec: Vector2 = rel_b - b2g_dir * proj_g
			score += clampf(perp_vec.length() * 0.25, 0.0, 3.5)
		if score < best_score:
			best_score = score
			best_slot = i
	return best_slot


func _find_best_presser_slot(exclude_slot: int) -> int:
	if _ball == null or _home_ai_pool.is_empty():
		return -1
	var ball_pos: Vector3 = _ball.global_position
	var best_slot: int = -1
	var best_score: float = INF
	for i: int in range(_home_ai_pool.size()):
		if i == exclude_slot or bool(_sent_off_home_slots.get(i, false)):
			continue
		var actor: OpponentController = _home_ai_pool[i]
		if not is_instance_valid(actor):
			continue
		var d: float = Vector2(actor.global_position.x - ball_pos.x, actor.global_position.z - ball_pos.z).length()
		var tired_pen: float = 12.0 if actor.get_stamina() < 0.18 else 0.0
		var score: float = d + tired_pen
		if score < best_score:
			best_score = score
			best_slot = i
	return best_slot


func _find_closest_home_slot_to_ball(exclude_slot: int) -> int:
	return _find_best_switch_slot(exclude_slot)


func switch_to_nearest_teammate() -> bool:
	if _player == null or _ball == null or _home_ai_pool.size() < 10:
		return false

	var was_spectator: bool = is_spectator_mode()
	var best_slot: int = _find_best_switch_slot(-1)
	if not was_spectator and best_slot == _human_slot_index:
		# If human is already best choice, pick next best so Tab always visibly switches.
		best_slot = _find_best_switch_slot(_human_slot_index)
	if best_slot < 0:
		return false

	var ok: bool = _activate_human_on_slot(best_slot)
	if ok and was_spectator:
		_camera_mode_index = 0
		_apply_camera_mode()
		_update_status_label()
	return ok


func switch_directional(forced_dir: Vector3 = Vector3.ZERO) -> bool:
	if _home_ai_pool.size() < 10:
		return false
	if is_spectator_mode() or _player == null:
		for s: int in range(_home_ai_pool.size()):
			if not bool(_sent_off_home_slots.get(s, false)):
				return switch_to_slot(s)
		return false

	var aim_dir := Vector3(forced_dir.x, 0.0, forced_dir.z)
	if aim_dir.length_squared() > 0.01:
		aim_dir = aim_dir.normalized()
	elif _mobile_controls_enabled and _player.has_method("get_combined_move_input"):
		var mv: Vector2 = _player.call("get_combined_move_input") as Vector2
		if mv.length_squared() > 0.04:
			aim_dir = Vector3(mv.x, 0.0, mv.y).normalized()
	if aim_dir.length_squared() <= 0.01 and is_instance_valid(_aim_reticle):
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
			if i == _human_slot_index or bool(_sent_off_home_slots.get(i, false)):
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
		for step: int in range(1, _home_ai_pool.size()):
			var cand: int = (_human_slot_index + step) % _home_ai_pool.size()
			if not bool(_sent_off_home_slots.get(cand, false)):
				best_slot = cand
				break

	if best_slot < 0:
		return false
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
		if _match_menus != null:
			if tree.paused:
				if _mobile_controls_hud != null:
					_mobile_controls_hud.visible = false
				if _menus_interactive_mode:
					_match_menus.show_pause(_build_pause_data())
			else:
				_match_menus.hide_pause()
				if _mobile_controls_hud != null and _mobile_controls_enabled and not is_spectator_mode():
					_mobile_controls_hud.visible = true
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
	var is_dbg_on: bool = (lvl != TacticalDebugDrawer.DebugLevel.OFF)
	if _telemetry_panel != null:
		_telemetry_panel.visible = is_dbg_on
	if _status_label != null:
		_status_label.visible = is_dbg_on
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
	_stop_goal_celebration()
	if _camera != null and _camera.has_method("set_penalty_camera"):
		_camera.call("set_penalty_camera", false)
	_pause_timer = 0.0
	_human_passed_timer = 0.0
	_set_piece_type = SetPieceType.NONE
	_set_piece_taker = null
	_clear_offside()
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

	for i: int in range(_away_ai_players.size()):
		var opp: OpponentController = _away_ai_players[i]
		if is_instance_valid(opp):
			opp.spawn_position = _compute_kickoff_pos(MatchContext.TeamSide.AWAY, i)
			opp.reset_to_start()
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
	_apply_kickoff_formation()
	_update_status_label()
	_update_clock_label()
	_update_stamina_hud()
	_show_banner("KICKOFF (%s)" % ("HOME" if _kickoff_team == MatchContext.TeamSide.HOME else "AWAY"), kickoff_banner_duration)


func reset_match() -> void:
	_home_score = 0
	_away_score = 0
	_match_half = 1
	_half_elapsed_real = 0.0
	_half_time_timer = 0.0
	_kickoff_team = MatchContext.TeamSide.HOME
	_foul_counts.clear()
	_sent_off_home_slots.clear()
	_sent_off_away_slots.clear()
	_subs_remaining = MAX_SUBS_PER_TEAM
	_build_roster_identities()
	if _ref_rules != null:
		_ref_rules.reset_match()
	if _match_stats != null:
		_match_stats.reset()
	if _shootout != null:
		_shootout.reset()
	if _match_context != null:
		_match_context.attack_flip = 1
	_apply_side_swap_to_world(1)
	if _match_menus != null:
		_match_menus.hide_summary()
		_match_menus.hide_pause()
		_match_menus.update_shootout_tracker({"active": false}, false)
	var tree: SceneTree = get_tree()
	if tree != null:
		tree.paused = false
	reset_for_kickoff()
	_update_score_label()
	_update_clock_label()


func get_match_clock_seconds() -> float:
	return _half_elapsed_real


func get_match_half() -> int:
	return _match_half


func get_match_state_name() -> StringName:
	match _state:
		MatchState.KICKOFF_WAIT:
			return &"KICKOFF_WAIT"
		MatchState.PLAYING:
			return &"PLAYING"
		MatchState.GOAL_PAUSE:
			return &"GOAL_PAUSE"
		MatchState.SET_PIECE_WAIT:
			return &"SET_PIECE_WAIT"
		MatchState.HALF_TIME:
			return &"HALF_TIME"
		MatchState.FULL_TIME:
			return &"FULL_TIME"
	return &"PLAYING"


func get_active_set_piece_name() -> StringName:
	match _set_piece_type:
		SetPieceType.THROW_IN:
			return &"THROW_IN"
		SetPieceType.GOAL_KICK:
			return &"GOAL_KICK"
		SetPieceType.CORNER_KICK:
			return &"CORNER_KICK"
		SetPieceType.FREE_KICK:
			return &"FREE_KICK"
		SetPieceType.PENALTY_KICK:
			return &"PENALTY_KICK"
	return &"NONE"


func get_match_audio() -> MatchAudio:
	return _match_audio


func _update_clock_label() -> void:
	if _clock_label == null:
		return
	var half_frac: float = clampf(_half_elapsed_real / maxf(1.0, half_duration_real_sec), 0.0, 1.0)
	var base_min: int = 0 if _match_half == 1 else 45
	var disp_total_sec: int = base_min * 60 + int(round(half_frac * 45.0 * 60.0))
	var mm: int = disp_total_sec / 60
	var ss: int = disp_total_sec % 60
	var tag: String = "HT" if _state == MatchState.HALF_TIME else ("FT" if _state == MatchState.FULL_TIME else ("%dH" % _match_half))
	_clock_label.text = "%s  %02d:%02d" % [tag, mm, ss]


func _update_stamina_hud() -> void:
	if _stamina_bar == null:
		return
	var active_panel: Control = _stamina_bar.get_parent() as Control
	if active_panel != null:
		active_panel.visible = not is_spectator_mode()
	if is_spectator_mode() or not is_instance_valid(_player):
		return
	var stam: float = float(_player.call("get_stamina")) if _player.has_method("get_stamina") else 1.0
	_stamina_bar.value = clampf(stam * 100.0, 0.0, 100.0)
	var tint: Color = Color(0.22, 0.88, 0.34, 1.0)
	if stam < 0.25:
		tint = Color(0.95, 0.22, 0.18, 1.0)
	elif stam < 0.55:
		tint = Color(0.96, 0.72, 0.16, 1.0)
	_stamina_bar.modulate = tint
	if _stamina_role_label != null:
		var slots: Array[Dictionary] = FormationData.get_slots(FormationData.FormationType.ELEVEN_442)
		var slot_name: String = "LST"
		if not slots.is_empty():
			var idx: int = clampi(_human_slot_index, 0, slots.size() - 1)
			slot_name = str(slots[idx].get("slot_name", &"LST"))
		var p_tag: String = slot_name
		if _human_slot_index >= 0 and _human_slot_index < _home_identities.size():
			var id_d: Dictionary = _home_identities[_human_slot_index]
			p_tag = "#%d %s  %s" % [int(id_d.get("number", 9)), str(id_d.get("name", "")), slot_name]
		_stamina_role_label.text = "%s" % p_tag
	if _power_bar != null:
		var charging_p: bool = _player.has_method("is_charging_kick") and bool(_player.call("is_charging_kick"))
		var ch_p: float = clampf(float(_player.call("get_kick_charge")), 0.0, 1.0) if (charging_p and _player.has_method("get_kick_charge")) else 0.0
		_power_bar.value = ch_p * 100.0
		var p_tint: Color = Color(0.24, 0.90, 0.50, 1.0) if ch_p < 0.65 else (Color(0.98, 0.72, 0.14, 1.0) if ch_p < 0.85 else Color(0.96, 0.22, 0.20, 1.0))
		_power_bar.modulate = p_tint if charging_p else Color(0.35, 0.42, 0.52, 0.55)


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
	var form_name: String = FormationData.get_formation_display_name(_selected_formation as FormationData.FormationType)
	_status_label.text = "%s | Poss: %s | Cam: %s | Speed: %s%s | Slot: %s%s" % [
		form_name, poss_text, get_camera_mode_name(), speed_str, paused_str, slot_name, spec_tag
	]


func _show_banner(text: String, duration: float) -> void:
	if _banner_label != null:
		var top_y: float = 104.0 if (_shootout != null and _shootout.is_active()) else 76.0
		_banner_label.offset_top = top_y
		_banner_label.offset_bottom = top_y + 42.0
		_banner_label.text = text
		_banner_label.visible = true
		_banner_label.scale = Vector2(0.90, 0.90)
		_banner_label.modulate = Color(1.0, 1.0, 1.0, 0.0)
		if _banner_tween != null and _banner_tween.is_valid():
			_banner_tween.kill()
		_banner_tween = create_tween()
		_banner_tween.set_parallel(true)
		_banner_tween.tween_property(_banner_label, "scale", Vector2(1.0, 1.0), 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_banner_tween.tween_property(_banner_label, "modulate", Color(1.0, 1.0, 1.0, 1.0), 0.14)
	_banner_timer = maxf(0.0, duration)


# ──────────────────────────────────────────────────────────────────────────────
# Menus, Laws of the Game, Tactics, Substitutions & Penalty Shootout API
# ──────────────────────────────────────────────────────────────────────────────

func _setup_match_menus() -> void:
	var hud: Node = _resolve_node(NodePath(""), "../HUD")
	if hud == null:
		return
	_match_menus = MATCH_MENUS_SCRIPT.new() as MatchMenus
	_match_menus.name = "MatchMenus"
	add_child(_match_menus)
	_match_menus.bind_hud(hud)
	_match_menus.kickoff_requested.connect(_on_setup_kickoff_requested)
	_match_menus.resume_requested.connect(func() -> void:
		if is_match_paused():
			toggle_pause()
	)
	_match_menus.restart_requested.connect(func() -> void:
		reset_match()
	)
	_match_menus.open_setup_requested.connect(func() -> void:
		get_tree().paused = true
		_match_menus.show_setup(true)
	)
	_match_menus.start_second_half_requested.connect(func() -> void:
		if _match_menus != null:
			_match_menus.hide_summary()
		get_tree().paused = false
		_begin_second_half()
	)
	_match_menus.start_penalties_requested.connect(func() -> void:
		if _match_menus != null:
			_match_menus.hide_summary()
		get_tree().paused = false
		start_penalty_shootout()
	)
	_match_menus.formation_changed.connect(func(f_id: int) -> void:
		set_team_formation(f_id)
		if _match_menus != null and _match_menus.is_pause_visible():
			_match_menus.show_pause(_build_pause_data())
	)
	_match_menus.mentality_changed.connect(func(m_val: int) -> void:
		set_team_mentality(m_val as TeamCoordinator.TeamMentality)
		if _match_menus != null and _match_menus.is_pause_visible():
			_match_menus.show_pause(_build_pause_data())
	)
	_match_menus.substitution_requested.connect(func(slot_i: int, bench_i: int) -> void:
		substitute_player(slot_i, bench_i)
		if _match_menus != null and _match_menus.is_pause_visible():
			_match_menus.show_pause(_build_pause_data())
	)
	_match_menus.controls_mode_changed.connect(func(mob_enabled: bool) -> void:
		set_mobile_controls_enabled(mob_enabled)
		if _match_menus != null and _match_menus.is_pause_visible():
			_match_menus.show_pause(_build_pause_data())
	)
	_mobile_controls_hud = MOBILE_CONTROLS_SCRIPT.new() as MobileControlsHUD
	hud.add_child(_mobile_controls_hud)
	hud.move_child(_mobile_controls_hud, 0)
	_mobile_controls_hud.set_enabled(false)
	_mobile_controls_hud.move_vector_changed.connect(func(v: Vector2) -> void:
		if is_instance_valid(_player) and _player.has_method("set_virtual_move"):
			_player.call("set_virtual_move", v)
	)
	_mobile_controls_hud.button_changed.connect(_handle_mobile_button)


func _on_setup_kickoff_requested(config: Dictionary) -> void:
	_match_mode = int(config.get("mode", 0))
	_difficulty_level = int(config.get("difficulty", 1))
	half_duration_real_sec = float(config.get("half_duration_sec", 180.0))
	_side_swap_enabled = bool(config.get("side_swap", true))
	var f_id: int = int(config.get("formation", FormationData.FormationType.ELEVEN_442))
	var hk: Dictionary = config.get("home_kit", {})
	var ak: Dictionary = config.get("away_kit", {})
	if not hk.is_empty():
		_active_home_jersey = hk["jersey"]
		_active_home_shorts = hk["shorts"]
		_active_home_socks = hk["socks"]
	if not ak.is_empty():
		_active_away_jersey = ak["jersey"]
		_active_away_shorts = ak["shorts"]
		_active_away_socks = ak["socks"]
	_apply_team_kits()
	set_team_formation(f_id)
	set_difficulty(_difficulty_level)
	set_mobile_controls_enabled(bool(config.get("mobile_controls", false)))
	if _match_menus != null:
		_match_menus.show_setup(false)
	var tree: SceneTree = get_tree()
	if tree != null:
		tree.paused = false
	reset_match()
	if _match_mode == 2:
		start_penalty_shootout()


func _apply_team_kits() -> void:
	if _player != null:
		var pv: Node = _player.get_node_or_null("PlayerVisual")
		if pv != null and pv.has_method("apply_kit_colors"):
			pv.call("apply_kit_colors", _active_home_jersey, _active_home_shorts, _active_home_socks)
	for ai in _home_ai_pool:
		if is_instance_valid(ai):
			var v: Node = ai.get_node_or_null("PlayerVisual")
			if v != null and v.has_method("apply_kit_colors"):
				v.call("apply_kit_colors", _active_home_jersey, _active_home_shorts, _active_home_socks)
	for opp in _away_ai_players:
		if is_instance_valid(opp):
			var v2: Node = opp.get_node_or_null("PlayerVisual")
			if v2 != null and v2.has_method("apply_kit_colors"):
				v2.call("apply_kit_colors", _active_away_jersey, _active_away_shorts, _active_away_socks)


func set_team_formation(f_id: int) -> void:
	_selected_formation = f_id
	if _home_coordinator != null:
		_home_coordinator.formation = f_id as FormationData.FormationType
		_home_coordinator.update_assignments()
	_update_status_label()


func set_team_mentality(m: TeamCoordinator.TeamMentality) -> void:
	if _home_coordinator != null:
		_home_coordinator.set_mentality(m)
		_home_coordinator.update_assignments()
		if _match_menus != null:
			_match_menus.show_ticker("MENTALITY: %s" % _home_coordinator.get_mentality_label(), Color(0.32, 0.72, 1.0, 0.90), 1.8)


func set_difficulty(level: int) -> void:
	_difficulty_level = clampi(level, 0, 2)
	for opp in _away_ai_players:
		if is_instance_valid(opp) and opp.has_method("apply_difficulty"):
			opp.apply_difficulty(_difficulty_level)
	for mate in _home_ai_pool:
		if is_instance_valid(mate) and mate.has_method("apply_difficulty"):
			mate.apply_difficulty(1) # Keep friendly AI balanced at PRO
	if is_instance_valid(_home_gk) and _home_gk.has_method("apply_difficulty"):
		_home_gk.call("apply_difficulty", 1)
	if is_instance_valid(_away_gk) and _away_gk.has_method("apply_difficulty"):
		_away_gk.call("apply_difficulty", _difficulty_level)


func substitute_player(slot_idx: int, bench_idx: int) -> bool:
	if _subs_remaining <= 0:
		return false
	if slot_idx < 0 or slot_idx >= _home_identities.size():
		return false
	if bench_idx < 0 or bench_idx >= _home_bench.size():
		return false
	if bool(_sent_off_home_slots.get(slot_idx, false)):
		return false
	var bench_entry: Dictionary = _home_bench[bench_idx]
	if bool(bench_entry.get("used", false)):
		return false

	bench_entry["used"] = true
	_home_bench[bench_idx] = bench_entry
	var new_id: Dictionary = bench_entry.duplicate()
	_home_identities[slot_idx] = new_id
	_subs_remaining -= 1
	if _ref_rules != null:
		_ref_rules.record_stoppage_sub()

	var actor: CharacterBody3D = _player if (slot_idx == _human_slot_index and _player != null) else (_home_ai_pool[slot_idx] if slot_idx < _home_ai_pool.size() else null)
	if is_instance_valid(actor):
		if actor.get("_stamina") != null:
			actor.set("_stamina", 1.0)
		var vis: Node = actor.get_node_or_null("PlayerVisual")
		if vis != null and vis.has_method("apply_player_identity"):
			vis.call("apply_player_identity", new_id)

	if _match_menus != null:
		_match_menus.show_ticker("SUB IN: #%d %s" % [int(new_id["number"]), String(new_id["name"])], Color(0.20, 0.88, 0.44, 0.92), 3.0)
	_update_stamina_hud()
	return true


func _begin_second_half() -> void:
	_match_half = 2
	_half_elapsed_real = 0.0
	_kickoff_team = MatchContext.TeamSide.AWAY
	if _ref_rules != null:
		_ref_rules.reset_half_stoppage()
	if _side_swap_enabled and _match_context != null:
		_match_context.attack_flip = -1
		_apply_side_swap_to_world(-1)
	reset_for_kickoff()


func _apply_side_swap_to_world(flip: int) -> void:
	if _east_goal_zone != null:
		_east_goal_zone.set("scoring_side", &"home" if flip == 1 else &"away")
	if _west_goal_zone != null:
		_west_goal_zone.set("scoring_side", &"away" if flip == 1 else &"home")
	if _player != null:
		_player.set("goal_mouth_x", GOAL_LINE_X if flip == 1 else -GOAL_LINE_X)
	if _home_gk != null:
		var h_gx: float = -51.0 if flip == 1 else 51.0
		_home_gk.set("goal_side", -1 if flip == 1 else 1)
		_home_gk.set("spawn_position", Vector3(h_gx, 0.0, 0.0))
		_home_gk.set("spawn_yaw_rad", 0.0 if flip == 1 else PI)
	if _away_gk != null:
		var a_gx: float = 51.0 if flip == 1 else -51.0
		_away_gk.set("goal_side", 1 if flip == 1 else -1)
		_away_gk.set("spawn_position", Vector3(a_gx, 0.0, 0.0))
		_away_gk.set("spawn_yaw_rad", PI if flip == 1 else 0.0)
	for mate in _home_ai_pool:
		if is_instance_valid(mate):
			mate.attack_goal_x = GOAL_LINE_X if flip == 1 else -GOAL_LINE_X
			mate.defend_goal_x = -GOAL_LINE_X if flip == 1 else GOAL_LINE_X
	for opp in _away_ai_players:
		if is_instance_valid(opp):
			opp.attack_goal_x = -GOAL_LINE_X if flip == 1 else GOAL_LINE_X
			opp.defend_goal_x = GOAL_LINE_X if flip == 1 else -GOAL_LINE_X


func _get_display_minute() -> int:
	var half_frac: float = clampf(_half_elapsed_real / maxf(0.1, half_duration_real_sec), 0.0, 1.15)
	var base_min: int = 0 if _match_half == 1 else 45
	return maxi(1, base_min + int(ceil(half_frac * 45.0)))


func _slot_key_for_index(team_side: int, slot_idx: int) -> String:
	var prefix: String = "H:" if team_side == MatchContext.TeamSide.HOME else "A:"
	return prefix + str(maxi(0, slot_idx))


func _find_slot_for_actor(actor: Node3D, team_side: int) -> int:
	if team_side == MatchContext.TeamSide.HOME:
		if actor == _player:
			return _human_slot_index
		if actor is OpponentController:
			return _home_ai_pool.find(actor as OpponentController)
	else:
		if actor is OpponentController:
			return _away_ai_players.find(actor as OpponentController)
	return -1


func _actor_meta(actor: Node3D) -> Dictionary:
	if not is_instance_valid(actor) or _match_context == null:
		return {"key": "", "number": 0, "name": "Player"}
	var ts: int = _match_context.get_team_side(actor)
	var sl: int = _find_slot_for_actor(actor, ts)
	var k: String = _slot_key_for_index(ts, sl)
	var vis: Node = actor.get_node_or_null("PlayerVisual")
	if vis != null and vis.has_method("get_player_identity"):
		var id_d: Dictionary = vis.call("get_player_identity") as Dictionary
		return {"key": k, "number": int(id_d.get("number", sl + 2)), "name": str(id_d.get("name", actor.name))}
	return {"key": k, "number": sl + 2, "name": actor.name}


func _apply_card_by_key(actor_key: String, team_side: int, slot_idx: int, req_card: StringName) -> StringName:
	if _ref_rules == null:
		return &"none"
	var result: StringName = _ref_rules.issue_card(actor_key, req_card)
	if result == &"none":
		return result
	var ids: Array[Dictionary] = _home_identities if team_side == MatchContext.TeamSide.HOME else _away_identities
	var pname: String = String(ids[slot_idx].get("name", "#%d" % (slot_idx + 2))) if (slot_idx >= 0 and slot_idx < ids.size()) else "Player"
	var pnum: int = int(ids[slot_idx].get("number", slot_idx + 2)) if (slot_idx >= 0 and slot_idx < ids.size()) else slot_idx + 2
	var st_team: int = 0 if team_side == MatchContext.TeamSide.HOME else 1
	if result == &"yellow":
		if _match_stats != null:
			_match_stats.record_card(st_team, false, actor_key, pnum, pname)
		if _match_menus != null:
			_match_menus.show_ticker("YELLOW CARD  #%d %s" % [pnum, pname], Color(0.98, 0.84, 0.12, 0.96), 3.4)
	elif result == &"second_yellow" or result == &"red":
		if _match_stats != null:
			_match_stats.record_card(st_team, true, actor_key, pnum, pname)
		var label_t: String = "2ND YELLOW -> RED!" if result == &"second_yellow" else "RED CARD!"
		if _match_menus != null:
			_match_menus.show_ticker("%s  #%d %s" % [label_t, pnum, pname], Color(0.96, 0.18, 0.20, 0.98), 4.0)
		_send_off_slot(team_side, slot_idx)
	return result


func _send_off_slot(team_side: int, slot_idx: int) -> void:
	if slot_idx < 0:
		return
	if team_side == MatchContext.TeamSide.HOME:
		_sent_off_home_slots[slot_idx] = true
		if slot_idx == _human_slot_index:
			var next_slot: int = _find_closest_home_slot_to_ball(slot_idx)
			if next_slot >= 0:
				_activate_human_on_slot(next_slot)
			else:
				set_spectator_mode(true)
		if slot_idx < _home_ai_pool.size() and is_instance_valid(_home_ai_pool[slot_idx]):
			_park_actor(_home_ai_pool[slot_idx])
			if _match_context != null:
				_match_context.unregister_player(_home_ai_pool[slot_idx])
	else:
		_sent_off_away_slots[slot_idx] = true
		if slot_idx < _away_ai_players.size() and is_instance_valid(_away_ai_players[slot_idx]):
			_park_actor(_away_ai_players[slot_idx])
			if _match_context != null:
				_match_context.unregister_player(_away_ai_players[slot_idx])
	_rebuild_active_actor_lists()
	_update_player_pass_targets()
	if _home_coordinator != null:
		_home_coordinator.update_assignments()
	if _away_coordinator != null:
		_away_coordinator.update_assignments()


func _build_pause_data() -> Dictionary:
	var slots: Array[Dictionary] = FormationData.get_slots(_selected_formation as FormationData.FormationType)
	var active_list: Array[Dictionary] = []
	for i: int in range(_home_identities.size()):
		var id_d: Dictionary = _home_identities[i]
		var actor: CharacterBody3D = _player if (i == _human_slot_index and _player != null) else (_home_ai_pool[i] if i < _home_ai_pool.size() else null)
		var sta: float = 1.0
		if is_instance_valid(actor) and actor.has_method("get_stamina"):
			sta = float(actor.call("get_stamina"))
		var key: String = _slot_key_for_index(MatchContext.TeamSide.HOME, i)
		var role_str: String = String(slots[i].get("slot_name", "SUB")) if i < slots.size() else "SUB"
		active_list.append({
			"slot": i,
			"number": int(id_d.get("number", i + 2)),
			"name": String(id_d.get("name", "")),
			"role": role_str,
			"stamina": sta,
			"yellow": _ref_rules.get_yellow_count(key) if _ref_rules != null else 0,
			"red": bool(_sent_off_home_slots.get(i, false)),
		})
	return {
		"formation": _selected_formation,
		"mentality": int(_home_coordinator.mentality) if _home_coordinator != null else 0,
		"subs_remaining": _subs_remaining,
		"mobile_controls": _mobile_controls_enabled,
		"active_players": active_list,
		"bench_players": _home_bench.duplicate(true),
	}


func start_penalty_shootout() -> void:
	if _shootout == null:
		return
	_stop_goal_celebration()
	_clear_offside()
	_shootout.start(0)
	_setup_shootout_kick()


func _setup_shootout_kick() -> void:
	if _shootout == null or _ball == null:
		return
	var human_kicking: bool = (_shootout.current_team == 0)
	_shootout_gk_dived = false
	_shootout_ai_kick_timer = PenaltyShootout.WAIT_AI_SHOT_SEC
	_state = MatchState.SET_PIECE_WAIT
	_set_piece_type = SetPieceType.PENALTY_KICK
	_set_piece_team = MatchContext.TeamSide.HOME if human_kicking else MatchContext.TeamSide.AWAY
	_set_all_ai_enabled(false)

	# Park all outfielders out of the way, keep only taker + defending GK on the East penalty box.
	var pen_spot := Vector3(GOAL_LINE_X - 11.0, 0.20, 0.0)
	_set_piece_spot = Vector3(pen_spot.x, 0.0, 0.0)
	for m in _home_ai_pool:
		if is_instance_valid(m):
			m.global_position = Vector3(12.0, 0.0, float(_home_ai_pool.find(m) - 5) * 1.8)
			m.velocity = Vector3.ZERO
	for o in _away_ai_players:
		if is_instance_valid(o):
			o.global_position = Vector3(8.0, 0.0, float(_away_ai_players.find(o) - 5) * 1.8)
			o.velocity = Vector3.ZERO

	var taker: CharacterBody3D = null
	var gk: CharacterBody3D = _away_gk if human_kicking else _home_gk
	if is_instance_valid(gk):
		gk.global_position = Vector3(GOAL_LINE_X - 0.55, 0.0, 0.0)
		gk.velocity = Vector3.ZERO
		gk.rotation.y = PI
		if gk.has_method("set_ai_enabled"):
			gk.call("set_ai_enabled", human_kicking)
		gk.reset_physics_interpolation()

	if is_instance_valid(_home_gk if human_kicking else _away_gk):
		var idle_gk: CharacterBody3D = _home_gk if human_kicking else _away_gk
		idle_gk.global_position = Vector3(0.0, 0.0, -18.0)
		idle_gk.velocity = Vector3.ZERO
		if idle_gk.has_method("set_ai_enabled"):
			idle_gk.call("set_ai_enabled", false)

	if human_kicking:
		if is_instance_valid(_player):
			_unpark_actor(_player, Vector3(pen_spot.x - 1.1, 0.0, 0.0), Vector3.ZERO, 0.0)
			taker = _player
	else:
		if not _away_ai_players.is_empty():
			var idx: int = _shootout.kick_index_away % _away_ai_players.size()
			taker = _away_ai_players[idx]
			if is_instance_valid(taker):
				_unpark_actor(taker, Vector3(pen_spot.x - 1.1, 0.0, 0.0), Vector3.ZERO, 0.0)
				taker.set_ai_enabled(false)

	_set_piece_taker = taker
	_ball.call("request_serve", pen_spot, Vector3.ZERO, Vector3.ZERO, false)
	if _camera != null and _camera.has_method("set_penalty_camera"):
		_camera.call("set_penalty_camera", true, taker, GOAL_LINE_X)
	_shootout.mark_setup_done()
	if _match_menus != null:
		_match_menus.update_shootout_tracker(_shootout.get_tracker_state(), human_kicking)
	if _banner_label != null:
		_banner_label.visible = false


func _process_penalty_shootout(delta: float) -> void:
	if _shootout == null:
		return
	var human_kicking: bool = (_shootout.current_team == 0)

	# Human controls defending GK when AWAY kicks
	if not human_kicking and (_shootout.phase == PenaltyShootout.Phase.WAIT_SHOT or _shootout.phase == PenaltyShootout.Phase.BALL_IN_FLIGHT):
		if is_instance_valid(_home_gk) and not _shootout_gk_dived:
			var move_z: float = 0.0
			if Input.is_action_pressed("move_up") or Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
				move_z -= 1.0
			if Input.is_action_pressed("move_down") or Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
				move_z += 1.0
			var want_dive: bool = Input.is_action_just_pressed("kick_lob") or Input.is_action_just_pressed("kick_shot") or Input.is_key_pressed(KEY_SPACE)
			if want_dive and _home_gk.has_method("trigger_manual_dive"):
				_shootout_gk_dived = true
				_home_gk.call("trigger_manual_dive", move_z, Input.is_key_pressed(KEY_SHIFT))
			else:
				_home_gk.global_position.z = clampf(_home_gk.global_position.z + move_z * 4.4 * delta, -3.1, 3.1)

		if _shootout.phase == PenaltyShootout.Phase.WAIT_SHOT:
			_shootout_ai_kick_timer -= delta
			if _shootout_ai_kick_timer <= 0.0 and _ball != null:
				var aim_z: float = [-2.6, 2.5, -1.8, 2.7, 0.2][_shootout.kick_index_away % 5]
				var s_dir := Vector3(11.0, 0.0, aim_z).normalized()
				_ball.call("request_kick", s_dir, 22.0, 1.5 + float(_shootout.kick_index_away % 2) * 1.4, false, 0.5, Vector3.ZERO, &"shot", _set_piece_taker)
				_shootout.mark_ball_kicked()

	var ev: StringName = _shootout.tick(delta)
	if ev == &"next_kick":
		_setup_shootout_kick()
	elif ev == &"finished":
		_state = MatchState.FULL_TIME
		if _camera != null and _camera.has_method("set_penalty_camera"):
			_camera.call("set_penalty_camera", false)
		if _match_audio != null:
			_match_audio.play_whistle_fulltime()
		if _match_menus != null:
			_match_menus.update_shootout_tracker({"active": false}, false)
			var w_str: String = "HOME" if _shootout.winner_team == 0 else "AWAY"
			_show_banner("SHOOTOUT WINNER: %s (%d-%d)" % [w_str, _shootout.home_score, _shootout.away_score], 0.0)
			if _menus_interactive_mode and _match_stats != null:
				_match_menus.show_summary("PENALTY SHOOTOUT", _shootout.home_score, _shootout.away_score, _match_stats.to_summary_dict(), true, false, _shootout.winner_team)
	elif _match_menus != null:
		_match_menus.update_shootout_tracker(_shootout.get_tracker_state(), human_kicking)


func get_referee_rules() -> RefereeRules:
	return _ref_rules


func get_match_stats() -> MatchStats:
	return _match_stats


func get_penalty_shootout() -> PenaltyShootout:
	return _shootout


func get_match_menus() -> MatchMenus:
	return _match_menus


func get_mobile_controls_hud() -> MobileControlsHUD:
	return _mobile_controls_hud


func is_mobile_controls_enabled() -> bool:
	return _mobile_controls_enabled


func set_mobile_controls_enabled(enabled: bool) -> void:
	_mobile_controls_enabled = enabled
	_mobile_dash_is_down = false
	_mobile_dash_down_elapsed = 0.0
	_mobile_gk_high_held = false
	for i: int in range(4):
		_mobile_key_down[i] = 0
	if _mobile_controls_hud != null:
		var menu_open: bool = _match_menus != null and (_match_menus.is_setup_visible() or _match_menus.is_pause_visible() or _match_menus.is_summary_visible())
		_mobile_controls_hud.set_enabled(enabled and not is_spectator_mode() and not menu_open)
	if is_instance_valid(_player) and _player.has_method("set_mobile_4btn_mode"):
		_player.call("set_mobile_4btn_mode", enabled)
	if is_instance_valid(_aim_reticle):
		_aim_reticle.set("directional_only_mode", enabled)
	var hud: Node = _resolve_node(NodePath(""), "../HUD")
	if hud != null:
		var stam_panel := hud.get_node_or_null("StaminaPanel") as Control
		if stam_panel != null:
			if enabled:
				stam_panel.offset_top = -270.0
				stam_panel.offset_bottom = -194.0
			else:
				stam_panel.offset_top = -92.0
				stam_panel.offset_bottom = -16.0


func _get_mobile_context_mode() -> StringName:
	if _shootout != null and _shootout.is_active() and _shootout.current_team == 1:
		return &"shootout_gk"
	if _state == MatchState.SET_PIECE_WAIT and (_set_piece_type == SetPieceType.CORNER_KICK or _set_piece_type == SetPieceType.GOAL_KICK):
		return &"set_piece_lob"
	if _state == MatchState.PLAYING and _match_context != null and _match_context.possession == MatchContext.TeamPossession.AWAY:
		return &"defend"
	return &"attack"


func _update_mobile_controls_hud(delta: float) -> void:
	if _mobile_dash_is_down:
		_mobile_dash_down_elapsed += delta
	if not _mobile_controls_enabled or _mobile_controls_hud == null:
		return
	var menu_open: bool = _match_menus != null and (_match_menus.is_setup_visible() or _match_menus.is_pause_visible() or _match_menus.is_summary_visible())
	var should_show: bool = (not is_spectator_mode()) and (not menu_open)
	if _mobile_controls_hud.visible != should_show:
		_mobile_controls_hud.visible = should_show
	if not should_show:
		return
	var ctx_mode: StringName = _get_mobile_context_mode()
	_mobile_controls_hud.set_context_mode(ctx_mode)
	var charge_slot: int = -1
	var charge_val: float = 0.0
	if is_instance_valid(_player) and _player.has_method("is_charging_kick") and bool(_player.call("is_charging_kick")):
		charge_val = clampf(float(_player.call("get_kick_charge")), 0.0, 1.0)
		var kt: StringName = _player.call("get_active_kick_type") as StringName
		if kt == &"through" or kt == &"lob":
			charge_slot = 0
		elif kt == &"pass":
			charge_slot = 1
		elif kt == &"shot":
			charge_slot = 2
	_mobile_controls_hud.set_charge_progress(charge_slot, charge_val)


func _handle_mobile_button(slot_idx: int, pressed: bool) -> void:
	if not _mobile_controls_enabled or not is_instance_valid(_player):
		return
	var ctx_mode: StringName = _get_mobile_context_mode()
	if ctx_mode == &"shootout_gk":
		if slot_idx == 3:
			_mobile_gk_high_held = pressed
		elif pressed and is_instance_valid(_home_gk) and _home_gk.has_method("trigger_manual_dive"):
			if slot_idx == 0:
				_shootout_gk_dived = true
				_home_gk.call("trigger_manual_dive", 0.0, false)
			elif slot_idx == 1:
				_shootout_gk_dived = true
				_home_gk.call("trigger_manual_dive", -1.0, _mobile_gk_high_held)
			elif slot_idx == 2:
				_shootout_gk_dived = true
				_home_gk.call("trigger_manual_dive", 1.0, _mobile_gk_high_held)
		return

	if ctx_mode == &"defend":
		match slot_idx:
			0:
				if pressed:
					switch_to_nearest_teammate()
			1:
				_player.call("set_virtual_button", &"press", pressed)
			2:
				_player.call("set_virtual_button", &"slide", pressed)
			3:
				_player.call("set_virtual_button", &"sprint", pressed)
		return

	# Attack / Set-Piece Lob
	match slot_idx:
		0:
			var act: StringName = &"lob" if ctx_mode == &"set_piece_lob" else &"through"
			_player.call("set_virtual_button", act, pressed)
		1:
			_player.call("set_virtual_button", &"pass", pressed)
		2:
			_player.call("set_virtual_button", &"shot", pressed)
		3:
			_player.call("set_virtual_button", &"sprint", pressed)
			if pressed:
				_mobile_dash_is_down = true
				_mobile_dash_down_elapsed = 0.0
			else:
				var was_quick_tap: bool = _mobile_dash_is_down and _mobile_dash_down_elapsed < 0.18
				_mobile_dash_is_down = false
				_mobile_dash_down_elapsed = 0.0
				if was_quick_tap and _ball != null:
					var bp: Vector3 = _ball.global_position
					var pd: float = Vector2(bp.x - _player.global_position.x, bp.z - _player.global_position.z).length()
					if pd <= 1.85:
						_player.call("set_virtual_button", &"skill", true)
						_player.call("set_virtual_button", &"skill", false)
