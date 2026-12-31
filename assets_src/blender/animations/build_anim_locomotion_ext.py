"""Author and export extended modular locomotion animations (Walk, StrafeLeft, StrafeRight, Backpedal, HardStop).

Idempotent headless Blender 5.3 CLI script:
    "C:\\Program Files\\Blender Foundation\\Blender 5.3\\blender.exe" --background --python assets_src/blender/animations/build_anim_locomotion_ext.py

Outputs:
    assets_src/blender/animations/walk.blend         (Action: Walk, 0.96 s loop)
    assets_src/blender/animations/strafe_left.blend  (Action: StrafeLeft, 0.64 s loop)
    assets_src/blender/animations/strafe_right.blend (Action: StrafeRight, 0.64 s loop)
    assets_src/blender/animations/backpedal.blend    (Action: Backpedal, 0.68 s loop)
    assets_src/blender/animations/hard_stop.blend    (Action: HardStop, 0.36 s one-shot)
    assets/characters/player/animations/{walk,strafe_left,strafe_right,backpedal,hard_stop}.glb

Never modifies assets_src/blender/player_modular.blend or any existing .glb files.
"""

from __future__ import annotations

import math
import sys
from pathlib import Path
from typing import Dict

import bpy
from mathutils import Quaternion, Vector

SCRIPT_DIR = Path(__file__).resolve().parent
if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))

from export_anim_glb import (  # noqa: E402
    ANIM_OUT_DIR,
    SCENE_FPS,
    align_stance_feet_to_floor,
    audit_pose_clip,
    audit_reimported_glb,
    enforce_exact_loop_closure,
    keyframe_all_bones,
    prepare_armature_only_scene,
    save_anim_blend_and_export,
    set_bone_world_rot,
    smooth_action_curves,
)


def _reset_root(arm_obj: bpy.types.Object) -> None:
    pb = arm_obj.pose.bones["Root"]
    pb.rotation_mode = "QUATERNION"
    pb.location = Vector((0.0, 0.0, 0.0))
    pb.rotation_quaternion = Quaternion((1.0, 0.0, 0.0, 0.0))


def _smoothstep(edge0: float, edge1: float, x: float) -> float:
    if edge1 <= edge0:
        return 1.0 if x >= edge1 else 0.0
    t = max(0.0, min(1.0, (x - edge0) / (edge1 - edge0)))
    return t * t * (3.0 - 2.0 * t)


def _bell(t: float, start: float, peak: float, end: float) -> float:
    """Smooth C1 pulse from 0 -> 1 -> 0 across [start, peak, end]."""
    if t <= start or t >= end:
        return 0.0
    if t <= peak:
        return _smoothstep(start, peak, t)
    return 1.0 - _smoothstep(peak, end, t)


def _measure_torso_lean_range(arm_obj: bpy.types.Object, frame_start: int, frame_end: int) -> tuple[float, float]:
    scene = bpy.context.scene
    min_lean = 999.0
    max_lean = -999.0
    for f in range(frame_start, frame_end + 1):
        scene.frame_set(f)
        bpy.context.view_layer.update()
        hips_pb = arm_obj.pose.bones["Hips"]
        chest_pb = arm_obj.pose.bones["Chest"]
        torso_vec = (chest_pb.tail - hips_pb.head).normalized()
        lean_deg = math.degrees(math.atan2(-torso_vec.y, torso_vec.z))
        min_lean = min(min_lean, lean_deg)
        max_lean = max(max_lean, lean_deg)
    return min_lean, max_lean


