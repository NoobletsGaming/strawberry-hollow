---
name: chibi-blender-creatures
description: Model, rig, animate, or export Chibi fairies, insects, and other creatures from Blender into Godot.
---

# Chibi Blender creatures

- Read the [creature art direction](../../../docs/art-direction/creatures.md) and [shared Blender-to-Godot handoff](../../../docs/references/blender-to-godot.md). Use Pip for fairy proportions and rigging. Use species-specific silhouette and movement references for insects and spiders.
- Inspect the editable source, linked libraries, images, scene units, object names, origin, forward axis, skeleton, and intended actions before exporting. Keep source data intact during a disposable trial, and record the Blender build and selected objects.
- Export only the intended rigged creature. Include its armature, skinned mesh, materials, and named action clips. Check the GLB structure and dependencies before importing it into the project's Godot version and Mobile renderer.
- Verify the imported root and posed bounds beside Chibi. Play each intended clip at more than one time, check wing and limb motion and ground or water clearance, and confirm the actor root uses meters. For Pip, export at the authored centimeter scale and apply `0.01` once to a Godot visual child that contains the mesh and rig.
- Check a close view, gameplay distance, and a small repeated group. Record mesh triangles, material surfaces, images and texture sizes, skeleton and animation counts, renderer, viewport, and capture paths. Use physical-device measurements to set device budgets.
- Keep creature behavior and activity rules in their gameplay or actor-state owners. When changing runtime animation transitions or reactions, also use [chibi-actor-state-machines](../chibi-actor-state-machines/SKILL.md).
