"""Export CAST01-CAST06 animated skeletal GLBs and PNG textures from Blender 5.3.

Run from strawberry-hollow root:
  /Applications/Blender.app/Contents/MacOS/Blender --background --python-exit-code 1 \
    --python tools/woodland/export_grove_cast_assets.py -- \
    --output-dir features/fairies/grove
"""

import argparse
import json
import os
from pathlib import Path
import shutil
import sys

import bpy
from mathutils import Vector

SCRIPT_DIR = os.path.dirname(os.path.realpath(__file__))
TOOLS_DIR = os.path.dirname(SCRIPT_DIR)
if TOOLS_DIR not in sys.path:
    sys.path.insert(0, TOOLS_DIR)

sys.dont_write_bytecode = True
import blender_common

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--source-root", default="../source-art")
parser.add_argument("--output-dir", required=True)
options = parser.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])

RESOURCES_ROOT = blender_common.resolve_source_root(options.source_root, "characters/grove")
CAST_DIR = RESOURCES_ROOT / "characters" / "grove"
OUTPUT_DIR = Path(options.output_dir).resolve()

FAIRIES = ["carrier_a", "carrier_b", "local_child", "carer", "newborn"]
CRITTERS = ["bumblebee", "dew_spider"]


def say(msg: str) -> None:
    print(f"[grove-cast-export] {msg}", flush=True)


def godot_point(v: Vector) -> Vector:
    return Vector((v.x, v.z, -v.y))


def export_actor(slug: str, dest: Path, report: dict) -> None:
    arm = bpy.data.objects.get(f"Arm_{slug}")
    mesh = bpy.data.objects.get(f"SKM_{slug}")
    if arm is None or mesh is None:
        raise RuntimeError(f"Missing Arm_{slug} or SKM_{slug} in {bpy.data.filepath}")

    bpy.ops.object.select_all(action="DESELECT")
    arm.select_set(True)
    mesh.select_set(True)
    bpy.context.view_layer.objects.active = arm

    dest.parent.mkdir(parents=True, exist_ok=True)
    result = bpy.ops.export_scene.gltf(
        filepath=str(dest),
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=False,
        export_skins=True,
        export_animations=True,
        export_animation_mode="NLA_TRACKS",
        export_nla_strips=True,
        export_nla_strips_merged_animation_name="",
        export_force_sampling=True,
        export_optimize_animation_size=False,
        export_cameras=False,
        export_lights=False,
        export_materials="EXPORT",
        export_normals=True,
        export_texcoords=True,
        export_tangents=True,
    )
    if "FINISHED" not in result or not dest.is_file():
        raise RuntimeError(f"GLB export failed for {slug}: {result}")

    tris = sum(len(p.vertices) - 2 for p in mesh.data.polygons)
    mats = sorted({m.name for m in mesh.data.materials if m})
    bones = [b.name for b in arm.data.bones]
    clips = [t.name for t in arm.animation_data.nla_tracks] if arm.animation_data else []
    pts_g = [godot_point(mesh.matrix_world @ v.co) for v in mesh.data.vertices]
    lo = [round(min(p[i] for p in pts_g), 4) for i in range(3)]
    hi = [round(max(p[i] for p in pts_g), 4) for i in range(3)]
    dims = [round(hi[i] - lo[i], 4) for i in range(3)]

    report["glbs"][slug] = {
        "path": dest.name,
        "triangles": tris,
        "bones": bones,
        "clips": clips,
        "materials": mats,
        "bounds_min": lo,
        "bounds_max": hi,
        "dimensions_m": dims,
    }
    say(f"GLB {slug}: {tris} tris, {len(bones)} bones, {len(clips)} clips, dims={dims}")


def configure_texture_import(png_path: Path) -> None:
    import_file = png_path.with_suffix(".png.import")
    is_normal = "NormalGL" in png_path.name
    content = (
        '[remap]\n\n'
        'importer="texture"\n'
        'type="CompressedTexture2D"\n\n'
        '[params]\n\n'
        'compress/mode=0\n'
        'mipmaps/generate=true\n'
        f'compress/normal_map={1 if is_normal else 0}\n'
    )
    import_file.write_text(content, encoding="utf-8", newline="\n")


def main() -> None:
    report = {"source_dir": str(CAST_DIR), "output_dir": str(OUTPUT_DIR), "glbs": {}, "textures": []}

    tex_src = CAST_DIR / "Textures"
    tex_dst = OUTPUT_DIR / "textures"
    tex_dst.mkdir(parents=True, exist_ok=True)
    for png in sorted(tex_src.glob("*.png")):
        dst = tex_dst / png.name
        shutil.copy2(png, dst)
        configure_texture_import(dst)
        report["textures"].append(dst.name)

    fairies_blend = CAST_DIR / "GroveCast-Fairies.blend"
    bpy.ops.wm.open_mainfile(filepath=str(fairies_blend))
    for slug in FAIRIES:
        export_actor(slug, OUTPUT_DIR / f"{slug}.glb", report)

    critters_blend = CAST_DIR / "GroveCast-Critters.blend"
    bpy.ops.wm.open_mainfile(filepath=str(critters_blend))
    for slug in CRITTERS:
        export_actor(slug, OUTPUT_DIR / f"{slug}.glb", report)

    report_path = OUTPUT_DIR / "grove_cast_export_report.json"
    report_path.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    say(f"Wrote {report_path} ({len(report['glbs'])} actors, {len(report['textures'])} textures)")


if __name__ == "__main__":
    main()
