# Visual Phase V4 Baseline Summary

Phase V4 added the read-only Controlled Physics Bridge signals and getters on `ball_controller.gd` and `player_controller.gd`, authored the separate non-looping `DribbleTouch` animation clip scaled to the three dribble cadence intervals (`0.21 s` / `0.34 s` / `0.46 s`), implemented the analytical two-bone procedural `FootIKSolver`, and wired smooth foot-to-ball contact blending onto `Ball.dribble_touched` with clean `R` reset. `player_rig.glb` remained untouched with zero embedded animations, and core gameplay physics remained unchanged.

## Controlled Physics Bridge (Zero Physics Changes)
- `src/ball/ball_controller.gd`:
  - Read-only signals:
    - `dribble_touched(contact_world_pos: Vector3, push_dir: Vector3, touch_interval: float)`
    - `ball_received(contact_world_pos: Vector3, out_dir: Vector3, receive_speed: float)`
    - `kick_executed(contact_world_pos: Vector3, kick_dir: Vector3, kick_type: StringName, spin_vec: Vector3)`
  - Read-only getter: `get_ball_radius() -> float` (returns `0.20 m`).
  - Optional trailing `kick_type: StringName = &""` parameter on `request_kick(...)` (defaults to `&"lob"` if `is_lob` else `&"kick"`).
- `src/player/player_controller.gd`:
  - Preserved `get_speed_band() -> StringName` and `reset_visual()` hook.
  - Added `get_locomotion_velocity() -> Vector3` and `get_facing_direction() -> Vector3`.
  - Forwarded `kick_type` as the 7th argument into `request_kick(...)`.

## Separate `DribbleTouch` Animation & Cadence Sync
- **Blender 5.3 source & export:** `assets_src/blender/animations/build_anim_dribble_touch.py` -> `dribble_touch.blend` -> `assets/characters/player/animations/dribble_touch.glb` (`32,056 B`, `0.26 s`, `50 fps`, `0` meshes, `0` skins, `22` canonical bones, `Root` pinned at `(0, 0, 0)`).
- **Godot independent `AnimationLibrary` (`&"actions"`):** `DribbleTouch` loaded with `Animation.LOOP_NONE`, routed through `DribbleTouchTimeScale -> DribbleTouchOneShot` (`fadein=0.04`, `fadeout=0.06`, `MIX_MODE_BLEND`).
- **Monotonic cadence scaling verified:** `scale(0.21) = 1.587`, `scale(0.34) = 0.980`, `scale(0.46) = 0.725`.
- `assets/characters/player/player_rig.glb` (`233,920 B`) and `assets_src/blender/player_modular.blend` remained untouched (`0` animations).

## Analytical Two-Bone Procedural Foot IK
- `src/visual/foot_ik_solver.gd` (`class_name FootIKSolver`, `RefCounted`):
  - Delta-quaternion two-bone solver for `UpperLeg -> LowerLeg -> Foot`.
  - Ball-side foot selection in `Player` local space (`-Z -> &"L"`, `+Z -> &"R"`, center deadzone alternation).
  - Forward knee pole (`(±0.15, 0, 1).normalized()` in glTF `+Z`-forward space) preventing backward knee inversion.
  - Ground sole clamp (`ankle.y >= sole_offset_y`, preventing `Y < 0.0`) and reach clamp (`[max(0.05, |L1 - L2| + 0.05), 0.985 * (L1 + L2)]`) with NaN guards.
- `src/visual/player_visual.gd`:
  - Auto-connects to sibling `Ball.dribble_touched` (null-safe for standalone tests).
  - Runs `_apply_foot_ik()` inside `_on_mixer_applied()` right after `_apply_procedural_lean()`.
  - Uses ball-surface `contact_world_pos` with `0.035 m` boot clearance back along `-push_dir`.
  - Proportional attack (`30%`) / hold (`25%`) / release (`45%`) envelope peaking at `0.90`, scaled to `touch_interval * 0.78`.
  - `reset_visual()` aborts active one-shot, zeroes IK weight/target/foot, calls `FootIKSolver.reset()`, zeroes lean, and resets `AnimationTree` to `Idle`.

## Verification Baseline (Superseded in Phase V5)
- `tests/validate_visual_v4.gd`: **192 checks, 0 failures** (`EXIT=0`).
- `tests/test_pitch_camera.tscn` headless boot: `EXIT=0`, zero errors/warnings.
- Deleted superseded `tests/validate_visual_v3.gd`.
