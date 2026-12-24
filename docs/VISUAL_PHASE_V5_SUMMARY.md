# Visual Phase V5 Baseline Summary

Phase V5 completed the core Visual/3D Design Track (`V1–V5`): tuned locomotion arm swing across `CloseControl`, `Jog`, and `Sprint`, authored the remaining five separate animation-only clips (`ReceiveCushion`, `KickCharge`, `KickPass`, `KickShot`, `KickLob`), wired charge-scaled `KickCharge` hold and unified priority one-shot blending inside `PlayerVisual`, locked `FootIKSolver` onto ball surface contacts during receive and kick strike windows with spin-side foot bias, and verified the full suite (238/238 checks + 12/12 Blender 5.3 `.blend` integrity audit). `player_rig.glb` remains untouched with zero embedded animations, and core gameplay physics remain completely unchanged.

## Complete Animation-Only Asset Set (10 Separate Clips)
All clips reside as armature-only `.blend` sources under `assets_src/blender/animations/` and animation-only `.glb` exports under `assets/characters/player/animations/` (`50 fps`, Blender 5.3 slotted-action safe `LINEAR` FCurves, `0` meshes, `0` skins, `22` canonical bones, `Root` pinned at `(0, 0, 0)`):

| Clip | Library | Loop | Duration | Key Characteristic |
| --- | --- | --- | --- | --- |
| `Idle` | `&"locomotion"` | `LOOP_LINEAR` | `2.00 s` | Calm athletic breathing stance |
| `CloseControl` | `&"locomotion"` | `LOOP_LINEAR` | `0.42 s` | `2 × 0.21 s` shuffle, `UpperArm` P2P `20.88°` |
| `Jog` | `&"locomotion"` | `LOOP_LINEAR` | `0.68 s` | `2 × 0.34 s` stride, `UpperArm` P2P `37.89°` |
| `Sprint` | `&"locomotion"` | `LOOP_LINEAR` | `0.46 s` | `1 × 0.46 s` knock-on stride, `UpperArm` P2P `71.66°` |
| `DribbleTouch` | `&"actions"` | `LOOP_NONE` | `0.26 s` | Cadence-scaled touch (`0.21 -> 1.587`, `0.34 -> 0.980`, `0.46 -> 0.725`) |
| `ReceiveCushion` | `&"actions"` | `LOOP_NONE` | `0.32 s` | Soft open-body reach and recoil cushion |
| `KickCharge` | `&"actions"` | `LOOP_NONE` | `0.40 s` | Monotonic `0.0 -> 1.0` wind-up (`UpperLeg.R` `-1.44° -> 40.11°`) |
| `KickPass` | `&"actions"` | `LOOP_NONE` | `0.38 s` | Side-foot controlled push (`46.7°` external yaw) |
| `KickShot` | `&"actions"` | `LOOP_NONE` | `0.44 s` | Forward-leaning (`23.8°`) instep power drive |
| `KickLob` | `&"actions"` | `LOOP_NONE` | `0.46 s` | Backward-leaning (`-17.9°`) lofted chip & high follow-through |

- `assets/characters/player/player_rig.glb` (`233,920 B`), `assets_src/blender/player_modular.blend`, and `assets_src/blender/football.blend` remain intact (`player_rig.glb` has `0` animations and `6` separate modular meshes).

## Locomotion Arm-Swing Tuning Progression (Godot P2P `UpperArm.L/R`)
- Initial Phase V3 -> Phase V5 restrained -> **Final tuned balance:**
  - `CloseControl`: `15.91°` -> **`20.88°`** (`UpperArm ±10.5°`, `LowerArm -43°..-49°`)
  - `Jog`: `27.92°` -> **`37.89°`** (`UpperArm ±19.0°`, `LowerArm -64°..-73°`)
  - `Sprint`: `59.72°` -> **`71.66°`** (`UpperArm ±36.0°`, `LowerArm -82°..-94°`)
- Strict monotonic progression (`CloseControl < Jog < Sprint`), contralateral arm-leg timing, ground clearance, and `0.00000` loop closure preserved.

## `PlayerVisual` Action Blending & Contact Foot IK
- **Independent libraries:** `&"locomotion"` (looping) and `&"actions"` (`LOOP_NONE`), both remapped cleanly to `ModelRoot/Armature/Skeleton3D:<BoneName>`.
- **`AnimationNodeBlendTree`:**
  - `StateMachine -> TimeScale` (locomotion, speed-scaled, negative `TimeScale` backpedal)
  - `KickChargeAnim -> KickChargeSeek -> KickChargeHold (scale=0.0)` blended via `KickChargeBlend` driven by `is_charging_kick()` and `get_kick_charge()` (`blend = 0.55 / 0.73 / 0.90`).
  - `ActionTransition (5 inputs) -> ActionTimeScale -> ActionOneShot` with strict priority preemption: **`Kick* (3) > ReceiveCushion (2) > DribbleTouch (1)`**.
- **Read-only bridge signals consumed (`src/ball/ball_controller.gd`, untouched in V5):**
  - `dribble_touched` -> `DribbleTouch` one-shot + dribble IK (`0.035 m` clearance, peak `0.90`, scaled to `touch_interval`).
  - `ball_received` -> `ReceiveCushion` one-shot + receive IK (`0.035 m` clearance, `0.24 s` envelope, peak `0.95`).
  - `kick_executed` -> `KickPass` / `KickShot` / `KickLob` one-shot + strike IK (`0.030 m` clearance, `0.28 s` envelope, peak `0.95`) with spin-side foot bias (`spin_vec.y > 1.0 -> &"R"`, `spin_vec.y < -1.0 -> &"L"`, neutral -> ball side).
- **Reset (`R`):** `reset_visual()` clears `KickChargeBlend`/`KickChargeSeek`, aborts `ActionOneShot`, zeroes priority/IK envelope/mode/`FootIKSolver`/lean, and returns `AnimationTree` to `Idle`.
- **Read-only getters added on `PlayerVisual`:** `get_active_action_name()`, `get_active_action_priority()`, `is_action_active()`, `is_kick_charge_active()`, `get_kick_charge_progress()`, `get_kick_charge_blend()`, `get_foot_ik_mode()`.

## Verification Baseline
- `tests/validate_visual_v5.gd`: **238 checks, 0 failures** (`EXIT=0`).
- `tests/test_pitch_camera.tscn` headless boot (`--fixed-fps 60 --quit-after 5`): **`EXIT=0`**, zero errors/warnings.
- Blender 5.3 round-trip integrity audit: **12/12 `.blend` files passed** (`player_modular.blend`, `football.blend`, and all 10 animation sources).
- Deleted superseded `tests/validate_visual_v4.gd`.
- Core gameplay physics (`src/player/player_controller.gd`, `src/ball/ball_controller.gd`): **zero physics changes** across Phases V1–V5.
