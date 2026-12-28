# Portable Chibi player

`chibi_player.tscn` is a ready-to-play `ChibiPlayer` scene. Its root composes
the bare `Chibi` actor, a `CameraRig`, and optional local input. The actor and
its `ShCharacter3D` motor own movement; the wrapper samples controls and
presents the camera. The bare `chibi.tscn` stays usable by callers that provide
movement intent.

For a display-only Chibi, instance `features/character/chibi_visual.tscn`.
This shared scene inherits the Rooftop model at `assets/characters/chibi_personality.scn`
without adding a motor or camera. The player, opening scenes, journal gear preview
and LAN avatars all use this visual. The opening controls when native equipment
is visible. Historical custom appearance choices are retained in saves and
network records while every profile displays the shared visual.

## Install and run

Use Godot 4.8 with the Mobile renderer, `sh_character` 0.6.0, and `sh_fsm` at
`cda4c6c`. Copy the paths in [`install_manifest.json`](install_manifest.json)
into the new project, including the `.import` and `.uid` companions. The packed scene
contains the animated model and its vertex-color materials. The manifest also
copies the standalone ChibiActorReadView script and its UID from the adapter
folder. It only depends on ShCharacter3D and accepts an optional state provider.
No plugin registration, autoload, game level, UI, or service is required.

Copy `tests/character_portability/portable_demo.tscn` and
`tests/character_portability/portable_demo.gd` to the same paths in the project,
set the main scene to the demo, and run a clean editor import. The course has a
start floor, ramp, wall, raised platform, and lower landing. It also includes a
bare Chibi alongside the playable wrapper.

The repository proves the clean install, controls, animation setup, reset,
missing dependency diagnostic, and exported pack with:

```sh
godot --headless --path . --script res://tools/launch.gd -- \
  -- --headless --script res://tests/run_all.gd -- --only test_chibi_player_portability.gd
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
button is down. Chibi starts turning toward resolved travel on the first
step in every direction and uses a forward gait through reversals. As in
Rooftop Gym, the visible heading blends travel with the requested direction
and turns at up to 720° per second. At running speed the closing angle eases
through linked turns. An opposing input leads the pivot immediately while
traction redirects travel. The view follows the player's look input. The host calls
`set_camera_settings(sensitivity, invert_y)` to apply
the player's look preferences. Use `look_by` for touch drag deltas.

## Optional water controls

A host that supplies water physics can read `is_dive_held()` (Slide) and
`is_rise_held()` (Jump) from the player. Both include touch input.
Use `set_camera_ceiling(world_y)` under a low roof and call
`set_camera_ceiling()` on exit to ease back to the chosen zoom. Changes to
zoom under cover apply on exit. Use `clear_camera_ceiling()` to restore
the distance immediately on reset or unbind.

Call `ChibiAnimationPresenter.set_water_presentation(state)` before the
motor steps. Set `swimming` when the host takes swim control, pass
`wet_depth` in metres and `pitch_degrees` for the body tilt. Supply
`surface_weight`, `tread_weight` and `speed` from zero to one, and a
signed `turn` from −1 to 1. Continue sending depth on the way out so the
goggles return to the forehead in shallow water. During a pool climb, set
`gear_fitted` while traversal controls the hands and clear it on release. Call
`clear_water_presentation()` on reset or unbind. The snorkel outlet
returned by `get_snorkel_outlet_world()` is finite only once deployed.

The portable player includes the gear and animations. Strawberry Hollow
supplies volume queries and swimming through its
[water adapter](../character_adapters/README.md).

## Actor and animation interface

`chibi.tscn` contains the `ShCharacter3D` motor, model, `AnimationTree`, and
`ChibiAnimationPresenter`. It has no camera or input owner. Use
`ShCharacter3D.set_intent(direction, jump, slide, facing_direction)` to
provide world-space motion. Omit the last argument for travel-facing movement.
The presenter reads resolved `motion_updated(ShCharacterSnapshot)` values and
poses the rig; the motor remains the sole owner of body position.

`ChibiActionGrounding` adds slide and landing-roll acting through the existing
pose adapter. The presenter samples the floor beneath the motor during these
actions. A bounded visual tilt follows the support, and a single pelvis
correction brings the body toward the surface. The slide lowers one forearm
and keeps the legs bent. The roll follows the clip through a shoulder tuck,
then opens into recovery. Its pelvis correction anticipates the head passing
underneath and follows the support over subsequent physics ticks. Hands and
feet receive clearance corrections when they would cross the support plane.
Airborne, reset and external-control states
clear the action layer. Collision, action timing and input remain motor-owned.

`ChibiTraversalReach` adjusts visual pelvis placement toward the existing
traversal hand anchors within the authored limits. It keeps the support-local
anchors fixed and uses the hand solver's bounded wrist basis. Vault and mantle
acting tuck the legs for clearance. A ledge climb carries the hanging pose into
the pull-up. The hand plant and release fractions are authored on the
`TraversalController` in `chibi.tscn`. The motor retains control of the path and
collision. Use the [traversal capture](../../tools/station_pose_audit/README.md)
to review loaded contacts and sampled skin clearance together.

The `CONTACT_PROBES` in `chibi_action_grounding.gd` are Revision 21 rig-local
samples. To rebuild them after a rig change, instantiate
`features/character/chibi_visual.tscn` and bind the visible skinned mesh
vertices to the skeleton using each skin's bind pose.
Classify vertices by their largest skin weight with the regions in
`tools/character_baseline/chibi_skin_contact_probe.gd`. For each region, keep
the vertex with the greatest dot product in each of the six axis directions
and eight diagonal directions. Store each influence's bone name, bind-pose
local position and weight, rounded to five decimal places. Resolve names on
bind and measure the weighted posed points against the sampled floor plane.
The runtime uses these fixed samples without scanning the mesh. Compare them
with the independent skin probe using the `--suite=body` launcher command in
the [contact baseline guide](../../tools/character_baseline/chibi_contact_baseline.md).

The presenter mounts these stable keys in the per-instance `chibi` animation
library. `clip_overrides` accepts compatible `Animation` resources keyed by
these names; assign overrides before the scene enters the tree.

| Key | Default source in Character Practice | Use |
| --- | --- | --- |
| `Idle` | `Anim_Chibi_Idle` | Stationary |
| `Walk_*` | Practice loops | Eight walking directions |
| `Jog_*` | UAL plus Practice left/right | Eight jogging directions |
| `Run_Fwd` | Practice forward run | Forward run |
| Other `Run_*` | Practice loops | Lateral, backward and diagonal running |
| `Push_L/R`, `Brake_L/R`, `Plant_L/R` | Practice one-shots | Left or right support |
| `Pivot_Left/Right` | UAL turn poses | Optional poses, excluded from moving turns |
| `Jump_Start`, `Jump` | `Anim_Chibi_JumpStart`, `Anim_Chibi_FallLoop` | Takeoff and fall |
| `Swim_Fwd`, `Swim_Idle` | UAL or embedded swim | Underwater stroke and idle |
| `SurfaceSwim`, `TreadWater` | Optional embedded clips | Surface stroke and treading |
| `Jump_Land` | `Anim_Chibi_LandSoft` | Landing |
| `Slide`, `LandRoll` | `Anim_Chibi_Slide`, `Anim_Chibi_LandRoll` | Slide and roll |

Directions use the suffixes `Fwd`, `Back`, `Left`, `Right`, `FL`, `FR`,
`BL` and `BR`. For full playback, copy `assets/characters/animations/practice/`,
`assets/characters/animations/chibi_ual_library.tres` and the UAL `clips/`
folder at their existing paths. The minimal manifest uses the embedded
run as a fallback. Set `use_ual_library` to false to omit UAL. Per-instance
overrides take priority over the Practice, UAL and embedded clips.

The presenter blends the three directional spaces at 1.8, 3.2 and 4.8 m/s.
Resolved distance advances a shared stride phase. On the bare actor,
directional gaits blend over a quarter cycle. The player wrapper enables
`face_travel` to turn the visible model into resolved travel and use the
forward gait. A sharp grounded redirect layers a plant and push on
the legs, pelvis and lower spine while the gait keeps running. The closer
foot contact in the stride cycle selects the side. Releasing or redirecting
again interrupts the accent. A missing pair of clips leaves the gait intact.
Only a forward start from rest uses a full-body push.

The presenter exposes `cut_accent_side` (L or R), `cut_accent_stage`
(plant or push) and `cut_accent_serial` (trigger count) for diagnostics.
The side and stage clear when the accent ends.

The Chibi preset sets `jump_anticipation_seconds` to 0.05. The presenter keeps
the grounded gait advancing and loads the supporting leg or both knees
during preparation. The motor's launch signal switches to takeoff with a
60 ms crossfade. Falling off a ledge leads into the fall pose.

The supplied
UAL jog uses the matching Practice walk arm tracks, aligned at foot contact
to clear the jacket. This is applied to local copies only. Custom jog
overrides retain their authored arms. Authored loops start at
left support with right support halfway through. The Practice forward run
plays forward over a 1.92 m cycle, alternating feet every 200 ms at 4.8 m/s.
The embedded run fallback plays in reverse over its 1.52448 m cycle.
Replace clips with in-place tracks and
verify both feet through the direction and speed changes. Some contact drift
remains. There is no foot locking.

The accessory modifier holds a smooth upper-spine bank through a turn. The
head counter-rolls to keep the gaze level. Starts add forward load, the run
clip carries forward pitch through corners, and releasing movement lets the
chest recover as Chibi brakes. The waist and legs keep the authored gait.
The scarf tail and sprout follow resolved travel and visible turning before
settling at rest. A host can set
`AnimationPresenter.wind_velocity` to a world-space vector in metres per
second. With calm air, Chibi's movement supplies the airflow.

Revision 21 weights the tail and embroidery to `scarf_b_01` and the chest.
Each actor keeps the neckline weighting and increases tail influence toward
the hem on its own mesh copy. Seven joints bend the sprout. The bob
and fringe follow the head.

The editable Revision 21 master, original action rig and Practice studies
are in `resources/characters/chibi/character-practice/` in source-art.
Keep the packed Rooftop scene and checked-in clips unchanged when iterating on the movement set.

## Shared visual tools

The UAL generator, gait audit and equipment check use the shared Rooftop
visual. The checked-in UAL clips are unchanged by the migration. The import
manifest retains measurements from the earlier retarget, so regenerate and
compare in an isolated checkout before relying on new rest-pose measurements.

Verify the equipment and existing UAL tracks through the isolated launcher.

```sh
godot --headless --path . --script res://tools/launch.gd -- \
  -- --headless --script res://tools/wardrobe/verify_fit.gd
