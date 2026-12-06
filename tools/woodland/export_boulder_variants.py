"""Export the three moss boulders as compact, self-contained Godot GLBs.

Run with Blender 5.3:
  blender -b ../source-art/resources/environment/woodland/moss_variants/MossBoulder-Variations.blend --python tools/woodland/export_boulder_variants.py -- --output-dir /tmp/moss-boulders

The authored source meshes remain untouched. Stone and moss are decimated from
the sculpted source, then baked from the original materials into embedded color
textures. The small shoot meshes retain their authored material colors.
"""

import math
import argparse
import sys
import os

import bpy
from mathutils import Vector


parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--output-dir", required=True)
options = parser.parse_args(sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else [])
OUTPUT_DIR = os.path.abspath(options.output_dir)
BAKE_RESOLUTION = 1024
BAKE_MARGIN = 16
VARIANTS = [
    {
        "root": "01 Creek Skimmer",
        "slug": "creek_skimmer",
        "stone": "01 Creek Skimmer Stone",
        "moss": "01 Creek Skimmer Raised Moss",
        "stone_ratio": 0.12,
        "moss_ratio": 0.07,
    },
    {
        "root": "02 Olive Cushion",
        "slug": "olive_cushion",
        "stone": "Boulder_Stone",
        "moss": "Boulder_Moss",
        "stone_ratio": 0.12,
        "moss_ratio": 0.07,
    },
    {
        "root": "03 Bank Boulder",
        "slug": "bank_boulder",
        "stone": "03 Bank Boulder Stone",
        "moss": "03 Bank Boulder Raised Moss",
        "stone_ratio": 0.12,
        "moss_ratio": 0.07,
    },
]


def say(message):
    print("[boulder-export] " + str(message), flush=True)


def set_active(obj):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj


def smart_uv(obj):
    set_active(obj)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(
        angle_limit=math.radians(66.0),
        island_margin=0.02,
        area_weight=0.0,
        correct_aspect=True,
        scale_to_bounds=False,
    )
    bpy.ops.object.mode_set(mode="OBJECT")


def make_baked_material(name, image, roughness):
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    nodes = material.node_tree.nodes
    nodes.clear()
    output = nodes.new("ShaderNodeOutputMaterial")
    shader = nodes.new("ShaderNodeBsdfPrincipled")
    shader.inputs["Roughness"].default_value = roughness
    texture = nodes.new("ShaderNodeTexImage")
    texture.image = image
    texture.interpolation = "Linear"
    material.node_tree.links.new(texture.outputs["Color"], shader.inputs["Base Color"])
    material.node_tree.links.new(shader.outputs["BSDF"], output.inputs["Surface"])
    return material


def bake_surface(source, ratio, baked_material_name, roughness):
    """Create a low-poly replacement and transfer source material color to it."""
    original_triangles = sum(len(poly.vertices) - 2 for poly in source.data.polygons)
    low = source.copy()
    low.data = source.data.copy()
    low.name = source.name + "_export_low"
    bpy.context.collection.objects.link(low)
    low.matrix_world = source.matrix_world.copy()

    # Keep the authored source selected as the high-poly bake source.
    modifier = low.modifiers.new("Godot triangle budget", "DECIMATE")
    modifier.decimate_type = "COLLAPSE"
    modifier.ratio = ratio
    set_active(low)
    bpy.ops.object.modifier_apply(modifier=modifier.name)
    smart_uv(low)

    image = bpy.data.images.new(
        baked_material_name + " Color",
        width=BAKE_RESOLUTION,
        height=BAKE_RESOLUTION,
        alpha=False,
        float_buffer=False,
    )
    image.file_format = "PNG"
    image.colorspace_settings.name = "sRGB"

    # Use a private copy of the procedural material as the bake target.
    for slot_index, source_material in enumerate(list(low.data.materials)):
        target_material = source_material.copy()
        target_material.name = source_material.name + " Bake Target"
        low.data.materials[slot_index] = target_material
        target_nodes = target_material.node_tree.nodes
        image_node = target_nodes.new("ShaderNodeTexImage")
        image_node.image = image
        image_node.select = True
        target_nodes.active = image_node

    bpy.context.scene.render.bake.use_clear = True
    bpy.context.scene.render.bake.margin = BAKE_MARGIN
    bpy.context.scene.render.bake.use_selected_to_active = True
    bpy.context.scene.render.bake.cage_extrusion = 0.025
    bpy.context.scene.render.bake.max_ray_distance = 0.04
    bpy.context.scene.render.bake.use_pass_color = True
    bpy.context.scene.render.bake.use_pass_direct = False
    bpy.context.scene.render.bake.use_pass_indirect = False
    set_active(low)
    source.select_set(True)
    bpy.ops.object.bake(type="DIFFUSE")
    image.update()
    image.pack()

    # Replace the procedural material with a Godot-friendly Principled texture.
    baked_material = make_baked_material(baked_material_name, image, roughness)
    low.data.materials.clear()
    low.data.materials.append(baked_material)

    final_triangles = sum(len(poly.vertices) - 2 for poly in low.data.polygons)
    say("{}: {} -> {} triangles; baked {}x{} color".format(
        source.name, original_triangles, final_triangles, BAKE_RESOLUTION, BAKE_RESOLUTION
    ))

    # Replace only the in-memory scene object; the source .blend is not saved.
    source.data = low.data
    bpy.data.objects.remove(low, do_unlink=True)
    return final_triangles


