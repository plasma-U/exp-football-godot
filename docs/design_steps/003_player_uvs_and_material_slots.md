# Design Step 003: Player Modular UVs & Named PBR Material Slots

## Micro-Goal
Generate clean, non-overlapping UVs with consistent texel density across all six modular player meshes in `assets_src/blender/player_modular.blend`, assign the six exact named starter PBR material slots, and re-export `assets/characters/player/player_modular_mesh.glb` with `export_animations=False`.

## Asset & Visual Contract
- **Generator/update script:** `assets_src/blender/apply_player_uv_materials.py` (opens `assets_src/blender/player_modular.blend`, updates UVs and materials deterministically without altering base silhouette/proportions, saves back to `assets_src/blender/player_modular.blend`, and re-exports `assets/characters/player/player_modular_mesh.glb` via `export_glb.py`).
- **UV contract (per modular mesh object):**
  - Single active UV layer named `UVMap` on each of the 6 modular meshes.
  - All UV islands stay strictly within `[0.0, 1.0] × [0.0, 1.0]` with explicit island padding (`margin >= 0.015` in UV space) to avoid mipmap bleeding.
  - Zero overlapping UV islands within any single mesh and zero zero-area/degenerate UV faces.
  - Consistent texel density within each mesh so future custom albedo/roughness/normal maps painted in Blender or dropped into `assets/characters/player/textures/` display uniformly without stretching.
  - Clean seam placement hidden along natural garment/body boundaries (sides/inner legs/back center) so kit stripes and logos remain easy to author later.
- **Exact named PBR material slot contract (`Principled BSDF` -> Godot `StandardMaterial3D`):**

| Modular Mesh Object | Material Slot Name | Starter Visual Role | Starter PBR Guidelines |
| --- | --- | --- | --- |
| `Mesh_Jersey` | `Mat_Jersey` | Primary kit shirt | Distinct royal/cobalt blue (reads sharply against green pitch), matte athletic fabric (`roughness ≈ 0.78`, `metallic = 0.0`) |
| `Mesh_Shorts` | `Mat_Shorts` | Secondary kit shorts | Crisp off-white/light slate (separates upper torso from legs from broadcast angle), matte fabric (`roughness ≈ 0.80`, `metallic = 0.0`) |
| `Mesh_Socks` | `Mat_Socks` | Calf sleeves / socks | Deep navy matching kit accent, matte fabric (`roughness ≈ 0.82`, `metallic = 0.0`) |
| `Mesh_Boots` | `Mat_Boots` | Football boots | High-contrast vibrant coral-orange or bright amber (maximizes foot-to-ball read from `fov = 42.0` broadcast view), satin synthetic (`roughness ≈ 0.42`, `metallic = 0.05`) |
| `Mesh_Body` | `Mat_Skin` | Head, neck, arms, hands, knees | Warm neutral stylized skin tone, soft matte (`roughness ≈ 0.65`, `metallic = 0.0`) |
| `Mesh_Hair` | `Mat_Hair` | Stylized hair cap | Rich dark espresso/charcoal, soft matte (`roughness ≈ 0.72`, `metallic = 0.0`) |

- **One slot per modular mesh:** Each modular mesh carries exactly its single assigned material slot (no unused extra material slots, no external image texture dependencies yet).
- **Re-export target:** `assets/characters/player/player_modular_mesh.glb` (`export_yup=True`, `export_animations=False`, `export_texcoords=True`, `export_materials='EXPORT'`).

## Physics & Gameplay Boundary
None — purely visual UV and material authoring. Gameplay physics, capsule dimensions, and scenes remain untouched.

## Acceptance Criteria
- [ ] All 6 modular meshes in `assets_src/blender/player_modular.blend` remain strictly separate and retain the `1.80 m` height and `Z = 0.0` sole alignment from Step 002.
- [ ] Every mesh has a `UVMap` layer with all UV coordinates inside `[0.0, 1.0]`, zero degenerate/zero-area UV faces, non-overlapping islands per mesh, and consistent texel density.
- [ ] Exact material slot names match 1:1: `Mesh_Jersey -> Mat_Jersey`, `Mesh_Shorts -> Mat_Shorts`, `Mesh_Socks -> Mat_Socks`, `Mesh_Boots -> Mat_Boots`, `Mesh_Body -> Mat_Skin`, `Mesh_Hair -> Mat_Hair`.
- [ ] All 6 materials use standard `Principled BSDF` nodes with zero missing external image links and distinct starter colors offering crisp broadcast-camera part separation (especially `Mat_Boots` vs pitch green and `Mat_Jersey` vs `Mat_Shorts`).
- [ ] `assets/characters/player/player_modular_mesh.glb` re-exports cleanly with zero animations, zero armatures, and exit code `0`.

## Verification & Cleanup
- **Blender 5.3 CLI run & automated audit:**
  - `"C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" --background --factory-startup --python assets_src/blender/apply_player_uv_materials.py`
  - Verify script audit output prints per mesh: exact material name count (`1`), `UVMap` presence, UV min/max within `[0.0, 1.0]`, zero degenerate UV faces, island overlap check pass, texel density spread ratio report, zero armatures, zero animations, and valid `.glb` export size.
- **Cleanup:** No temporary texture bakes or scratch `.blend` files left in the workspace.

## Strict Non-Goals
- Do NOT paint or generate bitmap PNG textures (future optional drop-in under `assets/characters/player/textures/`).
- Do NOT add custom Godot shaders.
- Do NOT add an `Armature`, vertex weights, or animations (Phase V2 / V3+).
- Do NOT alter player mesh proportions or merge any modular objects.
- Do NOT modify `tests/test_pitch_camera.tscn` or any gameplay script.
