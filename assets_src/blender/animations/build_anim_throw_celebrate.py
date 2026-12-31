"""Author and export ThrowIn, CelebrateRun, and SprintCutTurn animations (Blender 5.3 CLI).

Idempotent headless Blender 5.3 script:
    "C:\\Program Files\\Blender Foundation\\Blender 5.3\\blender.exe" --background --python assets_src/blender/animations/build_anim_throw_celebrate.py

Outputs:
    assets_src/blender/animations/throw_in.blend
    assets_src/blender/animations/celebrate_run.blend
    assets_src/blender/animations/sprint_cut_turn.blend
    assets/characters/player/animations/throw_in.glb
    assets/characters/player/animations/celebrate_run.glb
    assets/characters/player/animations/sprint_cut_turn.glb

Never modifies player_modular.blend or player_rig.glb.
"""

from __future__ import annotations

import math
import sys
from pathlib import Path
from typing import Dict, Sequence, Tuple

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
    enforce_exact_loop_closure,
    keyframe_all_bones,
    prepare_armature_only_scene,
    save_anim_blend_and_export,
    set_bone_world_rot,
)

THROW_BLEND = SCRIPT_DIR / "throw_in.blend"
THROW_GLB = ANIM_OUT_DIR / "throw_in.glb"
CELEB_BLEND = SCRIPT_DIR / "celebrate_run.blend"
CELEB_GLB = ANIM_OUT_DIR / "celebrate_run.glb"
CUT_BLEND = SCRIPT_DIR / "sprint_cut_turn.blend"
CUT_GLB = ANIM_OUT_DIR / "sprint_cut_turn.glb"


def _reset_root(arm_obj: bpy.types.Object) -> None:
    pb = arm_obj.pose.bones["Root"]
    pb.rotation_mode = "QUATERNION"
    pb.location = Vector((0.0, 0.0, 0.0))
    pb.rotation_quaternion = Quaternion((1.0, 0.0, 0.0, 0.0))


def _smoothstep(t: float) -> float:
    t = max(0.0, min(1.0, t))
    return t * t * (3.0 - 2.0 * t)


def _eval_keys(keys: Sequence[Tuple[float, float]], t: float) -> float:
    if t <= keys[0][0]:
        return keys[0][1]
    if t >= keys[-1][0]:
        return keys[-1][1]
    for i in range(len(keys) - 1):
        t0, v0 = keys[i]
        t1, v1 = keys[i + 1]
        if t <= t1:
            local = (t - t0) / max(1e-6, t1 - t0)
            return v0 + (v1 - v0) * _smoothstep(local)
    return keys[-1][1]


def _audit_oneshot_clip(
    arm_obj: bpy.types.Object,
    action_name: str,
    frame_start: int,
    frame_end: int,
    expected_duration_s: float,
    boots_obj=None,
) -> Dict[str, float]:
    scene = bpy.context.scene
    fps = scene.render.fps / scene.render.fps_base
    duration_s = (frame_end - frame_start) / fps
    assert abs(duration_s - expected_duration_s) <= 0.02, (
        f"{action_name}: duration {duration_s:.4f}s != {expected_duration_s:.4f}s"
    )
    assert len(arm_obj.data.bones) == 22
    assert {b.name for b in arm_obj.data.bones} == set(EXPECTED_BONES)

    max_root_pos_err = 0.0
    max_root_rot_err = 0.0
    min_boot_z = 999.0
    for f in range(frame_start, frame_end + 1):
        scene.frame_set(f)
        bpy.context.view_layer.update()
        root_pb = arm_obj.pose.bones["Root"]
        max_root_pos_err = max(max_root_pos_err, root_pb.location.length)
        max_root_rot_err = max(max_root_rot_err, root_pb.rotation_quaternion.angle)
        min_boot_z = min(min_boot_z, compute_boot_min_z(arm_obj, boots_obj))

    assert max_root_pos_err <= 1e-5, f"{action_name}: Root moved {max_root_pos_err:.6f}m"
    assert max_root_rot_err <= 1e-5, f"{action_name}: Root rotated {max_root_rot_err:.6f}rad"
    assert min_boot_z >= -0.025, f"{action_name}: boot sole clipped ({min_boot_z:.4f}m)"
    print(f"[AUDIT PASS] {action_name:<14} dur={duration_s:.2f}s | bootMinZ={min_boot_z:.4f}m")
    return {"duration_s": duration_s, "min_boot_z": min_boot_z}


