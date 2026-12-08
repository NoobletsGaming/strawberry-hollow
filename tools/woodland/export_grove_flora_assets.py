"""Export Grove Flora GLBs, shared textures, and fitted collision from Blender 5.3.

Run from strawberry-hollow root:
  /Applications/Blender.app/Contents/MacOS/Blender --background --python-exit-code 1 \
    --python tools/woodland/export_grove_flora_assets.py -- \
    --output-dir assets/environment/woodland/grove_flora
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

RESOURCES_ROOT = blender_common.resolve_source_root(options.source_root, "environment/woodland/grove_flora")
FLORA_DIR = RESOURCES_ROOT / "environment" / "woodland" / "grove_flora"
OUTPUT_DIR = Path(options.output_dir).resolve()

EXPORT_GROUPS = {
    "leaf_shelter": ["SM_PLANT01_ShelterRoofMain", "SM_PLANT01_ShelterRoofDry", "SM_PLANT01_ShelterFlankCurl"],
    "berry_reveal_plant": ["SM_PLANT02_StemFork", "SM_PLANT02_BerryPedicel", "SM_PLANT02_BerryFruit", "SM_PLANT02_BerryFruit_Calyx", "SM_PLANT02_BlossomPedicel", "SM_PLANT02_BlossomPetals"],
    "loose_berry": ["SM_PLANT03_LooseBerry", "SM_PLANT03_LooseBerry_Calyx"],
    "loose_berry_settled": ["SM_PLANT03_LooseBerrySettled", "SM_PLANT03_LooseBerrySettled_Calyx"],
    "torso_seed": ["SM_PLANT04_TorsoSeedHusk", "SM_PLANT04_TorsoSeedInner"],
    "tassel_cluster_a": ["SM_PLANT05_TasselA"],
    "tassel_cluster_b": ["SM_PLANT05_TasselB"],
    "tassel_brushed": ["SM_PLANT05_TasselBrushed"],
    "bell_cup_hero": ["SM_PLANT06_BellHero_Stem", "SM_PLANT06_BellHero_Cup"],
    "bell_cup_dress_a": ["SM_PLANT06_BellDressA_Stem", "SM_PLANT06_BellDressA_Cup"],
    "bell_cup_dress_b": ["SM_PLANT06_BellDressB_Stem", "SM_PLANT06_BellDressB_Cup"],
    "fungi_button": ["SM_PLANT09_FungiButton_Stem", "SM_PLANT09_FungiButton_Cap"],
    "fungi_broad_cap": ["SM_PLANT09_FungiBroadCap_Stem", "SM_PLANT09_FungiBroadCap_Cap"],
    "folded_dew_leaf": ["SM_PLANT10_FoldedDewLeaf", "SM_PLANT10_DewDrop"],
    "pocket_birth_bud": ["SM_PLANT11_BudLobe1", "SM_PLANT11_BudLobe2", "SM_PLANT11_BudLobe3", "SM_PLANT11_BudVelvetCore"],
    "canopy_skirt_a": ["SM_PLANT12_CanopySkirtA"],
    "canopy_skirt_b": ["SM_PLANT12_CanopySkirtB"],
    "boundary_litter": ["SM_PLANT12_BoundaryLitter"],
}

COLLISION_SLUGS = {
    "fungi_broad_cap": "COL_PLANT09_FungiBroadCap",
}


def say(msg: str) -> None:
    print(f"[grove-flora-export] {msg}", flush=True)


def godot_point(v: Vector) -> Vector:
    return Vector((v.x, v.z, -v.y))


def inspect_blend(blend_path: Path) -> None:
    bpy.ops.wm.open_mainfile(filepath=str(blend_path))
    for col_name in ("Render", "Collision", "Sockets", "Reference_Chibi_H"):
        if bpy.data.collections.get(col_name) is None:
            raise RuntimeError(f"{blend_path.name} missing required collection {col_name}")
    for obj in bpy.data.collections["Render"].objects:
        if obj.type != "MESH":
            continue
        for s in obj.scale:
            if abs(s - 1.0) > 1e-4:
                raise RuntimeError(f"{obj.name} missing applied (1,1,1) scale")
        if not obj.data.uv_layers:
            raise RuntimeError(f"{obj.name} missing UVMap")
    if not bpy.data.collections["Reference_Chibi_H"].hide_render:
        raise RuntimeError("Reference_Chibi_H must stay hidden")


def export_glb_group(slug: str, obj_names: list[str], dest: Path, report: dict) -> None:
    bpy.ops.object.select_all(action="DESELECT")
    objs, tris, mats, pts_g = [], 0, set(), []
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

    for mat in list(bpy.data.materials):
        if mat.name not in mats or not mat.node_tree:
            continue
        shader = mat.node_tree.nodes.get("Principled BSDF")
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
    for tri in mesh.loop_triangles:
        for idx in reversed(tri.vertices):
            tri_points.append(godot_point(obj.matrix_world @ mesh.vertices[idx].co))
    flat = [f"{float(c):.6f}" for p in tri_points for c in p]
    dest.parent.mkdir(parents=True, exist_ok=True)
    with open(dest, "w", encoding="utf-8", newline="\n") as f:
        f.write('[gd_resource type="ConcavePolygonShape3D" format=3]\n\n')
        f.write("[resource]\n")
        f.write(f'resource_name = "{slug}_collision"\n')
        f.write("backface_collision = false\n")
        f.write(f"data = PackedVector3Array({', '.join(flat)})\n")
    tri_count = len(mesh.loop_triangles)
    bpy.data.meshes.remove(mesh)
    report["collisions"][slug] = {"path": dest.name, "triangles": tri_count}
    say(f"COL {slug}: {tri_count} tris")


def configure_texture_import(png_path: Path) -> None:
    import_file = png_path.with_suffix(".png.import")
    config = (
        import_file.read_text(encoding="utf-8")
        if import_file.exists()
        else '[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[params]\n\n'
    )
    updated = config
    options = {"mipmaps/generate": "true", "detect_3d/compress_to": "0"}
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
    line = 'import_script/path="res://assets/environment/woodland/grove_flora/import_grove_flora.gd"'
    if import_file.exists():
        config = import_file.read_text(encoding="utf-8")
        updated = re.sub(r"^import_script/path=.*$", line, config, flags=re.MULTILINE)
        if updated != config:
            import_file.write_text(updated, encoding="utf-8", newline="\n")
    else:
        import_file.write_text('[remap]\n\nimporter="scene"\ntype="PackedScene"\n\n[params]\n\n' + line + "\n", encoding="utf-8", newline="\n")


def main() -> None:
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    report = {"source_dir": str(FLORA_DIR), "output_dir": str(OUTPUT_DIR), "glbs": {}, "collisions": {}, "textures": []}
    blend_path = FLORA_DIR / "GroveFlora-HeroAndShelter.blend"
    inspect_blend(blend_path)
    for slug, obj_names in EXPORT_GROUPS.items():
        bpy.ops.wm.open_mainfile(filepath=str(blend_path))
        glb_out = OUTPUT_DIR / f"{slug}.glb"
        export_glb_group(slug, obj_names, glb_out, report)
        configure_glb_import(glb_out)
        if slug in COLLISION_SLUGS:
            write_collision_tres(slug, COLLISION_SLUGS[slug], OUTPUT_DIR / "collision" / f"{slug}_collision.tres", report)

    tex_dest = OUTPUT_DIR / "textures"
    tex_dest.mkdir(parents=True, exist_ok=True)
    for png in sorted((FLORA_DIR / "Textures").glob("T_GroveFlora*.png")):
        out_png = tex_dest / png.name
        shutil.copyfile(png, out_png)
        configure_texture_import(out_png)
        report["textures"].append(png.name)

    report_path = OUTPUT_DIR / "grove_flora_export_report.json"
    report_path.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    say(f"Export complete -> {report_path}")


if __name__ == "__main__":
    main()
