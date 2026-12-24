# Visual Phase V1 Baseline Summary

Phase V1 established the reproducible headless Blender 5.3 pipeline, the modular `1.80 m` stylized footballer mesh bundle (pre-rig), clean non-overlapping UVs with named PBR material slots, the UV-ready `0.20 m` 3D football, and clean Godot 4.8 `.glb` import verification. All gameplay physics and core scenes remained untouched.

## Pipeline & Directory Contract
- **Ignore guard:** `assets_src/.gdignore` prevents Godot 4.8 from importing `.blend` or `.py` source files while keeping all source assets tracked in the open-source repository.
- **Export helper:** `assets_src/blender/export_glb.py` — reusable headless Blender 5.3 module and CLI script enforcing metric units (`1.0 unit = 1.0 m`), `export_format='GLB'`, `export_yup=True` (Blender `+Z` up / `-Y` front -> Godot `+Y` up / `+Z` front), `export_animations=False`, `export_texcoords=True`, `export_normals=True`, and `export_materials='EXPORT'`.
- **Reserved directories (ready for Phases V2–V5):**
  - `assets_src/blender/animations/`
  - `assets/characters/player/modules/`
  - `assets/characters/player/animations/`
  - `assets/characters/player/textures/`
  - `assets/props/ball/textures/`

## Modular Footballer Baseline (Pre-Rig)
- **Source & generator scripts:**
  - `assets_src/blender/player_modular.blend` (editable source, 178,707 bytes)
  - `assets_src/blender/build_player_modular.py`
  - `assets_src/blender/apply_player_uv_materials.py`
- **Phase V1 pre-rig export:** `assets/characters/player/player_modular_mesh.glb` (151,844 bytes; `export_animations=False`, 0 skeletons, 0 animations; superseded by rigged `assets/characters/player/player_rig.glb` in Phase V2).
- **Dimensions & alignment:** Height `1.8000 m`, boot soles flush at `0.0000 m`, neutral A-pose, bilateral symmetry about `X = 0` (`x ∈ [-0.5185, 0.5185]`, `y ∈ [-0.2050, 0.1340]`, `z ∈ [0.0000, 1.8000]` in Blender), unit scale `(1, 1, 1)`, origin at `(0, 0, 0)`.
- **Combined triangle count:** **4,560 tris**.
- **6 strictly separate modular mesh objects & 1:1 PBR material slots:**

| Mesh Object | Triangles | Material Slot | Starter PBR Role |
| --- | --- | --- | --- |
| `Mesh_Body` | 1,536 | `Mat_Skin` | Head, neck, forearms, hands, visible knees |
| `Mesh_Hair` | 240 | `Mat_Hair` | Stylized athletic hair cap |
| `Mesh_Jersey` | 968 | `Mat_Jersey` | Royal/cobalt blue athletic shirt |
| `Mesh_Shorts` | 616 | `Mat_Shorts` | Crisp off-white athletic shorts |
| `Mesh_Socks` | 640 | `Mat_Socks` | Deep navy calf sleeves |
| `Mesh_Boots` | 560 | `Mat_Boots` | High-contrast coral-orange boots |

- **UV contract:** Every mesh has a single `UVMap` layer strictly inside `[0.0, 1.0]`, zero degenerate UV faces, zero overlapping UV islands, and uniform texel density (`texel_p95/p05` between `1.14` and `1.27`).

## 3D Football Baseline
- **Source & generator script:**
  - `assets_src/blender/football.blend` (editable source, 126,966 bytes)
  - `assets_src/blender/build_football.py`
- **Export:** `assets/props/ball/football.glb` (48,920 bytes; `export_animations=False`, 0 animations).
- **Mesh & dimensions:** Single mesh object `Mesh_Ball` (**1,800 tris**, 902 verts, 1,080 polygons), radius `0.1986–0.2000 m`, bounding box `(0.4000, 0.3998, 0.4000) m`, geometric center `(0, 0, 0)`.
- **UV & material slots:** Single non-overlapping `UVMap` (`u ∈ [0.0233, 0.9767]`, `v ∈ [0.0233, 0.9697]`, `0` degenerate/overlapping faces, `texel_p95/p05 = 1.24`), `Mat_BallPrimary` (720 off-white hex faces) and `Mat_BallSecondary` (360 dark charcoal pentagon faces) for 360° roll/spin readability.

## Verification Baseline (Superseded in Phase V2)
- `tests/test_visual_v1.tscn` — isolated broadcast-camera readability scene (`fov = 42.0`, `(0, 26, 38)` looking downward at `(0, 0, 0)`), currently configured as temporary `run/main_scene` in `project.godot`.
- `tests/validate_visual_v1.gd` — headless Godot 4.8 suite verifying `.gdignore`, modularity, exact mesh/material names, UVs, dimensions, zero skeleton/animations, modular visibility toggling, and `BroadcastCamera` orientation (`EXIT=0`).
- Read-only bridge signals/getters added: **None** (purely visual phase).
