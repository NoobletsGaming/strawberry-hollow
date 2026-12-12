# Footprints

Anything that walks leaves prints on anything that takes them, in every level, with no level code. Two components and one system:

- **`FootprintMaker`** goes on a walker. Whoever owns the feet reports them.
- **`FootprintSurface`** goes on a walked-on body and decides what a step leaves.
- **`FootprintService`** finds both in the level and sends each step to the surface under the foot. With no surface there, nothing happens.

Prints are presentation. They fade within seconds, and nothing is saved.

## Files

- `footprint_maker.gd`: `FootprintMaker`.
- `footprint_surface.gd`: `FootprintSurface`, the base every surface extends.
- `footprint_service.gd`: `FootprintService`, a `WorldService` that `LivingWorld.open()` adds to every level session.
- `footprint_trail.gd`: `FootprintTrail`, the 16 newest stamps on one surface, fading, with held moss presses.
- `surfaces/`:
  - `terrain_footprint_surface.gd`: painted Terrain3D.
  - `material_footprint_surface.gd`: bodies whose material draws stamps.
  - `overlay_footprint_surface.gd`: any body, through a material overlay.
  - `footprint_overlay_receiver.gd`: the per-mesh overlay that `overlay_footprint_surface.gd` uses.
- `shaders/`:
  - `footprint_stamps.gdshaderinc`: the stamp uniforms and sole masks. Include it in a surface shader.
  - `footprint_overlay.gdshader`: the overlay material.
- `footstep_dirt_puff.tscn` and `footstep_grass_tufts.tscn`: step effects on terrain.

## Making a walker leave prints

Add a `FootprintMaker` under the walker and report its feet. Sides are `&"foot_l"` and `&"foot_r"`.

```gdscript
var maker := FootprintMaker.new()
walker.add_child(maker)

# A foot lands:
maker.plant(&"foot_l", sole_position, ground_normal, heading, floor_body.get_rid())
# While a loaded foot stands still (moss stays pressed while this returns true):
maker.hold(&"foot_r", sole_position, heading, floor_body.get_rid())
# The foot lifts:
maker.release(&"foot_r")
# A respawn clears every print in the level:
maker.reset()
```

- `depth_scale` makes a heavier walker sink deeper.
- `held_at(side)` returns where a foot holds a press, or `Vector3.INF`.
- `service` is set by the level's service. While it is null, the maker does nothing.
- Chibi's maker is fed by `features/runner/vfx/runner_footprints.gd` (`RunnerFootprints`).

## Making a body take prints

Put a surface under the body, in the scene or from code before or after the level starts. The service also finds surfaces added later, such as a streamed chunk.

| Surface | Put it | It takes |
| --- | --- | --- |
| `TerrainFootprintSurface` | under a `Terrain3D` | prints by paint slot: `grass_slots` (shallow, tufts), `dirt_slots` (deeper, dust) and `moss_slot` (ripple, and stays pressed under a loaded foot). Other paint takes none. `impressions = false` keeps the effects without prints, for a terrain shader without the stamp include. |
| `MaterialFootprintSurface` | anywhere | flat prints on the `bodies` listed, drawn by their meshes whose material uses `shader` (which includes `footprint_stamps.gdshaderinc`). One trail covers them all. |
| `OverlayFootprintSurface` | under a `CollisionObject3D` | dirty prints drawn over the body's meshes in their own space, so prints move with the body. It uses `meshes` if set, else the `RouteCap` and `Body` meshes, else every visible mesh. |

The material and overlay surfaces skip contacts steeper than `min_up`, the dot of the contact normal with up (0.25).

```gdscript
var prints := TerrainFootprintSurface.new()
prints.grass_slots = PackedInt32Array([0, 4])
prints.dirt_slots = PackedInt32Array([1, 2])
prints.moss_slot = 3
terrain.add_child(prints)
```

Where the levels put them:

- **First Steps:** `FirstStepsValleyController._add_footprint_surface()` puts one under its terrain.
- **Rooftop gym:** the scene tags the deck bodies with one `DeckFootprints` (material) surface. Every body with a `RouteCap` gets an overlay `FootprintSurface`. Bars and posts take no prints.

## A new kind of surface

Extend `FootprintSurface` and override what it needs:

- `takes(support_rid) -> bool`: whether a foot on that body lands on this surface.
- `step(maker, side, position, normal, forward)`: a foot lands.
- `hold(maker, side, position, forward) -> bool`: a loaded foot stands still. Return true to keep a press until `release`. The default keeps none.
- `release(maker, side)`: the foot lifts.
- `clear()`: remove every print.

Use `FootprintTrail` for world-space stamps, as the terrain and material surfaces do. Key held presses by `maker.get_instance_id()`, so two walkers never lift each other's foot.

## FootprintService

- `FootprintService.of(session)` finds the service.
- `makers()` and `surfaces()` list what it has found.
- `surface_for(support_rid)` returns the surface under a body.
- `plant`, `hold` and `release` are what makers call.
- `clear()` clears every surface.

When the session starts, the service walks the level, then follows `SceneTree.node_added` for anything added later. It forgets each node as it leaves the tree. It lets go of everything when the session closes.

## Tests

- `tests/test_footprint_system.gd`: the system on a bare level, with a test walker and no level code.
- `tests/test_footstep_trails.gd`: Chibi running and walking in First Steps and the rooftop gym. Add `-- --footprint-fallback` for the flat-terrain fallback.
- `tests/test_chibi_animation_library.gd`: checks that the stride clips strike where foot contacts are timed. Without that, feet stop planting.
