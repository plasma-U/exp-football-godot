# exp-football-godot

An **experimental hobby project** exploring simulation-grade football mechanics, positional team AI, modular 3D animation, and automated visual-mechanical inspection in **Godot 4.x** (GDScript) with **Blender 5.3** asset pipelines.

> **Clean-Room Note:** This repository is built strictly for learning and gameplay experimentation. It contains no copyrighted material, trademarks, proprietary assets, or references to commercial games, leagues, clubs, federations, or real athletes.

## Branches

| Branch | Focus |
| :--- | :--- |
| `main` | Stable baseline: 11v11 4-4-2 positional AI, modular outfield & GK rigs with 22 animation-only `.glb` clips, embedded Inspection API, 5-scenario audit battery, and 11 headless validation suites. |
| `mechanics-refinement` *(current)* | Active refinement branch: **44** modular animation-only `.glb` clips (`75+` mirrored directional variants), two-stage frame smoothing, playable skill moves & sliding tackle, aerial chest traps & headers, refined AI/GK mechanics, **13-scenario** live GPU audit suite, and **12** headless validation suites (`1,780` checks). |

## Key Features (`mechanics-refinement`)

### Core Gameplay & Ball Physics
- Inertia-based locomotion with close control, sprint-reversal cutback touch, and bounded facing turn rates.
- Charged passes, shots, and lobs with manual aim reticle, subtle pass/shot assist cones, topspin/backspin, and symmetric Magnus curl spin.
- Playable aerial controls: chest trapping (`receive_max_height = 1.55 m`) and standing/jumping headers (`header_max_height = 2.25 m`).
- Standing tackle (contextual on `LMB`/`RMB` off-ball), sliding tackle (`X`) with smooth post-hit glide decay, opponent stagger recovery, and shoulder-barge separation.
- **5 Playable Skill Moves (`C` + modifiers):** `StepOver`, `BodyFeint`, `RouletteTurn`, `HeelChop`, and `BallRoll`.

### Tactical AI & 11v11 4-4-2 Mode
- Positional AI brains (`DefenderBrain`, `MidfielderBrain`, `ForwardBrain`) coordinated by `TeamCoordinator` and `UtilityBrain` in a 4-4-2 shape.
- Trajectory-predicting `GoalkeeperController` with narrowing angles, low/high dives, standing catches, sweeping smother claims, high aerial punches, distribution (throw/drop kick), and dive getup recovery.
- Active human player switching, pass-and-switch support, spectator mode, and 5 smart camera modes.

### Modular 3D Rigs & 44 Animation-Only `.glb` Clips
- Editable Blender 5.3 sources under `assets_src/` (excluded from Godot imports via `.gdignore`), exported as `.glb` under `assets/`.
- **Outfield Rig (`1.80 m`):** 6 separable modular mesh parts (`Mesh_Body`, `Mesh_Hair`, `Mesh_Jersey`, `Mesh_Shorts`, `Mesh_Socks`, `Mesh_Boots`) on a canonical 22-bone skeleton (`0` baked animations in rig `.glb`).
- **Goalkeeper Rig (`1.88 m`):** 7 separable modular mesh parts (adds `Mesh_Gloves`) on the shared 22-bone bone layout.
- **44 Separate Animation-Only `.glb` Clips** (`0` meshes, `0` skins, `22` bones, `66` channels each) loaded into independent `AnimationLibrary` resources with runtime sagittal `_L` mirroring (`75+` playable directional variants):
  - **Outfield Locomotion (9):** `Idle`, `Walk`, `CloseControl`, `JockeyStance`, `Jog`, `Sprint`, `StrafeLeft`, `StrafeRight`, `Backpedal`.
  - **Outfield Actions & Strikes (15):** `DribbleTouch`, `ReceiveCushion`, `ChestTrap`, `KickCharge`, `KickPass`, `KickShot`, `KickLob`, `TurnKick`, `SideVolley`, `CurlStrike`, `BackheelPass`, `HeaderStand`, `HeaderJump`, `PivotTurn`, `HardStop`.
  - **Skill Moves & Physical/Defense (9):** `StepOver`, `BodyFeint`, `RouletteTurn`, `HeelChop`, `BallRoll`, `StandingTackle`, `SlideTackle`, `ShoulderBarge`, `StaggerRecover`.
  - **Goalkeeper (11):** `GK_ReadyIdle`, `GK_SideShuffle`, `GK_HoldIdle`, `GK_CatchStand`, `GK_DiveLow`, `GK_DiveHigh`, `GK_ThrowPass`, `GK_DropKick`, `GK_PunchClear`, `GK_RecoverGetup`, `GK_SmotherLow` (plus shared `Jog`/`Sprint` remapped onto the GK skeleton).
- Procedural runtime **Foot IK**, **Arm Sync**, dynamic torso lean, and sole floor guard.

### Two-Stage Frame Smoothing
- **Offline (Blender 5.3):** `smooth_action_curves()` applies hemisphere-safe temporal quaternion SLERP (`[0.5*s, 1-s, 0.5*s]`) with periodic loop wrapping and locked strike/impact frames, exported with `BEZIER` (`AUTO_CLAMPED`) curves.
- **Runtime (Godot 4.x):** `INTERPOLATION_CUBIC` on all loaded and mirrored tracks, exponentially damped `TimeScale` transitions, and `PoseSmoother` (`STIFFNESS_LOCOMOTION = 20.0`, `STIFFNESS_IMPACT = 42.0`) running before procedural lean, IK, and floor guards.

