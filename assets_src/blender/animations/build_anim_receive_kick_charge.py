"""Author and export separate ReceiveCushion and KickCharge animations (Phase V5, Step 002).

Idempotent headless Blender 5.3 CLI script:
    "C:\\Program Files\\Blender Foundation\\Blender 5.3\\blender.exe" --background --python assets_src/blender/animations/build_anim_receive_kick_charge.py

Outputs:
    assets_src/blender/animations/receive_cushion.blend (Action: ReceiveCushion, 0.32 s, 0 meshes, 22 bones)
    assets_src/blender/animations/kick_charge.blend     (Action: KickCharge,     0.40 s, 0 meshes, 22 bones)
    assets/characters/player/animations/receive_cushion.glb
    assets/characters/player/animations/kick_charge.glb

Never modifies assets_src/blender/player_modular.blend or assets/characters/player/player_rig.glb.
"""

from __future__ import annotations

import math
import sys
from pathlib import Path
from typing import Dict, List, Sequence, Tuple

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
    audit_reimported_glb,
    compute_boot_min_z,
    keyframe_all_bones,
    prepare_armature_only_scene,
    save_anim_blend_and_export,
    set_bone_world_rot,
)

RECEIVE_BLEND = SCRIPT_DIR / "receive_cushion.blend"
RECEIVE_GLB = ANIM_OUT_DIR / "receive_cushion.glb"
CHARGE_BLEND = SCRIPT_DIR / "kick_charge.blend"
CHARGE_GLB = ANIM_OUT_DIR / "kick_charge.glb"


def _reset_root(arm_obj: bpy.types.Object) -> None:
    pb = arm_obj.pose.bones["Root"]
    pb.rotation_mode = "QUATERNION"
    pb.location = Vector((0.0, 0.0, 0.0))
    pb.rotation_quaternion = Quaternion((1.0, 0.0, 0.0, 0.0))


def _lerp(a: float, b: float, t: float) -> float:
    return a + (b - a) * t


def _smoothstep(t: float) -> float:
    t = max(0.0, min(1.0, t))
    return t * t * (3.0 - 2.0 * t)


def _eval_keyframes(keys: Sequence[Tuple[float, float]], t: float) -> float:
    """Evaluate piecewise smoothstep curve from sorted (time_norm, value) pairs."""
    if t <= keys[0][0]:
        return keys[0][1]
    if t >= keys[-1][0]:
        return keys[-1][1]
    for i in range(len(keys) - 1):
        t0, v0 = keys[i]
        t1, v1 = keys[i + 1]
        if t <= t1:
            local = (t - t0) / max(1e-6, t1 - t0)
            return _lerp(v0, v1, _smoothstep(local))
    return keys[-1][1]


def _audit_non_looping_clip(
    arm_obj: bpy.types.Object,
    action_name: str,
    frame_start: int,
    frame_end: int,
    expected_duration_s: float,
    boots_obj=None,
) -> Dict[str, object]:
    """Audit grounding, knee flexion, Root stability, and track continuity for one-shot clips."""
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
    min_knee_flex = 999.0
    r_thigh_pitch_deg: List[float] = []
    r_foot_y: List[float] = []

    for f in range(frame_start, frame_end + 1):
        scene.frame_set(f)
        bpy.context.view_layer.update()

        root_pb = arm_obj.pose.bones["Root"]
        max_root_pos_err = max(max_root_pos_err, root_pb.location.length)
        max_root_rot_err = max(max_root_rot_err, root_pb.rotation_quaternion.angle)

        min_boot_z = min(min_boot_z, compute_boot_min_z(arm_obj, boots_obj))

        for side in ("L", "R"):
            ul = arm_obj.pose.bones[f"UpperLeg.{side}"]
            ll = arm_obj.pose.bones[f"LowerLeg.{side}"]
            thigh_dir = (ul.tail - ul.head).normalized()
            shin_dir = (ll.tail - ll.head).normalized()
            knee_flex_signed = -(shin_dir.y * thigh_dir.z - shin_dir.z * thigh_dir.y)
            min_knee_flex = min(min_knee_flex, knee_flex_signed)

        ur = arm_obj.pose.bones["UpperLeg.R"]
        td = (ur.tail - ur.head).normalized()
        # Positive when thigh sweeps backward (+Y), negative when forward (-Y).
        r_thigh_pitch_deg.append(math.degrees(math.atan2(td.y, -td.z)))
        r_foot_y.append(arm_obj.pose.bones["Foot.R"].head.y)

    assert max_root_pos_err <= 1e-5, f"{action_name}: Root moved {max_root_pos_err:.6f} m"
    assert max_root_rot_err <= 1e-5, f"{action_name}: Root rotated {max_root_rot_err:.6f} rad"
    assert min_boot_z >= -0.02, f"{action_name}: boot sole clipped below -0.02 m ({min_boot_z:.4f})"
    assert min_knee_flex >= -0.02, f"{action_name}: knee hyperextended ({min_knee_flex:.4f})"

    print(
        f"[AUDIT PASS] {action_name:<15} dur={duration_s:.2f}s | frames={frame_end - frame_start} | "
        f"bootMinZ={min_boot_z:.4f}m | minKneeFlex={min_knee_flex:.3f} | "
        f"RThigh=[{min(r_thigh_pitch_deg):.1f}, {max(r_thigh_pitch_deg):.1f}]deg | "
        f"RootErr=({max_root_pos_err:.5f}m, {max_root_rot_err:.5f}rad)"
    )
    return {
        "duration_s": duration_s,
        "min_boot_z": min_boot_z,
        "min_knee_flex": min_knee_flex,
        "r_thigh_pitch_deg": r_thigh_pitch_deg,
        "r_foot_y": r_foot_y,
    }


