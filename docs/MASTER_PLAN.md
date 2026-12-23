# Master Design Plan

## Core Vision
Deliver high-precision, simulation-grade solo football player and ball controls in Godot 4.x before adding teammates, opponents, or match rules. The target feel is a **hybrid** combining weighty simulation feel (authentic acceleration, momentum, turn inertia, and body angle consequences) with crisp, responsive arcade-sim input handling (short command buffering and clean recovery). Control uses a **Keyboard + Mouse hybrid** under a **Classic Side Broadcast** camera on a **compact 40m x 25m test pitch** for maximum visual clarity during primitive prototyping. The ball is a fully independent loose physics object interacted with through **contextual rhythmic touch impulses**, realistic first-touch cushioning, **semi-assisted aiming** toward static targets and the goal, and staged flight physics culminating in aerodynamic drag and **Magnus spin (curl, dip, backspin)**.

## Active Feature Focus
**Stage 015 (Phase D Start):** Holding kick inputs displays a minimal charge bar/color shift and validates player-to-ball kick distance.

> Phase A (Stages 01–06) is summarized in `docs/PHASE_A_SUMMARY.md`, Phase B (Stages 07–09) in `docs/PHASE_B_SUMMARY.md`, and Phase C (Stages 10–14) in `docs/PHASE_C_SUMMARY.md`. Individual step plans `001`–`014` were archived/removed after verification.

## Progression Gate
Every minor stage MUST be implemented, tested, and verified against its acceptance criteria before the next `docs/steps/NNN_<slug>.md` file is executed or expanded.

## Design Pillars & Control Contract
- **Movement Feel:** Hybrid inertia with distinct speed bands (jog, sprint, close-control strafe) and velocity-dependent turn radius.
- **Loose-Ball Dribbling:** Zero magnetic tethering; rhythmic foot-touch impulses scaled by movement speed, body angle, and control mode. Sharp turns and sprints naturally open separation between player and ball.
- **Staged Ball Physics:** Begin with gravity, rolling/grass friction, and bounce restitution; add aerodynamic drag and Magnus effect (side curl, topspin dip, backspin check) in later minor stages.
- **Aiming & Responsiveness:** Pitch-plane mouse cursor reticle with gentle **semi-assisted angle correction** toward the goal box (shots) and target blocks (passes), paired with short input buffering for actions pressed just before ball reach.
- **Provisional Control Mapping:**
  - `WASD`: Player locomotion
  - `Shift` (hold): Sprint / heavy knock-on dribble touches
  - `Ctrl` (hold): Close control / tight dribble & strafe facing
  - `Mouse Cursor`: Pitch-plane aim reticle
  - `Left Click` (hold / release): Power-charged Shot
  - `Right Click` (hold / release): Power-charged Ground Pass
  - `Space` (hold / release): Lofted Pass / Lob
  - `Q` / `E` (hold while kicking): Left / Right spin (curl) modifier
  - `R`: Quick reset of ball and player to start positions

## Primitive Visual Conventions
- **Pitch:** Flat green `PlaneMesh` (40m x 25m) with thin white `BoxMesh` markers for touchlines, center line, and penalty reference box.
- **Player:** Blue `CapsuleMesh` (~1.8m tall) with a small yellow `BoxMesh` visor/nose marker showing forward facing.
- **Ball:** High-contrast white `SphereMesh` with a thin dark stripe/axis `BoxMesh` marker so spin rotation is readable.
- **Aim Reticle:** Flat yellow marker on the pitch plane at the mouse projection point, plus a thin directional indicator box toward the player.
- **Goal Zone:** Red `BoxMesh` goalpost frame and flat translucent/colored red target plane/box for goal-hit detection.
- **Rebound Wall / Target Blocks:** Orange/gray `BoxMesh` wall segment and smaller target blocks for testing pass accuracy, semi-assisted aim bias, and incoming first-touch control.
- **Charge Feedback:** Simple color shift or vertical `BoxMesh` bar near the player or reticle during kick charging.

## Milestone Roadmap (Minor Verified Stages)

