# First Steps Terrain3D

`creek_terrain.tscn` is the playable valley terrain. `woodland_terrain_starter.tscn` is an independent flat starter for designers, and `terrain_swatches_preview.tscn` shows the four named paint slots under the valley starter lighting. The two scenes use separate Terrain3D data directories.

## Terrain data

- World axes: Godot Y-up, one Terrain3D vertex per meter.
- Region size: 64 m. Each dataset contains four editable regions over X/Z `−64…+64 m`.
- Valley spawn: `(0, 5, +34)`, facing north along `−Z`.
- Dry approach: `(0, +34)` → `(−5, +18)` → `(−10, +8)` → `(−15, 0)` → `(−18, −8)` in X/Z.
- Creek centerline turns through `(-22, -22)`, `(-14, -18)`, `(-8, -17)`, then exits southeast. Keep the later water shelf, pool and bank dressing within this bend; the trail ends on its northwest bank.
- `valley_data/` is reserved for the playable valley. `designer_starter_data/` has four material patches and is independent.

## Starting another independent level

Treat `woodland_terrain_starter.tscn` and `designer_starter_data/` as a template pair. Do not paint into the template directly. Before editing terrain for a new level:

1. Copy `woodland_terrain_starter.tscn` into the new level's terrain folder and rename the copy for that level.
2. Copy the entire `designer_starter_data/` directory, including all region `.res` files, into the same folder. Give the copy a level-specific name such as `creekside_data/`.
3. Open the copied terrain scene as text or in the Inspector and change `data_directory` to the copied folder's full `res://` path (for example, `res://levels/creekside/terrain/creekside_data`) before opening it for painting. Confirm that it points to the new folder, not `designer_starter_data/`.
4. Add the copied terrain scene to the new level and paint only that copy. Keep its `assets` and `material` references pointed at `woodland_terrain_assets.tres` and `woodland_terrain_material.tres` for the shared four-slot palette.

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

Open First Steps Valley and select `GroveTerrain` (`CreekTerrain` in shared river fixtures). In Terrain3D’s **Textures** dock, select **Interactive Meadow** (the fifth swatch), then use **Paint Texture** (`B`) anywhere on the Valley’s terrain. The editor grows grass and small bellflowers from the painted surface, including across region boundaries. **Spray Texture** (`V`) gives lighter grass coverage at blended edges. Paint **Creek Earth** or another swatch over the meadow to clear the generated plants.

Place a standard woodland stone from Scene Builder on painted ground. The preview clears instances beneath the stone’s footprint and restores them when the stone moves away or is removed. Add a custom stone’s root to the `meadow_vegetation_blocker` group to opt it in. Save the scene to store the paint in the terrain regions. Reopening the valley regenerates the preview from those regions. In play, grass parts and painted bellflowers bend and rebound around Chibi. The valley breeze also moves the bellflowers.

The Environment palette’s moss boulders, cushions, and rooted flowers carry their in-game response to new Scene Builder placements in the Valley and Rooftop Gym. Place flowers with the stem base at the ground. The flowers and soft moss sway with the breeze and spring back after Chibi walks through them. Add the matching fitted collision shape to a boulder that needs to support feet or climbing grips. The rock stays solid underfoot while the moss surface moves. [Fitted boulder collision shapes](../../../assets/environment/woodland/boulder_variants/collision/) · [Scene Builder collection guide](../../../Data/scene_builder/README.md)

## Local grass and dirt relief

On the First Steps Valley root, **Relief Enabled** toggles surface displacement and its height-dependent shading and **Relief Tessellation Level** controls nearby mesh density (desktop default 6, finest vertex spacing 1.56 cm). The valley material uses displacement scale 0.42. Meadow Grass uses the cream flower paint as its relief mask. Warm Path uses the blue channel of its surface map for rounded stone tops and recessed grout. Mossy Stone uses a softened boulder-moss height mask for rounded cushions up to about 10 cm. The customized terrain material gives the paint a subtle breeze ripple in its surface color. Chibi's planted soles press the moss down to the sculpted terrain. Once each foot lifts, its impression holds briefly and recovers over about 2.6 seconds. Creek Earth uses flat displacement.

The woodland texture packer bakes the relief masks. Pass `-- --moss-only` to repack only the Mossy Stone texture set. The relief follows Chibi, stays at full strength within 3 m, and fades out by 6 m. Ground contact and Scene Builder placement use the sculpted terrain. Android and iOS use the base mesh and shaded impressions pending device profiling.

## Regenerating the first sculpt

Run from the project root with Godot 4.7.2 after enabling the Terrain3D plugin:

```powershell
godot --headless --path . --script res://tools/pack_woodland_terrain_textures.gd
godot --headless --path . --script res://tools/generate_terrain_data.gd -- --replace
```

The southeast waterfall outlet is authored in [the outlet grader](../../../tools/grade_first_steps_outlet.gd). The full generator starts from the deterministic pre-waterfall profile, then shapes the outlet bed and paints the bank terrace. The standalone grader uses the same target heights and paint. Use `-- --write-outlet` to save region `(0, -1)`. Add `--outlet-data-dir=res://.godot/outlet-review/terrain` to direct that write to a scratch copy.

The full terrain generator also paints the clearing fork in Warm Path. To apply just that paint to a scratch copy of the four Valley regions, run `godot --headless --path . --script res://tools/generate_terrain_data.gd -- --paint-clearing-trail --valley-data-dir=res://.godot/clearing-review/terrain`. The pass merges the Warm Path blend with existing meadow paint and saves changed control regions.

The terrain tool refuses to overwrite existing regions unless `--replace` is supplied. For an isolated full regeneration and save/reopen check, keep both generated datasets under `.godot`:

```powershell
godot --headless --path . --script res://tools/generate_terrain_data.gd -- --replace --valley-data-dir=res://.godot/outlet-regeneration/valley --starter-data-dir=res://.godot/outlet-regeneration/starter
```

Use the Terrain3D editor brushes for normal designer edits so the saved `.res` regions remain the source of truth. `Full / Editor` collision is enabled for placement raycasts and gameplay contact.
