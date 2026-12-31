class_name MatchStats
extends RefCounted

## Match statistics, goalscorers timeline, player ratings & Man of the Match tracker.
## Team indices: 0 = HOME, 1 = AWAY.

var possession_sec: PackedFloat32Array = PackedFloat32Array([0.0, 0.0])
var shots: PackedInt32Array = PackedInt32Array([0, 0])
var shots_on_target: PackedInt32Array = PackedInt32Array([0, 0])
var passes_attempted: PackedInt32Array = PackedInt32Array([0, 0])
var passes_completed: PackedInt32Array = PackedInt32Array([0, 0])
var saves: PackedInt32Array = PackedInt32Array([0, 0])
var tackles: PackedInt32Array = PackedInt32Array([0, 0])
var fouls: PackedInt32Array = PackedInt32Array([0, 0])
var yellow_cards: PackedInt32Array = PackedInt32Array([0, 0])
var red_cards: PackedInt32Array = PackedInt32Array([0, 0])
var corners: PackedInt32Array = PackedInt32Array([0, 0])
var offsides: PackedInt32Array = PackedInt32Array([0, 0])

## Array of dicts: { minute: int, team: int, scorer: String, number: int, is_penalty: bool, is_own_goal: bool }
var goal_events: Array[Dictionary] = []

## Player ratings keyed by display key e.g. "H:10" -> { name, number, team, rating, goals, assists, saves, tackles, passes }
var player_ratings: Dictionary = {}


func reset() -> void:
	possession_sec = PackedFloat32Array([0.0, 0.0])
	shots = PackedInt32Array([0, 0])
	shots_on_target = PackedInt32Array([0, 0])
	passes_attempted = PackedInt32Array([0, 0])
	passes_completed = PackedInt32Array([0, 0])
	saves = PackedInt32Array([0, 0])
	tackles = PackedInt32Array([0, 0])
	fouls = PackedInt32Array([0, 0])
	yellow_cards = PackedInt32Array([0, 0])
	red_cards = PackedInt32Array([0, 0])
	corners = PackedInt32Array([0, 0])
	offsides = PackedInt32Array([0, 0])
	goal_events.clear()
	player_ratings.clear()


func _ensure_player(key: String, team: int, number: int, pname: String) -> Dictionary:
	if not player_ratings.has(key):
		player_ratings[key] = {
			"key": key,
			"team": team,
			"number": number,
			"name": pname if not pname.is_empty() else ("#" + str(number)),
			"rating": 6.0,
			"goals": 0,
			"saves": 0,
			"tackles": 0,
			"passes": 0,
			"cards": 0,
		}
	return player_ratings[key]


func add_rating(key: String, team: int, number: int, pname: String, delta_rating: float) -> void:
	if key.is_empty():
		return
	var rec := _ensure_player(key, team, number, pname)
	rec["rating"] = clampf(float(rec["rating"]) + delta_rating, 3.0, 10.0)


func tick_possession(team: int, delta: float) -> void:
	if team == 0 or team == 1:
		possession_sec[team] += maxf(0.0, delta)


func record_shot(team: int, on_target: bool = false, actor_key: String = "", number: int = 0, pname: String = "") -> void:
	if team != 0 and team != 1:
		return
	shots[team] += 1
	if on_target:
		shots_on_target[team] += 1
		add_rating(actor_key, team, number, pname, 0.25)
	else:
		add_rating(actor_key, team, number, pname, 0.05)


func record_pass_attempt(team: int, actor_key: String = "", number: int = 0, pname: String = "") -> void:
	if team != 0 and team != 1:
		return
	passes_attempted[team] += 1
	if not actor_key.is_empty():
		var rec := _ensure_player(actor_key, team, number, pname)
		rec["passes"] = int(rec["passes"]) + 1


func record_pass_complete(team: int, actor_key: String = "", number: int = 0, pname: String = "") -> void:
	if team != 0 and team != 1:
		return
	passes_completed[team] += 1
	add_rating(actor_key, team, number, pname, 0.08)


func record_save(team: int, actor_key: String = "", number: int = 1, pname: String = "GK") -> void:
	if team != 0 and team != 1:
		return
	saves[team] += 1
	if not actor_key.is_empty():
		var rec := _ensure_player(actor_key, team, number, pname)
		rec["saves"] = int(rec["saves"]) + 1
	add_rating(actor_key, team, number, pname, 0.55)