def descendant_objects(root):
    result = []
    for obj in bpy.context.scene.objects:
        parent = obj.parent
        while parent is not None:
            if parent == root:
                result.append(obj)
                break
            parent = parent.parent
    return result


def export_variant(variant):
    root = bpy.data.objects.get(variant["root"])
    if root is None:
        raise RuntimeError("Missing root empty: " + variant["root"])
    root.location = Vector((0.0, 0.0, 0.0))
    root.name = variant["slug"]

    # The fine procedural nap is presentation-only and is intentionally omitted.
    children = descendant_objects(root)
    for obj in list(children):
        if obj.name.startswith("Moss nap"):
            bpy.data.objects.remove(obj, do_unlink=True)

    stone = bpy.data.objects.get(variant["stone"])
    moss = bpy.data.objects.get(variant["moss"])
    if stone is None or moss is None:
        raise RuntimeError("Missing stone or moss mesh for " + variant["slug"])
    say("Baking " + variant["slug"])
    stone_tris = bake_surface(stone, variant["stone_ratio"], variant["slug"] + " Stone", 0.80)
    moss_tris = bake_surface(moss, variant["moss_ratio"], variant["slug"] + " Moss", 0.96)

    # Convert authored Bezier stems to triangles so they survive glTF export.
    curves = [obj for obj in descendant_objects(root) if obj.type == "CURVE"]
    for curve in curves:
        set_active(curve)
        bpy.ops.object.convert(target="MESH")

    objects = [root] + descendant_objects(root)
    for obj in objects:
        obj.select_set(False)
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = root

    os.makedirs(OUTPUT_DIR, exist_ok=True)
    filepath = os.path.join(OUTPUT_DIR, variant["slug"] + ".glb")
    bpy.ops.export_scene.gltf(
        filepath=filepath,
        export_format="GLB",
        use_selection=True,
        export_apply=True,
        export_yup=True,
        export_cameras=False,
        export_lights=False,
        export_animations=False,
        export_materials="EXPORT",
        export_image_format="AUTO",
        export_normals=True,
        export_texcoords=True,
        export_vertex_color="NONE",
        export_tangents=False,
    )

    total_triangles = 0
    for obj in descendant_objects(root):
        if obj.type == "MESH":
            total_triangles += sum(len(poly.vertices) - 2 for poly in obj.data.polygons)
    say("Wrote {} ({} total triangles; stone {}, moss {})".format(
        filepath, total_triangles, stone_tris, moss_tris
    ))


def main():
    os.makedirs(OUTPUT_DIR, exist_ok=True)
    bpy.context.scene.render.engine = "CYCLES"
    bpy.context.scene.cycles.device = "CPU"
    bpy.context.scene.cycles.samples = 1
    bpy.context.scene.render.resolution_percentage = 100
    bpy.context.scene.render.image_settings.file_format = "PNG"
    bpy.context.scene.render.bake.target = "IMAGE_TEXTURES"
    for variant in VARIANTS:
        export_variant(variant)
    say("Completed all three Godot GLBs")


if __name__ == "__main__":
    main()
