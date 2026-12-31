extends RefCounted
class_name BiomechTelemetry

## Read-only biomechanics, animation, and AI telemetry snapshot collector.
## Works across all prototype and match scenes without modifying gameplay code.

const TRACKED_BONES: PackedStringArray = [
	"Root",
	"Hips",
	"Chest",
	"Head",
	"Foot.L",
	"Foot.R",
	"Toe.L",
	"Toe.R",
	"UpperLeg.L",
	"UpperLeg.R",
	"LowerLeg.L",
	"LowerLeg.R",
	"Hand.L",
	"Hand.R",
]

const KICK_FOOT_ACTIONS: PackedStringArray = [
	"KickPass",
	"KickShot",
	"KickLob",
	"TurnKick",
	"SideVolley",
]

const NON_BOOT_CONTACT_ACTIONS: PackedStringArray = [
	"HeaderStand",
	"HeaderJump",
	"ChestTrap",
	"GK_PunchClear",
	"GK_SmotherLow",
	"GK_RecoverGetup",
]

const SOLE_OFFSET_FOOT_Y: float = 0.086
const SOLE_OFFSET_TOE_Y: float = 0.025
const DEFAULT_BALL_RADIUS: float = 0.20

var _prev_yaw_deg: Dictionary = {}
var _prev_sample_tick: Dictionary = {}
var _prev_action_name: Dictionary = {}
var _last_action_tick: Dictionary = {}
var _action_start_tick: Dictionary = {}


func reset_tracking() -> void:
	_prev_yaw_deg.clear()
	_prev_sample_tick.clear()
	_prev_action_name.clear()
	_last_action_tick.clear()
	_action_start_tick.clear()


func observe_actions(scene_root: Node, sim_tick: int) -> void:
	if not is_instance_valid(scene_root):
		return
	var actors: Array = find_scene_nodes(scene_root)["actors"]
	for actor_var: Variant in actors:
		var actor := actor_var as CharacterBody3D
		if not is_instance_valid(actor):
			continue
		var visual_node: Node = actor.get_node_or_null("PlayerVisual")
		if visual_node == null:
			visual_node = actor.get_node_or_null("GoalkeeperVisual")
		if not is_instance_valid(visual_node) or not visual_node.has_method("get_active_action_name"):
			continue
		var active_action: String = str(visual_node.call("get_active_action_name"))
		_update_action_tracking(actor.get_instance_id(), active_action, sim_tick, true)


func _update_action_tracking(inst_id: int, active_action: String, sim_tick: int, contiguous: bool) -> int:
	var prev_action: String = str(_prev_action_name.get(inst_id, ""))
	var has_prev_tick: bool = _last_action_tick.has(inst_id)
	var prev_tick: int = int(_last_action_tick.get(inst_id, sim_tick - 1))
	if KICK_FOOT_ACTIONS.has(active_action):
		if prev_action != active_action or not _action_start_tick.has(inst_id):
			if contiguous or (has_prev_tick and sim_tick - prev_tick <= 1):
				_action_start_tick[inst_id] = sim_tick
			else:
				_action_start_tick[inst_id] = -1
	else:
		_action_start_tick.erase(inst_id)
	_prev_action_name[inst_id] = active_action
	_last_action_tick[inst_id] = sim_tick
	if not _action_start_tick.has(inst_id):
		return 0
	var start_tick: int = int(_action_start_tick[inst_id])
	return -1 if start_tick < 0 else (sim_tick - start_tick)


static func find_scene_nodes(scene_root: Node) -> Dictionary:
	var result: Dictionary = {
		"ball": null,
		"match_context": null,
		"home_coordinator": null,
		"away_coordinator": null,
		"ball_launcher": null,
		"debug_drawer": null,
		"match_controller": null,
		"aim_reticle": null,
		"camera": null,
		"actors": [],
	}
	if scene_root == null:
		return result
	_walk_scene_nodes(scene_root, result)
	return result


