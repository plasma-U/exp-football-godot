# Project Constitution: exp-football-godot

These rules apply at all times to this Godot 4.x + GDScript project.

## 1. Language Rules
- **User communication:** Always respond in the exact language used in the user's prompt.
- **Code & project artifacts:** All code, code comments, identifiers, node/scene names, commit messages, and internal design/step documents MUST be written in **English only**.

## 2. Core Gameplay Focus & Primitive Visuals
- Focus strictly on the core gameplay mechanics. Do not build menus, audio, VFX, animations, shaders, or polish unless explicitly requested.
- Represent all gameplay entities with simple Godot primitives: `CapsuleMesh`, `BoxMesh`, `SphereMesh`, `PlaneMesh`, and flat-colored `StandardMaterial3D` materials.
- Build features in very small, isolated, testable increments (micro-steps).

## 3. Tech Stack Constraints
- **Engine:** Godot 4.x
- **Language:** GDScript (prefer static typing where concise).
- Avoid unnecessary abstractions, premature architectures, or extra plugins.

## 4. Strict Mode Separation
This workspace uses two strictly separated workflows:

### A. Design Side (No Code Reading)
- **`master-designer`**: Creates and maintains the master game design plan at `docs/MASTER_PLAN.md`.
- **`step-planner`**: Reads `docs/MASTER_PLAN.md` and the latest `docs/steps/NNN_*.md` file to create the next tiny, single-purpose step plan at `docs/steps/NNN_<slug>.md`.
- **Hard Rule:** Design skills MUST NOT read, search, or inspect source code or Godot project files (`.gd`, `.tscn`, `.tres`, `project.godot`, etc.). They operate exclusively on `docs/`.

### B. Coding Side (Minimal Context, Minimal Edits, Test Cleanup)
- **`minimal-coder`**: Implements a single `docs/steps/NNN_<slug>.md` file.
- **Hard Rules:**
  1. Read the fewest files possible (the target step file + only the 1–3 Godot files directly needed). Never scan the whole repository or read unrelated docs/history.
  2. Make the smallest possible code change to satisfy the step's acceptance criteria.
  3. Test with simple primitive shapes (capsules, colored cubes, planes).
  4. Delete old temporary prototype test scenes/scripts and obsolete/superseded automated test files (GUT/GdUnit) so the repository stays clean.

## 5. Copyright & Public Repository Cleanliness
- **This project will be uploaded to GitHub.** NEVER include copyrighted material, trademarked names, logos, proprietary assets, copied source code, or references to commercial games, leagues, clubs, federations, or real athletes anywhere in the repository (including code, code comments, identifiers, scene/node names, commit messages, and documentation).
- Always describe gameplay feel and mechanics using original, generic football terminology (e.g., "weighty simulation", "responsive arcade-sim hybrid", "side broadcast camera", "standard pitch proportions").

## 6. Verified Step Progression
- Every added feature or micro-step MUST be tested and verified before planning or implementing the next step.

## 7. Phase Wrap-Up & Context Hygiene
When a milestone phase (e.g., Phase A, Phase B, Phase C) is fully implemented and verified:
- **Summarize & prune step docs:** Write a concise English baseline summary at `docs/PHASE_<X>_SUMMARY.md` covering the active files, verified geometry/tuning, and public APIs, then delete that phase's individual `docs/steps/NNN_*.md` files so `docs/steps/` stays lightweight.
- **Rotate coding subagent:** Terminate the current phase's `minimal-coder` subagent once the phase completes, and spawn a fresh `minimal-coder` subagent when starting the next phase so it begins with a minimal, clean context window.

## 8. Git Workflow
- Whenever committing changes, always push directly to `origin main` right after committing (`git push origin main`). Do not leave commits sitting only in the local repository.
