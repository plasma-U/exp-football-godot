"""Reusable headless Blender 5.3 glTF/GLB export helper for exp-football-godot.

Coordinate & Unit Convention:
- Metric units: 1.0 Blender unit = 1.0 meter.
- Blender Z-up: standing height along +Z with shoe soles resting at Z = 0.0.
- Symmetric left/right along X (character's anatomical left is +X, right is -X
  when facing -Y).
- Character front faces -Y in Blender. Exporting with export_yup=True maps:
    Blender +Z (up)    -> Godot +Y (up)
    Blender -Y (front) -> Godot +Z (forward)
    Blender +X (left)  -> Godot +X (left)
  (During Phase V2, player_visual.tscn rotates the rig to align forward with
  Player local +X.)

Usage as an importable module (from another Blender Python script):
    import sys
    from pathlib import Path
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    from export_glb import configure_metric_scene, export_objects_to_glb

Usage via Blender 5.3 CLI:
    blender --background --factory-startup --python assets_src/blender/export_glb.py -- --smoke-test <tmp.blend> <tmp.glb>
    blender --background <file.blend> --python assets_src/blender/export_glb.py -- --output <out.glb> [--objects A,B,C]
"""

from __future__ import annotations

import argparse
import sys
from pathlib import Path
from typing import Iterable, List, Optional

import bpy


def configure_metric_scene(scene: Optional[bpy.types.Scene] = None) -> bpy.types.Scene:
    """Configure a Blender scene for metric 1.0 unit = 1.0 meter authoring."""
    target = scene if scene is not None else bpy.context.scene
    target.unit_settings.system = "METRIC"
    target.unit_settings.scale_length = 1.0
    target.unit_settings.length_unit = "METERS"
    return target


