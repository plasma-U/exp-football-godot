extends Node3D
class_name PlayerVisual

## Modular footballer visual wrapper for player_rig.glb (Phase V2–V5).
## Rotates ModelRoot by +90 deg around +Y so glTF +Z forward aligns with
## Player local +X (.L -> -Z, .R -> +Z, boot soles at Y = 0.0, height 1.80 m).
## Loads separate animation-only .glb clips into independent AnimationLibrary
## resources (&"locomotion" and &"actions") and drives them via AnimationTree.

const EXPECTED_PARTS: PackedStringArray = [
	"Mesh_Body",
	"Mesh_Hair",
	"Mesh_Jersey",
	"Mesh_Shorts",
	"Mesh_Socks",
	"Mesh_Boots",
]

const LIB_NAME: StringName = &"locomotion"
const ACTIONS_LIB_NAME: StringName = &"actions"
const STATE_IDLE: StringName = &"Idle"
const STATE_WALK: StringName = &"Walk"
const STATE_CLOSE: StringName = &"CloseControl"
const STATE_STRAFE_LEFT: StringName = &"StrafeLeft"
const STATE_STRAFE_RIGHT: StringName = &"StrafeRight"
const STATE_BACKPEDAL: StringName = &"Backpedal"
const STATE_JOCKEY_STANCE: StringName = &"JockeyStance"
const STATE_JOG: StringName = &"Jog"
const STATE_SPRINT: StringName = &"Sprint"
const ACTION_DRIBBLE_TOUCH: StringName = &"DribbleTouch"
const ACTION_RECEIVE_CUSHION: StringName = &"ReceiveCushion"
const ACTION_KICK_CHARGE: StringName = &"KickCharge"
const ACTION_KICK_PASS: StringName = &"KickPass"
const ACTION_KICK_SHOT: StringName = &"KickShot"
const ACTION_KICK_LOB: StringName = &"KickLob"
const ACTION_STANDING_TACKLE: StringName = &"StandingTackle"
const ACTION_TURN_KICK: StringName = &"TurnKick"
const ACTION_SIDE_VOLLEY: StringName = &"SideVolley"
const ACTION_PIVOT_TURN: StringName = &"PivotTurn"
const ACTION_HARD_STOP: StringName = &"HardStop"
const ACTION_STEP_OVER: StringName = &"StepOver"
const ACTION_BODY_FEINT: StringName = &"BodyFeint"
const ACTION_ROULETTE_TURN: StringName = &"RouletteTurn"
const ACTION_HEEL_CHOP: StringName = &"HeelChop"
const ACTION_BALL_ROLL: StringName = &"BallRoll"
const ACTION_HEADER_STAND: StringName = &"HeaderStand"
const ACTION_HEADER_JUMP: StringName = &"HeaderJump"
const ACTION_CHEST_TRAP: StringName = &"ChestTrap"
const ACTION_CURL_STRIKE: StringName = &"CurlStrike"
const ACTION_BACKHEEL_PASS: StringName = &"BackheelPass"
const ACTION_SLIDE_TACKLE: StringName = &"SlideTackle"
const ACTION_SHOULDER_BARGE: StringName = &"ShoulderBarge"
const ACTION_STAGGER_RECOVER: StringName = &"StaggerRecover"
const ACTION_THROW_IN: StringName = &"ThrowIn"
const ACTION_CELEBRATE_RUN: StringName = &"CelebrateRun"
const ACTION_SPRINT_CUT_TURN: StringName = &"SprintCutTurn"

const SIDE_VOLLEY_MIN_REL_Y: float = 0.44
const CURL_STRIKE_MIN_SPIN: float = 8.0
const HEADER_STAND_MIN_REL_Y: float = 1.35
const HEADER_JUMP_MIN_REL_Y: float = 1.85
const CHEST_TRAP_MIN_REL_Y: float = 0.90
const CHEST_TRAP_MAX_REL_Y: float = 1.50
const TURN_KICK_MIN_ANGLE_RAD: float = 0.6632251 # 38 deg
const BACKHEEL_MIN_ANGLE_RAD: float = 2.2689280  # 130 deg
const PIVOT_TURN_MIN_SPEED: float = 0.8
const PIVOT_TURN_MAX_DOT: float = -0.25
const PIVOT_TURN_COOLDOWN: float = 0.45
const HARD_STOP_PREV_MIN_SPEED: float = 6.0
const HARD_STOP_MAX_SPEED: float = 1.1
const HARD_STOP_COOLDOWN: float = 0.65
const ZERO_CROSS_IDLE_GRACE: float = 0.30

const PRIORITY_NONE: int = 0
const PRIORITY_DRIBBLE: int = 1
const PRIORITY_RECEIVE: int = 2
const PRIORITY_KICK: int = 3

const CLIP_PATHS: Dictionary = {
	"Idle": "res://assets/characters/player/animations/idle.glb",
	"Walk": "res://assets/characters/player/animations/walk.glb",
	"CloseControl": "res://assets/characters/player/animations/close_control.glb",
	"StrafeLeft": "res://assets/characters/player/animations/strafe_left.glb",
	"StrafeRight": "res://assets/characters/player/animations/strafe_right.glb",
	"Backpedal": "res://assets/characters/player/animations/backpedal.glb",
	"JockeyStance": "res://assets/characters/player/animations/jockey_stance.glb",
	"Jog": "res://assets/characters/player/animations/jog.glb",
	"Sprint": "res://assets/characters/player/animations/sprint.glb",
}
const ACTION_CLIP_PATHS: Dictionary = {
	"DribbleTouch": "res://assets/characters/player/animations/dribble_touch.glb",
	"ReceiveCushion": "res://assets/characters/player/animations/receive_cushion.glb",
	"KickCharge": "res://assets/characters/player/animations/kick_charge.glb",
	"KickPass": "res://assets/characters/player/animations/kick_pass.glb",
	"KickShot": "res://assets/characters/player/animations/kick_shot.glb",
	"KickLob": "res://assets/characters/player/animations/kick_lob.glb",
	"StandingTackle": "res://assets/characters/player/animations/standing_tackle.glb",
	"TurnKick": "res://assets/characters/player/animations/turn_kick.glb",
	"SideVolley": "res://assets/characters/player/animations/side_volley.glb",
	"PivotTurn": "res://assets/characters/player/animations/pivot_turn.glb",
	"HardStop": "res://assets/characters/player/animations/hard_stop.glb",
	"StepOver": "res://assets/characters/player/animations/step_over.glb",
	"BodyFeint": "res://assets/characters/player/animations/body_feint.glb",
	"RouletteTurn": "res://assets/characters/player/animations/roulette_turn.glb",
	"HeelChop": "res://assets/characters/player/animations/heel_chop.glb",
	"BallRoll": "res://assets/characters/player/animations/ball_roll.glb",
	"HeaderStand": "res://assets/characters/player/animations/header_stand.glb",
	"HeaderJump": "res://assets/characters/player/animations/header_jump.glb",
	"ChestTrap": "res://assets/characters/player/animations/chest_trap.glb",
	"CurlStrike": "res://assets/characters/player/animations/curl_strike.glb",
	"BackheelPass": "res://assets/characters/player/animations/backheel_pass.glb",
	"SlideTackle": "res://assets/characters/player/animations/slide_tackle.glb",
	"ShoulderBarge": "res://assets/characters/player/animations/shoulder_barge.glb",
	"StaggerRecover": "res://assets/characters/player/animations/stagger_recover.glb",
	"ThrowIn": "res://assets/characters/player/animations/throw_in.glb",
	"CelebrateRun": "res://assets/characters/player/animations/celebrate_run.glb",
	"SprintCutTurn": "res://assets/characters/player/animations/sprint_cut_turn.glb",
}
const ONESHOT_ACTION_ORDER: Array[StringName] = [
	ACTION_DRIBBLE_TOUCH,
	ACTION_RECEIVE_CUSHION,
	ACTION_KICK_PASS,
	ACTION_KICK_SHOT,
	ACTION_KICK_LOB,
	ACTION_STANDING_TACKLE,
	ACTION_TURN_KICK,
	ACTION_SIDE_VOLLEY,
	ACTION_PIVOT_TURN,
	ACTION_HARD_STOP,
	ACTION_STEP_OVER,
	ACTION_BODY_FEINT,
	ACTION_ROULETTE_TURN,
	ACTION_HEEL_CHOP,
	ACTION_BALL_ROLL,
	ACTION_HEADER_STAND,
	ACTION_HEADER_JUMP,
	ACTION_CHEST_TRAP,
	ACTION_CURL_STRIKE,
	ACTION_BACKHEEL_PASS,
	ACTION_SLIDE_TACKLE,
	ACTION_SHOULDER_BARGE,
	ACTION_STAGGER_RECOVER,
	ACTION_THROW_IN,
	ACTION_CELEBRATE_RUN,
	ACTION_SPRINT_CUT_TURN,
]
const UPPER_BODY_BONES: PackedStringArray = [
	"Spine", "Chest", "Neck", "Head",
	"Shoulder.L", "UpperArm.L", "LowerArm.L", "Hand.L",
	"Shoulder.R", "UpperArm.R", "LowerArm.R", "Hand.R",
]
const LOWER_BODY_BONES: PackedStringArray = [
	"UpperLeg.L", "LowerLeg.L", "Foot.L", "Toe.L",
	"UpperLeg.R", "LowerLeg.R", "Foot.R", "Toe.R",
]
const KIT_MATERIAL_BUILDER := preload("res://src/visual/kit_material_builder.gd")

const BAND_CLOSE: StringName = &"close_control"
const BAND_JOG: StringName = &"jog"
const BAND_SPRINT: StringName = &"sprint"

const NOMINAL_SPEED_WALK: float = 1.6
const NOMINAL_SPEED_JOCKEY: float = 1.0
const NOMINAL_SPEED_STRAFE: float = 3.2
const NOMINAL_SPEED_BACKPEDAL: float = 3.4
const NOMINAL_SPEED_CLOSE: float = 3.3
const NOMINAL_SPEED_JOG: float = 5.2
const NOMINAL_SPEED_SPRINT: float = 8.0
const MIN_MOVE_SPEED: float = 0.15
const XFADE_TIME: float = 0.15
const TIME_SCALE_MIN: float = 0.55
const TIME_SCALE_MAX: float = 1.35
const TIME_SCALE_SMOOTH_RATE: float = 20.0

const LEAN_PITCH_MIN_RAD: float = -0.22689280 # -13 deg
const LEAN_PITCH_MAX_RAD: float = 0.27925268  # +16 deg
const LEAN_ROLL_MAX_RAD: float = 0.33161256   # +/-19 deg
const LEAN_PITCH_GAIN: float = 0.013
const LEAN_ROLL_GAIN: float = 0.016
const LEAN_ACCEL_CLAMP: float = 34.0
const LEAN_SMOOTH_RATE: float = 14.0
const LEAN_SPINE_SHARE: float = 0.45
const LEAN_CHEST_SHARE: float = 0.55

const ACTION_FADE_IN: float = 0.028
const ACTION_FADE_OUT: float = 0.12
const KICK_ACTION_SETTLE_SEC: float = 0.42 # Plays full athletic follow-through before easing back into locomotion
const HEADER_JUMP_SETTLE_SEC: float = 0.54 # Lets full aerial jump and cushioned landing play out
const DRIBBLE_TOUCH_SCALE_MIN: float = 0.55
const DRIBBLE_TOUCH_SCALE_MAX: float = 1.85
const DRIBBLE_TOUCH_INTERVAL_FACTOR: float = 0.78

const KICK_CHARGE_BLEND_MIN: float = 0.55
const KICK_CHARGE_BLEND_MAX: float = 0.90
const KICK_CHARGE_BLEND_IN_RATE: float = 16.0
const KICK_CHARGE_BLEND_OUT_RATE: float = 18.0

const IK_PEAK_WEIGHT: float = 0.90
const IK_ACTION_PEAK_WEIGHT: float = 0.95
const IK_ATTACK_SHARE: float = 0.30
const IK_HOLD_SHARE: float = 0.25
const IK_RELEASE_SHARE: float = 0.45
const IK_BOOT_CLEARANCE: float = 0.035
const IK_KICK_BOOT_CLEARANCE: float = 0.030
const IK_RECEIVE_ATTACK_DUR: float = 0.055
const IK_RECEIVE_HOLD_DUR: float = 0.065
const IK_RECEIVE_RELEASE_DUR: float = 0.120
const IK_KICK_ATTACK_DUR: float = 0.030
const IK_KICK_HOLD_DUR: float = 0.040
const IK_KICK_RELEASE_DUR: float = 0.080
const SOLE_FOOT_OFFSET_Y: float = 0.086
const SOLE_TOE_OFFSET_Y: float = 0.025
const SOLE_GUARD_TRIGGER_Y: float = -0.010
const SOLE_GUARD_MAX_LIFT: float = 0.080
const IK_SPIN_BIAS_THRESHOLD: float = 1.0
const IK_FOOT_DEADZONE: float = 0.08
const DEFAULT_BALL_RADIUS: float = 0.20

const IK_MODE_NONE: StringName = &""
const IK_MODE_DRIBBLE: StringName = &"dribble"
const IK_MODE_RECEIVE: StringName = &"receive"
const IK_MODE_KICK: StringName = &"kick"

