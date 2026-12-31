class_name RefereeRules
extends RefCounted

## Core Laws of the Game state helper:
## - Advantage rule (play on + pull back)
## - Yellow / 2nd Yellow -> Red / Direct Red card tracking & evaluation
## - Stoppage / Added Time accumulator & smart whistle delay
## - Own Goal detection
## - Goalkeeper intentional back-pass infringement tracking
## - Set-piece taker double-touch lockout

const ADVANTAGE_DURATION_SEC: float = 2.4
const SMART_WHISTLE_MAX_SEC: float = 4.5
const BACKPASS_WINDOW_SEC: float = 2.6

const STOPPAGE_GOAL_SEC: float = 30.0
const STOPPAGE_CARD_SEC: float = 20.0
const STOPPAGE_SUB_SEC: float = 20.0
const STOPPAGE_SET_PIECE_SEC: float = 8.0

## Advantage state
var advantage_active: bool = false
var advantage_timer: float = 0.0
var advantage_team: int = 0             # Team benefitting from play-on (0=HOME, 1=AWAY)
var advantage_foul_pos: Vector3 = Vector3.ZERO
var advantage_offender_id: int = -1
var advantage_offender_team: int = -1
var advantage_card_kind: StringName = &""  # &"", &"yellow", &"second_yellow", &"red"

## Card tracking keyed by stable actor key (e.g. "H:3", "A:7")
var yellow_cards: Dictionary = {}       # key -> int count
var sent_off: Dictionary = {}           # key -> bool

## Stoppage time state
var stoppage_seconds_accum: float = 0.0
var stoppage_minutes_display: int = 0
var smart_whistle_timer: float = 0.0
var smart_whistle_active: bool = false

## Back-pass tracking
var backpass_active: bool = false
var backpass_team: int = -1
var backpass_timer: float = 0.0
var backpass_passer_pos: Vector3 = Vector3.ZERO

## Set-piece double-touch lockout
var set_piece_taker_id: int = -1
var set_piece_awaiting_other_touch: bool = false


func reset_match() -> void:
	clear_advantage()
	yellow_cards.clear()
	sent_off.clear()
	reset_half_stoppage()
	clear_backpass()
	clear_set_piece_lockout()


func reset_half_stoppage() -> void:
	stoppage_seconds_accum = 0.0
	stoppage_minutes_display = 0
	smart_whistle_timer = 0.0
	smart_whistle_active = false


func add_stoppage(seconds: float) -> void:
	stoppage_seconds_accum = maxf(0.0, stoppage_seconds_accum + seconds)
	var mins := int(ceil(stoppage_seconds_accum / 60.0))
	if stoppage_seconds_accum < 15.0:
		stoppage_minutes_display = 0
	else:
		stoppage_minutes_display = clampi(mins, 1, 5)


func record_stoppage_goal() -> void:
	add_stoppage(STOPPAGE_GOAL_SEC)


func record_stoppage_card() -> void:
	add_stoppage(STOPPAGE_CARD_SEC)


func record_stoppage_sub() -> void:
	add_stoppage(STOPPAGE_SUB_SEC)


func record_stoppage_set_piece() -> void:
	add_stoppage(STOPPAGE_SET_PIECE_SEC)


## Returns true if the half whistle should blow now (after stoppage / smart delay).
## Skips stoppage and smart delay completely for fast test halves (< 5.0 real sec).
func should_blow_whistle(
	match_clock_sec: float,
	half_target_sec: float,
	half_duration_real_sec: float,
	ball_pos: Vector3,
	pitch_half_x: float,
	delta: float,
	is_in_play: bool
) -> bool:
	if match_clock_sec < half_target_sec:
		smart_whistle_active = false
		smart_whistle_timer = 0.0
		return false

	if half_duration_real_sec < 5.0:
		return true

	# Added time target in match seconds (each display minute = 60 match seconds)
	var added_target_sec := float(stoppage_minutes_display) * 60.0
	var total_target_sec := half_target_sec + added_target_sec
	if match_clock_sec < total_target_sec:
		return false

	# Smart whistle delay: keep playing briefly when ball is in the attacking final third/box
	var in_attacking_zone := is_in_play and absf(ball_pos.x) > (pitch_half_x - 19.0)
	if in_attacking_zone and smart_whistle_timer < SMART_WHISTLE_MAX_SEC:
		smart_whistle_active = true
		smart_whistle_timer += delta
		return false

	smart_whistle_active = false
	return true


## Evaluate card severity for a foul.
## Returns &"", &"yellow", or &"red" (direct red). Second-yellow upgrade happens in issue_card().
func evaluate_foul_card(
	is_slide: bool,
	is_dogso: bool,
	is_behind_or_reckless: bool,
	offender_fouls: int
) -> StringName:
	if is_dogso and (is_slide or is_behind_or_reckless):
		return &"red"
	if is_slide and is_behind_or_reckless:
		return &"yellow"
	if is_dogso:
		return &"yellow"
	if offender_fouls >= 3:
		return &"yellow"
	return &""


