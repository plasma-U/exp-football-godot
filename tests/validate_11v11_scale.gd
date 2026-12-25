extends SceneTree

const BALL_SCRIPT: Script = preload("res://src/ball/ball_controller.gd")
const OPP_SCRIPT: Script = preload("res://src/ai/opponent_controller.gd")
const GK_SCRIPT: Script = preload("res://src/ai/goalkeeper_controller.gd")

const PITCH_HALF_X: float = 52.5
const PITCH_HALF_Z: float = 34.0
const SIM_TICKS: int = 720 # 12.0 s at 60 Hz

var _failures: Array[String] = []
var _checks: int = 0


func _init() -> void:
	call_deferred("_run_all")


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)
		push_error("FAIL: " + msg)
	else:
		print("[PASS] " + msg)


func _has_nan(v: Vector3) -> bool:
	return is_nan(v.x) or is_nan(v.y) or is_nan(v.z) or is_inf(v.x) or is_inf(v.y) or is_inf(v.z)


func _flat_dist(a: Vector3, b: Vector3) -> float:
	var dx: float = a.x - b.x
	var dz: float = a.z - b.z
	return sqrt(dx * dx + dz * dz)


func _add_capsule_shape(body: CharacterBody3D, radius: float = 0.35, height: float = 1.8) -> void:
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = radius
	cap.height = height
	col.shape = cap
	col.position = Vector3(0.0, height * 0.5, 0.0)
	body.add_child(col)


