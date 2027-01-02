extends Node3D
class_name GoalkeeperVisual

## Modular 1.88 m goalkeeper visual wrapper for goalkeeper_rig.glb (Stage 1–2, GK-1/GK-2).
## Rotates ModelRoot by +90 deg around +Y so glTF +Z forward aligns with
## local +X (.L -> -Z, .R -> +Z, boot soles at Y = 0.0, height 1.88 m).
## Loads separate animation-only .glb clips into &"gk_locomotion" (including shared
## player Jog/Sprint remapped onto the GK skeleton) and &"gk_actions" (with runtime
## sagittal-plane mirrored *_L variants) driven via AnimationTree + procedural hand reach.

const EXPECTED_PARTS: PackedStringArray = [
	"Mesh_Body",
	"Mesh_Hair",
	"Mesh_Jersey",
	"Mesh_Shorts",
	"Mesh_Socks",
	"Mesh_Boots",
	"Mesh_Gloves",
]

const GK_LOCOMOTION_LIB: StringName = &"gk_locomotion"
const GK_ACTIONS_LIB: StringName = &"gk_actions"

const STATE_READY_IDLE: StringName = &"GK_ReadyIdle"
const STATE_SIDE_SHUFFLE: StringName = &"GK_SideShuffle"
const STATE_HOLD_IDLE: StringName = &"GK_HoldIdle"
const STATE_JOG: StringName = &"Jog"
const STATE_SPRINT: StringName = &"Sprint"

const ACTION_DIVE_LOW: StringName = &"GK_DiveLow"
const ACTION_DIVE_HIGH: StringName = &"GK_DiveHigh"
const ACTION_CATCH_STAND: StringName = &"GK_CatchStand"
const ACTION_THROW_PASS: StringName = &"GK_ThrowPass"
const ACTION_DROP_KICK: StringName = &"GK_DropKick"
const ACTION_PUNCH_CLEAR: StringName = &"GK_PunchClear"
const ACTION_RECOVER_GETUP: StringName = &"GK_RecoverGetup"
const ACTION_SMOTHER_LOW: StringName = &"GK_SmotherLow"

const LOCOMOTION_CLIP_PATHS: Dictionary = {
	"GK_ReadyIdle": "res://assets/characters/goalkeeper/animations/gk_ready_idle.glb",
	"GK_SideShuffle": "res://assets/characters/goalkeeper/animations/gk_side_shuffle.glb",
	"GK_HoldIdle": "res://assets/characters/goalkeeper/animations/gk_hold_idle.glb",
	"Jog": "res://assets/characters/player/animations/jog.glb",
	"Sprint": "res://assets/characters/player/animations/sprint.glb",
}

const ACTION_CLIP_PATHS: Dictionary = {
	"GK_DiveLow": "res://assets/characters/goalkeeper/animations/gk_dive_low.glb",
	"GK_DiveHigh": "res://assets/characters/goalkeeper/animations/gk_dive_high.glb",
	"GK_CatchStand": "res://assets/characters/goalkeeper/animations/gk_catch_stand.glb",
	"GK_ThrowPass": "res://assets/characters/goalkeeper/animations/gk_throw_pass.glb",
	"GK_DropKick": "res://assets/characters/goalkeeper/animations/gk_drop_kick.glb",
	"GK_PunchClear": "res://assets/characters/goalkeeper/animations/gk_punch_clear.glb",
	"GK_RecoverGetup": "res://assets/characters/goalkeeper/animations/gk_recover_getup.glb",
	"GK_SmotherLow": "res://assets/characters/goalkeeper/animations/gk_smother_low.glb",
}

const MIRRORED_ACTION_NAMES: Array[StringName] = [
	ACTION_DIVE_LOW,
	ACTION_DIVE_HIGH,
	ACTION_THROW_PASS,
	ACTION_DROP_KICK,
	ACTION_PUNCH_CLEAR,
]

const ONESHOT_INPUT_ORDER: Array[StringName] = [
	&"GK_DiveLow",
	&"GK_DiveLow_L",
	&"GK_DiveHigh",
	&"GK_DiveHigh_L",
	&"GK_CatchStand",
	&"GK_ThrowPass",
	&"GK_ThrowPass_L",
	&"GK_DropKick",
	&"GK_DropKick_L",
	&"GK_PunchClear",
	&"GK_PunchClear_L",
	&"GK_RecoverGetup",
	&"GK_SmotherLow",
]

const SM_STATES: Array[StringName] = [
	STATE_READY_IDLE,
	STATE_SIDE_SHUFFLE,
	STATE_HOLD_IDLE,
	STATE_JOG,
	STATE_SPRINT,
]

const SIDE_LEFT: StringName = &"L"
const SIDE_RIGHT: StringName = &"R"

const XFADE_TIME: float = 0.08
const ACTION_FADE_IN: float = 0.03
const ACTION_FADE_OUT: float = 0.07
const KIT_MATERIAL_BUILDER := preload("res://src/visual/kit_material_builder.gd")
const TIME_SCALE_MIN: float = 0.60
const TIME_SCALE_MAX: float = 1.45
const TIME_SCALE_SMOOTH_RATE: float = 14.0

const NOMINAL_SHUFFLE_SPEED: float = 2.8
const NOMINAL_JOG_SPEED: float = 5.0
const NOMINAL_SPRINT_SPEED: float = 7.4
const MIN_MOVE_SPEED: float = 0.20
const RUSH_JOG_THRESHOLD: float = 2.4
const RUSH_SPRINT_THRESHOLD: float = 5.8

const REACH_MAX_DIVE_RAD: float = 0.34906585 # 20 deg
const REACH_MAX_CATCH_RAD: float = 0.22689280 # 13 deg
const REACH_PEAK_DIVE: float = 0.80
const REACH_PEAK_CATCH: float = 0.65

const BALL_HOLD_FORWARD_NUDGE: float = 0.11
const BALL_HOLD_FALLBACK_FORWARD: float = 0.42
const BALL_HOLD_FALLBACK_HEIGHT: float = 1.15
const DEFAULT_BALL_RADIUS: float = 0.20
const SOLE_FOOT_OFFSET_Y: float = 0.086
const SOLE_TOE_OFFSET_Y: float = 0.025
const SOLE_GUARD_TRIGGER_Y: float = -0.010
const SOLE_GUARD_MAX_LIFT: float = 0.500

const SM_PLAYBACK_PARAM: StringName = &"parameters/StateMachine/playback"
const TIME_SCALE_PARAM: StringName = &"parameters/TimeScale/scale"
const ACTION_SCALE_PARAM: StringName = &"parameters/ActionTimeScale/scale"
const ACTION_ONESHOT_REQ_PARAM: StringName = &"parameters/ActionOneShot/request"
const ACTION_ONESHOT_ACTIVE_PARAM: StringName = &"parameters/ActionOneShot/active"

@export var use_custom_kit: bool = false
@export var kit_jersey_color: Color = Color(0.90, 0.94, 0.14, 1.0)
@export var kit_shorts_color: Color = Color(0.12, 0.13, 0.16, 1.0)
@export var kit_socks_color: Color = Color(0.88, 0.92, 0.14, 1.0)
@export var kit_gloves_color: Color = Color(0.48, 0.98, 0.28, 1.0)
@export var kit_boots_color: Color = Color(-1.0, 0.0, 0.0, 0.0)

