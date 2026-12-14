# Portable Chibi player

`chibi_player.tscn` is a ready-to-play `ChibiPlayer` scene. Its root composes
the bare `Chibi` actor, a `CameraRig`, and optional local input. The actor and
its `ShCharacter3D` motor own movement; the wrapper samples controls and
presents the camera. The bare `chibi.tscn` stays usable by callers that provide
movement intent.

## Install and run

Use Godot 4.7.2 with the Mobile renderer, `sh_character` 0.2.0, and `sh_fsm` at
`cda4c6c`. Copy the paths in [`install_manifest.json`](install_manifest.json)
into the new project, including the `.import` and `.uid` companions. The GLB
contains the model and animations; `import_chibi_runner.gd` sets its
vertex-color import flags. No plugin registration, autoload, game level, UI, or
service is required.

Copy `tests/character_portability/portable_demo.tscn` and
`tests/character_portability/portable_demo.gd` to the same paths in the project,
set the main scene to the demo, and run a clean editor import. The course has a
start floor, ramp, wall, raised platform, and lower landing. It also includes a
bare Chibi alongside the playable wrapper.

The repository proves the clean install, controls, animation setup, reset,
missing dependency diagnostic, and exported pack with:

```sh
godot --headless --path . --script res://tests/run_all.gd -- --only test_chibi_player_portability.gd
```

## Use the wrapper

```gdscript
var player := preload("res://features/character/chibi_player.tscn").instantiate() as ChibiPlayer
add_child(player)
player.set_controls_enabled(true)

player.set_touch_move(Vector2(0.0, -1.0)) # negative Y moves forward
player.look_by(Vector2(12.0, -4.0))       # touch drag in pixels
player.set_touch_actions(true, false)     # jump held; slide/roll released
player.reset_player()
```

`ChibiPlayer.chibi` references the motor node named `Chibi`.
`set_controls_enabled(bool)` suppresses movement and camera input and clears
held touch input when disabled. `reset_player()` restores the authored entry
transform and clears motion. Touch methods let a host provide another input
adapter. Set the exported `capture_pointer_on_ready` to `false` when a host
owns pointer policy.

One wrapper claims local input and the active camera per viewport. Other
wrappers stay inert; bare actors never claim them. Defaults are added only for
missing project actions, so existing bindings remain intact.

| Control | Default |
| --- | --- |
| Move | WASD/arrows; gamepad left stick |
| Walk | Hold Shift |
| Jump / slide-roll | Space / C or Ctrl; gamepad A / B |
| Look | Captured mouse; gamepad right stick |
| Cursor / zoom | Escape releases; click recaptures; wheel zooms |
| Reset | R; gamepad Back or Start |

The wrapper uses camera yaw for movement, including while the right mouse
button is down. Forward input starts turning the body immediately. Lateral input
turns the body continuously toward travel from the first step. Only
backward turns wait for 300 ms. Body rotation never
changes the camera. The view eases toward the requested heading as in Rooftop
Gym. The host calls `set_camera_settings(sensitivity, invert_y)` to apply
the player's look preferences. Use `look_by` for touch drag deltas.

## Actor and animation interface

`chibi.tscn` contains the `ShCharacter3D` motor, model, `AnimationTree`, and
`ChibiAnimationPresenter`. It has no camera or input owner. Use
`ShCharacter3D.set_intent(direction, jump, slide, facing_direction)` to
provide world-space motion. Omit the last argument for travel-facing movement.
The presenter reads resolved `motion_updated(ShCharacterSnapshot)` values and
poses the rig; the motor remains the sole owner of body position.

The presenter mounts these stable keys in the per-instance `chibi` animation
library. `clip_overrides` accepts compatible `Animation` resources keyed by
these names; assign overrides before the scene enters the tree.

| Key | Default source in Character Practice | Use |
| --- | --- | --- |
| `Idle` | `Anim_Chibi_Idle` | Stationary |
| `Walk_*` | Practice loops | Eight walking directions |
| `Jog_*` | UAL plus Practice left/right | Eight jogging directions |
| `Run_Fwd` | `Anim_Chibi_Run` | Forward run |
| Other `Run_*` | Practice loops | Lateral, backward and diagonal running |
| `Push_L/R`, `Brake_L/R`, `Plant_L/R` | Practice one-shots | Left or right support |
| `Pivot_Left/Right` | UAL turn poses | Optional poses, excluded from moving turns |
| `Jump_Start`, `Jump` | `Anim_Chibi_JumpStart`, `Anim_Chibi_FallLoop` | Takeoff and fall |
| `Jump_Land` | `Anim_Chibi_LandSoft` | Landing |
| `Slide`, `LandRoll` | `Anim_Chibi_Slide`, `Anim_Chibi_LandRoll` | Slide and roll |

Directions use the suffixes `Fwd`, `Back`, `Left`, `Right`, `FL`, `FR`,
`BL` and `BR`. For full playback, copy `assets/characters/animations/practice/`,
`assets/characters/animations/chibi_ual_library.tres` and the UAL `clips/`
folder at their existing paths. The minimal manifest uses the embedded
run as a fallback. Set `use_ual_library` to false to omit UAL. Per-instance
overrides take priority over the Practice, UAL and embedded clips.

The presenter blends the three directional spaces at 1.8, 3.2 and 4.8 m/s.
Resolved distance advances a shared stride phase. Direction changes blend
over a quarter cycle. A sharp grounded redirect layers a plant and push on
the legs, pelvis and lower spine while the gait keeps running. The closer
foot contact in the stride cycle selects the side. Releasing or redirecting
again interrupts the accent. A missing pair of clips leaves the gait intact.
Only a forward start from rest uses a full-body push.

The presenter exposes `cut_accent_side` (L or R), `cut_accent_stage`
(plant or push) and `cut_accent_serial` (trigger count) for diagnostics.
The side and stage clear when the accent ends.

The supplied
UAL jog uses the matching Practice walk arm tracks, aligned at foot contact
to clear the jacket. This is applied to local copies only. Custom jog
overrides retain their authored arms. Authored loops start at
left support with right support halfway through. Only the native run source
needs reversed playback because its planted foot travels toward the front.
Its calibrated cycle is 1.52448 m. Replace clips with in-place tracks and
verify both feet through the direction and speed changes. Some contact drift
remains. There is no foot locking.

The editable Revision 21 master, original action rig and Practice studies
are in `resources/characters/chibi/character-practice/` in source-art.
Keep the original game GLB unchanged when iterating on the movement set.

## Rig handoff

Coordinate rig and clip changes with the character owner before replacing the
model. The presenter expects `assets/characters/chibi_runner.glb`, metre scale,
+Y up, feet at the origin, skeleton `Armature/Skeleton3D`, and an
`AnimationPlayer.root_node` of `..`. The model faces local +Z; `VisualPivot`
turns it 180 degrees around Y to face the motor's -Z. Keep stable bone names
and rest pose for root, pelvis, torso, head, arms, thighs, calves, feet, and
toes. Gameplay clips stay in place without root translation or yaw; idle, run,
fall, and slide loop, and takeoff and landing clips are one-shots. Update this
contract and the presenter together if the rig or clip names change.

The runtime writes no files. Its public surface is `ChibiPlayer.chibi`,
`set_controls_enabled()`, `reset_player()`, `set_touch_move()`, `look_by()`,
`set_touch_actions()`, `set_camera_settings()`, `ShCharacter3D.set_intent()`, `reset_to()`, `snapshot()`,
`motion_updated`, and `ChibiAnimationPresenter.clip_overrides`.
