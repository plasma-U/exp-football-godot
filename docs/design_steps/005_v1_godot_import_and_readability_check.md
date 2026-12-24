# Design Step 005: Godot 4.8 GLB Import Validation & Broadcast Readability Scene

## Micro-Goal
Validate clean Godot 4.8 `.glb` import for both Phase V1 assets (`player_modular_mesh.glb` and `football.glb`) and verify broadcast-camera silhouette, ground contact, modularity, material slots, and spin-pattern readability in an isolated `tests/test_visual_v1.tscn` scene without touching gameplay files.

## Asset & Visual Contract
- **Assets validated (read-only consumption):**
  - `res://assets/characters/player/player_modular_mesh.glb`
  - `res://assets/props/ball/football.glb`
- **Isolated verification scene:** `tests/test_visual_v1.tscn`
  - Neutral primitive pitch floor (`PlaneMesh` or flat `BoxMesh` at `Y = 0.0`, muted turf green matching the gameplay test pitch mood so kit contrast is accurate).
  - Simple directional sunlight + soft ambient environment matching clear daylight legibility (no heavy post-processing, no VFX).
  - Instanced `player_modular_mesh.glb` placed at `(0.0, 0.0, 0.0)` with boot soles resting cleanly on `Y = 0.0`.
  - Instanced `football.glb` placed at `(1.2, 0.20, 0.0)` (clearly beside the player for scale comparison) resting cleanly on `Y = 0.0`, plus a second reference copy at `(2.4, 0.20, 0.0)` rotated at an oblique angle (or spun slowly in preview mode only if running interactively) to verify 360° high-contrast pattern readability.
  - Broadcast `Camera3D` matching the baseline contract from `docs/SOLO_CONTROLS_SUMMARY.md`: `fov = 42.0`, position `(0.0, 26.0, 38.0)` looking at `(0.0, 0.0, 0.0)` (same elevated side broadcast perspective used in gameplay).
  - Optional reference primitive capsule (`height = 1.80 m`, `radius = 0.35 m`, placed off to the side at `(-2.0, 0.90, 0.0)`) for visual height/width parity comparison against the gameplay collision envelope.
- **Headless validation script:** `tests/validate_visual_v1.gd` asserting:
  1. Both `.glb` files load cleanly in Godot 4.8 as `PackedScene` without errors or warnings.
  2. `player_modular_mesh.glb` instantiates all 6 exact separate `MeshInstance3D` nodes (`Mesh_Body`, `Mesh_Hair`, `Mesh_Jersey`, `Mesh_Shorts`, `Mesh_Socks`, `Mesh_Boots`) — never fused into a single mesh.
  3. Each player mesh exposes its exact assigned `StandardMaterial3D` slot name (`Mat_Skin`, `Mat_Hair`, `Mat_Jersey`, `Mat_Shorts`, `Mat_Socks`, `Mat_Boots`), valid UV array (`Mesh.ARRAY_TEX_UV`), and zero `Skeleton3D` / zero `AnimationPlayer` animations.
  4. Combined player visual AABB height equals `1.80 m ± 0.02 m` and minimum `Y` equals `0.0 ± 0.01 m` (soles flush on pitch plane).
  5. `football.glb` instantiates `Mesh_Ball` with exact radius `0.20 m ± 0.01 m` (AABB span `0.40 m ± 0.02 m` per axis), exact material slot names (`Mat_BallPrimary`, `Mat_BallSecondary`), valid UV array (`Mesh.ARRAY_TEX_UV`), and zero `AnimationPlayer` animations.
  6. `tests/test_visual_v1.tscn` instantiates cleanly with zero errors/warnings and confirms `assets_src/` is excluded from Godot resource import.
  7. Independent modular part toggling check: hiding/showing any single player mesh (`Mesh_Jersey`, `Mesh_Hair`, etc.) leaves the other 5 meshes visible and intact.
- **Broadcast visual readability check:** Confirm from the `fov = 42.0`, `(0, 26, 38)` broadcast camera view (and an optional close inspection angle/note) that:
  - Player silhouette clearly separates head/hair, torso jersey, shorts, socks, and high-contrast boots against green turf.
  - Football reads crisply at `0.20 m` radius beside the boots with unmistakable dark/light spin contrast.
  - Neither boot soles nor ball bottom clip into or visibly float above `Y = 0.0`.
- **Untouched gameplay contract:** `tests/test_pitch_camera.tscn`, `project.godot` (`main_scene` unchanged), `src/player/`, `src/ball/`, `src/camera/`, `src/aim/`, and `src/goal/` remain completely untouched.

## Physics & Gameplay Boundary
None — purely visual validation in an isolated test scene. Zero changes to core gameplay physics, `src/` gameplay scripts, or `tests/test_pitch_camera.tscn`.

## Acceptance Criteria
- [ ] Godot 4.8 imports `assets/characters/player/player_modular_mesh.glb` and `assets/props/ball/football.glb` with zero errors/warnings and keeps `assets_src/` ignored.
- [ ] `tests/validate_visual_v1.gd` passes 100% of automated checks in Godot 4.8 headless mode (modularity, exact 6 player mesh names, exact 6 player material names, `Mesh_Ball` + 2 ball material names, UVs present, exact `1.80 m` height / `Y = 0.0` soles, `0.20 m` ball radius, zero embedded animations, zero skeleton, modular visibility toggle).
- [ ] `tests/test_visual_v1.tscn` loads cleanly via headless scene check (`--quit-after 5`, exit code `0`, zero errors/warnings).
- [ ] Broadcast-camera readability (`fov = 42.0`, offset `(0, 26, 38)`) is confirmed visually (or documented via rendered screenshot check if GUI/render inspection is performed).
- [ ] `tests/test_pitch_camera.tscn` and all gameplay files remain completely unmodified and still pass scene load check.

## Verification & Cleanup
- **Godot 4.8 CLI asset import pass:**
  - `"C:\Users\kelsa\Desktop\godot\Godot_v4.8-stable_win64_console.exe" --headless --editor --quit-after 1`
- **Godot 4.8 CLI headless validation:**
  - `"C:\Users\kelsa\Desktop\godot\Godot_v4.8-stable_win64_console.exe" --headless --script res://tests/validate_visual_v1.gd`
  - `"C:\Users\kelsa\Desktop\godot\Godot_v4.8-stable_win64_console.exe" --headless res://tests/test_visual_v1.tscn --quit-after 5`
- **Existing gameplay scene integrity check (untouched):**
  - `"C:\Users\kelsa\Desktop\godot\Godot_v4.8-stable_win64_console.exe" --headless res://tests/test_pitch_camera.tscn --quit-after 5`
- **Cleanup:** Remove any disposable screenshot/debug probe files generated during inspection; retain `tests/test_visual_v1.tscn` and `tests/validate_visual_v1.gd` as the Phase V1 baseline check (to be superseded and cleaned up during Phase V2 wrap-up when `PlayerVisual` mounts on `Player`).

## Strict Non-Goals
- Do NOT modify `project.godot` (keep `main_scene = res://tests/test_pitch_camera.tscn`).
- Do NOT modify `tests/test_pitch_camera.tscn` or any script under `src/`.
- Do NOT create `src/visual/player_visual.tscn`, `Skeleton3D`, `AnimationTree`, or Foot IK yet (Phases V2–V4).
- Do NOT add animations, gameplay input handlers, audio, UI overlays, or stadium scenery to `tests/test_visual_v1.tscn`.
- Do NOT bake or create `player_rig.glb` in Phase V1.
