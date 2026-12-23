# exp-football-godot

An **experimental hobby project** exploring high-precision, simulation-grade football player and ball controls in **Godot 4.x** (GDScript).

> **Note:** This repository is a personal, experimental prototype built strictly for learning and gameplay experimentation. It contains no copyrighted material, trademarks, proprietary assets, or references to commercial games, leagues, clubs, federations, or real athletes.

## Goals
- Prototype core football **player movement and ball physics** in tiny, verifiable micro-steps.
- Balance weighty simulation inertia with responsive keyboard + mouse hybrid controls under a classic side broadcast camera.
- Use **only primitive 3D shapes** (`CapsuleMesh`, `BoxMesh`, `SphereMesh`, `PlaneMesh`) and flat-colored materials until core mechanics feel right.
- Keep the codebase minimal, clean, and free of premature abstractions, menus, audio, VFX, or visual polish.

## Current Status
- **Stage:** Design and initial micro-step planning complete (`docs/MASTER_PLAN.md` and `docs/steps/001_test_pitch_and_camera.md`).
- **Next Step:** Implement and verify Step `001` (compact 40m x 25m test pitch and fixed side broadcast camera).

## Project Structure
- `docs/MASTER_PLAN.md` — High-level vision, control contract, primitive visual conventions, and 25 minor verified stages.
- `docs/steps/` — Atomic, single-purpose micro-step plans (`NNN_<slug>.md`).
- `GEMINI.md` — Repository rules, language standards, and clean-room constraints.
- `.agents/skills/` — Workflow definitions separating design (`master-designer`, `step-planner`) from minimal implementation (`minimal-coder`).

## Running Locally
Once the Godot project files are created:
1. Install **Godot 4.x**.
2. Open this repository folder in the Godot Project Manager.
3. Run the current test scene listed in the active `docs/steps/NNN_<slug>.md` file.

## Clean-Room & Licensing
All code, comments, identifiers, scene names, and documentation are written originally in English using generic football terminology. This repository is licensed under the [MIT License](LICENSE).
