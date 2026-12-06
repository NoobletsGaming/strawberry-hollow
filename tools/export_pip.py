"""Re-export the shared Pip fairy rig from ../source-art/resources/characters/pip/PipFairy.blend.

Run from the repository root with the project's verified Blender build:
blender --background ../source-art/resources/characters/pip/PipFairy.blend --python tools/export_pip.py -- --output /tmp/pip.glb
"""
import argparse
from pathlib import Path
import sys

import bpy

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--output", required=True, type=Path)
args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
output = args.output.resolve()
output.parent.mkdir(parents=True, exist_ok=True)
armature = bpy.data.objects["Armature_Pip"]
mesh = bpy.data.objects["SKM_PipFairy"]

# Preserve the centimeter-authored source. Godot applies the 0.01 conversion
# once on the visual child in fairy_visual.tscn.
bpy.ops.object.select_all(action="DESELECT")
armature.select_set(True)
mesh.select_set(True)
bpy.context.view_layer.objects.active = armature
result = bpy.ops.export_scene.gltf(
    filepath=str(output),
    export_format="GLB",
    use_selection=True,
    export_yup=True,
    export_apply=False,
    export_skins=True,
    export_animations=True,
    export_animation_mode="ACTIONS",
    export_nla_strips=False,
    export_force_sampling=True,
    export_frame_range=True,
    export_optimize_animation_size=False,
    export_cameras=False,
    export_lights=False,
    export_materials="EXPORT",
)
if "FINISHED" not in result or not output.is_file():
    raise RuntimeError(f"Pip export failed: {result}")
print(f"Exported {output} ({output.stat().st_size} bytes)")