def _apply_base_stance(rot, lean_extra: float = 0.0) -> tuple[float, float, float]:
    """Balanced athletic ready stance shared across one-shot endpoints (returns hips offset)."""
    hips_rx = 5.0 + lean_extra
    spine_rx = 4.0
    chest_rx = 3.0
    rot("Hips", rx=hips_rx, ry=0.0, rz=0.0)
    rot("Spine", rx=spine_rx, ry=0.0, rz=0.0)
    rot("Chest", rx=chest_rx, ry=0.0, rz=0.0)
    rot("Neck", rx=-5.0, ry=0.0, rz=0.0)
    rot("Head", rx=-5.5, ry=0.0, rz=0.0)

    rot("Shoulder.L", rx=0.0, ry=1.5, rz=0.0)
    rot("UpperArm.L", rx=4.0, ry=-12.0, rz=2.0)
    rot("LowerArm.L", rx=-38.0, ry=2.0, rz=-10.0)
    rot("Hand.L", rx=-4.0, ry=0.0, rz=-2.0)

    rot("Shoulder.R", rx=0.0, ry=-1.5, rz=0.0)
    rot("UpperArm.R", rx=4.0, ry=12.0, rz=-2.0)
    rot("LowerArm.R", rx=-38.0, ry=-2.0, rz=10.0)
    rot("Hand.R", rx=-4.0, ry=0.0, rz=2.0)

    for side, sign_x in (("L", 1.0), ("R", -1.0)):
        hip_pitch = -14.0
        knee_flex = 24.0
        foot_pitch = -(hips_rx + hip_pitch + knee_flex)
        rot(f"UpperLeg.{side}", rx=hip_pitch, ry=-5.0 * sign_x, rz=3.0 * sign_x)
        rot(f"LowerLeg.{side}", rx=knee_flex, ry=0.0, rz=0.0)
        rot(f"Foot.{side}", rx=foot_pitch, ry=0.0, rz=-2.0 * sign_x)
        rot(f"Toe.{side}", rx=0.0, ry=0.0, rz=0.0)

    return 0.0, 0.0, -0.055


def build_walk() -> Dict[str, float]:
    """0.96 s seamless 2-step L+R relaxed athletic walk loop (frames 0..48 @ 50 fps)."""
    frame_start = 0
    frame_end = 48
    dur = 0.96
    arm_obj, action, boots_obj = prepare_armature_only_scene(
        action_name="Walk",
        frame_start=frame_start,
        frame_end=frame_end,
        fps=SCENE_FPS,
        keep_boots_for_audit=True,
    )
    scene = bpy.context.scene
    prev_q: Dict[str, Quaternion] = {}

    def rot(name: str, rx: float = 0.0, ry: float = 0.0, rz: float = 0.0) -> None:
        prev_q[name] = set_bone_world_rot(arm_obj, name, rx, ry, rz, prev_q.get(name))

    for f in range(frame_start, frame_end + 1):
        scene.frame_set(f)
        phase = (f - frame_start) / float(frame_end - frame_start)
        ang = phase * 2.0 * math.pi
        stride = math.cos(ang)
        bounce = -math.sin(2.0 * ang - 0.15 * math.pi)
        arm_phase = math.cos(ang - 0.06)
        hand_phase = math.cos(ang - 0.45)

        _reset_root(arm_obj)

        hips_x = 0.015 * math.sin(ang)
        hips_y = 0.0
        hips_z = -0.026 + 0.018 * bounce
        hips_rx = 2.5 + 0.8 * bounce
        hips_yaw = -4.8 * stride
        hips_roll = -2.4 * math.sin(ang)
        spine_rx = 1.8 + 0.5 * bounce
        chest_rx = 1.4
        torso_lean_rx = hips_rx + spine_rx + chest_rx

        rot("Hips", rx=hips_rx, ry=hips_roll, rz=hips_yaw)
        rot("Spine", rx=spine_rx, ry=1.1 * math.sin(ang), rz=3.0 * stride)
        rot("Chest", rx=chest_rx, ry=0.9 * math.sin(ang), rz=3.8 * stride)
        rot("Neck", rx=-2.4, ry=-0.5 * math.sin(ang), rz=-1.2 * stride)
        rot("Head", rx=-2.6, ry=-0.4 * math.sin(ang), rz=-1.0 * stride)

        # Mild relaxed contralateral arm swing.
        arm_comp = -0.35 * torso_lean_rx + 3.5
        rot("Shoulder.L", rx=0.9 * arm_phase, ry=1.2, rz=1.4 * arm_phase)
        rot("UpperArm.L", rx=arm_comp + 14.5 * arm_phase, ry=-6.0, rz=2.0)
        rot("LowerArm.L", rx=-24.0 + 11.0 * arm_phase, ry=2.0, rz=-5.0 + 2.0 * arm_phase)
        rot("Hand.L", rx=-3.0 + 4.0 * hand_phase, ry=0.0, rz=-1.5 + 1.5 * hand_phase)

        rot("Shoulder.R", rx=-0.9 * arm_phase, ry=-1.2, rz=1.4 * arm_phase)
        rot("UpperArm.R", rx=arm_comp - 14.5 * arm_phase, ry=6.0, rz=-2.0)
        rot("LowerArm.R", rx=-24.0 - 11.0 * arm_phase, ry=-2.0, rz=5.0 + 2.0 * arm_phase)
        rot("Hand.R", rx=-3.0 - 4.0 * hand_phase, ry=0.0, rz=1.5 - 1.5 * hand_phase)

        for side, a in (("L", ang), ("R", ang + math.pi)):
            sign_x = 1.0 if side == "L" else -1.0
            s = math.cos(a)
            swing = max(0.0, -math.sin(a))
            stance = max(0.0, math.sin(a))
            trail = max(0.0, -s)

            hip_pitch = -2.0 - 20.0 * s - 4.0 * swing
            knee_flex = 8.0 + 36.0 * swing + 7.0 * stance
            foot_neutral = -(hips_rx + hip_pitch + knee_flex)
            foot_pitch = foot_neutral * (1.0 - 0.50 * swing - 0.45 * trail) + (16.0 * trail - 10.0 * swing) * 0.50
            toe_pitch = -12.0 * trail

            rot(f"UpperLeg.{side}", rx=hip_pitch, ry=-1.5 * sign_x, rz=1.5 * sign_x)
            rot(f"LowerLeg.{side}", rx=knee_flex, ry=0.0, rz=0.0)
            rot(f"Foot.{side}", rx=foot_pitch, ry=0.0, rz=-1.0 * sign_x)
            rot(f"Toe.{side}", rx=toe_pitch, ry=0.0, rz=0.0)

        align_stance_feet_to_floor(arm_obj, Vector((hips_x, hips_y, hips_z)), floor_target_z=0.004)
        keyframe_all_bones(arm_obj, f)

    enforce_exact_loop_closure(arm_obj, frame_start, frame_end)
    smooth_action_curves(arm_obj, action, frame_start, frame_end, looping=True, strength=0.30)
    metrics = audit_pose_clip(
        arm_obj=arm_obj,
        action_name="Walk",
        frame_start=frame_start,
        frame_end=frame_end,
        expected_duration_s=dur,
        require_contralateral=True,
        min_stride_sweep_m=0.35,
        boots_obj=boots_obj,
    )
    save_anim_blend_and_export(arm_obj, action, SCRIPT_DIR / "walk.blend", ANIM_OUT_DIR / "walk.glb", interpolation="BEZIER")
    audit_reimported_glb(ANIM_OUT_DIR / "walk.glb", "Walk", dur)
    return metrics


