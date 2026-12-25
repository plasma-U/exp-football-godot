# Visual Design Baseline Summary (Phases V1–V5 + Arm Sync)

All core Visual/3D Design Track assets, animations, procedural IK, bilateral left-foot mirroring, live foot-to-arm synchronization, and multi-actor kit/signal support are implemented and verified in Blender 5.3 and Godot 4.8. Core gameplay physics remain completely untouched.

## Blender 5.3 Pipeline & Modular Source Files
- `assets_src/.gdignore` — prevents Godot from importing `.blend`/`.py` source files.
- `assets_src/blender/export_glb.py` — metric headless `.glb` exporter (`export_yup=True`, `--input`, `--skins`, `export_animations=False`).
- `assets_src/blender/player_modular.blend` — canonical humanoid `Armature` + 6 separate modular mesh objects (`build_player_modular.py`, `apply_player_uv_materials.py`, `build_player_rig.py`, `skin_player_modular.py`).
- `assets_src/blender/football.blend` — 3D football source (`build_football.py`).
- `assets_src/blender/animations/export_anim_glb.py` — reusable animation-only exporter (`50 fps`, Blender 5.3 slotted-action safe `LINEAR` FCurves, `0` meshes, `0` skins, `22` canonical bones, `Root` pinned at `(0, 0, 0)`, biomechanical gait/arm/hand audits).
- Animation generator scripts: `build_anim_idle_close_control.py`, `build_anim_jog_sprint.py`, `build_anim_dribble_touch.py`, `build_anim_receive_kick_charge.py`, `build_anim_kicks.py`.

## Canonical Rig & 3D Football Exports
- **`assets/characters/player/player_rig.glb`** (`233,920 B`, **0 animations**, 1 `Skeleton3D`, height `1.8000 m`, soles at `0.0000 m`, mirror error `0.000000 m`):
  - **22-bone canonical hierarchy:** `Root` (`use_deform=False`, `(0,0,0)`) -> `Hips` -> `Spine` -> `Chest` -> `Neck` -> `Head`; `Shoulder/UpperArm/LowerArm/Hand.L/R`; `UpperLeg/LowerLeg/Foot/Toe.L/R` (`.L` at `X > 0`, `.R` at `X < 0` in Blender).
  - **6 strictly separate modular skinned meshes (4,560 tris combined, non-overlapping `UVMap`, 1:1 PBR slots):**
    - `Mesh_Body` (`Mat_Skin`, 1,536 tris)
    - `Mesh_Hair` (`Mat_Hair`, 240 tris)
    - `Mesh_Jersey` (`Mat_Jersey`, 968 tris)
    - `Mesh_Shorts` (`Mat_Shorts`, 616 tris)
    - `Mesh_Socks` (`Mat_Socks`, 640 tris)
    - `Mesh_Boots` (`Mat_Boots`, 560 tris)
  - Clean normalized weights (`max_inf <= 3`, `0` unweighted, `0` `Root` weight, `0` cross-region bleed).
- **`assets/props/ball/football.glb`** (`48,920 B`, **0 animations**): `Mesh_Ball` (`1,800` tris, `0.20 m` radius, centered at `(0, 0, 0)`, `Mat_BallPrimary` / `Mat_BallSecondary` spin pattern).

## Separate Animation-Only Clips (10 Clips)
All clips reside as armature-only `.blend` sources under `assets_src/blender/animations/` and animation-only `.glb` files under `assets/characters/player/animations/` (`50 fps`, `0` meshes, `0` skins, `22` canonical bones, `Root` pinned at `(0, 0, 0)`). Gait clips passed upgraded biomechanical audits (`mean_swing_knee > mean_stance_knee`, `contra_ratio = 1.00`, natural elbow backswing, tucked athletic hand corridor, active wrist/hand follow-through):

