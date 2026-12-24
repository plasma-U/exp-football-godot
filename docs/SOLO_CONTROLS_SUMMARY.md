# Solo Controls Baseline Summary (Phases A–E, Stages 01–25)

All solo player movement, loose-ball physics, dribbling, passing, shooting, aim assistance, goal detection, and aerodynamic/Magnus flight mechanics are implemented and verified on the compact 40m × 25m primitive test pitch in Godot 4.8.

## Active Project Files
- `project.godot` — Godot 4.8 (`main_scene = res://tests/test_pitch_camera.tscn`), `physics/common/physics_interpolation=true`, `rendering/anti_aliasing/quality/msaa_3d=2` (4x MSAA), and input actions:
  - Movement: `move_left` (`A`), `move_right` (`D`), `move_up` (`W`), `move_down` (`S`), `sprint` (`Shift`), `close_control` (`Ctrl`)
  - Kicks & Spin: `kick_shot` (`LMB`), `kick_pass` (`RMB`), `kick_lob` (`Space`), `spin_left` (`Q`), `spin_right` (`E`)
  - Utility: `reset` (`R`)
- `tests/test_pitch_camera.tscn` — Single active primitive test scene containing the 40m × 25m pitch, white markings, right-side penalty box, `Goal/GoalFrame` & `Goal/GoalZone`, `ReboundWall`, `TargetBlocks` (`TargetBlockLeft`, `TargetBlockRight`), `Player` (`FacingMarker`, `ChargeBar`), `Ball` (3 visual-only dark charcoal spin stripes), `AimReticle`/`AimLine`, and broadcast `Camera3D`.
- `src/player/player_controller.gd` — Statically typed `CharacterBody3D`:
  - Three hybrid-inertia speed bands (`close_control` beats `sprint`): Close Control `3.3 m/s` (deep navy), Jog `5.2 m/s` (standard blue), Sprint `8.0 m/s` (cyan-blue).
  - `Ctrl` decouples `FacingMarker` (`local +X`) from travel direction to smoothly face `aim_world_position` (`facing_turn_speed = 14.0`, holds steady below `0.05m`).
  - Charge ramp (`0.0 → 1.0` over `0.85s`) with floating `ChargeBar` (yellow → orange → red, hidden when idle/reset).
  - Kick reach window: horizontal distance `<= 1.15m`, `0.0 <= rel_y <= 0.95m`.
  - Kick input buffer (`0.28s`) capturing kick type, charge, and `Q`/`E` spin modifier at release; fires on arrival using current reticle aim.
  - Pass (`Right Click`): `7.0 → 17.5 m/s` flat ground roll with `14.0°` / `0.5` semi-assisted aim bias toward `TargetBlockLeft`, `TargetBlockRight`, and `ReboundWall` (never `GoalZone`).
  - Shot (`Left Click`): `12.0 → 25.0 m/s` horizontal, `0.6 → 7.4 m/s` vertical loft, topspin `6.0 → 22.0 rad/s`, `14.0°` / `0.5` aim bias into goal mouth interior (`z ∈ [-2.9, 2.9]`).
  - Lob (`Space`): `6.0 → 11.5 m/s` horizontal, `7.2 → 10.6 m/s` vertical, backspin `14.0 → 26.0 rad/s`.
  - Orthogonal side-spin curl (`Q`/`E`): shot `16.0 → 26.0`, lob `8.0 → 13.0`, pass `12.0 → 18.0` rad/s.
  - Public helper: `reset_to_start()`, `is_ball_in_kick_reach()`.
