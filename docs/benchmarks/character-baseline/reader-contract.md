# Runner reader contract

[Issue #26](https://github.com/NoobletsGaming/strawberry-hollow/issues/26) · Frozen source [cda4c6c](https://github.com/NoobletsGaming/strawberry-hollow/commit/cda4c6c0286a6068181b6d2441a07abe8dbae69f)

The [original inventory](https://github.com/NoobletsGaming/strawberry-hollow/blob/a800401/docs/benchmarks/character-baseline/reader-contract.md) covers 34 production scripts outside `features/runner` at the frozen revision. It expands the #126 dependency inventory with untyped and dynamic access, including debug diagnostics. Tests and editor or replay tools are excluded. The final list of permitted direct accesses lives in `tests/test_runner_read_boundary.gd`.

## Approved interface

`ParkourController.get_read_view()` exposes one cached `ChibiRunnerReadView`. The wrapper lives under `features/runner/movement/`; its constructor and actor binding stay internal to the runner. It holds a `WeakRef` to the controller and exposes only typed methods returning value types:

```gdscript
class_name ChibiRunnerReadView
extends RefCounted

func is_available() -> bool
func get_world_position() -> Vector3
func get_capsule_center_world() -> Vector3
func is_grounded() -> bool
func get_planar_speed() -> float
func get_movement_mode() -> String
func has_active_water() -> bool
```

Each call reads the controller’s live state; the view stores no snapshot or gameplay state. `get_movement_mode()` preserves the current state-chart labels as `String` for this issue. `has_active_water()` returns only whether a valid active water body exists; it does not return the mutable `WaterBody3D` node. `is_available()` is true while the bound runner is valid and in the scene tree; other methods return neutral values when unavailable (`Vector3.ZERO`, `false`, or `""`). The runner owns one view; callers may cache it, and it becomes unavailable when that runner leaves the tree. The view exposes no setters, controller reference, signals, movement requests, child nodes, or mutable resources.

**Water contract:** the current `get_active_water() -> WaterBody3D` returns a mutable node reference. The read view returns only `has_active_water()`. The other current readers use active water only for a null check. `valley_footsteps.gd` passes the active-water reference to `WaterBody3D.find_at()` and then checks only whether the result is null; omitting the `previous` argument preserves that condition because the argument only breaks ties between valid candidates. No water-system API change is needed.

The public entry point is only `ParkourController.get_read_view() -> ChibiRunnerReadView`; outside code then asks the view for one of the methods above. This view does not absorb existing typed requests such as `request_jump()`. Station entry and trampoline actions, reset/teleport commands, inventory operations, expression requests, camera/HUD operations, wind binding, detailed collision queries, animation/pose data and runner configuration remain separate contracts. Expression requests continue to go through `ExpressionDirector` as described in `docs/references/actor-state-machines.md`.

## Boundary test design and exceptions

Run `tests/test_runner_read_view.gd` to verify live values and the view’s lifetime. Run `tests/test_runner_read_boundary.gd` to check production scripts and scenes under `features/`, `levels/`, `settings/` and `ui/`. The scanner uses source patterns for typed references, aliases, player group queries, child lookups and dynamic reads. Computed names and arbitrary runtime dispatch still require review. Adding a scene instance of the preset is allowed.

Temporary allowlist reasons, each kept narrow by file and member:

- `features/stations/`: current station guards and entry requests; #28 owns the unified offer contract.
- Level and network reset paths: placement, `reset_for_respawn()`, physics interpolation reset and spawn transforms are commands whose typed surface is outside this read issue.
- `camera_ctrl`, `chibi_input`, `touch_hud`, and `ExpressionDirector`: presentation/input integration outside the read view. After #27 lands, direct camera/HUD access is limited to its four level binding sites; `ui/emoji_picker.gd` currently has explicit runner-child reach-ins.
- `inventory`, `hotbar`, `pose_mod`, `anim_ctrl`, `juice`, `wind_field`, `collision_shape`, and runner config: owned component or detailed presentation/physics APIs; do not pass them through the read view.
- Footstep signals, `get_rid()` and slide-collision queries: event or collision integration, not the six read questions.
- `get_parent()`, `get_node_or_null()`, recursive child traversal, `add_child()` and dynamic `get_map_character_marker`: hierarchy, composition, or map-presentation coupling; retain only while their owning work is open.

The `add_child()` in `features/vegetation/reactive_grass/reactive_grass_interaction.gd` is a real runner reach-in: it parents `GrassInteractionProxy` to the runner. In `levels/first_steps/environment/scripts/boulder_moss_response.gd`, `pose_mod` supplies foot/body contact points while direct slide-collision and collider queries find contacted moss geometry. These are composition and detailed presentation/physics dependencies; neither is part of the proposed reader.

The source inventory listed `add_child()`, `set_meta()` and `collision_layer` as candidates in the balance-beam and pole scripts. Those calls target the generated station `StaticBody3D`, not the runner. Rooftop `get_children()`, `find_children()` and `get_parent()` calls walk course geometry. They are recorded as scan false positives rather than runner uses.

These are migration exceptions, not part of `ChibiRunnerReadView`. The boundary test’s self-check must fail against a deliberately added outside use and pass against the reviewed allowlist plus the wrapper entry point.

## Contract decisions

1. `ChibiRunnerReadView` and its method names are approved for reader migrations.
2. `has_active_water() -> bool` covers the current reader needs. The `WaterBody3D.find_at()` caller checks only whether a valid candidate exists, so it can omit the previous-water tie-break reference without changing that condition.
3. The existing `String` state label is adequate for this no-behavior-change checkpoint; typed movement-state migration is separate.