const SM_PLAYBACK_PARAM: StringName = &"parameters/StateMachine/playback"
const LOCO_2D_POS_PARAM: StringName = &"parameters/Locomotion2D/blend_position"
const LOCO_2D_BLEND_PARAM: StringName = &"parameters/Locomotion2DBlend/blend_amount"
const TIME_SCALE_PARAM: StringName = &"parameters/TimeScale/scale"
const KICK_CHARGE_SEEK_PARAM: StringName = &"parameters/KickChargeSeek/seek_request"
const KICK_CHARGE_HOLD_SCALE_PARAM: StringName = &"parameters/KickChargeHold/scale"
const KICK_CHARGE_BLEND_PARAM: StringName = &"parameters/KickChargeBlend/blend_amount"
const ACTION_TRANS_REQ_PARAM: StringName = &"parameters/ActionTransition/transition_request"
const ACTION_SCALE_PARAM: StringName = &"parameters/ActionTimeScale/scale"
const ACTION_ONESHOT_REQ_PARAM: StringName = &"parameters/ActionOneShot/request"
const ACTION_ONESHOT_ACTIVE_PARAM: StringName = &"parameters/ActionOneShot/active"
const UPPER_TRANS_REQ_PARAM: StringName = &"parameters/UpperActionTransition/transition_request"
const UPPER_ONESHOT_REQ_PARAM: StringName = &"parameters/UpperBodyOneShot/request"
const UPPER_ONESHOT_ACTIVE_PARAM: StringName = &"parameters/UpperBodyOneShot/active"
const LOWER_TRANS_REQ_PARAM: StringName = &"parameters/LowerActionTransition/transition_request"
const LOWER_SCALE_PARAM: StringName = &"parameters/LowerActionTimeScale/scale"
const LOWER_ONESHOT_REQ_PARAM: StringName = &"parameters/LowerBodyOneShot/request"
const LOWER_ONESHOT_ACTIVE_PARAM: StringName = &"parameters/LowerBodyOneShot/active"

@export var use_custom_kit: bool = false
@export var kit_jersey_color: Color = Color(0.82, 0.14, 0.16, 1.0)
@export var kit_shorts_color: Color = Color(0.14, 0.15, 0.18, 1.0)
@export var kit_socks_color: Color = Color(0.82, 0.14, 0.16, 1.0)
@export var kit_boots_color: Color = Color(-1.0, 0.0, 0.0, 0.0)

@onready var model_root: Node3D = $ModelRoot

var _skeleton: Skeleton3D = null
var _anim_player: AnimationPlayer = null
var _anim_tree: AnimationTree = null
var _sm_playback: AnimationNodeStateMachinePlayback = null
var _parts: Dictionary = {}
var _cached: bool = false
var _anim_initialized: bool = false

var _current_state: StringName = STATE_IDLE
var _facing_travel_angle: float = 0.0
var _lateral_ratio: float = 0.0
var _last_time_scale: float = 1.0
var _dribble_touch_base_length: float = 0.26
var _kick_charge_base_length: float = 0.40
var _last_dribble_touch_scale: float = 1.0

var _active_action_name: StringName = &""
var _active_action_foot: StringName = &""
var _active_action_priority: int = PRIORITY_NONE
var _active_action_elapsed: float = 0.0
var _active_action_time_scale: float = 1.0
var _action_fire_pending: bool = false
var _kick_charge_active: bool = false
var _kick_charge_progress: float = 0.0
var _kick_charge_blend: float = 0.0

var _prev_velocity: Vector3 = Vector3.ZERO
var _has_prev_velocity: bool = false
var _prev_facing_fwd: Vector3 = Vector3.RIGHT
var _has_prev_facing_fwd: bool = false
var _turn_lead_yaw: float = 0.0
var _prev_travel_dir: Vector3 = Vector3.RIGHT
var _has_prev_travel_dir: bool = false
var _pivot_turn_cooldown: float = 0.0
var _prev_loco_speed: float = 0.0
var _hard_stop_cooldown: float = 0.0
var _low_speed_elapsed: float = 0.0
var _last_speed_ratio: float = 0.0
var _lean_rad: Vector2 = Vector2.ZERO       # x = pitch (+fwd), y = roll (+right)
var _target_lean_rad: Vector2 = Vector2.ZERO
var _spine_bone_idx: int = -1
var _chest_bone_idx: int = -1
var _hips_bone_idx: int = -1
var _head_bone_idx: int = -1
var _upper_arm_l_idx: int = -1
var _upper_arm_r_idx: int = -1
var _foot_l_idx: int = -1
var _foot_r_idx: int = -1
var _toe_l_idx: int = -1
var _toe_r_idx: int = -1
var _celebrating: bool = false
var _celebrate_time: float = 0.0
var _idle_breath_time: float = 0.0
var _phase_seed: float = 0.0
var _facial_style: int = 0
var _blend_pos_2d: Vector2 = Vector2.ZERO
var _target_blend_pos_2d: Vector2 = Vector2.ZERO
var _pelvis_drop_cur: float = 0.0
var _plant_locked_l: bool = false
var _plant_locked_r: bool = false
var _plant_anchor_l: Vector3 = Vector3.ZERO
var _plant_anchor_r: Vector3 = Vector3.ZERO
var _plant_weight_l: float = 0.0
var _plant_weight_r: float = 0.0
var _identity_profile: Dictionary = {}
var _jersey_number_label: Label3D = null
var _jersey_bone_attach: BoneAttachment3D = null
var _head_features_attach: BoneAttachment3D = null
var _eyebrow_mat: StandardMaterial3D = null
var _crest_mat: StandardMaterial3D = null
var _crest_accent_mat: StandardMaterial3D = null

var _foot_ik := FootIKSolver.new()
var _arm_sync := ArmSyncSolver.new()
var _pose_smoother := PoseSmoother.new()
var _last_frame_delta: float = 0.0
var _bound_actor: Node = null
var _bound_ball: Node = null
var _ball_radius: float = DEFAULT_BALL_RADIUS
var _ik_active: bool = false
var _ik_mode: StringName = IK_MODE_NONE
var _ik_elapsed: float = 0.0
var _ik_peak_weight: float = IK_PEAK_WEIGHT
var _ik_attack_dur: float = 0.07
var _ik_hold_dur: float = 0.06
var _ik_release_dur: float = 0.12
var _ik_weight: float = 0.0
var _ik_active_foot: StringName = &""
var _ik_target_world: Vector3 = Vector3.ZERO


func _ready() -> void:
	_ensure_cached()
	# Desynchronize idle breathing & subtle stance shifts across players.
	_phase_seed = float(abs(get_instance_id()) % 1000) * 0.037
	_idle_breath_time = _phase_seed
	if use_custom_kit:
		apply_kit_colors(kit_jersey_color, kit_shorts_color, kit_socks_color, kit_boots_color)
	var body_part := get_part_mesh("Mesh_Body")
	if body_part != null and body_part.material_override == null:
		body_part.material_override = KIT_MATERIAL_BUILDER.make_for_part("Mesh_Body", Color(0.82, 0.63, 0.50, 1.0), _facial_style)
	var hair_part := get_part_mesh("Mesh_Hair")
	if hair_part != null and hair_part.material_override == null:
		hair_part.material_override = KIT_MATERIAL_BUILDER.make_for_part("Mesh_Hair", Color(0.14, 0.10, 0.08, 1.0))
	_ensure_animation_setup()
	_bind_parent_actor()
	_try_bind_ball()


func _exit_tree() -> void:
	_disconnect_parent_actor()
	_disconnect_ball_signals(_bound_ball)
	_bound_ball = null


func _bind_parent_actor() -> void:
	var parent_node := get_parent()
	if parent_node == _bound_actor:
		return
	_disconnect_parent_actor()
	_bound_actor = parent_node
	if _bound_actor == null:
		return
	if _bound_actor.has_signal(&"standing_tackle_started") and not _bound_actor.is_connected(&"standing_tackle_started", on_standing_tackle_started):
		_bound_actor.connect(&"standing_tackle_started", on_standing_tackle_started)
	if _bound_actor.has_signal(&"slide_tackle_started") and not _bound_actor.is_connected(&"slide_tackle_started", on_slide_tackle_started):
		_bound_actor.connect(&"slide_tackle_started", on_slide_tackle_started)
	if _bound_actor.has_signal(&"skill_move_started") and not _bound_actor.is_connected(&"skill_move_started", on_skill_move_started):
		_bound_actor.connect(&"skill_move_started", on_skill_move_started)
	if _bound_actor.has_signal(&"tackle_staggered") and not _bound_actor.is_connected(&"tackle_staggered", on_tackle_staggered):
		_bound_actor.connect(&"tackle_staggered", on_tackle_staggered)
	if _bound_actor.has_signal(&"shoulder_barge_started") and not _bound_actor.is_connected(&"shoulder_barge_started", on_shoulder_barge_started):
		_bound_actor.connect(&"shoulder_barge_started", on_shoulder_barge_started)


func _disconnect_parent_actor() -> void:
	if _bound_actor != null and is_instance_valid(_bound_actor):
		if _bound_actor.has_signal(&"standing_tackle_started") and _bound_actor.is_connected(&"standing_tackle_started", on_standing_tackle_started):
			_bound_actor.disconnect(&"standing_tackle_started", on_standing_tackle_started)
		if _bound_actor.has_signal(&"slide_tackle_started") and _bound_actor.is_connected(&"slide_tackle_started", on_slide_tackle_started):
			_bound_actor.disconnect(&"slide_tackle_started", on_slide_tackle_started)
		if _bound_actor.has_signal(&"skill_move_started") and _bound_actor.is_connected(&"skill_move_started", on_skill_move_started):
			_bound_actor.disconnect(&"skill_move_started", on_skill_move_started)
		if _bound_actor.has_signal(&"tackle_staggered") and _bound_actor.is_connected(&"tackle_staggered", on_tackle_staggered):
			_bound_actor.disconnect(&"tackle_staggered", on_tackle_staggered)
		if _bound_actor.has_signal(&"shoulder_barge_started") and _bound_actor.is_connected(&"shoulder_barge_started", on_shoulder_barge_started):
			_bound_actor.disconnect(&"shoulder_barge_started", on_shoulder_barge_started)
	_bound_actor = null


func _process(delta: float) -> void:
	if not _anim_initialized:
		return
	_last_frame_delta = maxf(0.0, delta)
	if _active_action_name != &"" and not _action_fire_pending:
		_active_action_elapsed += maxf(0.0, delta)
	_sync_action_state()
	_advance_ik_envelope(delta)
	var parent_body := get_parent() as CharacterBody3D
	if parent_body == null:
		return
	var horiz_vel: Vector3
	if parent_body.has_method("get_locomotion_velocity"):
		var raw_vel: Variant = parent_body.call("get_locomotion_velocity")
		horiz_vel = raw_vel as Vector3 if raw_vel is Vector3 else Vector3(parent_body.velocity.x, 0.0, parent_body.velocity.z)
	else:
		horiz_vel = Vector3(parent_body.velocity.x, 0.0, parent_body.velocity.z)
	var band: StringName = &""
	if parent_body.has_method("get_speed_band"):
		var raw_band: Variant = parent_body.call("get_speed_band")
		if raw_band is StringName:
			band = raw_band as StringName
		elif raw_band is String:
			band = StringName(raw_band as String)
	var facing_fwd: Vector3
	if parent_body.has_method("get_facing_direction"):
		var raw_fwd: Variant = parent_body.call("get_facing_direction")
		facing_fwd = raw_fwd as Vector3 if raw_fwd is Vector3 else parent_body.global_transform.basis.x
	else:
		facing_fwd = parent_body.global_transform.basis.x
	update_locomotion(horiz_vel, band, facing_fwd, delta)

	var is_charging: bool = false
	var charge_val: float = 0.0
	if parent_body.has_method("is_charging_kick"):
		is_charging = bool(parent_body.call("is_charging_kick"))
	if parent_body.has_method("get_kick_charge"):
		var raw_charge: Variant = parent_body.call("get_kick_charge")
		if raw_charge is float or raw_charge is int:
			charge_val = float(raw_charge)
	update_kick_charge(is_charging, charge_val, delta)


func _disconnect_ball_signals(ball_node: Node) -> void:
	if ball_node == null or not is_instance_valid(ball_node):
		return
	if ball_node.has_signal(&"dribble_touched") and ball_node.is_connected(&"dribble_touched", on_dribble_touched):
		ball_node.disconnect(&"dribble_touched", on_dribble_touched)
	if ball_node.has_signal(&"ball_received") and ball_node.is_connected(&"ball_received", on_ball_received):
		ball_node.disconnect(&"ball_received", on_ball_received)
	if ball_node.has_signal(&"kick_executed") and ball_node.is_connected(&"kick_executed", on_kick_executed):
		ball_node.disconnect(&"kick_executed", on_kick_executed)
	if ball_node.has_signal(&"actor_dribble_touched") and ball_node.is_connected(&"actor_dribble_touched", _on_actor_dribble_touched):
		ball_node.disconnect(&"actor_dribble_touched", _on_actor_dribble_touched)
	if ball_node.has_signal(&"actor_ball_received") and ball_node.is_connected(&"actor_ball_received", _on_actor_ball_received):
		ball_node.disconnect(&"actor_ball_received", _on_actor_ball_received)
	if ball_node.has_signal(&"actor_kick_executed") and ball_node.is_connected(&"actor_kick_executed", _on_actor_kick_executed):
		ball_node.disconnect(&"actor_kick_executed", _on_actor_kick_executed)


