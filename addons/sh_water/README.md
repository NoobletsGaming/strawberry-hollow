# sh_water

`sh_water` is a portable data-only water-volume model for finite, sampled
terrain. Each 1 m terrain sample stores a nonnegative water volume in m³ over
its 1 m² control area. Missing volume data means dry terrain. The addon never
loads game resources, reads autoloads, creates scene nodes, or writes files.

## Compatibility and limits

- Godot 4.7 API line.
- No addon or runtime dependencies.
- The model accepts a complete `snapshot` dictionary whose `chunks` map uses
  signed `Vector2i` cells and contains 64 by 64 `height_samples_m` arrays.
- A chunk may contain an optional 4,096-value
  `water_volume_samples_m3` array. Values are finite m³ in `[0, 10,000]`.
- Hydrology edits and terrain rebalancing operate on a relevant local domain of
  at most 16 cells and 65,536 samples. Water edits choose a bounded window near
  the selected sample; terrain reconciliation selects only nearby connected
  wet components. Surface lookup can read sparse wet samples across up to 4,096
  world cells. Explicit path, edge, and convergence budgets return a failure
  without mutating the input when an affected component exceeds the limit or
  touches unknown terrain.
- The caller owns the versioned wire codec, permission checks, command history,
  rendering, save policy, and physics integration.
- Version `0.1.0`; no durable files are written by this addon.

Copy `addons/sh_water/` into another Godot project to use the portable model.

## Example

```gdscript
const WaterModel = preload("res://addons/sh_water/water_model.gd")

var result := WaterModel.build_patch(snapshot, WaterModel.FILL, Vector2(32, 28))
if result.ok:
	var replacements: Dictionary = result.data.changed_chunks
	var read_cells: Array[Vector2i] = result.data.read_cells
else:
	print("Water edit denied: %s" % result.code)
```

Operations are `fill`, `raise`, `lower`, and `drain`. `fill` adds water to the
selected depression up to a small margin below its first known spill edge.
`raise` and `lower` take `level_delta_m`; `drain` removes the selected basin's
water. `reconcile_terrain_patch(before, after, changed_cells)` conservatively
redistributes stored volume after terrain changes. Supply the changed terrain
cells so a large world can keep the reconciliation local. Its deterministic
solver transfers water only when a sample surface overtops the shared terrain
sill. If the affected component cannot settle inside the fixed work budget,
it returns an error and no patch.

`sample_surface(snapshot, world_xz)` returns the exact nearest-sample wet mask,
water surface, depth, and volume used by callers to keep rendering and swimmer
queries aligned. `build_surface_map(snapshot)` creates a sparse lookup map;
`sample_surface_from_map(surface_map, world_xz)` then answers physics queries
in constant time. `update_surface_map(surface_map, snapshot, changed_cells)`
replaces only changed cell views and preserves remote wet cells. Use
`total_volume_m3(snapshot)` to report the normalized total.
Every successful patch contains complete changed chunk payloads, read cells,
bounds, and deterministic diagnostics; it does not modify either input.

## Public API

`SHWaterModel` (`water_model.gd`) exposes:

- `build_patch(snapshot, operation, world_xz, settings = {}) -> Result`
- `reconcile_terrain_patch(before_snapshot, after_snapshot, changed_cells = []) -> Result`
- `settle_snapshot(snapshot) -> Result`
- `sample_surface(snapshot, world_xz) -> Result`
- `build_surface_map(snapshot) -> Result`
- `update_surface_map(surface_map, snapshot, changed_cells) -> Result`
- `sample_surface_from_map(surface_map, world_xz) -> Result`
- `total_volume_m3(snapshot) -> Result`
- operation constants `FILL`, `RAISE`, `LOWER`, and `DRAIN`

`Result` exposes `ok`, `code`, `detail`, and `data`. `data.changed_chunks` maps
cells to complete proposed chunk replacements. `data.read_cells` names the
read-only neighbor set; `data.bounds` contains the edited world-space AABB.

## Verification

From Strawberry Hollow, run the addon's model and boundary tests through the
sandboxed suite runner:

```sh
godot --headless --path . --script res://tests/run_all.gd -- --jobs 1 --filter sh_water
```

The portability test copies only this addon and its pure model test into a
fresh Godot project. The model does not require Terrain3D or any Chibi files.
