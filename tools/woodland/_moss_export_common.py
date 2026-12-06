"""Shared Blender operations for the woodland variant exporters."""

import math

import bpy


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


def select_export_hierarchy(root):
    objects = [root] + descendant_objects(root)
    for obj in objects:
        obj.select_set(False)
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = root


def configure_bake(scene, margin, cage_extrusion, max_ray_distance):
    bake = scene.render.bake
    bake.use_clear = True
    bake.margin = margin
    bake.use_selected_to_active = True
    bake.cage_extrusion = cage_extrusion
    bake.max_ray_distance = max_ray_distance
    bake.use_pass_color = True
    bake.use_pass_direct = False
    bake.use_pass_indirect = False


def export_glb(filepath):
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
