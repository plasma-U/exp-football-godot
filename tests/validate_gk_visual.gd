extends SceneTree

## Stage 2 (GK-2) headless validation suite for GoalkeeperVisual & 8 separate GK animations.
## Run: godot --headless --script res://tests/validate_gk_visual.gd

var _failures: int = 0
var _checks: int = 0

const EXPECTED_PARTS: PackedStringArray = [
	"Mesh_Body",
	"Mesh_Hair",
	"Mesh_Jersey",
	"Mesh_Shorts",
	"Mesh_Socks",
	"Mesh_Boots",
	"Mesh_Gloves",
]

const EXPECTED_BONES: PackedStringArray = [
	"Root", "Hips", "Spine", "Chest", "Neck", "Head",
	"Shoulder.L", "UpperArm.L", "LowerArm.L", "Hand.L",
	"Shoulder.R", "UpperArm.R", "LowerArm.R", "Hand.R",
	"UpperLeg.L", "LowerLeg.L", "Foot.L", "Toe.L",
	"UpperLeg.R", "LowerLeg.R", "Foot.R", "Toe.R",
]

const GK_ANIM_SPECS: Array = [
	{"file": "gk_ready_idle.glb", "name": "GK_ReadyIdle", "dur": 1.60},
	{"file": "gk_side_shuffle.glb", "name": "GK_SideShuffle", "dur": 0.44},
	{"file": "gk_hold_idle.glb", "name": "GK_HoldIdle", "dur": 1.80},
	{"file": "gk_dive_low.glb", "name": "GK_DiveLow", "dur": 0.68},
	{"file": "gk_dive_high.glb", "name": "GK_DiveHigh", "dur": 0.74},
	{"file": "gk_catch_stand.glb", "name": "GK_CatchStand", "dur": 0.42},
	{"file": "gk_throw_pass.glb", "name": "GK_ThrowPass", "dur": 0.46},
	{"file": "gk_drop_kick.glb", "name": "GK_DropKick", "dur": 0.54},
]

const LOCO_CLIPS: Array[StringName] = [
	&"GK_ReadyIdle",
	&"GK_SideShuffle",
	&"GK_HoldIdle",
	&"Jog",
	&"Sprint",
]

const ACTION_CLIPS: Array[StringName] = [
	&"GK_DiveLow",
	&"GK_DiveLow_L",
	&"GK_DiveHigh",
	&"GK_DiveHigh_L",
	&"GK_CatchStand",
	&"GK_ThrowPass",
	&"GK_ThrowPass_L",
	&"GK_DropKick",
	&"GK_DropKick_L",
]


