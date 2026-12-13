# World Authoring and Editor Previews

This reference sets ownership rules for shared world content and describes current Designer Mode, Godot scene-authoring, and bounded editor-preview workflows. It builds on the trusted placement catalog, Terrain3D starter, and Interactive Meadow preview.

## Shared content and level ownership

Keep reusable feature scenes and assets in shared libraries. Each new placeable feature gets one entry scene at the root of its feature folder. Put helper scenes, shaders, and implementation details in folders beneath that entry scene. Levels and gameplay chunks own placements and local tuning such as dimensions, terrain data, lighting, and encounter layout.

Use the same library across levels. A reusable feature should open without its containing level. The Rooftop Gym is also the fixture scene for checking reusable mechanics. Reuse the playable feature scene there when possible. Add a fixture to the Designer catalog when it needs to be placed in a local authored world. For level-specific composition and test setups, instance the shared scene directly in Godot and keep placement and tuning with the level. Designer catalog membership does not grant player build permissions or unlocks.

Current examples include [the shared water feature](../../features/water/water_body_3d.tscn), [the runner feature](../../features/runner/chibi_runner.tscn), [the station feature directory](../../features/stations/), and [the Rooftop Gym](../../levels/rooftop_gym/). Course geometry and instance settings remain with the level.

## Terrain authoring

[Woodland terrain](../../features/terrain/woodland/README.md) documents the woodland starter and its Terrain3D data directory. Start another level by copying the starter scene and the complete starter data directory into that level. Point the copied scene at the copied directory before opening it for painting. Keep the woodland texture palette shared until a level needs its own textures or shader tuning.

Terrain edits belong to the level that uses them. Do not let a new level paint into the shared starter data or another level’s saved regions. Designer terrain edits in the playable level remain in its Terrain3D region resources. The current Terrain3D 1.1 package is recorded in [the vendor note](../../addons/terrain_3d/VENDOR.md).

## In-game journal maps

Run the shared [map generator](../../tools/generate_journal_map.gd) after authoring or updating a playable scene, then keep the generated `*.journal_map.res` beside its `.tscn`.

```sh
godot --headless --path . --script res://tools/generate_journal_map.gd -- --scene res://levels/rooftop_gym/rooftop_parkour_gym.tscn
```

The standard Chibi runner’s HUD discovers the adjacent resource. The mesh and the marker projection share the level’s X/Z frame, with −Z at the top. The generator reads the playable scene and any authored chunks listed for the map. The journal renders that mesh when the level loads and positions Chibi’s portrait and pins above the cached result. A level controller can supply its own `bind_level_map()` data for actions such as Rooftop **Travel** or a return point that comes from the level’s actual respawn logic.

Use a `journal_map.json` in the level folder for optional `area_name`, `bounds_xz` (minimum X, minimum Z, width, and depth in metres), `chunks_index`, and `landmarks`. Each landmark has an `id`, `label`, and node `path` relative to the level root. Include `chunk_cell` when the node path is relative to a chunk root. Verify the generated view through the normal Atlas route at opening scale and zoomed in, and compare the pin positions with their locations in play. [Rooftop map settings](../../levels/rooftop_gym/journal_map.json)

## Designer catalog and direct scene placement

In-game placement cards are listed in [`designer_placement_catalog.json`](../../config/designer_placement_catalog.json) and resolved through [`AuthoredWorldCatalog`](../../features/world_loading/authored_world_catalog.gd). Each card points to an existing reusable scene and uses a stable asset ID. Catalog membership does not grant player build permissions or unlocks.

When authoring a level or a reusable fixture in Godot, instance the feature's root scene directly from the FileSystem dock or Scene dock. Save the instance in the level-owned scene and keep its placement and local overrides there. For example, the [balance-beam scene](../../features/stations/balance_beam/parkour_balance_beam.tscn) exposes length, radius, and `show_default_mesh`; those settings build the same collision and balance interaction in play. An authored beam can hide its default visual and add level-owned dressing.

