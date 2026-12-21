# sh_terrain

`sh_terrain` provides data-only brush calculations for chunked Terrain3D
worlds and an injected Terrain3D region adapter. It has no Chibi paths,
autoload reads, or resource loads. The caller owns authorization, transaction
history, baseline selection, and saving.

## Compatibility and files

- Godot 4.7 API line.
- Terrain3D GDExtension is optional for `SHTerrainBrush`; the adapter requires
  a compatible Terrain3D node with `data` and `collision` objects.
- This addon has no runtime dependencies and writes no files.
- Public scripts: `brush.gd` (`SHTerrainBrush`) and
  `terrain3d_adapter.gd` (`SHTerrain3DAdapter`).

Copy `addons/sh_terrain/` into another Godot project to use the pure brush
math. The caller supplies normalized chunk snapshots as dictionaries with
`manifest` and `chunks` fields. `chunks` maps `Vector2i` cells to records with
64 by 64 `height_samples_m` arrays and optional `control_samples_u32` arrays.

## Brush command

```gdscript
const TerrainBrush = preload("res://addons/sh_terrain/brush.gd")

var stroke_points: Array[Vector3] = [Vector3(1.0, 0.0, 1.0), Vector3(8.0, 0.0, 4.0)]
var result := TerrainBrush.build_patch(snapshot, baseline, TerrainBrush.RAISE, stroke_points, {
	"radius_m": 6.0,
	"strength": 0.65,
	"soft_edge": true,
	"height_rate_m_per_m": 0.12,
})
if result.ok:
	var changed_chunks: Dictionary = result.data.changed_chunks
	var read_cells: Array[Vector2i] = result.data.read_cells
```

The operation is one of `raise`, `lower`, `smooth`, `flatten`,
`restore_height`, `paint`, or `restore_material`. `points` is a world-space
`Array[Vector3]`; Y is ignored. Paint additionally takes `texture_id` and an
`allowed_texture_ids` array. Flatten takes `target_height_m`. Restore
operations read the caller-supplied immutable baseline snapshot. The returned
data contains complete replacement chunks, read-only neighbour cells, a world
bounds AABB, and diagnostics. It never mutates either input snapshot.

Raise and lower integrate along the world-space path so input event frequency
does not change the result. Smooth reads the original 3 by 3 sample
neighbourhood across cell boundaries. Other brushes use the closest point on
the complete stroke path, keeping fast mouse and touch motion continuous.

## Terrain3D adapter

`SHTerrain3DAdapter.stage_patch(terrain, before, after, cells)` builds
replacement region resources without touching the live Terrain3D and returns a
lease. The caller must commit, roll back, or finalize that lease through the
matching adapter method. `commit_patch` synchronously installs the regions,
refreshes maps, height range, and collision, then returns for the caller's
spawn-support check and authoritative receipt commit. A rollback restores the
original region resources and collision. Cancelling before commit discards the
staged resources without changing the live terrain.

The adapter packs raw `control_samples_u32` through a `PackedByteArray` and
`Image.FORMAT_RF` backing data. It never converts control words through
`Color.r`, so high bits remain exact.

### Public API

`SHTerrainBrush` exposes:

- `build_patch(snapshot, baseline, operation, points, settings) -> Result`
- `sample_height(snapshot, world_xz) -> Result`
- `sample_control(snapshot, baseline, world_xz) -> Result`
- `mix_control_words(current, target, weight) -> int`
- `paint_control_word(current, texture_id, weight) -> int`

`SHTerrain3DAdapter` exposes:

- `stage_patch(terrain, before_snapshot, after_snapshot, cells) -> Dictionary`
- `commit_patch(lease) -> bool`
- `rollback_patch(lease) -> bool`
- `finalize_patch(lease) -> bool`
- `region_from_chunk(cell, chunk, template = null) -> Terrain3DRegion`
- `control_image_from_samples(samples) -> Image`
- `control_samples_from_image(image) -> Array[int]`

The adapter callbacks return `false` for an invalid lease, unavailable
Terrain3D method, missing region, invalid map, or failed region replacement.

## Tests

From the Strawberry Hollow project root:

```sh
godot --headless --path . --script res://tests/run_all.gd -- --only addons/sh_terrain/tests/test_sh_terrain_brush.gd
godot --headless --path . --script res://tests/run_all.gd -- --only addons/sh_terrain/tests/test_sh_terrain_adapter.gd
godot --headless --path . --script res://tests/run_all.gd -- --only addons/sh_terrain/tests/test_sh_terrain_boundary.gd
```
