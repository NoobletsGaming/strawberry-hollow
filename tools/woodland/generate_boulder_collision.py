"""Build reusable static collision surfaces for the approved Moss Boulders.

Run from the project root with Blender 5.3:

    blender -b --python tools/woodland/generate_boulder_collision.py -- --asset-dir /tmp/moss-boulders --output-dir /tmp/boulder-collision

The meshes are read from their approved GLBs. Only the stone and raised-moss
mesh nodes are unioned; decorative shoots are not included. Blender voxel
remeshing makes one closed surface, then light smoothing and decimation keep
the collision detailed enough for small-foot contacts without retaining the
render mesh's triangle count.
"""

import json
import argparse
import sys
import os
import tempfile

import bpy
import bmesh
from mathutils import Vector


parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--asset-dir", required=True)
parser.add_argument("--output-dir", required=True)
options = parser.parse_args(sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else [])
ASSET_DIR = os.path.abspath(options.asset_dir)
OUTPUT_DIR = os.path.abspath(options.output_dir)
REPORT_DIR = os.path.join(OUTPUT_DIR, "reports")
VOXEL_SIZE = 0.018
SMOOTH_FACTOR = 0.42
SMOOTH_ITERATIONS = 2
TARGET_TRIANGLES = 4800
VARIANTS = ("creek_skimmer", "olive_cushion", "bank_boulder")


def say(message):
    print("[boulder-collision] " + str(message), flush=True)


def make_source_mesh(slug):
    """Import one GLB and build a union-input mesh in root-local Blender space."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    filepath = os.path.join(ASSET_DIR, slug + ".glb")
    if not os.path.isfile(filepath):
        raise RuntimeError("Missing approved GLB: " + filepath)
    bpy.ops.import_scene.gltf(filepath=filepath)

    root = next((obj for obj in bpy.context.scene.objects
                 if obj.name == slug and obj.parent is None), None)
    if root is None:
        roots = [obj for obj in bpy.context.scene.objects if obj.parent is None]
        if len(roots) != 1:
            raise RuntimeError("Expected one imported root for {}: {}".format(
                slug, [obj.name for obj in roots]))
        root = roots[0]

    source_objects = [obj for obj in bpy.context.scene.objects
                      if obj.type == "MESH"
                      and ("Boulder_MossMesh" in obj.data.name
                           or "Boulder_StoneMesh" in obj.data.name)]
    if len(source_objects) != 2:
        raise RuntimeError("Expected separate stone and moss meshes for {}: {}".format(
            slug, [(obj.name, obj.data.name) for obj in source_objects]))
    if not any("Moss" in mat.name for obj in source_objects for mat in obj.data.materials if mat):
        raise RuntimeError("Could not identify moss material for " + slug)
    if not any("Stone" in mat.name for obj in source_objects for mat in obj.data.materials if mat):
        raise RuntimeError("Could not identify stone material for " + slug)

    root_inverse = root.matrix_world.inverted_safe()
    depsgraph = bpy.context.evaluated_depsgraph_get()
    vertices = []
    faces = []
    source_bounds = {}
    moss_material_names = set()
    for obj in source_objects:
        evaluated = obj.evaluated_get(depsgraph)
        mesh = evaluated.to_mesh()
        transform = root_inverse @ obj.matrix_world
        start = len(vertices)
        for vertex in mesh.vertices:
            point = transform @ vertex.co
            vertices.append((point.x, point.y, point.z))
        for polygon in mesh.polygons:
            faces.append(tuple(start + index for index in polygon.vertices))

        label = "moss" if "Moss" in obj.data.name else "stone"
        points = [transform @ vertex.co for vertex in mesh.vertices]
        source_bounds[label] = {
            "min_blender_z_up": [min(point[i] for point in points) for i in range(3)],
            "max_blender_z_up": [max(point[i] for point in points) for i in range(3)],
        }
        if label == "moss":
            moss_material_names.update(mat.name for mat in obj.data.materials if mat)
        evaluated.to_mesh_clear()

    mesh_data = bpy.data.meshes.new(slug + "_collision_source")
    mesh_data.from_pydata(vertices, [], faces)
    mesh_data.update()
    source_obj = bpy.data.objects.new(slug + "_collision", mesh_data)
    bpy.context.collection.objects.link(source_obj)
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = source_obj
    source_obj.select_set(True)
    return source_obj, source_bounds, sorted(moss_material_names)


def triangulate_and_recalculate(mesh):
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.triangulate(bm, faces=list(bm.faces))
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()


def remesh_collision(obj):
    obj.data.remesh_voxel_size = VOXEL_SIZE
    obj.data.remesh_voxel_adaptivity = 0.0
    obj.data.use_remesh_fix_poles = True
    obj.data.use_remesh_preserve_volume = True
    bpy.ops.object.voxel_remesh()

    smooth = obj.modifiers.new("Collision surface smoothing", "SMOOTH")
    smooth.factor = SMOOTH_FACTOR
    smooth.iterations = SMOOTH_ITERATIONS
    bpy.ops.object.modifier_apply(modifier=smooth.name)

    current_triangles = sum(len(poly.vertices) - 2 for poly in obj.data.polygons)
    if current_triangles > TARGET_TRIANGLES:
        decimate = obj.modifiers.new("Collision triangle budget", "DECIMATE")
        decimate.decimate_type = "COLLAPSE"
        decimate.ratio = TARGET_TRIANGLES / current_triangles
        decimate.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=decimate.name)

    triangulate_and_recalculate(obj.data)
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    non_manifold = sum(1 for edge in bm.edges if not edge.is_manifold)
    unvisited = set(bm.verts)
    component_sizes = []
    while unvisited:
        stack = [unvisited.pop()]
        size = 0
        while stack:
            vertex = stack.pop()
            size += 1
            for edge in vertex.link_edges:
                neighbor = edge.other_vert(vertex)
                if neighbor in unvisited:
                    unvisited.remove(neighbor)
                    stack.append(neighbor)
        component_sizes.append(size)
    component_sizes.sort(reverse=True)
    signed_volume = bm.calc_volume(signed=True)
    bm.free()
    if non_manifold:
        raise RuntimeError("{} collision has {} non-manifold edges after voxel remesh".format(
            obj.name, non_manifold))
    return (current_triangles,
            sum(len(poly.vertices) - 2 for poly in obj.data.polygons),
            len(component_sizes), component_sizes, signed_volume)


def godot_point(point):
    """Convert Blender's imported Z-up coordinates to the GLB/Godot Y-up frame."""
    return Vector((point.x, point.z, -point.y))