func _on_actor_dribble_touched(actor: Node3D, contact_world_pos: Vector3, push_dir: Vector3, touch_interval: float) -> void:
	if actor != get_parent():
		return
	on_dribble_touched(contact_world_pos, push_dir, touch_interval)


func _on_actor_ball_received(actor: Node3D, contact_world_pos: Vector3, out_dir: Vector3, receive_speed: float) -> void:
	if actor != get_parent():
		return
	on_ball_received(contact_world_pos, out_dir, receive_speed)


func _on_actor_kick_executed(actor: Node3D, contact_world_pos: Vector3, kick_dir: Vector3, kick_type: StringName, spin_vec: Vector3) -> void:
	if actor != get_parent():
		return
	on_kick_executed(contact_world_pos, kick_dir, kick_type, spin_vec)


func _try_bind_ball() -> void:
	var candidate: Node = null
	var parent_node := get_parent()
	if parent_node != null:
		var ball_prop: Variant = parent_node.get("_ball")
		if ball_prop is Node and is_instance_valid(ball_prop as Node):
			candidate = ball_prop as Node
		if candidate == null and parent_node.get_parent() != null:
			candidate = parent_node.get_parent().get_node_or_null("Ball")
	if candidate == null:
		return
	bind_ball(candidate)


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
	var primary_player: Variant = _bound_ball.get("player")
	var is_primary: bool = (primary_player == get_parent()) or not _bound_ball.has_signal(&"actor_dribble_touched")
	if is_primary:
		if _bound_ball.has_signal(&"dribble_touched") and not _bound_ball.is_connected(&"dribble_touched", on_dribble_touched):
			_bound_ball.connect(&"dribble_touched", on_dribble_touched)
		if _bound_ball.has_signal(&"ball_received") and not _bound_ball.is_connected(&"ball_received", on_ball_received):
			_bound_ball.connect(&"ball_received", on_ball_received)
		if _bound_ball.has_signal(&"kick_executed") and not _bound_ball.is_connected(&"kick_executed", on_kick_executed):
			_bound_ball.connect(&"kick_executed", on_kick_executed)
	else:
		if _bound_ball.has_signal(&"actor_dribble_touched") and not _bound_ball.is_connected(&"actor_dribble_touched", _on_actor_dribble_touched):
			_bound_ball.connect(&"actor_dribble_touched", _on_actor_dribble_touched)
		if _bound_ball.has_signal(&"actor_ball_received") and not _bound_ball.is_connected(&"actor_ball_received", _on_actor_ball_received):
			_bound_ball.connect(&"actor_ball_received", _on_actor_ball_received)
		if _bound_ball.has_signal(&"actor_kick_executed") and not _bound_ball.is_connected(&"actor_kick_executed", _on_actor_kick_executed):
			_bound_ball.connect(&"actor_kick_executed", _on_actor_kick_executed)


func _ensure_cached() -> void:
	if _cached:
		return
	_cached = true
	if model_root == null:
		model_root = get_node_or_null("ModelRoot") as Node3D
	if model_root == null:
		return
	_skeleton = _find_skeleton(model_root)
	if _skeleton != null:
		_spine_bone_idx = _skeleton.find_bone("Spine")
		_chest_bone_idx = _skeleton.find_bone("Chest")
		_hips_bone_idx = _skeleton.find_bone("Hips")
		_head_bone_idx = _skeleton.find_bone("Head")
		_upper_arm_l_idx = _skeleton.find_bone("UpperArm.L")
		_upper_arm_r_idx = _skeleton.find_bone("UpperArm.R")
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

	_anim_player = get_node_or_null("AnimationPlayer") as AnimationPlayer
	if _anim_player == null:
		_anim_player = AnimationPlayer.new()
		_anim_player.name = "AnimationPlayer"
		add_child(_anim_player)
	_anim_player.root_node = _anim_player.get_path_to(self)

	_anim_tree = get_node_or_null("AnimationTree") as AnimationTree
	if _anim_tree == null:
		_anim_tree = AnimationTree.new()
		_anim_tree.name = "AnimationTree"
		add_child(_anim_tree)
	_anim_tree.active = false
	_anim_tree.root_node = _anim_tree.get_path_to(self)
	_anim_tree.anim_player = _anim_tree.get_path_to(_anim_player)

	var skel_rel: String = String(get_path_to(_skeleton))
	var lib := AnimationLibrary.new()
	for clip_key_var: Variant in CLIP_PATHS.keys():
		var clip_key: String = clip_key_var as String
		var res_path: String = CLIP_PATHS[clip_key] as String
		var remapped := _load_and_remap_clip(res_path, skel_rel, Animation.LOOP_LINEAR)
		if remapped != null:
			lib.add_animation(StringName(clip_key), remapped)

	if _anim_player.has_animation_library(LIB_NAME):
		_anim_player.remove_animation_library(LIB_NAME)
	_anim_player.add_animation_library(LIB_NAME, lib)

	var actions_lib := AnimationLibrary.new()
	for action_key_var: Variant in ACTION_CLIP_PATHS.keys():
		var action_key: String = action_key_var as String
		var res_path: String = ACTION_CLIP_PATHS[action_key] as String
		var action_clip := _load_and_remap_clip(res_path, skel_rel, Animation.LOOP_NONE)
		if action_clip != null:
			if action_key == String(ACTION_DRIBBLE_TOUCH):
				_dribble_touch_base_length = maxf(0.05, action_clip.length)
			elif action_key == String(ACTION_KICK_CHARGE):
				_kick_charge_base_length = maxf(0.05, action_clip.length)
			var action_sn := StringName(action_key)
			actions_lib.add_animation(action_sn, action_clip)
			if ONESHOT_ACTION_ORDER.has(action_sn):
				var mirrored_clip := _create_mirrored_clip(action_clip, skel_rel)
				if mirrored_clip != null:
					actions_lib.add_animation(StringName(action_key + "_L"), mirrored_clip)
	if _anim_player.has_animation_library(ACTIONS_LIB_NAME):
		_anim_player.remove_animation_library(ACTIONS_LIB_NAME)
	_anim_player.add_animation_library(ACTIONS_LIB_NAME, actions_lib)

	_anim_tree.tree_root = _build_blend_tree()
	_anim_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE
	# Force AnimationTree to re-bind after runtime AnimationLibrary registration.
	_anim_tree.anim_player = NodePath("")
	_anim_tree.anim_player = _anim_tree.get_path_to(_anim_player)
	_anim_tree.active = true
	if not _anim_tree.mixer_applied.is_connected(_on_mixer_applied):
		_anim_tree.mixer_applied.connect(_on_mixer_applied)
	_sm_playback = _anim_tree.get(SM_PLAYBACK_PARAM) as AnimationNodeStateMachinePlayback
	if _sm_playback != null:
		_sm_playback.start(STATE_IDLE)
	_anim_tree.set(TIME_SCALE_PARAM, 1.0)
	_anim_tree.set(KICK_CHARGE_HOLD_SCALE_PARAM, 0.0)
	_anim_tree.set(KICK_CHARGE_BLEND_PARAM, 0.0)
	_anim_tree.set(ACTION_TRANS_REQ_PARAM, String(ACTION_DRIBBLE_TOUCH))
	_anim_tree.set(ACTION_SCALE_PARAM, 1.0)
	_anim_tree.set(UPPER_TRANS_REQ_PARAM, String(ACTION_SHOULDER_BARGE))
	_anim_tree.set(LOWER_TRANS_REQ_PARAM, String(ACTION_DRIBBLE_TOUCH))
	_anim_tree.set(LOWER_SCALE_PARAM, 1.0)
	_anim_tree.set(LOCO_2D_POS_PARAM, Vector2.ZERO)
	_anim_tree.set(LOCO_2D_BLEND_PARAM, 0.0)
	_anim_tree.advance(0.0)
	_current_state = STATE_IDLE
	_last_time_scale = 1.0
	_last_dribble_touch_scale = 1.0
	_active_action_name = &""
	_active_action_foot = &""
	_active_action_priority = PRIORITY_NONE
	_active_action_elapsed = 0.0
	_active_action_time_scale = 1.0
	_action_fire_pending = false
	_kick_charge_active = false
	_kick_charge_progress = 0.0
	_kick_charge_blend = 0.0
	_anim_initialized = true


func _load_and_remap_clip(res_path: String, skel_rel: String, loop_mode: Animation.LoopMode = Animation.LOOP_LINEAR) -> Animation:
	var packed := load(res_path) as PackedScene
	if packed == null:
		push_error("PlayerVisual: failed to load animation GLB: " + res_path)
		return null
	var inst := packed.instantiate()
	var src_ap := inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if src_ap == null:
		inst.free()
		push_error("PlayerVisual: missing AnimationPlayer in " + res_path)
		return null
	var anim_list: PackedStringArray = src_ap.get_animation_list()
	if anim_list.is_empty():
		inst.free()
		push_error("PlayerVisual: no animation found in " + res_path)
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
			var kt: float = src_anim.track_get_key_time(ti, ki)
			var kv: Variant = src_anim.track_get_key_value(ti, ki)
			dst.track_insert_key(ni, kt, kv)

	_apply_cubic_interpolation(dst)
	inst.free()
	return dst


func _apply_cubic_interpolation(anim: Animation) -> void:
	if anim == null:
		return
	for ti in anim.get_track_count():
		var ttype: Animation.TrackType = anim.track_get_type(ti)
		if ttype == Animation.TYPE_ROTATION_3D or ttype == Animation.TYPE_POSITION_3D:
			anim.track_set_interpolation_type(ti, Animation.INTERPOLATION_CUBIC)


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
		var m_name: String = _mirror_bone_name(_skeleton.get_bone_name(b))
		var m_idx: int = _skeleton.find_bone(m_name)
		paired_src[b] = m_idx if m_idx >= 0 else b

	# Compute topological order (parent before child) for exact forward kinematics.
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

	var pose_rot_src: Array[Quaternion] = []
	var pose_pos_src: Array[Vector3] = []
	var g_src: Array[Transform3D] = []
	var g_dst: Array[Transform3D] = []
	var prev_q: Array[Quaternion] = []
	var has_prev_q: Array[bool] = []
	pose_rot_src.resize(bone_count)
	pose_pos_src.resize(bone_count)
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
			pose_rot_src[b] = q_src
			pose_pos_src[b] = p_src

			if p >= 0:
				g_src[b] = Transform3D(
					(g_src[p].basis * Basis(q_src)).orthonormalized(),
					g_src[p] * p_src,
				)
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
				var s_val: Vector3 = src_anim.scale_track_interpolate(int(scale_tracks[sb]), t)
				dst.scale_track_insert_key(int(dst_scale_tracks[b]), t, s_val)

	_apply_cubic_interpolation(dst)
	return dst


func _get_oneshot_input_names() -> Array[StringName]:
	var names: Array[StringName] = []
	for action_name in ONESHOT_ACTION_ORDER:
		names.append(action_name)
		names.append(StringName(String(action_name) + "_L"))
	return names


func _resolve_skeleton_bone_name(raw_name: String) -> String:
	if _skeleton == null:
		return ""
	if _skeleton.find_bone(raw_name) != -1:
		return raw_name
	# Godot sanitizes .L/.R into _L/_R on Node3D chains exported without skins.
	var dotted: String = raw_name
	if dotted.ends_with("_L"):
		dotted = dotted.substr(0, dotted.length() - 2) + ".L"
	elif dotted.ends_with("_R"):
		dotted = dotted.substr(0, dotted.length() - 2) + ".R"
	if _skeleton.find_bone(dotted) != -1:
		return dotted
	return ""


