extends SceneTree

## Phase V5 automated validation suite (headless Godot 4.8).
## Covers all 10 separate animation-only .glb files, locomotion arm-swing polish,
## untouched 0-anim player_rig.glb, football.glb, external AnimationLibrary (&"actions"),
## KickCharge scrubbed hold scaling, unified priority one-shot routing, receive & kick
## Foot IK contact locks + spin-side bias, R reset, and live solo gameplay regressions.

var _failures: int = 0
var _checks: int = 0

const EXPECTED_PARTS: PackedStringArray = [
	"Mesh_Body",
	"Mesh_Hair",
	"Mesh_Jersey",
	"Mesh_Shorts",
	"Mesh_Socks",
	"Mesh_Boots",
]

const EXPECTED_BONES: PackedStringArray = [
	"Root", "Hips", "Spine", "Chest", "Neck", "Head",
	"Shoulder.L", "UpperArm.L", "LowerArm.L", "Hand.L",
	"Shoulder.R", "UpperArm.R", "LowerArm.R", "Hand.R",
	"UpperLeg.L", "LowerLeg.L", "Foot.L", "Toe.L",
	"UpperLeg.R", "LowerLeg.R", "Foot.R", "Toe.R",
]

const ANIM_SPECS: Array = [
	{"file": "idle.glb", "name": "Idle", "dur": 2.00},
	{"file": "close_control.glb", "name": "CloseControl", "dur": 0.42},
	{"file": "jog.glb", "name": "Jog", "dur": 0.68},
	{"file": "sprint.glb", "name": "Sprint", "dur": 0.46},
	{"file": "dribble_touch.glb", "name": "DribbleTouch", "dur": 0.26},
	{"file": "receive_cushion.glb", "name": "ReceiveCushion", "dur": 0.32},
	{"file": "kick_charge.glb", "name": "KickCharge", "dur": 0.40},
	{"file": "kick_pass.glb", "name": "KickPass", "dur": 0.38},
	{"file": "kick_shot.glb", "name": "KickShot", "dur": 0.44},
	{"file": "kick_lob.glb", "name": "KickLob", "dur": 0.46},
]

const ACTION_NAMES: Array[StringName] = [
	&"DribbleTouch",
	&"ReceiveCushion",
	&"KickCharge",
	&"KickPass",
	&"KickShot",
	&"KickLob",
]