@onready var model_root: Node3D = $ModelRoot

var _skeleton: Skeleton3D = null
var _anim_player: AnimationPlayer = null
var _anim_tree: AnimationTree = null
var _sm_playback: AnimationNodeStateMachinePlayback = null
var _action_anim_node: AnimationNodeAnimation = null
var _last_sent_time_scale: float = -999.0
var _offscreen_anim_accum: float = 0.0
var _parts: Dictionary = {}
var _cached: bool = false
var _anim_initialized: bool = false

var _hand_l_idx: int = -1
var _hand_r_idx: int = -1
var _upper_arm_l_idx: int = -1
var _upper_arm_r_idx: int = -1
var _lower_arm_l_idx: int = -1
var _lower_arm_r_idx: int = -1
var _hips_bone_idx: int = -1
var _foot_l_idx: int = -1
var _foot_r_idx: int = -1
var _toe_l_idx: int = -1
var _toe_r_idx: int = -1

var _bound_actor: Node = null
var _bound_ball: Node = null
var _ball_radius: float = DEFAULT_BALL_RADIUS

var _current_state: StringName = STATE_READY_IDLE
var _last_time_scale: float = 1.0
var _active_action_name: StringName = &""
var _active_action_foot: StringName = &""
var _action_fire_pending: bool = false
var _last_dive_action: StringName = &""
var _suppress_recover: bool = false

var _hand_reach_active: bool = false
var _hand_reach_elapsed: float = 0.0
var _hand_reach_attack: float = 0.10
var _hand_reach_hold: float = 0.24
var _hand_reach_release: float = 0.22
var _hand_reach_peak: float = REACH_PEAK_DIVE
var _hand_reach_max_rad: float = REACH_MAX_DIVE_RAD
var _hand_reach_weight: float = 0.0
var _save_target_world: Vector3 = Vector3.ZERO
var _has_save_target: bool = false
var _pose_smoother := PoseSmoother.new()
var _last_frame_delta: float = 0.0


func _ready() -> void:
	_ensure_cached()
	_offscreen_anim_accum = float(abs(get_instance_id()) % 5) * 0.003
	if use_custom_kit:
		apply_gk_kit_colors(
			kit_jersey_color,
			kit_shorts_color,
			kit_socks_color,
			kit_gloves_color,
			kit_boots_color,
		)
	var body_part := get_part_mesh("Mesh_Body")
	if body_part != null and body_part.material_override == null:
		body_part.material_override = KIT_MATERIAL_BUILDER.make_for_part("Mesh_Body", Color(0.82, 0.63, 0.50, 1.0), 1)
	var hair_part := get_part_mesh("Mesh_Hair")
	if hair_part != null and hair_part.material_override == null:
		hair_part.material_override = KIT_MATERIAL_BUILDER.make_for_part("Mesh_Hair", Color(0.14, 0.10, 0.08, 1.0))
	var boots_part := get_part_mesh("Mesh_Boots")
	if boots_part != null and boots_part.material_override == null:
		boots_part.material_override = KIT_MATERIAL_BUILDER.make_for_part("Mesh_Boots", Color(0.12, 0.72, 0.88, 1.0))
	_ensure_animation_setup()
	_bind_parent_actor()
	_try_bind_ball()


func _exit_tree() -> void:
	_disconnect_parent_actor()
	_disconnect_ball_signals(_bound_ball)
	_bound_ball = null


func _process(delta: float) -> void:
	if not _anim_initialized:
		return
	var ball_dist_sq: float = INF
	if _bound_ball != null and is_instance_valid(_bound_ball) and _bound_ball is Node3D:
		var bp: Vector3 = (_bound_ball as Node3D).global_position
		var dx: float = bp.x - global_position.x
		var dz: float = bp.z - global_position.z
		ball_dist_sq = dx * dx + dz * dz
	var is_tier0: bool = _hand_reach_active or _active_action_name != &"" or _action_fire_pending or ball_dist_sq <= 18.0 * 18.0
	var tier_interval: float = 0.0
	if not is_tier0:
		var vp := get_viewport()
		var cam := vp.get_camera_3d() if vp != null else null
		if cam == null or cam.is_position_in_frustum(global_position + Vector3(0.0, 0.9, 0.0)):
			tier_interval = 0.0165
		elif ball_dist_sq <= 22.0 * 22.0:
			tier_interval = 0.0165
		else:
			tier_interval = 0.10
	var step_dt: float
	if tier_interval > 0.0:
		_offscreen_anim_accum += delta
		if _offscreen_anim_accum < tier_interval:
			return
		step_dt = _offscreen_anim_accum
		_offscreen_anim_accum = 0.0
	else:
		step_dt = delta + _offscreen_anim_accum
		_offscreen_anim_accum = 0.0
		_sync_action_state()
		_advance_hand_reach(step_dt)
	_last_frame_delta = maxf(0.0, step_dt)
	var parent_node := get_parent() as Node3D
	if parent_node == null:
		if _anim_tree != null:
			_anim_tree.advance(step_dt)
		return
	var horiz_vel := Vector3.ZERO
	if parent_node.has_method("get_locomotion_velocity"):
		var raw_vel: Variant = parent_node.call("get_locomotion_velocity")
		if raw_vel is Vector3:
			horiz_vel = raw_vel as Vector3
	elif parent_node is CharacterBody3D:
		var cv: Vector3 = (parent_node as CharacterBody3D).velocity
		horiz_vel = Vector3(cv.x, 0.0, cv.z)

	var state_name: StringName = &""
	if parent_node.has_method("get_gk_state_name"):
		var raw_state: Variant = parent_node.call("get_gk_state_name")
		if raw_state is StringName:
			state_name = raw_state as StringName
		elif raw_state is String:
			state_name = StringName(raw_state as String)

	var facing_fwd: Vector3 = _get_facing_direction()
	update_locomotion(horiz_vel, state_name, facing_fwd, step_dt)
	if _anim_tree != null:
		_anim_tree.advance(step_dt)


func _ensure_cached() -> void:
	if _cached:
		return
	_cached = true
	if model_root == null:
		model_root = get_node_or_null("ModelRoot") as Node3D
	_anim_player = get_node_or_null("AnimationPlayer") as AnimationPlayer
	_anim_tree = get_node_or_null("AnimationTree") as AnimationTree
	if model_root == null:
		return
	_skeleton = _find_skeleton(model_root)
	if _skeleton != null:
		_hand_l_idx = _skeleton.find_bone("Hand.L")
		_hand_r_idx = _skeleton.find_bone("Hand.R")
		_upper_arm_l_idx = _skeleton.find_bone("UpperArm.L")
		_upper_arm_r_idx = _skeleton.find_bone("UpperArm.R")
		_lower_arm_l_idx = _skeleton.find_bone("LowerArm.L")
		_lower_arm_r_idx = _skeleton.find_bone("LowerArm.R")
		_hips_bone_idx = _skeleton.find_bone("Hips")
		_foot_l_idx = _skeleton.find_bone("Foot.L")
		_foot_r_idx = _skeleton.find_bone("Foot.R")
		_toe_l_idx = _skeleton.find_bone("Toe.L")
		_toe_r_idx = _skeleton.find_bone("Toe.R")
	_parts.clear()
	for part_name in EXPECTED_PARTS:
		var found := model_root.find_child(part_name, true, false) as MeshInstance3D
		if found != null:
			_parts[part_name] = found