func _build_blend_tree() -> AnimationNodeBlendTree:
	var sm := AnimationNodeStateMachine.new()
	var states: Array[StringName] = [
		STATE_IDLE,
		STATE_WALK,
		STATE_CLOSE,
		STATE_STRAFE_LEFT,
		STATE_STRAFE_RIGHT,
		STATE_BACKPEDAL,
		STATE_JOCKEY_STANCE,
		STATE_JOG,
		STATE_SPRINT,
	]
	for state_name in states:
		var anim_node := AnimationNodeAnimation.new()
		anim_node.animation = StringName(String(LIB_NAME) + "/" + String(state_name))
		sm.add_node(state_name, anim_node)

	var start_trans := AnimationNodeStateMachineTransition.new()
	start_trans.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_AUTO
	sm.add_transition(&"Start", STATE_IDLE, start_trans)

	for from_state in states:
		for to_state in states:
			if from_state == to_state:
				continue
			var trans := AnimationNodeStateMachineTransition.new()
			trans.xfade_time = XFADE_TIME
			trans.switch_mode = AnimationNodeStateMachineTransition.SWITCH_MODE_IMMEDIATE
			sm.add_transition(from_state, to_state, trans)

	var bs2d := AnimationNodeBlendSpace2D.new()
	bs2d.blend_mode = AnimationNodeBlendSpace2D.BLEND_MODE_INTERPOLATED
	bs2d.sync = true
	bs2d.min_space = Vector2(-1.05, -1.05)
	bs2d.max_space = Vector2(1.05, 1.05)
	var bs_points: Array = [
		[STATE_IDLE, Vector2(0.0, 0.0)],
		[STATE_WALK, Vector2(0.0, 0.22)],
		[STATE_CLOSE, Vector2(0.0, 0.44)],
		[STATE_JOG, Vector2(0.0, 0.68)],
		[STATE_SPRINT, Vector2(0.0, 1.00)],
		[STATE_STRAFE_LEFT, Vector2(-0.68, 0.0)],
		[STATE_STRAFE_RIGHT, Vector2(0.68, 0.0)],
		[STATE_BACKPEDAL, Vector2(0.0, -0.58)],
		[STATE_JOCKEY_STANCE, Vector2(0.0, -0.18)],
	]
	for pt: Variant in bs_points:
		var arr := pt as Array
		var a_node := AnimationNodeAnimation.new()
		a_node.animation = StringName(String(LIB_NAME) + "/" + String(arr[0]))
		bs2d.add_blend_point(a_node, arr[1] as Vector2, -1, StringName(arr[0]))

	var loco_blend := AnimationNodeBlend2.new()
	loco_blend.sync = true

	var time_scale := AnimationNodeTimeScale.new()

	var charge_anim := AnimationNodeAnimation.new()
	charge_anim.animation = StringName(String(ACTIONS_LIB_NAME) + "/" + String(ACTION_KICK_CHARGE))
	var charge_seek := AnimationNodeTimeSeek.new()
	var charge_hold := AnimationNodeTimeScale.new()
	var charge_blend := AnimationNodeBlend2.new()
	charge_blend.sync = false

	var oneshot_inputs: Array[StringName] = _get_oneshot_input_names()
	var action_trans := AnimationNodeTransition.new()
	action_trans.input_count = oneshot_inputs.size()
	action_trans.xfade_time = 0.0
	for i in oneshot_inputs.size():
		action_trans.set_input_name(i, String(oneshot_inputs[i]))
	var action_scale := AnimationNodeTimeScale.new()
	var action_oneshot := AnimationNodeOneShot.new()
	action_oneshot.fadein_time = ACTION_FADE_IN
	action_oneshot.fadeout_time = ACTION_FADE_OUT
	action_oneshot.mix_mode = AnimationNodeOneShot.MIX_MODE_BLEND
	action_oneshot.autorestart = false

	var lower_inputs: Array[StringName] = [
		ACTION_DRIBBLE_TOUCH,
		StringName(String(ACTION_DRIBBLE_TOUCH) + "_L"),
	]
	var lower_trans := AnimationNodeTransition.new()
	lower_trans.input_count = lower_inputs.size()
	lower_trans.xfade_time = 0.0
	for li: int in range(lower_inputs.size()):
		lower_trans.set_input_name(li, String(lower_inputs[li]))
	var lower_scale := AnimationNodeTimeScale.new()
	var lower_oneshot := AnimationNodeOneShot.new()
	lower_oneshot.fadein_time = 0.045
	lower_oneshot.fadeout_time = 0.11
	lower_oneshot.mix_mode = AnimationNodeOneShot.MIX_MODE_BLEND
	lower_oneshot.autorestart = false
	lower_oneshot.filter_enabled = true
	if _skeleton != null:
		var skel_prefix_l: String = String(get_path_to(_skeleton)) + ":"
		for bn_l: String in LOWER_BODY_BONES:
			var resolved_l: String = _resolve_skeleton_bone_name(bn_l)
			if resolved_l != "":
				lower_oneshot.set_filter_path(NodePath(skel_prefix_l + resolved_l), true)

	var upper_inputs: Array[StringName] = [
		ACTION_SHOULDER_BARGE,
		StringName(String(ACTION_SHOULDER_BARGE) + "_L"),
		ACTION_THROW_IN,
	]
	var upper_trans := AnimationNodeTransition.new()
	upper_trans.input_count = upper_inputs.size()
	upper_trans.xfade_time = 0.0
	for ui: int in range(upper_inputs.size()):
		upper_trans.set_input_name(ui, String(upper_inputs[ui]))
	var upper_oneshot := AnimationNodeOneShot.new()
	upper_oneshot.fadein_time = 0.06
	upper_oneshot.fadeout_time = 0.12
	upper_oneshot.mix_mode = AnimationNodeOneShot.MIX_MODE_BLEND
	upper_oneshot.autorestart = false
	upper_oneshot.filter_enabled = true
	if _skeleton != null:
		var skel_prefix: String = String(get_path_to(_skeleton)) + ":"
		for bn: String in UPPER_BODY_BONES:
			var resolved_u: String = _resolve_skeleton_bone_name(bn)
			if resolved_u != "":
				upper_oneshot.set_filter_path(NodePath(skel_prefix + resolved_u), true)

	var bt := AnimationNodeBlendTree.new()
	bt.add_node(&"StateMachine", sm, Vector2(-840, -140))
	bt.add_node(&"Locomotion2D", bs2d, Vector2(-840, 20))
	bt.add_node(&"Locomotion2DBlend", loco_blend, Vector2(-620, -60))
	bt.add_node(&"TimeScale", time_scale, Vector2(-420, -60))
	bt.add_node(&"KickChargeAnim", charge_anim, Vector2(-640, 140))
	bt.add_node(&"KickChargeSeek", charge_seek, Vector2(-420, 140))
	bt.add_node(&"KickChargeHold", charge_hold, Vector2(-220, 140))
	bt.add_node(&"KickChargeBlend", charge_blend, Vector2(-20, 0))

	for i in oneshot_inputs.size():
		var action_name: StringName = oneshot_inputs[i]
		var anim_node := AnimationNodeAnimation.new()
		anim_node.animation = StringName(String(ACTIONS_LIB_NAME) + "/" + String(action_name))
		var node_name := StringName(String(action_name) + "Anim")
		bt.add_node(node_name, anim_node, Vector2(-640, 320 + i * 90))

	for li: int in range(lower_inputs.size()):
		var l_name: StringName = lower_inputs[li]
		var l_anim := AnimationNodeAnimation.new()
		l_anim.animation = StringName(String(ACTIONS_LIB_NAME) + "/" + String(l_name))
		var l_node_name := StringName("Lower_" + String(l_name) + "Anim")
		bt.add_node(l_node_name, l_anim, Vector2(-120, 220 + li * 80))

	for ui: int in range(upper_inputs.size()):
		var u_name: StringName = upper_inputs[ui]
		var u_anim := AnimationNodeAnimation.new()
		u_anim.animation = StringName(String(ACTIONS_LIB_NAME) + "/" + String(u_name))
		var u_node_name := StringName("Upper_" + String(u_name) + "Anim")
		bt.add_node(u_node_name, u_anim, Vector2(180, 340 + ui * 90))

	bt.add_node(&"LowerActionTransition", lower_trans, Vector2(0, 220))
	bt.add_node(&"LowerActionTimeScale", lower_scale, Vector2(120, 220))
	bt.add_node(&"LowerBodyOneShot", lower_oneshot, Vector2(120, 40))
	bt.add_node(&"ActionTransition", action_trans, Vector2(-340, 440))
	bt.add_node(&"ActionTimeScale", action_scale, Vector2(-120, 440))
	bt.add_node(&"ActionOneShot", action_oneshot, Vector2(260, 120))
	bt.add_node(&"UpperActionTransition", upper_trans, Vector2(400, 360))
	bt.add_node(&"UpperBodyOneShot", upper_oneshot, Vector2(460, 120))

	bt.connect_node(&"Locomotion2DBlend", 0, &"StateMachine")
	bt.connect_node(&"Locomotion2DBlend", 1, &"Locomotion2D")
	bt.connect_node(&"TimeScale", 0, &"Locomotion2DBlend")
	bt.connect_node(&"KickChargeSeek", 0, &"KickChargeAnim")
	bt.connect_node(&"KickChargeHold", 0, &"KickChargeSeek")
	bt.connect_node(&"KickChargeBlend", 0, &"TimeScale")
	bt.connect_node(&"KickChargeBlend", 1, &"KickChargeHold")
	for li: int in range(lower_inputs.size()):
		var l_node_name := StringName("Lower_" + String(lower_inputs[li]) + "Anim")
		bt.connect_node(&"LowerActionTransition", li, l_node_name)
	bt.connect_node(&"LowerActionTimeScale", 0, &"LowerActionTransition")
	bt.connect_node(&"LowerBodyOneShot", 0, &"KickChargeBlend")
	bt.connect_node(&"LowerBodyOneShot", 1, &"LowerActionTimeScale")
	for i in oneshot_inputs.size():
		var node_name := StringName(String(oneshot_inputs[i]) + "Anim")
		bt.connect_node(&"ActionTransition", i, node_name)
	bt.connect_node(&"ActionTimeScale", 0, &"ActionTransition")
	bt.connect_node(&"ActionOneShot", 0, &"LowerBodyOneShot")
	bt.connect_node(&"ActionOneShot", 1, &"ActionTimeScale")
	for ui: int in range(upper_inputs.size()):
		var u_node_name := StringName("Upper_" + String(upper_inputs[ui]) + "Anim")
		bt.connect_node(&"UpperActionTransition", ui, u_node_name)
	bt.connect_node(&"UpperBodyOneShot", 0, &"ActionOneShot")
	bt.connect_node(&"UpperBodyOneShot", 1, &"UpperActionTransition")
	bt.connect_node(&"output", 0, &"UpperBodyOneShot")
	return bt


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var skel := _find_skeleton(child)
		if skel != null:
			return skel
	return null


func _infer_speed_band(speed: float) -> StringName:
	if speed < 4.25:
		return BAND_CLOSE
	if speed < 6.6:
		return BAND_JOG
	return BAND_SPRINT


func _band_nominal_speed(band: StringName) -> float:
	match band:
		BAND_CLOSE:
			return NOMINAL_SPEED_CLOSE
		BAND_SPRINT:
			return NOMINAL_SPEED_SPRINT
		_:
			return NOMINAL_SPEED_JOG


func _band_to_state(band: StringName) -> StringName:
	match band:
		BAND_CLOSE:
			return STATE_CLOSE
		BAND_SPRINT:
			return STATE_SPRINT
		_:
			return STATE_JOG


func _on_mixer_applied() -> void:
	var smooth_dt: float = _last_frame_delta if _last_frame_delta > 0.0 else get_process_delta_time()
	if _skeleton != null:
		var is_impact: bool = (_ik_active and _ik_mode == IK_MODE_KICK) or _is_impact_action(_active_action_name)
		_pose_smoother.smooth_skeleton(_skeleton, smooth_dt, is_impact, _hips_bone_idx)
	_apply_procedural_lean()
	_apply_dynamic_pelvis_and_breathing(smooth_dt)
	_apply_head_look_at_ball()
	if _celebrating:
		_apply_celebration_arms()
	var pre_ik_foot_l: Vector3 = Vector3.ZERO
	var pre_ik_foot_r: Vector3 = Vector3.ZERO
	if _skeleton != null:
		if _foot_l_idx >= 0:
			pre_ik_foot_l = _skeleton.get_bone_global_pose(_foot_l_idx).origin
		if _foot_r_idx >= 0:
			pre_ik_foot_r = _skeleton.get_bone_global_pose(_foot_r_idx).origin
	if _ik_active and _ik_weight > 0.0001:
		_plant_weight_l = 0.0
		_plant_weight_r = 0.0
		_apply_foot_ik()
	else:
		_apply_locomotion_foot_plant(smooth_dt)
	if _skeleton != null:
		var pre_ik_active_pos: Vector3 = pre_ik_foot_l if _ik_active_foot == FootIKSolver.SIDE_LEFT else pre_ik_foot_r
		_arm_sync.apply_sync(_skeleton, {
			"ik_active": _ik_active,
			"ik_foot": _ik_active_foot,
			"ik_weight": _ik_weight,
			"ik_mode": _ik_mode,
			"pre_ik_foot_pos": pre_ik_active_pos,
			"lean_rad": _lean_rad,
			"lateral_ratio": _lateral_ratio,
			"speed_ratio": _last_speed_ratio,
			"is_moving": _current_state != STATE_IDLE,
		})
	_apply_sole_floor_guard()


func _apply_sole_floor_guard() -> void:
	if _skeleton == null or _hips_bone_idx < 0:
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
	if not is_finite(local_lift.x) or not is_finite(local_lift.y) or not is_finite(local_lift.z):
		return
	var cur_hips_pos: Vector3 = _skeleton.get_bone_pose_position(_hips_bone_idx)
	if not is_finite(cur_hips_pos.x) or not is_finite(cur_hips_pos.y) or not is_finite(cur_hips_pos.z):
		return
	_skeleton.set_bone_pose_position(_hips_bone_idx, cur_hips_pos + local_lift)


