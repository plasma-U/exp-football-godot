extends SceneTree
## Headless Godot 4.8 validation suite for Phase V1 visual assets (Design Step 005).
##
## Run:
##   godot --headless --path . --script res://tests/validate_visual_v1.gd

const PLAYER_GLB_PATH := "res://assets/characters/player/player_modular_mesh.glb"
const BALL_GLB_PATH := "res://assets/props/ball/football.glb"
const VISUAL_SCENE_PATH := "res://tests/test_visual_v1.tscn"

const EXPECTED_PLAYER_MESH_MATS := {
	"Mesh_Body": "Mat_Skin",
	"Mesh_Hair": "Mat_Hair",
	"Mesh_Jersey": "Mat_Jersey",
	"Mesh_Shorts": "Mat_Shorts",
	"Mesh_Socks": "Mat_Socks",
	"Mesh_Boots": "Mat_Boots",
}

const EXPECTED_BALL_MATS := ["Mat_BallPrimary", "Mat_BallSecondary"]

var _failures: int = 0


func _init() -> void:
	print("=== Phase V1 Visual Asset Validation (Godot 4.8) ===")
	_check_assets_src_ignored()
	_validate_player_glb()
	_validate_ball_glb()
	_validate_visual_scene()

	if _failures > 0:
		printerr("FAILED: %d validation error(s) detected." % _failures)
		quit(1)
	else:
		print("ALL PHASE V1 GODOT VALIDATION CHECKS PASSED.")
		quit(0)


