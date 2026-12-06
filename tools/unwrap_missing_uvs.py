"""Generate UV maps for Blender export meshes that lack authored UVs."""

import bpy


def unwrap_missing_uvs(parts):
    for obj in parts:
        if obj.type != "MESH" or obj.data.uv_layers:
            continue
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.mode_set(mode="EDIT")
        try:
            bpy.ops.mesh.select_all(action="SELECT")
            result = bpy.ops.uv.smart_project(island_margin=0.02)
        finally:
            bpy.ops.object.mode_set(mode="OBJECT")
        if "FINISHED" not in result or not obj.data.uv_layers:
            raise RuntimeError(f"Failed to unwrap {obj.name}")