func _ensure_animation_setup() -> void:
	if _anim_initialized:
		return
	_ensure_cached()
	if _skeleton == null:
		return

	if _anim_player == null:
		_anim_player = get_node_or_null("AnimationPlayer") as AnimationPlayer
	if _anim_player == null:
		_anim_player = AnimationPlayer.new()
		_anim_player.name = "AnimationPlayer"
		add_child(_anim_player)
	_anim_player.root_node = _anim_player.get_path_to(self)

	if _anim_tree == null:
		_anim_tree = get_node_or_null("AnimationTree") as AnimationTree
	if _anim_tree == null:
		_anim_tree = AnimationTree.new()
		_anim_tree.name = "AnimationTree"
		add_child(_anim_tree)
	_anim_tree.active = false
	_anim_tree.root_node = _anim_tree.get_path_to(self)
	_anim_tree.anim_player = _anim_tree.get_path_to(_anim_player)

	var skel_rel: String = String(get_path_to(_skeleton))

	var loco_lib := AnimationLibrary.new()
	for clip_key_var: Variant in LOCOMOTION_CLIP_PATHS.keys():
		var clip_key: String = clip_key_var as String
		var res_path: String = LOCOMOTION_CLIP_PATHS[clip_key] as String
		var remapped := _load_and_remap_clip(res_path, skel_rel, Animation.LOOP_LINEAR)
		if remapped != null:
			loco_lib.add_animation(StringName(clip_key), remapped)
	if _anim_player.has_animation_library(GK_LOCOMOTION_LIB):
		_anim_player.remove_animation_library(GK_LOCOMOTION_LIB)
	_anim_player.add_animation_library(GK_LOCOMOTION_LIB, loco_lib)

	var actions_lib := AnimationLibrary.new()
	for action_key_var: Variant in ACTION_CLIP_PATHS.keys():
		var action_key: String = action_key_var as String
		var res_path: String = ACTION_CLIP_PATHS[action_key] as String
		var action_clip := _load_and_remap_clip(res_path, skel_rel, Animation.LOOP_NONE)
		if action_clip != null:
			var action_sn := StringName(action_key)
			actions_lib.add_animation(action_sn, action_clip)
			if MIRRORED_ACTION_NAMES.has(action_sn):
				var mirrored := _create_mirrored_clip(action_clip, skel_rel)
				if mirrored != null:
					actions_lib.add_animation(StringName(action_key + "_L"), mirrored)
	if _anim_player.has_animation_library(GK_ACTIONS_LIB):
		_anim_player.remove_animation_library(GK_ACTIONS_LIB)
	_anim_player.add_animation_library(GK_ACTIONS_LIB, actions_lib)

	_anim_tree.tree_root = _build_blend_tree()
	_anim_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_anim_tree.anim_player = NodePath("")
	_anim_tree.anim_player = _anim_tree.get_path_to(_anim_player)
	_anim_tree.active = true
	if not _anim_tree.mixer_applied.is_connected(_on_mixer_applied):
		_anim_tree.mixer_applied.connect(_on_mixer_applied)

	_sm_playback = _anim_tree.get(SM_PLAYBACK_PARAM) as AnimationNodeStateMachinePlayback
	if _sm_playback != null:
		_sm_playback.start(STATE_READY_IDLE)
	_anim_tree.set(TIME_SCALE_PARAM, 1.0)
	_anim_tree.set(ACTION_SCALE_PARAM, 1.0)
	_anim_tree.advance(0.0)

	_current_state = STATE_READY_IDLE
	_last_time_scale = 1.0
	_last_sent_time_scale = 1.0
	_offscreen_anim_accum = 0.0
	_active_action_name = &""
	_active_action_foot = &""
	_action_fire_pending = false
	_last_dive_action = &""
	_suppress_recover = false
	_anim_initialized = true


func _build_blend_tree() -> AnimationNodeBlendTree:
	var sm := AnimationNodeStateMachine.new()
	for state_name in SM_STATES:
		var anim_node := AnimationNodeAnimation.new()
		anim_node.animation = StringName(String(GK_LOCOMOTION_LIB) + "/" + String(state_name))
		sm.add_node(state_name, anim_node)

	var start_trans := AnimationNodeStateMachineTransition.new()
	start_trans.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_AUTO
	sm.add_transition(&"Start", STATE_READY_IDLE, start_trans)

	for from_state in SM_STATES:
		for to_state in SM_STATES:
			if from_state == to_state:
				continue
			var trans := AnimationNodeStateMachineTransition.new()
			trans.xfade_time = XFADE_TIME
			trans.switch_mode = AnimationNodeStateMachineTransition.SWITCH_MODE_IMMEDIATE
			sm.add_transition(from_state, to_state, trans)

	var time_scale := AnimationNodeTimeScale.new()

	_action_anim_node = AnimationNodeAnimation.new()
	_action_anim_node.animation = StringName(String(GK_ACTIONS_LIB) + "/" + String(ACTION_DIVE_LOW))
	var action_scale := AnimationNodeTimeScale.new()
	var action_oneshot := AnimationNodeOneShot.new()
	action_oneshot.fadein_time = ACTION_FADE_IN
	action_oneshot.fadeout_time = ACTION_FADE_OUT
	action_oneshot.mix_mode = AnimationNodeOneShot.MIX_MODE_BLEND
	action_oneshot.autorestart = false

	var bt := AnimationNodeBlendTree.new()
	bt.add_node(&"StateMachine", sm, Vector2(-560, -60))
	bt.add_node(&"TimeScale", time_scale, Vector2(-340, -60))
	bt.add_node(&"ActionAnim", _action_anim_node, Vector2(-280, 320))
	bt.add_node(&"ActionTimeScale", action_scale, Vector2(-60, 320))
	bt.add_node(&"ActionOneShot", action_oneshot, Vector2(180, 80))

	bt.connect_node(&"TimeScale", 0, &"StateMachine")
	bt.connect_node(&"ActionTimeScale", 0, &"ActionAnim")
	bt.connect_node(&"ActionOneShot", 0, &"TimeScale")
	bt.connect_node(&"ActionOneShot", 1, &"ActionTimeScale")
	bt.connect_node(&"output", 0, &"ActionOneShot")
	return bt


func _load_and_remap_clip(
	res_path: String,
	skel_rel: String,
	loop_mode: Animation.LoopMode = Animation.LOOP_LINEAR,
) -> Animation:
	var packed := load(res_path) as PackedScene
	if packed == null:
		push_error("GoalkeeperVisual: failed to load animation GLB: " + res_path)
		return null
	var inst := packed.instantiate()
	var src_ap := inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if src_ap == null:
		inst.free()
		push_error("GoalkeeperVisual: missing AnimationPlayer in " + res_path)
		return null
	var anim_list: PackedStringArray = src_ap.get_animation_list()
	if anim_list.is_empty():
		inst.free()
		push_error("GoalkeeperVisual: no animation found in " + res_path)
		return null
	var src_anim := src_ap.get_animation(anim_list[0])
	if src_anim == null:
		inst.free()
		return null

	var dst := Animation.new()
	dst.length = src_anim.length
	dst.loop_mode = loop_mode
	dst.step = src_anim.step

	for ti in src_anim.get_track_count():
		var ttype: Animation.TrackType = src_anim.track_get_type(ti)
		if ttype != Animation.TYPE_POSITION_3D and ttype != Animation.TYPE_ROTATION_3D and ttype != Animation.TYPE_SCALE_3D:
			continue
		var src_path: String = String(src_anim.track_get_path(ti))
		var bone_token: String = src_path.get_slice(":", 1) if src_path.contains(":") else src_path.get_file()
		var resolved_bone: String = _resolve_skeleton_bone_name(bone_token)
		if resolved_bone.is_empty():
			continue
		var ni: int = dst.add_track(ttype)
		dst.track_set_path(ni, NodePath(skel_rel + ":" + resolved_bone))
		dst.track_set_interpolation_type(ni, src_anim.track_get_interpolation_type(ti))
		for ki in src_anim.track_get_key_count(ti):
			dst.track_insert_key(ni, src_anim.track_get_key_time(ti, ki), src_anim.track_get_key_value(ti, ki))

	_apply_cubic_interpolation(dst)
	inst.free()
	return dst


