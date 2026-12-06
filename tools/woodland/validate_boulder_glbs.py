"""Quick Blender-side check for the generated boulder GLBs."""

import argparse
import sys
import os

import bpy
from mathutils import Vector


parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--asset-dir", required=True)
options = parser.parse_args(sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else [])
OUTPUT_DIR = os.path.abspath(options.asset_dir)

for slug in ("creek_skimmer", "olive_cushion", "bank_boulder"):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    filepath = os.path.join(OUTPUT_DIR, slug + ".glb")
    bpy.ops.import_scene.gltf(filepath=filepath)
    meshes = [obj for obj in bpy.context.scene.objects if obj.type == "MESH"]
    triangles = sum(
        sum(len(poly.vertices) - 2 for poly in obj.data.polygons)
        for obj in meshes
    )
    corners = [
        obj.matrix_world @ Vector(corner)
        for obj in meshes
        for corner in obj.bound_box
    ]
    minimum = tuple(round(min(point[axis] for point in corners), 4) for axis in range(3))
    maximum = tuple(round(max(point[axis] for point in corners), 4) for axis in range(3))
    roots = [obj for obj in bpy.context.scene.objects if obj.parent is None]
    print("[boulder-validate]", slug,
          "triangles=", triangles,
          "meshes=", len(meshes),
          "bounds=", minimum, maximum,
          "roots=", [(obj.name, tuple(round(v, 4) for v in obj.location)) for obj in roots],
          "images=", [(image.name, tuple(image.size[:]), image.channels) for image in bpy.data.images])

    for image in bpy.data.images:
        pixels = image.pixels
        pixel_count = image.size[0] * image.size[1]
        stride = max(1, pixel_count // 1000)
        samples = [
            tuple(round(pixels[index * 4 + channel], 3) for channel in range(3))
            for index in range(0, pixel_count, stride)
        ]
        ranges = tuple(
            (round(min(pixel[channel] for pixel in samples), 3),
             round(max(pixel[channel] for pixel in samples), 3))
            for channel in range(3)
        )
        print("  [texture]", image.name, "sampled_rgb_ranges=", ranges,
              "unique_samples=", len(set(samples)))