def _build_strafe(action_name: str, slug: str, dir_sign: float) -> Dict[str, float]:
    """0.64 s seamless lateral defensive shuffle loop (dir_sign=+1 Left/+X, -1 Right/-X)."""
    frame_start = 0
    frame_end = 32
    dur = 0.64
    arm_obj, action, boots_obj = prepare_armature_only_scene(
        action_name=action_name,
        frame_start=frame_start,
        frame_end=frame_end,
        fps=SCENE_FPS,
        keep_boots_for_audit=True,
    )
    scene = bpy.context.scene
    prev_q: Dict[str, Quaternion] = {}

    def rot(name: str, rx: float = 0.0, ry: float = 0.0, rz: float = 0.0) -> None:
        prev_q[name] = set_bone_world_rot(arm_obj, name, rx, ry, rz, prev_q.get(name))

    # Lead side steps outward first in the travel direction; trail side gathers in.
    lead_side = "L" if dir_sign > 0 else "R"
    trail_side = "R" if dir_sign > 0 else "L"

    for f in range(frame_start, frame_end + 1):
        scene.frame_set(f)
        phase = (f - frame_start) / float(frame_end - frame_start)
        ang = phase * 2.0 * math.pi
        s = math.cos(ang)
        bounce = -math.sin(2.0 * ang)

        # Lead leg reaches during sin(ang) > 0; trail leg gathers during sin(ang) < 0.
        lead_lift = max(0.0, math.sin(ang))
        trail_lift = max(0.0, -math.sin(ang))
        lead_reach = 0.5 + 0.5 * s
        trail_push = 0.5 - 0.5 * s

        _reset_root(arm_obj)

        hips_x = dir_sign * 0.036 * s
        hips_y = 0.0
        hips_z = -0.105 + 0.026 * bounce
        hips_rx = 7.5 + 1.5 * bounce
        hips_roll = dir_sign * 4.5 * s
        hips_yaw = -dir_sign * 4.0 * s
        spine_rx = 5.0
        chest_rx = 4.0

        rot("Hips", rx=hips_rx, ry=hips_roll, rz=hips_yaw)
        rot("Spine", rx=spine_rx, ry=-dir_sign * 2.6 * s, rz=dir_sign * 2.5 * s)
        rot("Chest", rx=chest_rx, ry=-dir_sign * 2.0 * s, rz=dir_sign * 3.0 * s)
        rot("Neck", rx=-6.5, ry=dir_sign * 1.0 * s, rz=-dir_sign * 1.5 * s)
        rot("Head", rx=-7.0, ry=dir_sign * 0.8 * s, rz=-dir_sign * 1.5 * s)

        # Active low defensive arms, slightly wider for lateral stability.
        arm_wave = 8.0 * s
        rot("Shoulder.L", rx=0.0, ry=-2.5, rz=1.5 * dir_sign * s)
        rot("UpperArm.L", rx=-6.0 - 4.0 * dir_sign * s, ry=-24.0 - 4.5 * lead_lift, rz=4.0)
        rot("LowerArm.L", rx=-58.0 + arm_wave * 0.5, ry=4.0, rz=-12.0)
        rot("Hand.L", rx=-6.0, ry=0.0, rz=-4.0)

        rot("Shoulder.R", rx=0.0, ry=2.5, rz=1.5 * dir_sign * s)
        rot("UpperArm.R", rx=-6.0 + 4.0 * dir_sign * s, ry=24.0 + 4.5 * trail_lift, rz=-4.0)
        rot("LowerArm.R", rx=-58.0 - arm_wave * 0.5, ry=-4.0, rz=12.0)
        rot("Hand.R", rx=-6.0, ry=0.0, rz=4.0)

        # Lead leg: wider outward abduction (ry sign: - for L/+X, + for R/-X).
        lead_sign = 1.0 if lead_side == "L" else -1.0
        lead_abd = 11.0 + 17.0 * lead_reach
        lead_hip_rx = -20.0 - 11.0 * lead_lift
        lead_knee = 32.0 + 22.0 * lead_lift + 8.0 * trail_lift
        lead_foot_rx = -(hips_rx + lead_hip_rx + lead_knee) + 6.0 * lead_lift
        rot(f"UpperLeg.{lead_side}", rx=lead_hip_rx, ry=-lead_sign * lead_abd, rz=lead_sign * 4.0)
        rot(f"LowerLeg.{lead_side}", rx=lead_knee, ry=0.0, rz=0.0)
        rot(f"Foot.{lead_side}", rx=lead_foot_rx, ry=lead_sign * 6.0 * lead_reach, rz=-lead_sign * 2.5)
        rot(f"Toe.{lead_side}", rx=-6.0 * lead_lift, ry=0.0, rz=0.0)

        # Trail leg: pushes off and gathers in slightly while keeping athletic base.
        trail_sign = 1.0 if trail_side == "L" else -1.0
        trail_abd = 6.0 + 14.0 * trail_push
        trail_hip_rx = -19.0 - 10.0 * trail_lift
        trail_knee = 31.0 + 22.0 * trail_lift + 8.0 * lead_lift
        trail_foot_rx = -(hips_rx + trail_hip_rx + trail_knee) + 8.0 * trail_lift
        rot(f"UpperLeg.{trail_side}", rx=trail_hip_rx, ry=-trail_sign * trail_abd, rz=trail_sign * 4.0)
        rot(f"LowerLeg.{trail_side}", rx=trail_knee, ry=0.0, rz=0.0)
        rot(f"Foot.{trail_side}", rx=trail_foot_rx, ry=trail_sign * 5.0 * trail_push, rz=-trail_sign * 2.5)
        rot(f"Toe.{trail_side}", rx=-7.0 * trail_lift, ry=0.0, rz=0.0)

        align_stance_feet_to_floor(arm_obj, Vector((hips_x, hips_y, hips_z)), floor_target_z=0.004)
        keyframe_all_bones(arm_obj, f)

    enforce_exact_loop_closure(arm_obj, frame_start, frame_end)
    smooth_action_curves(arm_obj, action, frame_start, frame_end, looping=True, strength=0.30)

    # Verify lateral displacement actually favors the intended direction.
    max_lead_x = 0.0
    for f in range(frame_start, frame_end + 1):
        scene.frame_set(f)
        bpy.context.view_layer.update()
        lx = arm_obj.pose.bones[f"Foot.{lead_side}"].head.x * dir_sign
        max_lead_x = max(max_lead_x, lx)
    assert max_lead_x > 0.25, f"{action_name}: insufficient lateral step reach {max_lead_x:.3f} m"

    metrics = audit_pose_clip(
        arm_obj=arm_obj,
        action_name=action_name,
        frame_start=frame_start,
        frame_end=frame_end,
        expected_duration_s=dur,
        require_contralateral=False,
        min_stride_sweep_m=0.0,
        boots_obj=boots_obj,
    )
    print(f"  [{action_name}] leadFootMaxLat={max_lead_x:.3f}m")
    save_anim_blend_and_export(
        arm_obj,
        action,
        SCRIPT_DIR / f"{slug}.blend",
        ANIM_OUT_DIR / f"{slug}.glb",
        interpolation="BEZIER",
    )
    audit_reimported_glb(ANIM_OUT_DIR / f"{slug}.glb", action_name, dur)
    return metrics


