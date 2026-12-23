# Phase A Summary (Stages 01–06)

All Phase A stages (Pitch, Static Targets, Locomotion & Camera) are implemented, verified with Godot 4.8 headless CLI and 60 Hz simulations, and merged into the active test scene. Individual step plans `001`–`006` were removed to keep `docs/steps/` lightweight.

## Active Project Files
- `project.godot` — Godot 4.8 config (`main_scene = res://tests/test_pitch_camera.tscn`) and physical-key input actions:
  - `move_left` (`A`), `move_right` (`D`), `move_up` (`W`), `move_down` (`S`)
  - `sprint` (`Shift`), `close_control` (`Ctrl`)
- `tests/test_pitch_camera.tscn` — Single active primitive test scene containing pitch, markings, static targets, `Player`, and `Camera3D`.
- `src/player/player_controller.gd` — Statically typed `CharacterBody3D` movement script on `Player`.
- `src/camera/broadcast_camera.gd` — Statically typed `Camera3D` damped follow script on `Camera3D`.

## Verified Baseline Geometry & Conventions
- **Pitch:** 40m × 25m flat green `PlaneMesh` with `StaticBody3D` floor flush at `y = 0`. White non-overlapping line strips (`y ∈ [0.01, 0.02]`): perimeter, halfway line, right-side (`+X`) 7m × 14m penalty box outline, and `CenterMarker` (`y ∈ [0.02, 0.03]`).
- **Static Targets (flush on `y = 0`):**
  - `Goal/GoalFrame` (`StaticBody3D`, red): posts at `(20, 0, ±3.66)` (`h = 2.44m`, `w = 7.32m`), crossbar flush atop (`y ∈ [2.44, 2.62]`).
  - `Goal/GoalZone` (`Area3D`, translucent red): `x ∈ [20.0, 21.5]`, `y ∈ [0.0, 2.44]`, `z ∈ [-3.66, 3.66]` (no script yet).
  - `ReboundWall` (`StaticBody3D`, orange): `(-20, 0, 0)`, `0.5m × 2.2m × 12.0m`.
  - `TargetBlocks`: `TargetBlockLeft` `(-7, 0, -9.5)` and `TargetBlockRight` `(7, 0, -9.5)` (`StaticBody3D`, orange, `1.2m × 1.2m × 0.8m`).
- **Player (`CharacterBody3D` at `(0, 0, 0)`):**
  - `CapsuleShape3D` / `CapsuleMesh` (`r = 0.35`, `h = 1.8`, centered at `y = 0.9`, bottom flush at `y = 0`).
  - Yellow `FacingMarker` protrudes along **local `+X`** (`rotation.y` aligns `local +X` with `atan2(-dir.z, dir.x)`).
  - Three speed bands with per-instance body tint feedback (`close_control` beats `sprint` when both held):
    - Jog (default): `5.2 m/s`, accel `18.0`, decel `16.0`, high-speed turn `7.5 rad/s`, standard blue.
    - Sprint (`Shift`): `8.0 m/s`, accel `15.0`, decel `11.5`, high-speed turn `4.6 rad/s`, cyan-blue.
    - Close Control (`Ctrl`): `3.3 m/s`, accel `24.0`, decel `26.0`, high-speed turn `14.0 rad/s`, deep navy.
  - Pitch bounds clamped to `±(20.0 - 0.35)` × `±(12.5 - 0.35)`, `y = 0.0` locked.
- **Broadcast Camera (`Camera3D`):**
  - Elevated side broadcast angle, `fov = 42.0`, `follow_offset = (0, 26, 38)`, fixed orientation basis locked every frame.
  - Focal point clamped to `±8.0 × ±4.5` with frame-rate independent exponential damping (`smooth_speed = 5.5`). All four pitch corners keep the player inside the 16:9 frame.

## Notes for Phase B
- Next step number continues sequentially at `docs/steps/007_<slug>.md`.
- Godot 4.8 CLI path used locally: `C:\Users\kelsa\Desktop\godot\Godot_v4.8-stable_win64_console.exe`.