The two former water placements remain available as shared scenes. For a still-water body, instance [`water_body_3d.tscn`](../../features/water/water_body_3d.tscn), then edit its local `outline`, `max_depth`, and `profile` in the Inspector. It supports both flat water and authored river links. For an open-area Rooftop Pool, instance [`chibi_pool.tscn`](../../levels/rooftop_gym/stations/chibi_pool.tscn); its standalone scene keeps `fit_existing_deck` disabled so the basin and collision are placed without the Rooftop Gym deck infill. The shipped Gym pool enables that setting for its authored deck opening. The Chibi Water **Still** tool remains another editor workflow for drawing a water outline, while Designer **Water** edits connected basins in local authored worlds.

Placement on sculpted terrain depends on current collision surfaces. Rebuild Terrain3D collision after sculpting before positioning terrain props or water scenes that rely on terrain contact.

## Designer Mode fixtures

Designer Mode exposes a closed set of gameplay and collision settings from the
same reusable scenes used in play. A balance beam supports length from 1 to 32
metres in 0.25 metre steps and radius from 0.05 to 1 metre in 0.01 metre
steps. Both settings rebuild the beam's visual and required gameplay collider;
they do not disable its balance interaction.

The checked-in autumn leaf bridge is the currently supported visual-only
static scenery asset. Each placement stores its own collision choice: use the
asset default, disable scenery collision, or generate static triangle
collision. Mesh collision is built from that instance's transformed visible
geometry, with scale baked into an unscaled sibling body during staging. The
default bridge remains pass-through, so placing a second visual twin does not
make it solid. Collision previews are disposable; the selected choice persists
with the placement and rebuilds when the world is reopened.

Beam, rope, and rope-post placements stay fixed while terrain is sculpted below
them. Sculpting changes the ground independently; reposition a post afterward
when the route should follow the new surface.

A balance-rope route stores an ordered list of stable post references in its
own placement record. References must resolve to balance-rope posts in the
same level, and a route may link 2 to 32 posts. Each span is limited to 24
metres, total rope geometry and its distance from the route owner are limited
to 48 metres, and the route owner plus its endpoint cells cover at most four
distinct cells. These bounds keep a route available as Chibi approaches it
through the normal 96 metre chunk-interest window. The runtime resolves weak
streamed views, regenerates the shared rope scene as posts move or reload, and
clears generated rope collision when an endpoint is unavailable. Moving or
deleting linked posts and editing a route use the common Designer undo/redo
and save path; no node path or resource path is stored in route data.

To create a route, multi-select at least two posts in tap order and choose
**Connect selected posts**. Designer Mode creates the route and its durable
links together, then shows the generated rope as a temporary preview. Select
one route with more posts to replace its order or append a chain; use the shared
selection bubble to Apply or Cancel the preview.

## Designer placement catalog

Designer cards live in [`designer_placement_catalog.json`](../../config/designer_placement_catalog.json).
Each card uses a stable `asset_id`; [`AuthoredWorldCatalog`](../../features/world_loading/authored_world_catalog.gd)
owns the matching scene path and placement policy. Add a shared feature scene
under `features/`, then register its stable ID, version requirement, card, and
any terrain-contact or placement definition there. Catalog cards select the
existing reusable scene; they do not create a second copy of its asset.

Legacy woodland cards with random yaw set `placement_defaults.random_yaw`.
Designer Mode chooses that yaw once, shows it in the placement preview, and
saves the same quaternion with the world placement. Cards without the default
keep the scene's authored orientation, including the autumn leaf bridge and
Lotus Step. Foliage brush eligibility stays on the explicit game-owned
`FOLIAGE_BRUSH_ASSETS` list.

Raised Meadow, Moving Platform, and Rotating Grip keep their authored size in
Designer Mode because their composite or animated colliders are rebuilt from
scene-owned dimensions. A future size control should write those dimensions
through explicit asset settings instead of scaling their physics nodes.

## Water Placement

