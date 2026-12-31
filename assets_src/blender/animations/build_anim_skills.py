"""Author and export modular football skill animations (StepOver, BodyFeint, RouletteTurn, HeelChop, BallRoll).

Idempotent headless Blender 5.3 CLI script:
    "C:\\Program Files\\Blender Foundation\\Blender 5.3\\blender.exe" --background --python assets_src/blender/animations/build_anim_skills.py

Outputs:
    assets_src/blender/animations/step_over.blend     (Action: StepOver, 0.42 s one-shot)
    assets_src/blender/animations/body_feint.blend    (Action: BodyFeint, 0.38 s one-shot)
    assets_src/blender/animations/roulette_turn.blend (Action: RouletteTurn, 0.54 s one-shot)
    assets_src/blender/animations/heel_chop.blend     (Action: HeelChop, 0.38 s one-shot)
    assets_src/blender/animations/ball_roll.blend     (Action: BallRoll, 0.34 s one-shot)
    assets/characters/player/animations/{step_over,body_feint,roulette_turn,heel_chop,ball_roll}.glb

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
    EXPECTED_BONES,
    SCENE_FPS,
    align_stance_feet_to_floor,
    audit_pose_clip,
    audit_reimported_glb,
    compute_boot_min_z,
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


def _audit_roulette_local_frame(
    arm_obj: bpy.types.Object,
    action_name: str,
    frame_start: int,
    frame_end: int,
    expected_duration_s: float,
    boots_obj: bpy.types.Object | None = None,
) -> Dict[str, float]:
    """Audit 360-deg Hips-yaw clip in Hips-yaw local frame so 180-deg midpoint doesn't invert world Y check."""
    scene = bpy.context.scene
    fps = scene.render.fps / scene.render.fps_base
    duration_s = (frame_end - frame_start) / fps
    assert abs(duration_s - expected_duration_s) <= 0.02

    max_root_pos_err = 0.0
    max_root_rot_err = 0.0
    min_boot_z = 999.0
    max_boot_z = -999.0
    min_knee_flex = 999.0
    max_knee_flex = -999.0
    min_hips_z = 999.0
    max_hips_z = -999.0
    max_hips_frame_deg = 0.0
    unwrapped_yaw = 0.0
    prev_raw_yaw: float | None = None
    prev_hips_q: Quaternion | None = None
    start_snap: Dict[str, tuple[Vector, Quaternion]] = {}
    end_snap: Dict[str, tuple[Vector, Quaternion]] = {}

    for f in range(frame_start, frame_end + 1):
        scene.frame_set(f)
        bpy.context.view_layer.update()

        root_pb = arm_obj.pose.bones["Root"]
        max_root_pos_err = max(max_root_pos_err, root_pb.location.length)
        max_root_rot_err = max(max_root_rot_err, root_pb.rotation_quaternion.angle)

        hips_pb = arm_obj.pose.bones["Hips"]
        min_hips_z = min(min_hips_z, hips_pb.head.z)
        max_hips_z = max(max_hips_z, hips_pb.head.z)

        if prev_hips_q is not None:
            dq = abs(prev_hips_q.dot(hips_pb.rotation_quaternion))
            max_hips_frame_deg = max(max_hips_frame_deg, math.degrees(2.0 * math.acos(min(1.0, dq))))
        prev_hips_q = hips_pb.rotation_quaternion.copy()

        # Extract Hips world forward yaw (-Y local vector projected onto XY plane).
        hips_rot = hips_pb.matrix.to_3x3()
        fwd_w = (hips_rot @ Vector((0.0, 0.0, 1.0)))  # Hips bone rest axis points up/forward; use exact local delta below:
        hips_delta_rot = hips_rot @ arm_obj.data.bones["Hips"].matrix_local.to_3x3().inverted()
        fwd_xy = hips_delta_rot @ Vector((0.0, -1.0, 0.0))
        raw_yaw = math.degrees(math.atan2(fwd_xy.x, -fwd_xy.y))
        if prev_raw_yaw is not None:
            diff = raw_yaw - prev_raw_yaw
            while diff > 180.0:
                diff -= 360.0
            while diff < -180.0:
                diff += 360.0
            unwrapped_yaw += diff
        prev_raw_yaw = raw_yaw

        inv_yaw = Quaternion((0.0, 0.0, 1.0), -math.radians(raw_yaw)).to_matrix()
        for side in ("L", "R"):
            ul = arm_obj.pose.bones[f"UpperLeg.{side}"]
            ll = arm_obj.pose.bones[f"LowerLeg.{side}"]
            thigh_loc = inv_yaw @ (ul.tail - ul.head).normalized()
            shin_loc = inv_yaw @ (ll.tail - ll.head).normalized()
            knee_flex = -(shin_loc.y * thigh_loc.z - shin_loc.z * thigh_loc.y)
            min_knee_flex = min(min_knee_flex, knee_flex)
            max_knee_flex = max(max_knee_flex, knee_flex)

        bz = compute_boot_min_z(arm_obj, boots_obj)
        min_boot_z = min(min_boot_z, bz)
        max_boot_z = max(max_boot_z, bz)

        if f == frame_start:
            start_snap = {pb.name: (pb.location.copy(), pb.rotation_quaternion.copy()) for pb in arm_obj.pose.bones}
        if f == frame_end:
            end_snap = {pb.name: (pb.location.copy(), pb.rotation_quaternion.copy()) for pb in arm_obj.pose.bones}

    max_loop_loc_err = 0.0
    max_loop_rot_err = 0.0
    for bname in EXPECTED_BONES:
        loc0, q0 = start_snap[bname]
        loc1, q1 = end_snap[bname]
        max_loop_loc_err = max(max_loop_loc_err, (loc1 - loc0).length)
        dq = abs(q0.dot(q1))
        max_loop_rot_err = max(max_loop_rot_err, 2.0 * math.acos(min(1.0, dq)))

    assert max_root_pos_err <= 1e-5, f"{action_name}: Root moved {max_root_pos_err:.6f} m"
    assert max_root_rot_err <= 1e-5, f"{action_name}: Root rotated {max_root_rot_err:.6f} rad"
    assert max_loop_loc_err <= 1e-4, f"{action_name}: loop loc err {max_loop_loc_err:.6f} m"
    assert max_loop_rot_err <= 1e-3, f"{action_name}: loop rot err {max_loop_rot_err:.6f} rad"
    assert min_knee_flex >= -0.02, f"{action_name}: local knee hyperextension! min={min_knee_flex:.4f}"
    assert min_boot_z >= -0.02, f"{action_name}: boot sole clipped! min_z={min_boot_z:.4f}"
    assert abs(unwrapped_yaw - 360.0) <= 5.0, f"{action_name}: unwrapped Hips yaw {unwrapped_yaw:.1f} != 360 deg"
    assert max_hips_frame_deg < 45.0, f"{action_name}: Hips quaternion jump {max_hips_frame_deg:.1f} deg/frame"

    print(
        f"[AUDIT PASS] {action_name:<12} dur={duration_s:.2f}s | bootZ=[{min_boot_z:.4f}, {max_boot_z:.4f}]m | "
        f"localKneeFlex=[{min_knee_flex:.3f}, {max_knee_flex:.3f}] | bob={max_hips_z - min_hips_z:.3f}m | "
        f"yaw={unwrapped_yaw:.1f}deg (maxStep={max_hips_frame_deg:.1f}deg/f) | "
        f"loopErr=({max_loop_loc_err:.5f}m, {max_loop_rot_err:.5f}rad)"
    )
    return {
        "duration_s": duration_s,
        "min_boot_z": min_boot_z,
        "max_boot_z": max_boot_z,
        "min_knee_flex": min_knee_flex,
        "max_knee_flex": max_knee_flex,
        "hips_bob_m": max_hips_z - min_hips_z,
        "unwrapped_yaw_deg": unwrapped_yaw,
    }


