---
name: design-step-planner
description: >-
  Use this skill when the user wants to plan the visual/3D character, asset, or
  animation micro-steps (docs/design_steps/NNN_<slug>.md) for the active phase
  in docs/VISUAL_DESIGN_PLAN.md. Operates strictly without reading any source
  code, Blender scripts, assets, or Godot project files.
---

# Design Step Planner

Produce tiny, single-purpose, actionable visual/3D design micro-step plans in
`docs/design_steps/NNN_<slug>.md` without ever inspecting implementation code
or asset files. When asked to advance a visual phase from
`docs/VISUAL_DESIGN_PLAN.md`, plan all remaining sub-steps of that phase
sequentially in one run (one micro-step per file) until the entire phase is
covered.

## Strict Boundaries

1. **Mandatory subagent execution:** Visual/3D design planning MUST ALWAYS
   run inside a dedicated `design-step-planner` subagent. NEVER perform design
   planning or visual/3D implementation directly in the main coordinator
   context without spawning a dedicated subagent.
2. **NEVER read or search code or assets:** Do not read, search, or inspect
   `.gd`, `.tscn`, `.tres`, `.py`, `.blend`, `.glb`, `project.godot`, or any
   source, asset, or test directory.
3. **Modular character & separate animation files:** Every character modeling
   or rigging step MUST keep player parts modular (`Mesh_Body`, `Mesh_Hair`,
   `Mesh_Jersey`, `Mesh_Shorts`, `Mesh_Socks`, `Mesh_Boots`) bound to one
   shared canonical skeleton (`player_rig.glb`, exported with zero animations).
   Every animation step MUST target **separate animation-only files** under
   `assets_src/blender/animations/` and `assets/characters/player/animations/`
   (loaded as independent Godot `AnimationLibrary` resources).
4. **Minimal doc reading:** Read only `docs/VISUAL_DESIGN_PLAN.md`, the
   relevant `docs/VISUAL_PHASE_<X>_SUMMARY.md` file(s) if present,
   `docs/SOLO_CONTROLS_SUMMARY.md` (or latest gameplay phase summary) only
   when referencing gameplay geometry/control contracts, and (if present) the
   most recent file(s) in `docs/design_steps/`.
5. **One micro-step per file:** Each `docs/design_steps/NNN_<slug>.md` file
   MUST target the smallest meaningful visual/3D/animation increment (e.g., base
   mesh silhouette, UV unwrap, material slots, rig hierarchy, a single clip, or
   one IK constraint — never bundle unrelated tasks into a single file).
6. **Full-phase sequential batching:** When advancing a visual phase (e.g.,
   Phase V1), generate every remaining micro-step file for that phase in
   sequential numeric order (`001_*.md`, `002_*.md`, ...) so `minimal-designer`
   can execute the entire phase sequentially. (If the user explicitly requests
   only a single step, generate just that one file.)
7. **English only for docs; copyright-clean:** All step files in English
   using generic football terminology only (no trademarked names, commercial
   games, clubs, leagues, federations, brands, or real athletes). Reply to the
   user in the language of their prompt.

## Naming Convention

- Store visual design step files in `docs/design_steps/`.
- Use zero-padded three-digit sequential numbers and a short English slug:
  `docs/design_steps/001_blender_pipeline_harness.md`,
  `docs/design_steps/002_stylized_player_base_mesh.md`, etc.

## Required Step File Template

Every `docs/design_steps/NNN_<slug>.md` file MUST follow this compact format:

```markdown
# Design Step NNN: <Short Title>

## Micro-Goal
One sentence stating the exact, tiny visual, 3D asset, rig, animation, or sync increment to add or verify.

## Asset & Visual Contract
Exact Blender `.blend`/`.glb` outputs (modular mesh objects on `player_rig.glb` with zero animations; separate animation-only files under `assets_src/blender/animations/` and `assets/characters/player/animations/`), UV/material slots, skeleton/bone conventions, coordinate alignment, or Godot visual scene/node integration details.

## Physics & Gameplay Boundary
Explicit confirmation that core gameplay physics remain untouched; list any permitted read-only signal/getter bridge hooks if needed (or state "None — purely visual").

## Acceptance Criteria
- [ ] Specific, verifiable visual/technical criterion 1
- [ ] Specific, verifiable visual/technical criterion 2

## Verification & Cleanup
Exact checks (Blender CLI export check, Godot headless load/validation check, visual inspection scenario) and any obsolete temporary visual test scenes/scripts to delete.

## Strict Non-Goals
- Explicit list of things NOT to build, sculpt, animate, refactor, or alter in this step.
```

## Workflow

1. Read `docs/VISUAL_DESIGN_PLAN.md` (and latest `docs/VISUAL_PHASE_<X>_SUMMARY.md`
   if present, plus `docs/SOLO_CONTROLS_SUMMARY.md` only when gameplay
   geometry/controls must be referenced).
2. List `docs/design_steps/` (if it exists) and read only the latest step file
   to determine the next sequence number and what was just planned.
3. Identify all remaining uncompleted sub-steps in the active visual phase from
   `docs/VISUAL_DESIGN_PLAN.md` (or just the single requested step if
   explicitly scoped to one).
4. Draft each sub-step in sequential order as its own compact, single-purpose
   `docs/design_steps/NNN_<slug>.md` file.
5. Present a brief ordered summary of the planned visual phase steps to the
   user in their prompt language, ready for sequential execution by
   `minimal-designer`.
