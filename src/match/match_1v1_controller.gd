extends Node
class_name Match1v1Controller

enum MatchState { PLAYING, GOAL_PAUSE }

@export var player_path: NodePath
@export var opponent_path: NodePath
@export var home_gk_path: NodePath
@export var away_gk_path: NodePath
@export var ball_path: NodePath
@export var east_goal_zone_path: NodePath
@export var west_goal_zone_path: NodePath
@export var score_label_path: NodePath
@export var banner_label_path: NodePath

@export var goal_pause_duration: float = 1.4
@export var kickoff_banner_duration: float = 1.0
@export var save_banner_duration: float = 0.85
@export var player_kickoff_pos: Vector3 = Vector3(-6.0, 0.0, 0.0)
@export var opponent_kickoff_pos: Vector3 = Vector3(6.0, 0.0, 0.0)
@export var home_gk_kickoff_pos: Vector3 = Vector3(-18.6, 0.0, 0.0)
@export var away_gk_kickoff_pos: Vector3 = Vector3(18.6, 0.0, 0.0)
@export var ball_kickoff_pos: Vector3 = Vector3(0.0, 0.20, 0.0)

var _player: Node3D = null
var _opponent: Node3D = null
var _home_gk: Node3D = null
var _away_gk: Node3D = null
var _ball: Node3D = null
var _east_goal_zone: Area3D = null
var _west_goal_zone: Area3D = null
var _score_label: Label = null
var _banner_label: Label = null

var _state: MatchState = MatchState.PLAYING
var _player_score: int = 0
var _opponent_score: int = 0
var _pause_timer: float = 0.0
var _banner_timer: float = 0.0
var _match_context: MatchContext = null
var _home_coordinator: TeamCoordinator = null
var _away_coordinator: TeamCoordinator = null


func _ready() -> void:
	_player = _resolve_node(player_path, "../Player") as Node3D
	_opponent = _resolve_node(opponent_path, "../Opponent") as Node3D
	_home_gk = _resolve_node(home_gk_path, "../HomeGK") as Node3D
	_away_gk = _resolve_node(away_gk_path, "../AwayGK") as Node3D
	_ball = _resolve_node(ball_path, "../Ball") as Node3D
	_east_goal_zone = _resolve_node(east_goal_zone_path, "../EastGoal/GoalZone") as Area3D
	_west_goal_zone = _resolve_node(west_goal_zone_path, "../WestGoal/GoalZone") as Area3D
	_score_label = _resolve_node(score_label_path, "../HUD/ScoreLabel") as Label
	_banner_label = _resolve_node(banner_label_path, "../HUD/BannerLabel") as Label

	if _player != null:
		_player.set("spawn_position", player_kickoff_pos)
		_player.set("spawn_yaw_rad", 0.0)
	if _opponent != null:
		_opponent.set("spawn_position", opponent_kickoff_pos)
		_opponent.set("spawn_yaw_rad", PI)
	if _home_gk != null:
		_home_gk.set("spawn_position", home_gk_kickoff_pos)
		_home_gk.set("spawn_yaw_rad", 0.0)
	if _away_gk != null:
		_away_gk.set("spawn_position", away_gk_kickoff_pos)
		_away_gk.set("spawn_yaw_rad", PI)
	if _ball != null:
		_ball.set("spawn_position", ball_kickoff_pos)
		if _ball.has_signal(&"gk_ball_parried"):
			_ball.connect(&"gk_ball_parried", Callable(self, "_on_gk_ball_parried"))
		if _ball.has_signal(&"gk_ball_caught"):
			_ball.connect(&"gk_ball_caught", Callable(self, "_on_gk_ball_caught"))

	if _east_goal_zone != null and _east_goal_zone.has_signal(&"goal_scored"):
		_east_goal_zone.connect(&"goal_scored", Callable(self, "_on_goal_scored"))
	if _west_goal_zone != null and _west_goal_zone.has_signal(&"goal_scored"):
		_west_goal_zone.connect(&"goal_scored", Callable(self, "_on_goal_scored"))

	_setup_team_ai()

	_state = MatchState.PLAYING
	_player_score = 0
	_opponent_score = 0
	_pause_timer = 0.0
	_update_score_label()
	_show_banner("KICKOFF", kickoff_banner_duration)


func _physics_process(delta: float) -> void:
	if Input.is_action_just_pressed("reset"):
		reset_match()
		return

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


func _on_goal_scored(scoring_side: StringName) -> void:
	if _state != MatchState.PLAYING:
		return

	var banner_text: String = "OPPONENT SCORES!"
	if scoring_side == &"player":
		_player_score += 1
		banner_text = "PLAYER SCORES!"
	else:
		_opponent_score += 1

	_state = MatchState.GOAL_PAUSE
	_pause_timer = maxf(0.0, goal_pause_duration)
	if _opponent != null and _opponent.has_method("set_ai_enabled"):
		_opponent.call("set_ai_enabled", false)
	if _home_gk != null and _home_gk.has_method("set_ai_enabled"):
		_home_gk.call("set_ai_enabled", false)
	if _away_gk != null and _away_gk.has_method("set_ai_enabled"):
		_away_gk.call("set_ai_enabled", false)

	_update_score_label()
	_show_banner(banner_text, 0.0)


