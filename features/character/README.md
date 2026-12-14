# Portable Chibi player

`chibi_player.tscn` is a ready-to-play `ChibiPlayer` scene. Its root composes
the bare `Chibi` actor, a `CameraRig`, and optional local input. The actor and
its `ShCharacter3D` motor own movement; the wrapper samples controls and
presents the camera. The bare `chibi.tscn` stays usable by callers that provide
movement intent.

## Install and run

Use Godot 4.7.2 with the Mobile renderer, `sh_character` 0.1.0, and `sh_fsm` at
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
player.look_by(Vector2(12.0, -4.0))       # pixel delta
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

## Actor and animation interface

`chibi.tscn` contains the `ShCharacter3D` motor, model, `AnimationTree`, and
`ChibiAnimationPresenter`. It has no camera or input owner. Use
`ShCharacter3D.set_intent(Vector3, jump, slide)` to provide world-space motion.
The presenter reads resolved `motion_updated(ShCharacterSnapshot)` values and
poses the rig; the motor remains the sole owner of body position.

The presenter mounts these stable keys in the per-instance `chibi` animation
library. `clip_overrides` accepts compatible `Animation` resources keyed by
these names; assign overrides before the scene enters the tree.

| Key | Embedded source | Use |
| --- | --- | --- |
| `Idle` | `Anim_Chibi_Idle` | Stationary |
| `Walk_Fwd`, `Jog_Fwd` | `Anim_Chibi_Run` | Locomotion blend |
| `Jump_Start`, `Jump` | `Anim_Chibi_JumpStart`, `Anim_Chibi_FallLoop` | Takeoff and fall |
| `Jump_Land` | `Anim_Chibi_LandSoft` | Landing |
| `Slide`, `LandRoll` | `Anim_Chibi_Slide`, `Anim_Chibi_LandRoll` | Slide and roll |

The embedded run moves planted toes toward the model's front, so the presenter
plays just the two native run copies backwards. At 1/60 s either side of the
lowest pose, `ball_l` travels 0.08349 m across the loop seam and `ball_r`
travels 0.10707 m around mid-cycle. Their mean gives 2.8584 m/s at authored
speed, or 1.52448 m per cycle. This averages out the different foot speeds.
Some drift remains during each contact.

Both copies advance in phase at resolved speed divided by 2.8584 m/s. Below
1.8 m/s the idle blend shortens each step at walking cadence. Stopping freezes
the stride while idle continues. Overrides play forwards at authored speed.
When replacing the embedded run, check its direction and repeat the contact
measurements in `tests/test_chibi_preset.gd`.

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
`set_touch_actions()`, `ShCharacter3D.set_intent()`, `reset_to()`, `snapshot()`,
`motion_updated`, and `ChibiAnimationPresenter.clip_overrides`.
