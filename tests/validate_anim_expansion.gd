extends SceneTree

## Stage 3A headless validation suite for the 44-clip animation expansion.
## Verifies all 33 player + 11 GK .glb clips, INTERPOLATION_CUBIC after load,
## PoseSmoother step reduction/finiteness/reset, all 22 new states/actions routing
## and mirroring, Foot IK skip guards, and boot sole floor safety (>= -0.025 m).
## Run: godot --headless --script res://tests/validate_anim_expansion.gd

var _failures: int = 0
var _checks: int = 0

const EXPECTED_BONES: PackedStringArray = [
	"Root", "Hips", "Spine", "Chest", "Neck", "Head",
	"Shoulder.L", "UpperArm.L", "LowerArm.L", "Hand.L",
	"Shoulder.R", "UpperArm.R", "LowerArm.R", "Hand.R",
	"UpperLeg.L", "LowerLeg.L", "Foot.L", "Toe.L",
	"UpperLeg.R", "LowerLeg.R", "Foot.R", "Toe.R",
]

const PLAYER_GLB_FILES: Array[String] = [
	"idle.glb",
	"walk.glb",
	"close_control.glb",
	"strafe_left.glb",
	"strafe_right.glb",
	"backpedal.glb",
	"jockey_stance.glb",
	"jog.glb",
	"sprint.glb",
	"dribble_touch.glb",
	"receive_cushion.glb",
	"kick_charge.glb",
	"kick_pass.glb",
	"kick_shot.glb",
	"kick_lob.glb",
	"standing_tackle.glb",
	"turn_kick.glb",
	"side_volley.glb",
	"pivot_turn.glb",
	"hard_stop.glb",
	"step_over.glb",
	"body_feint.glb",
	"roulette_turn.glb",
	"heel_chop.glb",
	"ball_roll.glb",
	"header_stand.glb",
	"header_jump.glb",
	"chest_trap.glb",
	"curl_strike.glb",
	"backheel_pass.glb",
	"slide_tackle.glb",
	"shoulder_barge.glb",
	"stagger_recover.glb",
]

const GK_GLB_FILES: Array[String] = [
	"gk_ready_idle.glb",
	"gk_side_shuffle.glb",
	"gk_hold_idle.glb",
	"gk_dive_low.glb",
	"gk_dive_high.glb",
	"gk_catch_stand.glb",
	"gk_throw_pass.glb",
	"gk_drop_kick.glb",
	"gk_punch_clear.glb",
	"gk_recover_getup.glb",
	"gk_smother_low.glb",
]

const NEW_PLAYER_ACTIONS: Array[StringName] = [
	&"HardStop",
	&"StepOver",
	&"BodyFeint",
	&"RouletteTurn",
	&"HeelChop",
	&"BallRoll",
	&"HeaderStand",
	&"HeaderJump",
	&"ChestTrap",
	&"CurlStrike",
	&"BackheelPass",
	&"SlideTackle",
	&"ShoulderBarge",
	&"StaggerRecover",
]

const SOLE_FOOT_OFFSET_Y: float = 0.086
const SOLE_TOE_OFFSET_Y: float = 0.025
const SOLE_FLOOR_MIN_Y: float = -0.025


class DummyPlayerActor extends Node3D:
	signal standing_tackle_started(lunge_dir: Vector3)
	signal slide_tackle_started(lunge_dir: Vector3)
	signal skill_move_started(skill_name: StringName, side: StringName)
	signal tackle_staggered()
	signal shoulder_barge_started(side: StringName)


class DummyGKActor extends Node3D:
	signal gk_dive_started(side: StringName, is_high: bool, target_world_pos: Vector3)
	signal gk_catch_started()
	signal gk_distribute_started(dist_type: StringName)
	signal gk_recover_started()
	signal gk_smother_started()
	signal gk_punch_started(side: StringName, target_world_pos: Vector3)


