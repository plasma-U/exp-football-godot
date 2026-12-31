extends SceneTree

const SCENE_PATH: String = "res://tests/test_11v11.tscn"

var _passed: int = 0
var _failed: int = 0


func _init() -> void:
	call_deferred("_run_all")


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("  PASS: %s" % msg)
	else:
		_failed += 1
		printerr("  FAIL: %s" % msg)


func _step_physics(frames: int) -> void:
	for _i: int in range(frames):
		await physics_frame


func _run_all() -> void:
	print("=== validate_aaa_gameplay ===")
	var packed := load(SCENE_PATH) as PackedScene
	_check(packed != null, "Loaded %s" % SCENE_PATH)
	if packed == null:
		_finish()
		return

	var scene_root := packed.instantiate() as Node3D
	root.add_child(scene_root)
	await _step_physics(5)

	var ctrl := scene_root.get_node_or_null("Match11v11Controller") as Match11v11Controller
	var ctx: MatchContext = ctrl.get_match_context()
	var home_coord: TeamCoordinator = ctrl.get_home_coordinator()
	var player := scene_root.get_node_or_null("Player") as CharacterBody3D
	var ball := scene_root.get_node_or_null("Ball") as RigidBody3D
	var cam := scene_root.get_node_or_null("Camera3D") as Camera3D
	var aim_reticle := scene_root.get_node_or_null("AimReticle") as Node3D

	var overhead := scene_root.get_node_or_null("OverheadCursor") as MeshInstance3D
	var pass_ring := scene_root.get_node_or_null("PassTargetRing") as MeshInstance3D
	var next_ring := scene_root.get_node_or_null("NextSwitchRing") as MeshInstance3D
	_check(overhead != null and pass_ring != null and next_ring != null, "AAA indicators (OverheadCursor, PassTargetRing, NextSwitchRing) created")
	_check(bool(cam.get("look_ahead_enabled")), "11v11 Camera3D has look_ahead_enabled=true")

	# Enter PLAYING cleanly.
	ctrl.call("_begin_play_from_restart")
	await _step_physics(2)

	# 1. Persistent possession during pass-in-flight.
	var mate9: CharacterBody3D = ctrl.get_home_ai_pool()[9]
	mate9.global_position = Vector3(12.0, 0.0, 3.0)
	ball.call("request_serve", Vector3(0.0, 0.2, 0.0), Vector3(14.0, 0.0, 3.0), Vector3.ZERO, false)
	ctx.set_pass_in_flight(mate9, MatchContext.TeamSide.HOME)
	await _step_physics(3)
	_check(ctx.is_pass_in_flight() and ctx.possession == MatchContext.TeamPossession.HOME, "Persistent possession stays HOME during pass-in-flight")
	_check(ctx.carrier == mate9, "Pass receiver set as active carrier while pass travels")

	# Opponent touch cancels HOME pass-in-flight lock.
	var opp0: CharacterBody3D = ctrl.get_away_outfield()[0]
	opp0.global_position = Vector3(ball.global_position.x, 0.0, ball.global_position.z)
	ball.call("request_kick", Vector3.LEFT, 4.0, 0.0, false, 0.1, Vector3.ZERO, &"pass", opp0)
	await _step_physics(4)
	_check(ctx.pass_team != MatchContext.TeamSide.HOME, "Opponent touch cancels active HOME pass-in-flight lock (pass_team=%d)" % ctx.pass_team)

	# 2. Smart pass lock-on + distance-calibrated kinematic speed + instant receiver switch.
	ctrl.reset_match()
	await _step_physics(4)
	ctrl.call("_begin_play_from_restart")
	var target_mate: CharacterBody3D = ctrl.get_home_ai_pool()[9]
	target_mate.global_position = Vector3(8.0, 0.0, 0.0)
	target_mate.velocity = Vector3.ZERO
	player.global_position = Vector3(0.0, 0.0, 0.0)
	ball.call("request_serve", Vector3(0.65, 0.2, 0.0), Vector3.ZERO, Vector3.ZERO, false)
	aim_reticle.call("set_aim_override", Vector3(10.0, 0.0, 0.5))
	await _step_physics(4)
	var locked: Node3D = player.call("get_locked_pass_target") as Node3D
	_check(locked != null, "Smart pass lock-on acquires open teammate inside cone")

	var slot_before: int = ctrl.get_human_slot_index()
	Input.action_press("kick_pass")
	await _step_physics(4)
	Input.action_release("kick_pass")
	await _step_physics(10)
	var short_spd: float = ball.linear_velocity.length()
	var slot_after: int = ctrl.get_human_slot_index()
	_check(short_spd > 4.0 and short_spd < 16.0, "Short pass uses calibrated kinematic speed (spd=%.2f)" % short_spd)
	_check(slot_after != slot_before, "Human control switches immediately to pass receiver (%d -> %d)" % [slot_before, slot_after])
	aim_reticle.call("clear_aim_override")

	# 3. Body shielding offset & skill-move wrong-foot delay.
	ctrl.reset_match()
	await _step_physics(4)
	ctrl.call("_begin_play_from_restart")
	var defender: CharacterBody3D = ctrl.get_away_outfield()[8]
	player.global_position = Vector3(0.0, 0.0, 0.0)
	defender.global_position = Vector3(1.8, 0.0, 0.0)
	ball.call("request_serve", Vector3(0.6, 0.2, 0.0), Vector3.ZERO, Vector3.ZERO, false)
	await _step_physics(3)
	Input.action_press("close_control")
	await _step_physics(2)
	var shield_dir: Vector3 = player.call("get_shield_offset_dir") as Vector3
	Input.action_release("close_control")
	_check(shield_dir.x < -0.5, "Body shielding shifts pocket away from nearby defender (shield=%s)" % str(shield_dir))

	player.rotation.y = 0.0
	ball.call("request_serve", Vector3(0.65, 0.2, 0.0), Vector3.ZERO, Vector3.ZERO, false)
	await _step_physics(2)
	player.call("try_skill_move", &"StepOver")
	var wf_timer: float = float(defender.get("_wrong_foot_timer"))
	_check(wf_timer > 0.1, "Skill move applies wrong-foot delay to nearby defender (wf=%.2f)" % wf_timer)

	# 4. Pre-touch kick buffer >= 0.60s.
	_check(float(player.get("kick_buffer_duration")) >= 0.60, "Pre-touch kick buffer expanded (>= 0.60s)")

	# 5. Standard sweet-spot shot & Finesse curl shot.
	player.global_position = Vector3(36.0, 0.0, 4.0)
	ball.call("request_serve", Vector3(36.65, 0.2, 4.0), Vector3.ZERO, Vector3.ZERO, false)
	aim_reticle.call("set_aim_override", Vector3(52.5, 0.0, -2.5))
	await _step_physics(2)
	Input.action_press("close_control")
	Input.action_press("kick_shot")
	await _step_physics(16)
	Input.action_release("kick_shot")
	Input.action_release("close_control")
	await _step_physics(2)
	var finesse_ang_y: float = absf(ball.angular_velocity.y)
	_check(finesse_ang_y > 10.0, "Finesse shot (Ctrl+LMB) applies automatic Magnus curl (|ang_y|=%.2f)" % finesse_ang_y)

	# Standard 55% shot stays cleanly under crossbar (vy < 4.8).
	ball.call("request_serve", Vector3(36.65, 0.2, 0.0), Vector3.ZERO, Vector3.ZERO, false)
	player.global_position = Vector3(36.0, 0.0, 0.0)
	aim_reticle.call("set_aim_override", Vector3(52.5, 0.0, 0.0))
	await _step_physics(2)
	Input.action_press("kick_shot")
	await _step_physics(24) # ~0.40s / 0.72s = ~55% charge
	Input.action_release("kick_shot")
	await _step_physics(2)
	_check(ball.linear_velocity.y < 4.8, "Standard ~55%% shot stays in sweet-spot elevation (vy=%.2f)" % ball.linear_velocity.y)
	aim_reticle.call("clear_aim_override")

	# 6. Second-man press & trigger run hooks.
	var mate5: OpponentController = ctrl.get_home_ai_pool()[5]
	home_coord.forced_presser = mate5
	ctx.possession = MatchContext.TeamPossession.AWAY
	home_coord.update_assignments()
	_check(home_coord.get_role(mate5) == TeamCoordinator.TacticalRole.PRESSER, "forced_presser assigns extra AI PRESSER")
	home_coord.forced_presser = null

	ctx.possession = MatchContext.TeamPossession.HOME
	ctx.clear_pass_in_flight()
	home_coord.trigger_run(mate5, 2.8)
	home_coord.update_assignments()
	_check(home_coord.get_role(mate5) == TeamCoordinator.TacticalRole.RUN_IN_BEHIND, "trigger_run() assigns RUN_IN_BEHIND to teammate")

	# 7. Look-ahead broadcast camera shifts ahead of ball velocity.
	ctrl.set_camera_mode(0)
	ball.call("request_serve", Vector3(0.0, 0.2, 0.0), Vector3(18.0, 0.0, 0.0), Vector3.ZERO, false)
	await _step_physics(20)
	var lead: Vector3 = cam.call("get_smoothed_lead") as Vector3
	_check(lead.x > 1.0, "Look-ahead camera leads ahead of fast moving ball (lead_x=%.2f)" % lead.x)

	# 8. Teammate no-steal guard prevents Home AI stealing from active human carrier.
	ctrl.reset_match()
	await _step_physics(4)
	ctrl.call("_begin_play_from_restart")
	var mate8: CharacterBody3D = ctrl.get_home_ai_pool()[9]
	player.global_position = Vector3(0.0, 0.0, 0.0)
	mate8.global_position = Vector3(0.85, 0.0, 0.0)
	ball.call("request_serve", Vector3(0.55, 0.2, 0.0), Vector3.ZERO, Vector3.ZERO, false)
	ball.call("request_kick", Vector3.RIGHT, 2.0, 0.0, false, 0.02, Vector3.ZERO, &"dribble", player)
	await _step_physics(6)
	var lt: Node3D = ball.call("get_last_touch_actor") as Node3D
	_check(lt != mate8, "Teammate no-steal guard protects active human ball carrier")

	# 9. AI pass reach >= 1.0 (no dribble-vs-pass deadlock).
	var ai_opp: OpponentController = ctrl.get_away_outfield()[4]
	_check(ai_opp.ai_pass_kick_reach >= 1.0 and ai_opp.has_method("is_preparing_kick"), "AI pass reach >= 1.0 and is_preparing_kick() present (reach=%.2f)" % ai_opp.ai_pass_kick_reach)

	# 10. Pass-receiver magnet pulls Player toward incoming pass even while holding away direction (D).
	ctrl.reset_match()
	await _step_physics(4)
	ctrl.call("_begin_play_from_restart")
	player.global_position = Vector3(5.0, 0.0, 0.0)
	player.velocity = Vector3.ZERO
	ball.call("request_serve", Vector3(0.0, 0.2, 0.0), Vector3(8.0, 0.0, 0.0), Vector3.ZERO, false)
	ctx.set_pass_in_flight(player, MatchContext.TeamSide.HOME)
	Input.action_press("move_right") # hold away from incoming pass on left
	await _step_physics(10)
	Input.action_release("move_right")
	_check(player.global_position.x < 4.85, "Pass-receiver magnet pulls Player toward incoming pass despite holding D (x=%.2f)" % player.global_position.x)
	ctx.clear_pass_in_flight()

	# 11. AimLine & PassTargetRing stay hidden while defending (possession == AWAY).
	var aim_line := scene_root.get_node_or_null("AimLine") as MeshInstance3D
	ball.call("request_serve", Vector3(player.global_position.x + 1.0, 0.2, player.global_position.z), Vector3.ZERO, Vector3.ZERO, false)
	var away_car: CharacterBody3D = ctrl.get_away_outfield()[0]
	away_car.global_position = Vector3(player.global_position.x + 1.1, 0.0, player.global_position.z)
	ball.call("request_kick", Vector3.RIGHT, 0.5, 0.0, false, 0.05, Vector3.ZERO, &"dribble", away_car)
	ctx.possession = MatchContext.TeamPossession.AWAY
	ctx.carrier = away_car
	await _step_physics(2)
	aim_reticle.call("_update_aim_line")
	ctrl.call("_update_tactical_indicators")
	_check(aim_line != null and not aim_line.visible, "AimLine stays hidden while defending (Poss: AWAY)")
	_check(pass_ring != null and not pass_ring.visible, "PassTargetRing stays hidden while defending (Poss: AWAY)")

	# 12. Super-Cancel (Shift+Ctrl) overrides pass-receiver magnet.
	ctrl.reset_match()
	await _step_physics(4)
	ctrl.call("_begin_play_from_restart")
	player.global_position = Vector3(5.0, 0.0, 0.0)
	player.velocity = Vector3.ZERO
	ball.call("request_serve", Vector3(0.0, 0.2, 0.0), Vector3(8.0, 0.0, 0.0), Vector3.ZERO, false)
	ctx.set_pass_in_flight(player, MatchContext.TeamSide.HOME)
	Input.action_press("sprint")
	Input.action_press("close_control")
	Input.action_press("move_right")
	await _step_physics(10)
	var sc_active: bool = bool(player.call("is_super_cancel_active"))
	Input.action_release("move_right")
	Input.action_release("close_control")
	Input.action_release("sprint")
	_check(sc_active and player.global_position.x > 5.15, "Super-Cancel (Shift+Ctrl) overrides pass-receiver magnet (x=%.2f)" % player.global_position.x)
	ctx.clear_pass_in_flight()

	# 13. Continuous foot-pocket dribble keeps ball coupled around a 90-degree turn.
	ctrl.reset_match()
	await _step_physics(4)
	ctrl.call("_begin_play_from_restart")
	player.global_position = Vector3(0.0, 0.0, 0.0)
	player.velocity = Vector3.ZERO
	ball.call("request_serve", Vector3(0.55, 0.2, 0.0), Vector3.ZERO, Vector3.ZERO, false)
	Input.action_press("move_right")
	await _step_physics(22)
	Input.action_release("move_right")
	Input.action_press("move_down")
	await _step_physics(28)
	Input.action_release("move_down")
	var fp_gap: float = Vector2(ball.global_position.x - player.global_position.x, ball.global_position.z - player.global_position.z).length()
	_check(bool(ball.get("foot_pocket_dribble_enabled")) and fp_gap < 1.35, "Foot-pocket dribble keeps ball coupled on 90-deg turn (gap=%.2fm)" % fp_gap)

	# 14. Procedural player visual identities & jersey back numbers.
	var pvis := player.get_node_or_null("PlayerVisual")
	var ident: Dictionary = pvis.call("get_player_identity") as Dictionary if (pvis != null and pvis.has_method("get_player_identity")) else {}
	var num_lbl := pvis.find_child("JerseyNumber", true, false) as Label3D if pvis != null else null
	_check(int(ident.get("number", 0)) > 0 and not str(ident.get("name", "")).is_empty() and num_lbl != null, "Player identity & 3D JerseyNumber Label3D applied (#%d %s)" % [int(ident.get("number", 0)), str(ident.get("name", ""))])

	# 15. Broadcast HUD cleanliness & pitch atmosphere details.
	var status_lbl := scene_root.get_node_or_null("HUD/StatusLabel") as Label
	var hint_lbl := scene_root.get_node_or_null("HUD/ControlsHintLabel") as Label
	var charge_ring := scene_root.get_node_or_null("GroundChargeRing") as MeshInstance3D
	var pitch_details := scene_root.get_node_or_null("PitchDetails") as Node3D
	_check(status_lbl != null and not status_lbl.visible and hint_lbl != null and not hint_lbl.visible, "Debug StatusLabel & ControlsHintLabel hidden by default")
	_check(charge_ring != null and pitch_details != null and pitch_details.get_child_count() >= 8, "GroundChargeRing & PitchDetails (corner flags + boards) created")

	# 16. Free-kick defensive wall spawns near 7.8m & overhead throw-in launches high.
	ctrl.reset_match()
	await _step_physics(4)
	ctrl.call("_begin_play_from_restart")
	var fk_spot := Vector3(28.0, 0.0, 0.0)
	ctrl.call("_start_set_piece", Match11v11Controller.SetPieceType.FREE_KICK, MatchContext.TeamSide.HOME, fk_spot, "FREE KICK")
	await _step_physics(2)
	var wall_count: int = 0
	for opp: CharacterBody3D in ctrl.get_away_outfield():
		var d_fk: float = Vector2(opp.global_position.x - fk_spot.x, opp.global_position.z - fk_spot.z).length()
		if d_fk >= 7.0 and d_fk <= 9.0:
			wall_count += 1
	_check(wall_count >= 2, "Attacking free kick spawns defensive wall near 7.8m (count=%d)" % wall_count)

	ctrl.call("_begin_play_from_restart")
	ball.emit_signal(&"ball_out_of_bounds", &"touchline_north", Vector3(10.0, 0.2, -34.5), player)
	await _step_physics(2)
	ctrl.call("_execute_ai_set_piece")
	await _step_physics(3)
	_check(ball.global_position.y > 1.3, "Overhead throw-in launches ball from overhead height (y=%.2fm)" % ball.global_position.y)

	# 17. AAA Animation pipeline: BlendSpace2D, UpperBodyOneShot, new clips, PBR kit, face, crest, shadows, VFX, stadium.
	var pv_node := player.get_node_or_null("PlayerVisual") as PlayerVisual
	var at_node: AnimationTree = pv_node.get_animation_tree() if pv_node != null else null
	var bt_root := at_node.tree_root as AnimationNodeBlendTree if at_node != null else null
	var ap_node: AnimationPlayer = pv_node.get_animation_player() if pv_node != null else null
	_check(bt_root != null and bt_root.has_node(&"Locomotion2D") and bt_root.has_node(&"UpperBodyOneShot"), "PlayerVisual uses Locomotion2D BlendSpace2D and UpperBodyOneShot mask")
	_check(
		ap_node != null and ap_node.has_animation(&"actions/ThrowIn") and ap_node.has_animation(&"actions/CelebrateRun") and ap_node.has_animation(&"actions/SprintCutTurn"),
		"New Blender 5.3 clips loaded (ThrowIn, CelebrateRun, SprintCutTurn)"
	)
	var j_mesh: MeshInstance3D = pv_node.get_part_mesh("Mesh_Jersey") if pv_node != null else null
	var j_mat := j_mesh.material_override as StandardMaterial3D if j_mesh != null else null
	_check(j_mat != null and j_mat.normal_enabled and j_mat.rim_enabled, "KitMaterialBuilder applied PBR weave normal & rim sheen to Mesh_Jersey")
	var head_feat := pv_node.find_child("HeadFeaturesAttach", true, false) as BoneAttachment3D if pv_node != null else null
	var crest_node := pv_node.find_child("ClubCrest", true, false) as MeshInstance3D if pv_node != null else null
	_check(head_feat != null and head_feat.get_child_count() >= 6 and crest_node != null, "Stylized face features & ClubCrest attached cleanly to skeleton")
	var p_shadow := player.get_node_or_null("PlayerGroundShadow") as MeshInstance3D
	var vfx_node := scene_root.get_node_or_null("MatchVFX") as Node3D
	var stadium := scene_root.find_child("StadiumBackdrop", true, false) as Node3D
	var d_arc := scene_root.find_child("EastPenaltyArc", true, false) as MeshInstance3D
	var c_arc := scene_root.find_child("CornerArcNE", true, false) as MeshInstance3D
	_check(p_shadow != null and vfx_node != null and stadium != null and d_arc != null and c_arc != null, "GroundShadow, MatchVFX, StadiumBackdrop, PenaltyArc & CornerArc created")

	scene_root.queue_free()
	await process_frame
	_finish()


func _finish() -> void:
	print("=== validate_aaa_gameplay DONE: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
