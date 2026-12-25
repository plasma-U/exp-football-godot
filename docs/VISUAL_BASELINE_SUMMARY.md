# Visual Design Baseline Summary (Phases V1–V7 + Arm Sync)

All core Visual/3D Design Track assets, animations, procedural IK, bilateral left-foot mirroring, live foot-to-arm synchronization, dedicated `StandingTackle`, `TurnKick`, `SideVolley`, and `PivotTurn` animations/routing, and multi-actor kit/signal support are implemented in Blender 5.3 and Godot 4.8. Core gameplay physics remain completely untouched.

## Blender 5.3 Pipeline & Modular Source Files
- `assets_src/.gdignore` — prevents Godot from importing `.blend`/`.py` source files.
- `assets_src/blender/export_glb.py` — metric headless `.glb` exporter (`export_yup=True`, `--input`, `--skins`, `export_animations=False`).
- `assets_src/blender/player_modular.blend` — canonical humanoid `Armature` + 6 separate modular mesh objects (`build_player_modular.py`, `apply_player_uv_materials.py`, `build_player_rig.py`, `skin_player_modular.py`).
- `assets_src/blender/football.blend` — 3D football source (`build_football.py`).
- `assets_src/blender/animations/export_anim_glb.py` — reusable animation-only exporter (`50 fps`, Blender 5.3 slotted-action safe `LINEAR` FCurves, `0` meshes, `0` skins, `22` canonical bones, `Root` pinned at `(0, 0, 0)`, biomechanical gait/arm/hand audits).
- Animation generator scripts: `build_anim_idle_close_control.py`, `build_anim_jog_sprint.py`, `build_anim_dribble_touch.py`, `build_anim_receive_kick_charge.py`, `build_anim_kicks.py`, `build_anim_standing_tackle.py`, `build_anim_turn_strikes.py`.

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

## Separate Animation-Only Clips (14 Clips)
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
| `StandingTackle` | `&"actions"` | `LOOP_NONE` | `0.36 s` | Low lunging medial block (`hipsDrop=0.099 m`, `rFootSweep=0.932 m`, `peakFootRZ=0.160 m`, `peakYaw=34.4°`, `bootMinZ=-0.0021 m`, `handP2P=(16.5°,13.7°)`) |
| `TurnKick` | `&"actions"` | `LOOP_NONE` | `0.44 s` | Side-turning hook/drive (`hipsYawSweep=55.8° [-23.8°,32.0°]`, `hipsDrop=0.058 m`, `peakFootRZ=0.515 m`, `bootMinZ=-0.0009 m`, `minKneeFlex=0.249`, `handP2P=(22.4°,19.0°)`) |
| `SideVolley` | `&"actions"` | `LOOP_NONE` | `0.46 s` | High side-on volley (`peakFootRZ=0.704 m`, `hipsYawSweep=45.2° [-19.5°,25.7°]`, `hipsDrop=0.089 m`, `bootMinZ=-0.0099 m`, `minKneeFlex=0.179`, `handP2P=(17.9°,17.9°)`) |
| `PivotTurn` | `&"actions"` | `LOOP_NONE` | `0.34 s` | Sharp-cut 180° reversal pivot (`hipsDrop=0.071 m`, `hipsYawSweep=47.6° [-19.7°,27.9°]`, `peakFootRZ=0.178 m`, `bootMinZ=0.0003 m`, `minKneeFlex=0.284`, `handP2P=(17.9°,17.9°)`) |

All 9 one-shot action clips (`DribbleTouch`, `ReceiveCushion`, `KickPass`, `KickShot`, `KickLob`, `StandingTackle`, `TurnKick`, `SideVolley`, `PivotTurn`) also generate exact sagittal-plane mirrored left-foot variants (`*_L`) inside Godot's `&"actions"` library at runtime.

