# Phase Summary: Smart AI (11v11 Ready, 4-4-2), Smart Goalkeeper, and Ball Control Overhaul

## Backup Reference
- Pre-phase backup branch: `backup/pre-smart-ai-v8`
- Pre-phase backup tag: `backup-pre-smart-ai-v8` (at `7c5a3e9`)

## Active Files & Public APIs

### 1. Ball Control Overhaul (`src/ball/ball_controller.gd`)
- **Per-actor touch cooldowns:** `_actor_touch_cooldowns: Dictionary`, `is_actor_touch_on_cooldown(actor: Node3D) -> bool`, `_set_actor_touch_cooldown(actor: Node3D, duration: float) -> void`. `_touch_cooldown_timer` is now strictly a short global post-kick/post-tackle/post-parry grace window so contesting actors never lock out each other's dribble touches.
- **360-degree turn drag-pull & front-foot pocket guiding:**
  - `touch_reach = 0.82`, `carrier_turn_reach = 1.05`
  - `carrier_pocket_close_dist = 0.58`, `carrier_pocket_jog_dist = 0.68`, `carrier_pocket_sprint_dist = 0.86`, `pocket_guide_strength = 0.52`
  - `close_touch_interval = 0.17`, `jog_touch_interval = 0.27`, `sprint_touch_interval = 0.38`
  - `close_touch_push_bonus = 0.75`, `jog_touch_push_bonus = 1.55`, `sprint_touch_push_bonus = 3.15`
  - Forward-clamped pocket guiding prevents backward flips and oscillation; own-carry chase guard prevents self-trapping during 180-degree turns.
- **Stop-trap:** `stop_trap_reach = 0.88`, `stop_trap_min_ball_speed = 0.35`, `stop_trap_max_ball_speed = 5.8`. Settles slow rolling balls into stationary feet without allowing bystanders to steal an opponent's active dribble.
- **Carrier soft-cushion depenetration:** `carrier_soft_bounce_age = 0.65`. Suppresses `body_bounce` (`0.0`) for the active carrier below `9.5 m/s` while preserving realistic `0.20` deflection for non-carriers and fast shots.
- **Active dribble query:** `is_ball_actively_dribbled(max_age: float = 0.55, max_dist: float = 1.65) -> bool`.
- All existing signals (`dribble_touched`, `ball_received`, `kick_executed`, `actor_*`, `gk_*`) and `get_possession_actor()` preserved.

### 2. Smart Goalkeeper Engine (`src/ai/goalkeeper_controller.gd`)
- **Friction-aware prediction:** Updated `BALL_RADIUS = 0.20`, `PREDICT_STEPS = 32`, `PREDICT_DT = 0.05`, matching `GROUND_ROLLING_DECEL = 2.0`, `GROUND_DRAG_COEFF = 0.22`, `REST_SPEED_THRESHOLD = 0.08`. `predict_goal_crossing()` now returns `{}` for balls that stop or slow below `0.35 m/s` toward the line and adds `"cross_speed"` and `"is_aerial"`.
- **Four-gate shot-threat filter:**
  - `shot_min_threat_speed = 5.8`, `shot_min_aerial_threat_speed = 4.2`
  - `dive_max_time_to_cross = 0.90`, `dive_shuffle_margin = 0.16`, `dive_post_margin = 0.55`
  - Blocks dives on actively dribbled balls, slow ground rolls, out-of-frame shots, distant shots outside the commit window, and balls reachable by standing shuffle (`INTERCEPT_CATCH`).
- **11v11 context hooks:** `team_side`, `set_match_context(ctx)`, `_get_most_dangerous_attacker()`, `_get_best_distribution_teammate()`.
- Preserved `glove_reach_radius = 0.88`, `GKState` enum names, and all signals.