static func _walk_scene_nodes(node: Node, out: Dictionary) -> void:
	if node is RigidBody3D:
		if out["ball"] == null or node.name == "Ball":
			out["ball"] = node
	elif node is CharacterBody3D:
		var actor := node as CharacterBody3D
		if actor.visible and actor.process_mode != Node.PROCESS_MODE_DISABLED:
			var actors: Array = out["actors"]
			actors.append(actor)
	elif node is Camera3D:
		if out["camera"] == null or (node as Camera3D).current:
			out["camera"] = node

	if out["match_context"] == null and node.has_method("get_team_side") and node.has_method("get_team_outfield"):
		out["match_context"] = node
	if node.has_method("get_role_name") and node.has_method("get_slot_info"):
		var side_val: Variant = node.get("team_side")
		if side_val is int and int(side_val) < 0:
			out["home_coordinator"] = node
		else:
			out["away_coordinator"] = node
	if out["ball_launcher"] == null and node.has_method("serve_now") and node.has_method("set_serve_mode"):
		out["ball_launcher"] = node
	if out["debug_drawer"] == null and node.has_method("set_debug_level") and node.has_method("get_debug_level_name"):
		out["debug_drawer"] = node
	if out["match_controller"] == null and node.has_method("set_spectator_mode") and node.has_method("get_match_context"):
		out["match_controller"] = node
	if out["aim_reticle"] == null and node.has_method("set_aim_override"):
		out["aim_reticle"] = node

	for child: Node in node.get_children():
		_walk_scene_nodes(child, out)


