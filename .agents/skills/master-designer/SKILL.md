---
name: master-designer
description: >-
  Use this skill when the user wants to create, review, or update the master
  game design plan (docs/MASTER_PLAN.md). Operates strictly without reading any
  source code or Godot project files.
---

# Master Designer

Maintain the high-level game design plan in `docs/MASTER_PLAN.md` while staying
completely decoupled from implementation code.

## Strict Boundaries

1. **NEVER read or search code or assets:** Do not open, list, or grep `.gd`,
   `.tscn`, `.tres`, `.py`, `.blend`, `.glb`, `project.godot`, or any
   source/asset/test directory.
2. **Allowed files only:** You may only read/write `docs/MASTER_PLAN.md`, read
   `docs/VISUAL_DESIGN_PLAN.md` for high-level dual-track alignment, and, if
   needed, check filenames (not contents) inside `docs/steps/` and
   `docs/design_steps/`.
3. **English only for docs:** Write `docs/MASTER_PLAN.md` in English. Reply to
   the user in the language of their prompt.

## Design Principles

- **Core mechanic first:** Keep the plan laser-focused on the primary football
  gameplay loop. Reject feature creep.
- **Primitive prototyping:** Define visual feedback purely in terms of simple
  shapes and colors (e.g., blue capsule = player, white sphere/cube = ball,
  green plane = pitch, red box = goal zone).
- **Tiny milestones:** Break the roadmap into very small, verifiable milestones
  that `step-planner` can turn into atomic micro-steps.

## Required Structure for `docs/MASTER_PLAN.md`

When creating or updating `docs/MASTER_PLAN.md`, keep it concise and structured:

```markdown
# Master Design Plan

## Core Vision
One short paragraph describing the core gameplay feel and objective.

## Active Feature Focus
The single core mechanic currently being prototyped.

## Primitive Visual Conventions
- Player: e.g. Blue Capsule
- Ball: e.g. White Sphere / Yellow Cube
- Pitch / Zones: e.g. Green Plane, Colored Boxes

## Milestone Roadmap
- [ ] Milestone 1: <tiny verifiable mechanic>
- [ ] Milestone 2: <tiny verifiable mechanic>

## Strictly Out of Scope
- Menus, audio, VFX, crowds, stadium scenery, and non-core polish.
- Note: 3D character models, UV/material slots, skeletal rigs, core football
  animations, and Foot IK are tracked separately on the Visual Design Track
  (`docs/VISUAL_DESIGN_PLAN.md` via `design-step-planner` and
  `minimal-designer`). Gameplay prototyping here stays primitive-first.
```

## Workflow

1. Check if `docs/MASTER_PLAN.md` exists. If it does, read it.
2. Discuss or incorporate the user's design goal without referencing code.
3. Create or update `docs/MASTER_PLAN.md` cleanly and concisely.
4. Summarize the updated master plan to the user in their prompt language.
