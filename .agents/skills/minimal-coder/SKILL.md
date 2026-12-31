---
name: minimal-coder
description: >-
  Primary implementation skill for exp-football-godot in Godot 4.x GDScript.
  Focuses on minimal reads, minimal clean diffs, direct execution, core
  football gameplay/rules/HUD/procedural audio, thorough verification, and
  cleanup of obsolete tests.
---

# Minimal Coder

Implement features, bug fixes, rules, HUD, readable pitch/goal visuals, and
procedural match audio directly in `exp-football-godot` (Godot 4.x GDScript)
with minimal context reading, minimal code diffs, and strict verification.

## Core Rules

1. **Read only what is needed:**
   - Inspect only the specific `.gd`, `.tscn`, or `project.godot` files directly
     involved in the task. Avoid unnecessary full-repository scans.
2. **Make the smallest clean change:**
   - Implement strictly what satisfies the task goals and acceptance criteria.
   - Use concise, statically typed GDScript where practical.
   - All code, comments, node names, identifiers, docs, and commit messages MUST
     be in **English** with generic, copyright-clean football terminology.
3. **Preserve existing rigs and legacy scenes:**
   - Keep existing `PlayerVisual`, `GoalkeeperVisual`, `BallVisual`, and
     animation-only `.glb` pipelines intact.
   - Gate new 11v11-only rules behind opt-in exported flags when needed so
     legacy solo/1v1/GK test scenes remain backward-compatible.
4. **Delete obsolete tests:**
   - Remove dead or superseded temporary test scripts/scenes so `tests/` stays
     clean and trustworthy.
5. **Verify before finishing:**
   - Run relevant Godot 4.x headless validation scripts (`--headless --fixed-fps 60`)
     and a main scene boot check.
   - For gameplay, camera, AI, or visual changes, also verify visually via the
     local Inspection API (`tools/inspect_client.py`) in GPU mode and inspect
     captured screenshots.
6. **Git workflow:**
   - Commit with a concise English message and push directly to `origin main`.

## Workflow

1. Read the directly affected files and relevant validation scripts.
2. Apply minimal, cleanly structured edits across scripts and scenes.
3. Add or update automated validation scripts under `tests/` to lock in new
   behavior and prevent regressions.
4. Run automated checks and live visual/playtest verification; fix any issues
   immediately.
5. Summarize changes, verification results, and controls/how-to-test concisely
   in the user's prompt language.
