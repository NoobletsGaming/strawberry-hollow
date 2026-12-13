# Frozen runner dependency inventory

## Snapshot and purpose

This inventory is against the approved frozen baseline `cda4c6c0286a6068181b6d2441a07abe8dbae69f` for issue [#126](https://github.com/NoobletsGaming/strawberry-hollow/issues/126). It records the code dependencies before migration work. It does not authorize behavior changes.

The playable runner is `features/runner/chibi_runner.tscn`, a `CharacterBody3D` whose script is `features/runner/movement/parkour_controller.gd`. The controller owns translation, capsule movement, contacts and movement state; presentation and input are wired through separate runner children. The runner is therefore not a drop-in third-party controller package. Its largest external runtime dependencies are the Godot State Charts add-on, Phantom Camera, the Godot Jolt physics backend, and checked-in retargets from Quaternius UAL1/UAL2.

## External and engine dependencies

| Dependency | Runtime use and wiring | What must be held fixed / hidden dependency |
| --- | --- | --- |
| Godot 4.7.2 | Project declares feature `4.7`; benchmark docs name 4.7.2. Runner uses Godot `CharacterBody3D`, `AnimationTree`, `SkeletonModifier3D`, `PhysicsServer3D`/physics queries, rendering, audio and input APIs. | Use the same engine build for a matched baseline. Project version string alone does not pin an executable build. |
| Godot State Charts 0.22.5 | Enabled editor plugin `addons/godot_state_charts/plugin.cfg`. `chibi_runner.tscn` attaches `state_chart.gd`, `compound_state.gd`, `atomic_state.gd`, and `transition.gd`; root state groups contain Locomotion, vault, wall run, slide, swim, ledge, climbing and station states. `ParkourController.transition_to()` sends `to_<snake_case state>` events. Multiple atomic states share one `atomic_state.gd` script; this is a scene-level handler alias, not multiple movement implementations. | Scene instantiation needs the add-on scripts/classes. State event names and state-node hierarchy are integration contracts even though movement decisions live in `ParkourController`. |
| Phantom Camera 0.12 | Enabled plugin and `/root/PhantomCameraManager` autoload. Runner includes `MainCamera3D/PhantomCameraHost`, parkour and climb cameras, and `ChibiCameraController`; controller changes camera mode, framing, underwater environment and damping. | Camera yaw, pitch, reset, priority and post-physics smoothing affect view and camera-relative input. A direct runner fixture still needs the autoload or equivalent project boot. |
| Quaternius Universal Animation Library 1 and 2 | Source packs `UAL1_Source/` and `UAL2_Source/` are external to the project. The checked-in runtime library `assets/characters/animations/chibi_ual_library.tres` contains 115 selected, retargeted `.res` clips. `ual_import_manifest.json` records source SHA-256 values, CC0-1.0 provenance, rest-pose and retarget rules. | Normal runtime playback needs the checked-in library and Chibi GLB; regeneration requires the external packs, generator `tools/generate_chibi_ual_library.gd`, and Godot 4.7.2. Do not treat source bundles as present in a clean clone. |

### Animation aliases and fallback paths

- Runtime library ID is `ual`; source clips are addressed as `ual/<clip>`. The runner's `ChibiAnimController` resolves forward walk and jog from `ual/Walk_Fwd` and `ual/Jog_Fwd`, falling back to the built-in `Anim_Chibi_*` clips when a source clip is unavailable.
- Adaptive traversal copies selected UAL root-motion clips into a second runtime library named `adaptive` and removes only each copied `root` bone track. This keeps the UAL source clip intact while the movement controller owns root translation/facing. These are runtime-generated aliases; there is no `adaptive` source library on disk.
- `STATE_TO_ANIM` maps movement labels such as `SpeedVault`, `MantleUp`, `WallRunL/R`, `RopeHang`, and `RopeSwing` to the runner's `Anim_Chibi_*` aliases. Do not compare only source UAL clip names when auditing animation playback.
- `Slide_Enter` in the selected library maps to UAL2 source clip `Slide_Start`; this source-name mismatch is explicitly present in the checked-in selection/manifest.
- Exact clip selection, source bundle, and source clip are recoverable from `ual_selection.json`; the generated manifest adds hashes and bone coverage. The binary resources remain the runtime evidence.


See [Gym replay instructions](gym.md) for current verification.