def build_throw_in() -> Dict[str, float]:
    """0.56 s two-handed overhead throw-in (frames 0..28 @ 50 fps)."""
    frame_start = 0
    frame_end = 28
    arm_obj, action, boots_obj = prepare_armature_only_scene(
        action_name="ThrowIn",
        frame_start=frame_start,
        frame_end=frame_end,
        fps=SCENE_FPS,
        keep_boots_for_audit=True,
    )
    scene = bpy.context.scene
    prev_q: Dict[str, Quaternion] = {}

    def rot(name: str, rx: float = 0.0, ry: float = 0.0, rz: float = 0.0) -> None:
        prev_q[name] = set_bone_world_rot(arm_obj, name, rx, ry, rz, prev_q.get(name))

    spine_pitch_k = [(0.0, 2.0), (0.28, -14.0), (0.48, 12.0), (0.64, 17.0), (1.0, 5.0)]
    chest_pitch_k = [(0.0, 2.0), (0.28, -12.0), (0.48, 10.0), (0.64, 14.0), (1.0, 4.0)]
    arm_pitch_k = [(0.0, -110.0), (0.28, 152.0), (0.46, -152.0), (0.64, -108.0), (1.0, -52.0)]
    # Wait: in world X-axis rotation, downward arm (0,0,-1) rotated by -155 deg swings FORWARD & UP!
    # So to go overhead behind head (+Y, +Z), rotate around +X by ~ -205 (= +155 deg -> backward & up!).
    # Smooth continuous arc via overhead: 0->-105->-195->-145->-95->-50!
    arm_pitch_k = [(0.0, -95.0), (0.28, -198.0), (0.48, -148.0), (0.64, -98.0), (1.0, -45.0)]
    elbow_k = [(0.0, -42.0), (0.28, -62.0), (0.48, -28.0), (0.64, -16.0), (1.0, -24.0)]
    hips_z_k = [(0.0, -0.02), (0.28, -0.04), (0.55, -0.06), (1.0, -0.02)]

    for f in range(frame_start, frame_end + 1):
        scene.frame_set(f)
        t = (f - frame_start) / float(frame_end - frame_start)
        _reset_root(arm_obj)

        sp_rx = _eval_keys(spine_pitch_k, t)
        ch_rx = _eval_keys(chest_pitch_k, t)
        a_rx = _eval_keys(arm_pitch_k, t)
        el_rx = _eval_keys(elbow_k, t)
        hz = _eval_keys(hips_z_k, t)

        rot("Hips", rx=sp_rx * 0.25, ry=0.0, rz=0.0)
        rot("Spine", rx=sp_rx, ry=0.0, rz=0.0)
        rot("Chest", rx=ch_rx, ry=0.0, rz=0.0)
        rot("Neck", rx=-sp_rx * 0.45, ry=0.0, rz=0.0)
        rot("Head", rx=-ch_rx * 0.40, ry=0.0, rz=0.0)

        # Symmetrical two-handed ball grip overhead.
        for side, sx in (("L", 1.0), ("R", -1.0)):
            rot(f"Shoulder.{side}", rx=-12.0, ry=0.0, rz=-8.0 * sx)
            rot(f"UpperArm.{side}", rx=a_rx, ry=-14.0 * sx, rz=0.0)
            rot(f"LowerArm.{side}", rx=el_rx, ry=0.0, rz=-12.0 * sx)
            rot(f"Hand.{side}", rx=-8.0, ry=0.0, rz=-6.0 * sx)

        # Split planted stance.
        rot("UpperLeg.L", rx=-16.0, ry=2.0, rz=3.0)
        rot("LowerLeg.L", rx=22.0, ry=0.0, rz=0.0)
        rot("Foot.L", rx=-6.0, ry=0.0, rz=0.0)
        rot("Toe.L", rx=0.0, ry=0.0, rz=0.0)

        rot("UpperLeg.R", rx=14.0, ry=-2.0, rz=-3.0)
        rot("LowerLeg.R", rx=18.0, ry=0.0, rz=0.0)
        rot("Foot.R", rx=-16.0, ry=0.0, rz=0.0)
        rot("Toe.R", rx=-8.0, ry=0.0, rz=0.0)

        align_stance_feet_to_floor(arm_obj, Vector((0.0, 0.0, hz)), floor_target_z=0.002)
        keyframe_all_bones(arm_obj, f)

    metrics = _audit_oneshot_clip(arm_obj, "ThrowIn", frame_start, frame_end, 0.56, boots_obj)
    save_anim_blend_and_export(arm_obj, action, THROW_BLEND, THROW_GLB, interpolation="LINEAR")
    audit_reimported_glb(THROW_GLB, "ThrowIn", 0.56)
    return metrics


