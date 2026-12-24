extends SceneTree

## Headless Phase V2 validation suite (Steps 003-004).
## Run:
##   godot --headless --path . --script res://tests/validate_visual_v2.gd

const EXPECTED_PARENTS: Dictionary = {
	"Root": "",
	"Hips": "Root",
	"Spine": "Hips",
	"Chest": "Spine",
	"Neck": "Chest",
	"Head": "Neck",
	"Shoulder.L": "Chest",
	"UpperArm.L": "Shoulder.L",
	"LowerArm.L": "UpperArm.L",
	"Hand.L": "LowerArm.L",
	"Shoulder.R": "Chest",
	"UpperArm.R": "Shoulder.R",
	"LowerArm.R": "UpperArm.R",
	"Hand.R": "LowerArm.R",
	"UpperLeg.L": "Hips",
	"LowerLeg.L": "UpperLeg.L",
	"Foot.L": "LowerLeg.L",
	"Toe.L": "Foot.L",
	"UpperLeg.R": "Hips",
	"LowerLeg.R": "UpperLeg.R",
	"Foot.R": "LowerLeg.R",
	"Toe.R": "Foot.R",
}

const EXPECTED_PART_MATS: Dictionary = {
	"Mesh_Body": "Mat_Skin",
	"Mesh_Hair": "Mat_Hair",
	"Mesh_Jersey": "Mat_Jersey",
	"Mesh_Shorts": "Mat_Shorts",
	"Mesh_Socks": "Mat_Socks",
	"Mesh_Boots": "Mat_Boots",
}

const DELETED_V1_FILES: PackedStringArray = [
	"res://assets/characters/player/player_modular_mesh.glb",
	"res://assets/characters/player/player_modular_mesh.glb.import",
	"res://tests/test_visual_v1.tscn",
	"res://tests/validate_visual_v1.gd",
	"res://tests/validate_visual_v1.gd.uid",
]

var _failures: int = 0


func _check(cond: bool, msg: String) -> void:
	if not cond:
		_failures += 1
		push_error("FAIL: " + msg)
		print("FAIL: " + msg)


func _find_all_of_type(node: Node, type_name: String, out: Array[Node]) -> void:
	if node.is_class(type_name):
		out.append(node)
	for child in node.get_children():
		_find_all_of_type(child, type_name, out)


func _validate_skeleton(skel: Skeleton3D, label: String) -> void:
	_check(skel != null, "%s: Skeleton3D missing" % label)
	if skel == null:
		return
	var bone_count: int = skel.get_bone_count()
	_check(bone_count == 22, "%s: expected 22 bones, got %d" % [label, bone_count])
	for bone_name in EXPECTED_PARENTS.keys():
		var idx: int = skel.find_bone(bone_name)
		_check(idx >= 0, "%s: missing bone '%s'" % [label, bone_name])
		if idx < 0:
			continue
		var parent_idx: int = skel.get_bone_parent(idx)
		var expected_parent: String = EXPECTED_PARENTS[bone_name]
		var actual_parent: String = skel.get_bone_name(parent_idx) if parent_idx >= 0 else ""
		_check(
			actual_parent == expected_parent,
			"%s: bone '%s' parent='%s', expected='%s'" % [label, bone_name, actual_parent, expected_parent]
		)


func _validate_modular_meshes(root_node: Node, skel: Skeleton3D, label: String) -> void:
	var all_meshes: Array[Node] = []
	_find_all_of_type(root_node, "MeshInstance3D", all_meshes)
	_check(all_meshes.size() == 6, "%s: expected 6 MeshInstance3D nodes, got %d" % [label, all_meshes.size()])
	for part_name in EXPECTED_PART_MATS.keys():
		var node := root_node.find_child(part_name, true, false) as MeshInstance3D
		_check(node != null, "%s: missing modular mesh '%s'" % [label, part_name])
		if node == null:
			continue
		_check(node.mesh != null, "%s: %s has null mesh" % [label, part_name])
		_check(node.skin != null, "%s: %s missing Skin binding" % [label, part_name])
		_check(skel != null and node.get_parent() == skel, "%s: %s not parented to Skeleton3D" % [label, part_name])
		if node.mesh != null and node.mesh.get_surface_count() > 0:
			var arrs := node.mesh.surface_get_arrays(0)
			_check(arrs.size() > Mesh.ARRAY_TEX_UV and arrs[Mesh.ARRAY_TEX_UV] != null, "%s: %s missing UVMap" % [label, part_name])
			var mat := node.mesh.surface_get_material(0)
			var mat_name: String = mat.resource_name if mat != null else ""
			var expected_mat: String = EXPECTED_PART_MATS[part_name]
			_check(
				mat_name == expected_mat,
				"%s: %s material='%s', expected='%s'" % [label, part_name, mat_name, expected_mat]
			)


