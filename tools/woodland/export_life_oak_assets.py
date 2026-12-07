"""Export Life Oak meshes, textures, shared materials, and collision from Blender 5.3.

Run from strawberry-hollow root:
  /Applications/Blender.app/Contents/MacOS/Blender --background --python-exit-code 1 \
    --python tools/woodland/export_life_oak_assets.py -- \
    --output-dir <dir>
"""

import argparse
import json
import os
from pathlib import Path
import re
import shutil
import sys

import bmesh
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

RESOURCES_ROOT = blender_common.resolve_source_root(options.source_root, "environment/woodland/life_oak")
LIFE_OAK_DIR = RESOURCES_ROOT / "environment" / "woodland" / "life_oak"
OUTPUT_DIR = Path(options.output_dir).resolve()

# Grouped GLB export targets per Blender master so related submeshes share one instanced GLB scene.
CANOPY_GROUPS = {
    "ancient_trunk": [
        "SM_LifeOak_AncientTrunk",
        "SM_LifeOak_LeaderWest",
        "SM_LifeOak_LeaderEast",
    ],
    "crown_lobes": [
        "SM_LifeOak_CrownLobeWest",
        "SM_LifeOak_CrownLobeEast",
        "SM_LifeOak_CrownLobeNorth",
    ],
    "low_tassel_limb": [
        "SM_LifeOak_LowTasselLimb",
        "SM_LifeOak_LowTasselTwigA",
        "SM_LifeOak_LowTasselTwigB",
    ],
    "distant_trunk_a": ["SM_LifeOak_DistantTrunkA", "SM_LifeOak_DistantTrunkAFork"],
    "distant_trunk_b": ["SM_LifeOak_DistantTrunkB", "SM_LifeOak_DistantTrunkBFork"],
    "distant_trunk_c": ["SM_LifeOak_DistantTrunkC", "SM_LifeOak_DistantTrunkCFork"],
}

ROOTS_GROUPS = {
    "crest_and_arch": [
        "SM_LifeOak_CrestTreadMoss",
        "SM_LifeOak_CrestRootSoffit",
    ],
    "bridge_origin_tail": ["SM_LifeOak_BridgeOriginTail"],
    "buttress_west": ["SM_LifeOak_ButtressWest", "SM_LifeOak_ButtressMossWest"],
    "buttress_east": ["SM_LifeOak_ButtressEast", "SM_LifeOak_ButtressMossEast"],
    "water_root": [
        "SM_LifeOak_WaterRoot",
        "SM_LifeOak_WaterRootVein",
    ],
    "bark_climb_corner": [
        "SM_LifeOak_ClimbCore",
        "SM_LifeOak_ClimbCornerRib",
        "SM_LifeOak_ClimbSummitDeck",
        "SM_LifeOak_ClimbLedgeLips",
        "SM_LifeOak_ClimbCornerWrap",
        "SM_LifeOak_ClimbFootWear",
        "SM_LifeOak_ClimbMossFringe",
    ],
    "approach_ramp_f": ["SM_LifeOak_ApproachRampF"],
    "climb_apron": ["SM_LifeOak_ClimbApron"],
    "return_ridge_g_to_e": [
        "SM_LifeOak_ReturnRidgeGtoE",
        "SM_LifeOak_ReturnRidgeSoffit",
    ],
    "shelf_cap_moss_e": ["SM_LifeOak_ShelfCapMossE"],
    "shelf_cap_moss_g": ["SM_LifeOak_ShelfCapMossG"],
}

COLLISION_SLUGS = {
    "ancient_trunk": "COL_LifeOak_AncientTrunk",
    "crest_and_arch": "COL_LifeOak_CrestAndArch",
    "buttress_west": "COL_LifeOak_ButtressWest",
    "buttress_east": "COL_LifeOak_ButtressEast",
    "water_root": "COL_LifeOak_WaterRoot",
    "approach_ramp_f": "COL_LifeOak_ApproachRampF",
    "climb_apron": "COL_LifeOak_ClimbApron",
    "return_ridge_g_to_e": "COL_LifeOak_ReturnRidgeGtoE",
}


def say(msg: str) -> None:
    print(f"[life-oak-export] {msg}", flush=True)


def godot_point(v: Vector) -> Vector:
    return Vector((v.x, v.z, -v.y))