def bounds(points):
    return {
        "min": [min(point[i] for point in points) for i in range(3)],
        "max": [max(point[i] for point in points) for i in range(3)],
    }


def write_resource(slug, obj):
    """Write a local-coordinate ConcavePolygonShape3D as a native Godot resource."""
    mesh = obj.data
    mesh.calc_loop_triangles()
    points_blender = [obj.matrix_world @ vertex.co for vertex in mesh.vertices]
    if not points_blender:
        raise RuntimeError("Empty collision mesh for " + slug)

    # Match the visual's authored ground plane. Voxel alignment can move a flat
    # base by at most half a voxel; apply just that small local correction.
    source_min_z = min((obj.matrix_world @ vertex.co).z for vertex in mesh.vertices)
    shift_z = -source_min_z
    godot_vertices = [godot_point(Vector((point.x, point.y, point.z + shift_z)))
                      for point in points_blender]

    triangle_points = []
    for triangle in mesh.loop_triangles:
        for index in triangle.vertices:
            point = obj.matrix_world @ mesh.vertices[index].co
            point.z += shift_z
            triangle_points.append(godot_point(point))
    if len(triangle_points) % 3:
        raise RuntimeError("Triangle soup vertex count is not divisible by 3 for " + slug)

    local_bounds = bounds(godot_vertices)
    # Match Godot's PackedVector3Array textual format with stable decimal
    # precision. The resource is intentionally unscaled and root-local.
    flat = []
    for point in triangle_points:
        flat.extend("{:.6f}".format(float(component)) for component in point)
    data = ", ".join(flat)
    path = os.path.join(OUTPUT_DIR, slug + "_collision.tres")
    with open(path, "w", encoding="utf-8", newline="\n") as resource:
        resource.write("[gd_resource type=\"ConcavePolygonShape3D\" format=3]\n\n")
        resource.write("[resource]\n")
        resource.write("resource_name = \"{}_collision\"\n".format(slug))
        resource.write("backface_collision = true\n")
        resource.write("data = PackedVector3Array({})\n".format(data))
    return path, local_bounds, len(mesh.loop_triangles)


def export_variant(slug):
    obj, source_bounds, moss_material_names = make_source_mesh(slug)
    say("{}: imported only raised moss + stone; moss material {}".format(
        slug, moss_material_names))
    initial_triangles, final_triangles, components, component_sizes, signed_volume = remesh_collision(obj)
    path, godot_bounds, triangle_count = write_resource(slug, obj)
    report = {
        "resource": "res://assets/environment/woodland/boulder_variants/collision/{}_collision.tres".format(slug),
        "source": "res://assets/environment/woodland/boulder_variants/{}.glb".format(slug),
        "coordinates": "GLB/Godot root-local meters; Y up; root at origin; match visual transform",
        "shape": "ConcavePolygonShape3D, closed stone+moss union; shoots/fibers omitted",
        "bounds_godot_local": godot_bounds,
        "source_mesh_bounds_blender_z_up": source_bounds,
        "triangles": triangle_count,
        "vertices": triangle_count * 3,
        "closed_surface_components": components,
        "largest_component_vertices": component_sizes[:8],
        "signed_volume_m3": signed_volume,
        "moss_materials": moss_material_names,
        "voxel_size_m": VOXEL_SIZE,
        "smooth_factor": SMOOTH_FACTOR,
        "smooth_iterations": SMOOTH_ITERATIONS,
    }
    report_path = os.path.join(REPORT_DIR, slug + "_collision.json")
    with open(report_path, "w", encoding="utf-8", newline="\n") as output:
        json.dump(report, output, indent=2)
        output.write("\n")
    say("{}: {} -> {} triangles; {} closed component(s), signed volume {:.4f} m^3; bounds {} to {}; wrote {}".format(
        slug, initial_triangles, final_triangles, components, signed_volume,
        godot_bounds["min"], godot_bounds["max"], path))
    bpy.data.objects.remove(obj, do_unlink=True)


def main():
    os.makedirs(OUTPUT_DIR, exist_ok=True)
    os.makedirs(REPORT_DIR, exist_ok=True)
    for slug in VARIANTS:
        export_variant(slug)
    say("completed {} fitted static collision resources".format(len(VARIANTS)))


if __name__ == "__main__":
    main()