func collect_snapshot(
	scene_root: Node,
	actor_filter: String = "",
	include_bones: bool = true,
	sim_tick: int = 0
) -> Dictionary:
	var nodes: Dictionary = find_scene_nodes(scene_root)
	var ball: RigidBody3D = nodes["ball"] as RigidBody3D
	var ctx: Node = nodes["match_context"] as Node
	var home_coord: Node = nodes["home_coordinator"] as Node
	var away_coord: Node = nodes["away_coordinator"] as Node
	var match_ctrl: Node = nodes["match_controller"] as Node
	var actors: Array = nodes["actors"]

	var ball_pos := Vector3.ZERO
	var ball_vel := Vector3.ZERO
	var ball_ang_vel := Vector3.ZERO
	var ball_speed: float = 0.0
	var ball_radius: float = DEFAULT_BALL_RADIUS
	var held_by_gk: bool = false
	var gk_holder_name: String = ""
	var last_touch_name: String = ""
	var actively_dribbled: bool = false

	if is_instance_valid(ball):
		ball_pos = ball.global_position
		ball_vel = ball.linear_velocity
		ball_ang_vel = ball.angular_velocity
		ball_speed = ball_vel.length()
		if ball.has_method("get_ball_radius"):
			ball_radius = float(ball.call("get_ball_radius"))
		if ball.has_method("is_held_by_gk"):
			held_by_gk = bool(ball.call("is_held_by_gk"))
		if ball.has_method("get_gk_holder"):
			var holder: Variant = ball.call("get_gk_holder")
			if is_instance_valid(holder):
				gk_holder_name = str((holder as Node).name)
		if ball.has_method("get_last_touch_actor"):
			var touch_actor: Variant = ball.call("get_last_touch_actor")
			if is_instance_valid(touch_actor):
				last_touch_name = str((touch_actor as Node).name)
		if ball.has_method("is_ball_actively_dribbled"):
			actively_dribbled = bool(ball.call("is_ball_actively_dribbled"))

	var poss_str: String = "LOOSE"
	var carrier_name: String = ""
	if is_instance_valid(ctx):
		var poss_val: Variant = ctx.get("possession")
		if poss_val is int:
			if int(poss_val) < 0:
				poss_str = "HOME"
			elif int(poss_val) > 0:
				poss_str = "AWAY"
		var carrier_val: Variant = ctx.get("carrier")
		if is_instance_valid(carrier_val):
			carrier_name = str((carrier_val as Node).name)

	var human_player: Node = null
	if is_instance_valid(match_ctrl) and match_ctrl.has_method("get_human_player"):
		var hp: Variant = match_ctrl.call("get_human_player")
		if is_instance_valid(hp):
			human_player = hp as Node

	var filter_lc: String = actor_filter.strip_edges().to_lower()
	var players_out: Array[Dictionary] = []
	var anomalies: Array[Dictionary] = []

	for actor_var: Variant in actors:
		var actor := actor_var as CharacterBody3D
		if not is_instance_valid(actor):
			continue
		var actor_name: String = str(actor.name)
		var filter_match: bool = (not filter_lc.is_empty() and actor_name.to_lower() == filter_lc)
		if not filter_lc.is_empty() and not filter_match:
			continue

		var is_gk: bool = actor.has_method("get_gk_state_name")
		var is_human: bool = false
		if is_instance_valid(human_player):
			is_human = (actor == human_player)
		elif actor.name == "Player" and not actor.has_method("get_ai_state_name"):
			is_human = true

		var team_side: int = 0
		if is_instance_valid(ctx) and ctx.has_method("get_team_side"):
			team_side = int(ctx.call("get_team_side", actor))
		else:
			var ts_val: Variant = actor.get("team_side")
			if ts_val is int:
				team_side = int(ts_val)
		var team_str: String = "NEUTRAL"
		if team_side < 0:
			team_str = "HOME"
		elif team_side > 0:
			team_str = "AWAY"
		elif is_human:
			team_str = "HOME"

		var coord: Node = home_coord if team_side < 0 else (away_coord if team_side > 0 else null)
		var slot_name: String = ""
		var role_str: String = ""
		if is_instance_valid(coord):
			if coord.has_method("get_role_name"):
				role_str = str(coord.call("get_role_name", actor))
			if coord.has_method("get_slot_info"):
				var sinfo: Variant = coord.call("get_slot_info", actor)
				if sinfo is Dictionary:
					slot_name = str((sinfo as Dictionary).get("slot_name", ""))
		if is_gk:
			slot_name = "GK" if slot_name.is_empty() else slot_name

		var brain_str: String = "HUMAN" if is_human else ("GK" if is_gk else "")
		if actor.has_method("get_brain_name"):
			brain_str = str(actor.call("get_brain_name"))

		var state_str: String = ""
		if actor.has_method("get_gk_state_name"):
			state_str = str(actor.call("get_gk_state_name"))
		elif actor.has_method("get_ai_state_name"):
			state_str = str(actor.call("get_ai_state_name"))
		elif is_human:
			state_str = "HUMAN"

		var intent_str: String = ""
		if actor.has_method("get_intent_label"):
			intent_str = str(actor.call("get_intent_label"))

		var last_decision: Dictionary = {}
		if actor.has_method("get_last_decision"):
			var ld: Variant = actor.call("get_last_decision")
			if ld is Dictionary:
				last_decision = _sanitize_dict(ld as Dictionary)

		var pos: Vector3 = actor.global_position
		var vel: Vector3 = actor.velocity
		var speed: float = Vector2(vel.x, vel.z).length()
		var yaw_deg: float = wrapf(rad_to_deg(actor.rotation.y), -180.0, 180.0)
		var inst_id: int = actor.get_instance_id()
		var has_prev_yaw: bool = _prev_yaw_deg.has(inst_id)
		var yaw_delta_deg: float = 0.0
		var yaw_rate_deg_s: float = 0.0
		if has_prev_yaw:
			yaw_delta_deg = wrapf(yaw_deg - float(_prev_yaw_deg[inst_id]), -180.0, 180.0)
			var prev_tick: int = int(_prev_sample_tick.get(inst_id, sim_tick - 1))
			var tick_delta: int = maxi(1, sim_tick - prev_tick)
			var sample_dt: float = float(tick_delta) / 60.0
			yaw_rate_deg_s = absf(yaw_delta_deg) / sample_dt
		_prev_yaw_deg[inst_id] = yaw_deg
		_prev_sample_tick[inst_id] = sim_tick

		var speed_band: String = ""
		if actor.has_method("get_speed_band"):
			speed_band = str(actor.call("get_speed_band"))

		var is_tackling: bool = false
		if actor.has_method("is_tackling"):
			is_tackling = bool(actor.call("is_tackling"))

		var kick_charge: float = 0.0
		if actor.has_method("get_kick_charge"):
			kick_charge = float(actor.call("get_kick_charge"))

		var visual_node: Node = actor.get_node_or_null("PlayerVisual")
		if visual_node == null:
			visual_node = actor.get_node_or_null("GoalkeeperVisual")
		var visual_dict: Dictionary = _collect_visual(visual_node)
		var pose_smooth_max_deg: float = 0.0
		if is_instance_valid(visual_node) and visual_node.has_method("get_pose_smoother_delta_deg"):
			pose_smooth_max_deg = float(visual_node.call("get_pose_smoother_delta_deg"))

		var active_action: String = str(visual_dict.get("active_action", ""))
		var action_age_ticks: int = _update_action_tracking(inst_id, active_action, sim_tick, false)

		var skeleton: Skeleton3D = null
		if is_instance_valid(visual_node) and visual_node.has_method("get_skeleton"):
			var sk: Variant = visual_node.call("get_skeleton")
			if sk is Skeleton3D:
				skeleton = sk as Skeleton3D

		var want_bones: bool = include_bones or filter_match
		var bone_data: Dictionary = _extract_bones_and_metrics(
			skeleton,
			yaw_deg,
			ball_pos,
			ball_radius,
			want_bones
		)
		var metrics: Dictionary = bone_data["metrics"]
		var bones_dict: Dictionary = bone_data["bones"]

		var entry: Dictionary = {
			"name": actor_name,
			"is_gk": is_gk,
			"is_human": is_human,
			"team": team_str,
			"slot_name": slot_name,
			"brain": brain_str,
			"role": role_str,
			"state": state_str,
			"intent": intent_str,
			"last_decision": last_decision,
			"pos": _vec3_arr(pos),
			"vel": _vec3_arr(vel),
			"speed": _snap(speed),
			"yaw_deg": _snap(yaw_deg),
			"yaw_delta_deg": _snap(yaw_delta_deg),
			"yaw_rate_deg_s": _snap(yaw_rate_deg_s),
			"speed_band": speed_band,
			"is_tackling": is_tackling,
			"kick_charge": _snap(kick_charge),
			"pose_smooth_max_deg": _snap(pose_smooth_max_deg),
			"visual": visual_dict,
			"metrics": metrics,
		}
		if want_bones:
			entry["bones"] = bones_dict

		players_out.append(entry)

		# Automatic frame anomaly checks.
		_check_anomalies(
			anomalies,
			actor_name,
			is_gk,
			state_str,
			speed,
			has_prev_yaw,
			yaw_rate_deg_s,
			is_tackling,
			active_action,
			action_age_ticks,
			visual_dict,
			metrics,
			ball_pos,
			ball_speed
		)

	return {
		"sim_tick": sim_tick,
		"scene_path": str(scene_root.scene_file_path) if is_instance_valid(scene_root) else "",
		"ball": {
			"pos": _vec3_arr(ball_pos),
			"vel": _vec3_arr(ball_vel),
			"speed": _snap(ball_speed),
			"ang_vel": _vec3_arr(ball_ang_vel),
			"held_by_gk": held_by_gk,
			"gk_holder": gk_holder_name,
			"last_touch_actor": last_touch_name,
			"actively_dribbled": actively_dribbled,
		},
		"possession": poss_str,
		"carrier_name": carrier_name,
		"players": players_out,
		"anomalies": anomalies,
	}