func _apply_foot_ik() -> void:
	if _skeleton == null or not _ik_active or _ik_weight <= 0.0001 or _ik_active_foot == &"":
		return
	if (
		_active_action_name == ACTION_HEADER_STAND
		or _active_action_name == ACTION_HEADER_JUMP
		or _active_action_name == ACTION_CHEST_TRAP
		or _active_action_name == ACTION_SLIDE_TACKLE
	):
		return
	# contact_world_pos is already on the ball shell facing the player; target ankle
	# at contact point so the boot instep kisses the ball surface without piercing inside.
	_foot_ik.solve_leg(_skeleton, _ik_active_foot, _ik_target_world, _ik_weight, false)


func _advance_ik_envelope(delta: float) -> void:
	# Advance ArmSyncSolver temporal smoothing once per tick (both _process and step_ik_envelope route here).
	_arm_sync.update(delta)
	if not _ik_active:
		_ik_weight = 0.0
		return
	_ik_elapsed += maxf(0.0, delta)
	var total_dur: float = _ik_attack_dur + _ik_hold_dur + _ik_release_dur
	if _ik_elapsed >= total_dur:
		_ik_active = false
		_ik_mode = IK_MODE_NONE
		_ik_weight = 0.0
		return
	if _ik_elapsed < _ik_attack_dur:
		var t: float = clampf(_ik_elapsed / maxf(0.001, _ik_attack_dur), 0.0, 1.0)
		var inv: float = 1.0 - t
		_ik_weight = _ik_peak_weight * (1.0 - inv * inv * inv)
	elif _ik_elapsed < _ik_attack_dur + _ik_hold_dur:
		_ik_weight = _ik_peak_weight
	else:
		var rel_t: float = clampf((_ik_elapsed - _ik_attack_dur - _ik_hold_dur) / maxf(0.001, _ik_release_dur), 0.0, 1.0)
		var smooth: float = rel_t * rel_t * (3.0 - 2.0 * rel_t)
		_ik_weight = _ik_peak_weight * (1.0 - smooth)


func _apply_procedural_lean() -> void:
	if _skeleton == null:
		return
	if _lean_rad.length_squared() >= 1e-8:
		_apply_additive_lean_to_bone(_spine_bone_idx, _lean_rad.x * LEAN_SPINE_SHARE, _lean_rad.y * LEAN_SPINE_SHARE)
		_apply_additive_lean_to_bone(_chest_bone_idx, _lean_rad.x * LEAN_CHEST_SHARE, _lean_rad.y * LEAN_CHEST_SHARE)
	if absf(_turn_lead_yaw) > 0.004:
		_apply_additive_yaw_to_bone(_chest_bone_idx, _turn_lead_yaw * 0.45)
		_apply_additive_yaw_to_bone(_head_bone_idx, _turn_lead_yaw * 0.75)


func _apply_additive_yaw_to_bone(bone_idx: int, yaw_rad: float) -> void:
	if bone_idx < 0:
		return
	var q_delta := Quaternion(Vector3.UP, yaw_rad).normalized()
	var parent_idx: int = _skeleton.get_bone_parent(bone_idx)
	var parent_q: Quaternion = _skeleton.get_bone_global_pose(parent_idx).basis.get_rotation_quaternion() if parent_idx >= 0 else Quaternion.IDENTITY
	var cur_global_q: Quaternion = _skeleton.get_bone_global_pose(bone_idx).basis.get_rotation_quaternion()
	_skeleton.set_bone_pose_rotation(bone_idx, (parent_q.inverse() * q_delta * cur_global_q).normalized())


func _apply_head_look_at_ball() -> void:
	if _skeleton == null or _head_bone_idx < 0 or _bound_ball == null or not is_instance_valid(_bound_ball):
		return
	var bpos: Vector3 = (_bound_ball as Node3D).global_position
	var skel_xf: Transform3D = _skeleton.global_transform
	var head_world: Vector3 = skel_xf * _skeleton.get_bone_global_pose(_head_bone_idx).origin
	var to_ball: Vector3 = bpos - head_world
	var dist_sq: float = to_ball.length_squared()
	if dist_sq < 0.25 or dist_sq > 18.0 * 18.0:
		return
	var local_dir: Vector3 = skel_xf.basis.inverse() * to_ball.normalized()
	if local_dir.z < -0.25:
		return
	var yaw: float = clampf(atan2(local_dir.x, maxf(0.15, local_dir.z)) * 0.35, -0.35, 0.35)
	var pitch: float = clampf(-atan2(local_dir.y, maxf(0.25, Vector2(local_dir.x, local_dir.z).length())) * 0.28, -0.22, 0.28)
	var q_look := (Quaternion(Vector3.UP, yaw) * Quaternion(Vector3.RIGHT, pitch)).normalized()
	var parent_idx: int = _skeleton.get_bone_parent(_head_bone_idx)
	var parent_q: Quaternion = _skeleton.get_bone_global_pose(parent_idx).basis.get_rotation_quaternion() if parent_idx >= 0 else Quaternion.IDENTITY
	var cur_q: Quaternion = _skeleton.get_bone_global_pose(_head_bone_idx).basis.get_rotation_quaternion()
	_skeleton.set_bone_pose_rotation(_head_bone_idx, (parent_q.inverse() * q_look * cur_q).normalized())


func _apply_celebration_arms() -> void:
	if _skeleton == null:
		return
	_celebrate_time += _last_frame_delta if _last_frame_delta > 0.0 else 0.016
	var pump: float = sin(_celebrate_time * 9.0) * 0.16
	if _upper_arm_l_idx >= 0:
		var q_l := Quaternion(Vector3.FORWARD, -2.05 + pump).normalized()
		_skeleton.set_bone_pose_rotation(_upper_arm_l_idx, _skeleton.get_bone_pose_rotation(_upper_arm_l_idx).slerp(q_l, 0.72))
	if _upper_arm_r_idx >= 0:
		var q_r := Quaternion(Vector3.FORWARD, 2.05 - pump).normalized()
		_skeleton.set_bone_pose_rotation(_upper_arm_r_idx, _skeleton.get_bone_pose_rotation(_upper_arm_r_idx).slerp(q_r, 0.72))


func _apply_dynamic_pelvis_and_breathing(dt: float) -> void:
	if _skeleton == null or _hips_bone_idx < 0:
		return
	var safe_dt: float = clampf(dt, 0.0, 0.05)
	var cut_intensity: float = clampf(absf(_lean_rad.y) / maxf(0.01, LEAN_ROLL_MAX_RAD), 0.0, 1.0)
	var target_drop: float = -0.052 * cut_intensity if _current_state != STATE_IDLE else 0.0
	_pelvis_drop_cur = lerpf(_pelvis_drop_cur, target_drop, clampf(safe_dt * 12.0, 0.0, 1.0))
	var breath_y: float = 0.0
	if _current_state == STATE_IDLE and not is_action_active() and not _celebrating:
		_idle_breath_time += safe_dt
		breath_y = sin(_idle_breath_time * 2.1) * 0.0065
		if _chest_bone_idx >= 0:
			_apply_additive_lean_to_bone(_chest_bone_idx, sin(_idle_breath_time * 2.1) * 0.022, sin(_idle_breath_time * 1.05) * 0.014)
	var total_dy: float = _pelvis_drop_cur + breath_y
	if absf(total_dy) > 0.0005:
		var hp: Vector3 = _skeleton.get_bone_pose_position(_hips_bone_idx)
		if is_finite(hp.x) and is_finite(hp.y) and is_finite(hp.z):
			_skeleton.set_bone_pose_position(_hips_bone_idx, Vector3(hp.x, hp.y + total_dy, hp.z))


func _apply_locomotion_foot_plant(dt: float) -> void:
	if _skeleton == null or _foot_l_idx < 0 or _foot_r_idx < 0:
		return
	var speed: float = _last_speed_ratio * NOMINAL_SPEED_SPRINT
	if is_action_active() or _celebrating or speed < 0.12 or speed > 1.8:
		_plant_locked_l = false
		_plant_locked_r = false
		_plant_weight_l = maxf(0.0, _plant_weight_l - dt * 10.0)
		_plant_weight_r = maxf(0.0, _plant_weight_r - dt * 10.0)
		return
	var skel_xf: Transform3D = _skeleton.global_transform
	var fl_w: Vector3 = skel_xf * _skeleton.get_bone_global_pose(_foot_l_idx).origin
	var fr_w: Vector3 = skel_xf * _skeleton.get_bone_global_pose(_foot_r_idx).origin
	var fl_sole_y: float = fl_w.y - SOLE_FOOT_OFFSET_Y
	var fr_sole_y: float = fr_w.y - SOLE_FOOT_OFFSET_Y

	if fl_sole_y < 0.048:
		if not _plant_locked_l:
			_plant_locked_l = true
			_plant_anchor_l = Vector3(fl_w.x, maxf(0.0, fl_sole_y), fl_w.z)
		var drift_l: float = Vector2(fl_w.x - _plant_anchor_l.x, fl_w.z - _plant_anchor_l.z).length()
		if drift_l > 0.09:
			_plant_locked_l = false
			_plant_weight_l = maxf(0.0, _plant_weight_l - dt * 12.0)
		else:
			_plant_weight_l = minf(0.42, _plant_weight_l + dt * 12.0)
	else:
		_plant_locked_l = false
		_plant_weight_l = maxf(0.0, _plant_weight_l - dt * 12.0)

	if fr_sole_y < 0.048:
		if not _plant_locked_r:
			_plant_locked_r = true
			_plant_anchor_r = Vector3(fr_w.x, maxf(0.0, fr_sole_y), fr_w.z)
		var drift_r: float = Vector2(fr_w.x - _plant_anchor_r.x, fr_w.z - _plant_anchor_r.z).length()
		if drift_r > 0.09:
			_plant_locked_r = false
			_plant_weight_r = maxf(0.0, _plant_weight_r - dt * 12.0)
		else:
			_plant_weight_r = minf(0.42, _plant_weight_r + dt * 12.0)
	else:
		_plant_locked_r = false
		_plant_weight_r = maxf(0.0, _plant_weight_r - dt * 12.0)

	if _plant_weight_l > 0.02:
		_foot_ik.solve_leg(_skeleton, FootIKSolver.SIDE_LEFT, _plant_anchor_l, _plant_weight_l, true)
	if _plant_weight_r > 0.02:
		_foot_ik.solve_leg(_skeleton, FootIKSolver.SIDE_RIGHT, _plant_anchor_r, _plant_weight_r, true)


func set_celebrating(enabled: bool) -> void:
	_celebrating = enabled
	if enabled:
		_celebrate_time = 0.0
		_fire_action(ACTION_CELEBRATE_RUN, PRIORITY_KICK, 1.0, FootIKSolver.SIDE_RIGHT)


