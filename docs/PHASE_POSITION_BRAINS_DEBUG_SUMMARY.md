# Phase Summary: Positional AI Brains (DEF/MID/FWD), Full Player Switching, Spectator Mode, Smart Cameras, Debug Overlay & Capture Suite

## Backup Reference
- Pre-phase baseline commit: `ac2dd47` (playable 11v11 `4-4-2` scene)
- Pre-phase backup branch: `backup/pre-brains-debug-v9`
- Pre-phase backup tag: `backup-pre-brains-debug-v9`

## Active Files & Public APIs

### 1. Specialized Positional AI Brains (`src/ai/team/brains/`)
- **`position_brain.gd` (`PositionBrain`):** Factory `for_line(line: StringName)` using runtime `load()` (zero cyclic references). Base `evaluate_with_ball(...)` and `evaluate_off_ball(...)` plus shared pitch/lane/line geometry helpers.
- **`defender_brain.gd` (`DefenderBrain`, `&"DEF"`):** Safety-first build-up passing (`+0.24`, `+0.10` to `MID`/`LB`/`RB`), own-third dribble penalty (`-0.30`), heavy-pressure `CLEAR` boost (`+0.35`), long-range shot suppression (`> 16 m`); off-ball flat back-4 CB line (`+/-2.0 m`), strict goal-side marking (`2.2 m`), own-third sprint recovery, `LB`/`RB` wide overlaps (`DEF_FB_OVERLAP`), CB rest defense (`DEF_LINE_HOLD`).
- **`midfielder_brain.gd` (`MidfielderBrain`, `&"MID"`):** Playmaker passing (`+0.20`, `+0.16` progressive to `FWD` or wide switch), open-pocket driving (`> 4.5 m`), edge-of-box shooting (`<= 22 m`); off-ball 5-point open passing-triangle sampling (`MID_OPEN_TRIANGLE`), wide `LM`/`RM` stretch (`MID_WIDTH_STRETCH`), defensive lane shadowing (`MID_SHADOW_LANE`).
- **`forward_brain.gd` (`ForwardBrain`, `&"FWD"`):** Clinical finishing inside attacking third (`+0.22`, capped cleanly for smaller pitches), 1v1 `DRIBBLE` (`+0.12`), striker layoff (`+0.18` under pressure); off-ball runs in behind (`FWD_RUN_BEHIND`), `LST`/`RST` stagger (`FWD_LINK_DROP` vs `FWD_STRETCH_LINE`), high press trap (`press_aggression = 1.25`, `FWD_HIGH_PRESS`), counter outlet near midfield.
- **`utility_brain.gd`:** Backward-compatible `evaluate(actor, ctx, previous_action := &"", line_hint := &"")` delegating to `PositionBrain.for_line(line_hint)` when provided; exposes `eval_shoot`, `eval_pass`, `eval_dribble`, `eval_clear`, and `score_pass_to_mate`.
- **`team_coordinator.gd`:** Added `get_slot_info(actor)` and `get_brain_line(actor)`.
- **`opponent_controller.gd`:** Routes `BALL_CARRIER` through `evaluate_with_ball` and off-ball roles through `evaluate_off_ball` (`desired_band`, `face_target`, `press_aggression`); exposes `get_brain_name()`, `get_intent_label()`, `get_last_decision()`.

### 2. Full Player Switching & AI-vs-AI Spectator Mode
- **`src/ai/team/match_context.gd`:** Added `set_slot_actor(side, slot_index, actor)` keeping exact `0..9` slot ordering invariant.
- **`src/match/match_11v11_controller.gd`:**
  - Full 10-slot Home AI pool (`HomeAI_0..9`) + 10 Away AI (`AwayAI_0..9`) with clean park/unpark helpers (`visible = false`, `PROCESS_MODE_DISABLED`, `Ball.unregister_actor`).
  - `Tab` (`switch_to_nearest_teammate()`), `F` (`switch_directional()` via `AimReticle` or slot cycle), `switch_to_slot(slot_idx)`, `V` / `F4` (`toggle_spectator_mode()` for autonomous 22-AI matches), auto-switch on Home pass reception (`2.2 s` window).
  - Public getters: `get_home_ai_pool()`, `get_human_player()`, `get_human_slot_index()`, `is_spectator_mode()`.