def build_celebrate_run() -> Dict[str, float]:
    """0.56 s seamless joyful triumph run loop (frames 0..28 @ 50 fps)."""
    frame_start = 0
    frame_end = 28
    arm_obj, action, boots_obj = prepare_armature_only_scene(
        action_name="CelebrateRun",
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
        bounce = -math.sin(2.0 * ang - 0.2 * math.pi)
        pump = math.sin(2.0 * ang)

        _reset_root(arm_obj)
        hips_x = 0.02 * math.sin(ang)
        hips_z = -0.05 + 0.042 * bounce

        # Proud upright chest, head looking up toward the sky in joy.
        rot("Hips", rx=3.5 + 1.5 * bounce, ry=-3.2 * math.sin(ang), rz=-7.0 * stride)
        rot("Spine", rx=-4.5, ry=1.5 * math.sin(ang), rz=4.5 * stride)
        rot("Chest", rx=-6.0, ry=1.0 * math.sin(ang), rz=5.5 * stride)
        rot("Neck", rx=-8.0, ry=0.0, rz=0.0)
        rot("Head", rx=-10.0, ry=2.0 * math.sin(ang), rz=0.0)

        # Arms raised high in rhythmic triumphant airplane / fist pump.
        rot("Shoulder.L", rx=-8.0, ry=-8.0, rz=0.0)
        rot("UpperArm.L", rx=-125.0 + 12.0 * pump, ry=42.0, rz=14.0)
        rot("LowerArm.L", rx=-26.0 + 12.0 * pump, ry=8.0, rz=0.0)
        rot("Hand.L", rx=-10.0, ry=0.0, rz=0.0)

        rot("Shoulder.R", rx=-8.0, ry=8.0, rz=0.0)
        rot("UpperArm.R", rx=-125.0 - 12.0 * pump, ry=-42.0, rz=-14.0)
        rot("LowerArm.R", rx=-26.0 - 12.0 * pump, ry=-8.0, rz=0.0)
        rot("Hand.R", rx=-10.0, ry=0.0, rz=0.0)

        for side, a in (("L", ang), ("R", ang + math.pi)):
            sx = 1.0 if side == "L" else -1.0
            s = math.cos(a)
            swing = max(0.0, -math.sin(a))
            stance = max(0.0, math.sin(a))
            trail = max(0.0, -s)
            hip_pitch = -8.0 - 30.0 * s - 8.0 * swing
            knee_flex = 18.0 + 62.0 * swing + 12.0 * stance
            foot_neutral = -(3.5 + hip_pitch + knee_flex)
            foot_pitch = foot_neutral * (1.0 - 0.55 * swing - 0.5 * trail) + (24.0 * trail - 10.0 * swing) * 0.5
            rot(f"UpperLeg.{side}", rx=hip_pitch, ry=1.5 * sx, rz=2.0 * sx)
            rot(f"LowerLeg.{side}", rx=knee_flex, ry=0.0, rz=0.0)
            rot(f"Foot.{side}", rx=foot_pitch, ry=0.0, rz=0.0)
            rot(f"Toe.{side}", rx=-16.0 * trail, ry=0.0, rz=0.0)

        align_stance_feet_to_floor(arm_obj, Vector((hips_x, 0.0, hips_z)), floor_target_z=0.002)
        keyframe_all_bones(arm_obj, f)

    enforce_exact_loop_closure(arm_obj, frame_start, frame_end)
    metrics = audit_pose_clip(
        arm_obj=arm_obj,
        action_name="CelebrateRun",
        frame_start=frame_start,
        frame_end=frame_end,
        expected_duration_s=0.56,
        require_contralateral=False,
        min_stride_sweep_m=0.45,
        boots_obj=boots_obj,
    )
    save_anim_blend_and_export(arm_obj, action, CELEB_BLEND, CELEB_GLB, interpolation="LINEAR")
    audit_reimported_glb(CELEB_GLB, "CelebrateRun", 0.56)
    return metrics


def build_sprint_cut_turn() -> Dict[str, float]:
    """0.38 s explosive low-CG sprint cut/turn deceleration plant (frames 0..19 @ 50 fps)."""
    frame_start = 0
    frame_end = 19
    arm_obj, action, boots_obj = prepare_armature_only_scene(
        action_name="SprintCutTurn",
        frame_start=frame_start,
        frame_end=frame_end,
        fps=SCENE_FPS,
        keep_boots_for_audit=True,
    )
    scene = bpy.context.scene
    prev_q: Dict[str, Quaternion] = {}

    def rot(name: str, rx: float = 0.0, ry: float = 0.0, rz: float = 0.0) -> None:
        prev_q[name] = set_bone_world_rot(arm_obj, name, rx, ry, rz, prev_q.get(name))

    hips_z_k = [(0.0, -0.05), (0.35, -0.125), (0.62, -0.105), (1.0, -0.04)]
    hips_yaw_k = [(0.0, -8.0), (0.35, 32.0), (0.65, 58.0), (1.0, 12.0)]
    lean_k = [(0.0, 14.0), (0.35, 18.0), (0.65, 22.0), (1.0, 12.0)]
    roll_k = [(0.0, -4.0), (0.38, -18.0), (0.68, -14.0), (1.0, -2.0)]
    knee_r_k = [(0.0, 22.0), (0.38, 56.0), (0.68, 42.0), (1.0, 18.0)]
    knee_l_k = [(0.0, 38.0), (0.38, 68.0), (0.68, 46.0), (1.0, 20.0)]

    for f in range(frame_start, frame_end + 1):
        scene.frame_set(f)
        t = (f - frame_start) / float(frame_end - frame_start)
        _reset_root(arm_obj)
        hz = _eval_keys(hips_z_k, t)
        hy = _eval_keys(hips_yaw_k, t)
        ln = _eval_keys(lean_k, t)
        rl = _eval_keys(roll_k, t)

        rot("Hips", rx=ln * 0.5, ry=rl, rz=hy)
        rot("Spine", rx=ln * 0.45, ry=rl * 0.4, rz=-hy * 0.25)
        rot("Chest", rx=ln * 0.35, ry=rl * 0.3, rz=-hy * 0.20)
        rot("Neck", rx=-ln * 0.35, ry=-rl * 0.3, rz=0.0)
        rot("Head", rx=-ln * 0.35, ry=-rl * 0.3, rz=-hy * 0.30)

        # Wide counterbalance arms flaring during sharp cut.
        rot("Shoulder.L", rx=4.0, ry=8.0, rz=0.0)
        rot("UpperArm.L", rx=-22.0, ry=46.0, rz=8.0)
        rot("LowerArm.L", rx=-58.0, ry=0.0, rz=-10.0)
        rot("Hand.L", rx=-8.0, ry=0.0, rz=0.0)

        rot("Shoulder.R", rx=-4.0, ry=-8.0, rz=0.0)
        rot("UpperArm.R", rx=18.0, ry=-38.0, rz=-8.0)
        rot("LowerArm.R", rx=-52.0, ry=0.0, rz=10.0)
        rot("Hand.R", rx=-8.0, ry=0.0, rz=0.0)

        kr = _eval_keys(knee_r_k, t)
        kl = _eval_keys(knee_l_k, t)
        rot("UpperLeg.R", rx=-24.0, ry=-8.0, rz=-10.0)
        rot("LowerLeg.R", rx=kr, ry=0.0, rz=0.0)
        rot("Foot.R", rx=-kr * 0.45, ry=0.0, rz=4.0)
        rot("Toe.R", rx=-6.0, ry=0.0, rz=0.0)

        rot("UpperLeg.L", rx=-38.0, ry=8.0, rz=8.0)
        rot("LowerLeg.L", rx=kl, ry=0.0, rz=0.0)
        rot("Foot.L", rx=-kl * 0.40, ry=0.0, rz=-4.0)
        rot("Toe.L", rx=-10.0, ry=0.0, rz=0.0)

        align_stance_feet_to_floor(arm_obj, Vector((0.0, 0.0, hz)), floor_target_z=0.002)
        keyframe_all_bones(arm_obj, f)

    metrics = _audit_oneshot_clip(arm_obj, "SprintCutTurn", frame_start, frame_end, 0.38, boots_obj)
    save_anim_blend_and_export(arm_obj, action, CUT_BLEND, CUT_GLB, interpolation="LINEAR")
    audit_reimported_glb(CUT_GLB, "SprintCutTurn", 0.38)
    return metrics


def main() -> None:
    build_throw_in()
    build_celebrate_run()
    build_sprint_cut_turn()
    print("[DONE] Built ThrowIn, CelebrateRun, SprintCutTurn.")


if __name__ == "__main__":
    main()
