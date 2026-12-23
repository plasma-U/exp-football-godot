# Phase B Summary (Stages 07–09)

All Phase B stages (Mouse Aiming, Loose Ball Physics & Spin Readability) are implemented, verified with Godot 4.8 headless CLI and 60 Hz simulations, and merged into `tests/test_pitch_camera.tscn`. Individual step plans `007`–`009` were removed to keep `docs/steps/` lightweight.

## Active Project Files Added / Updated
- `project.godot` — Added physical-key input action `reset` (`R`, keycode `82`).
- `src/aim/aim_reticle.gd` — Statically typed analytical pitch-plane mouse projection script on `AimReticle`.
- `src/ball/ball_controller.gd` — Statically typed `RigidBody3D` loose ball physics controller on `Ball`.
- `src/player/player_controller.gd` — Added minimal `reset_to_start()` helper only (Phase A movement tuning unchanged).
- `tests/test_pitch_camera.tscn` — Added `AimReticle`, `AimLine`, `Ball`, and visual-only ball spin stripe markers (`SpinStripePrimary`, `SpinStripeSecondary`, `SpinStripePole`).

## Verified Baseline Details & Public APIs
- **Pitch-Plane Mouse Aim Reticle (`src/aim/aim_reticle.gd`):**
  - `AimReticle`: flat yellow `BoxMesh` (`0.7 × 0.03 × 0.7`, `y = 0.04`).
  - `AimLine`: flat yellow `BoxMesh` (`0.1 × 0.025 × 1.0`, `y = 0.035`), spans from player ground position to reticle; hidden when `length < 0.01`.
  - Uses analytical `Plane(Vector3.UP, 0.0).intersects_ray(...)` from `Camera3D` in `_ready()` and `_process()` (runs after `_physics_process()` camera follow, unblocked by obstacles, drift-free under camera movement).
  - Clamped to `x ∈ [-20.0, 20.0]`, `z ∈ [-12.5, 12.5]`.
  - Public API: `aim_world_position: Vector3` (always `y = 0.0`), `update_aim(screen_position: Vector2) -> void`.
- **Independent Ball Physics (`src/ball/ball_controller.gd`):**
  - `Ball` (`RigidBody3D`, white `SphereMesh` + `SphereShape3D`, `radius = 0.20m`, spawn `(2.0, 0.20, 0.0)`).
  - `PhysicsMaterial`: `bounce = 0.6`, `friction = 0.5`; `linear_damp = 0.0` & `angular_damp = 0.0` (`DAMP_MODE_REPLACE`), `can_sleep = false`.
  - Zero artificial air drag in flight. Grounded rolling resistance (`ground_rolling_decel = 2.0`, `ground_drag_coeff = 0.22`, `rest_speed_threshold = 0.08`) and no-slip roll sync run only when `is_grounded()` (`pos.y <= r + 0.03 && absf(vel.y) <= 0.35`).
  - Boundary containment inside `_integrate_forces()` keeps ball in `x ∈ [-19.80, 19.80]`, `z ∈ [-12.30, 12.30]` with restitution bounce; goal mouth (`|z| < 3.66 && y < 2.44`) stays open into `GoalZone` up to `x = 21.30` with a minimal floor guard (`y >= r`).
  - `reset` (`R`) resets `Ball` (spawn pos, zero linear/angular velocity, `Basis.IDENTITY`) in `_integrate_forces()` and calls `player.reset_to_start()`.
  - Public API: `request_reset() -> void`, `is_grounded() -> bool`.
  - Default collision layer `1` left intact for both `Player` and `Ball` (touch impulses begin in Stage `010`).
- **Spin Readability Markers (children of `Ball`, visual-only, zero `CollisionShape3D`):**
  - Shared dark charcoal flat `StandardMaterial3D` (`(0.10, 0.12, 0.16, 1)`).
  - `SpinStripePrimary` (`0.432 × 0.055 × 0.055`), `SpinStripeSecondary` (`0.048 × 0.048 × 0.428`), `SpinStripePole` (`0.06 × 0.424 × 0.06`) — distinct face coordinates (no z-fighting), readable across all 3 rotation axes from the broadcast camera.

## Verified Test Totals
- Step 007 (`validate_aim_reticle.gd`): `82/82` passed.
- Step 008 (`validate_ball_physics.gd`): `45/45` passed.
- Step 009 (`validate_ball_spin_stripe.gd`): `55/55` passed.

## Notes for Phase C
- Next step number continues sequentially at `docs/steps/010_<slug>.md`.
- Start Phase C with a fresh `minimal-coder` subagent.