func _assert(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("[FAIL] ", msg)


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


func _initialize() -> void:
	call_deferred("_run_all")


func _run_all() -> void:
	print("=== GK-2 Visual Validation Start ===")
	_test_goalkeeper_rig()
	_test_gk_anim_glbs()
	await _test_animation_libraries_mirroring_and_triggers()
	print("=== GK-2 Visual Validation Done: %d checks, %d failures ===" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _test_goalkeeper_rig() -> void:
	var packed := load("res://assets/characters/goalkeeper/goalkeeper_rig.glb") as PackedScene
	_assert(packed != null, "goalkeeper_rig.glb loads cleanly")
	if packed == null:
		return
	var inst := packed.instantiate()
	var ap := inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var anim_count: int = ap.get_animation_list().size() if ap != null else 0
	_assert(anim_count == 0, "goalkeeper_rig.glb has 0 animations (got %d)" % anim_count)

	var skel := inst.find_child("Skeleton3D", true, false) as Skeleton3D
	_assert(skel != null and skel.get_bone_count() == 22, "goalkeeper_rig.glb has exact 22 bones")
	if skel != null:
		for bname in EXPECTED_BONES:
			_assert(skel.find_bone(bname) >= 0, "goalkeeper_rig.glb contains bone '%s'" % bname)

	var min_y: float = 999.0
	var max_y: float = -999.0
	var part_count: int = 0
	for part_name in EXPECTED_PARTS:
		var m := inst.find_child(part_name, true, false) as MeshInstance3D
		_assert(m != null, "goalkeeper_rig.glb contains modular mesh '%s'" % part_name)
		if m != null and m.mesh != null:
			part_count += 1
			var aabb: AABB = m.get_aabb()
			min_y = minf(min_y, aabb.position.y)
			max_y = maxf(max_y, aabb.position.y + aabb.size.y)
	_assert(part_count == 7, "goalkeeper_rig.glb has 7 separate modular meshes (got %d)" % part_count)
	_assert(absf(min_y) < 0.015, "goalkeeper_rig.glb soles grounded near Y=0.0 (min_y=%.4f)" % min_y)
	_assert(absf((max_y - min_y) - 1.88) < 0.03, "goalkeeper_rig.glb height ~1.88m (got %.3fm)" % (max_y - min_y))
	inst.free()


func _test_gk_anim_glbs() -> void:
	for spec_var: Variant in GK_ANIM_SPECS:
		var spec: Dictionary = spec_var as Dictionary
		var file_name: String = String(spec["file"])
		var expected_name: String = String(spec["name"])
		var expected_dur: float = float(spec["dur"])
		var res_path: String = "res://assets/characters/goalkeeper/animations/" + file_name
		var g := _read_glb_json(res_path)
		_assert(not g.is_empty(), "%s JSON readable" % file_name)
		if g.is_empty():
			continue
		var meshes: Array = g.get("meshes", []) as Array
		var skins: Array = g.get("skins", []) as Array
		var anims: Array = g.get("animations", []) as Array
		var nodes: Array = g.get("nodes", []) as Array
		var accessors: Array = g.get("accessors", []) as Array
		_assert(meshes.size() == 0, "%s has 0 meshes (got %d)" % [file_name, meshes.size()])
		_assert(skins.size() == 0, "%s has 0 skins (got %d)" % [file_name, skins.size()])
		_assert(anims.size() == 1, "%s has 1 animation (got %d)" % [file_name, anims.size()])

		var node_names: Dictionary = {}
		for n_var: Variant in nodes:
			var n: Dictionary = n_var as Dictionary
			node_names[String(n.get("name", ""))] = true
		var missing: int = 0
		for bname in EXPECTED_BONES:
			if not node_names.has(bname):
				missing += 1
		_assert(missing == 0, "%s contains all 22 canonical bones (missing=%d)" % [file_name, missing])

		if anims.size() == 1:
			var anim: Dictionary = anims[0] as Dictionary
			var aname: String = String(anim.get("name", ""))
			_assert(aname == expected_name, "%s anim name '%s' == '%s'" % [file_name, aname, expected_name])
			var channels: Array = anim.get("channels", []) as Array
			_assert(channels.size() == 66, "%s has 66 channels (got %d)" % [file_name, channels.size()])
			var max_t: float = 0.0
			for s_var: Variant in anim.get("samplers", []) as Array:
				var s: Dictionary = s_var as Dictionary
				var acc: Dictionary = accessors[int(s["input"])] as Dictionary
				var amax: Array = acc.get("max", [0.0]) as Array
				if not amax.is_empty():
					max_t = maxf(max_t, float(amax[0]))
			_assert(absf(max_t - expected_dur) <= 0.02, "%s dur %.3fs ~= %.2fs" % [file_name, max_t, expected_dur])

		# Check Root pinned at (0,0,0) on imported Godot animation resource.
		var ap_packed := load(res_path) as PackedScene
		_assert(ap_packed != null, "%s loads as PackedScene" % file_name)
		if ap_packed != null:
			var inst := ap_packed.instantiate()
			var src_ap := inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
			if src_ap != null and not src_ap.get_animation_list().is_empty():
				var a := src_ap.get_animation(src_ap.get_animation_list()[0])
				for ti in a.get_track_count():
					var tp: String = String(a.track_get_path(ti))
					var bn: String = tp.get_slice(":", 1) if tp.contains(":") else tp.get_file()
					if bn == "Root" and a.track_get_type(ti) == Animation.TYPE_POSITION_3D:
						var max_pos: float = 0.0
						for ki in a.track_get_key_count(ti):
							var kv: Vector3 = a.track_get_key_value(ti, ki) as Vector3
							max_pos = maxf(max_pos, kv.length())
						_assert(max_pos <= 0.001, "%s Root stays pinned at (0,0,0) (max=%.5f)" % [file_name, max_pos])
			inst.free()


func _find_hips_pos_track(anim: Animation) -> int:
	for ti in anim.get_track_count():
		if anim.track_get_type(ti) != Animation.TYPE_POSITION_3D:
			continue
		var tp: String = String(anim.track_get_path(ti))
		if tp.ends_with(":Hips"):
			return ti
	return -1


func _test_animation_libraries_mirroring_and_triggers() -> void:
	var visual_scene := load("res://src/visual/goalkeeper_visual.tscn") as PackedScene
	_assert(visual_scene != null, "goalkeeper_visual.tscn loads cleanly")
	if visual_scene == null:
		return

	var gk_a := visual_scene.instantiate() as GoalkeeperVisual
	var gk_b := visual_scene.instantiate() as GoalkeeperVisual
	root.add_child(gk_a)
	root.add_child(gk_b)
	gk_b.position = Vector3(4.0, 0.0, 0.0)
	await process_frame

	var ap := gk_a.get_animation_player()
	var at := gk_a.get_animation_tree()
	_assert(ap != null, "GoalkeeperVisual exposes AnimationPlayer")
	_assert(at != null and at.active, "GoalkeeperVisual AnimationTree is active")

	_assert(ap.has_animation_library(&"gk_locomotion"), "&\"gk_locomotion\" library registered")
	if ap.has_animation_library(&"gk_locomotion"):
		var loco_lib := ap.get_animation_library(&"gk_locomotion")
		for cname in LOCO_CLIPS:
			_assert(loco_lib.has_animation(cname), "gk_locomotion has '%s'" % String(cname))
			if loco_lib.has_animation(cname):
				var ca := loco_lib.get_animation(cname)
				_assert(ca.loop_mode == Animation.LOOP_LINEAR, "%s is LOOP_LINEAR" % String(cname))

	_assert(ap.has_animation_library(&"gk_actions"), "&\"gk_actions\" library registered")
	if ap.has_animation_library(&"gk_actions"):
		var act_lib := ap.get_animation_library(&"gk_actions")
		for aname in ACTION_CLIPS:
			_assert(act_lib.has_animation(aname), "gk_actions has '%s'" % String(aname))
			if act_lib.has_animation(aname):
				var aa := act_lib.get_animation(aname)
				_assert(aa.loop_mode == Animation.LOOP_NONE, "%s is LOOP_NONE" % String(aname))

		# Verify sagittal mirroring on GK_DiveLow/GK_DiveLow_L and GK_DiveHigh/GK_DiveHigh_L.
		for base_name in ["GK_DiveLow", "GK_DiveHigh"]:
			var r_anim := act_lib.get_animation(StringName(base_name))
			var l_anim := act_lib.get_animation(StringName(base_name + "_L"))
			var r_ti := _find_hips_pos_track(r_anim)
			var l_ti := _find_hips_pos_track(l_anim)
			_assert(r_ti >= 0 and l_ti >= 0, "%s and _L both have Hips position track" % base_name)
			if r_ti >= 0 and l_ti >= 0:
				var sample_t: float = r_anim.length * 0.44
				var r_pos: Vector3 = r_anim.position_track_interpolate(r_ti, sample_t)
				var l_pos: Vector3 = l_anim.position_track_interpolate(l_ti, sample_t)
				_assert(absf(r_pos.x) > 0.20, "%s Hips dives laterally (x=%.3f)" % [base_name, r_pos.x])
				_assert(r_pos.x * l_pos.x < 0.0, "%s_L mirrors Hips X sign (r=%.3f, l=%.3f)" % [base_name, r_pos.x, l_pos.x])
				_assert(absf(r_pos.x + l_pos.x) < 0.02, "%s_L X magnitude matches (r=%.3f, l=%.3f)" % [base_name, r_pos.x, l_pos.x])
				_assert(absf(r_pos.y - l_pos.y) < 0.02, "%s_L Y height matches (r=%.3f, l=%.3f)" % [base_name, r_pos.y, l_pos.y])

	# Trigger tests: dive (L, high), catch, distribute throw, distribute kick, reset.
	gk_a.trigger_dive(&"L", true, Vector3(0.5, 1.9, -1.6))
	at.advance(0.18)
	_assert(gk_a.get_active_action_name() == &"GK_DiveHigh", "trigger_dive(L, true) activates GK_DiveHigh")
	_assert(gk_a.get_active_action_foot() == &"L", "trigger_dive(L, true) sets side L")
	_assert(gk_a.is_action_active(), "trigger_dive makes OneShot active")

	gk_a.reset_visual()
	_assert(gk_a.get_active_action_name() == &"", "reset_visual clears active action")
	_assert(gk_a.get_current_locomotion_state() == &"GK_ReadyIdle", "reset_visual restores GK_ReadyIdle")

	gk_a.trigger_catch()
	at.advance(0.12)
	_assert(gk_a.get_active_action_name() == &"GK_CatchStand", "trigger_catch activates GK_CatchStand")

	gk_a.trigger_distribute(&"throw")
	at.advance(0.12)
	_assert(gk_a.get_active_action_name() == &"GK_ThrowPass", "trigger_distribute(throw) activates GK_ThrowPass")

	gk_a.trigger_distribute(&"kick")
	at.advance(0.12)
	_assert(gk_a.get_active_action_name() == &"GK_DropKick", "trigger_distribute(kick) activates GK_DropKick")

	gk_a.reset_visual()

	# Kit isolation check (Home GK vs Away GK).
	var home_jersey := Color(0.95, 0.85, 0.10, 1.0)
	var away_jersey := Color(0.10, 0.85, 0.90, 1.0)
	var home_gloves := Color(0.95, 0.30, 0.15, 1.0)
	var away_gloves := Color(0.25, 0.98, 0.35, 1.0)
	gk_a.apply_gk_kit_colors(home_jersey, Color(0.1, 0.1, 0.1), home_jersey, home_gloves)
	gk_b.apply_gk_kit_colors(away_jersey, Color(0.2, 0.2, 0.2), away_jersey, away_gloves)
	var ma := gk_a.get_part_mesh("Mesh_Jersey").material_override as StandardMaterial3D
	var mb := gk_b.get_part_mesh("Mesh_Jersey").material_override as StandardMaterial3D
	var ga := gk_a.get_part_mesh("Mesh_Gloves").material_override as StandardMaterial3D
	var gb := gk_b.get_part_mesh("Mesh_Gloves").material_override as StandardMaterial3D
	_assert(ma != null and mb != null and ma != mb, "Home/Away GK jersey materials are distinct instances")
	_assert(ma.albedo_color.is_equal_approx(home_jersey) and mb.albedo_color.is_equal_approx(away_jersey), "Home/Away GK jersey colors isolated")
	_assert(ga != null and gb != null and ga.albedo_color.is_equal_approx(home_gloves) and gb.albedo_color.is_equal_approx(away_gloves), "Home/Away GK glove colors isolated")

	# Ball hold position check during GK_HoldIdle pose.
	var skel := gk_a.get_skeleton()
	var ap_hold := ap.get_animation(&"gk_locomotion/GK_HoldIdle")
	_assert(ap_hold != null, "gk_locomotion/GK_HoldIdle available")
	gk_a.update_locomotion(Vector3.ZERO, &"HOLD_BALL", Vector3.RIGHT, 0.016)
	# Sample GK_HoldIdle directly into skeleton for deterministic check.
	if ap_hold != null:
		for ti in ap_hold.get_track_count():
			var tp: String = String(ap_hold.track_get_path(ti))
			var bn: String = tp.get_slice(":", 1) if tp.contains(":") else tp.get_file()
			var bi: int = skel.find_bone(bn)
			if bi < 0:
				continue
			if ap_hold.track_get_type(ti) == Animation.TYPE_ROTATION_3D:
				skel.set_bone_pose_rotation(bi, ap_hold.rotation_track_interpolate(ti, 0.5))
			elif ap_hold.track_get_type(ti) == Animation.TYPE_POSITION_3D:
				skel.set_bone_pose_position(bi, ap_hold.position_track_interpolate(ti, 0.5))
		var hl: Vector3 = skel.global_transform * skel.get_bone_global_pose(skel.find_bone("Hand.L")).origin
		var hr: Vector3 = skel.global_transform * skel.get_bone_global_pose(skel.find_bone("Hand.R")).origin
		var mid: Vector3 = (hl + hr) * 0.5
		var hold_pos: Vector3 = gk_a.get_ball_hold_world_position()
		var hand_dist: float = hl.distance_to(hr)
		_assert(hand_dist >= 0.25 and hand_dist <= 0.50, "GK_HoldIdle hand separation ~0.30-0.45m (got %.3f)" % hand_dist)
		_assert(hold_pos.x > gk_a.global_position.x + 0.15, "get_ball_hold_world_position is in front (+X) of keeper (x=%.3f)" % hold_pos.x)
		_assert(hold_pos.distance_to(mid) <= 0.15, "get_ball_hold_world_position sits cleanly between hands (d=%.3f)" % hold_pos.distance_to(mid))

	gk_a.queue_free()
	gk_b.queue_free()
	await process_frame
