# Visual Design Plan (3D Character, Ball & Foot-to-Ball Sync)

This document governs the **Visual/3D Design Track** for `exp-football-godot`
and is consumed by `design-step-planner` (to produce
`docs/design_steps/NNN_<slug>.md`) and `minimal-designer` (to build assets in
Blender 5.3 and integrate them in Godot 4.x). It runs in parallel with the
primitive-first Gameplay Track without altering verified core physics.

> **Mandatory Subagent Rule:** ALL visual/3D design planning
> (`design-step-planner`) and visual/3D implementation (`minimal-designer`)
> MUST ALWAYS run inside dedicated subagents. NEVER perform design planning or
> visual/3D asset creation directly in the main coordinator context without
> spawning a dedicated subagent.

## 1. Core Visual Vision
Deliver a **modular** stylized athletic low-to-mid poly 3D footballer (`1.80 m`
tall) and a matching UV-ready 3D football (`0.20 m` radius) that read cleanly
from the side broadcast camera (`fov = 42.0`, offset `(0, 26, 38)`). Player
parts (`Mesh_Body`, `Mesh_Hair`, `Mesh_Jersey`, `Mesh_Shorts`, `Mesh_Socks`,
`Mesh_Boots`) stay separable and swappable on a single shared canonical
skeleton (`Skeleton3D`). **All animations live in separate animation-only
files** (loaded in Godot as independent `AnimationLibrary` resources, never
baked into the character rig `.glb`). Every mesh uses clean, non-overlapping
UVs and named material slots so custom textures can be painted in Blender or
plugged into Godot `StandardMaterial3D` slots at any time. A focused core
animation set pairs with a **physics-led foot-to-ball sync** layer (read-only
gameplay signals + procedural Foot IK) so the ball visually fits the player's
foot during dribbling, first touches, and kicks.

## 2. Baseline Gameplay Anchor
All visual assets and animations MUST match the verified Solo Controls baseline
(`docs/SOLO_CONTROLS_SUMMARY.md`):
- **Player collision capsule:** `height = 1.80 m`, `radius = 0.35 m`, forward
  facing axis = local `+X`.
- **Ball:** `RigidBody3D`, `radius = 0.20 m`, loose-ball simulation with roll
  and Magnus spin.
- **Speed bands:**
  - Close Control (`Ctrl`): `3.3 m/s` (decoupled reticle-facing strafe)
  - Jog (default): `5.2 m/s`
  - Sprint (`Shift`): `8.0 m/s`
- **Rhythmic dribble cadence & reach windows:**
  - Close Control interval: `0.21 s`
  - Jog interval: `0.34 s`
  - Sprint interval: `0.46 s`
  - Dribble touch reach: `0.72 m` (`rel_y <= 0.85 m`)
  - First-touch receive reach: `0.85 m`
  - Kick reach: `1.15 m` (`rel_y <= 0.95 m`)
- **Kick & spin actions:**
  - Pass (`RMB`), Shot (`LMB`), Lob (`Space`)
  - Charge ramp: `0.0 -> 1.0` over `0.85 s`
  - Side-spin curl modifier: `spin_left` (`Q`) / `spin_right` (`E`)
- **Reset (`R`):** Restores visual state, animation state machine, and IK
  blends cleanly alongside gameplay reset.

## 3. Hybrid Asset Pipeline & Directory Contract
- **Blender executable:**
  `"C:\Program Files\Blender Foundation\Blender 5.3\blender.exe"`
- **Authoring workflow (Hybrid):** Headless Blender 5.3 Python scripts generate
  and update human-editable `.blend` source files under `assets_src/blender/`.
  Any manual tweak in Blender can be re-exported cleanly to `.glb`.
- **Directory layout:**
  - `assets_src/.gdignore` — prevents Godot from importing `.blend` or `.py`
    source files.
  - `assets_src/blender/player_modular.blend` — canonical humanoid `Armature` +
    separate modular mesh objects (`Mesh_Body`, `Mesh_Hair`, `Mesh_Jersey`,
    `Mesh_Shorts`, `Mesh_Socks`, `Mesh_Boots`).
  - `assets_src/blender/animations/` — separate animation source `.blend`
    files and Python scripts targeting the canonical `Armature` (locomotion,
    dribble, receive, and kick sources kept separate from the character mesh).
  - `assets_src/blender/football.blend` — 3D football source.
  - `assets/characters/player/player_rig.glb` — canonical rigged skeleton +
    modular mesh parts exported with **zero animations**
    (`export_animations=False`).
  - `assets/characters/player/modules/` — optional swappable modular mesh
    `.glb` parts sharing the exact same skeleton bone names.
  - `assets/characters/player/animations/` — **separate animation-only `.glb`
    files** (armature/keyframe tracks only, no duplicated mesh geometry),
    imported into Godot as independent `AnimationLibrary` resources.
  - `assets/characters/player/textures/` — future PBR textures.
  - `assets/props/ball/` — exported ball `.glb` and future `textures/`.
  - `src/visual/` — modular Godot visual layer (`player_visual.tscn`,
    `player_visual.gd`, procedural Foot IK helper, and optional ball visual
    wrapper). Mounts modular mesh parts onto the single `Skeleton3D` and
    attaches external `AnimationLibrary` files from
    `assets/characters/player/animations/` to `AnimationPlayer` /
    `AnimationTree`.