func _run_all() -> void:
	var root_node := Node3D.new()
	root_node.name = "Scale11v11Root"
	root.add_child(root_node)

	var extents := Vector2(PITCH_HALF_X, PITCH_HALF_Z)

	# Full-size pitch floor.
	var floor_body := StaticBody3D.new()
	floor_body.name = "PitchFloor"
	floor_body.collision_layer = 1
	floor_body.collision_mask = 0
	var floor_col := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(120.0, 1.0, 80.0)
	floor_col.shape = floor_box
	floor_col.position = Vector3(0.0, -0.5, 0.0)
	floor_body.add_child(floor_col)
	root_node.add_child(floor_body)

	# Ball (added before all actors).
	var ball := RigidBody3D.new()
	ball.name = "Ball"
	ball.set_script(BALL_SCRIPT)
	var b_col := CollisionShape3D.new()
	var b_sphere := SphereShape3D.new()
	b_sphere.radius = 0.20
	b_col.shape = b_sphere
	ball.add_child(b_col)
	ball.collision_layer = 4
	ball.collision_mask = 1
	ball.set("handle_reset_input", false)
	ball.set("west_goal_enabled", true)
	ball.set("pitch_half_x", PITCH_HALF_X)
	ball.set("pitch_half_z", PITCH_HALF_Z)
	ball.set("goal_mouth_half_z", 3.66)
	ball.set("goal_back_x", PITCH_HALF_X + 2.0)
	ball.set("spawn_position", Vector3(0.0, 0.20, 0.0))
	root_node.add_child(ball)

	# Match context + 4-4-2 team coordinators.
	var ctx := MatchContext.new()
	ctx.name = "MatchContext"
	ctx.pitch_half_extents = extents
	ctx.goal_mouth_half_z = 3.66
	ctx.set_ball(ball)
	root_node.add_child(ctx)

	var home_coord := TeamCoordinator.new()
	home_coord.name = "HomeCoordinator"
	home_coord.team_side = MatchContext.TeamSide.HOME
	home_coord.formation = FormationData.FormationType.ELEVEN_442
	home_coord.auto_select_formation = false
	home_coord.set_match_context(ctx)
	root_node.add_child(home_coord)

	var away_coord := TeamCoordinator.new()
	away_coord.name = "AwayCoordinator"
	away_coord.team_side = MatchContext.TeamSide.AWAY
	away_coord.formation = FormationData.FormationType.ELEVEN_442
	away_coord.auto_select_formation = false
	away_coord.set_match_context(ctx)
	root_node.add_child(away_coord)

	# Goalkeepers (Home = -1 defends -52.5, Away = +1 defends +52.5).
	var home_gk := GoalkeeperController.new()
	home_gk.name = "HomeGK"
	home_gk.goal_side = -1
	home_gk.team_side = -1
	home_gk.is_home_keeper = true
	home_gk.goal_line_x = PITCH_HALF_X
	home_gk.spawn_position = Vector3(-PITCH_HALF_X + 1.5, 0.0, 0.0)
	home_gk.spawn_yaw_rad = 0.0
	home_gk.collision_layer = 2
	home_gk.collision_mask = 3
	_add_capsule_shape(home_gk)
	root_node.add_child(home_gk)
	home_gk.set_ball(ball)
	home_gk.set_match_context(ctx)
	home_gk.reset_to_start()
	ctx.register_player(home_gk, MatchContext.TeamSide.HOME, true)

	var away_gk := GoalkeeperController.new()
	away_gk.name = "AwayGK"
	away_gk.goal_side = 1
	away_gk.team_side = 1
	away_gk.is_home_keeper = false
	away_gk.goal_line_x = PITCH_HALF_X
	away_gk.spawn_position = Vector3(PITCH_HALF_X - 1.5, 0.0, 0.0)
	away_gk.spawn_yaw_rad = PI
	away_gk.collision_layer = 2
	away_gk.collision_mask = 3
	_add_capsule_shape(away_gk)
	root_node.add_child(away_gk)
	away_gk.set_ball(ball)
	away_gk.set_match_context(ctx)
	away_gk.reset_to_start()
	ctx.register_player(away_gk, MatchContext.TeamSide.AWAY, true)

	# 10 Home + 10 Away outfield AI players in ELEVEN_442.
	var home_outfield: Array[OpponentController] = []
	var away_outfield: Array[OpponentController] = []
	var all_actors: Array[CharacterBody3D] = [home_gk, away_gk]

	for i: int in range(10):
		var h_anchor: Vector3 = FormationData.get_dynamic_anchor(
			MatchContext.TeamSide.HOME, i, FormationData.FormationType.ELEVEN_442, Vector3.ZERO, false, extents
		)
		var hp := OpponentController.new()
		hp.name = "Home_%d" % i
		hp.team_side = MatchContext.TeamSide.HOME
		hp.formation_slot_index = i
		hp.set_pitch_half_extents(extents)
		hp.spawn_position = h_anchor
		hp.spawn_yaw_rad = 0.0
		hp.collision_layer = 2
		hp.collision_mask = 3
		_add_capsule_shape(hp)
		root_node.add_child(hp)
		hp.set_ball(ball)
		hp.set_match_context(ctx)
		hp.set_team_coordinator(home_coord)
		hp.reset_to_start()
		ctx.register_player(hp, MatchContext.TeamSide.HOME, false)
		home_outfield.append(hp)
		all_actors.append(hp)

		var a_anchor: Vector3 = FormationData.get_dynamic_anchor(
			MatchContext.TeamSide.AWAY, i, FormationData.FormationType.ELEVEN_442, Vector3.ZERO, false, extents
		)
		var ap := OpponentController.new()
		ap.name = "Away_%d" % i
		ap.team_side = MatchContext.TeamSide.AWAY
		ap.formation_slot_index = i
		ap.set_pitch_half_extents(extents)
		ap.spawn_position = a_anchor
		ap.spawn_yaw_rad = PI
		ap.collision_layer = 2
		ap.collision_mask = 3
		_add_capsule_shape(ap)
		root_node.add_child(ap)
		ap.set_ball(ball)
		ap.set_match_context(ctx)
		ap.set_team_coordinator(away_coord)
		ap.reset_to_start()
		ctx.register_player(ap, MatchContext.TeamSide.AWAY, false)
		away_outfield.append(ap)
		all_actors.append(ap)

	# Serve kickoff ball cleanly.
	ball.call("request_serve", Vector3(0.0, 0.20, 0.0), Vector3.ZERO, Vector3.ZERO, false)

	# Event tracking.
	var metrics: Dictionary = {
		"passes": 0,
		"shots": 0,
		"lobs": 0,
		"dribbles": 0,
		"home_false_dives": 0,
		"away_false_dives": 0,
		"home_dives": 0,
		"away_dives": 0,
		"oob_or_nan": false,
		"oob_detail": "",
		"crowd_sum": 0.0,
		"mate_dist_sum": 0.0,
		"mate_samples": 0,
		"min_ball_x": 0.0,
		"max_ball_x": 0.0,
	}

	ball.connect(&"actor_kick_executed", func(_actor: Node3D, _pos: Vector3, _dir: Vector3, kick_type: StringName, _spin: Vector3) -> void:
		if kick_type == &"pass":
			metrics["passes"] = int(metrics["passes"]) + 1
		elif kick_type == &"shot":
			metrics["shots"] = int(metrics["shots"]) + 1
		elif kick_type == &"lob":
			metrics["lobs"] = int(metrics["lobs"]) + 1
	)
	ball.connect(&"actor_dribble_touched", func(_actor: Node3D, _pos: Vector3, _dir: Vector3, _iv: float) -> void:
		metrics["dribbles"] = int(metrics["dribbles"]) + 1
	)
	home_gk.connect(&"gk_dive_started", func(_side: StringName, _high: bool, _target: Vector3) -> void:
		metrics["home_dives"] = int(metrics["home_dives"]) + 1
		var dist_to_home_goal: float = absf(ball.global_position.x - (-PITCH_HALF_X))
		if dist_to_home_goal > 22.0:
			metrics["home_false_dives"] = int(metrics["home_false_dives"]) + 1
	)
	away_gk.connect(&"gk_dive_started", func(_side: StringName, _high: bool, _target: Vector3) -> void:
		metrics["away_dives"] = int(metrics["away_dives"]) + 1
		var dist_to_away_goal: float = absf(ball.global_position.x - PITCH_HALF_X)
		if dist_to_away_goal > 22.0:
			metrics["away_false_dives"] = int(metrics["away_false_dives"]) + 1
	)

	await physics_frame
	await physics_frame

	var start_usec: int = Time.get_ticks_usec()
	for _tick: int in range(SIM_TICKS):
		await physics_frame

		var b_pos: Vector3 = ball.global_position
		if _has_nan(b_pos) or _has_nan(ball.linear_velocity):
			metrics["oob_or_nan"] = true
			metrics["oob_detail"] = "Ball NaN/Inf"
		metrics["min_ball_x"] = minf(float(metrics["min_ball_x"]), b_pos.x)
		metrics["max_ball_x"] = maxf(float(metrics["max_ball_x"]), b_pos.x)

		var nearby_count: int = 0
		for actor: CharacterBody3D in all_actors:
			if _has_nan(actor.global_position) or _has_nan(actor.velocity):
				metrics["oob_or_nan"] = true
				metrics["oob_detail"] = "%s NaN/Inf" % actor.name
			elif absf(actor.global_position.x) > PITCH_HALF_X + 0.05 or absf(actor.global_position.z) > PITCH_HALF_Z + 0.05:
				metrics["oob_or_nan"] = true
				metrics["oob_detail"] = "%s OOB at %s" % [actor.name, str(actor.global_position)]

		for i: int in range(10):
			var hp: OpponentController = home_outfield[i]
			var ap: OpponentController = away_outfield[i]
			if _flat_dist(hp.global_position, b_pos) <= 3.0:
				nearby_count += 1
			if _flat_dist(ap.global_position, b_pos) <= 3.0:
				nearby_count += 1

			# Nearest teammate separation sampled every 6 ticks.
			if _tick % 6 == 0:
				var min_h: float = INF
				var min_a: float = INF
				for j: int in range(10):
					if j == i:
						continue
					min_h = minf(min_h, _flat_dist(hp.global_position, home_outfield[j].global_position))
					min_a = minf(min_a, _flat_dist(ap.global_position, away_outfield[j].global_position))
				metrics["mate_dist_sum"] = float(metrics["mate_dist_sum"]) + min_h + min_a
				metrics["mate_samples"] = int(metrics["mate_samples"]) + 2

		metrics["crowd_sum"] = float(metrics["crowd_sum"]) + float(nearby_count)

	var elapsed_ms: float = float(Time.get_ticks_usec() - start_usec) / 1000.0
	var avg_tick_ms: float = elapsed_ms / float(SIM_TICKS)
	var avg_crowd: float = float(metrics["crowd_sum"]) / float(SIM_TICKS)
	var avg_mate_dist: float = float(metrics["mate_dist_sum"]) / maxf(1.0, float(metrics["mate_samples"]))
	var total_passes_shots: int = int(metrics["passes"]) + int(metrics["shots"]) + int(metrics["lobs"])
	var false_dives: int = int(metrics["home_false_dives"]) + int(metrics["away_false_dives"])

	print("11v11 Telemetry (720 ticks / 12.0s):")
	print("  avg_tick_ms=%.3f | avg_near_ball(<=3m)=%.2f | avg_nearest_teammate=%.2fm" % [avg_tick_ms, avg_crowd, avg_mate_dist])
	print("  dribbles=%d | passes=%d | shots=%d | lobs=%d | ball_x=[%.2f, %.2f]" % [int(metrics["dribbles"]), int(metrics["passes"]), int(metrics["shots"]), int(metrics["lobs"]), float(metrics["min_ball_x"]), float(metrics["max_ball_x"])])
	print("  gk_dives=(H:%d, A:%d) | false_dives(>22m)=(H:%d, A:%d)" % [int(metrics["home_dives"]), int(metrics["away_dives"]), int(metrics["home_false_dives"]), int(metrics["away_false_dives"])])

	_check(all_actors.size() == 22, "Spawned all 22 active actors (10+GK vs 10+GK)")
	_check(home_coord.get_effective_formation() == FormationData.FormationType.ELEVEN_442 and away_coord.get_effective_formation() == FormationData.FormationType.ELEVEN_442, "Both teams run ELEVEN_442 formation")
	_check(not bool(metrics["oob_or_nan"]), "All 22 actors & ball stay in pitch bounds with zero NaN (%s)" % str(metrics["oob_detail"]))
	_check(avg_crowd <= 3.5, "Zero ball-crowding: avg outfielders within 3.0m <= 3.5 (got %.2f)" % avg_crowd)
	_check(avg_mate_dist >= 4.5, "4-4-2 shape holds: avg nearest-teammate dist >= 4.5m (got %.2fm)" % avg_mate_dist)
	_check(total_passes_shots >= 2, "Active team football: >= 2 passes/shots/lobs in 12.0s (got %d)" % total_passes_shots)
	_check(false_dives == 0, "Smart GKs: 0 false dives while ball > 22.0m from goal (got %d)" % false_dives)
	_check(avg_tick_ms < 16.6, "Performance budget: avg tick wall-time < 16.6ms (got %.3fms)" % avg_tick_ms)

	root_node.queue_free()
	print("validate_11v11_scale summary: %d checks, %d failures" % [_checks, _failures.size()])
	if _failures.is_empty():
		quit(0)
	else:
		quit(1)