func _collect_visual(visual_node: Node) -> Dictionary:
	if not is_instance_valid(visual_node):
		return {}

	var loco: String = ""
	if visual_node.has_method("get_current_locomotion_state"):
		loco = str(visual_node.call("get_current_locomotion_state"))
	var action: String = ""
	if visual_node.has_method("get_active_action_name"):
		action = str(visual_node.call("get_active_action_name"))
	var foot: String = ""
	if visual_node.has_method("get_active_action_foot"):
		foot = str(visual_node.call("get_active_action_foot"))
	var action_active: bool = false
	if visual_node.has_method("is_action_active"):
		action_active = bool(visual_node.call("is_action_active"))
	var time_scale: float = 1.0
	if visual_node.has_method("get_last_time_scale"):
		time_scale = float(visual_node.call("get_last_time_scale"))

	var lean_arr: Array = [0.0, 0.0]
	if visual_node.has_method("get_procedural_lean"):
		var lv: Variant = visual_node.call("get_procedural_lean")
		if lv is Vector2:
			lean_arr = [_snap((lv as Vector2).x), _snap((lv as Vector2).y)]

	var ik_weight: float = 0.0
	if visual_node.has_method("get_foot_ik_weight"):
		ik_weight = float(visual_node.call("get_foot_ik_weight"))
	var ik_foot: String = ""
	if visual_node.has_method("get_foot_ik_active_foot"):
		ik_foot = str(visual_node.call("get_foot_ik_active_foot"))
	var ik_target := Vector3.ZERO
	if visual_node.has_method("get_foot_ik_target_world"):
		var tv: Variant = visual_node.call("get_foot_ik_target_world")
		if tv is Vector3:
			ik_target = tv as Vector3

	var abd_l: float = 0.0
	var abd_r: float = 0.0
	var pitch_l: float = 0.0
	var pitch_r: float = 0.0
	var chest_yaw: float = 0.0
	if visual_node.has_method("get_last_arm_sync_abduction_l"):
		abd_l = float(visual_node.call("get_last_arm_sync_abduction_l"))
	if visual_node.has_method("get_last_arm_sync_abduction_r"):
		abd_r = float(visual_node.call("get_last_arm_sync_abduction_r"))
	if visual_node.has_method("get_last_arm_sync_pitch_l"):
		pitch_l = float(visual_node.call("get_last_arm_sync_pitch_l"))
	if visual_node.has_method("get_last_arm_sync_pitch_r"):
		pitch_r = float(visual_node.call("get_last_arm_sync_pitch_r"))
	if visual_node.has_method("get_last_chest_yaw_delta"):
		chest_yaw = float(visual_node.call("get_last_chest_yaw_delta"))

	return {
		"locomotion_state": loco,
		"active_action": action,
		"active_foot": foot,
		"action_active": action_active,
		"time_scale": _snap(time_scale),
		"lean_rad": lean_arr,
		"foot_ik_weight": _snap(ik_weight),
		"foot_ik_foot": ik_foot,
		"foot_ik_target": _vec3_arr(ik_target),
		"arm_sync": {
			"abd_l": _snap(abd_l),
			"abd_r": _snap(abd_r),
			"pitch_l": _snap(pitch_l),
			"pitch_r": _snap(pitch_r),
			"chest_yaw": _snap(chest_yaw),
		},
	}