func _apply_cubic_interpolation(anim: Animation) -> void:
	if anim == null:
		return
	for ti in anim.get_track_count():
		var ttype: Animation.TrackType = anim.track_get_type(ti)
		if ttype == Animation.TYPE_ROTATION_3D or ttype == Animation.TYPE_POSITION_3D:
			anim.track_set_interpolation_type(ti, Animation.INTERPOLATION_LINEAR)


func _mirror_bone_name(bone_name: String) -> String:
	if bone_name.ends_with(".L"):
		return bone_name.substr(0, bone_name.length() - 2) + ".R"
	if bone_name.ends_with(".R"):
		return bone_name.substr(0, bone_name.length() - 2) + ".L"
	return bone_name


func _create_mirrored_clip(src_anim: Animation, skel_rel: String) -> Animation:
	if _skeleton == null or src_anim == null:
		return null
	var bone_count: int = _skeleton.get_bone_count()
	if bone_count <= 0:
		return null

	# Reflection across the glTF sagittal YZ plane (+X <-> -X).
	var m_sym := Basis(Vector3(-1.0, 0.0, 0.0), Vector3(0.0, 1.0, 0.0), Vector3(0.0, 0.0, 1.0))

	var rest_local: Array[Transform3D] = []
	var rest_global: Array[Transform3D] = []
	var parent_indices: Array[int] = []
	var paired_src: Array[int] = []
	rest_local.resize(bone_count)
	rest_global.resize(bone_count)
	parent_indices.resize(bone_count)
	paired_src.resize(bone_count)
	for b in bone_count:
		rest_local[b] = _skeleton.get_bone_rest(b)
		rest_global[b] = _skeleton.get_bone_global_rest(b)
		parent_indices[b] = _skeleton.get_bone_parent(b)
		var m_idx: int = _skeleton.find_bone(_mirror_bone_name(_skeleton.get_bone_name(b)))
		paired_src[b] = m_idx if m_idx >= 0 else b

	var bone_depth: Array[int] = []
	bone_depth.resize(bone_count)
	var bone_order: Array[int] = []
	bone_order.resize(bone_count)
	for b in bone_count:
		var d: int = 0
		var p: int = parent_indices[b]
		while p >= 0:
			d += 1
			p = parent_indices[p]
		bone_depth[b] = d
		bone_order[b] = b
	bone_order.sort_custom(func(a: int, b: int) -> bool: return bone_depth[a] < bone_depth[b])

	var rot_tracks: Dictionary = {}
	var pos_tracks: Dictionary = {}
	var scale_tracks: Dictionary = {}
	var key_times: Array[float] = []
	for ti in src_anim.get_track_count():
		var ttype: Animation.TrackType = src_anim.track_get_type(ti)
		var tp: String = String(src_anim.track_get_path(ti))
		var bone_name: String = tp.get_slice(":", 1) if tp.contains(":") else tp.get_file()
		var b_idx: int = _skeleton.find_bone(bone_name)
		if b_idx < 0:
			continue
		if ttype == Animation.TYPE_ROTATION_3D:
			rot_tracks[b_idx] = ti
		elif ttype == Animation.TYPE_POSITION_3D:
			pos_tracks[b_idx] = ti
		elif ttype == Animation.TYPE_SCALE_3D:
			scale_tracks[b_idx] = ti
		for ki in src_anim.track_get_key_count(ti):
			key_times.append(src_anim.track_get_key_time(ti, ki))
	key_times.sort()
	var unique_times: Array[float] = []
	for kt in key_times:
		if unique_times.is_empty() or absf(kt - unique_times[unique_times.size() - 1]) > 0.00001:
			unique_times.append(kt)
	if unique_times.is_empty():
		unique_times.append(0.0)

	var dst := Animation.new()
	dst.length = src_anim.length
	dst.loop_mode = Animation.LOOP_NONE
	dst.step = src_anim.step

	var dst_rot_tracks: Dictionary = {}
	var dst_pos_tracks: Dictionary = {}
	var dst_scale_tracks: Dictionary = {}
	for b in bone_order:
		var sb: int = paired_src[b]
		var track_path := NodePath(skel_rel + ":" + _skeleton.get_bone_name(b))
		if rot_tracks.has(sb):
			var ri: int = dst.add_track(Animation.TYPE_ROTATION_3D)
			dst.track_set_path(ri, track_path)
			dst.track_set_interpolation_type(ri, src_anim.track_get_interpolation_type(int(rot_tracks[sb])))
			dst_rot_tracks[b] = ri
		if pos_tracks.has(sb):
			var pi: int = dst.add_track(Animation.TYPE_POSITION_3D)
			dst.track_set_path(pi, track_path)
			dst.track_set_interpolation_type(pi, src_anim.track_get_interpolation_type(int(pos_tracks[sb])))
			dst_pos_tracks[b] = pi
		if scale_tracks.has(sb):
			var si: int = dst.add_track(Animation.TYPE_SCALE_3D)
			dst.track_set_path(si, track_path)
			dst.track_set_interpolation_type(si, src_anim.track_get_interpolation_type(int(scale_tracks[sb])))
			dst_scale_tracks[b] = si

	var g_src: Array[Transform3D] = []
	var g_dst: Array[Transform3D] = []
	var prev_q: Array[Quaternion] = []
	var has_prev_q: Array[bool] = []
	g_src.resize(bone_count)
	g_dst.resize(bone_count)
	prev_q.resize(bone_count)
	has_prev_q.resize(bone_count)
	has_prev_q.fill(false)

	for t in unique_times:
		for b in bone_order:
			var p: int = parent_indices[b]
			var q_src: Quaternion = rest_local[b].basis.get_rotation_quaternion().normalized()
			if rot_tracks.has(b):
				q_src = src_anim.rotation_track_interpolate(int(rot_tracks[b]), t).normalized()
			var p_src: Vector3 = rest_local[b].origin
			if pos_tracks.has(b):
				p_src = src_anim.position_track_interpolate(int(pos_tracks[b]), t)
			if p >= 0:
				g_src[b] = Transform3D((g_src[p].basis * Basis(q_src)).orthonormalized(), g_src[p] * p_src)
			else:
				g_src[b] = Transform3D(Basis(q_src).orthonormalized(), p_src)

		for b in bone_order:
			var p: int = parent_indices[b]
			var sb: int = paired_src[b]
			var d_world_src: Basis = g_src[sb].basis * rest_global[sb].basis.inverse()
			var d_world_dst: Basis = m_sym * d_world_src * m_sym
			var dst_global_basis: Basis = (d_world_dst * rest_global[b].basis).orthonormalized()

			var local_pos_dst: Vector3 = rest_local[b].origin
			var dst_global_origin: Vector3 = g_dst[p] * local_pos_dst if p >= 0 else local_pos_dst
			if pos_tracks.has(sb):
				var delta_src: Vector3 = g_src[sb].origin - rest_global[sb].origin
				dst_global_origin = rest_global[b].origin + Vector3(-delta_src.x, delta_src.y, delta_src.z)
				local_pos_dst = g_dst[p].affine_inverse() * dst_global_origin if p >= 0 else dst_global_origin
			g_dst[b] = Transform3D(dst_global_basis, dst_global_origin)

			var parent_basis: Basis = g_dst[p].basis if p >= 0 else Basis.IDENTITY
			var local_rot_dst: Quaternion = (parent_basis.inverse() * dst_global_basis).orthonormalized().get_rotation_quaternion().normalized()
			if has_prev_q[b] and prev_q[b].dot(local_rot_dst) < 0.0:
				local_rot_dst = -local_rot_dst
			prev_q[b] = local_rot_dst
			has_prev_q[b] = true

			if dst_rot_tracks.has(b):
				dst.rotation_track_insert_key(int(dst_rot_tracks[b]), t, local_rot_dst)
			if dst_pos_tracks.has(b):
				dst.position_track_insert_key(int(dst_pos_tracks[b]), t, local_pos_dst)
			if dst_scale_tracks.has(b):
				dst.scale_track_insert_key(int(dst_scale_tracks[b]), t, src_anim.scale_track_interpolate(int(scale_tracks[sb]), t))

	_apply_cubic_interpolation(dst)
	return dst