func record_tackle(team: int, actor_key: String = "", number: int = 0, pname: String = "") -> void:
	if team != 0 and team != 1:
		return
	tackles[team] += 1
	if not actor_key.is_empty():
		var rec := _ensure_player(actor_key, team, number, pname)
		rec["tackles"] = int(rec["tackles"]) + 1
	add_rating(actor_key, team, number, pname, 0.22)


func record_foul(team: int, actor_key: String = "", number: int = 0, pname: String = "") -> void:
	if team != 0 and team != 1:
		return
	fouls[team] += 1
	add_rating(actor_key, team, number, pname, -0.25)


func record_card(team: int, is_red: bool, actor_key: String = "", number: int = 0, pname: String = "") -> void:
	if team != 0 and team != 1:
		return
	if is_red:
		red_cards[team] += 1
		add_rating(actor_key, team, number, pname, -1.2)
	else:
		yellow_cards[team] += 1
		add_rating(actor_key, team, number, pname, -0.35)
	if not actor_key.is_empty():
		var rec := _ensure_player(actor_key, team, number, pname)
		rec["cards"] = int(rec["cards"]) + 1


func record_corner(team: int) -> void:
	if team == 0 or team == 1:
		corners[team] += 1


func record_offside(team: int) -> void:
	if team == 0 or team == 1:
		offsides[team] += 1


func record_goal(
	scoring_team: int,
	minute: int,
	scorer_name: String,
	scorer_number: int,
	actor_key: String = "",
	is_penalty: bool = false,
	is_own_goal: bool = false
) -> void:
	goal_events.append({
		"minute": maxi(1, minute),
		"team": scoring_team,
		"scorer": scorer_name if not scorer_name.is_empty() else ("#" + str(scorer_number)),
		"number": scorer_number,
		"is_penalty": is_penalty,
		"is_own_goal": is_own_goal,
	})
	if is_own_goal:
		var og_team := 1 - scoring_team
		add_rating(actor_key, og_team, scorer_number, scorer_name, -0.85)
	else:
		if not actor_key.is_empty():
			var rec := _ensure_player(actor_key, scoring_team, scorer_number, scorer_name)
			rec["goals"] = int(rec["goals"]) + 1
		add_rating(actor_key, scoring_team, scorer_number, scorer_name, 1.15)


func get_possession_pct(team: int) -> int:
	var total := possession_sec[0] + possession_sec[1]
	if total <= 0.001:
		return 50
	if team == 0:
		return int(round(possession_sec[0] / total * 100.0))
	return 100 - int(round(possession_sec[0] / total * 100.0))


func get_pass_accuracy_pct(team: int) -> int:
	if team != 0 and team != 1:
		return 0
	if passes_attempted[team] <= 0:
		return 0
	return clampi(int(round(float(passes_completed[team]) / float(passes_attempted[team]) * 100.0)), 0, 100)


func get_man_of_the_match() -> Dictionary:
	var best: Dictionary = {}
	var best_score := -1.0
	for k in player_ratings.keys():
		var rec: Dictionary = player_ratings[k]
		var r := float(rec.get("rating", 6.0))
		if r > best_score:
			best_score = r
			best = rec
	if best.is_empty():
		return { "name": "No Rating", "number": 10, "team": 0, "rating": 6.0, "goals": 0, "saves": 0 }
	return best


func to_summary_dict() -> Dictionary:
	return {
		"possession": [get_possession_pct(0), get_possession_pct(1)],
		"shots": [shots[0], shots[1]],
		"shots_on_target": [shots_on_target[0], shots_on_target[1]],
		"passes_attempted": [passes_attempted[0], passes_attempted[1]],
		"passes_completed": [passes_completed[0], passes_completed[1]],
		"pass_pct": [get_pass_accuracy_pct(0), get_pass_accuracy_pct(1)],
		"saves": [saves[0], saves[1]],
		"tackles": [tackles[0], tackles[1]],
		"fouls": [fouls[0], fouls[1]],
		"yellow_cards": [yellow_cards[0], yellow_cards[1]],
		"red_cards": [red_cards[0], red_cards[1]],
		"corners": [corners[0], corners[1]],
		"offsides": [offsides[0], offsides[1]],
		"goals": goal_events.duplicate(),
		"motm": get_man_of_the_match(),
	}