def inspect_blend(blend_path: Path) -> None:
    bpy.ops.wm.open_mainfile(filepath=str(blend_path))
    for col_name in ("Render", "Collision", "Sockets", "Reference_Chibi_H"):
        if bpy.data.collections.get(col_name) is None:
            raise RuntimeError(f"{blend_path.name} missing required collection {col_name}")
    render_col = bpy.data.collections["Render"]
    for obj in render_col.objects:
        if obj.type != "MESH":
            continue
        for s in obj.scale:
            if abs(s - 1.0) > 1e-4:
                raise RuntimeError(f"{obj.name} does not have applied (1,1,1) scale: {tuple(obj.scale)}")
        if not obj.data.uv_layers:
            raise RuntimeError(f"{obj.name} is missing UV layers")
    ref_col = bpy.data.collections["Reference_Chibi_H"]
    if not ref_col.hide_render:
        raise RuntimeError("Reference_Chibi_H must stay hidden from export/render")


def export_glb_group(slug: str, obj_names: list[str], dest: Path, report: dict) -> None:
    bpy.ops.object.select_all(action="DESELECT")
    objs = []
    tris = 0
    mats = set()
    pts_g = []
    for name in obj_names:
        obj = bpy.data.objects.get(name)
        if obj is None:
            raise RuntimeError(f"Missing Render object {name} for {slug}")
        obj.select_set(True)
        tri_mod = obj.modifiers.new(name="ExportTriangulate", type="TRIANGULATE")
        tri_mod.keep_custom_normals = True
        objs.append(obj)
        tris += sum(len(p.vertices) - 2 for p in obj.data.polygons)
        for m in obj.data.materials:
            if m:
                mats.add(m.name)
        for v in obj.data.vertices:
            pts_g.append(godot_point(obj.matrix_world @ v.co))
    bpy.context.view_layer.objects.active = objs[0]

    # Clear embedded image textures onto clean base Principled values (Godot loads shared PNGs cleanly
    # via the runtime manifest/material resources, avoiding bloated duplicate textures per GLB).
    for mat in list(bpy.data.materials):
        if mat.name not in mats:
            continue
        shader = mat.node_tree.nodes.get("Principled BSDF") if mat.node_tree else None
        if shader is not None:
            for link in list(mat.node_tree.links):
                if link.to_node == shader and link.to_socket.name in ("Base Color", "Roughness", "Normal"):
                    mat.node_tree.links.remove(link)

    dest.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=str(dest),
        export_format="GLB",
        use_selection=True,
        export_apply=True,
        export_yup=True,
        export_cameras=False,
        export_lights=False,
        export_animations=False,
        export_materials="EXPORT",
        export_normals=True,
        export_texcoords=True,
        export_tangents=True,
        export_vertex_color="NONE",
    )
    lo = [round(min(p[i] for p in pts_g), 4) for i in range(3)]
    hi = [round(max(p[i] for p in pts_g), 4) for i in range(3)]
    dims = [round(hi[i] - lo[i], 4) for i in range(3)]
    report["glbs"][slug] = {
        "path": dest.name,
        "objects": obj_names,
        "materials": sorted(mats),
        "triangles": tris,
        "bounds_min": lo,
        "bounds_max": hi,
        "dimensions_m": dims,
    }
    say(f"GLB {slug}: {tris} tris, dims={dims}, mats={sorted(mats)}")


def write_collision_tres(slug: str, obj_name: str, dest: Path, report: dict) -> None:
    obj = bpy.data.objects.get(obj_name)
    if obj is None or obj.type != "MESH":
        raise RuntimeError(f"Missing Collision object {obj_name} for {slug}")
    mesh = obj.data.copy()
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.triangulate(bm, faces=list(bm.faces))
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    bm.to_mesh(mesh)
    bm.free()
    mesh.calc_loop_triangles()

    tri_points = []
    pts_g = []
    for tri in mesh.loop_triangles:
        # Godot ConcavePolygonShape3D expects clockwise outward front-face winding.
        for idx in reversed(tri.vertices):
            pg = godot_point(obj.matrix_world @ mesh.vertices[idx].co)
            tri_points.append(pg)
            pts_g.append(pg)

    flat = []
    for p in tri_points:
        flat.extend(f"{float(c):.6f}" for c in p)
    dest.parent.mkdir(parents=True, exist_ok=True)
    with open(dest, "w", encoding="utf-8", newline="\n") as f:
        f.write('[gd_resource type="ConcavePolygonShape3D" format=3]\n\n')
        f.write("[resource]\n")
        f.write(f'resource_name = "{slug}_collision"\n')
        f.write("backface_collision = false\n")
        f.write(f"data = PackedVector3Array({', '.join(flat)})\n")
    tri_count = len(mesh.loop_triangles)
    bpy.data.meshes.remove(mesh)

    lo = [round(min(p[i] for p in pts_g), 4) for i in range(3)]
    hi = [round(max(p[i] for p in pts_g), 4) for i in range(3)]
    report["collisions"][slug] = {
        "path": dest.name,
        "triangles": tri_count,
        "bounds_min": lo,
        "bounds_max": hi,
    }
    say(f"COL {slug}: {tri_count} tris")


