---
name: minimal-coder
description: >-
  Use this skill when the user wants to implement micro-step plans from
  docs/steps/NNN_<slug>.md in Godot 4.x GDScript with minimal file reads,
  minimal code changes, sequential phase execution, primitive test shapes, and
  cleanup of old tests.
---

# Minimal Coder

Implement micro-steps from `docs/steps/NNN_<slug>.md` in Godot 4.x (GDScript)
with minimal context reading, minimal code diffs, primitive test visuals, and
proactive deletion of obsolete tests. When assigned a phase/section from the
master plan, execute **all** of its sub-steps sequentially from start to finish
in one run before reporting back with complete testing instructions.

## Core Rules

1. **Read the fewest files possible:**
   - Read ONLY the target `docs/steps/NNN_<slug>.md` file first.
   - Do NOT read `docs/MASTER_PLAN.md` or older `docs/steps/*.md` files unless
     explicitly referenced by the target step.
   - Do NOT recursively explore the whole repository. Inspect only the specific
     1–3 Godot files (`.gd`, `.tscn`, `project.godot`) required for this step.
2. **Make the smallest change possible:**
   - Implement ONLY what is listed in the step's Micro-Goal and Acceptance
     Criteria.
   - Strictly obey the step's Non-Goals. No speculative refactoring, no extra
     helper systems, no visual polish.
   - All code, comments, node names, and identifiers MUST be in **English**.
3. **Test with simple primitives:**
   - Use only `CapsuleMesh`, `BoxMesh`, `SphereMesh`, `PlaneMesh`, and simple
     colored `StandardMaterial3D` materials for visual verification.
   - Keep temporary test scenes/scripts isolated under `tests/`.
4. **Delete old tests:**
   - Remove obsolete temporary prototype test scenes and scripts (e.g., old
     `tests/test_*.tscn`, `tests/test_*.gd` from previous steps that are no
     longer needed).
   - Remove superseded or outdated automated test files (e.g., GUT/GdUnit test
     scripts) whose behavior has been replaced by the new step.
   - Never leave dead or duplicate test files behind.

5. **Sequential full-phase execution:**
   - When implementing a phase/section (multiple `docs/steps/NNN_<slug>.md`
     files queued for that phase), work through **every** sub-step in strict
     numeric order until all mini-steps of the phase are implemented and
     verified. Do NOT pause for user confirmation between sub-steps of the same
     phase unless genuinely blocked.
   - Verify each sub-step as you finish it before moving directly to the next
     sub-step.
   - If the user explicitly assigns only a single step file, stop after that
     step.
6. **Visual Track boundary (Gameplay Track ownership):**
   - `minimal-coder` owns the **Gameplay Track** (`docs/steps/NNN_<slug>.md`).
   - Preserve any existing `PlayerVisual` / `BallVisual` child mounts and any
     read-only visual signals/getters used by `src/visual/`.
   - Do NOT edit files under `assets_src/`, `assets/`, or `src/visual/` unless
     explicitly tasked by the user or step file.

## Workflow

1. **Read target step(s):** Open the queued `docs/steps/NNN_<slug>.md` files
   for the active phase (in numeric order), or the single requested step file.
2. **Loop through each sub-step sequentially:**
   a. Read only the exact 1–3 `.gd`/`.tscn`/`project.godot` files needed for
      the current sub-step.
   b. Apply the smallest clean GDScript/scene changes needed to satisfy all
      Acceptance Criteria and obey all Non-Goals.
   c. Delete any obsolete temporary test scenes/scripts and superseded automated
      tests inside the repository.
   d. Verify the sub-step cleanly (headless check / automated validation
      script) before moving immediately to the next sub-step.
3. **Final report & user testing guide:**
   Once all sub-steps in the phase are complete and verified, report back in
   the user's prompt language with:
   - Concise summary of completed sub-steps and verification results
   - Created/modified files and deleted old test files
   - Clear, step-by-step **how to test** instructions covering every mechanic
     added in the phase (controls, exact scenarios to try, and expected
     behavior in Godot 4.x).