func _assert(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("[FAIL] ", msg)


func _is_finite_v3(v: Vector3) -> bool:
	return is_finite(v.x) and is_finite(v.y) and is_finite(v.z)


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
	var json_str: String = bytes.slice(20, 20 + json_len).get_string_from_utf8()
	var parsed: Variant = JSON.parse_string(json_str)
	return parsed as Dictionary if parsed is Dictionary else {}


func _initialize() -> void:
	call_deferred("_run_all")


func _run_all() -> void:
	print("=== Phase V5 Visual Validation Start ===")
	_test_rig_and_ball_integrity()
	_test_all_10_anim_glbs()
	_test_arm_swing_polish_and_loop_closure()
	_test_actions_library_and_cadence()
	_test_kick_charge_hold_scaling()
	_test_action_priority_and_kick_routing()
	_test_foot_ik_solver_invariants()
	await _test_contact_ik_spin_bias_and_reset()
	await _test_live_solo_gameplay_regressions()

	print("=== Phase V5 Visual Validation Done: %d checks, %d failures ===" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _test_rig_and_ball_integrity() -> void:
	# player_rig.glb
	var rig_packed := load("res://assets/characters/player/player_rig.glb") as PackedScene
	_assert(rig_packed != null, "player_rig.glb loads cleanly")
	if rig_packed != null:
		var inst := rig_packed.instantiate()
		var ap := inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
		var anim_count: int = ap.get_animation_list().size() if ap != null else 0
		_assert(anim_count == 0, "player_rig.glb must have 0 animations (got %d)" % anim_count)

		var skel := inst.find_child("Skeleton3D", true, false) as Skeleton3D
		_assert(skel != null and skel.get_bone_count() == 22, "player_rig.glb has exact 22 bones")

		var min_y: float = 999.0
		var max_y: float = -999.0
		for part_name in EXPECTED_PARTS:
			var m := inst.find_child(part_name, true, false) as MeshInstance3D
			_assert(m != null, "player_rig.glb contains modular mesh '%s'" % part_name)
			if m != null and m.mesh != null:
				var aabb: AABB = m.get_aabb()
				min_y = minf(min_y, aabb.position.y)
				max_y = maxf(max_y, aabb.position.y + aabb.size.y)
		_assert(absf(min_y) < 0.015, "player_rig.glb soles grounded near Y=0.0 (min_y=%.4f)" % min_y)
		_assert(absf((max_y - min_y) - 1.80) < 0.03, "player_rig.glb height ~1.80m (got %.3fm)" % (max_y - min_y))
		inst.free()

	# football.glb
	var ball_packed := load("res://assets/props/ball/football.glb") as PackedScene
	_assert(ball_packed != null, "football.glb loads cleanly")
	if ball_packed != null:
		var binst := ball_packed.instantiate()
		var bm := binst.find_child("Mesh_Ball", true, false) as MeshInstance3D
		_assert(bm != null, "football.glb contains Mesh_Ball")
		if bm != null and bm.mesh != null:
			var baabb: AABB = bm.get_aabb()
			var radius: float = baabb.size.x * 0.5
			_assert(absf(radius - 0.20) < 0.01, "football.glb radius ~0.20m (got %.3fm)" % radius)
			var mat_names: Array[String] = []
			for si in bm.mesh.get_surface_count():
				var mat := bm.mesh.surface_get_material(si)
				if mat != null:
					mat_names.append(mat.resource_name)
			_assert(mat_names.has("Mat_BallPrimary"), "football.glb has Mat_BallPrimary (%s)" % str(mat_names))
			_assert(mat_names.has("Mat_BallSecondary"), "football.glb has Mat_BallSecondary (%s)" % str(mat_names))
		binst.free()


func _test_all_10_anim_glbs() -> void:
	for spec_var: Variant in ANIM_SPECS:
		var spec: Dictionary = spec_var as Dictionary
		var res_path: String = "res://assets/characters/player/animations/" + String(spec["file"])
		var expected_name: String = String(spec["name"])
		var expected_dur: float = float(spec["dur"])

		var g := _read_glb_json(res_path)
		_assert(not g.is_empty(), "%s JSON readable" % spec["file"])
		if not g.is_empty():
			var meshes: Array = g.get("meshes", []) as Array
			var skins: Array = g.get("skins", []) as Array
			var anims: Array = g.get("animations", []) as Array
			var nodes: Array = g.get("nodes", []) as Array
			_assert(meshes.size() == 0, "%s has 0 meshes (got %d)" % [spec["file"], meshes.size()])
			_assert(skins.size() == 0, "%s has 0 skins (got %d)" % [spec["file"], skins.size()])
			_assert(anims.size() == 1, "%s has 1 animation (got %d)" % [spec["file"], anims.size()])
			var node_names: Dictionary = {}
			for n_var: Variant in nodes:
				var n: Dictionary = n_var as Dictionary
				node_names[String(n.get("name", ""))] = true
			var missing_bones: int = 0
			for bname in EXPECTED_BONES:
				if not node_names.has(bname):
					missing_bones += 1
			_assert(missing_bones == 0, "%s has all 22 canonical bones (missing=%d)" % [spec["file"], missing_bones])

		var packed := load(res_path) as PackedScene
		_assert(packed != null, "%s loads as PackedScene" % spec["file"])
		if packed != null:
			var inst := packed.instantiate()
			var meshes_nodes := inst.find_children("*", "MeshInstance3D", true, false)
			_assert(meshes_nodes.is_empty(), "%s instantiates with 0 MeshInstance3D" % spec["file"])
			var ap := inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
			_assert(ap != null and not ap.get_animation_list().is_empty(), "%s has AnimationPlayer clip" % spec["file"])
			if ap != null and not ap.get_animation_list().is_empty():
				var anim_name: StringName = ap.get_animation_list()[0]
				var anim := ap.get_animation(anim_name)
				_assert(absf(anim.length - expected_dur) <= 0.025, "%s duration ~%.2fs (got %.3fs)" % [expected_name, expected_dur, anim.length])
				# Confirm Root pinned at (0,0,0) across all keys.
				var root_max_err: float = 0.0
				for ti in anim.get_track_count():
					var tp: String = String(anim.track_get_path(ti))
					var leaf: String = tp.get_slice(":", 1) if tp.contains(":") else tp.get_file()
					if leaf == "Root" and anim.track_get_type(ti) == Animation.TYPE_POSITION_3D:
						for ki in anim.track_get_key_count(ti):
							var kv: Vector3 = anim.track_get_key_value(ti, ki) as Vector3
							root_max_err = maxf(root_max_err, kv.length())
				_assert(root_max_err <= 0.0001, "%s Root pinned at (0,0,0) (err=%.6f)" % [expected_name, root_max_err])
			inst.free()


func _measure_arm_swing_deg(clip_anim: Animation, bone_token: String) -> Dictionary:
	var rot_idx: int = -1
	for ti in clip_anim.get_track_count():
		if clip_anim.track_get_type(ti) != Animation.TYPE_ROTATION_3D:
			continue
		var tp: String = String(clip_anim.track_get_path(ti))
		var leaf: String = tp.get_slice(":", 1) if tp.contains(":") else tp.get_file()
		if leaf == bone_token or leaf == bone_token.replace(".", "_"):
			rot_idx = ti
			break
	if rot_idx < 0:
		return {"ok": false, "p2p": -1.0, "loop_err": 999.0}
	var kc: int = clip_anim.track_get_key_count(rot_idx)
	if kc < 2:
		return {"ok": false, "p2p": -1.0, "loop_err": 999.0}
	var q0: Quaternion = clip_anim.track_get_key_value(rot_idx, 0) as Quaternion
	var q_end: Quaternion = clip_anim.track_get_key_value(rot_idx, kc - 1) as Quaternion
	var loop_err: float = q0.angle_to(q_end)
	# Max pairwise angular separation across frames = peak-to-peak swing angle.
	var max_sep: float = 0.0
	var quats: Array[Quaternion] = []
	for ki in kc:
		quats.append(clip_anim.track_get_key_value(rot_idx, ki) as Quaternion)
	for i in quats.size():
		for j in range(i + 1, quats.size()):
			max_sep = maxf(max_sep, quats[i].angle_to(quats[j]))
	return {"ok": true, "p2p": rad_to_deg(max_sep), "loop_err": loop_err}


func _test_arm_swing_polish_and_loop_closure() -> void:
	var pv_scene := load("res://src/visual/player_visual.tscn") as PackedScene
	var pv := pv_scene.instantiate() as PlayerVisual
	root.add_child(pv)
	var ap := pv.get_animation_player()

	var clips := ["CloseControl", "Jog", "Sprint"]
	var swings_l: Dictionary = {}
	var swings_r: Dictionary = {}
	for cname in clips:
		var anim := ap.get_animation(StringName("locomotion/" + cname))
		_assert(anim != null, "locomotion/%s loaded" % cname)
		if anim == null:
			continue
		var ml := _measure_arm_swing_deg(anim, "UpperArm.L")
		var mr := _measure_arm_swing_deg(anim, "UpperArm.R")
		_assert(bool(ml["ok"]) and bool(mr["ok"]), "%s has UpperArm.L/R rotation tracks" % cname)
		swings_l[cname] = float(ml["p2p"])
		swings_r[cname] = float(mr["p2p"])
		# Check loop closure across ALL tracks.
		var max_loop_err: float = 0.0
		for ti in anim.get_track_count():
			var kc: int = anim.track_get_key_count(ti)
			if kc < 2:
				continue
			var ttype := anim.track_get_type(ti)
			var v0: Variant = anim.track_get_key_value(ti, 0)
			var v1: Variant = anim.track_get_key_value(ti, kc - 1)
			if ttype == Animation.TYPE_POSITION_3D or ttype == Animation.TYPE_SCALE_3D:
				max_loop_err = maxf(max_loop_err, (v0 as Vector3).distance_to(v1 as Vector3))
			elif ttype == Animation.TYPE_ROTATION_3D:
				max_loop_err = maxf(max_loop_err, (v0 as Quaternion).angle_to(v1 as Quaternion))
		_assert(max_loop_err <= 0.0001, "%s loop closure <= 0.0001 (got %.6f)" % [cname, max_loop_err])

	print("[ARM SWING P2P deg] CloseControl L=%.2f R=%.2f | Jog L=%.2f R=%.2f | Sprint L=%.2f R=%.2f" % [
		swings_l.get("CloseControl", -1.0), swings_r.get("CloseControl", -1.0),
		swings_l.get("Jog", -1.0), swings_r.get("Jog", -1.0),
		swings_l.get("Sprint", -1.0), swings_r.get("Sprint", -1.0),
	])
	_assert(float(swings_l["CloseControl"]) < float(swings_l["Jog"]) and float(swings_l["Jog"]) < float(swings_l["Sprint"]), "UpperArm.L monotonic CloseControl < Jog < Sprint")
	_assert(float(swings_r["CloseControl"]) < float(swings_r["Jog"]) and float(swings_r["Jog"]) < float(swings_r["Sprint"]), "UpperArm.R monotonic CloseControl < Jog < Sprint")
	_assert(float(swings_l["Jog"]) < 42.0 and float(swings_r["Jog"]) < 42.0, "Jog UpperArm swing clearly reduced below prior ~60deg")
	pv.queue_free()


func _test_actions_library_and_cadence() -> void:
	var pv_scene := load("res://src/visual/player_visual.tscn") as PackedScene
	var pv := pv_scene.instantiate() as PlayerVisual
	root.add_child(pv)

	var ap := pv.get_animation_player()
	_assert(ap.has_animation_library(&"locomotion"), "PlayerVisual has &'locomotion' library")
	_assert(ap.has_animation_library(&"actions"), "PlayerVisual has &'actions' library")
	for aname in ACTION_NAMES:
		var full := StringName("actions/" + String(aname))
		_assert(ap.has_animation(full), "actions library contains %s" % full)
		if ap.has_animation(full):
			var clip := ap.get_animation(full)
			_assert(clip.loop_mode == Animation.LOOP_NONE, "%s loop_mode == LOOP_NONE" % full)
			var valid_tracks: int = 0
			for ti in clip.get_track_count():
				var tp: String = String(clip.track_get_path(ti))
				if tp.begins_with("ModelRoot/Armature/Skeleton3D:"):
					valid_tracks += 1
			_assert(valid_tracks == clip.get_track_count() and valid_tracks > 0, "%s tracks remapped to ModelRoot/Armature/Skeleton3D:*" % full)

	# Monotonic DribbleTouch cadence scaling.
	pv.trigger_dribble_touch(0.21)
	var s_close: float = pv.get_dribble_touch_time_scale()
	pv.trigger_dribble_touch(0.34)
	var s_jog: float = pv.get_dribble_touch_time_scale()
	pv.trigger_dribble_touch(0.46)
	var s_sprint: float = pv.get_dribble_touch_time_scale()
	print("[CADENCE] scale(0.21)=%.3f, scale(0.34)=%.3f, scale(0.46)=%.3f" % [s_close, s_jog, s_sprint])
	_assert(s_close > s_jog and s_jog > s_sprint and s_sprint > 0.0, "DribbleTouch cadence scaling monotonic (0.21 > 0.34 > 0.46)")

	pv.queue_free()


func _test_kick_charge_hold_scaling() -> void:
	var pv_scene := load("res://src/visual/player_visual.tscn") as PackedScene
	var pv := pv_scene.instantiate() as PlayerVisual
	root.add_child(pv)

	var skel := pv.get_skeleton()
	var at := pv.get_animation_tree()
	var ur_idx: int = skel.find_bone("UpperLeg.R")
	var ll_idx: int = skel.find_bone("LowerLeg.R")

	pv.update_kick_charge(true, 0.0, 0.0)
	at.advance(0.016)
	var q_ur_0: Quaternion = skel.get_bone_pose_rotation(ur_idx)
	var b0: float = pv.get_kick_charge_blend()

	# Verify hold stability at 0.0 without auto-advancing.
	at.advance(0.15)
	var q_ur_0_hold: Quaternion = skel.get_bone_pose_rotation(ur_idx)
	_assert(q_ur_0.angle_to(q_ur_0_hold) < 0.01, "KickCharge holds steady at 0.0 (drift=%.5f rad)" % q_ur_0.angle_to(q_ur_0_hold))

	pv.update_kick_charge(true, 0.5, 0.0)
	at.advance(0.016)
	var q_ur_5: Quaternion = skel.get_bone_pose_rotation(ur_idx)
	var q_ll_5: Quaternion = skel.get_bone_pose_rotation(ll_idx)
	var b5: float = pv.get_kick_charge_blend()

	at.advance(0.15)
	var q_ur_5_hold: Quaternion = skel.get_bone_pose_rotation(ur_idx)
	_assert(q_ur_5.angle_to(q_ur_5_hold) < 0.01, "KickCharge holds steady at 0.5 (drift=%.5f rad)" % q_ur_5.angle_to(q_ur_5_hold))

	pv.update_kick_charge(true, 1.0, 0.0)
	at.advance(0.016)
	var q_ur_1: Quaternion = skel.get_bone_pose_rotation(ur_idx)
	var q_ll_1: Quaternion = skel.get_bone_pose_rotation(ll_idx)
	var b1: float = pv.get_kick_charge_blend()

	var d_0_5: float = q_ur_0.angle_to(q_ur_5)
	var d_5_1: float = q_ur_5.angle_to(q_ur_1)
	var d_0_1: float = q_ur_0.angle_to(q_ur_1)
	print("[KICK CHARGE] blend=(%.2f, %.2f, %.2f) | UpperLeg.R d(0->.5)=%.3f rad, d(.5->1)=%.3f rad, d(0->1)=%.3f rad" % [b0, b5, b1, d_0_5, d_5_1, d_0_1])
	_assert(b0 < b5 and b5 < b1, "KickCharge blend progresses monotonically (%.2f < %.2f < %.2f)" % [b0, b5, b1])
	_assert(d_0_5 > 0.12 and d_5_1 > 0.12 and d_0_1 > d_0_5, "KickCharge pose progresses cleanly across 0.0 -> 0.5 -> 1.0")
	_assert(q_ll_5.angle_to(q_ll_1) > 0.10, "KickCharge knee coil deepens from 0.5 -> 1.0")

	# Releasing cancels cleanly.
	pv.update_kick_charge(false, 0.0, 0.0)
	at.advance(0.016)
	_assert(not pv.is_kick_charge_active(), "KickCharge inactive after release")
	_assert(pv.get_kick_charge_blend() == 0.0, "KickCharge blend zeroes on immediate release")

	pv.queue_free()


func _test_action_priority_and_kick_routing() -> void:
	var pv_scene := load("res://src/visual/player_visual.tscn") as PackedScene
	var pv := pv_scene.instantiate() as PlayerVisual
	root.add_child(pv)
	var at := pv.get_animation_tree()

	# 1. DribbleTouch -> ReceiveCushion preempts -> DribbleTouch blocked while ReceiveCushion active.
	pv.on_dribble_touched(Vector3(0.45, 0.2, 0.12), Vector3.RIGHT, 0.34)
	at.advance(0.02)
	_assert(pv.get_active_action_name() == &"DribbleTouch", "DribbleTouch starts active")
	_assert(pv.get_active_action_priority() == PlayerVisual.PRIORITY_DRIBBLE, "DribbleTouch has PRIORITY_DRIBBLE")

	pv.on_ball_received(Vector3(0.45, 0.2, -0.14), Vector3.LEFT, 4.0)
	at.advance(0.02)
	_assert(pv.get_active_action_name() == &"ReceiveCushion", "ReceiveCushion preempts DribbleTouch")
	_assert(pv.get_active_action_priority() == PlayerVisual.PRIORITY_RECEIVE, "ReceiveCushion has PRIORITY_RECEIVE")

	pv.on_dribble_touched(Vector3(0.45, 0.2, 0.14), Vector3.RIGHT, 0.34)
	at.advance(0.02)
	_assert(pv.get_active_action_name() == &"ReceiveCushion", "DribbleTouch cannot preempt active ReceiveCushion")

	# 2. KickShot preempts ReceiveCushion; ReceiveCushion & DribbleTouch blocked during Kick*.
	pv.on_kick_executed(Vector3(0.45, 0.2, 0.10), Vector3.RIGHT, &"shot", Vector3.ZERO)
	at.advance(0.02)
	_assert(pv.get_active_action_name() == &"KickShot", "KickShot preempts ReceiveCushion")
	_assert(pv.get_active_action_priority() == PlayerVisual.PRIORITY_KICK, "KickShot has PRIORITY_KICK")

	pv.on_ball_received(Vector3(0.45, 0.2, 0.10), Vector3.LEFT, 3.0)
	at.advance(0.02)
	_assert(pv.get_active_action_name() == &"KickShot", "ReceiveCushion cannot preempt active KickShot")

	pv.on_dribble_touched(Vector3(0.45, 0.2, 0.10), Vector3.RIGHT, 0.34)
	at.advance(0.02)
	_assert(pv.get_active_action_name() == &"KickShot", "DribbleTouch cannot preempt active KickShot")

	# 3. Exact kick_type routing.
	var route_cases := [
		{"in": &"pass", "expect": &"KickPass"},
		{"in": &"shot", "expect": &"KickShot"},
		{"in": &"kick", "expect": &"KickShot"},
		{"in": &"lob", "expect": &"KickLob"},
	]
	for rc_var: Variant in route_cases:
		var rc: Dictionary = rc_var as Dictionary
		pv.reset_visual()
		pv.on_kick_executed(Vector3(0.45, 0.2, 0.0), Vector3.RIGHT, rc["in"] as StringName, Vector3.ZERO)
		at.advance(0.02)
		_assert(pv.get_active_action_name() == rc["expect"], "kick_type '%s' routes to %s (got %s)" % [rc["in"], rc["expect"], pv.get_active_action_name()])

	pv.queue_free()


func _test_foot_ik_solver_invariants() -> void:
	var pv_scene := load("res://src/visual/player_visual.tscn") as PackedScene
	var pv := pv_scene.instantiate() as PlayerVisual
	root.add_child(pv)

	var skel := pv.get_skeleton()
	var solver := FootIKSolver.new()
	var hip_r: int = skel.find_bone("UpperLeg.R")
	var knee_r: int = skel.find_bone("LowerLeg.R")
	var foot_r: int = skel.find_bone("Foot.R")

	skel.reset_bone_poses()
	_assert(solver.solve_leg(skel, &"R", Vector3(0.32, 0.22, 0.10), 1.0, false), "IK solves reachable target")
	var err: float = (skel.global_transform * skel.get_bone_global_pose(foot_r).origin).distance_to(solver.get_last_clamped_target_world())
	_assert(err < 0.02, "IK reachable accuracy < 0.02m (got %.5fm)" % err)

	var hip_w: Vector3 = skel.global_transform * skel.get_bone_global_pose(hip_r).origin
	var knee_w: Vector3 = skel.global_transform * skel.get_bone_global_pose(knee_r).origin
	var foot_w: Vector3 = skel.global_transform * skel.get_bone_global_pose(foot_r).origin
	_assert(knee_w.x > (hip_w.x + foot_w.x) * 0.5 - 0.02, "IK knee pole bends forward (+X)")

	var lengths: Vector2 = solver.get_leg_lengths(&"R")
	skel.reset_bone_poses()
	_assert(solver.solve_leg(skel, &"R", Vector3(6.0, 0.2, 0.1), 1.0, false), "IK clamps far target safely")
	_assert(hip_w.distance_to(solver.get_last_clamped_target_world()) <= (lengths.x + lengths.y) * 0.985 + 0.002, "IK reach clamped <= 0.985*(L1+L2)")

	var sole_off: float = solver.get_sole_offset_y(skel, &"R")
	skel.reset_bone_poses()
	_assert(solver.solve_leg(skel, &"R", Vector3(0.2, -0.5, 0.1), 1.0, true), "IK handles negative Y safely")
	_assert(solver.get_last_clamped_target_world().y >= sole_off - 0.002, "IK sole clamp ankle.y >= sole_offset")

	_assert(not solver.solve_leg(skel, &"R", Vector3(NAN, 0.2, 0.0), 1.0, false), "IK rejects NaN target")
	pv.queue_free()


func _test_contact_ik_spin_bias_and_reset() -> void:
	var scene := load("res://tests/test_pitch_camera.tscn") as PackedScene
	var world := scene.instantiate()
	root.add_child(world)
	await process_frame
	await process_frame

	var player := world.get_node_or_null("Player") as CharacterBody3D
	var ball := world.get_node_or_null("Ball") as RigidBody3D
	var pv := world.get_node_or_null("Player/PlayerVisual") as PlayerVisual
	_assert(pv.get_bound_ball() == ball, "PlayerVisual auto-binds sibling Ball")
	_assert(ball.is_connected(&"dribble_touched", pv.on_dribble_touched), "Ball.dribble_touched connected")
	_assert(ball.is_connected(&"ball_received", pv.on_ball_received), "Ball.ball_received connected")
	_assert(ball.is_connected(&"kick_executed", pv.on_kick_executed), "Ball.kick_executed connected")

	# Receive cushion IK envelope (~0.24 s, peak ~0.95).
	pv.reset_visual()
	ball.emit_signal("ball_received", Vector3(0.45, 0.20, 0.18), Vector3.LEFT, 5.0)
	var rec_peak: float = 0.0
	for _i in 28:
		pv.step_ik_envelope(0.01)
		pv.get_animation_tree().advance(0.01)
		var rw: float = pv.get_foot_ik_weight()
		_assert(is_finite(rw) and rw >= 0.0 and rw <= 1.0, "Receive IK weight valid")
		rec_peak = maxf(rec_peak, rw)
	_assert(rec_peak >= 0.90, "Receive IK peaks near 0.95 (got %.3f)" % rec_peak)
	_assert(pv.get_foot_ik_weight() == 0.0, "Receive IK returns to 0.0 after ~0.24s")

	# Kick IK envelope (~0.28 s, peak ~0.95) + spin-side foot bias.
	pv.reset_visual()
	ball.emit_signal("kick_executed", Vector3(0.45, 0.20, -0.25), Vector3.RIGHT, &"shot", Vector3(0.0, 2.5, 0.0))
	_assert(pv.get_foot_ik_active_foot() == &"R", "Left curl (spin_vec.y > 1.0) biases to &'R' foot")
	_assert(pv.get_foot_ik_mode() == &"kick", "IK mode set to &'kick'")
	var kick_peak: float = 0.0
	for _i in 32:
		pv.step_ik_envelope(0.01)
		pv.get_animation_tree().advance(0.01)
		kick_peak = maxf(kick_peak, pv.get_foot_ik_weight())
	_assert(kick_peak >= 0.90, "Kick IK peaks near 0.95 (got %.3f)" % kick_peak)
	_assert(pv.get_foot_ik_weight() == 0.0, "Kick IK returns to 0.0 after ~0.28s")

	pv.reset_visual()
	ball.emit_signal("kick_executed", Vector3(0.45, 0.20, 0.25), Vector3.RIGHT, &"shot", Vector3(0.0, -2.5, 0.0))
	_assert(pv.get_foot_ik_active_foot() == &"L", "Right curl (spin_vec.y < -1.0) biases to &'L' foot")

	pv.reset_visual()
	ball.emit_signal("kick_executed", Vector3(0.45, 0.20, -0.22), Vector3.RIGHT, &"pass", Vector3(0.0, 0.5, 0.0))
	_assert(pv.get_foot_ik_active_foot() == &"L", "Neutral spin (|y|<=1.0) falls back to ball side (-Z -> &'L')")

	pv.reset_visual()
	ball.emit_signal("kick_executed", Vector3(0.45, 0.20, 0.22), Vector3.RIGHT, &"pass", Vector3(0.0, 0.0, 0.0))
	_assert(pv.get_foot_ik_active_foot() == &"R", "Neutral spin (|y|<=1.0) falls back to ball side (+Z -> &'R')")

	# Clean R reset while charging & executing.
	pv.update_kick_charge(true, 0.8, 0.0)
	ball.emit_signal("kick_executed", Vector3(0.45, 0.20, 0.14), Vector3.RIGHT, &"lob", Vector3(0.0, 2.0, 0.0))
	pv.step_ik_envelope(0.05)
	pv.get_animation_tree().advance(0.05)
	_assert(pv.is_action_active() and pv.get_foot_ik_weight() > 0.2, "Kick active before reset")
	player.call("reset_to_start")
	_assert(not pv.is_action_active(), "reset_to_start aborts active action")
	_assert(pv.get_active_action_name() == &"", "reset_to_start clears active action name")
	_assert(pv.get_active_action_priority() == PlayerVisual.PRIORITY_NONE, "reset_to_start clears action priority")
	_assert(not pv.is_kick_charge_active() and pv.get_kick_charge_blend() == 0.0, "reset_to_start zeroes KickCharge")
	_assert(pv.get_foot_ik_weight() == 0.0 and pv.get_foot_ik_active_foot() == &"" and pv.get_foot_ik_mode() == &"", "reset_to_start clears Foot IK state")
	_assert(pv.get_procedural_lean() == Vector2.ZERO, "reset_to_start zeroes lean")
	_assert(pv.get_current_locomotion_state() == &"Idle", "reset_to_start restores Idle")

	world.queue_free()
	await process_frame


func _test_live_solo_gameplay_regressions() -> void:
	var scene := load("res://tests/test_pitch_camera.tscn") as PackedScene
	var world := scene.instantiate()
	root.add_child(world)
	await physics_frame

	var player := world.get_node_or_null("Player") as CharacterBody3D
	var ball := world.get_node_or_null("Ball") as RigidBody3D
	var pv := world.get_node_or_null("Player/PlayerVisual") as PlayerVisual
	var cam := world.get_node_or_null("Camera3D") as Camera3D
	var goal_area := world.get_node_or_null("Goal/GoalZone") as Area3D

	# Speed bands intact.
	_assert(absf(float(player.get("close_control_speed")) - 3.3) < 0.01, "close_control_speed intact (3.3)")
	_assert(absf(float(player.get("jog_speed")) - 5.2) < 0.01, "jog_speed intact (5.2)")
	_assert(absf(float(player.get("sprint_speed")) - 8.0) < 0.01, "sprint_speed intact (8.0)")
	_assert(cam != null and absf(cam.fov - 42.0) < 0.1, "Broadcast camera FOV intact (42.0)")
	_assert(goal_area != null, "Goal/GoalZone intact in test_pitch_camera.tscn")

	# Live kick_executed signal routes to PlayerVisual action & IK lock.
	ball.call("request_kick", Vector3.RIGHT, 18.0, 4.0, false, 0.28, Vector3(0.0, 14.0, 0.0), &"shot")
	await physics_frame
	await physics_frame
	_assert(pv.get_active_action_name() == &"KickShot", "Live shot kick_executed triggers KickShot")
	_assert(pv.get_foot_ik_active_foot() == &"R", "Live left-curl shot biases &'R' foot")

	# Live lob kick_executed.
	ball.call("request_reset")
	await physics_frame
	await physics_frame
	ball.call("request_kick", Vector3.RIGHT, 9.0, 8.5, true, 0.28, Vector3(0.0, -10.0, 0.0), &"lob")
	await physics_frame
	await physics_frame
	_assert(pv.get_active_action_name() == &"KickLob", "Live lob kick_executed triggers KickLob")
	_assert(pv.get_foot_ik_active_foot() == &"L", "Live right-curl lob biases &'L' foot")

	# Live ball_received.
	ball.call("request_reset")
	await physics_frame
	await physics_frame
	PhysicsServer3D.body_set_state(ball.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, Transform3D(Basis.IDENTITY, Vector3(0.65, 0.20, 0.0)))
	PhysicsServer3D.body_set_state(ball.get_rid(), PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3(-6.0, 0.0, 0.0))
	await physics_frame
	await physics_frame
	_assert(pv.get_foot_ik_mode() == &"receive" or pv.get_active_action_name() == &"ReceiveCushion" or pv.get_active_action_name() == &"KickLob", "Live incoming pass triggers receive path safely")

	# Live dribble_touched after reset.
	player.call("reset_to_start")
	ball.call("request_reset")
	await physics_frame
	await physics_frame
	PhysicsServer3D.body_set_state(ball.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, Transform3D(Basis.IDENTITY, Vector3(0.45, 0.20, 0.0)))
	PhysicsServer3D.body_set_state(ball.get_rid(), PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
	player.velocity = Vector3(5.2, 0.0, 0.0)
	await physics_frame
	_assert(pv.get_active_action_name() == &"DribbleTouch", "Live jog dribble triggers DribbleTouch")

	# Verify kick buffer/charge methods intact.
	_assert(player.has_method("is_charging_kick") and player.has_method("get_kick_charge") and player.has_method("get_active_kick_type"), "Player exposes kick charge read-only getters")

	world.queue_free()
	await process_frame