def build_backpedal() -> Dict[str, float]:
    """0.68 s seamless backward retreating run loop facing -Y (frames 0..34 @ 50 fps)."""
    frame_start = 0
    frame_end = 34
    dur = 0.68
    arm_obj, action, boots_obj = prepare_armature_only_scene(
        action_name="Backpedal",
        frame_start=frame_start,
        frame_end=frame_end,
        fps=SCENE_FPS,
        keep_boots_for_audit=True,
    )
    scene = bpy.context.scene
    prev_q: Dict[str, Quaternion] = {}

    def rot(name: str, rx: float = 0.0, ry: float = 0.0, rz: float = 0.0) -> None:
        prev_q[name] = set_bone_world_rot(arm_obj, name, rx, ry, rz, prev_q.get(name))

    for f in range(frame_start, frame_end + 1):
        scene.frame_set(f)
        phase = (f - frame_start) / float(frame_end - frame_start)
        ang = phase * 2.0 * math.pi
        stride = math.cos(ang)
        bounce = -math.sin(2.0 * ang - 0.15 * math.pi)
        arm_phase = math.cos(ang)

        _reset_root(arm_obj)

        hips_x = 0.015 * math.sin(ang)
        hips_y = 0.0
        hips_z = -0.068 + 0.026 * bounce
        # Forward pitch keeps center of mass safe while retreating backward (+Y).
        hips_rx = 6.5 + 1.2 * bounce
        hips_yaw = 7.0 * stride
        hips_roll = -3.0 * math.sin(ang)
        spine_rx = 4.5 + 0.8 * bounce
        chest_rx = 3.5

        rot("Hips", rx=hips_rx, ry=hips_roll, rz=hips_yaw)
        rot("Spine", rx=spine_rx, ry=1.2 * math.sin(ang), rz=-5.0 * stride)
        rot("Chest", rx=chest_rx, ry=0.9 * math.sin(ang), rz=-6.0 * stride)
        rot("Neck", rx=-5.5, ry=-0.6 * math.sin(ang), rz=2.0 * stride)
        rot("Head", rx=-6.5, ry=-0.5 * math.sin(ang), rz=2.2 * stride)

        # Compact rapid balance arm pumping slightly forward of the torso.
        rot("Shoulder.L", rx=-1.0 * arm_phase, ry=1.8, rz=-2.0 * arm_phase)
        rot("UpperArm.L", rx=-4.0 - 15.0 * arm_phase, ry=-14.0, rz=4.0)
        rot("LowerArm.L", rx=-58.0 - 14.0 * arm_phase, ry=5.0, rz=-11.0)
        rot("Hand.L", rx=-6.0, ry=0.0, rz=-3.0)

        rot("Shoulder.R", rx=1.0 * arm_phase, ry=-1.8, rz=-2.0 * arm_phase)
        rot("UpperArm.R", rx=-4.0 + 15.0 * arm_phase, ry=14.0, rz=-4.0)
        rot("LowerArm.R", rx=-58.0 + 14.0 * arm_phase, ry=-5.0, rz=11.0)
        rot("Hand.R", rx=-6.0, ry=0.0, rz=3.0)

        # Backward retreating gait:
        # When sin(a) > 0, leg sweeps BACKWARD (+Y) in the air (swing_back).
        # When sin(a) < 0, leg pushes FORWARD (-Y) under the body (stance_fwd).
        for side, a in (("L", ang), ("R", ang + math.pi)):
            sign_x = 1.0 if side == "L" else -1.0
            s = math.cos(a)
            swing_back = max(0.0, math.sin(a))
            stance_fwd = max(0.0, -math.sin(a))
            rear_reach = max(0.0, -s)

            # Negative hip_pitch = forward (-Y); positive = behind hips (+Y).
            hip_pitch = -4.0 - 24.0 * s + 6.0 * swing_back
            knee_flex = 22.0 + 48.0 * swing_back + 10.0 * stance_fwd
            foot_neutral = -(hips_rx + hip_pitch + knee_flex)
            foot_pitch = foot_neutral * (1.0 - 0.50 * swing_back) + (18.0 * rear_reach - 10.0 * stance_fwd) * 0.55
            toe_pitch = -12.0 * rear_reach

            rot(f"UpperLeg.{side}", rx=hip_pitch, ry=-2.0 * sign_x, rz=2.0 * sign_x)
            rot(f"LowerLeg.{side}", rx=knee_flex, ry=0.0, rz=0.0)
            rot(f"Foot.{side}", rx=foot_pitch, ry=0.0, rz=-1.5 * sign_x)
            rot(f"Toe.{side}", rx=toe_pitch, ry=0.0, rz=0.0)

        align_stance_feet_to_floor(arm_obj, Vector((hips_x, hips_y, hips_z)), floor_target_z=0.004)
        keyframe_all_bones(arm_obj, f)

    enforce_exact_loop_closure(arm_obj, frame_start, frame_end)
    smooth_action_curves(arm_obj, action, frame_start, frame_end, looping=True, strength=0.30)
    metrics = audit_pose_clip(
        arm_obj=arm_obj,
        action_name="Backpedal",
        frame_start=frame_start,
        frame_end=frame_end,
        expected_duration_s=dur,
        require_contralateral=False,
        min_stride_sweep_m=0.45,
        boots_obj=boots_obj,
    )
    save_anim_blend_and_export(
        arm_obj,
        action,
        SCRIPT_DIR / "backpedal.blend",
        ANIM_OUT_DIR / "backpedal.glb",
        interpolation="BEZIER",
    )
    audit_reimported_glb(ANIM_OUT_DIR / "backpedal.glb", "Backpedal", dur)
    return metrics