func _resolve_skeleton_bone_name(raw_name: String) -> String:
	if _skeleton == null:
		return ""
	if _skeleton.find_bone(raw_name) != -1:
		return raw_name
	var dotted: String = raw_name
	if dotted.ends_with("_L"):
		dotted = dotted.substr(0, dotted.length() - 2) + ".L"
	elif dotted.ends_with("_R"):
		dotted = dotted.substr(0, dotted.length() - 2) + ".R"
	if _skeleton.find_bone(dotted) != -1:
		return dotted
	return ""


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var skel := _find_skeleton(child)
		if skel != null:
			return skel
	return null


func _bind_parent_actor() -> void:
	var parent_node := get_parent()
	if parent_node == _bound_actor:
		return
	_disconnect_parent_actor()
	_bound_actor = parent_node
	if _bound_actor == null:
		return
	if _bound_actor.has_signal(&"gk_dive_started") and not _bound_actor.is_connected(&"gk_dive_started", _on_gk_dive_started):
		_bound_actor.connect(&"gk_dive_started", _on_gk_dive_started)
	if _bound_actor.has_signal(&"gk_catch_started") and not _bound_actor.is_connected(&"gk_catch_started", _on_gk_catch_started):
		_bound_actor.connect(&"gk_catch_started", _on_gk_catch_started)
	if _bound_actor.has_signal(&"gk_distribute_started") and not _bound_actor.is_connected(&"gk_distribute_started", _on_gk_distribute_started):
		_bound_actor.connect(&"gk_distribute_started", _on_gk_distribute_started)
	if _bound_actor.has_signal(&"gk_recover_started") and not _bound_actor.is_connected(&"gk_recover_started", _on_gk_recover_started):
		_bound_actor.connect(&"gk_recover_started", _on_gk_recover_started)
	if _bound_actor.has_signal(&"gk_smother_started") and not _bound_actor.is_connected(&"gk_smother_started", _on_gk_smother_started):
		_bound_actor.connect(&"gk_smother_started", _on_gk_smother_started)
	if _bound_actor.has_signal(&"gk_punch_started") and not _bound_actor.is_connected(&"gk_punch_started", _on_gk_punch_started):
		_bound_actor.connect(&"gk_punch_started", _on_gk_punch_started)


func _disconnect_parent_actor() -> void:
	if _bound_actor != null and is_instance_valid(_bound_actor):
		if _bound_actor.has_signal(&"gk_dive_started") and _bound_actor.is_connected(&"gk_dive_started", _on_gk_dive_started):
			_bound_actor.disconnect(&"gk_dive_started", _on_gk_dive_started)
		if _bound_actor.has_signal(&"gk_catch_started") and _bound_actor.is_connected(&"gk_catch_started", _on_gk_catch_started):
			_bound_actor.disconnect(&"gk_catch_started", _on_gk_catch_started)
		if _bound_actor.has_signal(&"gk_distribute_started") and _bound_actor.is_connected(&"gk_distribute_started", _on_gk_distribute_started):
			_bound_actor.disconnect(&"gk_distribute_started", _on_gk_distribute_started)
		if _bound_actor.has_signal(&"gk_recover_started") and _bound_actor.is_connected(&"gk_recover_started", _on_gk_recover_started):
			_bound_actor.disconnect(&"gk_recover_started", _on_gk_recover_started)
		if _bound_actor.has_signal(&"gk_smother_started") and _bound_actor.is_connected(&"gk_smother_started", _on_gk_smother_started):
			_bound_actor.disconnect(&"gk_smother_started", _on_gk_smother_started)
		if _bound_actor.has_signal(&"gk_punch_started") and _bound_actor.is_connected(&"gk_punch_started", _on_gk_punch_started):
			_bound_actor.disconnect(&"gk_punch_started", _on_gk_punch_started)
	_bound_actor = null


func _try_bind_ball() -> void:
	var candidate: Node = null
	var parent_node := get_parent()
	if parent_node != null:
		var ball_prop: Variant = parent_node.get("_ball")
		if ball_prop is Node and is_instance_valid(ball_prop as Node):
			candidate = ball_prop as Node
		if candidate == null and parent_node.get_parent() != null:
			candidate = parent_node.get_parent().get_node_or_null("Ball")
	if candidate != null:
		bind_ball(candidate)


func _disconnect_ball_signals(ball_node: Node) -> void:
	if ball_node == null or not is_instance_valid(ball_node):
		return
	if ball_node.has_signal(&"gk_ball_caught") and ball_node.is_connected(&"gk_ball_caught", _on_gk_ball_caught):
		ball_node.disconnect(&"gk_ball_caught", _on_gk_ball_caught)
	if ball_node.has_signal(&"gk_ball_parried") and ball_node.is_connected(&"gk_ball_parried", _on_gk_ball_parried):
		ball_node.disconnect(&"gk_ball_parried", _on_gk_ball_parried)
	if ball_node.has_signal(&"gk_ball_distributed") and ball_node.is_connected(&"gk_ball_distributed", _on_gk_ball_distributed):
		ball_node.disconnect(&"gk_ball_distributed", _on_gk_ball_distributed)