func _on_gk_ball_parried(_keeper: Node3D, _contact_world_pos: Vector3, _deflect_dir: Vector3) -> void:
	if _state == MatchState.PLAYING:
		_show_banner("SAVE!", save_banner_duration)


func _on_gk_ball_caught(_keeper: Node3D, _contact_world_pos: Vector3) -> void:
	if _state == MatchState.PLAYING:
		_show_banner("SAVE!", save_banner_duration)


func reset_for_kickoff() -> void:
	_state = MatchState.PLAYING
	_pause_timer = 0.0

	if _player != null and _player.has_method("reset_to_start"):
		_player.call("reset_to_start")
	if _opponent != null:
		if _opponent.has_method("reset_to_start"):
			_opponent.call("reset_to_start")
		if _opponent.has_method("set_ai_enabled"):
			_opponent.call("set_ai_enabled", true)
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

	_show_banner("KICKOFF", kickoff_banner_duration)


func reset_match() -> void:
	_player_score = 0
	_opponent_score = 0
	reset_for_kickoff()
	_update_score_label()


func get_match_state() -> MatchState:
	return _state


func get_player_score() -> int:
	return _player_score


func get_opponent_score() -> int:
	return _opponent_score


func get_score_text() -> String:
	return _score_label.text if _score_label != null else "Player %d - %d Opponent" % [_player_score, _opponent_score]


func get_banner_text() -> String:
	return _banner_label.text if _banner_label != null else ""


func get_match_context() -> MatchContext:
	return _match_context


func get_home_coordinator() -> TeamCoordinator:
	return _home_coordinator


func get_away_coordinator() -> TeamCoordinator:
	return _away_coordinator


func _setup_team_ai() -> void:
	_match_context = get_node_or_null("MatchContext") as MatchContext
	if _match_context == null:
		_match_context = MatchContext.new()
		_match_context.name = "MatchContext"
		add_child(_match_context)

	_home_coordinator = get_node_or_null("HomeCoordinator") as TeamCoordinator
	if _home_coordinator == null:
		_home_coordinator = TeamCoordinator.new()
		_home_coordinator.name = "HomeCoordinator"
		add_child(_home_coordinator)

	_away_coordinator = get_node_or_null("AwayCoordinator") as TeamCoordinator
	if _away_coordinator == null:
		_away_coordinator = TeamCoordinator.new()
		_away_coordinator.name = "AwayCoordinator"
		add_child(_away_coordinator)

	var extents := Vector2(20.0, 12.5)
	if _ball != null:
		var hx: Variant = _ball.get("pitch_half_x")
		var hz: Variant = _ball.get("pitch_half_z")
		if (hx is float or hx is int) and (hz is float or hz is int):
			extents = Vector2(float(hx), float(hz))
		var gmz: Variant = _ball.get("goal_mouth_half_z")
		if gmz is float or gmz is int:
			_match_context.goal_mouth_half_z = float(gmz)
		if _ball is RigidBody3D:
			_match_context.set_ball(_ball as RigidBody3D)

	_match_context.pitch_half_extents = extents
	if _player is CharacterBody3D:
		_match_context.register_player(_player as CharacterBody3D, MatchContext.TeamSide.HOME, false)
	if _home_gk is CharacterBody3D:
		_match_context.register_player(_home_gk as CharacterBody3D, MatchContext.TeamSide.HOME, true)
	if _opponent is CharacterBody3D:
		_match_context.register_player(_opponent as CharacterBody3D, MatchContext.TeamSide.AWAY, false)
	if _away_gk is CharacterBody3D:
		_match_context.register_player(_away_gk as CharacterBody3D, MatchContext.TeamSide.AWAY, true)

	_home_coordinator.team_side = MatchContext.TeamSide.HOME
	_home_coordinator.set_match_context(_match_context)
	_away_coordinator.team_side = MatchContext.TeamSide.AWAY
	_away_coordinator.set_match_context(_match_context)

	if _opponent != null:
		if _opponent.has_method("set_match_context"):
			_opponent.call("set_match_context", _match_context)
		if _opponent.has_method("set_team_coordinator"):
			_opponent.call("set_team_coordinator", _away_coordinator)
	if _home_gk != null and _home_gk.has_method("set_match_context"):
		_home_gk.call("set_match_context", _match_context)
	if _away_gk != null and _away_gk.has_method("set_match_context"):
		_away_gk.call("set_match_context", _match_context)

	_match_context.update_context(0.0)
	_home_coordinator.update_assignments()
	_away_coordinator.update_assignments()


func _resolve_node(explicit_path: NodePath, fallback_path: String) -> Node:
	if not explicit_path.is_empty():
		return get_node_or_null(explicit_path)
	return get_node_or_null(fallback_path)


func _update_score_label() -> void:
	if _score_label != null:
		_score_label.text = "Player %d - %d Opponent" % [_player_score, _opponent_score]


func _show_banner(text: String, duration: float) -> void:
	if _banner_label != null:
		_banner_label.text = text
		_banner_label.visible = true
	_banner_timer = maxf(0.0, duration)