func _extract_bones_and_metrics(
	skeleton: Skeleton3D,
	yaw_deg: float,
	ball_pos: Vector3,
	ball_radius: float,
	store_bones: bool
) -> Dictionary:
	var bones_dict: Dictionary = {}
	var world_pts: Dictionary = {}
	var nan_detected: bool = false

	if is_instance_valid(skeleton):
		var skel_xform: Transform3D = skeleton.global_transform
		for bone_name: String in TRACKED_BONES:
			var idx: int = skeleton.find_bone(bone_name)
			if idx < 0:
				continue
			var pose: Transform3D = skeleton.get_bone_global_pose(idx)
			var wp: Vector3 = skel_xform * pose.origin
			if not is_finite(wp.x) or not is_finite(wp.y) or not is_finite(wp.z):
				nan_detected = true
				if store_bones:
					bones_dict[bone_name] = [0.0, 0.0, 0.0]
				continue
			world_pts[bone_name] = wp
			if store_bones:
				bones_dict[bone_name] = _vec3_arr(wp)

	var sole_y_l: float = 0.0
	var sole_y_r: float = 0.0
	var has_sole_l: bool = world_pts.has("Foot.L")
	var has_sole_r: bool = world_pts.has("Foot.R")
	if has_sole_l:
		var fl: Vector3 = world_pts["Foot.L"]
		sole_y_l = fl.y - SOLE_OFFSET_FOOT_Y
		if world_pts.has("Toe.L"):
			var tl: Vector3 = world_pts["Toe.L"]
			sole_y_l = minf(sole_y_l, tl.y - SOLE_OFFSET_TOE_Y)
	if has_sole_r:
		var fr: Vector3 = world_pts["Foot.R"]
		sole_y_r = fr.y - SOLE_OFFSET_FOOT_Y
		if world_pts.has("Toe.R"):
			var tr: Vector3 = world_pts["Toe.R"]
			sole_y_r = minf(sole_y_r, tr.y - SOLE_OFFSET_TOE_Y)

	var min_sole_y: float = 0.0
	if has_sole_l and has_sole_r:
		min_sole_y = minf(sole_y_l, sole_y_r)
	elif has_sole_l:
		min_sole_y = sole_y_l
	elif has_sole_r:
		min_sole_y = sole_y_r

	var foot_ball_dist_l: float = 99.0
	var foot_ball_dist_r: float = 99.0
	if has_sole_l:
		var mid_l: Vector3 = world_pts["Foot.L"]
		if world_pts.has("Toe.L"):
			mid_l = (mid_l + (world_pts["Toe.L"] as Vector3)) * 0.5
		foot_ball_dist_l = maxf(0.0, mid_l.distance_to(ball_pos) - ball_radius)
	if has_sole_r:
		var mid_r: Vector3 = world_pts["Foot.R"]
		if world_pts.has("Toe.R"):
			mid_r = (mid_r + (world_pts["Toe.R"] as Vector3)) * 0.5
		foot_ball_dist_r = maxf(0.0, mid_r.distance_to(ball_pos) - ball_radius)
	var min_foot_ball_dist: float = minf(foot_ball_dist_l, foot_ball_dist_r)

	var hand_ball_dist: float = 99.0
	if world_pts.has("Hand.L") and world_pts.has("Hand.R"):
		var dl: float = maxf(0.0, (world_pts["Hand.L"] as Vector3).distance_to(ball_pos) - ball_radius)
		var dr: float = maxf(0.0, (world_pts["Hand.R"] as Vector3).distance_to(ball_pos) - ball_radius)
		hand_ball_dist = minf(dl, dr)
	elif world_pts.has("Hand.L"):
		hand_ball_dist = maxf(0.0, (world_pts["Hand.L"] as Vector3).distance_to(ball_pos) - ball_radius)
	elif world_pts.has("Hand.R"):
		hand_ball_dist = maxf(0.0, (world_pts["Hand.R"] as Vector3).distance_to(ball_pos) - ball_radius)

	var knee_bend_l_deg: float = -1.0
	if world_pts.has("UpperLeg.L") and world_pts.has("LowerLeg.L") and world_pts.has("Foot.L"):
		knee_bend_l_deg = _compute_knee_bend_deg(world_pts["UpperLeg.L"], world_pts["LowerLeg.L"], world_pts["Foot.L"])
	var knee_bend_r_deg: float = -1.0
	if world_pts.has("UpperLeg.R") and world_pts.has("LowerLeg.R") and world_pts.has("Foot.R"):
		knee_bend_r_deg = _compute_knee_bend_deg(world_pts["UpperLeg.R"], world_pts["LowerLeg.R"], world_pts["Foot.R"])

	var contra_score: float = 0.0
	if (
		world_pts.has("Hips")
		and world_pts.has("Chest")
		and world_pts.has("Foot.L")
		and world_pts.has("Foot.R")
		and world_pts.has("Hand.L")
		and world_pts.has("Hand.R")
	):
		var yaw_rad: float = deg_to_rad(yaw_deg)
		var fwd := Vector3(cos(yaw_rad), 0.0, -sin(yaw_rad))
		var hips: Vector3 = world_pts["Hips"]
		var chest: Vector3 = world_pts["Chest"]
		var leg_diff: float = ((world_pts["Foot.L"] as Vector3) - hips).dot(fwd) - ((world_pts["Foot.R"] as Vector3) - hips).dot(fwd)
		var arm_diff: float = ((world_pts["Hand.R"] as Vector3) - chest).dot(fwd) - ((world_pts["Hand.L"] as Vector3) - chest).dot(fwd)
		if absf(leg_diff) > 0.04 and absf(arm_diff) > 0.025:
			contra_score = clampf(
				(leg_diff * arm_diff) / (maxf(absf(leg_diff), 0.12) * maxf(absf(arm_diff), 0.08)),
				-1.0,
				1.0
			)

	return {
		"bones": bones_dict,
		"metrics": {
			"sole_y_l": _snap(sole_y_l),
			"sole_y_r": _snap(sole_y_r),
			"min_sole_y": _snap(min_sole_y),
			"foot_ball_dist_l": _snap(foot_ball_dist_l),
			"foot_ball_dist_r": _snap(foot_ball_dist_r),
			"min_foot_ball_dist": _snap(min_foot_ball_dist),
			"hand_ball_dist": _snap(hand_ball_dist),
			"knee_bend_l_deg": _snap(knee_bend_l_deg),
			"knee_bend_r_deg": _snap(knee_bend_r_deg),
			"arm_leg_contra_score": _snap(contra_score),
			"nan_pose_detected": nan_detected,
		},
	}


