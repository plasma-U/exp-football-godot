# Visual Phase V3 Baseline Summary

Phase V3 added the separate animation-only locomotion pipeline (`Idle`, `CloseControl`, `Jog`, `Sprint`), loaded all clips into an independent Godot `AnimationLibrary` driving an active `AnimationTree` (`AnimationNodeStateMachine` + `TimeScale`), layered acceleration-driven procedural upper-body lean cleanly on top of evaluated poses, and wired a minimal Controlled Bridge on `src/player/player_controller.gd`. `player_rig.glb` remained completely untouched with zero embedded animations, and core gameplay physics remained unchanged.

## Separate Animation-Only Clips (Blender 5.3)
- **Pipeline scripts:**
  - `assets_src/blender/animations/export_anim_glb.py` — reusable headless exporter (`export_format='GLB'`, `export_yup=True`, `export_animations=True`, `export_skins=False`, `export_def_bones=False`, `export_apply=False`, `export_animation_mode='ACTIONS'`, `export_nla_strips=False`, `use_selection=True`).
  - `assets_src/blender/animations/build_anim_idle_close_control.py`
  - `assets_src/blender/animations/build_anim_jog_sprint.py`
- **All clips use `50 fps`, Blender 5.3 slotted-action safe FCurve traversal, `Root` pinned at `(0, 0, 0)` (in-place), `0` meshes, `0` skins, `22` canonical bones, and `0.00000` loop endpoint error:**

| Clip | Source `.blend` | Animation-Only `.glb` | Duration | Cadence Alignment | Stride Sweep / Torso Lean |
| --- | --- | --- | --- | --- | --- |
| `Idle` | `assets_src/blender/animations/idle.blend` | `assets/characters/player/animations/idle.glb` (`109,140 B`) | `2.00 s` | Calm breathing loop | `0.007 m` / `7.7°` |
| `CloseControl` | `assets_src/blender/animations/close_control.blend` | `assets/characters/player/animations/close_control.glb` (`39,148 B`) | `0.42 s` | `2 × 0.21 s` dribble cadence | `0.370 m` / `11.3°` |
| `Jog` | `assets_src/blender/animations/jog.blend` | `assets/characters/player/animations/jog.glb` (`50,648 B`) | `0.68 s` | `2 × 0.34 s` dribble cadence | `0.868 m` / `14.8°` |
| `Sprint` | `assets_src/blender/animations/sprint.blend` | `assets/characters/player/animations/sprint.glb` (`40,916 B`) | `0.46 s` | `1 × 0.46 s` knock-on cadence | `1.045 m` / `22.4°` |

- `assets/characters/player/player_rig.glb` (`233,920 B`) and `assets_src/blender/player_modular.blend` remained strictly untouched (`0` animations).

## Godot `AnimationLibrary`, `AnimationTree` & Procedural Lean
- Updated `src/visual/player_visual.tscn` and `src/visual/player_visual.gd`:
  - Independent `AnimationLibrary` (`&"locomotion"`, `Animation.LOOP_LINEAR`) registered on `AnimationPlayer`, remapping Godot's non-skinned `_L`/`_R` node paths onto `ModelRoot/Armature/Skeleton3D:<BoneName>`.
  - Active `AnimationTree` (`AnimationNodeBlendTree` wrapping `AnimationNodeStateMachine` + `AnimationNodeTimeScale`), states `Idle`, `CloseControl`, `Jog`, `Sprint`, `xfade_time = 0.14 s`, speed-scaled playback (`0.55..1.35`).
  - Decoupled facing-vs-travel support (`Player` local `+X` forward, `-Z` left, `+Z` right): backpedal reverses playback (`TimeScale < 0` when `dot_fwd < -0.15`), pure lateral strafe keeps compact `CloseControl` cadence.
  - Procedural upper-body lean via `AnimationTree.mixer_applied`: `Spine` 45% / `Chest` 55%, pitch clamped `[-8°, +10°]` on acceleration/deceleration, roll clamped `[-8°, +8°]` on sharp lateral cuts, exponential smoothing (`10.0/s`), zeroed cleanly in `reset_visual()`.
- **Public API additions on `PlayerVisual`:** `get_animation_player()`, `get_animation_tree()`, `get_current_locomotion_state()`, `get_facing_travel_angle()`, `get_lateral_ratio()`, `get_last_time_scale()`, `get_procedural_lean()`, `update_locomotion(horizontal_velocity, speed_band, facing_forward, delta)`.

## Controlled Bridge & Verification
- `src/player/player_controller.gd` (`+10 / -0` lines, zero physics changes):
  - Read-only `get_speed_band() -> StringName` (`&"close_control"`, `&"sprint"`, `&"jog"`).
  - Null-safe `PlayerVisual.reset_visual()` call inside `reset_to_start()`.
- `tests/validate_visual_v3.gd` verified all Phase V3 invariants (`EXIT=0`, 0 failures; superseded in Phase V4).
- `tests/test_pitch_camera.tscn` headless boot clean (`EXIT=0`, zero errors/warnings).
- Deleted superseded `tests/validate_visual_v2.gd` (+ `.uid`).