func _compute_world_aabb(root_node: Node3D) -> AABB:
	var meshes: Array[Node] = []
	_find_all_of_type(root_node, "MeshInstance3D", meshes)
	var first: bool = true
	var combined := AABB()
	var inv_root: Transform3D = root_node.global_transform.affine_inverse()
	for m in meshes:
		var mi := m as MeshInstance3D
		if mi.mesh == null:
			continue
		var local_xform: Transform3D = inv_root * mi.global_transform
		var box: AABB = local_xform * mi.get_aabb()
		if first:
			combined = box
			first = false
		else:
			combined = combined.merge(box)
	return combined


func _initialize() -> void:
	call_deferred("_run_validation")


func _run_validation() -> void:
	print("=== Phase V2 Visual Validation Suite ===")

	# 1. player_rig.glb direct contract check.
	var rig_scene := load("res://assets/characters/player/player_rig.glb") as PackedScene
	_check(rig_scene != null, "player_rig.glb failed to load as PackedScene")
	if rig_scene != null:
		var rig := rig_scene.instantiate() as Node3D
		root.add_child(rig)
		var anim_players: Array[Node] = []
		_find_all_of_type(rig, "AnimationPlayer", anim_players)
		for ap_node in anim_players:
			var ap := ap_node as AnimationPlayer
			_check(
				ap.get_animation_list().size() == 0,
				"player_rig.glb must contain 0 animations, found %s" % [ap.get_animation_list()]
			)
		var skels: Array[Node] = []
		_find_all_of_type(rig, "Skeleton3D", skels)
		_check(skels.size() == 1, "player_rig.glb expected 1 Skeleton3D, got %d" % skels.size())
		var rig_skel := skels[0] as Skeleton3D if skels.size() > 0 else null
		_validate_skeleton(rig_skel, "player_rig.glb")
		_validate_modular_meshes(rig, rig_skel, "player_rig.glb")
		rig.free()

	# 2. player_visual.tscn alignment & modular API check.
	var pv_scene := load("res://src/visual/player_visual.tscn") as PackedScene
	_check(pv_scene != null, "player_visual.tscn failed to load")
	if pv_scene != null:
		var pv := pv_scene.instantiate() as Node3D
		root.add_child(pv)
		pv.transform = Transform3D.IDENTITY
		var skel := pv.call("get_skeleton") as Skeleton3D
		_validate_skeleton(skel, "PlayerVisual")
		_validate_modular_meshes(pv, skel, "PlayerVisual")

		var aabb := _compute_world_aabb(pv)
		var min_y: float = aabb.position.y
		var max_y: float = aabb.end.y
		var height: float = aabb.size.y
		print("PlayerVisual local AABB: min=%s max=%s height=%.4f m" % [aabb.position, aabb.end, height])
		_check(absf(min_y) <= 0.01, "PlayerVisual boot soles not at Y=0: min_y=%.4f" % min_y)
		_check(absf(height - 1.80) <= 0.01, "PlayerVisual height not 1.80m: height=%.4f" % height)

		if skel != null:
			var inv_pv: Transform3D = pv.global_transform.affine_inverse() * skel.global_transform
			var foot_l: Vector3 = inv_pv * skel.get_bone_global_rest(skel.find_bone("Foot.L")).origin
			var toe_l: Vector3 = inv_pv * skel.get_bone_global_rest(skel.find_bone("Toe.L")).origin
			_check(toe_l.x > foot_l.x, "PlayerVisual forward not aligned to +X (Toe.L.x=%.4f, Foot.L.x=%.4f)" % [toe_l.x, foot_l.x])
			for bone_name in EXPECTED_PARENTS.keys():
				var pos: Vector3 = inv_pv * skel.get_bone_global_rest(skel.find_bone(bone_name)).origin
				if bone_name.ends_with(".L"):
					_check(pos.z < 0.0, "PlayerVisual .L bone '%s' must have local z < 0 (got %.4f)" % [bone_name, pos.z])
				elif bone_name.ends_with(".R"):
					_check(pos.z > 0.0, "PlayerVisual .R bone '%s' must have local z > 0 (got %.4f)" % [bone_name, pos.z])

		# Toggle visibility independently.
		for target_part in EXPECTED_PART_MATS.keys():
			pv.call("set_part_visible", target_part, false)
			for check_part in EXPECTED_PART_MATS.keys():
				var mi := pv.call("get_part_mesh", check_part) as MeshInstance3D
				var expected_vis: bool = (check_part != target_part)
				_check(mi != null and mi.visible == expected_vis, "set_part_visible failed isolating %s (checked %s)" % [target_part, check_part])
			pv.call("set_part_visible", target_part, true)

		# Swap mesh resource and restore cleanly.
		var jersey := pv.call("get_part_mesh", "Mesh_Jersey") as MeshInstance3D
		if jersey != null:
			var orig_mesh: Mesh = jersey.mesh
			var temp_mesh := BoxMesh.new()
			pv.call("swap_part_mesh", "Mesh_Jersey", temp_mesh)
			_check(jersey.mesh == temp_mesh and jersey.get_parent() == skel, "swap_part_mesh failed replacing/keeping parent")
			pv.call("swap_part_mesh", "Mesh_Jersey", orig_mesh)
			_check(jersey.mesh == orig_mesh, "swap_part_mesh failed restoring original mesh")

		# Reset bone pose check.
		if skel != null:
			var knee_idx: int = skel.find_bone("LowerLeg.L")
			var rest_rot: Quaternion = skel.get_bone_rest(knee_idx).basis.get_rotation_quaternion()
			skel.set_bone_pose_rotation(knee_idx, rest_rot * Quaternion(Vector3.RIGHT, 0.8))
			pv.call("reset_visual")
			var after_rot: Quaternion = skel.get_bone_pose_rotation(knee_idx)
			_check(after_rot.angle_to(rest_rot) <= 0.0001, "reset_visual failed restoring LowerLeg.L rest pose")

		pv.free()

	# 3. tests/test_pitch_camera.tscn mounted integration check.
	var main_scene := load("res://tests/test_pitch_camera.tscn") as PackedScene
	_check(main_scene != null, "tests/test_pitch_camera.tscn failed to load")
	if main_scene != null:
		var world := main_scene.instantiate() as Node3D
		root.add_child(world)

		var player := world.get_node_or_null("Player") as CharacterBody3D
		_check(player != null, "Missing Player node")
		if player != null:
			_check(player.collision_layer == 2, "Player collision_layer=%d, expected 2" % player.collision_layer)
			_check(player.collision_mask == 1, "Player collision_mask=%d, expected 1" % player.collision_mask)
			_check(player.get_node_or_null("BodyMesh") == null, "Primitive Player/BodyMesh must be removed")
			_check(player.get_node_or_null("FacingMarker") == null, "Primitive Player/FacingMarker must be removed")
			_check(player.get_node_or_null("ChargeBar") != null, "Player/ChargeBar must be preserved")
			var p_col := player.get_node_or_null("CollisionShape3D") as CollisionShape3D
			_check(p_col != null and p_col.shape is CapsuleShape3D, "Player/CollisionShape3D CapsuleShape3D missing")
			if p_col != null and p_col.shape is CapsuleShape3D:
				var cap := p_col.shape as CapsuleShape3D
				_check(absf(cap.height - 1.8) <= 0.001 and absf(cap.radius - 0.35) <= 0.001, "Player capsule altered: h=%.3f r=%.3f" % [cap.height, cap.radius])
			var mounted_pv := player.get_node_or_null("PlayerVisual") as Node3D
			_check(mounted_pv != null, "Player/PlayerVisual missing")
			if mounted_pv != null:
				var m_skel := mounted_pv.call("get_skeleton") as Skeleton3D
				_validate_skeleton(m_skel, "Mounted PlayerVisual")
				_validate_modular_meshes(mounted_pv, m_skel, "Mounted PlayerVisual")
				# Test reset_to_start() cleanly preserves visual rig.
				if m_skel != null:
					var idx: int = m_skel.find_bone("UpperLeg.L")
					var rest_r: Quaternion = m_skel.get_bone_rest(idx).basis.get_rotation_quaternion()
					player.call("reset_to_start")
					mounted_pv.call("reset_visual")
					_check(m_skel.get_bone_pose_rotation(idx).angle_to(rest_r) <= 0.0001, "Mounted reset_visual check failed")

		var ball := world.get_node_or_null("Ball") as RigidBody3D
		_check(ball != null, "Missing Ball node")
		if ball != null:
			_check(ball.collision_layer == 4, "Ball collision_layer=%d, expected 4" % ball.collision_layer)
			_check(ball.collision_mask == 1, "Ball collision_mask=%d, expected 1" % ball.collision_mask)
			_check(ball.position.distance_to(Vector3(2.0, 0.2, 0.0)) <= 0.001, "Ball spawn altered: %s" % ball.position)
			_check(ball.physics_material_override != null and absf(ball.physics_material_override.bounce - 0.6) <= 0.001, "Ball bounce altered")
			_check(ball.physics_material_override != null and absf(ball.physics_material_override.friction - 0.5) <= 0.001, "Ball friction altered")
			_check(ball.get_node_or_null("BallMesh") == null, "Primitive Ball/BallMesh must be removed")
			_check(ball.get_node_or_null("SpinStripePrimary") == null, "Primitive Ball/SpinStripePrimary must be removed")
			_check(ball.get_node_or_null("SpinStripeSecondary") == null, "Primitive Ball/SpinStripeSecondary must be removed")
			_check(ball.get_node_or_null("SpinStripePole") == null, "Primitive Ball/SpinStripePole must be removed")
			var b_col := ball.get_node_or_null("CollisionShape3D") as CollisionShape3D
			_check(b_col != null and b_col.shape is SphereShape3D, "Ball/CollisionShape3D SphereShape3D missing")
			if b_col != null and b_col.shape is SphereShape3D:
				_check(absf((b_col.shape as SphereShape3D).radius - 0.2) <= 0.001, "Ball collision radius altered")
			var bv := ball.get_node_or_null("BallVisual") as Node3D
			_check(bv != null, "Ball/BallVisual missing")
			if bv != null:
				var ball_mi := bv.find_child("Mesh_Ball", true, false) as MeshInstance3D
				_check(ball_mi != null and ball_mi.mesh != null, "BallVisual/Mesh_Ball missing")
				if ball_mi != null and ball_mi.mesh != null:
					var mats: PackedStringArray = []
					for s in range(ball_mi.mesh.get_surface_count()):
						var mat := ball_mi.mesh.surface_get_material(s)
						if mat != null:
							mats.append(mat.resource_name)
					_check("Mat_BallPrimary" in mats, "BallVisual missing Mat_BallPrimary (found %s)" % [mats])
					_check("Mat_BallSecondary" in mats, "BallVisual missing Mat_BallSecondary (found %s)" % [mats])
					var b_box := ball_mi.get_aabb()
					var max_ext: float = maxf(b_box.size.x, maxf(b_box.size.y, b_box.size.z)) * 0.5
					_check(absf(max_ext - 0.20) <= 0.015, "BallVisual radius not 0.20m: %.4f" % max_ext)

		world.free()

	# 4. project.godot main_scene check.
	var main_path: String = str(ProjectSettings.get_setting("application/run/main_scene", ""))
	_check(
		main_path == "res://tests/test_pitch_camera.tscn",
		"project.godot run/main_scene='%s', expected='res://tests/test_pitch_camera.tscn'" % main_path
	)

	# 5. Deleted Phase V1 artifacts check.
	for path in DELETED_V1_FILES:
		_check(not FileAccess.file_exists(path), "Obsolete Phase V1 file still exists: %s" % path)

	if _failures == 0:
		print("ALL PHASE V2 VISUAL VALIDATION CHECKS PASSED.")
		quit(0)
	else:
		print("PHASE V2 VALIDATION FAILED WITH %d ERROR(S)." % _failures)
		quit(1)