func bind_ball(ball_node: Node) -> void:
	if _bound_ball == ball_node:
		return
	_disconnect_ball_signals(_bound_ball)
	_bound_ball = ball_node
	_ball_radius = DEFAULT_BALL_RADIUS
	if _bound_ball == null or not is_instance_valid(_bound_ball):
		return
	if _bound_ball.has_method("get_ball_radius"):
		var r_val: Variant = _bound_ball.call("get_ball_radius")
		if r_val is float or r_val is int:
			_ball_radius = maxf(0.01, float(r_val))
	if _bound_ball.has_signal(&"gk_ball_caught") and not _bound_ball.is_connected(&"gk_ball_caught", _on_gk_ball_caught):
		_bound_ball.connect(&"gk_ball_caught", _on_gk_ball_caught)
	if _bound_ball.has_signal(&"gk_ball_parried") and not _bound_ball.is_connected(&"gk_ball_parried", _on_gk_ball_parried):
		_bound_ball.connect(&"gk_ball_parried", _on_gk_ball_parried)
	if _bound_ball.has_signal(&"gk_ball_distributed") and not _bound_ball.is_connected(&"gk_ball_distributed", _on_gk_ball_distributed):
		_bound_ball.connect(&"gk_ball_distributed", _on_gk_ball_distributed)


func _on_gk_dive_started(side: StringName, is_high: bool, target_world_pos: Vector3) -> void:
	trigger_dive(side, is_high, target_world_pos)


func _on_gk_catch_started() -> void:
	trigger_catch()


func _on_gk_distribute_started(dist_type: StringName) -> void:
	trigger_distribute(dist_type)


func _on_gk_recover_started() -> void:
	if _suppress_recover:
		return
	trigger_recover()


func _on_gk_smother_started() -> void:
	trigger_smother()


func _on_gk_punch_started(side: StringName, target_world_pos: Vector3 = Vector3.ZERO) -> void:
	trigger_punch(side, target_world_pos)


func _on_gk_ball_caught(keeper: Node3D, contact_world_pos: Vector3) -> void:
	if keeper != get_parent():
		return
	_start_hand_reach(contact_world_pos, 0.04, 0.14, 0.16, REACH_PEAK_CATCH, REACH_MAX_CATCH_RAD)
	if _active_action_name == &"":
		trigger_catch()


func _on_gk_ball_parried(keeper: Node3D, contact_world_pos: Vector3, _deflect_dir: Vector3) -> void:
	if keeper != get_parent():
		return
	_start_hand_reach(contact_world_pos, 0.03, 0.16, 0.20, REACH_PEAK_DIVE, REACH_MAX_DIVE_RAD)


func _on_gk_ball_distributed(keeper: Node3D, _release_world_pos: Vector3, _launch_dir: Vector3, dist_type: StringName) -> void:
	if keeper != get_parent():
		return
	if _active_action_name == &"":
		trigger_distribute(dist_type)


func _is_finite_v3(v: Vector3) -> bool:
	return is_finite(v.x) and is_finite(v.y) and is_finite(v.z)


func _start_hand_reach(
	target_world: Vector3,
	attack: float,
	hold: float,
	release: float,
	peak: float,
	max_rad: float,
) -> void:
	if not _is_finite_v3(target_world) or target_world.length_squared() < 0.0001:
		return
	_save_target_world = target_world
	_has_save_target = true
	_hand_reach_attack = maxf(0.01, attack)
	_hand_reach_hold = maxf(0.01, hold)
	_hand_reach_release = maxf(0.01, release)
	_hand_reach_peak = peak
	_hand_reach_max_rad = max_rad
	_hand_reach_elapsed = 0.0
	_hand_reach_weight = 0.0
	_hand_reach_active = true


func _advance_hand_reach(delta: float) -> void:
	if not _hand_reach_active:
		_hand_reach_weight = 0.0
		return
	_hand_reach_elapsed += maxf(0.0, delta)
	var total: float = _hand_reach_attack + _hand_reach_hold + _hand_reach_release
	if _hand_reach_elapsed >= total:
		_hand_reach_active = false
		_hand_reach_weight = 0.0
		_has_save_target = false
		return
	if _hand_reach_elapsed < _hand_reach_attack:
		var t: float = clampf(_hand_reach_elapsed / _hand_reach_attack, 0.0, 1.0)
		_hand_reach_weight = _hand_reach_peak * t
	elif _hand_reach_elapsed < _hand_reach_attack + _hand_reach_hold:
		_hand_reach_weight = _hand_reach_peak
	else:
		var rt: float = clampf((_hand_reach_elapsed - _hand_reach_attack - _hand_reach_hold) / _hand_reach_release, 0.0, 1.0)
		var smooth: float = rt * rt * (3.0 - 2.0 * rt)
		_hand_reach_weight = _hand_reach_peak * (1.0 - smooth)


func _on_mixer_applied() -> void:
	if _skeleton != null:
		var smooth_dt: float = _last_frame_delta if _last_frame_delta > 0.0 else get_process_delta_time()
		var is_impact: bool = _hand_reach_active or _active_action_name != &""
		_pose_smoother.smooth_skeleton(_skeleton, smooth_dt, is_impact, _hips_bone_idx)
	_apply_gk_hand_reach()
	_apply_sole_floor_guard()


func _apply_sole_floor_guard() -> void:
	if _skeleton == null or _hips_bone_idx < 0:
		return
	# Skip lifting during low/high dives where horizontal ground contact is intentional.
	# Always guard GK_RecoverGetup so mid-blend dive-to-getup transitions stay above turf.
	if _active_action_name != ACTION_RECOVER_GETUP and (_active_action_name == ACTION_DIVE_LOW or _active_action_name == ACTION_DIVE_HIGH):
		return
	if _foot_l_idx < 0 or _foot_r_idx < 0 or _toe_l_idx < 0 or _toe_r_idx < 0:
		return
	var skel_xf: Transform3D = _skeleton.global_transform
	var fl_y: float = (skel_xf * _skeleton.get_bone_global_pose(_foot_l_idx).origin).y - SOLE_FOOT_OFFSET_Y
	var fr_y: float = (skel_xf * _skeleton.get_bone_global_pose(_foot_r_idx).origin).y - SOLE_FOOT_OFFSET_Y
	var tl_y: float = (skel_xf * _skeleton.get_bone_global_pose(_toe_l_idx).origin).y - SOLE_TOE_OFFSET_Y
	var tr_y: float = (skel_xf * _skeleton.get_bone_global_pose(_toe_r_idx).origin).y - SOLE_TOE_OFFSET_Y
	if not is_finite(fl_y) or not is_finite(fr_y) or not is_finite(tl_y) or not is_finite(tr_y):
		return
	var min_sole_y: float = minf(minf(fl_y, fr_y), minf(tl_y, tr_y))
	if min_sole_y >= SOLE_GUARD_TRIGGER_Y:
		return
	var lift_world_y: float = clampf(-min_sole_y, 0.0, SOLE_GUARD_MAX_LIFT)
	var skel_lift: Vector3 = skel_xf.basis.inverse() * Vector3(0.0, lift_world_y, 0.0)
	var parent_idx: int = _skeleton.get_bone_parent(_hips_bone_idx)
	var local_lift: Vector3 = skel_lift
	if parent_idx >= 0:
		local_lift = _skeleton.get_bone_global_pose(parent_idx).basis.inverse() * skel_lift
	if not _is_finite_v3(local_lift):
		return
	var cur_hips_pos: Vector3 = _skeleton.get_bone_pose_position(_hips_bone_idx)
	if not _is_finite_v3(cur_hips_pos):
		return
	_skeleton.set_bone_pose_position(_hips_bone_idx, cur_hips_pos + local_lift)