def copy_textures(dest_tex_dir: Path, report: dict) -> None:
    src_tex_dir = LIFE_OAK_DIR / "Textures"
    dest_tex_dir.mkdir(parents=True, exist_ok=True)
    for png in sorted(src_tex_dir.glob("T_LifeOak*.png")):
        out_png = dest_tex_dir / png.name
        shutil.copyfile(png, out_png)
        configure_texture_import(out_png)
        report["textures"].append(png.name)


def configure_texture_import(png_path: Path) -> None:
    import_file = png_path.with_suffix(".png.import")
    config = (
        import_file.read_text(encoding="utf-8")
        if import_file.exists()
        else '[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[params]\n\n'
    )
    updated = config
    options = {
        "mipmaps/generate": "true",
        "detect_3d/compress_to": "0",
    }
    if png_path.stem.endswith("_NormalGL"):
        options["compress/normal_map"] = "1"
        options["process/normal_map_invert_y"] = "false"
    for key, val in options.items():
        line = f"{key}={val}"
        updated, count = re.subn(rf"^{re.escape(key)}=.*$", line, updated, flags=re.MULTILINE)
        if not count:
            updated += line + "\n"
    if updated != config or not import_file.exists():
        import_file.write_text(updated, encoding="utf-8", newline="\n")


def configure_glb_import(glb_path: Path) -> None:
    import_file = glb_path.with_suffix(".glb.import")
    line = 'import_script/path="res://assets/environment/woodland/life_oak/import_life_oak.gd"'
    if import_file.exists():
        config = import_file.read_text(encoding="utf-8")
        updated = re.sub(r"^import_script/path=.*$", line, config, flags=re.MULTILINE)
        if updated != config:
            import_file.write_text(updated, encoding="utf-8", newline="\n")
    else:
        content = '[remap]\n\nimporter="scene"\ntype="PackedScene"\n\n[params]\n\n' + line + "\n"
        import_file.write_text(content, encoding="utf-8", newline="\n")


def main() -> None:
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    report = {
        "source_dir": str(LIFE_OAK_DIR),
        "output_dir": str(OUTPUT_DIR),
        "glbs": {},
        "collisions": {},
        "textures": [],
    }

    canopy_blend = LIFE_OAK_DIR / "LifeOak-CanopyAndTrunk.blend"
    roots_blend = LIFE_OAK_DIR / "LifeOak-RootsAndClimb.blend"
    inspect_blend(canopy_blend)
    for slug, obj_names in CANOPY_GROUPS.items():
        # Re-open master cleanly before modifying material links per export batch.
        bpy.ops.wm.open_mainfile(filepath=str(canopy_blend))
        glb_out = OUTPUT_DIR / f"{slug}.glb"
        export_glb_group(slug, obj_names, glb_out, report)
        configure_glb_import(glb_out)
        if slug in COLLISION_SLUGS:
            write_collision_tres(slug, COLLISION_SLUGS[slug], OUTPUT_DIR / "collision" / f"{slug}_collision.tres", report)

    inspect_blend(roots_blend)
    for slug, obj_names in ROOTS_GROUPS.items():
        bpy.ops.wm.open_mainfile(filepath=str(roots_blend))
        glb_out = OUTPUT_DIR / f"{slug}.glb"
        export_glb_group(slug, obj_names, glb_out, report)
        configure_glb_import(glb_out)
        if slug in COLLISION_SLUGS:
            write_collision_tres(slug, COLLISION_SLUGS[slug], OUTPUT_DIR / "collision" / f"{slug}_collision.tres", report)

    copy_textures(OUTPUT_DIR / "textures", report)

    report_path = OUTPUT_DIR / "life_oak_export_report.json"
    report_path.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    say(f"Export complete -> {report_path}")


if __name__ == "__main__":
    main()
