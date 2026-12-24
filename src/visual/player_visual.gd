extends Node3D
class_name PlayerVisual

## Modular footballer visual wrapper for player_rig.glb (Phase V2, Step 003).
## Rotates ModelRoot by +90 deg around +Y so glTF +Z forward aligns with
## Player local +X (.L -> -Z, .R -> +Z, boot soles at Y = 0.0, height 1.80 m).

const EXPECTED_PARTS: PackedStringArray = [
	"Mesh_Body",
	"Mesh_Hair",
	"Mesh_Jersey",
	"Mesh_Shorts",
	"Mesh_Socks",
	"Mesh_Boots",
]

@onready var model_root: Node3D = $ModelRoot

var _skeleton: Skeleton3D = null
var _parts: Dictionary = {}
var _cached: bool = false


func _ready() -> void:
	_ensure_cached()


func _ensure_cached() -> void:
	if _cached:
		return
	_cached = true
	if model_root == null:
		model_root = get_node_or_null("ModelRoot") as Node3D
	if model_root == null:
		return
	_skeleton = _find_skeleton(model_root)
	_parts.clear()
	for part_name in EXPECTED_PARTS:
		var found := model_root.find_child(part_name, true, false) as MeshInstance3D
		if found != null:
			_parts[part_name] = found


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var skel := _find_skeleton(child)
		if skel != null:
			return skel
	return null


func get_skeleton() -> Skeleton3D:
	_ensure_cached()
	return _skeleton


func get_part_mesh(part_name: String) -> MeshInstance3D:
	_ensure_cached()
	if _parts.has(part_name):
		return _parts[part_name] as MeshInstance3D
	if model_root != null:
		var found := model_root.find_child(part_name, true, false) as MeshInstance3D
		if found != null:
			_parts[part_name] = found
			return found
	return null


func set_part_visible(part_name: String, is_visible: bool) -> void:
	var part := get_part_mesh(part_name)
	if part != null:
		part.visible = is_visible


func swap_part_mesh(part_name: String, new_mesh: Mesh) -> void:
	var part := get_part_mesh(part_name)
	if part == null:
		return
	part.mesh = new_mesh


func reset_visual() -> void:
	_ensure_cached()
	if _skeleton != null:
		_skeleton.reset_bone_poses()
