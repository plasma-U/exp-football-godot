---
name: step-planner
description: >-
  Use this skill when the user wants to plan the next tiny, incremental
  development step (docs/steps/NNN_<slug>.md) based on docs/MASTER_PLAN.md.
  Operates strictly without reading any source code or Godot project files.
---

# Step Planner

Produce a single, ultra-small, actionable micro-step plan in
`docs/steps/NNN_<slug>.md` without ever looking at the codebase.

## Strict Boundaries

1. **NEVER read or search code:** Do not read, search, or inspect `.gd`,
   `.tscn`, `.tres`, `project.godot`, or any code/test folder.
2. **Minimal doc reading:** Read only `docs/MASTER_PLAN.md` and (if present) the
   most recent file in `docs/steps/`.
3. **One micro-step only:** Each plan MUST target the smallest meaningful
   increment (a single mechanic, interaction, or tweak — never a multi-feature
   bundle).
4. **English only for docs:** Write the step file in English. Reply to the user
   in the language of their prompt.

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

1. Read `docs/MASTER_PLAN.md`.
2. List `docs/steps/` (if it exists) and read only the latest step file to know
   the next sequence number and what was just planned.
3. Draft the smallest logical next step that advances the Active Feature Focus.
4. Write `docs/steps/NNN_<slug>.md`.
5. Optionally update checklist progress in `docs/MASTER_PLAN.md` only if a
   milestone was completed.
6. Present a brief summary to the user in their prompt language.