## Godot Visual Layer (`src/visual/`)
- **`player_visual.tscn` + `player_visual.gd` (`class_name PlayerVisual`):**
  - `ModelRoot` rotated `+90°` around `+Y` (glTF `+Z` forward -> `Player` local `+X`, `.L -> -Z`, `.R -> +Z`, soles at `Y = 0.0`).
  - `AnimationNodeBlendTree`: `StateMachine -> TimeScale` (speed-scaled, negative `TimeScale` backpedal) `-> KickChargeBlend` (`KickChargeSeek -> KickChargeHold scale=0.0`) `-> ActionOneShot` (`ActionTransition` with 18 right/left inputs, priority `Kick*/StandingTackle/TurnKick/SideVolley (3) > ReceiveCushion (2) > DribbleTouch/PivotTurn (1)`).
  - Angle/height kick routing: non-tackle kicks at `rel_y >= 0.42 m` route to `SideVolley`; kicks with `|kick_angle| >= 38°` route to `TurnKick` (selecting foot by turn direction unless spin bias overrides); straight low kicks route to `KickPass`/`KickShot`/`KickLob`.
  - Velocity reversal routing: `update_locomotion()` triggers `PivotTurn` at `PRIORITY_DRIBBLE` when `speed >= 2.2 m/s`, `vel_dir.dot(prev_travel_dir) <= -0.25`, and cooldown (`0.45 s`) is ready.
  - Read-only Controlled Bridge hooks: `Player` and `Opponent` emit `standing_tackle_started(lunge_dir)` on tackle start (triggering `StandingTackle` on miss or hit); `Ball` tags tackle emits with `&"tackle"` so `PlayerVisual` locks Foot IK + `ArmSyncSolver` without restarting the already-playing lunge clip.
  - Canonical action getter (`get_active_action_name()`) returns un-suffixed names; `get_active_action_foot()` reports `&"L"`/`&"R"`/`&""`.
  - Procedural upper-body lean (`Spine` 45% / `Chest` 55%, pitch `[-8°, +10°]`, roll `[-8°, +8°]`).
  - Modular away-kit support: `use_custom_kit`, `kit_*_color` exports, and `apply_kit_colors(jersey, shorts, socks, boots)` using per-instance `material_override` duplicates.
  - Multi-actor signal isolation: primary `player` connects to legacy signals (`dribble_touched`, `ball_received`, `kick_executed`); secondary actors (e.g., `Opponent`) connect strictly to actor-filtered `actor_*` signals.
  - Public API: `get_skeleton()`, `get_part_mesh()`, `set_part_visible()`, `swap_part_mesh()`, `apply_kit_colors()`, `update_locomotion()`, `update_kick_charge()`, `trigger_dribble_touch()`, `bind_ball()`, `get_foot_ik_solver()`, `get_arm_sync_solver()`, `reset_visual()`.
- **`foot_ik_solver.gd` (`class_name FootIKSolver`):** Analytical two-bone `UpperLeg -> LowerLeg -> Foot` solver with forward knee pole, ground sole clamp (`Y >= 0.0`), reach clamp (`0.985 * (L1 + L2)`), NaN guards, ball-side selection, and spin-side foot bias (`spin_vec.y > 1.0 -> &"R"`, `< -1.0 -> &"L"`).
- **`arm_sync_solver.gd` (`class_name ArmSyncSolver`):** Live post-IK foot-to-arm counterbalance in glTF `Skeleton3D` space: opposite-arm backswing/abduction, elbow opening, hand extension, shoulder follow, chest counter-yaw, bilateral high-ball arm flare, live foot-stride differential bias, sharp-cut outside/inside banking, and `CloseControl` strafe guard, with exponential smoothing and clean `reset()`.