Use the **Chibi Water** dock's **Still** tool to draw a water outline at a chosen surface height, or instance the [shared water scene](../../features/water/water_body_3d.tscn) directly in a Godot level scene and edit its `outline`, `max_depth`, and `profile` in the Inspector. Both workflows use the same reusable scene. The open-area [Rooftop Pool fixture](../../levels/rooftop_gym/stations/chibi_pool.tscn) is also a direct scene instance; its saved defaults keep the basin sealed and its host-deck infill disabled. Both workflows keep authored water with the level scene.

- **Still** works in scenes with or without Terrain3D and has zero directional current. Set the surface height, start placement, and click in the 3D viewport. Select the resulting water node to edit height and depth in the dock or change the shoreline using **Outline** in the Inspector. Select the Rooftop Gym pool directly to change its water profile and see the height and depth derived from the basin.
- **Flowing** creates a water body connected to a terrain-fitted path. Select Terrain3D and draw the sections in downstream order. Select the river, its water body, or a section to resume editing. The gizmo shows flow direction and lets you move the center, banks, and waterline. Use **Refit to Terrain** to resample the bed. The river path's **Terrain Fit Water Depth** sets the depth used when placing or refitting sections. For an older draft path, **Connect Water Body** creates the runtime link when you are ready.

To place a waterfall, give a Flowing river two adjacent sections with at least 35 cm of vertical drop and a small horizontal separation. Keep an ordinary river reach on each side. Select the upper section and choose **Add Waterfall**. Move either section to adjust the lip or landing. Select the waterfall to change **Fall width**, which changes the middle of the curtain while the ends meet the river banks. Both adjoining reaches use the river's normal swim volume. The falling sheet is visual. When authoring a drop on an existing linked body, enable **River Only** so that a flat water surface cannot cross the fall.

Save the scene to keep authored water and placement settings. The translucent viewport meshes regenerate when you reopen it. Rooftop Gym uses the Still controls when you select `Zone5_SlopedSwimPool`.

## Painted Foliage and My Brushes

In Designer Mode, choose **Foliage** in the shared tool selector to paint a
woodland mix onto ready terrain. Search the trusted Nature catalog and add only
the flowers, plants, and moss that belong in the selected brush. Each ingredient
has its own share; the shares can total less than 100 percent, leaving some
sites empty. They cannot exceed 100 percent. **Test draft** applies unsaved
recipe edits to a cancel-only in-world preview. The preview uses the same
deterministic plant positions as the prepared edit, with a bounded translucent
sample for dense strokes.

The brush controls adjust a feathered dot, spacing, and one-to-many flower
density. Release the pointer to prepare one shared world-edit preview. Choose
**Apply** to commit it to the current working world or **Cancel** to discard it.
Paint again to fill open sites while respecting the chosen spacing and any
existing hand-placed plants. **Erase** removes only records created by a brush;
hand-placed plants remain untouched. Both operations use the common Designer
undo and redo history and can cross signed cell boundaries.

**My Brushes** saves personal recipes through the app-level save service, so
they are available when another world is opened. Use **Save as New** to preserve
the current recipe while making a separate copy. The world revision stores
committed plant placements and their trusted painted origin, so a saved world
does not depend on the designer's personal recipe library. Reopened authored
plants continue to use the shared proximity response.

## Terrain-aware Water

In a local world, choose **Water** in the shared Designer tool selector. **Fill**
adds water to the depression under the brush, up to just below its first known
saddle. **Raise** and **Lower** adjust the selected connected pool; click, hold,
or use the wheel over wet water to make one grouped edit. The wheel remains
available to camera zoom over dry ground. **Drain** removes the selected
connected pool. Each successful action uses the same world-edit history, so one
Undo restores the whole basin change.

Water volume follows the terrain. When a terrain stroke opens a trench between
wet basins, the same staged edit redistributes their stored volume and refreshes
the rendered surface and swimmer queries together. Closing the connection also
settles the separated basins without losing volume. Saved water lives in the
local revision and reopens through **My Worlds**. Existing scene water and the
Chibi River tools remain available for authored pools and paths.

