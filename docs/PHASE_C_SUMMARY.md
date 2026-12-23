# Phase C Summary (Stages 10–14)

All Phase C stages (Dribbling, Orientation, First Touch & Jitter/AA Fixes) are implemented, verified with Godot 4.8 headless CLI and 60 Hz simulations, and merged into `tests/test_pitch_camera.tscn`. Individual step plans `010`–`014` were removed to keep `docs/steps/` lightweight.

## Active Project Files Updated
- `src/ball/ball_controller.gd` — Added collision-free proximity touch impulse, rhythmic stride-timed dribble cadence (`close_control` / `jog` / `sprint` knock-on), momentum-preserving sharp-cut turn separation, incoming fast-ball first-touch receive cushioning/redirection, and `reset_physics_interpolation()` on reset.
- `src/player/player_controller.gd` — Added `Ctrl` (`close_control`) facing separation toward `AimReticle` (`aim_world_position`), `aim_reticle_path` export with sibling `"AimReticle"` fallback, and `reset_physics_interpolation()` in `reset_to_start()`.
- `src/aim/aim_reticle.gd` — Disabled physics interpolation (`PHYSICS_INTERPOLATION_MODE_OFF`) on `_process()`-driven `AimReticle` and `AimLine` and switched ray projection and line start to `get_global_transform_interpolated()`.
- `tests/test_pitch_camera.tscn` — Separated `Player` (`layer=2, mask=1`) and `Ball` (`layer=4, mask=1`) collision layers while keeping world static bodies on `layer=1`; restored `Camera3D` transform origin to `(0, 26, 38)`.
- `project.godot` — Enabled `physics/common/physics_interpolation=true` and `rendering/anti_aliasing/quality/msaa_3d=2` (4x MSAA).

## Verified Baseline Tuning & Mechanics
- **Collision Separation (Stage 010):**
  - Static world geometry (`PitchFloor`, `GoalFrame`, `ReboundWall`, `TargetBlocks`): `layer=1, mask=1`.
  - `Player`: `layer=2, mask=1`. `Ball`: `layer=4, mask=1`. Eliminates dead-blocking and explosive solver shoves.
- **Rhythmic Stride Dribbling & Sprint Knock-On (Stages 010–012):**
  - Gates: `touch_reach = 0.72m`, `touch_max_height = 0.85m`, `touch_min_player_speed = 0.25 m/s`, approach dot `> 0.1`.
  - Piecewise linear speed scaling (`3.3 -> 5.2 -> 8.0 m/s`):
    - Close Control (`Ctrl`, `3.3 m/s`): `interval = 0.21s`, `push_bonus = 1.0 m/s` (`cycle = 0.674s`, `peak_sep = 0.874m`).
    - Jog (`5.2 m/s`): `interval = 0.34s`, `push_bonus = 1.9 m/s` (`cycle = 1.127s`, `peak_sep = 1.214m`).
    - Sprint (`Shift`, `8.0 m/s`): `interval = 0.46s`, `push_bonus = 3.8 m/s` (`cycle = 1.867s`, `peak_sep = 2.304m`).
  - Sharp-cut turn separation (`ball_speed >= 0.5`, `vel_align < cut_align_threshold (0.707)`): blends ball velocity toward desired vector by `cut_redirect_min = 0.35` (retains ~65% prior momentum on ≥90° cuts).
  - Zero direct loft (`vel.y` untouched) and zero direct spin impulse (`ang_vel` untouched on touch frames; rolling sync comes strictly from Phase B).
- **Close-Control Facing & Orientation (Stage 013):**
  - Holding `Ctrl` decouples `FacingMarker` (`local +X`) from `WASD` travel direction and turns smoothly toward `aim_world_position` at `facing_turn_speed = 14.0` (both stationary pivot and strafe/backward movement).
  - Degenerate reticle distance (`close_control_facing_min_dist = 0.05m`) holds facing steady without jitter/NaN.
  - Releasing `Ctrl` restores velocity-aligned facing immediately.
- **First-Touch Receiving Cushion (Stage 014):**
  - Evaluated before forward dribbling, sharing `_touch_cooldown_timer` (`receive_cooldown = 0.28s`).
  - Gates: `receive_reach = 0.85m`, `0.0 <= rel_y <= 0.85m`, `ball_speed >= 4.0 m/s`, `ball_dir.dot(to_player_dir) > 0.25`.
  - Mode precedence (`close_control` beats `sprint`):
    - Close Control (`Ctrl`) / Idle: ratio `0.12` (head-on) to `0.22` (angled), clamped `[0.4, 2.2]` m/s; moving `Ctrl` blends direction by `0.75`.
    - Jog: ratio `0.42` (head-on) to `0.54` (aligned), clamped `[1.5, 7.2]` m/s; blends angled arrivals by `0.55`.
    - Sprint (`Shift`): `minf(maxf(ball_speed * 0.72, player_speed + 2.2), 12.0)` m/s along sprint direction.
- **Pitch Jitter & Line Shimmer Fix:**
  - Enabled `physics_interpolation=true`, `4x MSAA`, `PHYSICS_INTERPOLATION_MODE_OFF` on `_process()` reticle visuals with interpolated sampling, `reset_physics_interpolation()` on `R` reset, and restored `Camera3D` startup origin to `(0, 26, 38)`.

## Verified Test Totals (Godot 4.8 CLI, 60 Hz headless)
- `validate_aim_reticle.gd` (Step 007): **82/82 passed** (`max_track_err = 0.000000m`)
- `validate_ball_physics.gd` (Step 008): **45/45 passed**
- `validate_ball_spin_stripe.gd` (Step 009): **55/55 passed**
- `validate_sprint_knock_on.gd` (Step 012): **32/32 passed**
- `validate_close_control_facing.gd` (Step 013): **25/25 passed**
- `validate_first_touch.gd` (Step 014): **35/35 passed**
- Idle camera/ball stability probe (180 frames): `max_cam_d = 0.000000m`, `max_p_d = 0.000000m`, `y_changes = 0`
- Headless scene check (`res://tests/test_pitch_camera.tscn --quit-after 5`): **exit 0, zero errors/warnings**

## Notes for Phase D
- Next step number continues sequentially at `docs/steps/015_<slug>.md`.
- Start Phase D with a fresh `minimal-coder` subagent.
