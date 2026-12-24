# Visual Phase V2 Baseline Summary

Phase V2 added the canonical 22-bone humanoid `Armature`, independently skinned all 6 modular footballer mesh objects with deterministic normalized weights, exported the zero-animation canonical rig (`player_rig.glb`), built the `+X`-aligned modular `PlayerVisual` scene/script, mounted both `PlayerVisual` and `BallVisual` (`football.glb`) inside `tests/test_pitch_camera.tscn`, restored `tests/test_pitch_camera.tscn` as `run/main_scene`, and removed all superseded Phase V1 artifacts. Core gameplay physics and controllers remained completely untouched.

## Canonical Armature & Modular Skinning
- **Rig generator:** `assets_src/blender/build_player_rig.py` (idempotent, updates `assets_src/blender/player_modular.blend`).
- **Skinning script:** `assets_src/blender/skin_player_modular.py` (deterministic analytical weights with edge-BFS island isolation; pose deformation audited and reset to identity rest pose before saving).
- **Exact 22-bone hierarchy** (`Armature` at `(0, 0, 0)`, scale `(1, 1, 1)`, Blender `-Y` forward, `+Z` up, `.L` at `X > 0`, `.R` at `X < 0`, max mirror error `0.000000 m`):
  - Core: `Root` (`use_deform=False`, `(0, 0, 0)`) -> `Hips` -> `Spine` -> `Chest` -> `Neck` -> `Head`
  - Left arm: `Chest` -> `Shoulder.L` -> `UpperArm.L` -> `LowerArm.L` -> `Hand.L`
  - Right arm: `Chest` -> `Shoulder.R` -> `UpperArm.R` -> `LowerArm.R` -> `Hand.R`
  - Left leg: `Hips` -> `UpperLeg.L` -> `LowerLeg.L` -> `Foot.L` -> `Toe.L`
  - Right leg: `Hips` -> `UpperLeg.R` -> `LowerLeg.R` -> `Foot.R` -> `Toe.R`
- **Weight audit across all 6 separate meshes** (`0` unweighted, `0` `Root` weight, `0` cross-side/cross-region bleed, `max_sum_err = 0.000000`):
  - `Mesh_Body`: 778 verts, 13 groups, `max_inf = 2`
  - `Mesh_Hair`: 122 verts, 1 group (`Head` 100%), `max_inf = 1`
  - `Mesh_Jersey`: 515 verts, 8 groups, `max_inf = 2`
  - `Mesh_Shorts`: 330 verts, 4 groups, `max_inf = 2`
  - `Mesh_Socks`: 324 verts, 4 groups, `max_inf = 2`
  - `Mesh_Boots`: 284 verts, 6 groups, `max_inf = 3`
- **Joint deformation pose checks passed (reset to rest pose after audit):** `knee_bend`, `hip_stride`, `ankle_flex`, `shoulder_swing`, `elbow_bend`.

## `.glb` Outputs & Modular `PlayerVisual`
- **Export helper:** `assets_src/blender/export_glb.py` updated with optional `--input` and `--skins` flags (`export_skins=True`, `export_def_bones=False`, `export_apply=False`, `export_animations=False`, `export_yup=True`), preserving `football.glb` defaults.
- **Canonical rig `.glb`:** `assets/characters/player/player_rig.glb` (233,920 bytes, **0 animations**, 1 `Skeleton3D` with 22 bones including `Root`, 6 separate skinned `MeshInstance3D` nodes with intact `UVMap` and `Mat_*` slots).
- **Football `.glb`:** `assets/props/ball/football.glb` (48,920 bytes, unchanged from Phase V1).
- **Godot modular wrapper:**
  - `src/visual/player_visual.tscn` — `PlayerVisual` (`Node3D`) -> `ModelRoot` (rotated `+90°` around `+Y` so glTF `+Z` forward -> `Player` local `+X`, `.L` -> `-Z`, `.R` -> `+Z`, soles at `Y = 0.0`, height `1.8000 m`).
  - `src/visual/player_visual.gd` (`class_name PlayerVisual`) — public API:
    - `get_skeleton() -> Skeleton3D`
    - `get_part_mesh(part_name: String) -> MeshInstance3D`
    - `set_part_visible(part_name: String, is_visible: bool) -> void`
    - `swap_part_mesh(part_name: String, new_mesh: Mesh) -> void`
    - `reset_visual() -> void`

## Scene Integration & Cleanup
- `tests/test_pitch_camera.tscn`:
  - `Player/BodyMesh` and `Player/FacingMarker` replaced by `Player/PlayerVisual` (`res://src/visual/player_visual.tscn`); `CollisionShape3D`, `ChargeBar`, and `layer=2 / mask=1` preserved.
  - `Ball/BallMesh` and `Ball/SpinStripe*` replaced by `Ball/BallVisual` (`res://assets/props/ball/football.glb`); `CollisionShape3D`, `RigidBody3D` physics, and `layer=4 / mask=1` preserved.
- `project.godot`: restored `run/main_scene="res://tests/test_pitch_camera.tscn"`.
- Deleted superseded Phase V1 artifacts: `player_modular_mesh.glb` (+ `.import`), `tests/test_visual_v1.tscn`, `tests/validate_visual_v1.gd` (+ `.uid`).
- Read-only bridge signals/getters added to core gameplay scripts: **None** (`src/player/player_controller.gd` and `src/ball/ball_controller.gd` untouched).
- Verification: `tests/validate_visual_v2.gd` (`EXIT=0`, all assertions passed); main scene headless boot (`--fixed-fps 60 --quit-after 5`, `EXIT=0`, zero errors/warnings).