| Clip | Library | Loop | Duration | Key Verified Characteristics |
| --- | --- | --- | --- | --- |
| `Idle` | `&"locomotion"` | `LOOP_LINEAR` | `2.00 s` | Smooth breathing stance, `UpperArm` P2P `2.8°`, `Hand` P2P `5.5°` |
| `CloseControl` | `&"locomotion"` | `LOOP_LINEAR` | `0.42 s` | `2 × 0.21 s` shuffle, `UpperArm` P2P `17.8°`, `sw=34.5° > st=25.3°`, sweep `0.401 m` |
| `Jog` | `&"locomotion"` | `LOOP_LINEAR` | `0.68 s` | `2 × 0.34 s` stride, `UpperArm` P2P `39.0°`, `sw=58.4° > st=28.2°`, `Elbow.x` min `-0.091 m`, `max\|Hand.z\|` `0.267 m` |
| `Sprint` | `&"locomotion"` | `LOOP_LINEAR` | `0.46 s` | `1 × 0.46 s` stride, `UpperArm` P2P `71.6°`, `sw=62.6° > st=27.3°`, `Elbow.x` min `-0.144 m`, `max\|Hand.z\|` `0.281 m` |
| `DribbleTouch` | `&"actions"` | `LOOP_NONE` | `0.26 s` | `14` keys @ `50 fps`, cadence-scaled (`0.21->1.587`, `0.34->0.980`, `0.46->0.725`) |
| `ReceiveCushion` | `&"actions"` | `LOOP_NONE` | `0.32 s` | Soft open-body reach and recoil cushion |
| `KickCharge` | `&"actions"` | `LOOP_NONE` | `0.40 s` | Monotonic `0.0 -> 1.0` wind-up progression |
| `KickPass` | `&"actions"` | `LOOP_NONE` | `0.38 s` | Side-foot controlled push (`46.7°` external yaw, strike lean `11.1°`) |
| `KickShot` | `&"actions"` | `LOOP_NONE` | `0.44 s` | Forward-leaning (`23.8°`) instep power drive |
| `KickLob` | `&"actions"` | `LOOP_NONE` | `0.46 s` | Backward-leaning (`-17.9°`) lofted chip, high follow-through (`0.489 m`) |

All 5 one-shot action clips (`DribbleTouch`, `ReceiveCushion`, `KickPass`, `KickShot`, `KickLob`) also generate exact sagittal-plane mirrored left-foot variants (`*_L`) inside Godot's `&"actions"` library at runtime.

## Godot Visual Layer (`src/visual/`)
- **`player_visual.tscn` + `player_visual.gd` (`class_name PlayerVisual`):**
  - `ModelRoot` rotated `+90°` around `+Y` (glTF `+Z` forward -> `Player` local `+X`, `.L -> -Z`, `.R -> +Z`, soles at `Y = 0.0`).
  - `AnimationNodeBlendTree`: `StateMachine -> TimeScale` (speed-scaled, negative `TimeScale` backpedal) `-> KickChargeBlend` (`KickChargeSeek -> KickChargeHold scale=0.0`) `-> ActionOneShot` (`ActionTransition` with 10 right/left inputs, priority `Kick* (3) > ReceiveCushion (2) > DribbleTouch (1)`).
  - Canonical action getter (`get_active_action_name()`) returns un-suffixed names; `get_active_action_foot()` reports `&"L"`/`&"R"`/`&""`.
  - Procedural upper-body lean (`Spine` 45% / `Chest` 55%, pitch `[-8°, +10°]`, roll `[-8°, +8°]`).
  - Modular away-kit support: `use_custom_kit`, `kit_*_color` exports, and `apply_kit_colors(jersey, shorts, socks, boots)` using per-instance `material_override` duplicates.
  - Multi-actor signal isolation: primary `player` connects to legacy signals (`dribble_touched`, `ball_received`, `kick_executed`); secondary actors (e.g., `Opponent`) connect strictly to actor-filtered `actor_*` signals.
  - Public API: `get_skeleton()`, `get_part_mesh()`, `set_part_visible()`, `swap_part_mesh()`, `apply_kit_colors()`, `update_locomotion()`, `update_kick_charge()`, `trigger_dribble_touch()`, `bind_ball()`, `get_foot_ik_solver()`, `get_arm_sync_solver()`, `reset_visual()`.
- **`foot_ik_solver.gd` (`class_name FootIKSolver`):** Analytical two-bone `UpperLeg -> LowerLeg -> Foot` solver with forward knee pole, ground sole clamp (`Y >= 0.0`), reach clamp (`0.985 * (L1 + L2)`), NaN guards, ball-side selection, and spin-side foot bias (`spin_vec.y > 1.0 -> &"R"`, `< -1.0 -> &"L"`).
- **`arm_sync_solver.gd` (`class_name ArmSyncSolver`):** Live post-IK foot-to-arm counterbalance in glTF `Skeleton3D` space: opposite-arm backswing/abduction, elbow opening, hand extension, shoulder follow, chest counter-yaw, bilateral high-ball arm flare, live foot-stride differential bias, sharp-cut outside/inside banking, and `CloseControl` strafe guard, with exponential smoothing and clean `reset()`.

## Verification Baseline
- `tests/validate_visual_v5.gd`: **290 checks, 0 failures** (`EXIT=0`).
- Covers `player_rig.glb` (`0` animations, 22 bones, 6 modular meshes), `football.glb`, all 10 animation-only `.glb` files, mirrored `*_L` action symmetry, `ArmSyncSolver` responses, locomotion elbow backswing & tucked corridor, Foot IK invariants, kick charge hold, action priority, reset, and live solo gameplay regressions.