Each water edit has a bounded working area of up to 16 terrain cells. The tool
reports a refusal when the affected water reaches missing terrain, crosses an
unknown edge, or exceeds the fixed solver budget. It does not infer an endless
river or fill beyond the indexed authored area.

## Bounded editor previews

Designer Mode handles object placement in local authored worlds. For curated level scenes and reusable fixtures, Godot's scene editor places feature instances directly. [Interactive Meadow](../../features/vegetation/interactive_meadow/interactive_meadow.gd) reads paint across Terrain3D regions. It samples grass and flowers on a deterministic world grid and groups them into small batches. Brush and height edits queue nearby batches, and moving a stone refreshes its old and new footprints. The [terrain guide](../../features/terrain/woodland/README.md#painting-interactive-meadow) explains the designer workflow.

For a future world authoring preview, use lightweight map metadata for browsing and center the full-detail working set on the editor camera. Start with the two adjoining chunks in the [streaming prototype](world-streaming-and-time.md#two-region-prototype-acceptance). Let the author pin chunks for boundary work and count pinned chunks toward the preview budget. Prioritize the camera chunk and nearby or pinned work. Set larger working-set limits from measurements.

Request scene resources with Godot’s [background loading API](https://docs.godotengine.org/en/4.7/tutorials/io/background_loading.html). Cap concurrent and queued requests. Poll their status and retrieve resources once ready. Discard results for chunks that are no longer wanted. Add scene instances to the editor tree on the main thread in measured batches.

Treat each preview as derived, disposable data. Authored placements and edits go through the editor undo history. A preview refresh reads those records and the current camera selection, then replaces only the dirty cell and its direct dependents. The preview cache itself does not enter undo history and does not mark the source scene changed. Godot’s [EditorUndoRedoManager](https://docs.godotengine.org/en/4.7/classes/class_editorundoredomanager.html) associates edits with the right scene. The [Chibi Water editor plugin](../../addons/chibi_river/) already uses this manager for authored changes.

Keep the default preview inexpensive. An isolated time preview can evaluate the same growth and lighting rules at a designer-selected time. During a placement drag, move the preview. On release, commit the placement as one undoable change and refresh the affected patch. Preserve unsaved edits when preview nodes leave the working set.

Verify the workflow with a stone near a two-chunk boundary. Move it, pan away until the edited chunk’s preview unloads, then return and undo. Check that the scene and meadow agree after each action and after saving and reopening. Repeat the route and record preview count, queued loads, memory, and editor frame time.

## Current entry points

- [Designer placement cards](../../config/designer_placement_catalog.json) and [trusted asset registry](../../features/world_loading/authored_world_catalog.gd) for in-game placement choices.
- [Shared water scene](../../features/water/water_body_3d.tscn) and [Rooftop Pool fixture](../../levels/rooftop_gym/stations/chibi_pool.tscn) for direct Godot scene placement.
- [Woodland terrain guide](../../features/terrain/woodland/README.md) for terrain copies, paint slots, local preview behavior, and regeneration tools.
- [Interactive Meadow script](../../features/vegetation/interactive_meadow/interactive_meadow.gd) for local dirty refresh and stable procedural previews.
- [Rooftop Gym](../../levels/rooftop_gym/) for reusable mechanics and test fixtures.

## Further reading

Godot’s [editor plugin guide](https://docs.godotengine.org/en/4.7/tutorials/plugins/editor/making_plugins.html) and [undo history API](https://docs.godotengine.org/en/4.7/classes/class_editorundoredomanager.html) cover the editor integration points. For modular building kits, Divergent AI has [GridMap, MeshLibrary, and CSG examples](https://github.com/thedivergentai/Game-Dev-Agentic-Skills/blob/db004d74c40686ca2f7a35fe067b119a9cda593e/skills/godot-3d-world-building/SKILL.md).
