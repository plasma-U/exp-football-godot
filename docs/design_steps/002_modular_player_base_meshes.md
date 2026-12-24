# Design Step 002: Modular Stylized 1.80 m Player Base Meshes

## Micro-Goal
Author a stylized athletic low-to-mid poly `1.80 m` footballer as six strictly separate modular mesh objects in `assets_src/blender/player_modular.blend` and export the pre-rig mesh bundle to `assets/characters/player/player_modular_mesh.glb` with `export_animations=False`.

## Asset & Visual Contract
- **Generator script:** `assets_src/blender/build_player_modular.py` (idempotent headless Blender 5.3 Python script creating/updating the editable `.blend` source).
- **Editable source:** `assets_src/blender/player_modular.blend`
- **Phase V1 pre-rig export:** `assets/characters/player/player_modular_mesh.glb` (exported via `assets_src/blender/export_glb.py` with `export_yup=True`, `export_animations=False`).
  - *Phase V2 handoff note:* Phase V2 will add the canonical humanoid `Armature` and vertex weights to `assets_src/blender/player_modular.blend` and export the rigged canonical file to `assets/characters/player/player_rig.glb` (`export_animations=False`). Phase V1 keeps the mesh pre-rigged and clearly named `player_modular_mesh.glb`.
- **Six strictly separate modular mesh objects (NEVER joined/fused):**
  1. `Mesh_Body` — head, neck, forearms, stylized mitten hands (thumb hint, no articulated individual fingers), and visible knees/lower thighs bridging shorts and socks.
  2. `Mesh_Hair` — stylized athletic short hair cap fitting cleanly over the cranium with distinct silhouette profile from the side broadcast view.
  3. `Mesh_Jersey` — short-sleeved athletic shirt/torso with broad shoulders, tapered waist, slight collar rim, and clean sleeve cuffs overlapping upper arms slightly to prevent gaps.
  4. `Mesh_Shorts` — athletic football shorts overlapping jersey bottom/waist cleanly and ending above the knees.
  5. `Mesh_Socks` — knee-high calf sleeves with subtle ankle taper meeting the boot collar cleanly.
  6. `Mesh_Boots` — sculpted athletic football boots with defined heel, toe box, and flat sole plate so foot orientation and front/back read sharply from the side broadcast camera.
- **Dimensions & alignment (Blender coordinates -> Godot via `export_yup=True`):**
  - Total standing height: `1.80 m` (boot soles resting flush at Blender `Z = 0.0` / Godot `Y = 0.0`; top of `Mesh_Hair` at Blender `Z = 1.80` / Godot `Y = 1.80`).
  - Rest pose: neutral athletic A-pose (arms lowered roughly `25–35°` from torso sides, feet slightly apart centered around `±0.10–0.12 m` in `X`, knees very slightly relaxed or neutral straight) for clean future Phase V2 rigging.
  - Facing: character front faces Blender `-Y` (exports to Godot `+Z`), bilateral symmetry across Blender `X = 0` (`+X` anatomical left, `-X` anatomical right).
  - Footprint fits comfortably inside the gameplay collision cylinder (`radius = 0.35 m` torso/hip breadth, `height = 1.80 m` matching `docs/SOLO_CONTROLS_SUMMARY.md`).
- **Topology & budget:**
  - Stylized low-to-mid poly athletic proportions (target ~`2,500–6,000` triangles combined across all 6 modular meshes — crisp silhouette at `fov = 42.0`, offset `(0, 26, 38)` without wasted micro-detail).
  - Clean outward-facing normals, zero non-manifold holes on visible outer surfaces, applied object scale `(1, 1, 1)` and rotation `(0, 0, 0)`, origins placed at world `(0, 0, 0)`.
  - Include minimal temporary edge loops at shoulder, elbow, hip, knee, and ankle bands so meshes are deformation-ready for Phase V2 skinning without retopology.
- **Animations & rig state:** Zero `Armature` objects, zero vertex groups, zero shape keys, zero animations.

## Physics & Gameplay Boundary
None — purely visual asset authoring. Gameplay capsule (`height = 1.80 m`, `radius = 0.35 m`), movement, dribbling, and kick physics remain untouched.

## Acceptance Criteria
- [ ] `assets_src/blender/player_modular.blend` exists and contains exactly the 6 separate mesh objects: `Mesh_Body`, `Mesh_Hair`, `Mesh_Jersey`, `Mesh_Shorts`, `Mesh_Socks`, `Mesh_Boots` (no fused monolith, no stray cameras/lights exported).
- [ ] Combined bounding box height measures `1.80 m ± 0.01 m`, lowest boot sole vertex rests at `Z = 0.0 ± 0.002 m` (Blender) / `Y = 0.0 ± 0.002 m` (Godot `.glb`), and mesh is bilaterally symmetric about `X = 0`.
- [ ] No `Armature`, no bones, no vertex weights, and no animation tracks exist in either `player_modular.blend` or `player_modular_mesh.glb`.
- [ ] Total combined triangle count falls cleanly in the low-to-mid poly target range (~`2,500–6,000` triangles) with outward-facing normals and crisp athletic silhouette (distinct head/hair, shoulders, waist, shorts, calves, and boots).
- [ ] `assets/characters/player/player_modular_mesh.glb` exports cleanly via `export_glb.py` with exit code `0` and zero tracebacks.

## Verification & Cleanup
- **Blender 5.3 CLI build & audit:**
  - `"C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" --background --factory-startup --python assets_src/blender/build_player_modular.py`
  - Print automated summary inside the script verifying: exact 6 object names, per-mesh triangle counts, combined bounding box `(min_x..max_x, min_y..max_y, min_z..max_z)`, `min_z ≈ 0.0`, `max_z ≈ 1.80`, zero armatures, zero animations, applied scale `(1, 1, 1)`.
  - Confirm `assets/characters/player/player_modular_mesh.glb` exists and has non-zero size.
- **Cleanup:** No temporary `.blend` or test `.glb` files left behind; only `build_player_modular.py`, `player_modular.blend`, and `player_modular_mesh.glb`.

## Strict Non-Goals
- Do NOT unwrap final UVs or assign final starter PBR materials yet (covered in Design Step 003).
- Do NOT add an `Armature`, bones, skinning weights, or animations (Phase V2 / V3+).
- Do NOT create `player_rig.glb` in this step.
- Do NOT sculpt facial features, individual articulated fingers, or cloth wrinkles.
- Do NOT integrate anything into Godot gameplay scenes or edit `tests/test_pitch_camera.tscn`.
