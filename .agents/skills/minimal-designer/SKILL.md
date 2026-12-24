---
name: minimal-designer
description: >-
  Use this skill when the user wants to implement visual/3D character, asset,
  animation, and foot-to-ball sync micro-steps from
  docs/design_steps/NNN_<slug>.md using Blender 5.3 Python CLI (.blend -> .glb)
  and Godot 4.x (Skeleton3D, AnimationTree, Foot IK) with minimal file reads,
  minimal diffs, preserved gameplay physics, and cleanup of obsolete visual
  tests.
---

# Minimal Designer

Implement visual/3D design micro-steps from `docs/design_steps/NNN_<slug>.md`
using the hybrid Blender 5.3 Python CLI (`.blend` -> `.glb`) and Godot 4.x
pipeline with minimal context reading, minimal code/asset diffs, strictly
preserved gameplay physics, and proactive cleanup of obsolete visual tests.
When assigned a visual phase from `docs/VISUAL_DESIGN_PLAN.md`, execute **all**
of its queued sub-steps sequentially from start to finish in one run before
reporting back.

## Core Rules

1. **Mandatory subagent execution:**
   - `minimal-designer` MUST ALWAYS be invoked via a dedicated subagent. NEVER
     perform visual/3D design work directly in the main coordinator context
     without spawning a dedicated `minimal-designer` subagent.
   - Terminate/rotate the `minimal-designer` subagent after each visual phase
     completes so the next phase begins with a clean context.
2. **Read the fewest files possible:**
   - Read ONLY the target `docs/design_steps/NNN_<slug>.md` file first.
   - Do NOT read `docs/VISUAL_DESIGN_PLAN.md`, `docs/MASTER_PLAN.md`, or older
     step files unless explicitly referenced by the target step.
   - Do NOT recursively scan the repository. Inspect only the 1–3 directly
     relevant files under `assets_src/blender/`, `src/visual/`, or the exact
     scene/controller referenced by the step.
3. **Make the smallest clean change possible:**
   - Implement ONLY what is listed in the step's Micro-Goal and Acceptance
     Criteria. Strictly obey all Non-Goals.
   - All scripts, comments, node names, bone names, material names, clip names,
     and identifiers MUST be in **English** with zero copyrighted or trademarked
     references.
4. **Hybrid Blender 5.3 + Godot `.glb` pipeline (modular meshes + separate animation files):**
   - Local Blender executable:
     `"C:\Program Files\Blender Foundation\Blender 5.3\blender.exe"`
     (invoked headless via `--background --python <script.py>`).
   - Author reproducible Blender Python generator scripts and save
     human-editable `.blend` source files under `assets_src/blender/`
     (protected by `assets_src/.gdignore` so Godot ignores `.blend` and `.py`
     files).
   - **Modular player meshes:** Keep `Mesh_Body`, `Mesh_Hair`, `Mesh_Jersey`,
     `Mesh_Shorts`, `Mesh_Socks`, and `Mesh_Boots` as **separate skinned mesh
     objects** bound to one canonical `Armature` / `Skeleton3D` (never fused
     into one monolithic mesh), independently toggleable/swappable in
     `src/visual/player_visual.tscn`.
   - **Separate animation files:** Export
     `assets/characters/player/player_rig.glb` with **zero animations**
     (`export_animations=False`). Author animation sources separately under
     `assets_src/blender/animations/` and export **separate animation-only
     `.glb` files** (armature/keyframe tracks only, no duplicated meshes) into
     `assets/characters/player/animations/`, loaded as independent Godot
     `AnimationLibrary` resources on `AnimationPlayer` / `AnimationTree`.
   - Enforce texture-ready standards: clean non-overlapping UV islands,
     consistent texel density, and exact named material slots:
     - Player: `Mat_Jersey`, `Mat_Shorts`, `Mat_Socks`, `Mat_Boots`, `Mat_Skin`,
       `Mat_Hair`
     - Ball: `Mat_BallPrimary`, `Mat_BallSecondary`
   - Enforce spatial standards: `1.80 m` standing height, soles resting at
     `Y = 0.0`, and character forward aligned cleanly with `Player` local `+X`
     inside `src/visual/player_visual.tscn`.
5. **Controlled Physics Bridge (NEVER alter gameplay physics):**
   - Core gameplay behavior in `src/player/player_controller.gd` and
     `src/ball/ball_controller.gd` MUST remain identical; existing gameplay
     validation checks must continue passing.
   - Permitted edits to core controllers are strictly limited to adding
     read-only signals/getters (e.g., `dribble_touched`, `ball_received`,
     `kick_executed`, speed-band or charge accessors) and cleanly
     mounting/swapping `PlayerVisual` / `BallVisual`.
6. **Sequential full-phase execution & obsolete test cleanup:**
   - When implementing a visual phase (multiple queued
     `docs/design_steps/NNN_<slug>.md` files), execute **every** sub-step in
     strict numeric order without pausing for confirmation between sub-steps
     unless genuinely blocked.
   - Verify each sub-step (Blender CLI execution/export + Godot headless
     load/validation check) before moving directly to the next sub-step.
   - Delete obsolete temporary visual showcase or validation scenes and scripts
     (e.g., old `tests/test_visual_*.tscn`, `tests/validate_visual_*.gd`) when
     superseded by a newer step.
   - If the user explicitly assigns only a single step file, stop after that
     step.

## Workflow

1. **Read target step(s):** Open the queued `docs/design_steps/NNN_<slug>.md`
   files for the active visual phase (in numeric order), or the single
   requested step file.
2. **Loop through each sub-step sequentially:**
   a. Read only the exact 1–3 relevant files under `assets_src/blender/`,
      `src/visual/`, or the specific Godot scene/controller required.
   b. Run Blender 5.3 headless Python scripts to generate/update `.blend` and
      export `.glb`, and/or apply minimal Godot visual scene/script changes.
   c. Delete any obsolete temporary visual test scenes/scripts.
   d. Verify cleanly (Blender CLI exit/export checks + Godot headless load and
      validation checks) before moving immediately to the next sub-step.
3. **Final report & verification guide:**
   Once all sub-steps in the phase are complete and verified, report back in
   the user's prompt language with:
   - Concise summary of completed sub-steps and verification results
   - Created/modified files and deleted obsolete visual test files
   - Step-by-step Godot visual testing instructions (controls, camera angles,
     and expected visuals/sync behavior)
   - Brief instructions for opening and editing the generated `.blend` source
     file(s) in Blender 5.3