def build_receive_cushion() -> None:
    """0.32 s non-looping athletic ball-receiving cushion (frames 0..16 @ 50 fps)."""
    frame_start = 0
    frame_end = 16
    arm_obj, action, boots_obj = prepare_armature_only_scene(
        action_name="ReceiveCushion",
        frame_start=frame_start,
        frame_end=frame_end,
        fps=SCENE_FPS,
        keep_boots_for_audit=True,
    )
    scene = bpy.context.scene
    prev_q: Dict[str, Quaternion] = {}

    def rot(name: str, rx: float = 0.0, ry: float = 0.0, rz: float = 0.0) -> None:
        prev_q[name] = set_bone_world_rot(arm_obj, name, rx, ry, rz, prev_q.get(name))

    # Key curves: ready (0.0) -> forward reach (0.25) -> soft recoil cushion (0.58) -> settled stance (1.0).
    r_hip_rx = [(0.0, -8.0), (0.25, -26.0), (0.58, -5.0), (1.0, -9.0)]
    r_hip_rz = [(0.0, -4.0), (0.25, -24.0), (0.58, -16.0), (1.0, -4.0)]
    r_knee_rx = [(0.0, 14.0), (0.25, 28.0), (0.58, 42.0), (1.0, 18.0)]
    r_foot_rx = [(0.0, -6.0), (0.25, -14.0), (0.58, 4.0), (1.0, -9.0)]
    r_foot_rz = [(0.0, 2.0), (0.25, 16.0), (0.58, 12.0), (1.0, 2.0)]

    l_hip_rx = [(0.0, -7.0), (0.25, -12.0), (0.58, -16.0), (1.0, -9.0)]
    l_knee_rx = [(0.0, 14.0), (0.25, 24.0), (0.58, 30.0), (1.0, 18.0)]

    hips_z_curve = [(0.0, -0.028), (0.25, -0.044), (0.58, -0.068), (1.0, -0.036)]
    # +Z rotates Left (+X) back and Right (-X) forward: reach forward with R leg => hyaw > 0; recoil back => hyaw < 0.
    hips_yaw_curve = [(0.0, 0.0), (0.25, 7.0), (0.58, -5.0), (1.0, 0.0)]
    spine_rx_curve = [(0.0, 4.0), (0.25, 8.0), (0.58, 2.0), (1.0, 5.0)]
    chest_rx_curve = [(0.0, 3.0), (0.25, 6.0), (0.58, 1.0), (1.0, 4.0)]
    arm_spread_curve = [(0.0, -8.0), (0.25, -2.0), (0.58, 2.0), (1.0, -6.0)]

    for f in range(frame_start, frame_end + 1):
        scene.frame_set(f)
        t = (f - frame_start) / float(frame_end - frame_start)
        _reset_root(arm_obj)

        hrx = 4.5
        hyaw = _eval_keyframes(hips_yaw_curve, t)
        hz = _eval_keyframes(hips_z_curve, t)
        srx = _eval_keyframes(spine_rx_curve, t)
        crx = _eval_keyframes(chest_rx_curve, t)
        spread = _eval_keyframes(arm_spread_curve, t)
        torso_lean_rx = hrx + srx + crx
        arm_comp = -0.85 * torso_lean_rx
        sh_rz = -0.30 * hyaw
        hand_wave = math.sin(max(0.0, t - 0.10) * math.pi)

        rot("Hips", rx=hrx, ry=-1.5 * math.sin(t * math.pi), rz=hyaw)
        rot("Spine", rx=srx, ry=0.0, rz=-0.6 * hyaw)
        rot("Chest", rx=crx, ry=0.0, rz=-0.5 * hyaw)
        rot("Neck", rx=-3.0, ry=0.0, rz=0.3 * hyaw)
        rot("Head", rx=-2.5, ry=0.0, rz=0.2 * hyaw)

        # Restrained wide balancing arms compensated for torso lean; true outward abduction signs (L: -ry, R: +ry).
        rot("Shoulder.L", rx=0.0, ry=2.5, rz=sh_rz)
        rot("UpperArm.L", rx=arm_comp - 2.0 + 8.0 * math.sin(t * math.pi), ry=-spread, rz=7.0)
        rot("LowerArm.L", rx=-32.0 - 10.0 * math.sin(t * math.pi), ry=4.0, rz=-6.0)
        rot("Hand.L", rx=-4.0 - 6.0 * hand_wave, ry=0.0, rz=-3.0 + 2.5 * hand_wave)

        rot("Shoulder.R", rx=0.0, ry=-2.5, rz=sh_rz)
        rot("UpperArm.R", rx=arm_comp + 2.0 + 6.0 * math.sin(t * math.pi), ry=spread, rz=-10.0)
        rot("LowerArm.R", rx=-28.0 - 6.0 * math.sin(t * math.pi), ry=-4.0, rz=6.0)
        rot("Hand.R", rx=-4.0 + 6.0 * hand_wave, ry=0.0, rz=3.0 - 2.5 * hand_wave)

        # Plant foot (.L) stays firmly grounded.
        lh = _eval_keyframes(l_hip_rx, t)
        lk = _eval_keyframes(l_knee_rx, t)
        rot("UpperLeg.L", rx=lh, ry=1.5, rz=3.0)
        rot("LowerLeg.L", rx=lk, ry=0.0, rz=0.0)
        rot("Foot.L", rx=-(lh + lk), ry=0.0, rz=-3.0)
        rot("Toe.L", rx=0.0, ry=0.0, rz=0.0)

        # Receiving foot (.R) reaches forward, cushions gently back, settles.
        rh = _eval_keyframes(r_hip_rx, t)
        rhrz = _eval_keyframes(r_hip_rz, t)
        rk = _eval_keyframes(r_knee_rx, t)
        rfx = _eval_keyframes(r_foot_rx, t)
        rfz = _eval_keyframes(r_foot_rz, t)
        rot("UpperLeg.R", rx=rh, ry=-2.0, rz=rhrz)
        rot("LowerLeg.R", rx=rk, ry=0.0, rz=0.0)
        rot("Foot.R", rx=rfx, ry=0.0, rz=rfz)
        rot("Toe.R", rx=-4.0, ry=0.0, rz=0.0)

        align_stance_feet_to_floor(arm_obj, Vector((0.0, 0.0, hz)), floor_target_z=0.002)
        keyframe_all_bones(arm_obj, f)

    _audit_non_looping_clip(arm_obj, "ReceiveCushion", frame_start, frame_end, 0.32, boots_obj)
    save_anim_blend_and_export(arm_obj, action, RECEIVE_BLEND, RECEIVE_GLB, interpolation="LINEAR")
    audit_reimported_glb(RECEIVE_GLB, "ReceiveCushion", 0.32)