## Records a card for actor_key.
## Returns actual outcome: &"none", &"yellow", &"second_yellow", or &"red".
func issue_card(actor_key: String, requested: StringName) -> StringName:
	if actor_key.is_empty() or requested == &"" or requested == &"none":
		return &"none"
	if bool(sent_off.get(actor_key, false)):
		return &"none"

	if requested == &"red":
		sent_off[actor_key] = true
		record_stoppage_card()
		return &"red"

	if requested == &"yellow":
		var prev := int(yellow_cards.get(actor_key, 0))
		prev += 1
		yellow_cards[actor_key] = prev
		record_stoppage_card()
		if prev >= 2:
			sent_off[actor_key] = true
			return &"second_yellow"
		return &"yellow"

	return &"none"


func get_yellow_count(actor_key: String) -> int:
	return int(yellow_cards.get(actor_key, 0))


func is_sent_off(actor_key: String) -> bool:
	return bool(sent_off.get(actor_key, false))


func count_red_cards_for_team(team_prefix: String) -> int:
	var n := 0
	for k in sent_off.keys():
		if String(k).begins_with(team_prefix) and bool(sent_off[k]):
			n += 1
	return n


func count_yellow_cards_for_team(team_prefix: String) -> int:
	var n := 0
	for k in yellow_cards.keys():
		if String(k).begins_with(team_prefix):
			n += int(yellow_cards[k])
	return n


## Advantage rule: never grant advantage on penalty or direct red.
func try_start_advantage(
	benefitting_team: int,
	foul_pos: Vector3,
	is_penalty: bool,
	pending_card: StringName,
	offender_id: int,
	offender_team: int,
	has_promising_control: bool
) -> bool:
	if is_penalty or pending_card == &"red":
		return false
	if not has_promising_control:
		return false
	advantage_active = true
	advantage_timer = ADVANTAGE_DURATION_SEC
	advantage_team = benefitting_team
	advantage_foul_pos = foul_pos
	advantage_offender_id = offender_id
	advantage_offender_team = offender_team
	advantage_card_kind = pending_card
	return true


## Tick active advantage window.
## Returns:
##   &"none"          - inactive or still active
##   &"expired_play"  - advantage played out cleanly (apply any deferred caution silently)
##   &"pull_back"     - benefitting team lost possession quickly -> bring back for free kick
func tick_advantage(delta: float, benefitting_team_has_ball: bool, ball_in_danger_zone: bool) -> StringName:
	if not advantage_active:
		return &"none"
	advantage_timer -= delta
	if not benefitting_team_has_ball and advantage_timer > 0.35:
		var res := &"pull_back"
		return res
	if advantage_timer <= 0.0 or (ball_in_danger_zone and advantage_timer < ADVANTAGE_DURATION_SEC * 0.6):
		return &"expired_play"
	return &"none"


func clear_advantage() -> void:
	advantage_active = false
	advantage_timer = 0.0
	advantage_team = 0
	advantage_foul_pos = Vector3.ZERO
	advantage_offender_id = -1
	advantage_offender_team = -1
	advantage_card_kind = &""


## Own goal check: ball entered goal credited to `scoring_team`,
## while `last_touch_team` equals the defending team (opposite of scoring_team).
static func is_own_goal(scoring_team: int, last_touch_team: int) -> bool:
	if last_touch_team < 0:
		return false
	return last_touch_team != scoring_team


## Back-pass tracking: called when an outfield player executes an intentional kick toward own GK.
func notify_backpass(team_side: int, passer_pos: Vector3, kick_kind: StringName) -> void:
	if kick_kind == &"pass" or kick_kind == &"through":
		backpass_active = true
		backpass_team = team_side
		backpass_timer = BACKPASS_WINDOW_SEC
		backpass_passer_pos = passer_pos


func tick_backpass(delta: float) -> void:
	if not backpass_active:
		return
	backpass_timer -= delta
	if backpass_timer <= 0.0:
		clear_backpass()


func clear_backpass() -> void:
	backpass_active = false
	backpass_team = -1
	backpass_timer = 0.0
	backpass_passer_pos = Vector3.ZERO


func check_gk_backpass_violation(gk_team: int, gk_caught_with_hands: bool) -> bool:
	if not backpass_active or not gk_caught_with_hands:
		return false
	if backpass_team == gk_team and backpass_timer > 0.0:
		clear_backpass()
		return true
	return false


## Set-piece double-touch lockout
func start_set_piece_lockout(taker_id: int) -> void:
	set_piece_taker_id = taker_id
	set_piece_awaiting_other_touch = (taker_id >= 0)


func notify_ball_touch_for_lockout(toucher_id: int) -> bool:
	## Returns true if the taker committed an illegal double-touch!
	if not set_piece_awaiting_other_touch or set_piece_taker_id < 0:
		return false
	if toucher_id == set_piece_taker_id:
		clear_set_piece_lockout()
		return true
	clear_set_piece_lockout()
	return false


func clear_set_piece_lockout() -> void:
	set_piece_taker_id = -1
	set_piece_awaiting_other_touch = false