func on_throw_in_started() -> void:
	_ensure_animation_setup()
	_abort_kick_charge()
	if _anim_initialized and _anim_tree != null:
		_anim_tree.set(UPPER_TRANS_REQ_PARAM, String(ACTION_THROW_IN))
		_anim_tree.set(UPPER_ONESHOT_REQ_PARAM, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


func is_celebrating() -> bool:
	return _celebrating


func _apply_additive_lean_to_bone(bone_idx: int, pitch_rad: float, roll_rad: float) -> void:
	if bone_idx < 0:
		return
	# In ModelRoot glTF space: +Z is forward, +Y is up, -X is player right.
	# Rotating +Y around +X by +pitch tilts forward (+Z).
	# Rotating +Y around +Z by +roll tilts right (-X).
	var q_delta := (Quaternion(Vector3.BACK, roll_rad) * Quaternion(Vector3.RIGHT, pitch_rad)).normalized()
	var parent_idx: int = _skeleton.get_bone_parent(bone_idx)
	var parent_q: Quaternion = Quaternion.IDENTITY
	if parent_idx >= 0:
		parent_q = _skeleton.get_bone_global_pose(parent_idx).basis.get_rotation_quaternion()
	var cur_global_q: Quaternion = _skeleton.get_bone_global_pose(bone_idx).basis.get_rotation_quaternion()
	var new_local_q: Quaternion = (parent_q.inverse() * q_delta * cur_global_q).normalized()
	_skeleton.set_bone_pose_rotation(bone_idx, new_local_q)


func update_locomotion(
	horizontal_velocity: Vector3,
	speed_band: StringName,
	facing_forward: Vector3,
	delta: float,
) -> void:
	_ensure_animation_setup()
	if not _anim_initialized or _anim_tree == null or _sm_playback == null:
		return

	var vel := Vector3(horizontal_velocity.x, 0.0, horizontal_velocity.z)
	var fwd := Vector3(facing_forward.x, 0.0, facing_forward.z)
	fwd = fwd.normalized() if fwd.length_squared() > 0.0001 else Vector3.RIGHT
	# Player local +X is forward, +Z is right, -Z is left.
	var right := Vector3(-fwd.z, 0.0, fwd.x)

	var speed: float = vel.length()
	var yaw_rate: float = 0.0
	if delta > 0.0:
		if _has_prev_facing_fwd:
			var yaw_delta: float = _prev_facing_fwd.signed_angle_to(fwd, Vector3.UP)
			yaw_rate = yaw_delta / maxf(0.008, delta)
			var target_lead: float = clampf(yaw_rate * 0.085, -0.36, 0.36)
			_turn_lead_yaw = lerpf(_turn_lead_yaw, target_lead, 1.0 - exp(-10.0 * delta))
		else:
			_turn_lead_yaw = lerpf(_turn_lead_yaw, 0.0, 1.0 - exp(-12.0 * delta))
		_prev_facing_fwd = fwd
		_has_prev_facing_fwd = true

		_last_frame_delta = delta
		if _has_prev_velocity:
			var raw_accel: Vector3 = (vel - _prev_velocity) / delta
			var a_fwd: float = clampf(raw_accel.dot(fwd), -LEAN_ACCEL_CLAMP, LEAN_ACCEL_CLAMP)
			var a_right: float = clampf(raw_accel.dot(right), -LEAN_ACCEL_CLAMP, LEAN_ACCEL_CLAMP)
			# Subtle steady-state forward athletic pitch + centripetal banking roll into curves.
			var cruise_pitch: float = clampf((speed - 2.0) * 0.012, 0.0, 0.085)
			var bank_roll: float = clampf(-yaw_rate * minf(speed, 7.5) * 0.016, -0.22, 0.22)
			_target_lean_rad = Vector2(
				clampf(a_fwd * LEAN_PITCH_GAIN + cruise_pitch, LEAN_PITCH_MIN_RAD, LEAN_PITCH_MAX_RAD),
				clampf(a_right * LEAN_ROLL_GAIN + bank_roll, -LEAN_ROLL_MAX_RAD, LEAN_ROLL_MAX_RAD),
			)
		else:
			_has_prev_velocity = true
			_target_lean_rad = Vector2.ZERO
		var smooth_w: float = 1.0 - exp(-LEAN_SMOOTH_RATE * delta)
		_lean_rad = _lean_rad.lerp(_target_lean_rad, smooth_w)
		_prev_velocity = vel

	_pivot_turn_cooldown = maxf(0.0, _pivot_turn_cooldown - maxf(0.0, delta))
	_hard_stop_cooldown = maxf(0.0, _hard_stop_cooldown - maxf(0.0, delta))
	if _prev_loco_speed >= HARD_STOP_PREV_MIN_SPEED and speed <= HARD_STOP_MAX_SPEED and _hard_stop_cooldown <= 0.0:
		var stop_foot: StringName = FootIKSolver.SIDE_RIGHT
		if _has_prev_travel_dir and speed > 0.01:
			var cur_dir: Vector3 = vel / speed
			stop_foot = FootIKSolver.SIDE_LEFT if _prev_travel_dir.cross(cur_dir).y >= 0.0 else FootIKSolver.SIDE_RIGHT
		_fire_action(ACTION_HARD_STOP, PRIORITY_DRIBBLE, 1.0, stop_foot)
		_hard_stop_cooldown = HARD_STOP_COOLDOWN
	_prev_loco_speed = speed
	if speed < MIN_MOVE_SPEED:
		_low_speed_elapsed += maxf(0.0, delta)
		if _has_prev_travel_dir and _low_speed_elapsed <= ZERO_CROSS_IDLE_GRACE:
			return
		_has_prev_travel_dir = false
		_facing_travel_angle = 0.0
		_lateral_ratio = 0.0
		_last_speed_ratio = 0.0
		if delta > 0.0:
			var idle_ts_w: float = 1.0 - exp(-TIME_SCALE_SMOOTH_RATE * delta)
			_last_time_scale = lerpf(_last_time_scale, 1.0, idle_ts_w)
		else:
			_last_time_scale = 1.0
		if _current_state != STATE_IDLE:
			_current_state = STATE_IDLE
			_sm_playback.travel(STATE_IDLE)
		_target_blend_pos_2d = Vector2.ZERO
		if delta > 0.0:
			_blend_pos_2d = _blend_pos_2d.lerp(_target_blend_pos_2d, 1.0 - exp(-14.0 * delta))
		else:
			_blend_pos_2d = _target_blend_pos_2d
		_anim_tree.set(LOCO_2D_POS_PARAM, _blend_pos_2d)
		_anim_tree.set(TIME_SCALE_PARAM, _last_time_scale)
		return

	var dipped_low_speed: bool = _low_speed_elapsed > 0.0
	_low_speed_elapsed = 0.0
	_last_speed_ratio = clampf(speed / NOMINAL_SPEED_SPRINT, 0.0, 1.0)
	var vel_dir: Vector3 = vel / speed
	var is_sharp_reversal: bool = (
		_has_prev_travel_dir
		and _pivot_turn_cooldown <= 0.0
		and vel_dir.dot(_prev_travel_dir) <= PIVOT_TURN_MAX_DOT
	)
	if speed >= PIVOT_TURN_MIN_SPEED:
		if is_sharp_reversal:
			var pivot_foot: StringName = FootIKSolver.SIDE_LEFT if _prev_travel_dir.cross(vel_dir).y >= 0.0 else FootIKSolver.SIDE_RIGHT
			var turn_action: StringName = ACTION_SPRINT_CUT_TURN if speed >= 5.2 else ACTION_PIVOT_TURN
			_fire_action(turn_action, PRIORITY_DRIBBLE, 1.0, pivot_foot)
			_pivot_turn_cooldown = PIVOT_TURN_COOLDOWN
		_prev_travel_dir = vel_dir
		_has_prev_travel_dir = true
	elif dipped_low_speed and is_sharp_reversal:
		var pivot_foot: StringName = FootIKSolver.SIDE_LEFT if _prev_travel_dir.cross(vel_dir).y >= 0.0 else FootIKSolver.SIDE_RIGHT
		_fire_action(ACTION_PIVOT_TURN, PRIORITY_DRIBBLE, 1.0, pivot_foot)
		_pivot_turn_cooldown = PIVOT_TURN_COOLDOWN
		_prev_travel_dir = vel_dir
		_has_prev_travel_dir = true
	var dot_fwd: float = vel_dir.dot(fwd)
	var dot_right: float = vel_dir.dot(right)
	_facing_travel_angle = atan2(dot_right, dot_fwd)
	_lateral_ratio = dot_right

	var effective_band: StringName = speed_band
	if effective_band != BAND_CLOSE and effective_band != BAND_JOG and effective_band != BAND_SPRINT:
		effective_band = _infer_speed_band(speed)

	var is_pure_strafe: bool = absf(dot_right) > 0.7 and absf(dot_fwd) <= 0.35
	var is_dribbling_now: bool = is_dribble_touch_active() or _ik_mode == IK_MODE_DRIBBLE
	var target_state: StringName
	var nominal_speed: float
	if speed_band == BAND_CLOSE and speed < 1.2 and not is_dribbling_now:
		target_state = STATE_JOCKEY_STANCE
		nominal_speed = NOMINAL_SPEED_JOCKEY
	elif is_pure_strafe:
		if speed_band == BAND_CLOSE:
			target_state = STATE_CLOSE
			nominal_speed = NOMINAL_SPEED_CLOSE
		else:
			target_state = STATE_STRAFE_LEFT if dot_right < 0.0 else STATE_STRAFE_RIGHT
			nominal_speed = NOMINAL_SPEED_STRAFE
	elif dot_fwd < -0.35:
		target_state = STATE_BACKPEDAL
		nominal_speed = NOMINAL_SPEED_BACKPEDAL
	elif speed < 2.2 and speed_band != BAND_CLOSE:
		target_state = STATE_WALK
		nominal_speed = NOMINAL_SPEED_WALK
	else:
		target_state = _band_to_state(effective_band)
		nominal_speed = _band_nominal_speed(effective_band)
	var rate: float = clampf(speed / nominal_speed, TIME_SCALE_MIN, TIME_SCALE_MAX)
	if (
		dot_fwd < -0.15
		and target_state != STATE_BACKPEDAL
		and target_state != STATE_STRAFE_LEFT
		and target_state != STATE_STRAFE_RIGHT
		and target_state != STATE_JOCKEY_STANCE
	):
		rate = -rate

	if delta > 0.0:
		var ts_w: float = 1.0 - exp(-TIME_SCALE_SMOOTH_RATE * delta)
		_last_time_scale = lerpf(_last_time_scale, rate, ts_w)
	else:
		_last_time_scale = rate
	if _current_state != target_state:
		_current_state = target_state
		_sm_playback.travel(target_state)
	var norm_spd: float = clampf(speed / NOMINAL_SPEED_SPRINT, 0.0, 1.0)
	_target_blend_pos_2d = Vector2(clampf(dot_right * norm_spd * 1.15, -1.0, 1.0), clampf(dot_fwd * norm_spd * 1.15, -1.0, 1.0))
	if delta > 0.0:
		_blend_pos_2d = _blend_pos_2d.lerp(_target_blend_pos_2d, 1.0 - exp(-14.0 * delta))
	else:
		_blend_pos_2d = _target_blend_pos_2d
	_anim_tree.set(LOCO_2D_POS_PARAM, _blend_pos_2d)
	_anim_tree.set(TIME_SCALE_PARAM, _last_time_scale)


func _is_impact_action(action_name: StringName) -> bool:
	return (
		action_name == ACTION_KICK_PASS
		or action_name == ACTION_KICK_SHOT
		or action_name == ACTION_KICK_LOB
		or action_name == ACTION_TURN_KICK
		or action_name == ACTION_SIDE_VOLLEY
		or action_name == ACTION_CURL_STRIKE
		or action_name == ACTION_BACKHEEL_PASS
		or action_name == ACTION_HEADER_STAND
		or action_name == ACTION_HEADER_JUMP
		or action_name == ACTION_STANDING_TACKLE
		or action_name == ACTION_SLIDE_TACKLE
	)


func _is_kick_action(action_name: StringName) -> bool:
	return (
		action_name == ACTION_KICK_PASS
		or action_name == ACTION_KICK_SHOT
		or action_name == ACTION_KICK_LOB
		or action_name == ACTION_TURN_KICK
		or action_name == ACTION_SIDE_VOLLEY
		or action_name == ACTION_CURL_STRIKE
		or action_name == ACTION_BACKHEEL_PASS
		or action_name == ACTION_HEADER_STAND
		or action_name == ACTION_HEADER_JUMP
	)


func _sync_action_state() -> void:
	if not _anim_initialized or _anim_tree == null:
		return
	var active_val: Variant = _anim_tree.get(ACTION_ONESHOT_ACTIVE_PARAM)
	if bool(active_val):
		_action_fire_pending = false
		if _is_kick_action(_active_action_name):
			var base_settle: float = HEADER_JUMP_SETTLE_SEC if _active_action_name == ACTION_HEADER_JUMP else KICK_ACTION_SETTLE_SEC
			var settle_limit: float = base_settle / maxf(0.25, _active_action_time_scale)
			if _active_action_elapsed >= settle_limit:
				_active_action_name = &""
				_active_action_foot = &""
				_active_action_priority = PRIORITY_NONE
				_active_action_elapsed = 0.0
				_active_action_time_scale = 1.0
				_anim_tree.set(ACTION_ONESHOT_REQ_PARAM, AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT)
	elif not _action_fire_pending and _active_action_name != &"":
		_active_action_name = &""
		_active_action_foot = &""
		_active_action_priority = PRIORITY_NONE
		_active_action_elapsed = 0.0
		_active_action_time_scale = 1.0


func _can_trigger_action(priority: int) -> bool:
	_sync_action_state()
	if _active_action_name == &"" or _active_action_priority == PRIORITY_NONE:
		return true
	return priority >= _active_action_priority


func _fire_action(action_name: StringName, priority: int, time_scale: float = 1.0, foot_side: StringName = &"R") -> bool:
	_ensure_animation_setup()
	if not _anim_initialized or _anim_tree == null:
		return false
	if not _can_trigger_action(priority):
		return false
	var resolved_foot: StringName = FootIKSolver.SIDE_LEFT if foot_side == FootIKSolver.SIDE_LEFT else FootIKSolver.SIDE_RIGHT
	var clip_request: String = String(action_name) + ("_L" if resolved_foot == FootIKSolver.SIDE_LEFT else "")
	var clamped_scale: float = clampf(time_scale, 0.25, 3.0)
	_active_action_name = action_name
	_active_action_foot = resolved_foot
	_active_action_priority = priority
	_active_action_elapsed = 0.0
	_active_action_time_scale = clamped_scale
	_action_fire_pending = true
	_anim_tree.set(ACTION_TRANS_REQ_PARAM, clip_request)
	_anim_tree.set(ACTION_SCALE_PARAM, clamped_scale)
	_anim_tree.set(ACTION_ONESHOT_REQ_PARAM, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	return true


func _abort_kick_charge() -> void:
	_kick_charge_active = false
	_kick_charge_progress = 0.0
	_kick_charge_blend = 0.0
	if _anim_initialized and _anim_tree != null:
		_anim_tree.set(KICK_CHARGE_BLEND_PARAM, 0.0)


func update_kick_charge(is_charging: bool, charge: float, _delta: float) -> void:
	_ensure_animation_setup()
	if not _anim_initialized or _anim_tree == null:
		return
	# Keep running/dribbling locomotion fluid while charging power; kick animation fires only on release.
	if is_charging:
		_kick_charge_active = true
		_kick_charge_progress = clampf(charge, 0.0, 1.0)
	else:
		_kick_charge_active = false
		_kick_charge_progress = 0.0
	_kick_charge_blend = 0.0
	_anim_tree.set(KICK_CHARGE_BLEND_PARAM, 0.0)


func _get_player_pose_refs() -> Array:
	var parent_node := get_parent() as Node3D
	var player_pos: Vector3 = parent_node.global_position if parent_node != null else global_position
	var facing_fwd: Vector3 = Vector3.RIGHT
	if parent_node != null and parent_node.has_method("get_facing_direction"):
		var raw_fwd: Variant = parent_node.call("get_facing_direction")
		if raw_fwd is Vector3:
			facing_fwd = raw_fwd as Vector3
	elif parent_node != null:
		facing_fwd = parent_node.global_transform.basis.x
	else:
		facing_fwd = global_transform.basis.x
	return [player_pos, facing_fwd]


func _resolve_flat_dir(raw_dir: Vector3, fallback_fwd: Vector3) -> Vector3:
	var flat := Vector3(raw_dir.x, 0.0, raw_dir.z)
	if flat.length_squared() > 0.0001:
		return flat.normalized()
	var fb := Vector3(fallback_fwd.x, 0.0, fallback_fwd.z)
	return fb.normalized() if fb.length_squared() > 0.0001 else Vector3.RIGHT


func _kick_type_to_action(kick_type: StringName) -> StringName:
	match kick_type:
		&"pass":
			return ACTION_KICK_PASS
		&"lob":
			return ACTION_KICK_LOB
		&"tackle":
			return ACTION_STANDING_TACKLE
		_:
			return ACTION_KICK_SHOT


func trigger_dribble_touch(touch_interval: float, foot_side: StringName = &"R") -> void:
	_ensure_animation_setup()
	if not _anim_initialized or _anim_tree == null:
		return
	var safe_interval: float = clampf(touch_interval, 0.14, 0.80)
	var target_duration: float = safe_interval * DRIBBLE_TOUCH_INTERVAL_FACTOR
	var scale: float = clampf(_dribble_touch_base_length / maxf(0.05, target_duration), DRIBBLE_TOUCH_SCALE_MIN, DRIBBLE_TOUCH_SCALE_MAX)
	_last_dribble_touch_scale = scale
	# Skip lower-body one-shot during high-speed sprints to keep stride completely fluid.
	if _last_speed_ratio * NOMINAL_SPEED_SPRINT > 6.0:
		return
	# Route DribbleTouch to lower-body masked one-shot so upper-body lean and arm swing never stutter.
	var resolved_foot: StringName = FootIKSolver.SIDE_LEFT if foot_side == FootIKSolver.SIDE_LEFT else FootIKSolver.SIDE_RIGHT
	var clip_request: String = String(ACTION_DRIBBLE_TOUCH) + ("_L" if resolved_foot == FootIKSolver.SIDE_LEFT else "")
	_anim_tree.set(LOWER_TRANS_REQ_PARAM, clip_request)
	_anim_tree.set(LOWER_SCALE_PARAM, clampf(scale, 0.25, 3.0))
	_anim_tree.set(LOWER_ONESHOT_REQ_PARAM, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


func is_dribble_touch_active() -> bool:
	_sync_action_state()
	if _anim_initialized and _anim_tree != null and bool(_anim_tree.get(LOWER_ONESHOT_ACTIVE_PARAM)):
		return true
	return _active_action_name == ACTION_DRIBBLE_TOUCH and is_action_active()


func get_dribble_touch_time_scale() -> float:
	return _last_dribble_touch_scale


func on_dribble_touched(contact_world_pos: Vector3, push_dir: Vector3, touch_interval: float) -> void:
	_ensure_animation_setup()
	if not _can_trigger_action(PRIORITY_DRIBBLE):
		return

	var refs: Array = _get_player_pose_refs()
	var player_pos: Vector3 = refs[0] as Vector3
	var facing_fwd: Vector3 = refs[1] as Vector3
	var flat_push: Vector3 = _resolve_flat_dir(push_dir, facing_fwd)

	# Ball.dribble_touched emits contact_world_pos already on the ball surface facing the player.
	# Pull back only by small boot clearance so the boot kisses the ball shell without clipping in.
	var target: Vector3 = contact_world_pos - flat_push * IK_BOOT_CLEARANCE
	target.y = maxf(0.0, target.y)
	var selected_foot: StringName = _foot_ik.select_foot_for_ball(player_pos, facing_fwd, contact_world_pos, IK_FOOT_DEADZONE)
	_ik_active_foot = selected_foot
	_ik_target_world = target
	trigger_dribble_touch(touch_interval, _ik_active_foot)

	var safe_interval: float = clampf(touch_interval, 0.14, 0.80)
	var total_dur: float = safe_interval * DRIBBLE_TOUCH_INTERVAL_FACTOR
	var is_fast_sprint: bool = (_last_speed_ratio * NOMINAL_SPEED_SPRINT) > 6.0
	_ik_mode = IK_MODE_DRIBBLE
	_ik_peak_weight = 0.45 if is_fast_sprint else 0.58
	_ik_attack_dur = maxf(0.02, total_dur * IK_ATTACK_SHARE)
	_ik_hold_dur = maxf(0.015, total_dur * IK_HOLD_SHARE)
	_ik_release_dur = maxf(0.03, total_dur * IK_RELEASE_SHARE)
	_ik_elapsed = 0.0
	_ik_weight = 0.0
	_ik_active = true


func on_ball_received(contact_world_pos: Vector3, out_dir: Vector3, _receive_speed: float) -> void:
	_ensure_animation_setup()
	if not _can_trigger_action(PRIORITY_RECEIVE):
		return

	var refs: Array = _get_player_pose_refs()
	var player_pos: Vector3 = refs[0] as Vector3
	var facing_fwd: Vector3 = refs[1] as Vector3
	var flat_out: Vector3 = _resolve_flat_dir(out_dir, facing_fwd)
	var selected_foot: StringName = _foot_ik.select_foot_for_ball(player_pos, facing_fwd, contact_world_pos, IK_FOOT_DEADZONE)
	var rel_y: float = contact_world_pos.y - player_pos.y
	if rel_y >= CHEST_TRAP_MIN_REL_Y and rel_y <= CHEST_TRAP_MAX_REL_Y:
		if _fire_action(ACTION_CHEST_TRAP, PRIORITY_RECEIVE, 1.0, selected_foot):
			_ik_active = false
			_ik_mode = IK_MODE_NONE
			_ik_weight = 0.0
		return
	if not _fire_action(ACTION_RECEIVE_CUSHION, PRIORITY_RECEIVE, 1.0, selected_foot):
		return

	var target: Vector3 = contact_world_pos - flat_out * IK_BOOT_CLEARANCE
	target.y = maxf(0.0, target.y)
	_ik_target_world = target
	_ik_active_foot = selected_foot
	_ik_mode = IK_MODE_RECEIVE
	_ik_peak_weight = IK_ACTION_PEAK_WEIGHT
	_ik_attack_dur = IK_RECEIVE_ATTACK_DUR
	_ik_hold_dur = IK_RECEIVE_HOLD_DUR
	_ik_release_dur = IK_RECEIVE_RELEASE_DUR
	_ik_elapsed = 0.0
	_ik_weight = 0.0
	_ik_active = true


func _normalize_foot_side(side: StringName) -> StringName:
	var s: String = String(side).to_upper()
	if s == "L" or s == "LEFT":
		return FootIKSolver.SIDE_LEFT
	return FootIKSolver.SIDE_RIGHT


func on_standing_tackle_started(lunge_dir: Vector3) -> void:
	_ensure_animation_setup()
	_abort_kick_charge()
	var refs: Array = _get_player_pose_refs()
	var player_pos: Vector3 = refs[0] as Vector3
	var facing_fwd: Vector3 = refs[1] as Vector3
	var flat_lunge: Vector3 = _resolve_flat_dir(lunge_dir, facing_fwd)
	var foot_side: StringName = FootIKSolver.SIDE_RIGHT
	if _bound_ball != null and is_instance_valid(_bound_ball) and _bound_ball is Node3D:
		foot_side = _foot_ik.select_foot_for_ball(player_pos, flat_lunge, (_bound_ball as Node3D).global_position, IK_FOOT_DEADZONE)
	_fire_action(ACTION_STANDING_TACKLE, PRIORITY_KICK, 1.0, foot_side)


func on_slide_tackle_started(lunge_dir: Vector3 = Vector3.ZERO) -> void:
	_ensure_animation_setup()
	_abort_kick_charge()
	var refs: Array = _get_player_pose_refs()
	var player_pos: Vector3 = refs[0] as Vector3
	var facing_fwd: Vector3 = refs[1] as Vector3
	var flat_lunge: Vector3 = _resolve_flat_dir(lunge_dir, facing_fwd)
	var foot_side: StringName = FootIKSolver.SIDE_RIGHT
	if _bound_ball != null and is_instance_valid(_bound_ball) and _bound_ball is Node3D:
		foot_side = _foot_ik.select_foot_for_ball(player_pos, flat_lunge, (_bound_ball as Node3D).global_position, IK_FOOT_DEADZONE)
	if _fire_action(ACTION_SLIDE_TACKLE, PRIORITY_KICK, 1.0, foot_side):
		_ik_active = false
		_ik_mode = IK_MODE_NONE
		_ik_weight = 0.0


func on_skill_move_started(skill_name: StringName, side: StringName = &"R") -> void:
	_ensure_animation_setup()
	var action_name: StringName = &""
	match String(skill_name).to_lower():
		"step_over", "stepover":
			action_name = ACTION_STEP_OVER
		"body_feint", "bodyfeint", "feint":
			action_name = ACTION_BODY_FEINT
		"roulette_turn", "rouletteturn", "roulette":
			action_name = ACTION_ROULETTE_TURN
		"heel_chop", "heelchop":
			action_name = ACTION_HEEL_CHOP
		"ball_roll", "ballroll":
			action_name = ACTION_BALL_ROLL
		_:
			return
	_fire_action(action_name, PRIORITY_RECEIVE, 1.0, _normalize_foot_side(side))


func on_tackle_staggered(_duration: float = 0.0) -> void:
	_ensure_animation_setup()
	_abort_kick_charge()
	if _fire_action(ACTION_STAGGER_RECOVER, PRIORITY_KICK, 1.0, FootIKSolver.SIDE_RIGHT):
		_ik_active = false
		_ik_mode = IK_MODE_NONE
		_ik_weight = 0.0


func on_shoulder_barge_started(side: StringName = &"R") -> void:
	_ensure_animation_setup()
	var norm_side: StringName = _normalize_foot_side(side)
	# Also fire upper-body masked barge so running legs stay uninterrupted.
	if _anim_initialized and _anim_tree != null:
		var u_req: String = String(ACTION_SHOULDER_BARGE) + ("_L" if norm_side == FootIKSolver.SIDE_LEFT else "")
		_anim_tree.set(UPPER_TRANS_REQ_PARAM, u_req)
		_anim_tree.set(UPPER_ONESHOT_REQ_PARAM, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	_fire_action(ACTION_SHOULDER_BARGE, PRIORITY_RECEIVE, 1.0, norm_side)


func on_kick_executed(contact_world_pos: Vector3, kick_dir: Vector3, kick_type: StringName, spin_vec: Vector3) -> void:
	_ensure_animation_setup()
	_abort_kick_charge()
	_sync_action_state()

	var refs: Array = _get_player_pose_refs()
	var player_pos: Vector3 = refs[0] as Vector3
	var facing_fwd: Vector3 = refs[1] as Vector3
	var flat_kick: Vector3 = _resolve_flat_dir(kick_dir, facing_fwd)

	var keep_playing_tackle: bool = (
		kick_type == &"tackle"
		and _active_action_name == ACTION_STANDING_TACKLE
		and (is_action_active() or _action_fire_pending)
	)
	var selected_foot: StringName
	var action_name: StringName = _active_action_name
	if keep_playing_tackle:
		if _active_action_foot != &"":
			selected_foot = _active_action_foot
		elif spin_vec.y > IK_SPIN_BIAS_THRESHOLD:
			selected_foot = FootIKSolver.SIDE_RIGHT
		elif spin_vec.y < -IK_SPIN_BIAS_THRESHOLD:
			selected_foot = FootIKSolver.SIDE_LEFT
		else:
			selected_foot = _foot_ik.select_foot_for_ball(player_pos, facing_fwd, contact_world_pos, IK_FOOT_DEADZONE)
	else:
		if not _can_trigger_action(PRIORITY_KICK):
			return
		var facing_flat: Vector3 = _resolve_flat_dir(facing_fwd, Vector3.RIGHT)
		var right := Vector3(-facing_flat.z, 0.0, facing_flat.x)
		var rel_y: float = contact_world_pos.y - player_pos.y
		var kick_angle: float = atan2(flat_kick.dot(right), flat_kick.dot(facing_flat))
		if kick_type == &"tackle":
			action_name = ACTION_STANDING_TACKLE
		elif rel_y >= HEADER_JUMP_MIN_REL_Y:
			action_name = ACTION_HEADER_JUMP
		elif rel_y >= HEADER_STAND_MIN_REL_Y:
			action_name = ACTION_HEADER_STAND
		elif rel_y >= SIDE_VOLLEY_MIN_REL_Y:
			action_name = ACTION_SIDE_VOLLEY
		elif kick_type == &"pass" and absf(kick_angle) > BACKHEEL_MIN_ANGLE_RAD:
			action_name = ACTION_BACKHEEL_PASS
		elif absf(kick_angle) >= TURN_KICK_MIN_ANGLE_RAD:
			action_name = ACTION_TURN_KICK
		elif kick_type == &"shot" and absf(spin_vec.y) >= CURL_STRIKE_MIN_SPIN:
			action_name = ACTION_CURL_STRIKE
		else:
			action_name = _kick_type_to_action(kick_type)
		# Spin-side foot bias: left curl (+Y spin > 1.0) -> R foot; right curl (<-1.0) -> L foot.
		if spin_vec.y > IK_SPIN_BIAS_THRESHOLD:
			selected_foot = FootIKSolver.SIDE_RIGHT
		elif spin_vec.y < -IK_SPIN_BIAS_THRESHOLD:
			selected_foot = FootIKSolver.SIDE_LEFT
		elif action_name == ACTION_TURN_KICK or action_name == ACTION_BACKHEEL_PASS:
			selected_foot = FootIKSolver.SIDE_RIGHT if kick_angle >= 0.0 else FootIKSolver.SIDE_LEFT
		else:
			selected_foot = _foot_ik.select_foot_for_ball(player_pos, facing_fwd, contact_world_pos, IK_FOOT_DEADZONE)
		if not _fire_action(action_name, PRIORITY_KICK, 1.0, selected_foot):
			return

	if action_name == ACTION_HEADER_STAND or action_name == ACTION_HEADER_JUMP:
		_ik_active = false
		_ik_mode = IK_MODE_NONE
		_ik_weight = 0.0
		return

	var target: Vector3 = contact_world_pos - flat_kick * IK_KICK_BOOT_CLEARANCE
	target.y = maxf(0.0, target.y)
	_ik_target_world = target
	_ik_active_foot = selected_foot
	_ik_mode = IK_MODE_KICK
	_ik_peak_weight = IK_ACTION_PEAK_WEIGHT
	_ik_attack_dur = IK_KICK_ATTACK_DUR
	_ik_hold_dur = IK_KICK_HOLD_DUR
	_ik_release_dur = IK_KICK_RELEASE_DUR
	_ik_elapsed = 0.0
	_ik_weight = 0.0
	_ik_active = true


func get_active_action_name() -> StringName:
	_sync_action_state()
	return _active_action_name


func get_active_action_foot() -> StringName:
	_sync_action_state()
	return _active_action_foot


func get_active_action_priority() -> int:
	_sync_action_state()
	return _active_action_priority


func is_action_active() -> bool:
	if not _anim_initialized or _anim_tree == null:
		return false
	var active_val: Variant = _anim_tree.get(ACTION_ONESHOT_ACTIVE_PARAM)
	return bool(active_val) if active_val != null else false


func is_kick_charge_active() -> bool:
	return _kick_charge_active


func get_kick_charge_progress() -> float:
	return _kick_charge_progress


func get_kick_charge_blend() -> float:
	return _kick_charge_blend


func get_foot_ik_mode() -> StringName:
	return _ik_mode


func step_ik_envelope(delta: float) -> void:
	_advance_ik_envelope(delta)


func step_arm_sync(delta: float) -> void:
	_arm_sync.update(delta)


func get_arm_sync_solver() -> ArmSyncSolver:
	return _arm_sync


func get_last_arm_sync_abduction_l() -> float:
	return _arm_sync.get_last_abduction_l()


func get_last_arm_sync_abduction_r() -> float:
	return _arm_sync.get_last_abduction_r()


func get_last_arm_sync_pitch_l() -> float:
	return _arm_sync.get_last_pitch_l()


func get_last_arm_sync_pitch_r() -> float:
	return _arm_sync.get_last_pitch_r()


func get_last_chest_yaw_delta() -> float:
	return _arm_sync.get_last_chest_yaw_delta()


func get_foot_ik_weight() -> float:
	return _ik_weight


func get_foot_ik_active_foot() -> StringName:
	return _ik_active_foot


func get_foot_ik_target_world() -> Vector3:
	if _ik_active and _foot_ik.get_active_foot() != &"":
		return _foot_ik.get_last_clamped_target_world()
	return _ik_target_world


func get_foot_ik_solver() -> FootIKSolver:
	return _foot_ik


func get_bound_ball() -> Node:
	return _bound_ball


func get_ball_radius() -> float:
	return _ball_radius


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


func get_facing_travel_angle() -> float:
	return _facing_travel_angle


func get_lateral_ratio() -> float:
	return _lateral_ratio


func get_last_time_scale() -> float:
	return _last_time_scale


func get_pose_smoother_delta_deg() -> float:
	return _pose_smoother.get_last_max_delta_deg()


func set_pose_smoothing_enabled(enabled: bool) -> void:
	_pose_smoother.set_enabled(enabled)


func get_procedural_lean() -> Vector2:
	return _lean_rad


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


func apply_kit_colors(jersey: Color, shorts: Color, socks: Color, boots: Color = Color(-1.0, 0.0, 0.0, 0.0)) -> void:
	_override_part_albedo("Mesh_Jersey", jersey)
	_override_part_albedo("Mesh_Shorts", shorts)
	_override_part_albedo("Mesh_Socks", socks)
	if boots.r >= 0.0:
		_override_part_albedo("Mesh_Boots", boots)


func apply_player_identity(profile: Dictionary) -> void:
	_ensure_cached()
	_identity_profile = profile.duplicate()
	var shirt_num: int = int(profile.get("number", 0))
	if shirt_num > 0:
		_phase_seed = float(shirt_num) * 1.731
		_idle_breath_time = _phase_seed
		_facial_style = int(profile.get("facial_style", shirt_num % 4))
	elif profile.has("facial_style"):
		_facial_style = int(profile["facial_style"])
	if profile.has("skin_color") and profile["skin_color"] is Color:
		_override_part_albedo("Mesh_Body", profile["skin_color"] as Color)
	if profile.has("hair_color") and profile["hair_color"] is Color:
		_override_part_albedo("Mesh_Hair", profile["hair_color"] as Color)
	if profile.has("boot_color") and profile["boot_color"] is Color:
		_override_part_albedo("Mesh_Boots", profile["boot_color"] as Color)
	if model_root != null and profile.has("height_scale"):
		var hs: float = clampf(float(profile["height_scale"]), 0.95, 1.06)
		var bs: float = clampf(float(profile.get("build_scale", hs)), 0.94, 1.07)
		model_root.scale = Vector3(bs, hs, bs)
	# Keep Mesh_Hair scale at Vector3.ONE (origin is at feet Y=0, scaling would offset hair off skull).
	if shirt_num > 0:
		_ensure_jersey_number_label(shirt_num, profile.get("number_color", Color.WHITE) as Color)
	_ensure_head_features(profile.get("hair_color", Color(0.14, 0.10, 0.08, 1.0)) as Color)
	_ensure_chest_crest(profile.get("crest_color", Color(0.95, 0.82, 0.22, 1.0)) as Color)


func _ensure_head_features(_hair_color: Color) -> void:
	# Facial features (almond eyes, orbital shadows, arched eyebrows, lips, beard/stubble)
	# are sculpted into Mesh_Body geometry and painted onto anatomical face UVs by KitMaterialBuilder.
	# Remove primitive floating spheres/boxes so close-ups look athletic instead of toy-like.
	if _skeleton == null or _head_bone_idx < 0:
		return
	if _head_features_attach == null:
		_head_features_attach = BoneAttachment3D.new()
		_head_features_attach.name = "HeadFeaturesAttach"
		_head_features_attach.bone_name = _skeleton.get_bone_name(_head_bone_idx)
		_skeleton.add_child(_head_features_attach)
	_eyebrow_mat = null


func _ensure_chest_crest(crest_color: Color) -> void:
	if _skeleton == null or _chest_bone_idx < 0:
		return
	if _jersey_bone_attach == null:
		_jersey_bone_attach = BoneAttachment3D.new()
		_jersey_bone_attach.name = "JerseyNumberAttach"
		_jersey_bone_attach.bone_name = _skeleton.get_bone_name(_chest_bone_idx)
		_skeleton.add_child(_jersey_bone_attach)
	if _crest_mat == null:
		var crest_mesh := QuadMesh.new()
		crest_mesh.size = Vector2(0.044, 0.052)
		_crest_mat = StandardMaterial3D.new()
		_crest_mat.albedo_color = crest_color
		_crest_mat.albedo_texture = KIT_MATERIAL_BUILDER.get_crest_texture()
		_crest_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		_crest_mat.alpha_scissor_threshold = 0.45
		_crest_mat.roughness = 0.56
		_crest_mat.metallic = 0.14
		crest_mesh.material = _crest_mat
		var crest := MeshInstance3D.new()
		crest.name = "ClubCrest"
		crest.mesh = crest_mesh
		# Flush woven shield badge on front-left chest in glTF space (+X left, +Z front).
		crest.position = Vector3(0.082, 0.072, 0.130)
		crest.rotation = Vector3(-0.08, 0.24, 0.0)
		crest.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_jersey_bone_attach.add_child(crest)
	else:
		_crest_mat.albedo_color = crest_color


func get_player_identity() -> Dictionary:
	return _identity_profile.duplicate()


func _ensure_jersey_number_label(shirt_num: int, num_color: Color = Color.WHITE) -> void:
	if _skeleton == null or _chest_bone_idx < 0:
		return
	if _jersey_bone_attach == null:
		_jersey_bone_attach = BoneAttachment3D.new()
		_jersey_bone_attach.name = "JerseyNumberAttach"
		_jersey_bone_attach.bone_name = _skeleton.get_bone_name(_chest_bone_idx)
		_skeleton.add_child(_jersey_bone_attach)
	if _jersey_number_label == null:
		_jersey_number_label = Label3D.new()
		_jersey_number_label.name = "JerseyNumber"
		_jersey_number_label.font_size = 76
		_jersey_number_label.outline_size = 10
		_jersey_number_label.outline_modulate = Color(0.05, 0.06, 0.08, 0.85)
		_jersey_number_label.pixel_size = 0.0028
		_jersey_number_label.double_sided = false
		_jersey_number_label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# ModelRoot faces +Z, so the back of the chest faces -Z.
		_jersey_number_label.position = Vector3(0.0, 0.04, -0.145)
		_jersey_number_label.rotation = Vector3(0.0, PI, 0.0)
		_jersey_bone_attach.add_child(_jersey_number_label)
	_jersey_number_label.text = str(shirt_num)
	_jersey_number_label.modulate = num_color


func _override_part_albedo(part_name: String, color: Color) -> void:
	var part := get_part_mesh(part_name)
	if part == null:
		return
	part.material_override = KIT_MATERIAL_BUILDER.make_for_part(part_name, color, _facial_style)


func reset_visual() -> void:
	_ensure_cached()
	_current_state = STATE_IDLE
	_facing_travel_angle = 0.0
	_lateral_ratio = 0.0
	_last_time_scale = 1.0
	_last_dribble_touch_scale = 1.0
	_active_action_name = &""
	_active_action_foot = &""
	_active_action_priority = PRIORITY_NONE
	_active_action_elapsed = 0.0
	_active_action_time_scale = 1.0
	_action_fire_pending = false
	_kick_charge_active = false
	_kick_charge_progress = 0.0
	_kick_charge_blend = 0.0
	_prev_velocity = Vector3.ZERO
	_has_prev_velocity = false
	_prev_facing_fwd = Vector3.RIGHT
	_has_prev_facing_fwd = false
	_turn_lead_yaw = 0.0
	_prev_travel_dir = Vector3.RIGHT
	_has_prev_travel_dir = false
	_pivot_turn_cooldown = 0.0
	_prev_loco_speed = 0.0
	_hard_stop_cooldown = 0.0
	_low_speed_elapsed = 0.0
	_last_speed_ratio = 0.0
	_lean_rad = Vector2.ZERO
	_target_lean_rad = Vector2.ZERO
	_celebrating = false
	_celebrate_time = 0.0
	_blend_pos_2d = Vector2.ZERO
	_target_blend_pos_2d = Vector2.ZERO
	_pelvis_drop_cur = 0.0
	_plant_locked_l = false
	_plant_locked_r = false
	_plant_weight_l = 0.0
	_plant_weight_r = 0.0
	_ik_active = false
	_ik_mode = IK_MODE_NONE
	_ik_elapsed = 0.0
	_ik_peak_weight = IK_PEAK_WEIGHT
	_ik_weight = 0.0
	_ik_active_foot = &""
	_ik_target_world = Vector3.ZERO
	_foot_ik.reset()
	_arm_sync.reset()
	_pose_smoother.reset()
	_last_frame_delta = 0.0
	if _anim_initialized and _anim_tree != null and _sm_playback != null:
		_anim_tree.set(KICK_CHARGE_BLEND_PARAM, 0.0)
		_anim_tree.set(KICK_CHARGE_SEEK_PARAM, 0.0)
		_anim_tree.set(ACTION_ONESHOT_REQ_PARAM, AnimationNodeOneShot.ONE_SHOT_REQUEST_ABORT)
		_anim_tree.set(ACTION_SCALE_PARAM, 1.0)
		_anim_tree.set(TIME_SCALE_PARAM, 1.0)
		_sm_playback.start(STATE_IDLE)
		_anim_tree.advance(0.0)
	if _skeleton != null:
		_skeleton.reset_bone_poses()