## Goalkeeper Visual Rig & Animations (1.88 m, 7 Modular Parts, 8 GK Clips)
- **`assets/characters/goalkeeper/goalkeeper_rig.glb`** (**0 animations**, height `1.88 m`, canonical 22-bone hierarchy, 7 separate modular skinned meshes): `Mesh_Body`, `Mesh_Hair`, `Mesh_Jersey`, `Mesh_Shorts`, `Mesh_Socks`, `Mesh_Boots`, `Mesh_Gloves`.
- **`src/visual/goalkeeper_visual.tscn` + `src/visual/goalkeeper_visual.gd` (`class_name GoalkeeperVisual`):**
  - `ModelRoot` rotated `+90°` around `+Y`, loads separate animation-only clips into `&"gk_locomotion"` (including shared outfield `Jog`/`Sprint` remapped onto the GK skeleton) and `&"gk_actions"` (with runtime sagittal-plane mirrored `*_L` variants).
  - Supports custom modular kits (`use_custom_kit`, `kit_jersey_color`, `kit_shorts_color`, `kit_socks_color`, `kit_gloves_color`, `kit_boots_color`, `apply_gk_kit_colors()`), procedural hand reach toward saved ball targets, and `get_ball_hold_world_position()`.
  - Auto-binds to parent `GoalkeeperController` signals (`gk_dive_started`, `gk_catch_started`, `gk_distribute_started`) and `Ball` GK signals (`gk_ball_caught`, `gk_ball_parried`, `gk_ball_distributed`) with keeper-instance isolation.
- **8 Separate Goalkeeper Animation-Only Clips** under `assets/characters/goalkeeper/animations/` (**22 total** separate animation-only `.glb` clips across outfield + GK):
  - Locomotion (`&"gk_locomotion"`, `LOOP_LINEAR`): `gk_ready_idle.glb` (`GK_ReadyIdle`), `gk_side_shuffle.glb` (`GK_SideShuffle`), `gk_hold_idle.glb` (`GK_HoldIdle`), plus shared `Jog` / `Sprint` from `assets/characters/player/animations/`.
  - Actions (`&"gk_actions"`, `LOOP_NONE`): `gk_dive_low.glb` (`GK_DiveLow`), `gk_dive_high.glb` (`GK_DiveHigh`), `gk_catch_stand.glb` (`GK_CatchStand`), `gk_throw_pass.glb` (`GK_ThrowPass`), `gk_drop_kick.glb` (`GK_DropKick`).
  - Runtime sagittal-plane mirrored `*_L` variants generated for `GK_DiveLow`, `GK_DiveHigh`, `GK_ThrowPass`, and `GK_DropKick`.

## Verification Baseline
- `tests/validate_gk.gd`: **57 checks, 0 failures** (`EXIT=0`), covering `tests/test_1v1_gk.tscn` (`run/main_scene`), 4 actors + 2 distinct modular 7-part GK kits, 20-step Magnus trajectory prediction, catch/glove hold/`SUPPORT_GK_BUILDUP`/`SAVE!` banner/distribution for both `HomeGK` and `AwayGK`, hard corner dive & outward parry, fair beatable upper-90 shot (`glove_reach_radius = 0.88`), kickoff AI pause/reset, Opponent far-corner aiming & chip lob vs rushed GK, GK anti-spin stability, and `reset_match()`.
- `tests/validate_visual_v5.gd`: **387 checks, 0 failures** (`EXIT=0`), covering all 14 outfield animation-only clips, `TurnKick`/`SideVolley`/`PivotTurn` (+ `*_L` mirrors), angle/height kick routing, and reversal `PivotTurn` cooldown/reset.
- `tests/validate_1v1.gd`: **70 checks, 0 failures** (`EXIT=0`), including standing tackle HIT/MISS `PlayerVisual` assertions expecting `&"StandingTackle"` and AI anti-spin stability checks (`max_frame_yaw_step=0.1250`, `yaw_sign_reversals=0`, jockey `max_frame_yaw_step=0.0274`).
- Covers `player_rig.glb` (`0` animations, 22 bones, 6 modular meshes), `goalkeeper_rig.glb` (`0` animations, 22 bones, 7 modular meshes), `football.glb`, all 22 animation-only `.glb` files, mirrored `*_L` action symmetry, `ArmSyncSolver` responses, locomotion elbow backswing & tucked corridor, Foot IK invariants, kick charge hold, action priority, `StandingTackle` start/hit bridge, `TurnKick`/`SideVolley`/`PivotTurn` routing & mirroring, reset, and live `1v1` / `1+GK vs 1+GK` gameplay regressions.