def _bell(t: float, start: float, peak: float, end: float) -> float:
    if t <= start or t >= end:
        return 0.0
    if t <= peak:
        return _smoothstep(start, peak, t)
    return 1.0 - _smoothstep(peak, end, t)


def build_step_over() -> Dict[str, float]:
    """0.42 s one-shot right-foot sweep around/over the ball with shoulder dip (frames 0..21 @ 50 fps)."""
    frame_start = 0
    frame_end = 21
    dur = 0.42
    arm_obj, action, boots_obj = prepare_armature_only_scene(
        action_name="StepOver",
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
        env = _bell(t, 0.0, 0.42, 1.0)
        in_cross = _bell(t, 0.04, 0.28, 0.54)
        out_sweep = _bell(t, 0.26, 0.58, 0.94)
        dip = _bell(t, 0.26, 0.56, 0.95)
        foot_lift = _bell(t, 0.05, 0.36, 0.72)

        _reset_root(arm_obj)

        hips_x = 0.028 * in_cross - 0.055 * dip
        hips_y = -0.025 * foot_lift
        hips_z = -0.050 - 0.060 * env

        hips_rx = 5.0 + 7.0 * env
        # Dip shoulder toward right (-X) as R foot sweeps outside over ball (ry < 0 tilts torso toward -X).
        hips_roll = -5.5 * dip + 2.5 * in_cross
        hips_yaw = -8.0 * in_cross + 10.0 * out_sweep

        rot("Hips", rx=hips_rx, ry=hips_roll, rz=hips_yaw)
        rot("Spine", rx=4.0 + 5.0 * env, ry=-6.0 * dip, rz=-6.0 * out_sweep + 4.0 * in_cross)
        rot("Chest", rx=3.0 + 4.0 * env, ry=-6.0 * dip, rz=-8.0 * out_sweep + 5.0 * in_cross)
        rot("Neck", rx=-5.0 - 4.0 * env, ry=4.0 * dip, rz=3.0 * out_sweep)
        rot("Head", rx=-5.5 - 3.5 * env, ry=4.0 * dip, rz=3.0 * out_sweep)

        # Agile low balancing arms.
        rot("Shoulder.L", rx=0.0, ry=1.5 - 2.0 * dip, rz=3.0 * out_sweep)
        rot("UpperArm.L", rx=4.0 - 12.0 * dip, ry=-12.0 - 24.0 * env, rz=2.0 + 4.0 * dip)
        rot("LowerArm.L", rx=-38.0 - 20.0 * env, ry=2.0, rz=-10.0)
        rot("Hand.L", rx=-4.0, ry=0.0, rz=-2.0)

        rot("Shoulder.R", rx=0.0, ry=-1.5 + 3.0 * dip, rz=-2.0 * out_sweep)
        rot("UpperArm.R", rx=4.0 + 10.0 * dip, ry=12.0 + 20.0 * env, rz=-2.0 - 4.0 * dip)
        rot("LowerArm.R", rx=-38.0 - 26.0 * env, ry=-2.0, rz=10.0)
        rot("Hand.R", rx=-4.0, ry=0.0, rz=2.0)

        # Planted left leg loads smoothly beneath lowered hips.
        l_hip_rx = -14.0 - 10.0 * env
        l_knee = 24.0 + 24.0 * env
        l_foot_rx = -(hips_rx + l_hip_rx + l_knee)
        rot("UpperLeg.L", rx=l_hip_rx, ry=-5.0 - 5.0 * env, rz=3.0)
        rot("LowerLeg.L", rx=l_knee, ry=0.0, rz=0.0)
        rot("Foot.L", rx=l_foot_rx, ry=0.0, rz=-2.0)
        rot("Toe.L", rx=0.0, ry=0.0, rz=0.0)

        # Right foot sweeps forward and wide across midline (-ry -> +X) then outside (+ry -> -X) clearly over the ball.
        r_hip_rx = -14.0 - 40.0 * foot_lift - 10.0 * out_sweep
        r_hip_ry = 5.0 - 26.0 * in_cross + 30.0 * out_sweep
        r_knee = 24.0 + 58.0 * foot_lift + 14.0 * out_sweep
        r_foot_rx = -(hips_rx + r_hip_rx + r_knee) + 18.0 * foot_lift
        rot("UpperLeg.R", rx=r_hip_rx, ry=r_hip_ry, rz=-3.0 - 15.0 * out_sweep)
        rot("LowerLeg.R", rx=r_knee, ry=0.0, rz=0.0)
        rot("Foot.R", rx=r_foot_rx, ry=0.0, rz=6.0 * out_sweep)
        rot("Toe.R", rx=-12.0 * foot_lift, ry=0.0, rz=0.0)

        align_stance_feet_to_floor(arm_obj, Vector((hips_x, hips_y, hips_z)), floor_target_z=0.004)
        keyframe_all_bones(arm_obj, f)

    smooth_action_curves(arm_obj, action, frame_start, frame_end, looping=False, strength=0.30, lock_frames=[7, 12])
    metrics = audit_pose_clip(
        arm_obj=arm_obj,
        action_name="StepOver",
        frame_start=frame_start,
        frame_end=frame_end,
        expected_duration_s=dur,
        require_contralateral=False,
        min_stride_sweep_m=0.0,
        boots_obj=boots_obj,
    )
    save_anim_blend_and_export(
        arm_obj,
        action,
        SCRIPT_DIR / "step_over.blend",
        ANIM_OUT_DIR / "step_over.glb",
        interpolation="BEZIER",
    )
    audit_reimported_glb(ANIM_OUT_DIR / "step_over.glb", "StepOver", dur)
    return metrics


def build_body_feint() -> Dict[str, float]:
    """0.38 s one-shot lateral torso/shoulder drop fake left, then explosive lean right (frames 0..19 @ 50 fps)."""
    frame_start = 0
    frame_end = 19
    dur = 0.38
    arm_obj, action, boots_obj = prepare_armature_only_scene(
        action_name="BodyFeint",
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
        fake_left = _bell(t, 0.0, 0.32, 0.62)
        push_right = _bell(t, 0.36, 0.68, 1.0)
        dip = max(fake_left, push_right)
        # Positive = leaning/shifting LEFT (+X), negative = exploding RIGHT (-X).
        lat = fake_left - 1.10 * push_right

        _reset_root(arm_obj)

        hips_x = 0.070 * fake_left - 0.065 * push_right
        hips_y = -0.025 * push_right
        hips_z = -0.055 - 0.085 * fake_left - 0.055 * push_right

        hips_rx = 5.0 + 6.0 * fake_left + 10.0 * push_right
        # +Y rolls +Z torso toward +X (left).
        hips_roll = 8.5 * lat
        hips_yaw = 10.0 * fake_left - 14.0 * push_right

        rot("Hips", rx=hips_rx, ry=hips_roll, rz=hips_yaw)
        rot("Spine", rx=4.0 + 4.0 * dip, ry=9.0 * lat, rz=6.0 * lat)
        rot("Chest", rx=3.0 + 3.0 * dip, ry=10.5 * lat, rz=8.0 * lat)
        rot("Neck", rx=-5.0 - 4.0 * dip, ry=-6.0 * lat, rz=-4.0 * lat)
        rot("Head", rx=-5.5 - 3.5 * dip, ry=-7.0 * lat, rz=-5.0 * lat)

        rot("Shoulder.L", rx=0.0, ry=1.5 - 4.0 * fake_left + 2.0 * push_right, rz=2.0 * lat)
        rot("UpperArm.L", rx=4.0 - 12.0 * push_right, ry=-12.0 - 26.0 * dip, rz=2.0 + 5.0 * dip)
        rot("LowerArm.L", rx=-38.0 - 18.0 * dip, ry=2.0, rz=-10.0)
        rot("Hand.L", rx=-4.0, ry=0.0, rz=-2.0)

        rot("Shoulder.R", rx=0.0, ry=-1.5 + 4.0 * push_right - 2.0 * fake_left, rz=2.0 * lat)
        rot("UpperArm.R", rx=4.0 - 14.0 * fake_left, ry=12.0 + 26.0 * dip, rz=-2.0 - 5.0 * dip)
        rot("LowerArm.R", rx=-38.0 - 18.0 * dip, ry=-2.0, rz=10.0)
        rot("Hand.R", rx=-4.0, ry=0.0, rz=2.0)

        # Left leg loads deep during fake left, then pushes explosively right.
        l_hip_rx = -14.0 - 14.0 * fake_left + 8.0 * push_right
        l_hip_ry = -5.0 - 16.0 * fake_left - 8.0 * push_right
        l_knee = 24.0 + 32.0 * fake_left + 8.0 * push_right
        l_foot_rx = -(hips_rx + l_hip_rx + l_knee)
        rot("UpperLeg.L", rx=l_hip_rx, ry=l_hip_ry, rz=3.0)
        rot("LowerLeg.L", rx=l_knee, ry=0.0, rz=0.0)
        rot("Foot.L", rx=l_foot_rx, ry=6.0 * fake_left, rz=-2.0)
        rot("Toe.L", rx=-8.0 * push_right, ry=0.0, rz=0.0)

        # Right leg steps sharply out right on the burst.
        r_hip_rx = -14.0 - 16.0 * push_right - 4.0 * fake_left
        r_hip_ry = 5.0 + 18.0 * push_right + 5.0 * fake_left
        r_knee = 24.0 + 28.0 * push_right + 10.0 * fake_left
        r_foot_rx = -(hips_rx + r_hip_rx + r_knee) + 6.0 * push_right
        rot("UpperLeg.R", rx=r_hip_rx, ry=r_hip_ry, rz=-3.0)
        rot("LowerLeg.R", rx=r_knee, ry=0.0, rz=0.0)
        rot("Foot.R", rx=r_foot_rx, ry=-6.0 * push_right, rz=2.0)
        rot("Toe.R", rx=-5.0 * fake_left, ry=0.0, rz=0.0)

        align_stance_feet_to_floor(arm_obj, Vector((hips_x, hips_y, hips_z)), floor_target_z=0.004)
        keyframe_all_bones(arm_obj, f)

    smooth_action_curves(arm_obj, action, frame_start, frame_end, looping=False, strength=0.30, lock_frames=[6, 13])
    metrics = audit_pose_clip(
        arm_obj=arm_obj,
        action_name="BodyFeint",
        frame_start=frame_start,
        frame_end=frame_end,
        expected_duration_s=dur,
        require_contralateral=False,
        min_stride_sweep_m=0.0,
        boots_obj=boots_obj,
    )
    save_anim_blend_and_export(
        arm_obj,
        action,
        SCRIPT_DIR / "body_feint.blend",
        ANIM_OUT_DIR / "body_feint.glb",
        interpolation="BEZIER",
    )
    audit_reimported_glb(ANIM_OUT_DIR / "body_feint.glb", "BodyFeint", dur)
    return metrics


def build_roulette_turn() -> Dict[str, float]:
    """0.54 s one-shot 360-deg Hips yaw drag-back spin (frames 0..27 @ 50 fps; Root stays identity!)."""
    frame_start = 0
    frame_end = 27
    dur = 0.54
    arm_obj, action, boots_obj = prepare_armature_only_scene(
        action_name="RouletteTurn",
        frame_start=frame_start,
        frame_end=frame_end,
        fps=SCENE_FPS,
        keep_boots_for_audit=True,
    )
    scene = bpy.context.scene
    prev_q: Dict[str, Quaternion] = {}

    def rot(name: str, rx: float = 0.0, ry: float = 0.0, rz: float = 0.0) -> None:
        prev_q[name] = set_bone_world_rot(arm_obj, name, rx, ry, rz, prev_q.get(name))

    # Track total integrated yaw delta on Hips so we verify full 360 deg spin.
    max_hips_yaw_step = 0.0
    total_yaw_accum = 0.0
    prev_yaw_deg = 0.0

    for f in range(frame_start, frame_end + 1):
        scene.frame_set(f)
        t = (f - frame_start) / float(frame_end - frame_start)
        env = _bell(t, 0.0, 0.50, 1.0)
        # Smooth 0 -> 360 deg spin on Hips ONLY (Root stays identity!).
        spin_u = _smoothstep(0.0, 1.0, t)
        yaw_deg = 360.0 * spin_u
        if f > frame_start:
            step = yaw_deg - prev_yaw_deg
            total_yaw_accum += step
            max_hips_yaw_step = max(max_hips_yaw_step, abs(step))
        prev_yaw_deg = yaw_deg

        # Two staggered sole drag-back pulls: R foot first, then L foot completes the turn.
        r_drag = _bell(t, 0.08, 0.30, 0.56)
        l_drag = _bell(t, 0.44, 0.70, 0.96)

        _reset_root(arm_obj)

        hips_x = 0.0
        hips_y = 0.0
        hips_z = -0.055 - 0.068 * env

        hips_rx = 5.0 + 7.0 * env
        # World-space rotation on Hips yaw drives the entire hierarchy around Z.
        rot("Hips", rx=hips_rx, ry=0.0, rz=yaw_deg)

        # Keep Spine/Chest/Head local deltas small so they spin athletically with Hips.
        # Local delta rz applies relative to rest pose in set_bone_world_rot -> note that
        # world_rot_to_bone_quat converts world delta relative to REST, NOT parent pose,
        # so parent Hips yaw automatically carries child bones around 360 deg!
        rot("Spine", rx=4.0 + 4.0 * env, ry=0.0, rz=8.0 * env)
        rot("Chest", rx=3.0 + 3.0 * env, ry=0.0, rz=10.0 * env)
        rot("Neck", rx=-5.0 - 3.0 * env, ry=0.0, rz=-6.0 * env)
        rot("Head", rx=-5.5 - 3.5 * env, ry=0.0, rz=-8.0 * env)

        # Bent protective elbows tucked closer to torso shielding the ball through the spin.
        rot("Shoulder.L", rx=0.0, ry=1.5 - 2.0 * env, rz=2.0 * env)
        rot("UpperArm.L", rx=4.0 - 22.0 * env, ry=-12.0 - 18.0 * env, rz=2.0 + 6.0 * env)
        rot("LowerArm.L", rx=-38.0 - 52.0 * env, ry=6.0 * env, rz=-12.0 - 20.0 * env)
        rot("Hand.L", rx=-4.0, ry=0.0, rz=-2.0)

        rot("Shoulder.R", rx=0.0, ry=-1.5 + 2.0 * env, rz=-2.0 * env)
        rot("UpperArm.R", rx=4.0 - 22.0 * env, ry=12.0 + 18.0 * env, rz=-2.0 - 6.0 * env)
        rot("LowerArm.R", rx=-38.0 - 52.0 * env, ry=-6.0 * env, rz=12.0 + 20.0 * env)
        rot("Hand.R", rx=-4.0, ry=0.0, rz=2.0)

        # Right foot drag-back pull (phase 1), Left foot drag-back pull (phase 2).
        r_hip_rx = -14.0 - 20.0 * r_drag + 16.0 * l_drag
        r_knee = 24.0 + 36.0 * r_drag + 14.0 * l_drag
        r_foot_rx = -(hips_rx + r_hip_rx + r_knee) + 18.0 * r_drag
        rot("UpperLeg.R", rx=r_hip_rx, ry=5.0 + 4.0 * env, rz=-3.0)
        rot("LowerLeg.R", rx=r_knee, ry=0.0, rz=0.0)
        rot("Foot.R", rx=r_foot_rx, ry=0.0, rz=2.0)
        rot("Toe.R", rx=-10.0 * r_drag, ry=0.0, rz=0.0)

        l_hip_rx = -14.0 - 20.0 * l_drag + 16.0 * r_drag
        l_knee = 24.0 + 36.0 * l_drag + 14.0 * r_drag
        l_foot_rx = -(hips_rx + l_hip_rx + l_knee) + 18.0 * l_drag
        rot("UpperLeg.L", rx=l_hip_rx, ry=-5.0 - 4.0 * env, rz=3.0)
        rot("LowerLeg.L", rx=l_knee, ry=0.0, rz=0.0)
        rot("Foot.L", rx=l_foot_rx, ry=0.0, rz=-2.0)
        rot("Toe.L", rx=-10.0 * l_drag, ry=0.0, rz=0.0)

        align_stance_feet_to_floor(arm_obj, Vector((hips_x, hips_y, hips_z)), floor_target_z=0.004)
        keyframe_all_bones(arm_obj, f)

    assert abs(total_yaw_accum - 360.0) < 1e-3, f"RouletteTurn: yaw accum {total_yaw_accum:.2f} != 360"
    smooth_action_curves(arm_obj, action, frame_start, frame_end, looping=False, strength=0.25)
    metrics = _audit_roulette_local_frame(
        arm_obj=arm_obj,
        action_name="RouletteTurn",
        frame_start=frame_start,
        frame_end=frame_end,
        expected_duration_s=dur,
        boots_obj=boots_obj,
    )
    save_anim_blend_and_export(
        arm_obj,
        action,
        SCRIPT_DIR / "roulette_turn.blend",
        ANIM_OUT_DIR / "roulette_turn.glb",
        interpolation="BEZIER",
    )
    audit_reimported_glb(ANIM_OUT_DIR / "roulette_turn.glb", "RouletteTurn", dur)
    return metrics


def build_heel_chop() -> Dict[str, float]:
    """0.38 s one-shot behind-standing-leg inside-heel cutback (Foot.R slices behind Foot.L, frames 0..19 @ 50 fps)."""
    frame_start = 0
    frame_end = 19
    dur = 0.38
    arm_obj, action, boots_obj = prepare_armature_only_scene(
        action_name="HeelChop",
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
        env = _bell(t, 0.0, 0.48, 1.0)
        windup = _bell(t, 0.02, 0.25, 0.48)
        chop = _bell(t, 0.22, 0.50, 0.94)

        _reset_root(arm_obj)

        hips_x = 0.045 * chop - 0.020 * windup
        hips_y = 0.020 * chop
        hips_z = -0.055 - 0.088 * env

        hips_rx = 5.0 + 9.0 * env
        hips_roll = -5.5 * chop + 3.0 * windup
        # Counter-rotate torso strongly against the right-leg chop sweeping behind left leg.
        hips_yaw = -12.0 * chop + 8.0 * windup

        rot("Hips", rx=hips_rx, ry=hips_roll, rz=hips_yaw)
        rot("Spine", rx=4.0 + 5.0 * env, ry=4.0 * chop, rz=12.0 * chop - 5.0 * windup)
        rot("Chest", rx=3.0 + 4.0 * env, ry=5.0 * chop, rz=15.0 * chop - 6.0 * windup)
        rot("Neck", rx=-5.0 - 4.0 * env, ry=-2.0 * chop, rz=-8.0 * chop)
        rot("Head", rx=-5.5 - 3.5 * env, ry=-2.0 * chop, rz=-9.0 * chop)

        # Wide athletic counterbalance arms.
        rot("Shoulder.L", rx=0.0, ry=1.5 - 3.0 * env, rz=3.0 * chop)
        rot("UpperArm.L", rx=4.0 - 16.0 * chop, ry=-12.0 - 30.0 * env, rz=2.0 + 8.0 * chop)
        rot("LowerArm.L", rx=-38.0 - 20.0 * env, ry=2.0, rz=-10.0)
        rot("Hand.L", rx=-4.0, ry=0.0, rz=-2.0)

        rot("Shoulder.R", rx=0.0, ry=-1.5 + 3.0 * env, rz=-3.0 * chop)
        rot("UpperArm.R", rx=4.0 + 18.0 * chop, ry=12.0 + 28.0 * env, rz=-2.0 - 8.0 * chop)
        rot("LowerArm.R", rx=-38.0 - 14.0 * env, ry=-2.0, rz=10.0)
        rot("Hand.R", rx=-4.0, ry=0.0, rz=2.0)

        # Planted left standing leg stays slightly forward (-Y) so Foot.R clears behind it (+Y).
        l_hip_rx = -14.0 - 16.0 * env
        l_knee = 24.0 + 28.0 * env
        l_foot_rx = -(hips_rx + l_hip_rx + l_knee)
        rot("UpperLeg.L", rx=l_hip_rx, ry=-5.0 - 4.0 * chop, rz=3.0 + 3.0 * chop)
        rot("LowerLeg.L", rx=l_knee, ry=0.0, rz=0.0)
        rot("Foot.L", rx=l_foot_rx, ry=0.0, rz=-2.0)
        rot("Toe.L", rx=0.0, ry=0.0, rz=0.0)

        # Chopping right leg slices BEHIND Foot.L (+Y via positive hip_pitch + knee flex) and across toward +X (negative ry).
        r_hip_rx = -14.0 + 32.0 * chop - 8.0 * windup
        r_hip_ry = 5.0 + 10.0 * windup - 28.0 * chop
        r_knee = 24.0 + 34.0 * chop + 18.0 * windup
        r_foot_rx = -(hips_rx + r_hip_rx + r_knee) + 12.0 * chop
        rot("UpperLeg.R", rx=r_hip_rx, ry=r_hip_ry, rz=-3.0 + 16.0 * chop)
        rot("LowerLeg.R", rx=r_knee, ry=0.0, rz=0.0)
        rot("Foot.R", rx=r_foot_rx, ry=-12.0 * chop, rz=10.0 * chop)
        rot("Toe.R", rx=-10.0 * chop, ry=0.0, rz=0.0)

        align_stance_feet_to_floor(arm_obj, Vector((hips_x, hips_y, hips_z)), floor_target_z=0.004)
        keyframe_all_bones(arm_obj, f)

    smooth_action_curves(arm_obj, action, frame_start, frame_end, looping=False, strength=0.30, lock_frames=[9])
    max_behind_y = -999.0
    max_cross_x = -999.0
    for f in range(frame_start, frame_end + 1):
        scene.frame_set(f)
        bpy.context.view_layer.update()
        fr = arm_obj.pose.bones["Foot.R"].head
        fl = arm_obj.pose.bones["Foot.L"].head
        max_behind_y = max(max_behind_y, fr.y - fl.y)
        max_cross_x = max(max_cross_x, fr.x)
    assert max_behind_y > 0.15, f"HeelChop: Foot.R did not slice behind Foot.L (max_behind_y={max_behind_y:.3f}m)"
    assert max_cross_x > -0.02, f"HeelChop: Foot.R did not cross toward midline/+X (max_cross_x={max_cross_x:.3f}m)"
    metrics = audit_pose_clip(
        arm_obj=arm_obj,
        action_name="HeelChop",
        frame_start=frame_start,
        frame_end=frame_end,
        expected_duration_s=dur,
        require_contralateral=False,
        min_stride_sweep_m=0.0,
        boots_obj=boots_obj,
    )
    print(f"  [HeelChop] footRBehindFootL={max_behind_y:.3f}m footRMaxCrossX={max_cross_x:.3f}m")
    save_anim_blend_and_export(
        arm_obj,
        action,
        SCRIPT_DIR / "heel_chop.blend",
        ANIM_OUT_DIR / "heel_chop.glb",
        interpolation="BEZIER",
    )
    audit_reimported_glb(ANIM_OUT_DIR / "heel_chop.glb", "HeelChop", dur)
    return metrics


def build_ball_roll() -> Dict[str, float]:
    """0.34 s one-shot sole-of-boot lateral roll across body (Foot.R raised slightly, frames 0..17 @ 50 fps)."""
    frame_start = 0
    frame_end = 17
    dur = 0.34
    arm_obj, action, boots_obj = prepare_armature_only_scene(
        action_name="BallRoll",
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
        env = _bell(t, 0.0, 0.45, 1.0)
        reach_out = _bell(t, 0.02, 0.24, 0.50)
        sweep_in = _bell(t, 0.26, 0.60, 0.98)
        foot_lift = _bell(t, 0.04, 0.48, 0.92)

        _reset_root(arm_obj)

        hips_x = 0.035 * sweep_in - 0.015 * reach_out
        hips_y = -0.010 * foot_lift
        hips_z = -0.055 - 0.062 * env

        hips_rx = 5.0 + 7.5 * env
        # Slight torso counter-lean right (-X) as R foot rolls laterally across midline toward +X.
        hips_roll = -4.5 * sweep_in + 2.0 * reach_out
        hips_yaw = 5.0 * sweep_in - 3.0 * reach_out

        rot("Hips", rx=hips_rx, ry=hips_roll, rz=hips_yaw)
        rot("Spine", rx=4.0 + 4.0 * env, ry=-3.5 * sweep_in, rz=-4.0 * sweep_in)
        rot("Chest", rx=3.0 + 3.0 * env, ry=-4.0 * sweep_in, rz=-5.0 * sweep_in)
        rot("Neck", rx=-5.0 - 4.0 * env, ry=2.5 * sweep_in, rz=2.0 * sweep_in)
        rot("Head", rx=-5.5 - 4.0 * env, ry=2.5 * sweep_in, rz=2.0 * sweep_in)

        rot("Shoulder.L", rx=0.0, ry=1.5 - 2.0 * env, rz=2.0 * sweep_in)
        rot("UpperArm.L", rx=4.0 - 8.0 * env, ry=-12.0 - 20.0 * env, rz=2.0 + 4.0 * env)
        rot("LowerArm.L", rx=-38.0 - 16.0 * env, ry=2.0, rz=-10.0)
        rot("Hand.L", rx=-4.0, ry=0.0, rz=-2.0)

        rot("Shoulder.R", rx=0.0, ry=-1.5 + 2.0 * env, rz=-2.0 * sweep_in)
        rot("UpperArm.R", rx=4.0 + 8.0 * env, ry=12.0 + 22.0 * env, rz=-2.0 - 4.0 * env)
        rot("LowerArm.R", rx=-38.0 - 18.0 * env, ry=-2.0, rz=10.0)
        rot("Hand.R", rx=-4.0, ry=0.0, rz=2.0)

        # Planted left leg absorbs lowered center of mass cleanly.
        l_hip_rx = -14.0 - 10.0 * env
        l_knee = 24.0 + 20.0 * env
        l_foot_rx = -(hips_rx + l_hip_rx + l_knee)
        rot("UpperLeg.L", rx=l_hip_rx, ry=-5.0 - 4.0 * env, rz=3.0)
        rot("LowerLeg.L", rx=l_knee, ry=0.0, rz=0.0)
        rot("Foot.L", rx=l_foot_rx, ry=0.0, rz=-2.0)
        rot("Toe.L", rx=0.0, ry=0.0, rz=0.0)

        # Rolling right foot stays slightly raised on the ball with sole sweeping right (-X) -> left (+X) across midline.
        r_hip_rx = -14.0 - 18.0 * foot_lift
        r_hip_ry = 5.0 + 16.0 * reach_out - 24.0 * sweep_in
        r_knee = 24.0 + 28.0 * foot_lift
        r_foot_rx = -(hips_rx + r_hip_rx + r_knee) + 12.0 * foot_lift
        rot("UpperLeg.R", rx=r_hip_rx, ry=r_hip_ry, rz=-3.0)
        rot("LowerLeg.R", rx=r_knee, ry=0.0, rz=0.0)
        rot("Foot.R", rx=r_foot_rx, ry=-8.0 * sweep_in + 6.0 * reach_out, rz=0.0)
        rot("Toe.R", rx=-10.0 * foot_lift, ry=0.0, rz=0.0)

        align_stance_feet_to_floor(arm_obj, Vector((hips_x, hips_y, hips_z)), floor_target_z=0.004)
        keyframe_all_bones(arm_obj, f)

    smooth_action_curves(arm_obj, action, frame_start, frame_end, looping=False, strength=0.30, lock_frames=[4, 10])
    min_r_x = 999.0
    max_r_x = -999.0
    max_r_lift = 0.0
    for f in range(frame_start, frame_end + 1):
        scene.frame_set(f)
        bpy.context.view_layer.update()
        fr = arm_obj.pose.bones["Foot.R"].head
        min_r_x = min(min_r_x, fr.x)
        max_r_x = max(max_r_x, fr.x)
        max_r_lift = max(max_r_lift, fr.z)
    assert (max_r_x - min_r_x) > 0.25, f"BallRoll: lateral sweep too small ({max_r_x - min_r_x:.3f}m)"
    metrics = audit_pose_clip(
        arm_obj=arm_obj,
        action_name="BallRoll",
        frame_start=frame_start,
        frame_end=frame_end,
        expected_duration_s=dur,
        require_contralateral=False,
        min_stride_sweep_m=0.0,
        boots_obj=boots_obj,
    )
    print(f"  [BallRoll] footRXRange=[{min_r_x:.3f}, {max_r_x:.3f}]m sweep={max_r_x - min_r_x:.3f}m maxAnkleZ={max_r_lift:.3f}m")
    save_anim_blend_and_export(
        arm_obj,
        action,
        SCRIPT_DIR / "ball_roll.blend",
        ANIM_OUT_DIR / "ball_roll.glb",
        interpolation="BEZIER",
    )
    audit_reimported_glb(ANIM_OUT_DIR / "ball_roll.glb", "BallRoll", dur)
    return metrics


def main() -> None:
    build_step_over()
    build_body_feint()
    build_roulette_turn()
    build_heel_chop()
    build_ball_roll()
    print("SKILLS COMPLETE: StepOver, BodyFeint, RouletteTurn, HeelChop, BallRoll exported and audited.")


if __name__ == "__main__":
    main()
