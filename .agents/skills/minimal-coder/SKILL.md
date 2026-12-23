---
name: minimal-coder
description: >-
  Use this skill when the user wants to implement a micro-step plan from
  docs/steps/NNN_<slug>.md in Godot 4.x GDScript with minimal file reads,
  minimal code changes, primitive test shapes, and cleanup of old tests.
---

# Minimal Coder

Implement one micro-step in Godot 4.x (GDScript) with the absolute minimum
context reading, minimum code diff, primitive test visuals, and proactive
deletion of obsolete tests.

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

## Workflow

1. **Read target step:** Open the requested `docs/steps/NNN_<slug>.md` (or the
   highest-numbered step file if the user did not specify one).
2. **Locate minimal targets:** Identify only the exact `.gd`/`.tscn` files to
   create or edit, plus any old files in `tests/` to delete.
3. **Implement minimally:** Apply the smallest clean GDScript/scene changes
   needed to satisfy all Acceptance Criteria.
4. **Clean up old tests:** Delete obsolete temporary test scenes/scripts and
   superseded automated tests.
5. **Verify & report:**
   - Run automated tests if configured, or verify scene/script syntax cleanly.
   - Report back in the user's prompt language with:
     - Created/modified files
     - Deleted old test files
     - Exact 1–2 line instructions to test the primitive scene in Godot 4.x.
