---
name: chibi-blender-flowers
description: Author or review Chibi flowers, plant variants, foliage exports, or meadow scatter in Blender and Godot.
---

# Chibi Blender flowers

Use this skill for a flower or plant asset that should fit the First Steps style and survive the Blender-to-Godot workflow.

Read the [shared art rules](../../../docs/art-direction/README.md), the [flower direction and source notes](../../../docs/art-direction/flowers.md), and the [Blender-to-Godot handoff](../../../docs/references/blender-to-godot.md). For Terrain3D paint, Designer placement, direct scene authoring, or editor previews, also read [World Authoring and Editor Previews](../../../docs/references/world-authoring-and-editor.md).

## Workflow

- Identify the exact editable source, export input, textures, and runtime scene. Confirm the target mesh is in the claimed `.blend`. The arching bellflower exporter reads `SM_Crossing_ArchingBellflowers.fbx`. The manifest’s editable Blender file contains the regular Valley Flora objects.
- Preserve the intended species outline and contact point. Use the plant root as the placement origin, convert to Godot Y-up through the project exporter, and keep enough local height for the foliage shader to anchor wind near the ground.
- Preserve the source slot names, manifest recipes, texture references, normal orientation, UVs, and two-sided foliage settings. Make material changes through the source or its owning post-import recipe.
- Use `tools/export_woodland_assets.py` with the Blender build recorded in the handoff. Direct first passes to a disposable `--output-root`. Keep generated GLBs and import companions in the asset's owning runtime library only after the source and review are settled.
- In Godot, load the actual imported PackedScene through its Designer card or instance it directly in a level scene. Verify orientation, scale, root contact, material slots, wind, and save/reopen. Compare a hand-placed cluster with the repeated meadow treatment at close, Chibi, and gameplay scale.
- For a representative patch, record plant and grass counts, triangles, surfaces, materials, texture memory, and a repeatable frame or preview-refresh cost. Use the same workload and a current Forward Mobile baseline to set scene budgets.
- Hand off the `.blend` or precise source input, dependency textures, Blender and Godot builds, export command, GLB/resource path, Designer card or authored-scene path, matched review views, measurements, and unresolved source or material issues.

Use the level and editor workflows for terrain ownership and instance placement.

For Act I, follow the [production guide](../../../docs/references/act-i-production.md). Use the approved clover and flowering tree references at their specified scene scales. Check silhouettes from Chibi’s camera and ground contact before applying the First Steps pilot’s species or scatter settings. The woodland exporter documents Blender 5.3. Record the actual build and compare scratch output with the current manifest before replacing any library.