def build_kick_charge() -> None:
    """0.40 s non-looping monotonic 0.0 -> 1.0 kick wind-up progression (frames 0..20 @ 50 fps)."""
    frame_start = 0
    frame_end = 20
    arm_obj, action, boots_obj = prepare_armature_only_scene(
        action_name="KickCharge",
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
        # Strictly linear normalized parameter for clean charge-scaled seek/hold in Godot.
        t = (f - frame_start) / float(frame_end - frame_start)
        _reset_root(arm_obj)

        hips_z = _lerp(-0.026, -0.052, t)
        hips_rx = _lerp(4.0, 7.0, t)
        hips_yaw = _lerp(0.0, -16.0, t)
        hips_roll = _lerp(0.0, 3.0, t)
        spine_rx = _lerp(3.0, 5.5, t)
        chest_rx = _lerp(2.5, 4.5, t)
        torso_lean_rx = hips_rx + spine_rx + chest_rx
        arm_comp = -0.85 * torso_lean_rx
        sh_rz = _lerp(0.0, 3.5, t)

        rot("Hips", rx=hips_rx, ry=hips_roll, rz=hips_yaw)
        rot("Spine", rx=spine_rx, ry=_lerp(0.0, -1.5, t), rz=_lerp(0.0, 9.0, t))
        rot("Chest", rx=chest_rx, ry=_lerp(0.0, -1.2, t), rz=_lerp(0.0, 11.0, t))
        rot("Neck", rx=_lerp(-2.5, -4.5, t), ry=0.0, rz=_lerp(0.0, -4.0, t))
        rot("Head", rx=_lerp(-2.5, -3.5, t), ry=0.0, rz=_lerp(0.0, -3.0, t))

        # Opposite arm (.L) opens forward/outward for counterbalance; .R draws back slightly; compensated for torso lean.
        rot("Shoulder.L", rx=_lerp(0.0, -2.5, t), ry=_lerp(1.5, 4.0, t), rz=sh_rz)
        rot("UpperArm.L", rx=arm_comp + _lerp(0.0, -28.0, t), ry=_lerp(18.0, 34.0, t), rz=_lerp(4.0, 7.0, t))
        rot("LowerArm.L", rx=_lerp(-24.0, -48.0, t), ry=4.0, rz=-6.0)
        rot("Hand.L", rx=_lerp(-3.0, -10.0, t), ry=0.0, rz=_lerp(-2.0, -5.0, t))

        rot("Shoulder.R", rx=_lerp(0.0, 1.5, t), ry=_lerp(-1.5, -3.0, t), rz=sh_rz)
        rot("UpperArm.R", rx=arm_comp + _lerp(0.0, 18.0, t), ry=_lerp(-18.0, -26.0, t), rz=_lerp(-4.0, -7.0, t))
        rot("LowerArm.R", rx=_lerp(-24.0, -40.0, t), ry=-4.0, rz=6.0)
        rot("Hand.R", rx=_lerp(-3.0, 4.0, t), ry=0.0, rz=_lerp(2.0, 4.0, t))

        # Plant leg (.L) lowers and anchors steadily beside the ball line.
        lh = _lerp(-6.0, -14.0, t)
        lk = _lerp(12.0, 26.0, t)
        rot("UpperLeg.L", rx=lh, ry=1.5, rz=_lerp(2.0, 4.0, t))
        rot("LowerLeg.L", rx=lk, ry=0.0, rz=0.0)
        rot("Foot.L", rx=-(lh + lk), ry=0.0, rz=_lerp(-2.0, -4.0, t))
        rot("Toe.L", rx=0.0, ry=0.0, rz=0.0)

        # Striking leg (.R) sweeps monotonically backward into coiled apex.
        rh = _lerp(-4.0, 36.0, t)
        rk = _lerp(12.0, 78.0, t)
        rf = _lerp(-8.0, 24.0, t)
        rot("UpperLeg.R", rx=rh, ry=-1.5, rz=_lerp(-2.0, -6.0, t))
        rot("LowerLeg.R", rx=rk, ry=0.0, rz=0.0)
        rot("Foot.R", rx=rf, ry=0.0, rz=2.0)
        rot("Toe.R", rx=_lerp(0.0, 10.0, t), ry=0.0, rz=0.0)

        align_stance_feet_to_floor(arm_obj, Vector((_lerp(0.0, 0.02, t), 0.0, hips_z)), floor_target_z=0.002)
        keyframe_all_bones(arm_obj, f)

    metrics = _audit_non_looping_clip(arm_obj, "KickCharge", frame_start, frame_end, 0.40, boots_obj)
    pitches: List[float] = metrics["r_thigh_pitch_deg"]  # type: ignore[assignment]
    for i in range(1, len(pitches)):
        assert pitches[i] > pitches[i - 1] + 0.1, (
            f"KickCharge backswing not strictly monotonic at frame {i}: {pitches[i-1]:.2f} -> {pitches[i]:.2f}"
        )
    print(f"[MONOTONIC PASS] KickCharge UpperLeg.R pitch: {pitches[0]:.2f}deg -> {pitches[-1]:.2f}deg")

    save_anim_blend_and_export(arm_obj, action, CHARGE_BLEND, CHARGE_GLB, interpolation="LINEAR")
    audit_reimported_glb(CHARGE_GLB, "KickCharge", 0.40)


def main() -> None:
    build_receive_cushion()
    build_kick_charge()
    print("STEP 002 COMPLETE: ReceiveCushion & KickCharge exported and verified.")


if __name__ == "__main__":
    main()