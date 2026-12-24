# Design Step 004: UV-Ready 3D Football Mesh & Spin-Readable Materials

## Micro-Goal
Author a UV-ready stylized 3D football (`Mesh_Ball`, exact `0.20 m` radius) with clean non-overlapping UVs and high-contrast `Mat_BallPrimary` / `Mat_BallSecondary` spin-pattern materials in `assets_src/blender/football.blend`, and export it to `assets/props/ball/football.glb` with `export_animations=False`.

## Asset & Visual Contract
- **Generator script:** `assets_src/blender/build_football.py` (idempotent headless Blender 5.3 Python script).
- **Editable source:** `assets_src/blender/football.blend`
- **Exported asset:** `assets/props/ball/football.glb` (exported via `assets_src/blender/export_glb.py` with `export_yup=True`, `export_animations=False`, `export_texcoords=True`, `export_materials='EXPORT'`).
- **Mesh object:** Exactly one mesh object named `Mesh_Ball`.
  - Exact radius: `0.20 m` (diameter `0.40 m`, matching `docs/SOLO_CONTROLS_SUMMARY.md` loose-ball `RigidBody3D` collision sphere).
  - Origin placed at exact geometric center `(0.0, 0.0, 0.0)` so the ball rolls and spins cleanly around its center and rests on `Y = 0.0` when positioned at `Y = 0.20` in Godot.
  - Applied scale `(1, 1, 1)` and rotation `(0, 0, 0)`.
- **Silhouette & panel topology:**
  - Low-to-mid poly smooth spherical silhouette constructed from a classic generic pentagonal/hexagonal panel geometry (truncated icosahedron projected onto an exact `0.20 m` sphere, with subtle beveled panel seams or gentle curvature subdivision — target ~`600–2,000` triangles for clean broadcast silhouettes without wasteful density).
  - Smooth normals across curved panel faces; sharp or subtly inset bevel creases along panel borders for crisp specular highlights under directional lighting.
- **UV contract:**
  - Single active UV layer named `UVMap`.
  - Clean, non-overlapping UV islands strictly within `[0.0, 1.0] × [0.0, 1.0]` with margin padding and consistent texel density across all panels so custom ball graphics can later be placed in `assets/props/ball/textures/`.
- **Exact named PBR material slots (`Principled BSDF` -> Godot `StandardMaterial3D`):**
  - `Mat_BallPrimary` — bright crisp off-white shell panels (hexagons), low-medium glossy synthetic roughness (`roughness ≈ 0.35`, `metallic = 0.0`).
  - `Mat_BallSecondary` — high-contrast dark charcoal/near-black pattern panels (pentagons and/or balanced directional spin accent band if needed to make roll axis unmistakable along X, Y, and Z rotation axes), matching glossy synthetic roughness (`roughness ≈ 0.38`, `metallic = 0.0`).
  - Pattern must read clearly across full 360° rolling and airborne Magnus side-spin / topspin / backspin from the elevated broadcast camera (`fov = 42.0`, offset `(0, 26, 38)`).

## Physics & Gameplay Boundary
None — purely visual asset authoring. `src/ball/ball_controller.gd`, its `0.20 m` physics sphere, spin stripes in `tests/test_pitch_camera.tscn`, and aerodynamic/Magnus simulation remain completely untouched.

## Acceptance Criteria
- [ ] `assets_src/blender/football.blend` contains exactly one mesh object named `Mesh_Ball` centered at `(0, 0, 0)` with origin `(0, 0, 0)`.
- [ ] All outer shell vertices lie on radius `0.20 m ± 0.002 m` (full bounding box span `0.40 m ± 0.004 m` on X, Y, and Z).
- [ ] `Mesh_Ball` has a `UVMap` layer with all coordinates inside `[0.0, 1.0]`, zero degenerate UV faces, zero overlapping UV islands, and consistent texel density.
- [ ] `Mesh_Ball` assigns exactly two material slots named `Mat_BallPrimary` and `Mat_BallSecondary` with strong visual light/dark contrast visible from every viewing angle (roll and curl readable).
- [ ] `assets/props/ball/football.glb` exports cleanly via `export_glb.py` with zero animations, zero armatures, and exit code `0`.

## Verification & Cleanup
- **Blender 5.3 CLI build & audit:**
  - `"C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" --background --factory-startup --python assets_src/blender/build_football.py`
  - Verify script audit output prints: object name `Mesh_Ball`, triangle count (~`600–2,000`), min/max vertex radius (`≈ 0.20 m`), bounding box (`≈ 0.40 × 0.40 × 0.40 m`), material slot names (`Mat_BallPrimary`, `Mat_BallSecondary`), face count per material slot confirming balanced high-contrast coverage, UV bounds inside `[0.0, 1.0]`, zero degenerate UVs, zero animations, and valid `.glb` export size.
- **Cleanup:** Delete any temporary scratch `.blend` or export probes; keep only `build_football.py`, `football.blend`, and `football.glb`.

## Strict Non-Goals
- Do NOT use any trademarked, branded, tournament, or commercial ball panel graphics or logos.
- Do NOT paint external PNG textures (keep clean starter PBR slots ready for future maps in `assets/props/ball/textures/`).
- Do NOT modify `src/ball/ball_controller.gd`, `tests/test_pitch_camera.tscn`, or any gameplay spin-stripe primitives (ball visual swap happens in Phase V2).
- Do NOT add animations, physics colliders, or custom shaders.