- **Scene integration:** Mount `src/visual/player_visual.tscn` as a child of
  `Player` inside `tests/test_pitch_camera.tscn`, cleanly replacing primitive
  `BodyMesh` and `FacingMarker` while preserving `CollisionShape3D` and
  `ChargeBar`.

## 4. Modular Parts & Texture-Ready UV / Material Slot Contract
NEVER merge modular body, hair, kit, or boot parts into a single monolithic
mesh. Each modular player mesh object MUST remain an independent skinned mesh
bound to the canonical `Skeleton3D` so kits, hair, boots, or textures can be
toggled or swapped independently.

Every exported mesh must have clean, non-overlapping UV islands, consistent
texel density, and flat starter PBR colors assigned to these exact names:

| Entity | Modular Mesh Object | Material Slot | Purpose |
| --- | --- | --- | --- |
| Player | `Mesh_Jersey` | `Mat_Jersey` | Shirt / torso kit (primary color, future kit texture) |
| Player | `Mesh_Shorts` | `Mat_Shorts` | Shorts (secondary color, future texture) |
| Player | `Mesh_Socks` | `Mat_Socks` | Socks / calf sleeves |
| Player | `Mesh_Boots` | `Mat_Boots` | Football boots (high-contrast silhouette for foot-ball reads) |
| Player | `Mesh_Body` | `Mat_Skin` | Head, neck, forearms, hands, visible knees |
| Player | `Mesh_Hair` | `Mat_Hair` | Stylized hair cap |
| Ball | `Mesh_Ball` | `Mat_BallPrimary` | Main bright shell panels |
| Ball | `Mesh_Ball` | `Mat_BallSecondary` | High-contrast dark pattern panels (preserves spin/curl readability) |

All slots map to standard PBR `StandardMaterial3D` materials ready for drop-in
albedo, roughness, and normal texture maps in Godot or direct painting in
Blender.

## 5. Skeleton, Modularity & Separate Animation Contract
- **Dimensions:** Total standing height `1.80 m`; boot soles resting cleanly at
  `Y = 0.0` in rest pose.
- **Orientation:** Character forward faces `Player` local `+X` when mounted in
  `src/visual/player_visual.tscn` (visual root rotation compensates for Blender
  export forward axis cleanly once inside `player_visual.tscn`).
- **Humanoid bone hierarchy:**
  - Core chain: `Root -> Hips -> Spine -> Chest -> Neck -> Head`
  - Arms (L/R): `Shoulder.L/R -> UpperArm.L/R -> LowerArm.L/R -> Hand.L/R`
  - Legs (L/R): `UpperLeg.L/R -> LowerLeg.L/R -> Foot.L/R -> Toe.L/R`
- **Separate animation files contract:**
  - `assets/characters/player/player_rig.glb` MUST contain **no animations**
    (`export_animations=False`).
  - All animations MUST live in **separate animation-only files** under
    `assets_src/blender/animations/` (sources) and
    `assets/characters/player/animations/` (exported `.glb` / Godot
    `AnimationLibrary` resources) with **no duplicated character meshes**.
  - Every animation file MUST target the exact canonical bone hierarchy
    (`Root` through `Toe.L/R`) so every clip plays cleanly across all modular
    mesh variants.

## 6. Physics-Led Foot-to-Ball Sync & Controlled Bridge Contract
Core gameplay physics in `src/player/player_controller.gd` and
`src/ball/ball_controller.gd` remain authoritative and behaviorally unchanged.
Existing solo validation checks must stay green across all visual phases.

- **Permitted read-only bridge hooks (Controlled Bridge):**
  - `ball_controller.gd`: read-only event signals (`dribble_touched`,
    `ball_received`, `kick_executed` with contact world position/direction/type)
    without changing physics math or timing.
  - `player_controller.gd`: read-only state accessors or signals (speed band,
    locomotion velocity, facing direction, `is_charging_kick()`,
    `get_kick_charge()`, `get_active_kick_type()`).
- **Two-layer foot-to-ball sync:**
  1. **Cadence & clip sync:** Locomotion stride rate and `DribbleTouch` timing
     align with the active speed band's dribble interval (`0.21 s` / `0.34 s` /
     `0.46 s`).
  2. **Procedural Foot IK:** Lightweight analytical two-bone IK
     (`UpperLeg -> LowerLeg -> Foot`) on `Skeleton3D` smoothly blends the
     chosen active foot (left/right by ball side relative to facing) toward the
     ball surface contact point inside anatomical reach limits during dribble,
     receive, and kick windows without clipping through the pitch or ball.

## 7. Phased Milestone Roadmap (Phases V1–V5)

### Phase V1 — Blender Pipeline, Modular 1.80 m Footballer Meshes, UVs/Materials & 3D Football
- [x] Verify headless Blender 5.3 CLI generation and `.blend` -> `.glb` export
      harness under `assets_src/blender/`.
