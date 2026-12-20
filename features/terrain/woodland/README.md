# Woodland Terrain3D

Open [the swatch preview](terrain_swatches_preview.tscn) to inspect the starter terrain.

## Starting another independent level

Treat `woodland_terrain_starter.tscn` and `designer_starter_data/` as a template pair. Do not paint into the template directly. Before editing terrain for a new level:

1. Copy `woodland_terrain_starter.tscn` into the new level's terrain folder and rename the copy for that level.
2. Copy the entire `designer_starter_data/` directory, including all region `.res` files, into the same folder. Give the copy a level-specific name such as `creekside_data/`.
3. Open the copied terrain scene as text or in the Inspector and change `data_directory` to the copied folder's full `res://` path (for example, `res://levels/creekside/terrain/creekside_data`) before opening it for painting. Confirm that it points to the new folder, not `designer_starter_data/`.
4. Add the copied terrain scene to the new level and paint only that copy. Keep its `assets` and `material` references pointed at `woodland_terrain_assets.tres` and `woodland_terrain_material.tres` for the shared palette.

Duplicate the assets or material resources only when the level needs its own texture slots or shader settings. If you do, update the copied scene's resource paths and leave the shared palette unchanged. Each level should have its own copied region directory so edits cannot alter the reusable template or another level.

## Paint slots

Terrain3D asset IDs are stable and ordered left to right in the preview:

| ID | Name | Woodland source |
| --- | --- | --- |
| 0 | Meadow Grass | Moss Ground 01 |
| 1 | Warm Path | Woodland Path |
| 2 | Creek Earth | Valley Earth |
| 3 | Mossy Stone | Valley Moss |
| 4 | Interactive Meadow | Moss Ground 01 |

The source maps are packed into `materials/*_albedo_height.png` and `materials/*_normal_roughness.png` for Terrain3D. DirectX normal maps are converted to OpenGL green-channel orientation. Texture import companions should keep VRAM compression enabled, normal-map processing disabled, and mipmaps enabled because Terrain3D samples the packed normal and roughness channels itself.

## Painting Interactive Meadow

Authored-world runtime mounts the [Interactive Meadow script](../../vegetation/interactive_meadow/interactive_meadow.gd) on its Terrain3D automatically. In a hand-authored level, add a Node3D with that script and assign the level’s Terrain3D node to its `terrain` property. Select the Terrain3D node. In Terrain3D’s **Textures** dock, select **Interactive Meadow** (the fifth swatch), then use **Paint Texture** (`B`) anywhere on the copied terrain. The editor grows grass and small bellflowers from the painted surface, including across region boundaries. **Spray Texture** (`V`) gives lighter grass coverage at blended edges. Paint **Creek Earth** or another swatch over the meadow to clear the generated plants.

Place a standard woodland stone from the Designer catalog in a local authored world, or instance its shared scene directly in a level scene. The preview clears instances beneath the stone’s footprint and restores them when the stone moves away or is removed. Catalog stones opt into the `meadow_vegetation_blocker` group in the authored-world renderer; add a custom stone’s root to that group to opt it in. Save the scene to store the paint in the terrain regions. Reopening the level regenerates the preview from those regions. In play, grass parts and painted bellflowers bend and rebound around Chibi.

The shared First Steps moss boulders, cushions, and rooted flowers carry their in-game response to authored placements in Rooftop Gym. Place flowers with the stem base at the ground. The flowers and soft moss sway with the breeze and spring back after Chibi walks through them. Add the matching fitted collision shape to a boulder that needs to support feet or climbing grips. The rock stays solid underfoot while the moss surface moves. [Fitted boulder collision shapes](../../../assets/environment/woodland/boulder_variants/collision/) · [World authoring and editor previews](../../../docs/references/world-authoring-and-editor.md)

Grass uses the shared `sh_grass` renderer. Interactive Meadow supplies terrain coverage and Chibi supplies the player impact and breeze. The retired grass plugin is no longer required.
