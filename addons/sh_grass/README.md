# sh_grass

Version 0.1.1. A Godot 4.7 grass renderer with deterministic patches, spatial
MultiMesh batches and independent player and wind responses. No addon or game
dependencies. The example uses only Godot and this folder.

## Quick start

Copy `addons/sh_grass/` into a Godot project and import it. Open
`addons/sh_grass/examples/response_demo.tscn` and run the scene. Move the
orange capsule with WASD or the arrow keys. The four labeled patches show
both responses, player only, wind only and neither. Grass roots stay in place.
Tips bend near the capsule, hold for one second after it leaves and ease
upright over two seconds. Returning to a spot renews its bend.

For a replacement mesh example, run
`addons/sh_grass/examples/mesh_demo.tscn`. Move the capsule with WASD or the
arrow keys. Press 1 to toggle player response and 2 to toggle wind. Both the
default grass and the broadleaf sample inherit the same settings. The example
builds its broadleaf mesh in `examples/broadleaf_mesh.gd` with root-to-tip UVs
and supplies it through `GrassPatchSettings.mesh`. It has no plant addon
dependency.

To place grass in another scene, add a `GrassPatchRenderer` node or create one:

```gdscript
var grass := GrassPatchRenderer.new()
add_child(grass)
var settings := GrassPatchSettings.new()
settings.seed = 42
settings.density = 24.0
settings.responds_to_player_presence = true
settings.responds_to_wind = false
grass.configure_patch(&"meadow", Rect2(-4, -4, 8, 8), settings)
grass.set_wind(Vector2(1, 0), 0.7)
# Supply the player's world position as it moves:
grass.set_impact_sphere(player_waist.global_position, 0.37)
# When no player is present:
grass.clear_player_position()
```

Patch bounds and surface samples are in renderer local XZ coordinates.
The default surface is flat at local Y = 0. To follow a terrain, pass a
callable as the fourth argument of `configure_patch`:

```gdscript
func sample_surface(point: Vector2) -> Vector3:
	# Return a local position, or Vector3.INF to reject a point.
	return Vector3(point.x, 0.5, point.y)

grass.configure_patch(&"slope", Rect2(0, 0, 8, 8), settings, sample_surface)
```

The caller owns terrain, player position and wind. The renderer owns the
transient meshes and shader inputs; it does not save or modify world data.
Reconfigure a patch after changing its settings or surface. A stable ID
replaces that patch; distinct IDs remain independent even when bounds overlap.

## API

### GrassPatchSettings

A `Resource`. Pass a separate resource when patches need different values.

| Property | Meaning |
| --- | --- |
| `seed: int` | Deterministic distribution seed. |
| `density: float` | Clumps per square metre before surface rejection, 0–64. |
| `blade_scale: float` | Uniform scale of each clump. |
| `responds_to_player_presence: bool` | Allow nearby player bending. |
| `responds_to_wind: bool` | Allow wind movement. |
| `presence_hold_seconds: float` | Time to hold a bend after leaving, default 1 second. |
| `presence_recovery_seconds: float` | Time to ease upright after the hold, default 2 seconds. |
| `mesh: Mesh` | Optional replacement clump. UV.y controls displacement from the root. |
| `material: Material` | Optional replacement shader material. |

### GrassPatchRenderer

A `Node3D`.

| Method | Meaning |
| --- | --- |
| `configure_patch(id: StringName, bounds: Rect2, settings: GrassPatchSettings, sample_surface: Callable = Callable())` | Create or replace a patch. The optional callback accepts a local `Vector2` and returns a local `Vector3`, or `Vector3.INF` to skip. |
| `configure_transforms(id: StringName, transforms: Array[Transform3D], settings: GrassPatchSettings)` | Create or replace a patch from explicit renderer-local transforms. The caller supplies density, rotation and scale through the transforms; response and material settings still apply. |
| `remove_patch(id: StringName)` | Remove the patch and its batches. |
| `set_impact_sphere(center: Vector3, radius: float, strength: float = 1.0)` | Supply the impact sphere in world coordinates. Strength ranges from 0 to 1. |
| `set_player_position(world_position: Vector3)` | Convenience wrapper using a 0.9 m sphere at the given position. |
| `clear_player_position()` | End contact. Existing bends hold and recover on their own clocks. |
| `set_wind(direction: Vector2, strength: float)` | Set shared XZ wind direction and strength (0–1). |
| `advance_response(delta: float)` | Advance response time in seconds. For manual stepping, disable node processing first. |
| `get_patch_batches(id: StringName) -> Array[MultiMeshInstance3D]` | Inspect the patch's render batches. |
| `get_clump_bend(batch: MultiMeshInstance3D, index: int) -> Vector2` | Inspect the current world XZ bend for a clump. Returns zero for an invalid index. |
| `get_patch_transforms(id: StringName) -> Array[Transform3D]` | Inspect generated local transforms. |
| `get_batch_count() -> int` | Number of occupied batches. |
| `get_instance_count() -> int` | Number of rendered clumps. |

The impact sphere flattens overlapping canopy within its projected XZ
footprint. Pressure stays full through the inner 80% of the radius and eases
at the edge. Vertical clearance stops contact when the sphere rises above the
canopy. Successive centers up to 1.5 m apart sweep between samples to catch
grass at speed. Larger jumps test the new position only. Zero strength or a
nonpositive radius ends contact. Player contact changes the bend immediately.
Each clump holds its last bend and then smoothly returns to its resting
position. Both durations can be
set independently, including zero. Wind continues independently during
recovery. Response state is temporary and is cleared when the renderer leaves
the scene tree.

### Defaults and shader inputs

`GrassDefaults.get_mesh()` and `GrassDefaults.get_material()` return shared
defaults. Each default clump has five upright blades and five short leaves
spreading around its base. Duplicate a material before changing its uniforms
for one patch.
The default shader exposes `root_color`, `leaf_color`, `tip_color`,
`wind_speed`, `wind_bend` and `presence_bend`. A replacement spatial
shader can use the batch instance uniforms below:

| Instance uniform | Type | Meaning |
| --- | --- | --- |
| `grass_wind` | `vec3` | World XZ direction scaled by wind strength. |
| `grass_presence_enabled` | `float` | 1 while a batch has player bends or recovering clumps. |
| `grass_wind_enabled` | `float` | 1 when wind response is active. |

Use UV.y as the bend weight so roots remain fixed. Upright blades use UV.x
from 0 to 1 and UV.y from 0 at the root to 1 at the tip. Short leaves use
UV.x from 2 to 3 and UV.y from 0 to 0.3, so the default shader can shade them
separately and limit their movement. Replacement meshes can use the upright
blade range throughout. The default shader uses
`INSTANCE_CUSTOM.xy` for stable tint and phase and `INSTANCE_CUSTOM.zw`
for the world XZ bend, encoded from −1…1 to 0…1. Decode the bend with
`INSTANCE_CUSTOM.zw * 2.0 - 1.0`. Keep the instance uniform names and types
when replacing the shader. Use a spatial shader material for responsive
replacements.

## Compatibility and tests

Targets Godot 4.7, including the Mobile renderer. Version 0.1.1 adds `configure_transforms` for externally sampled placements. It has no
persistent data format. Future breaking API changes should include a
version change and migration instructions.

The project runs `addons/sh_grass/tests/test_sh_grass_boundary.gd`,
`test_sh_grass_renderer.gd` and `test_sh_grass_portability.gd` through its
sandboxed runner:

```sh
godot --headless --path . --script res://tests/run_all.gd -- --filter sh_grass
```

The portability check imports a clean project with only the addon, then runs
the boundary and renderer checks, including the example scene.
