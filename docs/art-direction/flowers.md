# First Steps flowers

This guide applies the shared rules in [Art direction](README.md) to flowers and plant clusters. Use it when authoring a species, making a plant variant, or comparing authored blooms with terrain-generated scatter.

## References

| Reference | Use |
| --- | --- |
| [First Steps flower palette](https://github.com/NoobletsGaming/source-art/blob/main/docs/images/flower-palette.jpg) | Primary style anchor for species color, silhouettes, and how flowers sit against the valley ground. |
| [Bellflower fold close-up](https://github.com/NoobletsGaming/source-art/blob/main/docs/images/bellflower_folds_detail.jpg) | Reference for the five-lobed petal edge and its pale inner lining. Use Chibi and the valley placements for scale. |
| [Valley Flora source](https://github.com/NoobletsGaming/source-art/blob/main/resources/environment/woodland/valley_flora/ValleyFlora.blend) and [Valley Understory source](https://github.com/NoobletsGaming/source-art/blob/main/resources/environment/woodland/understory/Valley_Understory.blend) | Editable species, material, and ground-cover context. Inspect the target object and its dependencies before editing. |
| [Arching bellflower FBX](https://github.com/NoobletsGaming/source-art/blob/main/resources/environment/woodland/valley_flora/SM_Crossing_ArchingBellflowers.fbx) and [current imported scene](../../assets/environment/woodland/valley_flora/crossing_arching_bellflowers.glb) | Exact source and runtime candidate for the hand-placed pilot. |
| [Valley bellflowers](../../assets/environment/woodland/valley_flora/valley_bellflowers.glb) and [Interactive Meadow](../../features/vegetation/interactive_meadow/interactive_meadow.gd) | Current repeated meadow treatment to compare with a larger authored cluster. |

Use the palette for the broad First Steps look. Use each species’ source and placed examples to judge its proportions and material choices.

## Visual target

- Give each species an identifiable outline through its flower head, stem path, and leaf profile. Bellflowers should read as nodding bells on a curved stem, even when their folds are too small to resolve at play distance.
- Use the pale lining and petal folds as close-view detail. At normal gameplay distance, keep the bloom readable through silhouette and a clear lavender-to-leaf color break.
- Keep the hand-placed cluster expressive and easy to pick out. Use lower, smaller flowers in terrain scatter, with spacing and variation that leave ground visible.
- Compare flowers against meadow grass, warm path, creek earth, and mossy stone. Preserve the path edge, bank, footholds, and the player's route in neutral daylight and grey or low-light previews.

## Blender and material handoff

Use meters and the project exporter, which converts Blender’s Z-up coordinates to Godot’s Y-up. Put the placement origin at the stem or root contact and keep the exported root transform at identity where possible. Check the lowest visible vertices against that origin for ground contact. Keep sufficient local height above the origin for the foliage shader to bend the upper plant while the root stays anchored.

For the arching bellflower pilot, Blender 5.3.0 imports the source FBX as one mesh at `(0, 0, 0)` with UVMap and the `Stem`, `Lavender`, `Lining`, `Pollen`, and `Leaf` material slots. It measures about 1.273 m wide, 0.812 m high, and 0.396 m deep in Godot axes, with its low point about 1.6 cm below the origin. The mesh has 19,144 triangles. The current exporter reproduces the checked-in GLB byte for byte.

The exporter reads the arching cluster from `SM_Crossing_ArchingBellflowers.fbx`. The manifest’s `editable_source` field points to `ValleyFlora.blend`, which contains regular Valley Bellflowers, a Leaf Shrub, and a Strawberry. Use the FBX as the verified input for this cluster and record the source mismatch in the handoff.

Keep the existing woodland material path intact:

- The [woodland manifest](../../assets/environment/woodland/manifest.json) maps imported material slots to `source_slot` recipes and named texture maps.
- [The post-import script](../../assets/environment/woodland/import_woodland.gd) creates the Godot materials from those recipes. The arching cluster’s `Lavender` slot uses `T_Bellflower_PetalFolds` as albedo. Regular Valley Bellflowers use the OpenGL-oriented `T_ValleyFlora_N` normal map. Keep each map attached to its manifest recipe.
- [The foliage shader](../../assets/environment/woodland/foliage.gdshader) supplies two-sided leaf and petal shading plus root-anchored wind. Keep the root low in local Y and confirm the wind bends the bloom without visibly lifting the contact point.
- Run [the woodland exporter](../../tools/export_woodland_assets.py) with the exact Blender build recorded in the handoff. Use `--output-root` for disposable exports. For an asset-specific material edit, update that source or its manifest entry, then inspect Valley Flora scenes that share the material inputs.

## Current comparison baseline

In the saved First Steps meadow patch, Godot 4.7.2 instantiates nine `valley_bellflowers.glb` scenes at scale `0.42`. Each has one surface and 36,814 triangles, for 331,326 flower triangles total. The patch also has 466 grass MultiMesh instances. One hand-placed arching cluster has 19,144 triangles across five surfaces. The initial meadow refresh took 0.631 ms of CPU time in the headless pilot. Use these counts and the existing paint patch to reproduce the workload when comparing flower variants.

## Godot review

Use the Designer catalog in a local authored world or instance the plant's shared scene directly in a level scene, following [the world-authoring guide](../references/world-authoring-and-editor.md). Compare one arching cluster beside Chibi with the repeated Interactive Meadow flowers. The current meadow uses `valley_bellflowers.glb` at `0.42` scale and spaces candidate roots at about `1.15 m`. Record the actual count generated from the reviewed paint patch.

Verify the imported resource path, root contact on sloped ground, scale beside Chibi, yaw, and save/reopen through Designer Mode or the Godot scene editor, depending on the authored destination. Compare equivalent close, gameplay-distance, and landscape-touch views in Forward Mobile. Check stem contact and silhouette with wind, then repeat the in-level view in grey or low light. Record flower and grass counts, triangles, surfaces, materials, texture memory, and a repeatable frame or refresh measurement. Set budgets using the representative scene and its Forward Mobile baseline.

Useful existing checks are [the Designer placement catalog test](../../tests/test_designer_placement_catalog.gd), [the shared vegetation response test](../../tests/test_shared_vegetation_response.gd), and [the Interactive Meadow paint test](../../tests/test_interactive_meadow_paint.gd). Keep scratch outputs outside the shared runtime tree until the review selects a direction.

For Act I, use the approved flowering tree and clover references in the [production guide](../references/act-i-production.md). The First Steps measurements above describe the pilot workload. Check the actual source and scene before reusing those settings.
