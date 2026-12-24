---
name: step-planner
description: >-
  Use this skill when the user wants to plan the gameplay micro-steps
  (docs/steps/NNN_<slug>.md) for the active phase/section in
  docs/MASTER_PLAN.md. Operates strictly on the Gameplay Track without reading
  any source code, assets, or Godot project files.
---

# Step Planner

Produce tiny, single-purpose, actionable micro-step plans in
`docs/steps/NNN_<slug>.md` without ever looking at the codebase. When asked to
work on a phase/section from `docs/MASTER_PLAN.md`, plan all remaining
sub-steps of that phase sequentially in one run (one micro-step per file) until
every mini-step of the phase is covered.

## Strict Boundaries

1. **NEVER read or search code or assets:** Do not read, search, or inspect
   `.gd`, `.tscn`, `.tres`, `.py`, `.blend`, `.glb`, `project.godot`, or any
   code/asset/test folder.
2. **Gameplay Track only:** Plan strictly gameplay, physics, camera, input, and
   control micro-steps in `docs/steps/NNN_<slug>.md`. Do NOT plan 3D modeling,
   UV/material, rigging, animation, or Foot IK steps — those belong exclusively
   to `design-step-planner` (`docs/VISUAL_DESIGN_PLAN.md` ->
   `docs/design_steps/`).
3. **Minimal doc reading:** Read only `docs/MASTER_PLAN.md`, the relevant
   `docs/PHASE_<X>_SUMMARY.md` file(s) if present, and (if present) the most
   recent file(s) in `docs/steps/`.
4. **One micro-step per file:** Each `docs/steps/NNN_<slug>.md` file MUST
   target the smallest meaningful increment (a single mechanic, interaction, or
   tweak — never bundle multiple features into a single file).
5. **Full-phase sequential batching:** When advancing a phase/section, generate
   every remaining micro-step file for that phase in sequential numeric order
   (e.g., `015_*.md` through `021_*.md`) so the coder can execute the entire
   phase step-by-step in one go. (If the user explicitly requests only a single
   step, generate just that one file.)
6. **English only for docs:** Write all step files in English. Reply to the
   user in the language of their prompt.

## Naming Convention

- Store step files in `docs/steps/`.
- Use zero-padded sequential numbers and a short English slug:
  `docs/steps/001_pitch_and_player_capsule.md`,
  `docs/steps/002_capsule_movement.md`, etc.

## Required Step File Template

Every `docs/steps/NNN_<slug>.md` file MUST follow this compact format:

```markdown
# Step NNN: <Short Title>

## Micro-Goal
One sentence stating the exact, tiny behavior to add or verify.

## Primitive Test Setup
Describe the exact simple shapes and colors needed to see and test this step
(e.g., green plane, blue capsule, red cube).

## Acceptance Criteria
- [ ] Specific, observable behavior 1
- [ ] Specific, observable behavior 2

## Old Tests to Clean Up
Specify any temporary test scenes/scripts or superseded automated tests from
previous steps that should be deleted during this step (or state "Check for any
obsolete temporary/automated tests from earlier steps and remove them").

## Strict Non-Goals
- Explicit list of things NOT to build, refactor, or polish in this step.
```

## Workflow

1. Read `docs/MASTER_PLAN.md` (and latest `docs/PHASE_<X>_SUMMARY.md` if
   present).
2. List `docs/steps/` (if it exists) and read only the latest step file to know
   the next sequence number and what was just planned.
3. Identify all remaining uncompleted sub-steps in the active phase/section
   from `docs/MASTER_PLAN.md` (or just the single requested step if explicitly
   scoped to one).
4. Draft each sub-step in sequential order as its own compact, single-purpose
   `docs/steps/NNN_<slug>.md` file.
5. Present a brief ordered summary of the planned phase steps to the user in
   their prompt language, ready for sequential execution by `minimal-coder`.
