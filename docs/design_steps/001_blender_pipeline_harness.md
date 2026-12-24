# Design Step 001: Blender 5.3 Pipeline Harness & Directory Contract

## Micro-Goal
Establish the headless Blender 5.3 Python generation and `.blend` -> `.glb` export harness under `assets_src/blender/`, create the required asset directory layout with `assets_src/.gdignore`, and verify a clean round-trip export with `export_animations=False`.

## Asset & Visual Contract
- **Ignore guard:** Create `assets_src/.gdignore` (empty file) so Godot 4.8 never imports `.blend`, `.py`, or scratch source artifacts from `assets_src/`.
- **Directory scaffold:**
  - `assets_src/blender/` (generator scripts, export helper, `.blend` sources)
  - `assets_src/blender/animations/` (reserved empty for Phases V3–V5 separate animation sources)
  - `assets/characters/player/` (future `player_modular_mesh.glb` in V1; `player_rig.glb` in V2)
  - `assets/characters/player/modules/` (reserved empty for optional swappable parts)
  - `assets/characters/player/animations/` (reserved empty for separate animation-only `.glb` files in V3–V5)
  - `assets/characters/player/textures/` (reserved empty for future PBR textures)
  - `assets/props/ball/` (future `football.glb`)
  - `assets/props/ball/textures/` (reserved empty for future ball PBR textures)
- **Shared export helper script:** `assets_src/blender/export_glb.py` — reusable headless Blender 5.3 helper enforcing:
  - `export_format='GLB'`
  - `export_yup=True` (maps Blender `+Z` up to Godot `+Y` up; Blender `-Y` front to Godot `+Z`)
  - `export_animations=False` (strictly required for all Phase V1 and Phase V2 character/prop exports)
  - `export_apply=True` (apply object modifiers cleanly without altering modular object separation)
  - `export_texcoords=True`, `export_normals=True`, `export_materials='EXPORT'`
  - Selected-objects export support so modular scripts can export exact mesh lists without stray cameras, lights, or empties.
- **Smoke-test script:** A minimal throwaway verification run via Blender 5.3 CLI that creates a temporary cube `.blend` and exports a temporary `.glb` through `export_glb.py` (deleted immediately after verification so no scratch artifacts remain).
- **Axis & unit convention documented in script header:** Metric units (`1.0` Blender unit = `1.0 m`), character standing height along `+Z` (soles at `Z = 0.0`), symmetric left/right along `X`, front facing `-Y` (exports to Godot `+Z` under `export_yup=True`, later rotated onto `Player` local `+X` inside `player_visual.tscn` during Phase V2).

## Physics & Gameplay Boundary
None — purely visual pipeline tooling. Core gameplay physics, scenes, and scripts remain completely untouched.

## Acceptance Criteria
- [ ] `assets_src/.gdignore` exists and prevents Godot 4.8 from importing anything under `assets_src/`.
- [ ] All listed `assets_src/` and `assets/` directories exist cleanly.
- [ ] `assets_src/blender/export_glb.py` exists, supports headless invocation via Blender 5.3 CLI, and enforces `export_yup=True` and `export_animations=False`.
- [ ] A headless Blender 5.3 round-trip smoke test saves a `.blend` and exports a non-empty `.glb` with exit code `0` and zero Python tracebacks.
- [ ] Godot 4.8 headless scan/check confirms `assets_src/` is ignored and `project.godot` / gameplay scenes remain untouched.
- [ ] Temporary smoke-test `.blend` and `.glb` files are deleted after verification.

## Verification & Cleanup
- **Blender 5.3 CLI version & export check:**
  - `"C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" --version`
  - `"C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" --background --factory-startup --python assets_src/blender/export_glb.py -- <smoke_args>` (verify non-zero `.glb` output size, exit code `0`, and zero traceback errors).
- **Godot 4.8 CLI import guard check:**
  - `"C:\Users\kelsa\Desktop\godot\Godot_v4.8-stable_win64_console.exe" --headless --editor --quit-after 1` (confirm zero errors referencing `assets_src/`).
- **Cleanup:** Delete any temporary smoke-test `.blend` and `.glb` files immediately after verifying export success. Keep only `assets_src/.gdignore` and `assets_src/blender/export_glb.py`.

## Strict Non-Goals
- Do NOT model the player or football meshes in this step.
- Do NOT create any `Armature`, bones, vertex weights, or animations.
- Do NOT create or modify any `.tscn` or `.gd` files in `src/` or `tests/`.
- Do NOT touch `project.godot`, `tests/test_pitch_camera.tscn`, or any gameplay scripts.
- Do NOT add Blender plugins, external Python packages, or texture generators.
