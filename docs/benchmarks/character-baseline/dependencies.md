# Frozen runner dependency and test-access inventory

## Snapshot and purpose

This inventory is against the approved frozen baseline `cda4c6c0286a6068181b6d2441a07abe8dbae69f` for issue [#126](https://github.com/NoobletsGaming/strawberry-hollow/issues/126). It records the code and test surface before migration work. It does not authorize behavior changes.

The playable runner is `features/runner/chibi_runner.tscn`, a `CharacterBody3D` whose script is `features/runner/movement/parkour_controller.gd`. The controller owns translation, capsule movement, contacts and movement state; presentation and input are wired through separate runner children. The runner is therefore not a drop-in third-party controller package. Its largest external runtime dependencies are the Godot State Charts add-on, Phantom Camera, the Godot Jolt physics backend, and checked-in retargets from Quaternius UAL1/UAL2.

## External and engine dependencies

| Dependency | Runtime use and wiring | What must be held fixed / hidden dependency |
| --- | --- | --- |
| Godot 4.7.2 | Project declares feature `4.7`; benchmark docs name 4.7.2. Runner uses Godot `CharacterBody3D`, `AnimationTree`, `SkeletonModifier3D`, `PhysicsServer3D`/physics queries, rendering, audio and input APIs. | Use the same engine build for a matched baseline. Project version string alone does not pin an executable build. |
| Jolt Physics | `project.godot`: `[physics] 3d/physics_engine="Jolt Physics"`; common physics interpolation is enabled. `ChibiRunner` collision layer is Player (2), mask is World + Water (5); traversal queries separately include World and Climbable (1 and 3). | Engine backend, tick rate (60 Hz), collision layers, shapes and interpolation affect results. `tests/test_nature_obstacle_course_session.gd` also inspects reset/physics state directly. |
| Godot State Charts 0.22.5 | Enabled editor plugin `addons/godot_state_charts/plugin.cfg`. `chibi_runner.tscn` attaches `state_chart.gd`, `compound_state.gd`, `atomic_state.gd`, and `transition.gd`; root state groups contain Locomotion, vault, wall run, slide, swim, ledge, climbing and station states. `ParkourController.transition_to()` sends `to_<snake_case state>` events. Multiple atomic states share one `atomic_state.gd` script; this is a scene-level handler alias, not multiple movement implementations. | Scene instantiation needs the add-on scripts/classes. State event names and state-node hierarchy are integration contracts even though movement decisions live in `ParkourController`. |
| Phantom Camera 0.12 | Enabled plugin and `/root/PhantomCameraManager` autoload. Runner includes `MainCamera3D/PhantomCameraHost`, parkour and climb cameras, and `ChibiCameraController`; controller changes camera mode, framing, underwater environment and damping. | Camera yaw, pitch, reset, priority and post-physics smoothing affect view and camera-relative input. A direct runner fixture still needs the autoload or equivalent project boot. |
| Terrain3D 1.1.0 (Nature Course scene dependency) | Enabled plugin; the course scene owns Terrain3D data and a Terrain3D node. This is not a ParkourController dependency, but normal course replay needs the scene's terrain resource. | Keep the same imported terrain data and plugin build in route comparisons; no terrain generation or settings change belongs in a movement-only comparison. |
| Quaternius Universal Animation Library 1 and 2 | Source packs `UAL1_Source/` and `UAL2_Source/` are external to the project. The checked-in runtime library `assets/characters/animations/chibi_ual_library.tres` contains 115 selected, retargeted `.res` clips. `ual_import_manifest.json` records source SHA-256 values, CC0-1.0 provenance, rest-pose and retarget rules. | Normal runtime playback needs the checked-in library and Chibi GLB; regeneration requires the external packs, generator `tools/generate_chibi_ual_library.gd`, and Godot 4.7.2. Do not treat source bundles as present in a clean clone. |

### Animation aliases and fallback paths

- Runtime library ID is `ual`; source clips are addressed as `ual/<clip>`. The runner's `ChibiAnimController` resolves forward walk and jog from `ual/Walk_Fwd` and `ual/Jog_Fwd`, falling back to the built-in `Anim_Chibi_*` clips when a source clip is unavailable.
- Adaptive traversal copies selected UAL root-motion clips into a second runtime library named `adaptive` and removes only each copied `root` bone track. This keeps the UAL source clip intact while the movement controller owns root translation/facing. These are runtime-generated aliases; there is no `adaptive` source library on disk.
- `STATE_TO_ANIM` maps movement labels such as `SpeedVault`, `MantleUp`, `WallRunL/R`, `RopeHang`, and `RopeSwing` to the runner's `Anim_Chibi_*` aliases. Do not compare only source UAL clip names when auditing animation playback.
- `Slide_Enter` in the selected library maps to UAL2 source clip `Slide_Start`; this source-name mismatch is explicitly present in the checked-in selection/manifest.
- Exact clip selection, source bundle, and source clip are recoverable from `ual_selection.json`; the generated manifest adds hashes and bone coverage. The binary resources remain the runtime evidence.

## Runtime wiring and required test path

The runner scene serializes these direct child bindings on `ParkourController`: `StateChart`, `ChibiInput`, `ChibiCameraController`, `ChibiAnimController`, `ChibiJuice`, `CollisionShape3D`, `VisualPivot`, and `TouchControlsHUD`. `ChibiRigBinder` binds the imported `assets/characters/chibi_runner.glb` rig, animation player/tree and pose modifier. The GLB contains the target `Armature/Skeleton3D`; UAL retargeting targets its 35 bones. `ChibiPoseModifier` performs contact and pose corrections after animation evaluation.

Movement also talks to local feature contracts rather than only the runner subtree:

- Wall climbing: `WallClimbMotion`, `WallClimbGeometry`, `WallClimbCapability`, authored climbable collision, contact snapshots and support-local frames.
- Ledge transfer: `ParkourLedgeTransfer`, `ParkourLedgeAnchorOffer`, collision-backed support and typed contact snapshot.
- Water and wind: `WaterBody3D`/course `CurrentWater`, `ChibiSwimController`, and optional `RunnerWindField3D` provider. The Nature Course binds its local `WindField` directly to `runner.wind_field`.
- Stations: balance beam/rope, poles, lines, swings and trampoline scripts/scenes. They participate through group, metadata, collision and method contracts.
- Pickup and carry: `PickupItem`, `ItemDefinition`, `PlayerInventory`, `PlayerHotbar`, the local river-pebble pickup, `ChibiCarryPresenter`, and the course placement spot. The course uses normal reach/pickup and `F` placement input.
- Nature Course reset: `levels/nature_obstacle_course/nature_obstacle_course.gd` owns checkpoint selection, runner reset, course fixture reset, wind binding, local reactions and visit-local controls. The moving platform and rotating grip expose resettable phase methods.

The project boot path also instantiates the autoloads listed in `project.godot`: `SaveHub`, `GameSettings`, `DebugBugReporter`, `ColonyLan`, `WorldClock`, `PhantomCameraManager`, and `SimpleGrass`. `ChibiInput` and Atlas settings read `GameSettings`; `PhantomCameraManager` belongs to the camera integration. The Nature Course opens a `LivingWorld` session but intentionally is not a world-time level and does not register movement state with `SaveHub`; the session regression seeds those globals and asserts its visit leaves the clock save untouched. `Terrain3D` (1.1.0) and `SimpleGrassTextured` (enabled project add-on/autoload) are course-rendering dependencies around the movement test, not replacements for runner movement logic.

Normal replay launches `project.godot`'s configured startup loader, clicks Title Play, selects the Nature Course pin in Roaming Atlas, then clicks postcard Play. The standalone course scene is useful for focused tests but does not verify the actual entry path. The Atlas integration already follows this path in `tests/test_nature_atlas_flow.gd`.

## Input and replay commands

The recorder maps PascalCase labels such as FlatApproach and WindAndMotion to the scene's snake_case checkpoint IDs. A custom-position case resets to the checkpoint selected by the preceding reference row before teleport and settle; this keeps camera reset metadata identical when a case is run by itself. Every tick waits for the next physics frame and one process frame and asserts Engine.get_physics_frames() advanced by exactly one. Run it with Godot's --fixed-fps 60. When --frames is enabled, it calls RenderingServer.force_draw(false) before reading a frame; it does not wait on frame_post_draw.

From the project root, run each profile in a separate process. The frames directory must already exist; --output accepts an absolute JSONL path. Omit --frames for faster data-only replay.

```sh
mkdir -p /tmp/chibi-runner-frames
HOME="$(mktemp -d)" godot --fixed-fps 60 --path . --script res://tools/character_baseline/course_inputs.gd -- --output=/tmp/runner-adaptive.jsonl --frames=/tmp/chibi-runner-frames
HOME="$(mktemp -d)" godot --fixed-fps 60 --path . --script res://tools/character_baseline/course_inputs.gd -- --nature-baseline --output=/tmp/runner-baseline.jsonl --frames=/tmp/chibi-runner-frames
```

To isolate a reference row while preserving the same preceding checkpoint and camera, append --case=current-crossing (or another exact case name) after --. The JSONL includes tick timestamps, state and animation/tree node, input step, transforms, movement speed, contacts, fixture phase, pebble inventory, placement result, and optional frame path.

The project input map defines `move_forward/back/left/right`, `jump`, `slide_roll`, `pick_up` and `sprint`. Keyboard aliases are WASD, Space, C, E and Shift respectively; the actions also include arrow keys and the documented gamepad equivalents. Mouse/touch camera input is consumed separately by `ChibiInput`. The course's contextual placement action is physical **F**, handled by `CourseControls._input`; it is not an InputMap action. Do not encode placement as an invented `place` action.

The 13 established scenarios and timings are in `docs/benchmarks/nature-obstacle-course/reference-inputs.json`. Each row resets to a named checkpoint or a supplied feet position; custom positions settle for 18 ticks. Replays run at 60 physics ticks per second. For the existing developer profile switch, launch Baseline after Godot's `--` separator with `--nature-baseline`; ordinary Atlas Play selects Adaptive. `tests/test_nature_atlas_flow.gd` documents the real launch route, and `levels/nature_obstacle_course/fixture_record.md` documents matched reset, camera, fixture phase, and contact observations.

The [comparison rules](README.md) use actual per-case transforms and fixture phases. Wall-clock timestamps diagnose stalls. Relative physics ticks drive comparisons. No randomness was identified in the moving fixtures.

## Consumers outside the runner

The following source index lists direct references to `ParkourController` or the entry scene. The last column shows review candidates from common runner variable names and explicitly typed aliases. Include dynamic calls, scene exports, callbacks and signals in the #26 boundary review before treating this as an allowlist.

| Script | Candidate members |
| --- | --- |
| `features/building/view/build_view.gd` | `global_position`, `touch_hud` |
| `features/fairies/grove/grove_morning_director.gd` | `global_position` |
| `features/network/session_lan/lan_region_session.gd` | `camera_ctrl`, `chibi_input`, `get_map_character_marker`, `get_parent`, `global_transform`, `hotbar`, `inventory`, `reset_for_respawn`, `reset_physics_interpolation`, `touch_hud` |
| `features/sky/debug/sky_preview.gd` | `chibi_input`, `touch_hud` |
| `features/sky/world_sky.gd` | `camera_ctrl` |
| `features/stations/balance_beam/scripts/parkour_balance_beam.gd` | `add_child`, `collision_layer`, `config`, `current_state`, `global_position`, `set_meta`, `try_enter_balance_beam` |
| `features/stations/line/scripts/parkour_line.gd` | `get_capsule_center`, `is_on_floor`, `try_enter_parkour_line` |
| `features/stations/pole/scripts/parkour_pole.gd` | `add_child`, `collision_layer`, `config`, `current_state`, `global_position`, `set_meta`, `try_enter_pole_perch` |
| `features/stations/rope_swing/scripts/parkour_rope_swing.gd` | `get_capsule_center`, `try_enter_rope_swing` |
| `features/stations/trampoline/scripts/parkour_trampoline.gd` | `config`, `current_state`, `global_position`, `trigger_trampoline_bounce` |
| `features/vegetation/plant_response/plant_proximity_response.gd` | `config`, `get_active_water`, `global_basis`, `global_position`, `wind_field`, `y` |
| `features/vegetation/raised_meadow/raised_meadow.gd` | Type or scene binding |
| `features/vegetation/reactive_grass/reactive_grass_interaction.gd` | `add_child`, `get_global_transform_interpolated` |
| `levels/first_steps/course/scripts/wind_overlook_controller.gd` | `global_position`, `is_on_floor`, `wind_field` |
| `levels/first_steps/environment/scripts/ambient_breeze.gd` | Type or scene binding |
| `levels/first_steps/environment/scripts/ambient_breeze_modifier.gd` | `global_basis`, `is_on_floor`, `scarf_glide_phase`, `wind_velocity` |
| `levels/first_steps/environment/scripts/boulder_moss_response.gd` | `current_state`, `get_rid`, `get_slide_collision`, `get_slide_collision_count`, `global_basis`, `global_position`, `is_on_floor`, `pose_mod`, `resolved_planar_speed` |
| `levels/first_steps/environment/scripts/creek_vegetation.gd` | `current_state`, `distance_squared_to`, `get_active_water`, `get_parent`, `get_real_velocity`, `global_position`, `is_on_floor`, `pose_mod`, `wind_field`, `y` |
| `levels/first_steps/scripts/first_steps_valley_controller.gd` | `camera_ctrl`, `expression_director`, `get_map_character_marker`, `global_position`, `global_rotation`, `reset_for_respawn`, `reset_physics_interpolation`, `touch_hud` |
| `levels/first_steps/scripts/grove_opening_framing.gd` | `camera_ctrl`, `chibi_input`, `global_position` |
| `levels/first_steps/terrain/valley_footsteps.gd` | `config`, `current_state`, `get_active_water`, `get_rid`, `ground_footstep_planted`, `ground_footsteps_reset`, `is_on_floor`, `pose_mod`, `resolved_planar_speed`, `visual_pivot` |
| `levels/intro_home/intro_home.gd` | `camera_ctrl`, `collision_mask`, `global_position`, `reset_physics_interpolation`, `rotation`, `velocity` |
| `levels/nature_obstacle_course/controls/course_controls.gd` | `touch_hud` |
| `levels/nature_obstacle_course/fixtures/placement_spot.gd` | `inventory`, `is_inside_tree` |
| `levels/nature_obstacle_course/nature_obstacle_course.gd` | `adaptive_grounded_movement`, `anim_ctrl`, `camera_ctrl`, `chibi_input`, `collision_shape`, `expression_director`, `get_node_or_null`, `global_rotation`, `inventory`, `reset_for_respawn`, `touch_hud`, `wind_field` |
| `levels/rooftop_gym/scripts/rooftop_gym_controller.gd` | `camera_ctrl`, `chibi_input`, `expression_director`, `find_children`, `get_children`, `get_map_character_marker`, `get_parent`, `get_rid`, `global_position`, `global_transform`, `ground_footstep_planted`, `ground_footsteps_reset`, `juice`, `reset_for_respawn`, `touch_hud`, `wind_field` |
| `levels/rooftop_gym/scripts/tower_fall_meter.gd` | `chibi_input`, `current_state`, `global_position`, `is_on_floor` |
| `ui/menu/scripts/main_menu.gd` | `expression_director` |

## Private test access inventory

GDScript underscore names are private by convention only. The following tests inspect private implementation details or call private methods directly, so those names are de facto test interfaces. A refactor that removes/renames them will need to update these tests or introduce an intentional test seam.

| Test area | Private access currently used | Why it matters |
| --- | --- | --- |
| `tests/test_shared_parkour.gd` | `ParkourController._ledge_transfer`, `_wall_climb`; transfer's `can_request_manual_catch()`; wall motion `_elapsed`/`_duration` | Ledge jump/catch gating and wall reach timing. |
| `tests/test_adaptive_wall_climb_motion.gd`, `tests/test_nature_course_grip_routes.gd` | `ParkourController._try_mount_wall`, `_wall_climb`; motion `_adaptive_surface`, `_face`, `_select_stance`, `_feet_for_grip`, `_tip`, `_point_clear`, `_can_reach`, `_clear_path`, `_contact_is_live`, `_make_hand_contacts`, `_planned`, `_lead`, `_elapsed`, `_duration`, `_start`, `_finish`, `_reach_reversing`, `_corner_reversing`, `_shape_at`, `_face_from_underside_contact`, `_wall_capability`; `ChibiPoseModifier._wall_locked_supports`, `_wall_locked_frames`, `_wall_weights`, `_wall_limb_locked`, `_wall_pose_blend`, `_arms`, `_leg_bones`, `_pelvis_bone`, `_spine_bone`, `_head_bone` | These tests inspect mount decisions, moving support reach/cancel/reversal, end-of-pose contact and exact IK support. This is the broadest private seam. |
| `tests/test_wall_climb_geometry.gd` | `WallClimbGeometry._local_normal_to_world` | Verifies transformed normals on moving supports. |
| `tests/test_adaptive_grounded_collision.gd` | `_set_capsule_slide`, `_adaptive_support_path_clear`, `_update_adaptive_duck_state` | Isolates capsule and low-clearance collision behavior. |
| `tests/test_nature_adaptive_stop_duck_contacts.gd` | `ChibiPoseModifier._adaptive_duck_weight`, `_ground_feet`, `_raycast_walkable_ground`, `_adaptive_support_velocity` | Measures duck contact, support velocity and final-pose soles. |
| `tests/test_nature_adaptive_profile.gd` | `ChibiInput._notification`, dynamic call to `_input` | Tests focus loss and camera-facing input guard. |
| `tests/test_nature_obstacle_course_session.gd` | Runner `_set_capsule_slide`, `_nearest_pickup`; `TouchControlsHUD._course_pause_page`, `_journal`; `PauseJournal._active_page`, `_course_overlay`, `_course_tab`, `_resume_button`, `_tab_buttons`; `ChibiInput._mouse_accum`, `_touch_move`, `_touch_look_accum`, `_touch_jump_held`, `_touch_slide_held`, `_touch_pickup_queued`, `_ignore_gamepad_look_until_neutral`, `_held_at_resume`, `_guarded_movement_actions`; `ChibiCameraController._zoom_amount`; reaction `_state_elapsed`/`_context_elapsed`; course `_refresh_controls`; pickup `_taken`; carry presenter `_hand_targets_world`/`_pose_weight`; `WorldClock._saved_state` through string-based setter | Verifies local reset, input cleanup, pause lifetime, save isolation, carry and scene teardown. It combines production-flow checks with white-box state checks. |

The initial scan command used for this inventory is:

```sh
rg -n '\._[A-Za-z][A-Za-z0-9_]*|\.call\("_|\.get\("_|\.set\("_' \
  tests/test_shared_parkour.gd tests/test_adaptive_wall_climb_motion.gd \
  tests/test_nature_course_grip_routes.gd tests/test_wall_climb_geometry.gd \
  tests/test_adaptive_grounded_collision.gd \
  tests/test_nature_adaptive_stop_duck_contacts.gd \
  tests/test_nature_adaptive_profile.gd tests/test_nature_obstacle_course_session.gd
```

The list above records the movement/runner-specific direct access. It is not a repository-wide scan of unrelated HUD or station tests. A wider repeatable inventory is:

```sh
rg -n '\._[A-Za-z][A-Za-z0-9_]*|\.call\("_|\.get\("_|\.set\("_' tests
```

## Verification commands and gaps

Read-only source inventory commands:

```sh
rg -n 'class_name|preload\(|load\(|get_node\(|state_chart|PhantomCamera|AnimationTree' \
  features/runner project.godot
rg -n 'source_packs|sha256|source_clip|runtime_name|license' \
  assets/characters/animations/ual_import_manifest.json \
  assets/characters/animations/ual_selection.json
rg -n '3d/physics_engine|physics_interpolation|renderer/rendering_method|editor_plugins|autoload' project.godot
```

See the [verification record](README.md) for observed results. External UAL source archives were not re-downloaded. Confirm usage rights and the final portable manifest under #131.