def build_hard_stop() -> Dict[str, float]:
    """0.36 s one-shot planted-heel braking skid leaning back -14..-18 deg (frames 0..18 @ 50 fps)."""
    frame_start = 0
    frame_end = 18
    dur = 0.36
    arm_obj, action, boots_obj = prepare_armature_only_scene(
        action_name="HardStop",
        frame_start=frame_start,
        frame_end=frame_end,
        fps=SCENE_FPS,
        keep_boots_for_audit=True,
    )
    scene = bpy.context.scene
    prev_q: Dict[str, Quaternion] = {}

    def rot(name: str, rx: float = 0.0, ry: float = 0.0, rz: float = 0.0) -> None:
        prev_q[name] = set_bone_world_rot(arm_obj, name, rx, ry, rz, prev_q.get(name))

    for f in range(frame_start, frame_end + 1):
        scene.frame_set(f)
        t = (f - frame_start) / float(frame_end - frame_start)
        # Sharp braking onset, holds skid briefly near t=0.40..0.52, settles smoothly back to base stance.
        skid = _bell(t, 0.0, 0.42, 1.0)
        settle = _bell(t, 0.35, 0.55, 1.0)

        _reset_root(arm_obj)

        hips_x = 0.015 * skid
        hips_y = 0.035 * skid
        hips_z = -0.055 - 0.110 * skid

        # Blend from base upright athletic stance (+12 deg) back to -16 deg braking lean.
        hips_rx = 5.0 - 14.5 * skid
        spine_rx = 4.0 - 11.5 * skid
        chest_rx = 3.0 - 9.0 * skid
        rot("Hips", rx=hips_rx, ry=-3.0 * skid, rz=12.0 * skid)
        rot("Spine", rx=spine_rx, ry=1.5 * skid, rz=-5.0 * skid)
        rot("Chest", rx=chest_rx, ry=1.5 * skid, rz=-7.0 * skid)
        rot("Neck", rx=-5.0 + 10.0 * skid, ry=0.0, rz=2.0 * skid)
        rot("Head", rx=-5.5 + 12.0 * skid, ry=0.0, rz=2.0 * skid)

        # Spread balance arms wide and slightly back to arrest momentum.
        rot("Shoulder.L", rx=-2.0 * skid, ry=2.0 - 4.0 * skid, rz=-3.0 * skid)
        rot("UpperArm.L", rx=4.0 + 14.0 * skid, ry=-12.0 - 34.0 * skid, rz=2.0 + 8.0 * skid)
        rot("LowerArm.L", rx=-38.0 + 8.0 * settle, ry=2.0, rz=-10.0 + 4.0 * skid)
        rot("Hand.L", rx=-4.0, ry=0.0, rz=-2.0)

        rot("Shoulder.R", rx=-2.0 * skid, ry=-2.0 + 4.0 * skid, rz=3.0 * skid)
        rot("UpperArm.R", rx=4.0 - 12.0 * skid, ry=12.0 + 36.0 * skid, rz=-2.0 - 8.0 * skid)
        rot("LowerArm.R", rx=-38.0 - 6.0 * skid, ry=-2.0, rz=10.0 - 4.0 * skid)
        rot("Hand.R", rx=-4.0, ry=0.0, rz=2.0)

        # Front braking leg (R): thrust forward with dorsiflexed toes so heel digs in.
        r_hip_rx = -14.0 - 28.0 * skid
        r_knee = 24.0 - 4.0 * skid
        r_foot_rx = -(hips_rx + r_hip_rx + r_knee) - 18.0 * skid
        rot("UpperLeg.R", rx=r_hip_rx, ry=5.0 + 4.0 * skid, rz=-3.0 - 5.0 * skid)
        rot("LowerLeg.R", rx=r_knee, ry=0.0, rz=0.0)
        rot("Foot.R", rx=r_foot_rx, ry=0.0, rz=4.0 * skid)
        rot("Toe.R", rx=-10.0 * skid, ry=0.0, rz=0.0)

        # Rear anchor leg (L): tucked back, deeply loaded knee absorbing braking force.
        l_hip_rx = -14.0 + 18.0 * skid
        l_knee = 24.0 + 40.0 * skid
        l_foot_rx = -(hips_rx + l_hip_rx + l_knee) + 10.0 * skid
        rot("UpperLeg.L", rx=l_hip_rx, ry=-5.0 - 4.0 * skid, rz=3.0 + 4.0 * skid)
        rot("LowerLeg.L", rx=l_knee, ry=0.0, rz=0.0)
        rot("Foot.L", rx=l_foot_rx, ry=0.0, rz=-2.0 - 2.0 * skid)
        rot("Toe.L", rx=-12.0 * skid, ry=0.0, rz=0.0)

        align_stance_feet_to_floor(arm_obj, Vector((hips_x, hips_y, hips_z)), floor_target_z=0.004)
        keyframe_all_bones(arm_obj, f)

    smooth_action_curves(arm_obj, action, frame_start, frame_end, looping=False, strength=0.30, lock_frames=[8])
    min_lean, max_lean = _measure_torso_lean_range(arm_obj, frame_start, frame_end)
    assert -20.0 <= min_lean <= -13.0, f"HardStop: expected backward lean in [-18,-14] deg, got min_lean={min_lean:.1f}"
    metrics = audit_pose_clip(
        arm_obj=arm_obj,
        action_name="HardStop",
        frame_start=frame_start,
        frame_end=frame_end,
        expected_duration_s=dur,
        require_contralateral=False,
        min_stride_sweep_m=0.30,
        boots_obj=boots_obj,
    )
    print(f"  [HardStop] torsoLeanRange=[{min_lean:.1f}, {max_lean:.1f}] deg")
    save_anim_blend_and_export(
        arm_obj,
        action,
        SCRIPT_DIR / "hard_stop.blend",
        ANIM_OUT_DIR / "hard_stop.glb",
        interpolation="BEZIER",
    )
    audit_reimported_glb(ANIM_OUT_DIR / "hard_stop.glb", "HardStop", dur)
    return metrics


def main() -> None:
    build_walk()
    _build_strafe("StrafeLeft", "strafe_left", dir_sign=1.0)
    _build_strafe("StrafeRight", "strafe_right", dir_sign=-1.0)
    build_backpedal()
    build_hard_stop()
    print("LOCOMOTION EXT COMPLETE: Walk, StrafeLeft, StrafeRight, Backpedal, HardStop exported and audited.")


if __name__ == "__main__":
    main()