func _assert(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("[FAIL] ", msg)


func _is_finite_v3(v: Vector3) -> bool:
	return is_finite(v.x) and is_finite(v.y) and is_finite(v.z)


func _is_finite_q(q: Quaternion) -> bool:
	return is_finite(q.x) and is_finite(q.y) and is_finite(q.z) and is_finite(q.w)


func _read_glb_json(res_path: String) -> Dictionary:
	var f := FileAccess.open(res_path, FileAccess.READ)
	if f == null:
		return {}
	var bytes := f.get_buffer(f.get_length())
	f.close()
	if bytes.size() < 20:
		return {}
	var json_len: int = bytes.decode_u32(12)
	if 20 + json_len > bytes.size():
		return {}
	var parsed: Variant = JSON.parse_string(bytes.slice(20, 20 + json_len).get_string_from_utf8())
	return parsed as Dictionary if parsed is Dictionary else {}


func _sample_min_sole_y(skel: Skeleton3D) -> float:
	var fl: int = skel.find_bone("Foot.L")
	var fr: int = skel.find_bone("Foot.R")
	var tl: int = skel.find_bone("Toe.L")
	var tr: int = skel.find_bone("Toe.R")
	var xf: Transform3D = skel.global_transform
	var fl_y: float = (xf * skel.get_bone_global_pose(fl).origin).y - SOLE_FOOT_OFFSET_Y
	var fr_y: float = (xf * skel.get_bone_global_pose(fr).origin).y - SOLE_FOOT_OFFSET_Y
	var tl_y: float = (xf * skel.get_bone_global_pose(tl).origin).y - SOLE_TOE_OFFSET_Y
	var tr_y: float = (xf * skel.get_bone_global_pose(tr).origin).y - SOLE_TOE_OFFSET_Y
	return minf(minf(fl_y, fr_y), minf(tl_y, tr_y))


func _verify_all_tracks_cubic(anim: Animation, label: String) -> void:
	var bad_tracks: int = 0
	for ti in anim.get_track_count():
		var ttype := anim.track_get_type(ti)
		if ttype == Animation.TYPE_ROTATION_3D or ttype == Animation.TYPE_POSITION_3D:
			if anim.track_get_interpolation_type(ti) != Animation.INTERPOLATION_CUBIC:
				bad_tracks += 1
	_assert(bad_tracks == 0, "%s uses INTERPOLATION_CUBIC on all rot/pos tracks (bad=%d)" % [label, bad_tracks])


func _initialize() -> void:
	call_deferred("_run_all")


func _run_all() -> void:
	print("=== Stage 3A Animation Expansion Validation Start ===")
	_test_all_44_glb_files()
	await _test_loaded_libraries_and_cubic()
	await _test_pose_smoother()
	await _test_new_player_locomotion_and_actions()
	await _test_new_gk_actions()
	print("=== Stage 3A Animation Expansion Validation Done: %d checks, %d failures ===" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _test_all_44_glb_files() -> void:
	_assert(PLAYER_GLB_FILES.size() == 33, "Player GLB manifest has 33 clips")
	_assert(GK_GLB_FILES.size() == 11, "GK GLB manifest has 11 clips")
	_assert(PLAYER_GLB_FILES.size() + GK_GLB_FILES.size() == 44, "Combined manifest has 44 clips")

	for fname in PLAYER_GLB_FILES:
		_verify_single_glb("res://assets/characters/player/animations/" + fname, fname)
	for fname in GK_GLB_FILES:
		_verify_single_glb("res://assets/characters/goalkeeper/animations/" + fname, fname)


func _verify_single_glb(res_path: String, label: String) -> void:
	_assert(ResourceLoader.exists(res_path), "%s exists in res://" % label)
	var g := _read_glb_json(res_path)
	_assert(not g.is_empty(), "%s GLB JSON readable" % label)
	if not g.is_empty():
		var meshes: Array = g.get("meshes", []) as Array
		var skins: Array = g.get("skins", []) as Array
		var anims: Array = g.get("animations", []) as Array
		var nodes: Array = g.get("nodes", []) as Array
		_assert(meshes.size() == 0, "%s has 0 meshes (got %d)" % [label, meshes.size()])
		_assert(skins.size() == 0, "%s has 0 skins (got %d)" % [label, skins.size()])
		_assert(anims.size() == 1, "%s has 1 animation (got %d)" % [label, anims.size()])
		var node_names: Dictionary = {}
		for n_var: Variant in nodes:
			var n: Dictionary = n_var as Dictionary
			node_names[String(n.get("name", ""))] = true
		var missing: int = 0
		for bname in EXPECTED_BONES:
			if not node_names.has(bname):
				missing += 1
		_assert(missing == 0, "%s contains all 22 bones (missing=%d)" % [label, missing])

	var packed := load(res_path) as PackedScene
	_assert(packed != null, "%s loads cleanly as PackedScene" % label)
	if packed != null:
		var inst := packed.instantiate()
		var mesh_nodes := inst.find_children("*", "MeshInstance3D", true, false)
		_assert(mesh_nodes.is_empty(), "%s instantiates with 0 MeshInstance3D nodes" % label)
		var ap := inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
		_assert(ap != null and not ap.get_animation_list().is_empty(), "%s has AnimationPlayer clip" % label)
		inst.free()


func _test_loaded_libraries_and_cubic() -> void:
	var pv_scene := load("res://src/visual/player_visual.tscn") as PackedScene
	var gk_scene := load("res://src/visual/goalkeeper_visual.tscn") as PackedScene
	var pv := pv_scene.instantiate() as PlayerVisual
	var gk := gk_scene.instantiate() as GoalkeeperVisual
	root.add_child(pv)
	root.add_child(gk)
	await process_frame

	var pv_ap := pv.get_animation_player()
	var loco_lib := pv_ap.get_animation_library(&"locomotion")
	var act_lib := pv_ap.get_animation_library(&"actions")
	_assert(loco_lib.get_animation_list().size() == 9, "Player locomotion library has 9 clips (got %d)" % loco_lib.get_animation_list().size())
	_assert(act_lib.get_animation_list().size() == 47, "Player actions library has 47 clips (KickCharge + 23*2 mirrored, got %d)" % act_lib.get_animation_list().size())

	for cname in loco_lib.get_animation_list():
		_verify_all_tracks_cubic(loco_lib.get_animation(cname), "player/locomotion/" + String(cname))
	for cname in act_lib.get_animation_list():
		_verify_all_tracks_cubic(act_lib.get_animation(cname), "player/actions/" + String(cname))
	for aname in NEW_PLAYER_ACTIONS:
		_assert(act_lib.has_animation(aname), "Player actions has %s" % String(aname))
		_assert(act_lib.has_animation(StringName(String(aname) + "_L")), "Player actions has mirrored %s_L" % String(aname))

	var gk_ap := gk.get_animation_player()
	var gk_loco := gk_ap.get_animation_library(&"gk_locomotion")
	var gk_act := gk_ap.get_animation_library(&"gk_actions")
	_assert(gk_loco.get_animation_list().size() == 5, "GK locomotion library has 5 clips (got %d)" % gk_loco.get_animation_list().size())
	_assert(gk_act.get_animation_list().size() == 13, "GK actions library has 13 clips (got %d)" % gk_act.get_animation_list().size())

	for cname in gk_loco.get_animation_list():
		_verify_all_tracks_cubic(gk_loco.get_animation(cname), "gk/gk_locomotion/" + String(cname))
	for cname in gk_act.get_animation_list():
		_verify_all_tracks_cubic(gk_act.get_animation(cname), "gk/gk_actions/" + String(cname))
	for required_gk in [&"GK_PunchClear", &"GK_PunchClear_L", &"GK_RecoverGetup", &"GK_SmotherLow"]:
		_assert(gk_act.has_animation(required_gk), "GK actions has %s" % String(required_gk))

	pv.queue_free()
	gk.queue_free()
	await process_frame


func _test_pose_smoother() -> void:
	var pv_scene := load("res://src/visual/player_visual.tscn") as PackedScene
	var pv := pv_scene.instantiate() as PlayerVisual
	root.add_child(pv)
	await process_frame

	var skel := pv.get_skeleton()
	var hips_idx: int = skel.find_bone("Hips")
	var leg_idx: int = skel.find_bone("UpperLeg.R")
	var smoother := PoseSmoother.new()

	# Prime baseline pose.
	skel.reset_bone_poses()
	var d0: float = smoother.smooth_skeleton(skel, 0.016, false, hips_idx)
	_assert(d0 == 0.0, "PoseSmoother init frame returns 0.0 deg")

	# Inject sudden 90 deg rotation step (relative to rest) + 0.5m hips jump at locomotion stiffness.
	var rest_leg_q: Quaternion = skel.get_bone_rest(leg_idx).basis.get_rotation_quaternion().normalized()
	var step_q: Quaternion = (rest_leg_q * Quaternion(Vector3.RIGHT, deg_to_rad(90.0))).normalized()
	skel.set_bone_pose_rotation(leg_idx, step_q)
	var base_hips: Vector3 = skel.get_bone_pose_position(hips_idx)
	skel.set_bone_pose_position(hips_idx, base_hips + Vector3(0.0, 0.5, 0.0))
	var d_loco: float = smoother.smooth_skeleton(skel, 0.016, false, hips_idx)
	_assert(is_finite(d_loco) and d_loco > 1.0 and d_loco < 45.0, "PoseSmoother locomotion reduces 90 deg step (got %.2f deg)" % d_loco)
	var all_finite: bool = true
	for b in skel.get_bone_count():
		if not _is_finite_q(skel.get_bone_pose_rotation(b)):
			all_finite = false
	_assert(all_finite and _is_finite_v3(skel.get_bone_pose_position(hips_idx)), "PoseSmoother outputs finite quats and hips pos")

	# Compare impact stiffness (42.0) vs locomotion stiffness (20.0) on identical step.
	var s_loco := PoseSmoother.new()
	var s_impact := PoseSmoother.new()
	skel.reset_bone_poses()
	s_loco.smooth_skeleton(skel, 0.016, false, hips_idx)
	s_impact.smooth_skeleton(skel, 0.016, true, hips_idx)
	skel.set_bone_pose_rotation(leg_idx, step_q)
	var step_loco: float = s_loco.smooth_skeleton(skel, 0.016, false, hips_idx)
	skel.set_bone_pose_rotation(leg_idx, step_q)
	var step_impact: float = s_impact.smooth_skeleton(skel, 0.016, true, hips_idx)
	_assert(step_impact > step_loco, "PoseSmoother impact stiffness responds faster than locomotion (%.2f > %.2f deg)" % [step_impact, step_loco])

	# Reset clears state cleanly.
	smoother.reset()
	_assert(smoother.get_last_max_delta_deg() == 0.0, "PoseSmoother reset zeroes last_max_delta_deg")
	skel.set_bone_pose_rotation(leg_idx, rest_leg_q)
	_assert(smoother.smooth_skeleton(skel, 0.016, false, hips_idx) == 0.0, "PoseSmoother re-initializes cleanly after reset")

	pv.queue_free()
	await process_frame


func _sample_action_sole_min(pv: PlayerVisual, steps: int = 20, dt: float = 0.025) -> float:
	var skel := pv.get_skeleton()
	var at := pv.get_animation_tree()
	var min_y: float = 999.0
	for _i in steps:
		pv.step_ik_envelope(dt)
		at.advance(dt)
		var sy: float = _sample_min_sole_y(skel)
		_assert(is_finite(sy), "Sole Y finite during %s" % String(pv.get_active_action_name()))
		min_y = minf(min_y, sy)
	return min_y


func _test_new_player_locomotion_and_actions() -> void:
	var dummy := DummyPlayerActor.new()
	root.add_child(dummy)
	var pv_scene := load("res://src/visual/player_visual.tscn") as PackedScene
	var pv := pv_scene.instantiate() as PlayerVisual
	dummy.add_child(pv)
	await process_frame

	var at := pv.get_animation_tree()
	var skel := pv.get_skeleton()

	# 1. Verify 5 new locomotion states + positive Backpedal rate + sole safety.
	var loco_cases: Array = [
		{"label": "Walk", "vel": Vector3(1.6, 0.0, 0.0), "band": &"jog", "expect": &"Walk", "pos_rate": true},
		{"label": "StrafeLeft", "vel": Vector3(0.0, 0.0, -3.2), "band": &"jog", "expect": &"StrafeLeft", "pos_rate": true},
		{"label": "StrafeRight", "vel": Vector3(0.0, 0.0, 3.2), "band": &"jog", "expect": &"StrafeRight", "pos_rate": true},
		{"label": "Backpedal", "vel": Vector3(-3.0, 0.0, 0.0), "band": &"jog", "expect": &"Backpedal", "pos_rate": true},
		{"label": "JockeyStance", "vel": Vector3(0.8, 0.0, 0.0), "band": &"close_control", "expect": &"JockeyStance", "pos_rate": true},
	]
	for lc_var: Variant in loco_cases:
		var lc: Dictionary = lc_var as Dictionary
		pv.reset_visual()
		pv.update_locomotion(lc["vel"] as Vector3, lc["band"] as StringName, Vector3.RIGHT, 0.05)
		var state_got: StringName = pv.get_current_locomotion_state()
		_assert(state_got == lc["expect"], "%s routes to %s (got %s)" % [lc["label"], lc["expect"], state_got])
		if bool(lc["pos_rate"]):
			_assert(pv.get_last_time_scale() > 0.0, "%s uses positive time_scale (got %.3f)" % [lc["label"], pv.get_last_time_scale()])
		var min_y: float = 999.0
		for _i in 18:
			pv.update_locomotion(lc["vel"] as Vector3, lc["band"] as StringName, Vector3.RIGHT, 0.03)
			at.advance(0.03)
			min_y = minf(min_y, _sample_min_sole_y(skel))
		_assert(min_y >= SOLE_FLOOR_MIN_Y, "%s sole min Y %.4fm >= %.3fm" % [lc["label"], min_y, SOLE_FLOOR_MIN_Y])

	# Verify close_control strafe preserves CloseControl when speed_band == close_control.
	pv.reset_visual()
	pv.update_locomotion(Vector3(0.0, 0.0, 2.5), &"close_control", Vector3.RIGHT, 0.05)
	_assert(pv.get_current_locomotion_state() == &"CloseControl", "close_control pure strafe preserves CloseControl")

	# 2. HardStop trigger (6.5 -> 1.0) + cooldown.
	pv.reset_visual()
	pv.update_locomotion(Vector3(6.5, 0.0, 0.0), &"sprint", Vector3.RIGHT, 0.02)
	pv.update_locomotion(Vector3(1.0, 0.0, 0.0), &"jog", Vector3.RIGHT, 0.02)
	at.advance(0.02)
	_assert(pv.get_active_action_name() == &"HardStop", "Sharp decel 6.5->1.0 triggers HardStop (got %s)" % pv.get_active_action_name())
	var hs_sole: float = _sample_action_sole_min(pv, 16, 0.025)
	_assert(hs_sole >= SOLE_FLOOR_MIN_Y, "HardStop sole min Y %.4fm >= %.3fm" % [hs_sole, SOLE_FLOOR_MIN_Y])

	# 3. 5 Skill moves via dummy signal (PRIORITY_RECEIVE).
	for sk_var: Variant in [
		{"sig": &"step_over", "expect": &"StepOver", "side": &"R"},
		{"sig": &"body_feint", "expect": &"BodyFeint", "side": &"L"},
		{"sig": &"roulette_turn", "expect": &"RouletteTurn", "side": &"R"},
		{"sig": &"heel_chop", "expect": &"HeelChop", "side": &"L"},
		{"sig": &"ball_roll", "expect": &"BallRoll", "side": &"R"},
	]:
		var sk: Dictionary = sk_var as Dictionary
		pv.reset_visual()
		pv.on_dribble_touched(Vector3(0.45, 0.2, 0.1), Vector3.RIGHT, 0.34)
		at.advance(0.01)
		dummy.emit_signal("skill_move_started", sk["sig"], sk["side"])
		at.advance(0.02)
		_assert(pv.get_active_action_name() == sk["expect"], "skill_move_started(%s) -> %s (got %s)" % [sk["sig"], sk["expect"], pv.get_active_action_name()])
		_assert(pv.get_active_action_priority() == PlayerVisual.PRIORITY_RECEIVE, "%s has PRIORITY_RECEIVE" % sk["expect"])
		_assert(pv.get_active_action_foot() == sk["side"], "%s preserves side %s" % [sk["expect"], sk["side"]])
		var sy: float = _sample_action_sole_min(pv, 18, 0.025)
		_assert(sy >= SOLE_FLOOR_MIN_Y, "%s sole min Y %.4fm >= %.3fm" % [sk["expect"], sy, SOLE_FLOOR_MIN_Y])

	# 4. HeaderStand (1.35 <= rel_y < 1.85, skip FootIK).
	pv.reset_visual()
	pv.on_kick_executed(Vector3(0.4, 1.60, 0.0), Vector3.RIGHT, &"shot", Vector3.ZERO)
	at.advance(0.02)
	_assert(pv.get_active_action_name() == &"HeaderStand", "Kick at y=1.60m routes to HeaderStand (got %s)" % pv.get_active_action_name())
	_assert(pv.get_foot_ik_weight() == 0.0 and pv.get_foot_ik_mode() == &"", "HeaderStand skips Foot IK")
	var hst_sole: float = _sample_action_sole_min(pv, 18, 0.025)
	_assert(hst_sole >= SOLE_FLOOR_MIN_Y, "HeaderStand sole min Y %.4fm >= %.3fm" % [hst_sole, SOLE_FLOOR_MIN_Y])

	# 5. HeaderJump (rel_y >= 1.85, skip FootIK).
	pv.reset_visual()
	pv.on_kick_executed(Vector3(0.4, 2.05, 0.0), Vector3.RIGHT, &"shot", Vector3.ZERO)
	at.advance(0.02)
	_assert(pv.get_active_action_name() == &"HeaderJump", "Kick at y=2.05m routes to HeaderJump (got %s)" % pv.get_active_action_name())
	_assert(pv.get_foot_ik_weight() == 0.0 and pv.get_foot_ik_mode() == &"", "HeaderJump skips Foot IK")
	var hjm_sole: float = _sample_action_sole_min(pv, 18, 0.025)
	_assert(hjm_sole >= SOLE_FLOOR_MIN_Y, "HeaderJump sole min Y %.4fm >= %.3fm" % [hjm_sole, SOLE_FLOOR_MIN_Y])

	# 6. ChestTrap (0.90 <= rel_y <= 1.50, skip FootIK).
	pv.reset_visual()
	pv.on_ball_received(Vector3(0.4, 1.20, 0.0), Vector3.LEFT, 5.0)
	at.advance(0.02)
	_assert(pv.get_active_action_name() == &"ChestTrap", "Receive at y=1.20m routes to ChestTrap (got %s)" % pv.get_active_action_name())
	_assert(pv.get_foot_ik_weight() == 0.0 and pv.get_foot_ik_mode() == &"", "ChestTrap skips Foot IK")
	var ct_sole: float = _sample_action_sole_min(pv, 18, 0.025)
	_assert(ct_sole >= SOLE_FLOOR_MIN_Y, "ChestTrap sole min Y %.4fm >= %.3fm" % [ct_sole, SOLE_FLOOR_MIN_Y])

	# 7. CurlStrike (shot with |spin.y| >= CURL_STRIKE_MIN_SPIN = 8.0).
	pv.reset_visual()
	pv.on_kick_executed(Vector3(0.45, 0.20, -0.15), Vector3.RIGHT, &"shot", Vector3(0.0, 12.0, 0.0))
	at.advance(0.02)
	_assert(pv.get_active_action_name() == &"CurlStrike", "Curled shot (spin.y=12.0) routes to CurlStrike (got %s)" % pv.get_active_action_name())
	_assert(pv.get_active_action_foot() == &"R", "Left curl (+Y spin) uses &'R' foot")
	var cs_sole: float = _sample_action_sole_min(pv, 18, 0.025)
	_assert(cs_sole >= SOLE_FLOOR_MIN_Y, "CurlStrike sole min Y %.4fm >= %.3fm" % [cs_sole, SOLE_FLOOR_MIN_Y])

	# 8. BackheelPass (pass with kick_angle > 130 deg).
	pv.reset_visual()
	pv.on_kick_executed(Vector3(-0.35, 0.20, 0.12), Vector3(-0.9, 0.0, 0.4359).normalized(), &"pass", Vector3.ZERO)
	at.advance(0.02)
	_assert(pv.get_active_action_name() == &"BackheelPass", "Rear pass (>130 deg) routes to BackheelPass (got %s)" % pv.get_active_action_name())
	var bh_sole: float = _sample_action_sole_min(pv, 18, 0.025)
	_assert(bh_sole >= SOLE_FLOOR_MIN_Y, "BackheelPass sole min Y %.4fm >= %.3fm" % [bh_sole, SOLE_FLOOR_MIN_Y])

	# 9. SlideTackle via dummy signal (PRIORITY_KICK, skip FootIK).
	pv.reset_visual()
	dummy.emit_signal("slide_tackle_started", Vector3.RIGHT)
	at.advance(0.02)
	_assert(pv.get_active_action_name() == &"SlideTackle", "slide_tackle_started triggers SlideTackle (got %s)" % pv.get_active_action_name())
	_assert(pv.get_active_action_priority() == PlayerVisual.PRIORITY_KICK, "SlideTackle has PRIORITY_KICK")
	_assert(pv.get_foot_ik_weight() == 0.0 and pv.get_foot_ik_mode() == &"", "SlideTackle skips Foot IK")
	var sl_sole: float = _sample_action_sole_min(pv, 22, 0.025)
	_assert(sl_sole >= SOLE_FLOOR_MIN_Y, "SlideTackle sole min Y %.4fm >= %.3fm" % [sl_sole, SOLE_FLOOR_MIN_Y])

	# 10. ShoulderBarge via dummy signal (PRIORITY_RECEIVE).
	pv.reset_visual()
	dummy.emit_signal("shoulder_barge_started", &"L")
	at.advance(0.02)
	_assert(pv.get_active_action_name() == &"ShoulderBarge", "shoulder_barge_started triggers ShoulderBarge (got %s)" % pv.get_active_action_name())
	_assert(pv.get_active_action_priority() == PlayerVisual.PRIORITY_RECEIVE, "ShoulderBarge has PRIORITY_RECEIVE")
	_assert(pv.get_active_action_foot() == &"L", "ShoulderBarge preserves side &'L'")
	var sb_sole: float = _sample_action_sole_min(pv, 18, 0.025)
	_assert(sb_sole >= SOLE_FLOOR_MIN_Y, "ShoulderBarge sole min Y %.4fm >= %.3fm" % [sb_sole, SOLE_FLOOR_MIN_Y])

	# 11. StaggerRecover via dummy signal (PRIORITY_KICK).
	pv.reset_visual()
	dummy.emit_signal("tackle_staggered")
	at.advance(0.02)
	_assert(pv.get_active_action_name() == &"StaggerRecover", "tackle_staggered triggers StaggerRecover (got %s)" % pv.get_active_action_name())
	_assert(pv.get_active_action_priority() == PlayerVisual.PRIORITY_KICK, "StaggerRecover has PRIORITY_KICK")
	var sr_sole: float = _sample_action_sole_min(pv, 18, 0.025)
	_assert(sr_sole >= SOLE_FLOOR_MIN_Y, "StaggerRecover sole min Y %.4fm >= %.3fm" % [sr_sole, SOLE_FLOOR_MIN_Y])

	dummy.queue_free()
	await process_frame


func _test_new_gk_actions() -> void:
	var dummy := DummyGKActor.new()
	root.add_child(dummy)
	var gk_scene := load("res://src/visual/goalkeeper_visual.tscn") as PackedScene
	var gk := gk_scene.instantiate() as GoalkeeperVisual
	dummy.add_child(gk)
	await process_frame

	var at := gk.get_animation_tree()
	var skel := gk.get_skeleton()

	# 1. GK_PunchClear (right + mirrored left).
	gk.reset_visual()
	dummy.emit_signal("gk_punch_started", &"L", Vector3(0.5, 2.2, -0.8))
	at.advance(0.02)
	_assert(gk.get_active_action_name() == &"GK_PunchClear", "gk_punch_started triggers GK_PunchClear (got %s)" % gk.get_active_action_name())
	_assert(gk.get_active_action_foot() == &"L", "GK_PunchClear preserves side &'L'")
	var pc_min: float = 999.0
	for _i in 18:
		at.advance(0.025)
		pc_min = minf(pc_min, _sample_min_sole_y(skel))
	_assert(pc_min >= SOLE_FLOOR_MIN_Y, "GK_PunchClear sole min Y %.4fm >= %.3fm" % [pc_min, SOLE_FLOOR_MIN_Y])

	# 2. GK_RecoverGetup.
	gk.reset_visual()
	dummy.emit_signal("gk_recover_started")
	at.advance(0.02)
	_assert(gk.get_active_action_name() == &"GK_RecoverGetup", "gk_recover_started triggers GK_RecoverGetup (got %s)" % gk.get_active_action_name())
	var rg_min: float = 999.0
	for _i in 18:
		at.advance(0.025)
		rg_min = minf(rg_min, _sample_min_sole_y(skel))
	_assert(rg_min >= SOLE_FLOOR_MIN_Y, "GK_RecoverGetup sole min Y %.4fm >= %.3fm" % [rg_min, SOLE_FLOOR_MIN_Y])

	# 3. GK_SmotherLow.
	gk.reset_visual()
	dummy.emit_signal("gk_smother_started")
	at.advance(0.02)
	_assert(gk.get_active_action_name() == &"GK_SmotherLow", "gk_smother_started triggers GK_SmotherLow (got %s)" % gk.get_active_action_name())
	var sm_min: float = 999.0
	for _i in 18:
		at.advance(0.025)
		sm_min = minf(sm_min, _sample_min_sole_y(skel))
	_assert(sm_min >= SOLE_FLOOR_MIN_Y, "GK_SmotherLow sole min Y %.4fm >= %.3fm" % [sm_min, SOLE_FLOOR_MIN_Y])

	dummy.queue_free()
	await process_frame
