class_name PenaltyShootout
extends RefCounted

## Best-of-5 + Sudden Death Penalty Shootout state machine.
## Team indices: 0 = HOME (human shooter / human-controlled GK), 1 = AWAY.

enum Phase {
	INACTIVE,
	SETUP_KICK,
	WAIT_SHOT,
	BALL_IN_FLIGHT,
	RESOLVE_KICK,
	FINISHED,
}

const REG_KICKS_PER_TEAM: int = 5
const RESOLVE_PAUSE_SEC: float = 1.65
const WAIT_AI_SHOT_SEC: float = 1.25
const MAX_FLIGHT_SEC: float = 2.6

var phase: Phase = Phase.INACTIVE
var current_team: int = 0       # 0 = HOME kicks, 1 = AWAY kicks
var kick_index_home: int = 0
var kick_index_away: int = 0
var home_score: int = 0
var away_score: int = 0
var home_results: Array[int] = []   # 1 = scored, -1 = missed/saved
var away_results: Array[int] = []
var winner_team: int = -1
var is_sudden_death: bool = false
var timer: float = 0.0
var last_outcome_text: String = ""
var last_kick_scored: bool = false
var pending_score_recorded: bool = false


func is_active() -> bool:
	return phase != Phase.INACTIVE and phase != Phase.FINISHED


func is_finished() -> bool:
	return phase == Phase.FINISHED


func start(first_team: int = 0) -> void:
	current_team = 0 if first_team == 0 else 1
	kick_index_home = 0
	kick_index_away = 0
	home_score = 0
	away_score = 0
	home_results.clear()
	away_results.clear()
	winner_team = -1
	is_sudden_death = false
	timer = 0.0
	last_outcome_text = ""
	last_kick_scored = false
	pending_score_recorded = false
	phase = Phase.SETUP_KICK


func reset() -> void:
	phase = Phase.INACTIVE
	current_team = 0
	kick_index_home = 0
	kick_index_away = 0
	home_score = 0
	away_score = 0
	home_results.clear()
	away_results.clear()
	winner_team = -1
	is_sudden_death = false
	timer = 0.0
	last_outcome_text = ""
	pending_score_recorded = false


func mark_setup_done() -> void:
	if phase == Phase.SETUP_KICK:
		phase = Phase.WAIT_SHOT
		timer = 0.0
		pending_score_recorded = false


func mark_ball_kicked() -> void:
	if phase == Phase.WAIT_SHOT:
		phase = Phase.BALL_IN_FLIGHT
		timer = 0.0


func resolve_current_kick(scored: bool, reason: String = "") -> void:
	if phase != Phase.BALL_IN_FLIGHT and phase != Phase.WAIT_SHOT:
		return
	if pending_score_recorded:
		return
	pending_score_recorded = true
	last_kick_scored = scored
	if current_team == 0:
		home_results.append(1 if scored else -1)
		kick_index_home += 1
		if scored:
			home_score += 1
	else:
		away_results.append(1 if scored else -1)
		kick_index_away += 1
		if scored:
			away_score += 1

	if scored:
		last_outcome_text = "GOAL!"
	else:
		last_outcome_text = reason if not reason.is_empty() else "SAVED!"

	phase = Phase.RESOLVE_KICK
	timer = RESOLVE_PAUSE_SEC


## Returns true if the shootout has a mathematical winner (early clinch or sudden death finish).
func check_winner() -> int:
	if kick_index_home <= REG_KICKS_PER_TEAM and kick_index_away <= REG_KICKS_PER_TEAM:
		var home_rem := REG_KICKS_PER_TEAM - kick_index_home
		var away_rem := REG_KICKS_PER_TEAM - kick_index_away
		if home_score > away_score + away_rem:
			return 0
		if away_score > home_score + home_rem:
			return 1
		if home_rem == 0 and away_rem == 0:
			if home_score > away_score:
				return 0
			if away_score > home_score:
				return 1
			is_sudden_death = true
			return -1
		return -1

	# Sudden death: both teams must complete the round before deciding
	if kick_index_home == kick_index_away:
		if home_score > away_score:
			return 0
		if away_score > home_score:
			return 1
	return -1


## Advances timers for BALL_IN_FLIGHT timeout and RESOLVE_KICK transition.
## Returns &"none", &"next_kick", &"timeout_miss", or &"finished".
func tick(delta: float) -> StringName:
	if phase == Phase.WAIT_SHOT:
		timer += delta
		return &"none"

	if phase == Phase.BALL_IN_FLIGHT:
		timer += delta
		if timer >= MAX_FLIGHT_SEC:
			resolve_current_kick(false, "WIDE / SAVED!")
			return &"timeout_miss"
		return &"none"

	if phase == Phase.RESOLVE_KICK:
		timer -= delta
		if timer <= 0.0:
			var w := check_winner()
			if w >= 0:
				winner_team = w
				phase = Phase.FINISHED
				return &"finished"
			current_team = 1 - current_team
			phase = Phase.SETUP_KICK
			timer = 0.0
			pending_score_recorded = false
			return &"next_kick"
	return &"none"


func get_tracker_state() -> Dictionary:
	return {
		"active": is_active(),
		"finished": is_finished(),
		"home_score": home_score,
		"away_score": away_score,
		"home_results": home_results.duplicate(),
		"away_results": away_results.duplicate(),
		"current_team": current_team,
		"is_sudden_death": is_sudden_death,
		"winner_team": winner_team,
		"last_outcome": last_outcome_text,
		"phase": phase,
	}
