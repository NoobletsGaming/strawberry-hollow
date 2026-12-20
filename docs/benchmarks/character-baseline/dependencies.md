# Frozen runner dependency and test-access inventory

> Historical record. For the retired runner and comparison fixtures, use the linked baseline revision or the [last pre-retirement tree](https://github.com/NoobletsGaming/strawberry-hollow/tree/643829d). Current checks use the [Adaptive Gym](../../../tests/test_rooftop_adaptive_gym.gd).

## Snapshot and purpose

This inventory is against the approved frozen baseline `cda4c6c0286a6068181b6d2441a07abe8dbae69f` for issue [#126](https://github.com/NoobletsGaming/strawberry-hollow/issues/126). It records the code and test surface before migration work. It does not authorize behavior changes.

The playable runner is `features/runner/chibi_runner.tscn`, a `CharacterBody3D` whose script is `features/runner/movement/parkour_controller.gd`. The controller owns translation, capsule movement, contacts and movement state; presentation and input are wired through separate runner children. The runner is therefore not a drop-in third-party controller package. Its largest external runtime dependencies are the Godot State Charts add-on, Phantom Camera, the Godot Jolt physics backend, and checked-in retargets from Quaternius UAL1/UAL2.

## External and engine dependencies

| Dependency | Runtime use and wiring | What must be held fixed / hidden dependency |
| --- | --- | --- |
| Godot 4.7.2 | Project declares feature `4.7`; benchmark docs name 4.7.2. Runner uses Godot `CharacterBody3D`, `AnimationTree`, `SkeletonModifier3D`, `PhysicsServer3D`/physics queries, rendering, audio and input APIs. | Use the same engine build for a matched baseline. Project version string alone does not pin an executable build. |
| Jolt Physics | `project.godot`: `[physics] 3d/physics_engine="Jolt Physics"`; common physics interpolation is enabled. `ChibiRunner` collision layer is Player (2), mask is World + Water (5); traversal queries separately include World and Climbable (1 and 3). | Engine backend, tick rate (60 Hz), collision layers, shapes and interpolation affect results. |
| Godot State Charts 0.22.5 | Enabled editor plugin `addons/godot_state_charts/plugin.cfg`. `chibi_runner.tscn` attaches `state_chart.gd`, `compound_state.gd`, `atomic_state.gd`, and `transition.gd`; root state groups contain Locomotion, vault, wall run, slide, swim, ledge and station states. `ParkourController.transition_to()` sends `to_<snake_case state>` events. Multiple atomic states share one `atomic_state.gd` script; this is a scene-level handler alias, not multiple movement implementations. | Scene instantiation needs the add-on scripts/classes. State event names and state-node hierarchy are integration contracts even though movement decisions live in `ParkourController`. |
| Phantom Camera 0.12 | Enabled plugin and `/root/PhantomCameraManager` autoload. Runner includes `MainCamera3D/PhantomCameraHost`, parkour and climb cameras, and `ChibiCameraController`; controller changes camera mode, framing, underwater environment and damping. | Camera yaw, pitch, reset, priority and post-physics smoothing affect view and camera-relative input. A direct runner fixture still needs the autoload or equivalent project boot. |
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

- Wall climbing: removed in #284. Climbable walls, including the Climb Tower, are ordinary ledges handled by ledge transfer.
- Ledge transfer: `ParkourLedgeTransfer`, `ParkourLedgeAnchorOffer`, collision-backed support and typed contact snapshot.
- Water and wind: `WaterBody3D`/level `CurrentWater`, `ChibiSwimController`, and optional `RunnerWindField3D` provider.
- Stations: balance beam/rope, poles, lines, swings and trampoline scripts/scenes. They participate through group, metadata, collision and method contracts.
- Pickup and carry: `PickupItem`, `ItemDefinition`, `PlayerInventory`, `PlayerHotbar`, level-authored pickups, and `ChibiCarryPresenter`.

At the time of this baseline, the project boot path instantiated the autoloads listed in `project.godot`: `SaveHub`, `GameSettings`, `DebugBugReporter`, `ColonyLan`, `WorldClock`, `PhantomCameraManager`, and `SimpleGrass`. `ChibiInput` and Atlas settings read `GameSettings`; `PhantomCameraManager` belongs to the camera integration. `Terrain3D` (1.1.0) supplies terrain rendering. The grass autoload recorded in this baseline was removed during #252.

## Consumers outside the runner

The following source index lists direct references to `ParkourController` or the entry scene. The last column shows review candidates from common runner variable names and explicitly typed aliases. Include dynamic calls, scene exports, callbacks and signals in the #26 boundary review before treating this as an allowlist.

| Script | Candidate members |
| --- | --- |
| `features/building/view/build_view.gd` | `global_position`, `touch_hud` |
| `features/fairies/grove/grove_morning_director.gd` | `global_position` |
| `features/network/session_lan/lan_region_session.gd` | `camera_ctrl`, `chibi_input`, `get_map_character_marker`, `get_parent`, `global_transform`, `hotbar`, `inventory`, `reset_for_respawn`, `reset_physics_interpolation`, `touch_hud` |
| `features/sky/debug/sky_preview.gd` | `chibi_input`, `touch_hud` |
| `features/sky/world_sky.gd` | `camera_ctrl` |
| `features/stations/balance/beam/parkour_balance_beam.gd` | `add_child`, `collision_layer`, `config`, `current_state`, `global_position`, `set_meta`, `try_enter_balance_beam` |
| `features/stations/line/parkour_line.gd` | `get_capsule_center`, `is_on_floor`, `try_enter_parkour_line` |
| `features/stations/perch/parkour_pole.gd` | `add_child`, `collision_layer`, `config`, `current_state`, `global_position`, `set_meta`, `try_enter_pole_perch` |
| `features/stations/swing/parkour_rope_swing.gd` | `get_capsule_center`, `try_enter_rope_swing` |
| `features/stations/trampoline/parkour_trampoline.gd` | `config`, `current_state`, `global_position`, `trigger_trampoline_bounce` |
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
| `levels/rooftop_gym/scripts/rooftop_gym_controller.gd` | `camera_ctrl`, `chibi_input`, `expression_director`, `find_children`, `get_children`, `get_map_character_marker`, `get_parent`, `get_rid`, `global_position`, `global_transform`, `ground_footstep_planted`, `ground_footsteps_reset`, `juice`, `reset_for_respawn`, `touch_hud`, `wind_field` |
| `levels/rooftop_gym/scripts/tower_fall_meter.gd` | `chibi_input`, `current_state`, `global_position`, `is_on_floor` |
| `ui/menu/scripts/main_menu.gd` | `expression_director` |

## Private test access inventory

GDScript underscore names are private by convention only. The following tests inspect private implementation details or call private methods directly, so those names are de facto test interfaces. A refactor that removes/renames them will need to update these tests or introduce an intentional test seam.

| Test area | Private access currently used | Why it matters |
| --- | --- | --- |
| `tests/test_shared_parkour.gd` | `ParkourController._ledge_transfer`; transfer's `can_request_manual_catch()` | Ledge jump/catch gating. |
| `tests/test_adaptive_wall_climb_motion.gd` (removed in #284) | `ParkourController._try_mount_wall`, `_wall_climb`; motion `_adaptive_surface`, `_face`, `_select_stance`, `_feet_for_grip`, `_tip`, `_point_clear`, `_can_reach`, `_clear_path`, `_contact_is_live`, `_make_hand_contacts`, `_planned`, `_lead`, `_elapsed`, `_duration`, `_start`, `_finish`, `_reach_reversing`, `_corner_reversing`, `_shape_at`, `_face_from_underside_contact`, `_wall_capability`; `ChibiPoseModifier._wall_locked_supports`, `_wall_locked_frames`, `_wall_weights`, `_wall_limb_locked`, `_wall_pose_blend`, `_arms`, `_leg_bones`, `_pelvis_bone`, `_spine_bone`, `_head_bone` | This test inspects mount decisions, moving support reach/cancel/reversal, end-of-pose contact and exact IK support. This is the broadest private seam. |
| `tests/test_wall_climb_geometry.gd` (removed in #284) | `WallClimbGeometry._local_normal_to_world` | Verifies transformed normals on moving supports. |
| `tests/test_adaptive_grounded_collision.gd` | `_set_capsule_slide`, `_adaptive_support_path_clear`, `_update_adaptive_duck_state` | Isolates capsule and low-clearance collision behavior. |

The initial scan command used for this inventory is:

```sh
rg -n '\._[A-Za-z][A-Za-z0-9_]*|\.call\("_|\.get\("_|\.set\("_' \
  tests/test_shared_parkour.gd tests/test_adaptive_wall_climb_motion.gd \
  tests/test_wall_climb_geometry.gd tests/test_adaptive_grounded_collision.gd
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