func _apply_gk_hand_reach() -> void:
	if _skeleton == null or not _hand_reach_active or not _has_save_target or _hand_reach_weight <= 0.0001:
		return
	if not _is_finite_v3(_save_target_world):
		return
	var target_skel: Vector3 = _skeleton.global_transform.affine_inverse() * _save_target_world
	if not _is_finite_v3(target_skel):
		return
	_nudge_arm_toward_target(_upper_arm_l_idx, _hand_l_idx, target_skel)
	_nudge_arm_toward_target(_upper_arm_r_idx, _hand_r_idx, target_skel)


func _nudge_arm_toward_target(upper_idx: int, hand_idx: int, target_skel: Vector3) -> void:
	if upper_idx < 0 or hand_idx < 0:
		return
	var shoulder_pose: Transform3D = _skeleton.get_bone_global_pose(upper_idx)
	var hand_pose: Transform3D = _skeleton.get_bone_global_pose(hand_idx)
	var cur_vec: Vector3 = hand_pose.origin - shoulder_pose.origin
	var tgt_vec: Vector3 = target_skel - shoulder_pose.origin
	if cur_vec.length_squared() < 0.0004 or tgt_vec.length_squared() < 0.0004:
		return
	var cur_dir: Vector3 = cur_vec.normalized()
	var tgt_dir: Vector3 = tgt_vec.normalized()
	var dot_val: float = clampf(cur_dir.dot(tgt_dir), -1.0, 1.0)
	var full_angle: float = acos(dot_val)
	if full_angle < 0.002 or not is_finite(full_angle):
		return
	var axis: Vector3 = cur_dir.cross(tgt_dir)
	if axis.length_squared() < 1e-6:
		return
	axis = axis.normalized()
	var apply_angle: float = minf(full_angle * _hand_reach_weight, _hand_reach_max_rad)
	var delta_q := Quaternion(axis, apply_angle).normalized()
	var parent_idx: int = _skeleton.get_bone_parent(upper_idx)
	var parent_q: Quaternion = Quaternion.IDENTITY
	if parent_idx >= 0:
		parent_q = _skeleton.get_bone_global_pose(parent_idx).basis.get_rotation_quaternion()
	var cur_global_q: Quaternion = shoulder_pose.basis.get_rotation_quaternion()
	var new_local_q: Quaternion = (parent_q.inverse() * delta_q * cur_global_q).normalized()
	if is_finite(new_local_q.x) and is_finite(new_local_q.y) and is_finite(new_local_q.z) and is_finite(new_local_q.w):
		_skeleton.set_bone_pose_rotation(upper_idx, new_local_q)


func _normalize_side(side: StringName) -> StringName:
	var s: String = String(side).to_upper()
	if s == "L" or s == "LEFT":
		return SIDE_LEFT
	return SIDE_RIGHT