def reset_scene() -> bpy.types.Scene:
    """Reset the active Blender scene to an empty metric workspace."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    return configure_metric_scene(bpy.context.scene)


def apply_object_transforms(
    objects: Iterable[bpy.types.Object],
    location: bool = False,
    rotation: bool = True,
    scale: bool = True,
) -> None:
    """Apply transforms on the provided objects cleanly without merging them."""
    obj_list = [obj for obj in objects if obj is not None]
    if not obj_list:
        return
    if bpy.context.active_object and bpy.context.active_object.mode != "OBJECT":
        bpy.ops.object.mode_set(mode="OBJECT")
    bpy.ops.object.select_all(action="DESELECT")
    for obj in obj_list:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = obj_list[0]
    bpy.ops.object.transform_apply(location=location, rotation=rotation, scale=scale)


def export_objects_to_glb(
    objects: Iterable[bpy.types.Object],
    filepath: str | Path,
    *,
    export_apply: bool = True,
    export_skins: bool = False,
    export_def_bones: bool = False,
) -> Path:
    """Export an exact list of Blender objects to a GLB file.

    Always enforces:
      - export_format='GLB'
      - export_yup=True
      - export_animations=False
      - export_texcoords=True
      - export_normals=True
      - export_materials='EXPORT'
      - use_selection=True
    """
    obj_list: List[bpy.types.Object] = [obj for obj in objects if obj is not None]
    if not obj_list:
        raise ValueError("export_objects_to_glb received an empty object list.")

    out_path = Path(filepath).resolve()
    out_path.parent.mkdir(parents=True, exist_ok=True)

    if bpy.context.active_object and bpy.context.active_object.mode != "OBJECT":
        bpy.ops.object.mode_set(mode="OBJECT")

    bpy.ops.object.select_all(action="DESELECT")
    for obj in obj_list:
        if obj.hide_viewport:
            obj.hide_viewport = False
        obj.hide_set(False)
        obj.select_set(True)
    bpy.context.view_layer.objects.active = obj_list[0]

    bpy.ops.export_scene.gltf(
        filepath=str(out_path),
        export_format="GLB",
        export_yup=True,
        export_animations=False,
        export_apply=export_apply,
        export_skins=export_skins,
        export_def_bones=export_def_bones,
        export_texcoords=True,
        export_normals=True,
        export_materials="EXPORT",
        use_selection=True,
    )

    if not out_path.exists() or out_path.stat().st_size <= 0:
        raise RuntimeError(f"GLB export failed or produced an empty file: {out_path}")

    return out_path


def _parse_cli_args() -> argparse.Namespace:
    argv = sys.argv
    if "--" in argv:
        argv = argv[argv.index("--") + 1 :]
    else:
        argv = []

    parser = argparse.ArgumentParser(
        description="Blender 5.3 GLB export helper for exp-football-godot."
    )
    parser.add_argument(
        "--smoke-test",
        nargs=2,
        metavar=("BLEND_PATH", "GLB_PATH"),
        help="Run a round-trip smoke test saving a temporary cube .blend and exporting a .glb.",
    )
    parser.add_argument(
        "--input",
        type=str,
        default="",
        help="Optional input .blend path to open before exporting.",
    )
    parser.add_argument(
        "--output",
        type=str,
        help="Output GLB path when exporting from an opened .blend file.",
    )
    parser.add_argument(
        "--objects",
        type=str,
        default="",
        help="Comma-separated object names to export (defaults to all MESH objects, or ARMATURE+MESH with --skins).",
    )
    parser.add_argument(
        "--skins",
        action="store_true",
        help="Export skinned rigs (export_skins=True, export_def_bones=False, export_apply=False).",
    )
    return parser.parse_args(argv)


def _run_smoke_test(blend_path_str: str, glb_path_str: str) -> None:
    blend_path = Path(blend_path_str).resolve()
    glb_path = Path(glb_path_str).resolve()
    blend_path.parent.mkdir(parents=True, exist_ok=True)
    glb_path.parent.mkdir(parents=True, exist_ok=True)

    reset_scene()
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, 0.0, 0.5))
    cube = bpy.context.active_object
    cube.name = "SmokeTestCube"

    mat = bpy.data.materials.new(name="Mat_SmokeTest")
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf is not None:
        bsdf.inputs["Base Color"].default_value = (0.2, 0.5, 0.8, 1.0)
        bsdf.inputs["Roughness"].default_value = 0.5
        if "Specular IOR Level" in bsdf.inputs:
            bsdf.inputs["Specular IOR Level"].default_value = 0.5
    cube.data.materials.append(mat)

    apply_object_transforms([cube], location=False, rotation=True, scale=True)

    bpy.ops.wm.save_as_mainfile(filepath=str(blend_path))
    exported = export_objects_to_glb([cube], glb_path, export_apply=True)
    print(f"[export_glb] Smoke test saved blend: {blend_path} ({blend_path.stat().st_size} bytes)")
    print(f"[export_glb] Smoke test exported glb: {exported} ({exported.stat().st_size} bytes)")


def main() -> None:
    args = _parse_cli_args()
    if args.smoke_test:
        _run_smoke_test(args.smoke_test[0], args.smoke_test[1])
        return

    if args.output:
        if args.input.strip():
            in_path = Path(args.input).resolve()
            if not in_path.exists():
                raise FileNotFoundError(f"Input blend not found: {in_path}")
            bpy.ops.wm.open_mainfile(filepath=str(in_path))

        if args.objects.strip():
            names = [n.strip() for n in args.objects.split(",") if n.strip()]
            objs = []
            for name in names:
                obj = bpy.data.objects.get(name)
                if obj is None:
                    raise KeyError(f"Object not found in scene: {name}")
                objs.append(obj)
        elif args.skins:
            objs = [obj for obj in bpy.data.objects if obj.type in ("ARMATURE", "MESH")]
        else:
            objs = [obj for obj in bpy.data.objects if obj.type == "MESH"]

        export_apply = not args.skins
        exported = export_objects_to_glb(
            objs,
            args.output,
            export_apply=export_apply,
            export_skins=args.skins,
            export_def_bones=False,
        )
        print(
            f"[export_glb] Exported {len(objs)} object(s) (skins={args.skins}, apply={export_apply}) "
            f"to {exported} ({exported.stat().st_size} bytes)"
        )
        return

    print("[export_glb] No CLI action specified. Use --smoke-test or --output.")


if __name__ == "__main__":
    main()