- [x] Build stylized athletic low-to-mid poly footballer as **separate modular
      mesh objects** (`Mesh_Body`, `Mesh_Hair`, `Mesh_Jersey`, `Mesh_Shorts`,
      `Mesh_Socks`, `Mesh_Boots`; `1.80 m`, soles at `Y = 0.0`, clean broadcast
      silhouette — never fused into a single mesh).
- [x] Unwrap clean non-overlapping UVs and assign the 6 named player material
      slots (`Mat_Jersey`, `Mat_Shorts`, `Mat_Socks`, `Mat_Boots`, `Mat_Skin`,
      `Mat_Hair`).
- [x] Build UV-ready 3D football mesh (`0.20 m` radius) with `Mat_BallPrimary`
      and `Mat_BallSecondary` high-contrast spin pattern.
- [x] Verify clean Godot 4.x `.glb` import and broadcast-camera silhouette
      readability for both assets.

### Phase V2 — Humanoid Armature, Clean Skinning & Modular `PlayerVisual` Mount
- [x] Author standard humanoid bone hierarchy (`Root` through `Toe.L/R`) inside
      `assets_src/blender/player_modular.blend`.
- [x] Skin every modular mesh object independently to the shared `Armature`
      with clean vertex weights and verify joint deformation on knee, hip,
      ankle, shoulder, and elbow test poses.
- [x] Export `assets/characters/player/player_rig.glb` with **zero animations**
      (`export_animations=False`) and build modular
      `src/visual/player_visual.tscn` + `src/visual/player_visual.gd` aligned
      to local `+X` with independent part visibility/swapping verified.
- [x] Mount `PlayerVisual` on `Player` (replacing primitive `BodyMesh` and
      `FacingMarker`) and swap `BallMesh`/spin stripes cleanly while preserving
      `CollisionShape3D`, `ChargeBar`, and all physics behavior.

### Phase V3 — Core Locomotion Animations (Separate Files) & `AnimationTree` State Machine
- [ ] Author looping Blender clips in **separate animation source files** under
      `assets_src/blender/animations/`: `Idle`, `CloseControl` (directional
      strafe / short-step ready stance), `Jog`, and `Sprint`.
- [ ] Export **separate animation-only `.glb` files** (armature/tracks only, no
      duplicated mesh geometry) into `assets/characters/player/animations/` and
      load them as independent Godot `AnimationLibrary` resources (never baked
      into `player_rig.glb`).
- [ ] Configure Godot `AnimationTree` state machine / blend spaces driven by
      player horizontal velocity, speed band, and facing-vs-travel angle.
- [ ] Add subtle procedural upper-body lean on acceleration and sharp cuts;
      verify smooth transitions and clean `R` reset.

### Phase V4 — Controlled Physics Bridge, Rhythmic Dribble Sync & Foot-to-Ball IK
- [ ] Add minimal read-only signals/getters to `player_controller.gd` and
      `ball_controller.gd` with zero physics behavior changes (verify existing
      solo tests remain green).
- [ ] Author `DribbleTouch` as a **separate animation file** under
      `assets_src/blender/animations/` -> `assets/characters/player/animations/`
      and sync stride/touch cadence with Close Control (`0.21 s`), Jog
      (`0.34 s`), and Sprint (`0.46 s`) intervals.
- [ ] Implement analytical two-bone procedural Foot IK (`UpperLeg -> LowerLeg ->
      Foot`) with left/right foot selection based on ball side.
- [ ] Blend Foot IK smoothly toward ball surface contact during dribble touches
      and clamp against ground/knee overextension.

### Phase V5 — Ball Contact & Kick Action Animations (Separate Files)
- [ ] Author remaining core clips as **separate animation files** under
      `assets_src/blender/animations/` -> `assets/characters/player/animations/`:
      `ReceiveCushion`, `KickCharge` (wind-up pose), `KickPass` (side-foot),
      `KickShot` (instep drive), and `KickLob` (leaning lofted chip).
- [ ] Wire `AnimationTree` one-shot/upper-lower body blending from the external
      `AnimationLibrary` for receive cushion, charge-scaled `KickCharge` hold,
      and kick follow-throughs.
- [ ] Lock active foot IK target onto the ball surface contact point during
      receive and kick strike windows, respecting spin-side foot bias when
      applicable.
- [ ] Run full gameplay regression checks + visual broadcast-camera inspection
      and confirm `.blend` source files open and re-export cleanly in Blender
      5.3.

## 8. Active Phase Pointer
- **Current Next Phase:** **Phase V3** (`docs/VISUAL_PHASE_V2_SUMMARY.md`
  completed; ready for `design-step-planner` to author Phase V3 step files
  under `docs/design_steps/`).

## 9. Strictly Out of Scope (Current Roadmap)
- Pitch, goal, rebound wall, target block, or stadium environment art overhaul.
- Facial blendshapes, fingers articulation beyond stylized mittens/hands, or
  cloth/hair physics simulation.
- Audio, VFX particles, shaders, camera cinematics, UI menus, crowds, or
  multiplayer visual networking.
