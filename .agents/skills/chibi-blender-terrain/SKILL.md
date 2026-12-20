---
name: chibi-blender-terrain
description: Author or review Chibi terrain materials, rocks, roots, cliffs, and surface bakes from Blender for Terrain3D.
---

# Chibi Blender terrain

- Start with the shared [art direction](../../../docs/art-direction/README.md) and [terrain guide](../../../docs/art-direction/terrain.md). For Blender export and Godot handoff, read [Blender-to-Godot](../../../docs/references/blender-to-godot.md).
- Read the [First Steps Terrain3D guide](../../../features/terrain/woodland/README.md) before painting. Use Terrain3D for level sculpting, paint, and collision. Use Blender for reusable rocks, roots, cliffs, and tileable surface sources or bakes.
- For an independent level, copy the starter scene and its complete region directory. Point `data_directory` to the copy before opening it and keep the regions with that level. Preserve the five shared texture IDs. Use the editor brushes for authored paint and height edits so those edits use Terrain3D’s undo history and region saves.
- Preserve the packed albedo/height and normal/roughness channel layout. DirectX source normals need green-channel conversion to OpenGL orientation. Check the `.import` settings against the [woodland terrain material](../../../features/terrain/woodland/woodland_terrain_material.tres) and the [terrain texture packer](../../../tools/pack_woodland_terrain_textures.gd).
- For a reusable prop, keep the Blender origin at its ground contact, record its authored dimensions and export axes, and keep placement geometry separate from render-only detail where gameplay collision needs a stable shape. Record the source collection, material and texture inputs, export settings, triangles, and materials. Use the [moss boulder source](https://github.com/NoobletsGaming/source-art/blob/main/resources/environment/woodland/moss_variants/MossBoulder-Variations.blend) and its [export script](../../../tools/woodland/export_boulder_variants.py) when testing this pipeline.
- Keep editor placement and runtime collision checks distinct. The starter scene uses Terrain3D `Full / Editor` collision (mode 4), which supports editor placement and warns when loaded for a release. In a disposable gameplay copy, use `Full / Game` (mode 3) and verify a physics ray hit on the terrain.
- Verify terrain transitions over a region edge, route readability, collision, and any connected procedural preview. For Interactive Meadow, check paint and erase, undo and redo, save and reopen, and moving a moss blocker. Compare equivalent close and gameplay views with the current Forward Mobile baseline. Record viewport size, renderer, region count, paint density, mesh and material counts, memory estimate, and draw or overdraw cost. Keep desktop simulation and physical-device results distinct.
- Keep experiments in a copied project or disposable scene and data directory. Follow [world authoring](../../../docs/references/world-authoring-and-editor.md) for level ownership, Designer placement, and direct scene authoring.

For Act I, follow the [production guide](../../../docs/references/act-i-production.md) before changing a landmark. Preserve the root, ribbon and sigil anchors across the survey and landing frames. The layout and camera marks remain trials. Verify the shared grip, release and sole contact in motion.