func _assert_true(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("[FAIL] %s" % message)
	else:
		print("[PASS] %s" % message)


func _collect_nodes_of_type(root: Node, target_class: String, out: Array[Node]) -> void:
	if root.is_class(target_class):
		out.append(root)
	for child in root.get_children():
		_collect_nodes_of_type(child, target_class, out)


func _compute_world_aabb(meshes: Array[MeshInstance3D]) -> AABB:
	var initialized := false
	var combined := AABB()
	for mi in meshes:
		if mi.mesh == null:
			continue
		var local_box: AABB = mi.mesh.get_aabb()
		var xform: Transform3D = mi.transform
		var p: Node = mi.get_parent()
		while p != null and p is Node3D:
			xform = (p as Node3D).transform * xform
			p = p.get_parent()
		var world_box: AABB = xform * local_box
		if not initialized:
			combined = world_box
			initialized = true
		else:
			combined = combined.merge(world_box)
	return combined


func _check_assets_src_ignored() -> void:
	var gdignore_exists := FileAccess.file_exists("res://assets_src/.gdignore")
	_assert_true(gdignore_exists, "assets_src/.gdignore guard exists")
	var blend_imported := ResourceLoader.exists("res://assets_src/blender/player_modular.blend")
	_assert_true(not blend_imported, "assets_src/.blend is NOT imported as a Godot resource")


func _validate_player_glb() -> void:
	var packed := load(PLAYER_GLB_PATH) as PackedScene
	_assert_true(packed != null, "Loaded player_modular_mesh.glb as PackedScene")
	if packed == null:
		return

	var inst := packed.instantiate()
	var skeletons: Array[Node] = []
	var anim_players: Array[Node] = []
	var mesh_nodes: Array[Node] = []
	_collect_nodes_of_type(inst, "Skeleton3D", skeletons)
	_collect_nodes_of_type(inst, "AnimationPlayer", anim_players)
	_collect_nodes_of_type(inst, "MeshInstance3D", mesh_nodes)

	_assert_true(skeletons.is_empty(), "player_modular_mesh.glb has 0 Skeleton3D nodes (got %d)" % skeletons.size())
	var anim_count := 0
	for ap in anim_players:
		anim_count += (ap as AnimationPlayer).get_animation_list().size()
	_assert_true(anim_count == 0, "player_modular_mesh.glb has 0 animations (got %d)" % anim_count)

	_assert_true(
		mesh_nodes.size() == EXPECTED_PLAYER_MESH_MATS.size(),
		"player_modular_mesh.glb has exactly 6 modular MeshInstance3D nodes (got %d)" % mesh_nodes.size()
	)

	var found_names: Dictionary = {}
	var typed_meshes: Array[MeshInstance3D] = []
	for node in mesh_nodes:
		var mi := node as MeshInstance3D
		typed_meshes.append(mi)
		found_names[mi.name] = mi
		_assert_true(
			EXPECTED_PLAYER_MESH_MATS.has(mi.name),
			"Unexpected player mesh name check passed for %s" % mi.name
		)
		if not EXPECTED_PLAYER_MESH_MATS.has(mi.name):
			continue
		var expected_mat: String = EXPECTED_PLAYER_MESH_MATS[mi.name]
		var mesh := mi.mesh
		_assert_true(mesh != null and mesh.get_surface_count() == 1, "%s has exactly 1 surface" % mi.name)
		if mesh != null and mesh.get_surface_count() >= 1:
			var mat := mesh.surface_get_material(0)
			var mat_name := mat.resource_name if mat != null else "<null>"
			_assert_true(
				mat != null and mat_name == expected_mat,
				"%s material slot is '%s' (expected '%s')" % [mi.name, mat_name, expected_mat]
			)
			var arrays := mesh.surface_get_arrays(0)
			var uv_arr = arrays[Mesh.ARRAY_TEX_UV] if arrays.size() > Mesh.ARRAY_TEX_UV else null
			_assert_true(
				uv_arr != null and uv_arr.size() > 0,
				"%s exposes valid UV array (%d entries)" % [mi.name, uv_arr.size() if uv_arr != null else 0]
			)

	var aabb := _compute_world_aabb(typed_meshes)
	print("Player combined AABB: pos=%s size=%s" % [aabb.position, aabb.size])
	_assert_true(
		absf(aabb.size.y - 1.80) <= 0.02,
		"Player standing height is %.4f m (target 1.80 +/- 0.02 m)" % aabb.size.y
	)
	_assert_true(
		absf(aabb.position.y - 0.0) <= 0.01,
		"Player boot soles min Y is %.4f m (target 0.00 +/- 0.01 m)" % aabb.position.y
	)

	# Modular visibility toggle check.
	if found_names.has("Mesh_Jersey") and found_names.size() == 6:
		var jersey: MeshInstance3D = found_names["Mesh_Jersey"]
		jersey.visible = false
		var others_visible := 0
		for k in found_names.keys():
			if k != "Mesh_Jersey" and (found_names[k] as MeshInstance3D).visible:
				others_visible += 1
		jersey.visible = true
		_assert_true(
			others_visible == 5,
			"Hiding Mesh_Jersey leaves all 5 other modular meshes visible (%d/5)" % others_visible
		)

	inst.free()


func _validate_ball_glb() -> void:
	var packed := load(BALL_GLB_PATH) as PackedScene
	_assert_true(packed != null, "Loaded football.glb as PackedScene")
	if packed == null:
		return

	var inst := packed.instantiate()
	var anim_players: Array[Node] = []
	var mesh_nodes: Array[Node] = []
	_collect_nodes_of_type(inst, "AnimationPlayer", anim_players)
	_collect_nodes_of_type(inst, "MeshInstance3D", mesh_nodes)

	var anim_count := 0
	for ap in anim_players:
		anim_count += (ap as AnimationPlayer).get_animation_list().size()
	_assert_true(anim_count == 0, "football.glb has 0 animations (got %d)" % anim_count)
	_assert_true(mesh_nodes.size() == 1, "football.glb has exactly 1 MeshInstance3D node (got %d)" % mesh_nodes.size())

	if mesh_nodes.size() == 1:
		var mi := mesh_nodes[0] as MeshInstance3D
		_assert_true(mi.name == "Mesh_Ball", "Ball mesh node named 'Mesh_Ball' (got '%s')" % mi.name)
		var mesh := mi.mesh
		var surf_count := mesh.get_surface_count() if mesh != null else 0
		_assert_true(surf_count == 2, "Mesh_Ball has 2 surfaces (got %d)" % surf_count)
		var found_mats: Array[String] = []
		for s_idx in range(surf_count):
			var mat := mesh.surface_get_material(s_idx)
			var mname := mat.resource_name if mat != null else "<null>"
			found_mats.append(mname)
			var arrays := mesh.surface_get_arrays(s_idx)
			var uv_arr = arrays[Mesh.ARRAY_TEX_UV] if arrays.size() > Mesh.ARRAY_TEX_UV else null
			_assert_true(
				uv_arr != null and uv_arr.size() > 0,
				"Mesh_Ball surface %d (%s) exposes valid UV array (%d entries)" % [s_idx, mname, uv_arr.size() if uv_arr != null else 0]
			)
		found_mats.sort()
		var expected_sorted := EXPECTED_BALL_MATS.duplicate()
		expected_sorted.sort()
		_assert_true(
			found_mats == expected_sorted,
			"Mesh_Ball material slots match %s (got %s)" % [expected_sorted, found_mats]
		)
		var typed_ball: Array[MeshInstance3D] = [mi]
		var aabb := _compute_world_aabb(typed_ball)
		print("Football AABB: pos=%s size=%s" % [aabb.position, aabb.size])
		_assert_true(
			absf(aabb.size.x - 0.40) <= 0.02 and absf(aabb.size.y - 0.40) <= 0.02 and absf(aabb.size.z - 0.40) <= 0.02,
			"Football AABB span is (%.4f, %.4f, %.4f) m (target 0.40 +/- 0.02 m)" % [aabb.size.x, aabb.size.y, aabb.size.z]
		)
		_assert_true(
			absf(aabb.get_center().length()) <= 0.01,
			"Football geometric center is at origin %s" % aabb.get_center()
		)

	inst.free()


func _validate_visual_scene() -> void:
	var packed := load(VISUAL_SCENE_PATH) as PackedScene
	_assert_true(packed != null, "Loaded tests/test_visual_v1.tscn as PackedScene")
	if packed == null:
		return
	var scene := packed.instantiate()
	var cam := scene.get_node_or_null("BroadcastCamera") as Camera3D
	_assert_true(cam != null, "BroadcastCamera exists in test_visual_v1.tscn")
	if cam != null:
		_assert_true(absf(cam.fov - 42.0) <= 0.01, "BroadcastCamera fov is %.2f (expected 42.0)" % cam.fov)
		_assert_true(
			cam.position.distance_to(Vector3(0.0, 26.0, 38.0)) <= 0.01,
			"BroadcastCamera position is %s (expected (0, 26, 38))" % cam.position
		)
		var cam_forward := -cam.transform.basis.z.normalized()
		var expected_dir := (Vector3.ZERO - cam.position).normalized()
		_assert_true(
			cam_forward.dot(expected_dir) > 0.999,
			"BroadcastCamera faces origin (dot=%.6f, forward=%s)" % [cam_forward.dot(expected_dir), cam_forward]
		)
	var player_node := scene.get_node_or_null("PlayerModularMesh")
	var ball_node := scene.get_node_or_null("Football") as Node3D
	_assert_true(player_node != null, "PlayerModularMesh mounted in test_visual_v1.tscn")
	_assert_true(ball_node != null and absf(ball_node.position.y - 0.20) <= 0.001, "Football rests at Y = 0.20 m")
	scene.free()
