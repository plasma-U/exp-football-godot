# Project Constitution: exp-football-godot

These rules apply at all times to this Godot 4.x + GDScript project.

## 1. Language Rules
- **User communication:** Always respond in the exact language used in the user's prompt.
- **Code & project artifacts:** All code, code comments, identifiers, node/scene names, commit messages, and internal documentation MUST be written in **English only**.

## 2. Core Gameplay & Direct Development Scope
- Prioritize core football mechanics, match rules (kickoff, throw-ins, corners, goal kicks, fouls, penalties, offside, match clock/halves), responsive controls, smart AI spacing, readable pitch/goal visuals, HUD/radar, and lightweight **procedural/original match audio** (whistle, kicks, tackle, post, net, saves).
- Keep unrequested bloat (commercial menus, crowds, stadium scenery, copyrighted music/broadcast assets, cloth simulation) out of scope unless explicitly requested.
- Prefer clean, minimal, well-scoped edits that preserve existing working mechanics and regression tests.

## 3. Tech Stack Constraints
- **Engine:** Godot 4.x
- **Language:** GDScript (prefer static typing where concise).
- **3D Authoring:** Blender 5.3 (optional when editing `.blend` sources under `assets_src/` with `.gdignore`, exported as `.glb` under `assets/`).
- Avoid unnecessary abstractions, premature architectures, or extra plugins.

## 4. Direct Single-Skill Workflow
- Use the single project skill **`minimal-coder`** (`.agents/skills/minimal-coder/SKILL.md`) for implementation and verification.
- Execute changes directly in the active session unless the user explicitly asks to delegate work.
- Read only the files needed for the task, make the smallest clean diffs, and delete obsolete or superseded temporary test files so the repository stays clean.
- Existing Blender-built modular characters (`player_rig.glb`, `goalkeeper_rig.glb`) and separate animation-only `.glb` files should be preserved when editing gameplay/rules/UI/audio.

## 5. Copyright & Public Repository Cleanliness
- **This project will be uploaded to GitHub.** NEVER include copyrighted material, trademarked names, logos, proprietary assets, copied source code, or references to commercial games, leagues, clubs, federations, or real athletes anywhere in the repository (including code, code comments, identifiers, scene/node names, commit messages, and documentation).
- Always describe gameplay feel and mechanics using original, generic football terminology (e.g., "weighty simulation", "responsive arcade-sim hybrid", "side broadcast camera", "standard pitch proportions").
- Any audio included in the repository must be 100% original/procedural or explicitly license-clean.

## 6. Verified Progression
- Every batch of changes MUST be verified via real GPU-rendered live gameplay execution with zero Godot script/runtime errors (and clean inspection of live visual framing and playability before committing). Do not rely on misleading headless validation suites alone.

## 7. Git Workflow
- Whenever committing changes, always push directly to `origin main` right after committing (`git push origin main`). Do not leave commits sitting only in the local repository.