### 3. 11v11 Team AI Core (`src/ai/team/`)
- **`match_context.gd` (`MatchContext`):** Shared per-tick perception blackboard with `TeamSide` (`HOME = -1`, `AWAY = 1`), `TeamPossession` (`LOOSE`, `HOME`, `AWAY`), roster helpers, friction-aware ball trajectory cache (`ball_pos_at`, `ball_rest_pos`), `2.35 m` / `0.70 s` sprint-dribble possession hysteresis, and nominal-sprint intercept ETA/point queries.
- **`formation_data.gd` (`FormationData`):** Normalized dynamic formations for `ONE_PLUS_GK`, `FIVE_A_SIDE`, `SEVEN_A_SIDE`, **`ELEVEN_442` (default 11v11: 4-4-2)**, and `ELEVEN_433` with Home/Away mirroring, attack/defense line shifts, lateral ball pull, and width compaction.
- **`team_coordinator.gd` (`TeamCoordinator`):** Conflict-free per-team `TacticalRole` assignment (`BALL_CARRIER`, `CONTEST_LOOSE`, `SUPPORT_SHORT`, `RUN_IN_BEHIND`, `WIDTH_HOLD`, `REST_DEFENSE`, `PRESSER`, `COVER`, `ZONE_MARK`, `SUPPORT_GK_BUILDUP`). Single outfielders in `1+GK` immediately contest loose balls instead of retreating into defense.
- **`utility_brain.gd` (`UtilityBrain`):** Deterministic Utility AI scorer (`SHOOT` with far-corner aim and rushed-GK lob detection, `PASS` with lane clearance and lead-aiming, `DRIBBLE` with 7-ray open-space fan and sprint gating, `CLEAR` under defensive-third pressure) with `+0.08` action hysteresis.

### 4. Outfield AI & Match Integration
- **`src/ai/opponent_controller.gd`:** Refactored onto role-driven coordinated AI with standalone fallback for legacy `1v1` scenes. Appended `PASS_BALL` and `OFFBALL_POSITION` to `AIState` (preserving existing enum indices). `reset_to_start()` starts in `CHASE_LOOSE`. Removed instant snap yaw in `_start_shot_charge()` so all turning stays strictly bounded (`max_frame_yaw_step <= 0.16 rad`, `0` yaw reversals). Supports arbitrary `pitch_half_extents` and both `team_side` values (`-1` / `+1`).
- **`src/match/match_1v1_controller.gd`:** Instantiates and binds `MatchContext`, `HomeCoordinator`, and `AwayCoordinator` with `has_method` guards so `test_1v1.tscn` and `test_1v1_gk.tscn` remain fully compatible.

## Verification Results (772 / 772 Checks Passed, 0 Failures)
- `tests/validate_11v11_scale.gd`: **8/8 PASS** (22 actors, `ELEVEN_442`, `105 m x 68 m` pitch, 720 ticks: `avg_near_ball(<=3m) = 1.60`, `avg_nearest_teammate = 12.94 m`, `16` dribbles, `3` passes, `0` false GK dives, `avg_tick_ms = 16.537`)
- `tests/validate_team_ai.gd`: **30/30 PASS** (unit + live `test_1v1_gk.tscn` kickoff aggression & zero premature GK dives)
- `tests/validate_ball_control.gd`: **19/19 PASS**
- `tests/validate_gk.gd`: **64/64 PASS**
- `tests/validate_gk_visual.gd`: **165/165 PASS**
- `tests/validate_1v1.gd`: **70/70 PASS** (`max_frame_yaw_step = 0.1138`, `yaw_sign_reversals = 0`)
- `tests/validate_ball_launcher.gd`: **29/29 PASS**
- `tests/validate_visual_v5.gd`: **387/387 PASS**
- Main scene boot check (`--headless --quit-after 5`): **EXIT 0**

## Scope Notes
- Zero modifications to `assets_src/`, `assets/`, `src/visual/`, or `src/player/`.
- Individual `docs/steps/001..005_*.md` plan files deleted at phase wrap-up.