godot --headless --path . --script res://tools/launch.gd -- \
  -- --headless --script res://tools/generate_chibi_ual_library.gd -- --verify
```

The old face-geometry baker and outfit fitting tools are historical. The
native face is driven by HeroFace. The offline Blender exporters require
explicit output locations outside game checkouts. The portrait tool writes
review images to an explicitly supplied external folder.

## Rig handoff

Coordinate rig and clip changes with the character owner before replacing the
model. The presenter expects `assets/characters/chibi_personality.scn`, metre scale,
+Y up, feet at the origin, skeleton `Armature/Skeleton3D`, and an
`AnimationPlayer.root_node` of `..`. The model faces local +Z; `VisualPivot`
turns it 180 degrees around Y to face the motor's -Z. Keep stable bone names
and rest pose for root, pelvis, torso, head, arms, thighs, calves, feet, and
toes. Gameplay clips stay in place without root translation or yaw; idle, run,
fall, and slide loop, and takeoff and landing clips are one-shots. Update this
contract and the presenter together if the rig or clip names change.

The presenter mounts one ordered `PoseModifier` (`ShPoseModifier3D`) on
`Armature/Skeleton3D`, configured with `ChibiPosePreset` for Revision 21 bone
names, sole/palm offsets and bounded reach limits. `ChibiAccessoryMotion` runs
as its `ShPoseActingAdapter` so jump acting, the single pelvis writer and torso
lean finish before foot and hand IK, while head counter-roll, scarf and sprout
run last without disturbing contacts. `ChibiAnimationPresenter.ground_foot_mode`
defaults to `IDLE_AND_SLOPES` (idle, slopes and moving supports grounded while
flat static walk/jog/run stays authored for `#229`), with `OFF` and `FULL`
available. External stations submit optional targets through
`ChibiAnimationPresenter.pose_receiver`.