- `src/camera/broadcast_camera.gd` — Elevated side broadcast `Camera3D` (`fov = 42.0`, `follow_offset = (0, 26, 38)`, fixed basis, focal clamp `±8.0 × ±4.5`, exponential damping `5.5`).
- `src/aim/aim_reticle.gd` — Analytical pitch-plane ray projection reading interpolated camera/player transforms (`PHYSICS_INTERPOLATION_MODE_OFF` on reticle/line), clamped to `x ∈ [-20.0, 20.0]`, `z ∈ [-12.5, 12.5]`. Public API: `aim_world_position`, `update_aim(screen_position)`.
- `src/ball/ball_controller.gd` — Statically typed loose `RigidBody3D` (`radius = 0.20m`, spawn `(2.0, 0.20, 0.0)`, `bounce = 0.6`, `friction = 0.5`):
  - Grounded rolling resistance (`ground_rolling_decel = 2.0`, `ground_drag_coeff = 0.22`, `rest_speed_threshold = 0.08`) + no-slip roll sync on `X`/`Z` with gentle ground side-spin decay (`ground_side_spin_decel = 6.0`).
  - Perimeter containment (`x ∈ [-19.80, 19.80]`, `z ∈ [-12.30, 12.30]`) with open goal mouth up to `x = 21.30`, floor guard (`y >= 0.20`), and `already_in_goal` anti-snap guard for fast wide/high shots.
  - Rhythmic stride dribbling (`touch_reach = 0.72m`, `touch_max_height = 0.85m`): Close Control `0.21s` / `+1.0 m/s`, Jog `0.34s` / `+1.9 m/s`, Sprint `0.46s` / `+3.8 m/s`.
  - Sharp-cut turn separation (`ball_speed >= 0.5`, `vel_align < 0.707`, `cut_redirect_min = 0.35`).
  - First-touch receiving cushion (`receive_reach = 0.85m`, `ball_speed >= 4.0 m/s`, `approach_dot > 0.25`, `receive_cooldown = 0.28s`): `Ctrl`/idle tight cushion (`0.12–0.22`, max `2.2 m/s`), Jog soft redirect (`0.42–0.54`, max `7.2 m/s`), Sprint touch into space (max `12.0 m/s`).
  - Soft capsule-sphere anti-clipping depenetration at `0.55m` (`player_r = 0.35 + ball_r = 0.20`).
  - Atomic `request_kick(..., initial_ang_vel = Vector3.ZERO)` with `0.28s` post-kick cooldown/grace window.
  - Airborne quadratic drag (`air_drag_coeff = 0.016`), unified 3D Magnus acceleration (`magnus_coeff = 0.012`, `ω × v`), and airborne spin decay (`air_spin_decay = 0.75`).
  - Single-use lob landing bounce scale (`0.45`) and horizontal backspin check (`0.60`), disarming immediately after first landing contact.
  - Public API: `request_reset()`, `is_grounded()`, `request_kick(...)`.
- `src/goal/goal_zone.gd` — `Area3D` checking whole-ball-over-the-line (`x >= 20.20`, `|z| <= 3.57`, `y <= 2.44`), flashing bright green for `0.9s` before restoring translucent red. Public API: `reset_flash(suppress_current_ball: bool = false)`.

## Collision Layers
- Static world geometry (`PitchFloor`, `GoalFrame`, `ReboundWall`, `TargetBlocks`): `layer = 1`, `mask = 1`.
- `Player`: `layer = 2`, `mask = 1`.
- `Ball`: `layer = 4`, `mask = 1`.
- `GoalZone`: `layer = 0`, `mask = 4`.

## Control Contract
- `WASD`: Locomotion
- `Shift` (hold): Sprint & knock-on dribble touches / receive into space
- `Ctrl` (hold): Close control & reticle-decoupled strafe facing / tight cushion
- `Mouse Cursor`: Pitch-plane aim reticle
- `Left Click` (hold / release): Power-charged shot (topspin dip + `14°` goal assist)
- `Right Click` (hold / release): Power-charged ground pass (`14°` target block/wall assist)
- `Space` (hold / release): Lofted pass / lob (backspin hang + soft/checked landing)
- `Q` / `E` (hold while kicking): Left / Right Magnus curl
- `R`: Instant reset (player, ball, charge, buffer, spin, goal flash)

## Verified Test Totals (Godot 4.8 CLI, `--headless --fixed-fps 60`)
- `validate_phase_e.gd`: **109/109 passed**
- `validate_phase_d.gd`: **66/66 passed**
- `validate_goal_post_detection.gd`: **33/33 passed**
- `validate_aim_reticle.gd`: **82/82 passed**
- `validate_ball_spin_stripe.gd`: **55/55 passed**
- `validate_sprint_knock_on.gd`: **32/32 passed**
- `validate_close_control_facing.gd`: **25/25 passed**
- `validate_first_touch.gd`: **35/35 passed**
- `validate_ball_body_collision.gd`: **17/17 passed**
- `probe_idle_jitter.gd`: **`max_cam_d=0.000000, max_p_d=0.000000, y_changes=0`**
- `validate_ball_physics.gd`: **44/45 passed** (only the intentionally superseded Step 008 zero-air-drag flight check differed due to Step 022 aerodynamic drag)
- Scene check (`res://tests/test_pitch_camera.tscn --quit-after 5`): **exit 0, zero errors/warnings**