### 3. Smart Observation Cameras & Simulation Controls (`src/camera/broadcast_camera.gd`)
- Added `enum CameraMode { PLAYER_BALL, BALL_TV, TACTICAL_TOPDOWN, FOLLOW_CARRIER, FREE_ROAM }` and `allow_pause_movement = false` (default `false` preserves legacy `1v1` / `1+GK` scenes; enabled on `test_11v11.tscn`).
- Smooth unscaled-delta updates in `_process` when `allow_pause_movement = true` (`PROCESS_MODE_ALWAYS`).
- `C` cycles modes, `1..5` jump directly to each mode; `FREE_ROAM` uses Arrow keys + `PageUp`/`PageDown` (`5..75 m` height).
- `P` toggles Match Pause; `F8` cycles `Engine.time_scale` (`1.0x -> 0.5x -> 0.25x -> 2.0x -> 1.0x`); `[` / `]` step slower/faster. Guaranteed cleanup to `time_scale = 1.0` and `paused = false` in `_exit_tree()`.

### 4. Tactical Debug Overlay & Screenshot/JSON Telemetry Capture (`src/debug/`)
- **`tactical_debug_drawer.gd` (`TacticalDebugDrawer`, `F3`):** `OFF -> TACTICAL -> FULL_VECTORS`, `PROCESS_MODE_ALWAYS`, single `ImmediateMesh` (`Y = 0.10..0.18 m`) + pool of 22 `Label3D` billboards. Draws formation anchors & tethers, back-4 defensive line bars, friction-predicted ball path, carrier intent arrow, actor velocity vectors, GK crossing target markers, and `[DEF/MID/FWD] ROLE / INTENT` or `[GK] STATE` labels.
- **`debug_capture_manager.gd` (`DebugCaptureManager`, `F12` manual / `F10` auto-event):** Writes timestamped PNG (safely skipped in `--headless`) + full JSON telemetry (`score`, `time_scale`, `paused`, `camera_mode`, `debug_level`, `spectator_mode`, `human_slot`, `possession`, `carrier_name`, `ball`, all 22 `players`, `recent_events` ring buffer) to `res://debug_screenshots/` (gitignored).
- **`tests/test_11v11.tscn`:** Added semi-transparent `HUD/TelemetryPanel` / `TelemetryLabel` (visible when `debug_level != OFF`) and updated `ControlsHintLabel`.

## Verification Results (852 / 852 Checks Passed, 0 Failures)
1. `tests/validate_position_brains.gd` — **27/27 PASS**
2. `tests/validate_11v11_scene.gd` — **53/53 PASS**
3. `tests/validate_11v11_scale.gd` — **8/8 PASS**
4. `tests/validate_team_ai.gd` — **30/30 PASS**
5. `tests/validate_ball_control.gd` — **19/19 PASS**
6. `tests/validate_gk.gd` — **64/64 PASS**
7. `tests/validate_gk_visual.gd` — **165/165 PASS**
8. `tests/validate_1v1.gd` — **70/70 PASS**
9. `tests/validate_ball_launcher.gd` — **29/29 PASS**
10. `tests/validate_visual_v5.gd` — **387/387 PASS**
- Main scene boot (`--headless --quit-after 5`): **EXIT 0**

## Scope Notes
- Zero changes to `assets_src/`, `assets/`, `src/visual/`, or `src/player/`.
- `debug_screenshots/` is empty and gitignored.
- Individual `docs/steps/001..005_*.md` plan files deleted at phase wrap-up.