func _fire_gk_action(base_action: StringName, side: StringName = SIDE_RIGHT, time_scale: float = 1.0) -> bool:
	_ensure_animation_setup()
	if not _anim_initialized or _anim_tree == null:
		return false
	var resolved_side: StringName = _normalize_side(side)
	var use_mirror: bool = MIRRORED_ACTION_NAMES.has(base_action) and resolved_side == SIDE_LEFT
	var clip_req: String = String(base_action) + ("_L" if use_mirror else "")
	_active_action_name = base_action
	_active_action_foot = resolved_side if MIRRORED_ACTION_NAMES.has(base_action) else &""
	_action_fire_pending = true
	if base_action == ACTION_DIVE_LOW or base_action == ACTION_DIVE_HIGH:
		_last_dive_action = base_action
		_suppress_recover = false
	elif base_action == ACTION_PUNCH_CLEAR or base_action == ACTION_CATCH_STAND:
		_last_dive_action = &""
		_suppress_recover = true
	elif base_action == ACTION_RECOVER_GETUP:
		_last_dive_action = &""
		_suppress_recover = false
	elif base_action == ACTION_SMOTHER_LOW:
		_suppress_recover = false
	if _action_anim_node != null:
		_action_anim_node.animation = StringName(String(GK_ACTIONS_LIB) + "/" + clip_req)
	_anim_tree.set(ACTION_SCALE_PARAM, clampf(time_scale, 0.25, 3.0))
	_anim_tree.set(ACTION_ONESHOT_REQ_PARAM, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	return true


func trigger_dive(side: StringName, is_high: bool, target_world_pos: Vector3 = Vector3.ZERO) -> void:
	var action: StringName = ACTION_DIVE_HIGH if is_high else ACTION_DIVE_LOW
	_fire_gk_action(action, side, 1.0)
	if _is_finite_v3(target_world_pos) and target_world_pos.length_squared() > 0.0001:
		var hold: float = 0.28 if is_high else 0.24
		_start_hand_reach(target_world_pos, 0.12, hold, 0.22, REACH_PEAK_DIVE, REACH_MAX_DIVE_RAD)


func trigger_catch() -> void:
	_fire_gk_action(ACTION_CATCH_STAND, SIDE_RIGHT, 1.0)


func trigger_distribute(dist_type: StringName, side: StringName = &"R") -> void:
	var dt: String = String(dist_type).to_lower()
	var action: StringName = ACTION_THROW_PASS
	if dt == "kick" or dt == "punt" or dt == "drop_kick" or dt == "dropkick" or dt == "goal_kick":
		action = ACTION_DROP_KICK
	_fire_gk_action(action, side, 1.0)


func trigger_punch(side: StringName = SIDE_RIGHT, target_world_pos: Vector3 = Vector3.ZERO) -> void:
	_fire_gk_action(ACTION_PUNCH_CLEAR, side, 1.0)
	if _is_finite_v3(target_world_pos) and target_world_pos.length_squared() > 0.0001:
		_start_hand_reach(target_world_pos, 0.05, 0.14, 0.18, REACH_PEAK_DIVE, REACH_MAX_DIVE_RAD)


func trigger_recover() -> void:
	_fire_gk_action(ACTION_RECOVER_GETUP, SIDE_RIGHT, 1.0)


func trigger_smother() -> void:
	_fire_gk_action(ACTION_SMOTHER_LOW, SIDE_RIGHT, 1.0)


func _sync_action_state() -> void:
	if not _anim_initialized or _anim_tree == null:
		return
	if _active_action_name == &"" and not _action_fire_pending:
		return
	var active_val: Variant = _anim_tree.get(ACTION_ONESHOT_ACTIVE_PARAM)
	if bool(active_val):
		_action_fire_pending = false
	elif not _action_fire_pending and _active_action_name != &"":
		_active_action_name = &""
		_active_action_foot = &""


func update_locomotion(
	horizontal_velocity: Vector3,
	gk_state_name: StringName,
	facing_forward: Vector3,
	delta: float,
) -> void:
	_ensure_animation_setup()
	if not _anim_initialized or _anim_tree == null or _sm_playback == null:
		return
	if delta > 0.0:
		_last_frame_delta = delta

	var parent_node := get_parent()
	var holding: bool = false
	if parent_node != null and parent_node.has_method("is_holding_ball"):
		holding = bool(parent_node.call("is_holding_ball"))

	var vel := Vector3(horizontal_velocity.x, 0.0, horizontal_velocity.z)
	var speed: float = vel.length()
	var fwd := Vector3(facing_forward.x, 0.0, facing_forward.z)
	fwd = fwd.normalized() if fwd.length_squared() > 0.0001 else Vector3.RIGHT
	var right := Vector3(-fwd.z, 0.0, fwd.x)

	var state_str: String = String(gk_state_name).to_upper()
	var target_state: StringName = STATE_READY_IDLE
	var rate: float = 1.0

	if holding:
		target_state = STATE_HOLD_IDLE
		rate = 1.0
	elif speed >= RUSH_SPRINT_THRESHOLD and state_str != "SET_POSITION" and state_str != "NARROW_ANGLE":
		target_state = STATE_SPRINT
		rate = clampf(speed / NOMINAL_SPRINT_SPEED, TIME_SCALE_MIN, TIME_SCALE_MAX)
	elif speed >= RUSH_JOG_THRESHOLD and state_str != "SET_POSITION" and state_str != "NARROW_ANGLE":
		target_state = STATE_JOG
		rate = clampf(speed / NOMINAL_JOG_SPEED, TIME_SCALE_MIN, TIME_SCALE_MAX)
	elif speed >= MIN_MOVE_SPEED:
		var vel_dir: Vector3 = vel / speed
		var lateral: float = absf(vel_dir.dot(right))
		if state_str == "SET_POSITION" or state_str == "NARROW_ANGLE" or lateral > 0.55:
			target_state = STATE_SIDE_SHUFFLE
			rate = clampf(speed / NOMINAL_SHUFFLE_SPEED, TIME_SCALE_MIN, TIME_SCALE_MAX)
		else:
			target_state = STATE_JOG
			rate = clampf(speed / NOMINAL_JOG_SPEED, TIME_SCALE_MIN, TIME_SCALE_MAX)

	if delta > 0.0:
		var ts_w: float = 1.0 - exp(-TIME_SCALE_SMOOTH_RATE * delta)
		_last_time_scale = lerpf(_last_time_scale, rate, ts_w)
	else:
		_last_time_scale = rate
	if _current_state != target_state:
		_current_state = target_state
		_sm_playback.travel(target_state)
	if absf(_last_time_scale - _last_sent_time_scale) > 0.005:
		_anim_tree.set(TIME_SCALE_PARAM, _last_time_scale)
		_last_sent_time_scale = _last_time_scale


func _get_facing_direction() -> Vector3:
	var parent_node := get_parent()
	if parent_node != null and parent_node.has_method("get_facing_direction"):
		var raw_fwd: Variant = parent_node.call("get_facing_direction")
		if raw_fwd is Vector3:
			var flat := Vector3((raw_fwd as Vector3).x, 0.0, (raw_fwd as Vector3).z)
			if flat.length_squared() > 0.0001:
				return flat.normalized()
	var basis_fwd := Vector3(global_transform.basis.x.x, 0.0, global_transform.basis.x.z)
	if basis_fwd.length_squared() > 0.0001:
		return basis_fwd.normalized()
	return Vector3.RIGHT


func apply_gk_kit_colors(
	jersey: Color,
	shorts: Color,
	socks: Color,
	gloves: Color,
	boots: Color = Color(-1.0, 0.0, 0.0, 0.0),
) -> void:
	_override_part_albedo("Mesh_Jersey", jersey)
	_override_part_albedo("Mesh_Shorts", shorts)
	_override_part_albedo("Mesh_Socks", socks)
	_override_part_albedo("Mesh_Gloves", gloves)
	if boots.r >= 0.0:
		_override_part_albedo("Mesh_Boots", boots)


func _override_part_albedo(part_name: String, color: Color) -> void:
	var part := get_part_mesh(part_name)
	if part == null:
		return
	part.material_override = KIT_MATERIAL_BUILDER.make_for_part(part_name, color)


func get_skeleton() -> Skeleton3D:
	_ensure_cached()
	return _skeleton


func get_animation_player() -> AnimationPlayer:
	_ensure_animation_setup()
	return _anim_player


func get_animation_tree() -> AnimationTree:
	_ensure_animation_setup()
	return _anim_tree


func get_current_locomotion_state() -> StringName:
	return _current_state


func get_pose_smoother_delta_deg() -> float:
	return _pose_smoother.get_last_max_delta_deg()


func set_pose_smoothing_enabled(enabled: bool) -> void:
	_pose_smoother.set_enabled(enabled)


func get_active_action_name() -> StringName:
	_sync_action_state()
	return _active_action_name


func get_active_action_foot() -> StringName:
	_sync_action_state()
	return _active_action_foot


func is_action_active() -> bool:
	if not _anim_initialized or _anim_tree == null:
		return false
	var active_val: Variant = _anim_tree.get(ACTION_ONESHOT_ACTIVE_PARAM)
	return bool(active_val) if active_val != null else false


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


func get_ball_hold_world_position() -> Vector3:
	_ensure_cached()
	_sync_action_state()
	var facing: Vector3 = _get_facing_direction()
	if _skeleton != null and _hand_l_idx >= 0 and _hand_r_idx >= 0:
		if _active_action_name == ACTION_THROW_PASS:
			var throw_idx: int = _hand_l_idx if _active_action_foot == SIDE_LEFT else _hand_r_idx
			var throw_hand_world: Vector3 = _skeleton.global_transform * _skeleton.get_bone_global_pose(throw_idx).origin
			return throw_hand_world + facing * (BALL_HOLD_FORWARD_NUDGE * 0.5)
		var hand_l_world: Vector3 = _skeleton.global_transform * _skeleton.get_bone_global_pose(_hand_l_idx).origin
		var hand_r_world: Vector3 = _skeleton.global_transform * _skeleton.get_bone_global_pose(_hand_r_idx).origin
		var midpoint: Vector3 = (hand_l_world + hand_r_world) * 0.5
		var pos: Vector3 = midpoint + facing * BALL_HOLD_FORWARD_NUDGE
		if _active_action_name == ACTION_SMOTHER_LOW:
			var base_y: float = model_root.global_position.y if model_root != null else global_position.y
			pos.y = minf(pos.y, base_y + 0.38)
		return pos
	return global_position + facing * BALL_HOLD_FALLBACK_FORWARD + Vector3(0.0, BALL_HOLD_FALLBACK_HEIGHT, 0.0)


func get_bound_ball() -> Node:
	return _bound_ball


func get_ball_radius() -> float:
	return _ball_radius


func reset_visual() -> void:
	_ensure_cached()
	_current_state = STATE_READY_IDLE
	_last_time_scale = 1.0
	_last_sent_time_scale = 1.0
	_offscreen_anim_accum = float(abs(get_instance_id()) % 5) * 0.003
	_active_action_name = &""
	_active_action_foot = &""
	_action_fire_pending = false
	_last_dive_action = &""
	_suppress_recover = false
	_hand_reach_active = false
	_hand_reach_elapsed = 0.0
	_hand_reach_weight = 0.0
	_save_target_world = Vector3.ZERO
	_has_save_target = false
	_pose_smoother.reset()
	_last_frame_delta = 0.0
	if _anim_initialized and _anim_tree != null and _sm_playback != null:
		_anim_tree.set(ACTION_ONESHOT_REQ_PARAM, AnimationNodeOneShot.ONE_SHOT_REQUEST_ABORT)
		_anim_tree.set(ACTION_SCALE_PARAM, 1.0)
		_anim_tree.set(TIME_SCALE_PARAM, 1.0)
		_sm_playback.start(STATE_READY_IDLE)
		_anim_tree.advance(0.0)
	if _skeleton != null:
		_skeleton.reset_bone_poses()
