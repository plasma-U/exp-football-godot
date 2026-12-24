# Project Constitution: exp-football-godot

These rules apply at all times to this Godot 4.x + GDScript project.

## 1. Language Rules
- **User communication:** Always respond in the exact language used in the user's prompt.
- **Code & project artifacts:** All code, code comments, identifiers, node/scene names, commit messages, and internal design/step documents MUST be written in **English only**.

## 2. Core Gameplay Focus & Dual-Track Visuals
- **Gameplay Track (primitive-first):** Focus strictly on core gameplay mechanics using simple Godot primitives (`CapsuleMesh`, `BoxMesh`, `SphereMesh`, `PlaneMesh`, and flat-colored `StandardMaterial3D` materials). Do not mix menus, audio, VFX, or polish into gameplay steps.
- **Visual/3D Design Track:** Author Blender-built **modular** 3D characters (separable, swappable mesh parts on one shared canonical skeleton), texture-ready UV/material slots, **separate animation-only files** (loaded as independent `AnimationLibrary` resources in Godot, never baked into the character rig `.glb`), and procedural Foot IK exclusively under the separate `docs/VISUAL_DESIGN_PLAN.md` roadmap via `design-step-planner` and `minimal-designer`.
- Keep unrequested polish (menus, audio, VFX, crowds, stadium scenery, cloth simulation) out of scope on both tracks.
- Build features in very small, isolated, testable increments (micro-steps).

## 3. Tech Stack Constraints
- **Engine:** Godot 4.x
- **Language:** GDScript (prefer static typing where concise).
- **3D Authoring:** Blender 5.3 (headless Python CLI + human-editable `.blend` sources stored under `assets_src/` with `.gdignore`, exported as `.glb` under `assets/`).
- Avoid unnecessary abstractions, premature architectures, or extra plugins.

## 4. Strict Mode Separation
This workspace uses two strictly separated modes across two parallel tracks (**Gameplay Track** and **Visual Design Track**):

### A. Planning Side (No Code or Asset Reading)
- **`master-designer`**: Creates and maintains `docs/MASTER_PLAN.md` (and high-level alignment with `docs/VISUAL_DESIGN_PLAN.md`).
- **`step-planner`**: Reads `docs/MASTER_PLAN.md` and the latest `docs/steps/NNN_*.md` file to create gameplay micro-steps at `docs/steps/NNN_<slug>.md`.
- **`design-step-planner`**: Reads `docs/VISUAL_DESIGN_PLAN.md` and the latest `docs/design_steps/NNN_*.md` file to create visual/3D character and animation micro-steps at `docs/design_steps/NNN_<slug>.md`.
- **Hard Rule:** Planning skills MUST NOT read, search, or inspect `.gd`, `.tscn`, `.tres`, `.py`, `.blend`, `.glb`, `project.godot`, or any source/asset/test directory. They operate exclusively on `docs/`.

### B. Implementation Side (Minimal Context, Minimal Edits, Test Cleanup)
- **`minimal-coder`** *(Gameplay Track)*: Implements `docs/steps/NNN_<slug>.md`. Preserves existing `PlayerVisual` / `BallVisual` mounts and read-only visual signals; does not modify `assets_src/`, `assets/`, or `src/visual/` unless explicitly requested.
- **`minimal-designer`** *(Visual Design Track)*: Implements `docs/design_steps/NNN_<slug>.md` across `assets_src/`, `assets/`, and `src/visual/` using Blender 5.3 CLI and Godot 4.x. Keeps player meshes modular (never fused into one monolithic mesh) and exports animations in **separate animation-only files** under `assets/characters/player/animations/` (`player_rig.glb` exported with zero animations). Under the **Controlled Bridge** rule, may add read-only signals/getters to core scripts (`src/player/`, `src/ball/`) and attach visual sub-scenes, but MUST NEVER alter gameplay physics or controls.
- **Hard Rule (Mandatory Subagent Execution):** Visual/3D design planning (`design-step-planner`) and visual/3D implementation (`minimal-designer`) — as well as gameplay implementation (`minimal-coder`) — MUST ALWAYS be executed through dedicated subagents. NEVER perform design planning or visual/3D implementation directly in the main coordinator context without spawning a dedicated subagent.
- **Hard Rules (both implementation skills):**
  1. Read the fewest files possible (the target step file + only the 1–3 files directly needed). Never scan the whole repository or read unrelated docs/history.
  2. Make the smallest possible change to satisfy the step's acceptance criteria.
  3. Keep gameplay prototyping on simple primitives; keep 3D visual changes strictly scoped to the active design step.
  4. Delete old temporary prototype/visual test scenes/scripts and obsolete/superseded automated test files (GUT/GdUnit) so the repository stays clean.

## 5. Copyright & Public Repository Cleanliness
- **This project will be uploaded to GitHub.** NEVER include copyrighted material, trademarked names, logos, proprietary assets, copied source code, or references to commercial games, leagues, clubs, federations, or real athletes anywhere in the repository (including code, code comments, identifiers, scene/node names, commit messages, and documentation).
- Always describe gameplay feel and mechanics using original, generic football terminology (e.g., "weighty simulation", "responsive arcade-sim hybrid", "side broadcast camera", "standard pitch proportions").

## 6. Verified Step Progression
- Every added feature or micro-step MUST be tested and verified before planning or implementing the next step.

## 7. Phase Wrap-Up & Context Hygiene
When a milestone phase is fully implemented and verified on either track:
- **Gameplay phases (e.g., Phase A, Phase B, Phase C):** Write a concise English baseline summary at `docs/PHASE_<X>_SUMMARY.md` covering active files, verified geometry/tuning, and public APIs, then delete that phase's individual `docs/steps/NNN_*.md` files. Terminate the current phase's `minimal-coder` subagent and spawn a fresh one for the next phase.
- **Visual design phases (e.g., Phase V1, Phase V2):** Write a concise English baseline summary at `docs/VISUAL_PHASE_<X>_SUMMARY.md` covering `.blend`/`.glb` outputs, UV/material slots, rig/animation clips, and read-only bridge signals, then delete that phase's individual `docs/design_steps/NNN_*.md` files. Terminate the current phase's `minimal-designer` subagent and spawn a fresh one for the next visual phase.

## 8. Git Workflow
- Whenever committing changes, always push directly to `origin main` right after committing (`git push origin main`). Do not leave commits sitting only in the local repository.