### Autonomous Inspection API & Audit Suite
- Embedded loopback HTTP/JSON server (`127.0.0.1:19870`, Autoload `InspectionAPI`; auto-on in GPU windows, auto-off in `--headless` unless `--inspect-api`).
- Deterministic frame stepping (`/sim/step`), multi-segment input sequences (`/sim/sequence`), camera override presets, 14-bone `BiomechTelemetry`, and zero-dependency native Godot `FilmstripComposer`.
- Python 3 stdlib client (`tools/inspect_client.py`) and **13-scenario** live GPU audit battery (`tools/audit_scenarios.py`): `dribble_and_turn`, `kicks_and_volleys`, `standing_tackle`, `goalkeeper_audit`, `match_11v11_ai`, `gk_extended_audit`, `aerial_and_curl`, `agility_and_cuts`, `duel_1v1_live`, `match_11v11_extended`, `skills_and_moves`, `headers_and_specials`, `slide_tackle_and_gk_ext`.

## Test Scenes

| Scene | Purpose |
| :--- | :--- |
| `tests/test_11v11.tscn` *(main scene)* | Full 11v11 4-4-2 match sandbox with positional AI, switching, spectator mode, smart cameras, and tactical overlay. |
| `tests/test_1v1_gk.tscn` | 1+GK vs 1+GK match sandbox testing diving, catches, punches, distribution, and outfield coordination. |
| `tests/test_1v1.tscn` | Two-goal 1v1 duel testing tackles, dribbling, shooting, and match resets. |
| `tests/test_ball_launcher.tscn` | Ball launcher sandbox for passes, volleys, curl shots, chest traps, headers, and backheels. |
| `tests/test_pitch_camera.tscn` | Compact pitch and broadcast camera playground for locomotion, pivots, and skill moves. |

## Controls

### Player & Ball
| Input | Action |
| :--- | :--- |
| `WASD` | Move |
| `Shift` | Sprint |
| `Ctrl` | Close control / jockey |
| `Left Mouse` | Charge shot (contextual standing tackle off-ball) |
| `Right Mouse` | Charge pass (contextual standing tackle off-ball) |
| `Space` | Charge lob / chip |
| `Q` / `E` | Curl spin left / right |
| `X` | Slide tackle |
| `C` *(with modifiers)* | Skill move (`StepOver` default; lateral: `BodyFeint`; `Q`/`E`: `RouletteTurn`; reverse: `HeelChop`; `Ctrl`: `BallRoll`). In `test_11v11`, `C` also cycles camera modes. |
| `R` | Reset scenario / match |

### 11v11 Match, Ball Launcher & Debug
| Input | Action |
| :--- | :--- |
| `Tab` | Switch to nearest teammate |
| `F` | Directional player switch (11v11) / serve ball (ball launcher) |
| `V` / `F4` | Toggle spectator mode (11v11) / cycle serve mode (ball launcher) |
| `G` | Toggle auto-serve (ball launcher) |
| `1` – `5` | Select camera mode (11v11) |
| `P` | Pause / resume |
| `F3` | Cycle tactical debug overlay |
| `F8` | Toggle slow motion |
| `[` / `]` | Decrease / increase time scale |
| `F10` / `F12` | Capture debug frame / sequence |

## Project Structure
- `src/` — Gameplay GDScript (`player/`, `ball/`, `ai/`, `aim/`, `camera/`, `goal/`, `match/`, `test/`, `visual/`, `debug/`).
- `assets/` — Exported modular `.glb` rigs and 44 separate animation-only `.glb` clips.
- `assets_src/` — Editable Blender 5.3 `.blend` sources and Python authoring/export scripts (`.gdignore`d by Godot).
- `tests/` — 5 interactive test scenes and 12 headless validation scripts.
- `tools/` — Python 3 stdlib Inspection API client (`inspect_client.py`) and 13-scenario audit suite (`audit_scenarios.py`).
- `docs/` — Project roadmap, master plans, and phase summaries.
- `.agents/skills/` — Workflow definitions (`master-designer`, `step-planner`, `design-step-planner`, `minimal-coder`, `minimal-designer`, `playtest-inspector`).

## Running Locally

### Play
1. Install **Godot 4.x** (tested on **Godot 4.8**).
2. Open this repository folder in the Godot Project Manager.
3. Run the main scene (`tests/test_11v11.tscn`) or any scene under `tests/`.

### Headless Validation Suites (12 suites, 1,780 checks)
```powershell
$godot = "path\to\Godot_v4.8-stable_win64_console.exe"
$tests = @(
  "tests/validate_inspection_api.gd",
  "tests/validate_position_brains.gd",
  "tests/validate_11v11_scene.gd",
  "tests/validate_11v11_scale.gd",
  "tests/validate_team_ai.gd",
  "tests/validate_ball_control.gd",
  "tests/validate_gk.gd",
  "tests/validate_gk_visual.gd",
  "tests/validate_1v1.gd",
  "tests/validate_ball_launcher.gd",
  "tests/validate_visual_v5.gd",
  "tests/validate_anim_expansion.gd"
)
foreach ($t in $tests) { & $godot --headless --script $t }
```

### Live GPU Visual & Biomechanical Audits (Python 3 stdlib, no extra packages)
```powershell
python tools/audit_scenarios.py --all --session my_audit
python tools/audit_scenarios.py --only duel_1v1_live --session quick_check
```
Generated filmstrips and JSON reports are written to the gitignored `debug_screenshots/audits/<session>/` folder.

### Rebuilding Animations (Optional)
Requires **Blender 5.3** CLI:
```powershell
& "path\to\blender.exe" --background --python assets_src/blender/animations/build_anim_skills.py
& $godot --headless --editor --quit
```

## Clean-Room & Licensing
All code, comments, identifiers, scene names, and documentation are written originally in English using generic football terminology. This repository is licensed under the [MIT License](LICENSE).
