"""Export the three approved Moss Mound forms as compact Godot GLBs.

Run from the project root with Blender 5.3:
  blender -b ../source-art/resources/environment/woodland/moss_variants/MossMound-Variations.blend \
    --python tools/woodland/export_mound_variants.py -- --output-dir /tmp/moss-mounds

The editable source remains untouched. Each sculpt is reduced to about 12k
triangles, then receives embedded color and tangent-space normal maps baked
from the dense source surface.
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
TARGET_TRIANGLES = 12000
VARIANTS = [
    {"root": "01 Trail Cushion", "mesh": "01 Trail Cushion mesh", "slug": "trail_cushion"},
    {"root": "02 Olive Cushion", "mesh": "02 Olive Cushion mesh", "slug": "olive_cushion"},
    {"root": "03 Creek Bank Mat", "mesh": "03 Creek Bank Mat mesh", "slug": "creek_bank_mat"},
]


def say(message):
    print("[mound-export] " + str(message), flush=True)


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


def make_baked_material(name, color_image, normal_image):
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    nodes = material.node_tree.nodes
    nodes.clear()
    output = nodes.new("ShaderNodeOutputMaterial")
    shader = nodes.new("ShaderNodeBsdfPrincipled")
    shader.inputs["Roughness"].default_value = 0.98
    color_texture = nodes.new("ShaderNodeTexImage")
    color_texture.name = name + " Color Texture"
    color_texture.image = color_image
    color_texture.interpolation = "Linear"
    normal_texture = nodes.new("ShaderNodeTexImage")
    normal_texture.name = name + " Normal Texture"
    normal_texture.image = normal_image
    normal_texture.interpolation = "Linear"
    normal_map = nodes.new("ShaderNodeNormalMap")
    normal_map.space = "TANGENT"
    material.node_tree.links.new(color_texture.outputs["Color"], shader.inputs["Base Color"])
    material.node_tree.links.new(normal_texture.outputs["Color"], normal_map.inputs["Color"])
    material.node_tree.links.new(normal_map.outputs["Normal"], shader.inputs["Normal"])
    material.node_tree.links.new(shader.outputs["BSDF"], output.inputs["Surface"])
    return material


def add_bake_target(material, image, name):
    target = material.copy()
    target.name = name + " Bake Target"
    nodes = target.node_tree.nodes
    for node in nodes:
        node.select = False
    image_node = nodes.new("ShaderNodeTexImage")
    image_node.name = name + " Bake Image"
    image_node.image = image
    image_node.select = True
    nodes.active = image_node
    return target


def new_bake_image(name, colorspace):
    image = bpy.data.images.new(
        name,
        width=BAKE_RESOLUTION,
        height=BAKE_RESOLUTION,
        alpha=False,
        float_buffer=False,
    )
    image.file_format = "PNG"
    image.colorspace_settings.name = colorspace
    return image


def bake_surface(source, baked_material_name):
    """Reduce one dense sculpt and bake its material and surface detail."""
    original_triangles = sum(len(poly.vertices) - 2 for poly in source.data.polygons)
    low = source.copy()
    low.data = source.data.copy()
    low.name = source.name + "_export_low"
    bpy.context.collection.objects.link(low)
    low.matrix_world = source.matrix_world.copy()

    modifier = low.modifiers.new("Godot triangle budget", "DECIMATE")
    modifier.decimate_type = "COLLAPSE"
    modifier.ratio = min(1.0, TARGET_TRIANGLES / max(1, original_triangles))
    set_active(low)
    bpy.ops.object.modifier_apply(modifier=modifier.name)
    smart_uv(low)

    color_image = new_bake_image(baked_material_name + " Color", "sRGB")
    normal_image = new_bake_image(baked_material_name + " Normal", "Non-Color")

    for index, source_material in enumerate(list(low.data.materials)):
        low.data.materials[index] = add_bake_target(
            source_material, color_image, baked_material_name + " Color"
        )

    scene = bpy.context.scene
    scene.render.bake.use_clear = True
    scene.render.bake.margin = BAKE_MARGIN
    scene.render.bake.use_selected_to_active = True
    scene.render.bake.cage_extrusion = 0.08
    scene.render.bake.max_ray_distance = 0.20
    scene.render.bake.use_pass_color = True
    scene.render.bake.use_pass_direct = False
    scene.render.bake.use_pass_indirect = False

    set_active(low)
    source.select_set(True)
    bpy.ops.object.bake(type="DIFFUSE")
    color_image.update()
    color_image.pack()

    for material in low.data.materials:
        # The normal pass needs its own active image node on each bake material.
        for node in material.node_tree.nodes:
            node.select = False
        normal_node = material.node_tree.nodes.new("ShaderNodeTexImage")
        normal_node.name = baked_material_name + " Normal Bake Image"
        normal_node.image = normal_image
        normal_node.select = True
        material.node_tree.nodes.active = normal_node

    scene.render.bake.normal_space = "TANGENT"
    set_active(low)
    source.select_set(True)
    bpy.ops.object.bake(type="NORMAL")
    normal_image.update()
    normal_image.pack()

    baked_material = make_baked_material(baked_material_name, color_image, normal_image)
    low.data.materials.clear()
    low.data.materials.append(baked_material)

    final_triangles = sum(len(poly.vertices) - 2 for poly in low.data.polygons)
    say("{}: {} -> {} triangles; baked {}x{} color and tangent normal".format(
        source.name, original_triangles, final_triangles,
        BAKE_RESOLUTION, BAKE_RESOLUTION,
    ))

    # Replace the in-memory source object; the source .blend is never saved.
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
    source = bpy.data.objects.get(variant["mesh"])
    if root is None or source is None:
        raise RuntimeError("Missing source root or mesh for " + variant["slug"])

    # Roots occupy a review lineup in Blender; assets must each start at origin.
    root.location = Vector((0.0, 0.0, 0.0))
    root.name = variant["slug"]
    source.name = variant["slug"] + "_mesh"
    say("Baking " + variant["slug"])
    bake_surface(source, variant["slug"] + " Moss")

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

    total_triangles = sum(
        sum(len(poly.vertices) - 2 for poly in obj.data.polygons)
        for obj in descendant_objects(root)
        if obj.type == "MESH"
    )
    say("Wrote {} ({} total triangles)".format(filepath, total_triangles))
    return total_triangles


def main():
    os.makedirs(OUTPUT_DIR, exist_ok=True)
    bpy.context.scene.render.engine = "CYCLES"
    bpy.context.scene.cycles.device = "CPU"
    bpy.context.scene.cycles.samples = 1
    bpy.context.scene.render.resolution_percentage = 100
    bpy.context.scene.render.image_settings.file_format = "PNG"
    bpy.context.scene.render.bake.target = "IMAGE_TEXTURES"
    totals = [export_variant(variant) for variant in VARIANTS]
    say("Completed three Moss Mound GLBs: {} total triangles".format(sum(totals)))


if __name__ == "__main__":
    main()