### Phase A: Pitch, Camera & Locomotion
- [x] **01. Compact Test Pitch & Side Broadcast Camera** — Flat 40m x 25m green pitch, white reference lines, neutral lighting, and fixed high-angle side camera framing the pitch clearly.
- [x] **02. Player Capsule & Facing Marker** — Blue capsule at pitch center with a yellow nose/visor marker so forward orientation is unmistakable.
- [x] **03. Static Goal Zone & Rebound Wall** — Red goal frame/zone on one end and an orange rebound wall plus target blocks along the opposite/side perimeter.
- [x] **04. Hybrid Inertia Jog Movement** — `WASD` ground locomotion with smooth acceleration, deceleration, and velocity-based turn radius.
- [x] **05. Sprint & Close-Control Speed Bands** — `Shift` sprint (higher top speed, wider turn radius) and `Ctrl` close-control (lower speed, tighter turns, faster deceleration).
- [x] **06. Smooth Camera Follow** — Side broadcast camera smoothly tracks the player within safe pitch bounds while preserving readable framing.

### Phase B: Mouse Aiming & Loose Ball Core
- [x] **07. Pitch-Plane Mouse Aim Reticle** — Project mouse cursor onto the pitch plane with a flat yellow marker and verify accurate tracking across the field.
- [x] **08. Independent Ball Physics (Ground & Bounce)** — Loose white sphere with gravity, grass rolling friction, bounce restitution, boundary containment, and `R` quick reset.
- [x] **09. Readable Ball Spin Stripe** — Thin dark visual band on the ball sphere so physical roll and later spin rotation are immediately observable.

### Phase C: Dribbling, Orientation & First Touch
- [x] **10. Basic Proximity Touch Impulse** — Walking/jogging into the ball triggers a controlled forward push impulse instead of dead blocking or magnetic sticking.
- [x] **11. Rhythmic Stride-Timed Dribble Touches** — Interval-based soft-touch impulses scaled by movement speed (tight close-control touches vs. jog touches).
- [x] **12. Sprint Knock-On & Turn Separation** — `Shift` sprint pushes longer knock-on touches ahead of the player; sharp cuts against ball velocity let the ball open naturally.
- [x] **13. Close-Control Facing & Body Orientation** — `Ctrl` strafe separates visual facing from travel direction and biases orientation toward the mouse reticle.
- [x] **14. First-Touch Receiving Cushion** — Incoming fast balls are dampened or redirected based on approach angle and movement state (close control cushions; sprint guides into space).

### Phase D: Passing, Shooting & Aim Assistance
- [ ] **15. Charge Indicator & Kick Reach Window** — Holding kick inputs displays a minimal charge bar/color shift and validates player-to-ball kick distance.
- [ ] **16. Ground Pass (Right Click)** — Power-charged ground pass aimed toward the mouse reticle with clean ball release velocity.
- [ ] **17. Semi-Assisted Pass Aim Bias** — Gentle angle correction toward nearby target blocks/rebound wall within a narrow assist cone.
- [ ] **18. Kick Input Buffering** — Pressing pass/shot shortly before reaching the ball buffers the command and executes cleanly on contact.
- [ ] **19. Power-Charged Shot (Left Click)** — Shot speed and initial loft scale smoothly with hold duration, aimed toward the mouse reticle.
- [ ] **20. Semi-Assisted Shot Bias & Goal Hit Feedback** — Gentle aim bias toward the red goal box plus an unmistakable color-flash indicator on goal entry.
- [ ] **21. Lofted Pass / Lob (Space)** — High-arc lofted kick trajectory with softer landing bounce across the compact pitch.

### Phase E: Flight Physics & Drill Validation
- [ ] **22. Aerodynamic Drag** — Air resistance slows lofted and high-power shots realistically during flight without hurting crisp ground passes.
- [ ] **23. Side-Spin Curl (Q / E)** — Left/right spin input adds readable lateral Magnus curve during flight.
- [ ] **24. Topspin Dip & Backspin Check** — Vertical spin axes drive realistic flight dip on driven shots and softer bounce check on lofted passes.
- [ ] **25. Rebound Drill Tuning & Sign-Off** — Tune touch intervals, assist cones, buffer windows, and rebound wall pass-receive-turn-shoot loops to verify overall control feel.

## Strictly Out of Scope
- Teammate AI, opponent AI, goalkeepers, or defensive tackling mechanics (separate future phase).
- Match rules, timers, scoreboards, throw-ins, corners, fouls, or offside.
- Full-size stadium pitch scaling (deferred until compact control feel is verified).
- 3D character meshes, skeletal rigs, animations, motion matching, or IK.
- Shaders, grass blades, particles, VFX, crowd, lighting polish, or audio/SFX.
- Menus, HUD polish, pause screens, networking/multiplayer, or third-party plugins.
