# Runner reader contract

[Issue #26](https://github.com/NoobletsGaming/strawberry-hollow/issues/26) · Frozen source [cda4c6c](https://github.com/NoobletsGaming/strawberry-hollow/commit/cda4c6c0286a6068181b6d2441a07abe8dbae69f)

The inventory covers 34 production scripts outside `features/runner` at the frozen revision. It expands the #126 dependency inventory with untyped and dynamic access, including debug diagnostics. Tests and editor or replay tools are excluded. The final list of permitted direct accesses lives in `tests/test_runner_read_boundary.gd`.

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

## External production use inventory

Files are sorted by path. `Q` marks observations, `R` marks requests or writes, `P` marks camera/input/HUD or expression presentation, `H` marks hierarchy/child access, and `O` marks other owned components, signals, or typed binding. The migration status below records which matching observations now use the approved methods; other dependencies stay outside the view.

| File | Q — observations | R — requests / writes | P — camera, input, HUD, expressions | H / O — hierarchy, owned components, other |
| --- | --- | --- | --- | --- |
| `features/building/arrange_sign/arrange_sign.gd` | `global_position` (runner is untyped `Node3D`) | — | — | `runner` is injected by `levels/intro_home/intro_home.gd` |
| `features/building/view/build_view.gd` | `global_position` | — | `touch_hud.set_world_modal()` | `runner` is typed `ParkourController` |
| `features/fairies/grove/grove_morning_director.gd` | `global_position` | — | — | typed runner binding |
| `features/network/session_lan/lan_region_session.gd` | `global_transform` (network pose); `get_map_character_marker()` | `reset_for_respawn()`, `global_transform` and `reset_physics_interpolation()` (spawn placement) | `camera_ctrl`, `chibi_input`, `touch_hud` | `get_parent()` to place avatars; `inventory`, `hotbar`; typed runner binding |
| `features/sky/debug/sky_preview.gd` | — | — | `chibi_input`, `touch_hud`; calls HUD `_reset_touches()` | typed runner argument |
| `features/sky/world_sky.gd` | — | — | `camera_ctrl.sync_water_ambient_lighting()` | player-group lookup and typed runner cast |
| `features/stations/balance_beam/scripts/parkour_balance_beam.gd` | `current_state`, `global_position`, `config.capsule_radius` | `try_enter_balance_beam()` | — | typed `ParkourController` callback |
| `features/stations/balance_rope/scripts/balance_rope.gd` | `current_state`, `global_position`, `config.capsule_radius` | `try_enter_balance_rope()` | — | `player` callback is untyped |
| `features/stations/line/scripts/parkour_line.gd` | `is_on_floor()`, `get_capsule_center()` | `try_enter_parkour_line()` | — | typed collision-body check and stored runner reference |
| `features/stations/pole/scripts/parkour_pole.gd` | `current_state`, `global_position`, `config.capsule_radius` | `try_enter_pole_perch()` | — | typed `ParkourController` callback |
| `features/stations/rope_swing/scripts/parkour_rope_swing.gd` | `get_capsule_center()` | `try_enter_rope_swing()` | — | collision body cast to `ParkourController` |
| `features/stations/trampoline/scripts/parkour_trampoline.gd` | `current_state`, `global_position`, `config.capsule_radius` | `trigger_trampoline_bounce()` | — | typed `ParkourController` callback |
| `features/vegetation/plant_response/plant_proximity_response.gd` | `global_position`, `global_basis`, `config.capsule_height`, `get_active_water()` (null test), `wind_field` | — | — | typed runner binding; water is currently returned as a mutable node |
| `features/vegetation/raised_meadow/raised_meadow.gd` | — | — | — | typed runner is forwarded to grass and plant-response components |
| `features/vegetation/reactive_grass/reactive_grass_interaction.gd` | `get_global_transform_interpolated()` | `add_child()` (adds the grass proxy to runner) | — | typed runner binding |
| `levels/first_steps/course/scripts/wind_overlook_controller.gd` | `global_position`, `is_on_floor()` | assigns `wind_field` | — | resolves runner by level child path and casts it |
| `levels/first_steps/environment/scripts/ambient_breeze.gd` | — | — | — | resolves runner path; calls `get_parent()` and recursively traverses `get_children()` to find the skeleton; typed runner binding |
| `levels/first_steps/environment/scripts/ambient_breeze_modifier.gd` | `scarf_glide_phase`, `wind_velocity`, `is_on_floor()`, `global_basis` | — | — | typed runner binding; reads pose-adjacent wind and scarf state |
| `levels/first_steps/environment/scripts/boulder_moss_response.gd` | `global_position`, `global_basis`, `current_state`, `is_on_floor()`, `resolved_planar_speed`, `get_slide_collision_count()`, `get_slide_collision()`, `get_rid()` | — | `pose_mod` contact queries | typed runner binding; detailed physics contacts |
| `levels/first_steps/environment/scripts/creek_vegetation.gd` | `global_position`, `get_active_water()` (null test), `is_on_floor()`, `current_state`, `get_real_velocity()` | — | `pose_mod` contact queries | `get_parent()` for level root; `wind_field`; typed runner export |
| `levels/first_steps/environment/scripts/root_bark_relief.gd` | `global_position` (runner found in `player` group and cast to `Node3D`) | — | — | untyped group lookup |
| `levels/first_steps/scripts/first_steps_valley_controller.gd` | `global_position`, `get_map_character_marker()` | `reset_for_respawn()`, assigns `global_rotation`, calls `reset_physics_interpolation()` | `camera_ctrl`, `touch_hud`, `expression_director` | typed runner path binding |
| `levels/first_steps/scripts/grove_opening_framing.gd` | `global_position` | — | `chibi_input.look_delta`, `camera_ctrl.yaw/pitch/reset_after_teleport()` | typed runner path binding |
| `levels/first_steps/terrain/valley_footsteps.gd` | `current_state`, `is_on_floor()`, `resolved_planar_speed`, `config.run_anim_threshold`, `get_active_water()` (passed to water selection, result tested only for null), `get_rid()` | — | `pose_mod` sole/contact queries; `visual_pivot.global_basis` | `ground_footstep_planted`, `ground_footsteps_reset`; typed runner argument |
| `levels/intro_home/intro_home.gd` | `global_position` | writes `collision_mask`, `global_position`, `rotation`, `velocity`; `reset_physics_interpolation()` | `camera_ctrl.yaw/reset_after_teleport()` | typed runner binding; opens world session with runner |
| `levels/nature_obstacle_course/controls/course_controls.gd` | `touch_hud.menu_open` | — | `touch_hud` | typed runner binding |
| `levels/nature_obstacle_course/fixtures/placement_spot.gd` | `is_inside_tree()` | `inventory.try_remove()` | — | `inventory.get_quantity()`; typed runner binding |
| `levels/nature_obstacle_course/nature_obstacle_course.gd` | `global_rotation`, `adaptive_grounded_movement` | changes `collision_shape`, profile flag, `global_rotation`, `reset_for_respawn()`, `wind_field`; consumes/removes `inventory` | `chibi_input`, `anim_ctrl`, `touch_hud`, `camera_ctrl`, `expression_director` | `get_node_or_null("ChibiRigBinder/ChibiCarryPresenter")`; `get_map_character_marker` is not used here; typed runner binding |
| `levels/rooftop_gym/scripts/rooftop_gym_controller.gd` | `global_position`, `global_transform`, `get_rid()`, `get_map_character_marker()` | assigns `wind_field`, `reset_for_respawn()` | `chibi_input`, `camera_ctrl`, `touch_hud`, `juice`; connects runner footstep signals | `find_children()`, `get_children()` and `get_parent()` in this file walk rooftop geometry, not runner children; typed runner binding |
| `levels/rooftop_gym/scripts/tower_fall_meter.gd` | `global_position`, `is_on_floor()`, `current_state` | — | `chibi_input.dive_held` | resolves a runner path and casts it |
| `settings/debug_bug_diagnostics.gd` | `current_state` (state event and snapshot), `global_position` (player position and map cell), `is_on_floor()`, `velocity`, `current_anim_label`, `flow_level` | — | `camera_ctrl`, `touch_hud` | player-group lookup, runner state signal, carry-presenter child lookup |
| `ui/emoji_picker.gd` | — | requests/releases expressions through `ExpressionDirector` | — | `setup(Node)` calls `get_node_or_null()` for `ExpressionDirector`, `ChibiInput`, and `TouchControlsHUD`; then uses their dynamic methods |
| `ui/hud/touch_controls.gd` | `has_method("get_map_character_marker")` | — | — | `try_bind_level_map_from_runner(Node)` walks `get_parent()` and binds a dynamic marker callback |
| `ui/menu/scripts/main_menu.gd` | — | — | expression warmup begin/end through `expression_director` | preloads/casts `ParkourController`; obtains it from the rooftop preview |

**Diagnostics migration status:** `_find_runner()` resolves a `ParkourController`, and its state event, position, state, grounded and map-cell observations now use the approved view. A non-controller player-group member produces no player snapshot. Velocity, animation label, flow, camera/HUD and carry-presenter observations remain outside this value-only contract.

### Runner scene placement

Production/playable scene references to `features/runner/chibi_runner.tscn` are in `features/water/examples/rocky_basin.tscn`, `levels/first_steps/blockout/grove_scale_study.tscn`, `levels/first_steps/first_steps_valley.tscn`, `levels/first_steps/grove_neutral_review.tscn`, `levels/intro_home/intro_home.tscn`, `levels/nature_obstacle_course/nature_obstacle_course.tscn`, and `levels/rooftop_gym/rooftop_parkour_gym.tscn`. The project also has runner scene instances in three `tests/fixtures/` scenes; those are not production readers.

The issue checklist’s example `levels/rooftop_gym/scripts/rooftop_reactions.gd` is stale: no such production script exists. Automatic reaction logic currently lives in `features/runner/expressions/scripts/runner_automatic_reactions.gd`, inside the runner boundary; it directly observes movement state and uses the runner-owned expression director.

The parallel camera and HUD change in #27 limits direct `camera_ctrl` and `touch_hud` access to the four level binding sites it names: First Steps Valley, Intro Home, Rooftop Gym, and Nature Obstacle Course. This #26 checkpoint records those dependencies and does not implement #27.

## Boundary test design and exceptions

Run `tests/test_runner_read_view.gd` to verify live values and the view’s lifetime. Run `tests/test_runner_read_boundary.gd` to check production scripts and scenes under `features/`, `levels/`, `settings/` and `ui/`. The scanner uses source patterns for typed references, aliases, player group queries, child lookups and dynamic reads. Computed names and arbitrary runtime dispatch still require review. Adding a scene instance of the preset is allowed.

Temporary allowlist reasons, each kept narrow by file and member:

- `features/stations/`: current station guards and entry requests; #28 owns the unified offer contract.
- Level, network and course reset paths: placement, `reset_for_respawn()`, physics interpolation reset and spawn transforms are commands whose typed surface is outside this read issue.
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