static func _compute_knee_bend_deg(upper: Vector3, lower: Vector3, foot: Vector3) -> float:
	var v1: Vector3 = lower - upper
	var v2: Vector3 = foot - lower
	if v1.length_squared() < 0.00001 or v2.length_squared() < 0.00001:
		return 0.0
	var d: float = clampf(v1.normalized().dot(v2.normalized()), -1.0, 1.0)
	return rad_to_deg(acos(d))


func _check_anomalies(
	out: Array[Dictionary],
	actor_name: String,
	is_gk: bool,
	state_str: String,
	speed: float,
	has_prev_yaw: bool,
	yaw_rate_deg_s: float,
	is_tackling: bool,
	active_action: String,
	action_age_ticks: int,
	visual: Dictionary,
	metrics: Dictionary,
	ball_pos: Vector3,
	ball_speed: float
) -> void:
	if bool(metrics.get("nan_pose_detected", false)):
		out.append({
			"code": "NAN_BONE_POSE",
			"severity": "P0",
			"actor": actor_name,
			"value": true,
			"threshold": false,
			"detail": "Non-finite world bone coordinate detected",
		})

	var min_sole_y: float = float(metrics.get("min_sole_y", 0.0))
	if min_sole_y < -0.035:
		out.append({
			"code": "BOOT_FLOOR_CLIP",
			"severity": "P1",
			"actor": actor_name,
			"value": _snap(min_sole_y),
			"threshold": -0.035,
			"detail": "Boot sole clipped below pitch plane",
		})

	if has_prev_yaw and yaw_rate_deg_s > 620.0 and not is_tackling and active_action != "PivotTurn" and speed > 0.3:
		out.append({
			"code": "YAW_SPIN_JITTER",
			"severity": "P1",
			"actor": actor_name,
			"value": _snap(yaw_rate_deg_s),
			"threshold": 620.0,
			"detail": "Excessive yaw rate while moving (%.1f deg/s)" % yaw_rate_deg_s,
		})

	var action_active: bool = bool(visual.get("action_active", false))
	var knee_l: float = float(metrics.get("knee_bend_l_deg", -1.0))
	var knee_r: float = float(metrics.get("knee_bend_r_deg", -1.0))
	if (speed > 0.3 or action_active) and ((knee_l >= 0.0 and knee_l < 0.5) or (knee_r >= 0.0 and knee_r < 0.5)):
		var min_knee: float = knee_l if (knee_r < 0.0 or (knee_l >= 0.0 and knee_l < knee_r)) else knee_r
		out.append({
			"code": "KNEE_HYPEREXTENSION",
			"severity": "P2",
			"actor": actor_name,
			"value": _snap(min_knee),
			"threshold": 0.5,
			"detail": "Knee straight/locked during locomotion or action",
		})

	var ik_weight: float = float(visual.get("foot_ik_weight", 0.0))
	var min_fb_dist: float = float(metrics.get("min_foot_ball_dist", 99.0))
	if (
		KICK_FOOT_ACTIONS.has(active_action)
		and not NON_BOOT_CONTACT_ACTIONS.has(active_action)
		and action_age_ticks >= 0
		and action_age_ticks <= 1
		and ik_weight > 0.45
		and min_fb_dist > 0.85
	):
		out.append({
			"code": "KICK_FOOT_MISS",
			"severity": "P1",
			"actor": actor_name,
			"value": _snap(min_fb_dist),
			"threshold": 0.85,
			"detail": "Kick action IK active while foot is far from ball (%s, age=%dt)" % [active_action, action_age_ticks],
		})

	if is_gk and state_str.to_upper().contains("DIVE") and ball_speed < 3.5 and ball_pos.y < 0.6:
		out.append({
			"code": "GK_FALSE_DIVE",
			"severity": "P0",
			"actor": actor_name,
			"value": _snap(ball_speed),
			"threshold": 3.5,
			"detail": "Goalkeeper diving on slow low ball (y=%.2f)" % ball_pos.y,
		})


static func _sanitize_dict(raw: Dictionary) -> Dictionary:
	var clean: Dictionary = {}
	for k: Variant in raw:
		var ks: String = str(k)
		var v: Variant = raw[k]
		if v is Vector3:
			clean[ks] = _vec3_arr(v as Vector3)
		elif v is Vector2:
			clean[ks] = [_snap((v as Vector2).x), _snap((v as Vector2).y)]
		elif v is float:
			clean[ks] = _snap(float(v))
		elif v is StringName:
			clean[ks] = str(v)
		elif v is int or v is bool or v is String:
			clean[ks] = v
		elif v is Dictionary:
			clean[ks] = _sanitize_dict(v as Dictionary)
		elif v is Object:
			if is_instance_valid(v) and (v as Object) is Node:
				clean[ks] = str(((v as Object) as Node).name)
		else:
			clean[ks] = str(v)
	return clean


static func _vec3_arr(v: Vector3) -> Array:
	return [_snap(v.x), _snap(v.y), _snap(v.z)]


static func _snap(v: float) -> float:
	if not is_finite(v):
		return 0.0
	return snappedf(v, 0.001)
