# Chibi character preset

`chibi.tscn` combines the reusable `ShCharacter3D` motor with Chibi's model and
animation presentation. Instance it anywhere a `CharacterBody3D` is needed.
It has no autoload or level dependency. The motor owns collision and position. The
presenter reads `motion_updated` snapshots and uses the resolved movement flags
and speed to drive one native `AnimationTree`.

```gdscript
var chibi := preload("res://features/character/chibi.tscn").instantiate()
add_child(chibi)
chibi.set_intent(Vector3(0.0, 0.0, -0.375), false) # 1.8 m/s walk request
chibi.set_intent(
    Vector3(0.0, 0.0, -1.0),
    true,
    Input.is_action_pressed("slide_roll")
) # jog, jump and slide input
```

Seven embedded clips fill eight stable local slots in a per-instance `chibi`
library. The run clip is copied twice so walk and jog can have separate timing.
The local keys map to these embedded clips:

| Local key | Embedded clip | Use |
| --- | --- | --- |
| `Idle` | `Anim_Chibi_Idle` | Stationary idle |
| `Walk_Fwd` | `Anim_Chibi_Run` | Walk blend point, retimed to 0.375 playback rate |
| `Jog_Fwd` | `Anim_Chibi_Run` | Jog blend point at the authored rate |
| `Jump_Start` | `Anim_Chibi_JumpStart` | Takeoff one-shot |
| `Jump` | `Anim_Chibi_FallLoop` | Falling loop |
| `Jump_Land` | `Anim_Chibi_LandSoft` | Soft landing one-shot |
| `Slide` | `Anim_Chibi_Slide` | Held slide loop |
| `LandRoll` | `Anim_Chibi_LandRoll` | Landing roll one-shot |

Each local copy has its `root` bone track removed. The motor remains the only
owner of character position. Idle, walk, jog, fall and slide copies loop. Jump
start, soft landing and landing roll copies are one-shots. The locomotion blend
uses idle, walk and jog at 0, 1.8 and 4.8 m/s. Walking interrupts a soft landing.
A short timeout returns a stationary character to locomotion. Reset clears
action poses immediately.

`ChibiAnimationPresenter.clip_overrides` is an exported
`Dictionary[StringName, Animation]`. Assign a compatible custom or retargeted
clip under one of the local keys in the table to replace that preset clip. The
presenter duplicates override resources before stripping root tracks or setting
loop modes. Overrides keep their authored key times and duration, including an
override for `Walk_Fwd`. The built-in run clip's walk copy alone is slowed to
0.375 playback rate by scaling its copied key times and duration.

Set overrides before adding the preset to the scene tree so the presenter can
copy them during `_ready`:

```gdscript
var chibi := preload("res://features/character/chibi.tscn").instantiate() as ShCharacter3D
var presenter := chibi.get_node("AnimationPresenter") as ChibiAnimationPresenter
var custom_jog := load("res://animations/custom_jog.res") as Animation
presenter.clip_overrides[&"Jog_Fwd"] = custom_jog
add_child(chibi)
```

The custom animation resource must contain tracks compatible with Chibi's rig.

## Blender and rig handoff

The current source is `assets/characters/chibi_runner.glb`. The model and
animation handoff should preserve this import contract:

- Export a skinned GLB at metre scale with +Y up and feet at the origin. Keep the
  skeleton at `Armature/Skeleton3D` and the animation player root relative path
  at `..`. The current GLB's visible front points local +Z. `VisualPivot` turns
  it 180 degrees around Y so the assembled preset faces the motor's local −Z.
  Preserve this visible-axis contract or update the pivot and this README
  together if the model's axis changes.
- Keep stable bone names and rest pose for root, pelvis, torso, head, arms,
  thighs, calves, feet and toes. Current animation tracks address `root`,
  `pelvis`, `spine_01`, `spine_02`, `neck_01`, `head`, `clavicle_l/r`,
  `upperarm_l/r`, `lowerarm_l/r`, `hand_l/r`, `thigh_l/r`, `calf_l/r`,
  `foot_l/r` and `ball_l/r`.
- Embed `Anim_Chibi_Idle`, `Anim_Chibi_Run`, `Anim_Chibi_JumpStart`,
  `Anim_Chibi_FallLoop`, `Anim_Chibi_LandSoft`, `Anim_Chibi_Slide` and
  `Anim_Chibi_LandRoll` under those names. Keep idle, run, fall and slide
  in-place and looping. Keep jump start, soft landing and landing roll as
  one-shots. Keep root translation and yaw out of gameplay clips while
  preserving pelvis motion for body weight and contact.
- Target a comfortable walk near 1.8 m/s and jog near 4.8 m/s. The current
  preset uses the run clip at 0.375 playback rate for walking. Keep gait
  direction consistent with the GLB's local +Z visible front.

Clip-name changes are interface changes. Update the presenter and this contract
together, then verify imported tracks and visible feet before replacing the
checked-in asset. External retargeted clips may be supplied through
`clip_overrides`. The preset's stable local keys remain unchanged.