Station palm contact frames derive from each hand's rest knuckles, with +Y
pointing out of the palm and -Z along the fingers. The per-actor rig retains
its existing traversal offsets and uses the station frames only while a
station hand target is active or releasing. Station grips add bounded
forearm roll before IK and finger curl after IK, weighted by the hand's
contact. Free hands and traversal acting keep their own animation. During a
sloth catch, a bounded visual pelvis correction helps the hands reach the
fixed rope as the motor settles.

On a launched sloth departure, the presenter blends the hanging or crawling
pose into takeoff over 280 ms. The knees release in sequence, briefly tuck,
then extend as the body turns toward the jump. The motor launches immediately
and station contacts release on departure. Dropping, resetting, reattaching,
or handing control to another controller clears the departure acting.

While moving on slopes or moving supports, the sensor uses stride phase and
sole height to select each foot independently. Planted contacts follow the
support's local frame until lift-off or excessive stretch. Ordinary flat travel
remains authored, and station targets keep priority. Ground contacts clear on
takeoff, sliding, rolling, reset and cut accents.

The runtime writes no files. Its public surface is `ChibiPlayer.chibi`,
`set_controls_enabled()`, `reset_player()`, `set_touch_move()`, `look_by()`,
`set_touch_actions()`, `set_camera_settings()`, `ShCharacter3D.set_intent()`, `reset_to()`, `snapshot()`,
`motion_updated`, `ChibiAnimationPresenter.clip_overrides`, `pose_modifier`, `pose_receiver`, and `ground_foot_mode`.

## New Chibi expressions

The shared Chibi actor owns HeroFace and AnimationPresenter. The packed model
keeps the original animation tracks on ahoge_driver and adds seven controls
named ahoge_01 through ahoge_07. Keep tuft_poses.json beside chibi_tuft.gd.
The player, previews and network actors use the same packed Rooftop visual.

```gdscript
var actor = $Player/Chibi
actor.get_node("HeroFace").set_expression("determined")
var presenter = actor.get_node("AnimationPresenter")
presenter.set_tuft_emotion("frightened", 1.0)
presenter.set_tuft_attention_target($Butterfly)
# Release these overrides after the story beat.
presenter.set_tuft_attention_target(null)
presenter.clear_tuft_emotion_override()
actor.get_node("HeroFace").clear_expression_override()
```

Visible nodes in the chibi_interest group attract attention in front of
Chibi within 2.5 m during neutral, curious, happy and excited moods.
Explicit targets take priority. Crown and lens contact uses ellipsoid
approximations. Timed dialogue cues are documented in hero_face.gd.

## Slide and roll support

The action grounding pass follows the support normal and adjusts the visual
pelvis within bounded limits. It checks skinned back, shoulder, belly, head,
shoe and arm samples to find support. Additional bone-local thigh and hand
samples protect the surface during rolls and slides. These samples were taken
from the Revision 21 imported mesh using its skin weights and calibrated
against the lowest vertices over flat and sloped action fixtures. Sliding
also checks thigh and calf samples after foot and forearm corrections, lifting
the visual pelvis only as needed to clear the leg surface. The motor
continues to own the capsule and action transitions.
