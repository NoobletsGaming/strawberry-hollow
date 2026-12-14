# sh_character

`sh_character` is a small reusable `CharacterBody3D` motor for grounded movement,
airborne movement, slides and landing rolls. It owns collision movement, jump acceptance, facing and a
typed motion snapshot. It leaves input mapping, cameras, character models and
animation presentation to the caller.

## Requirements

- Godot 4.7.2, the only engine version verified for this addon.
- `sh_fsm` at `cda4c6c` (issue #138), copied to `addons/sh_fsm/`.
- No plugin registration or autoloads.

The addon uses only Godot built-ins and `sh_fsm`. It is versioned independently
at 0.1.0. The motor has no persistence and writes no files.

## Install and use

Copy both `addons/sh_character/` and its `sh_fsm` dependency into a Godot
project. Instantiate `sh_character_3d.tscn`, place its root at the character's
feet, then send horizontal world-space intent from an input adapter.

```gdscript
extends Node

@export var character: ShCharacter3D

func _physics_process(_delta: float) -> void:
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction := Vector3(input.x, 0.0, input.y)
	if Input.is_action_pressed("walk"):
		direction *= character.walk_input_magnitude
	character.set_intent(
		direction,
		Input.is_action_pressed("jump"),
		Input.is_action_pressed("slide_roll")
	)

func _on_character_motion_updated(state: ShCharacterSnapshot) -> void:
	# Drive a separate visual pivot or animation blend from resolved motion.
	print("grounded=%s speed=%.2f" % [state.grounded, state.speed])
```

`set_intent(direction, jump_pressed, slide_pressed)` drops the Y component and preserves the
horizontal input magnitude up to 1. The default `jog_speed` is 4.8 m/s and the
default `walk_input_magnitude` is 0.375, which requests 1.8 m/s. Smaller input
magnitudes scale speed smoothly. The caller chooses camera-relative or
world-relative input before calling the motor.

## Movement transitions

Each actor runs its own SH FSM instance and keeps its own input edges, timers
and collision shape. Send held button levels every tick. Each press is
consumed once, even if the current state rejects it.

| Active state | What happens on input or contact |
| --- | --- |
| Grounded | A slide requires resolved speed of at least `slide_min_speed` and a horizontal launch direction. An accepted slide takes precedence over a simultaneous jump. If the slide fails, the jump can still start. Walking off support enters airborne. |
| Airborne | Jump presses are discarded. A slide press opens a `roll_buffer_window` in seconds. On landing, an unexpired request and downward speed of at least `roll_min_fall_speed` start a roll. Otherwise the actor lands normally. Landing clears the request. |
| Sliding | The slide gets a speed boost, follows its launch direction and decelerates. Release returns control before the next step. A press and release between ticks still gives one slide step. Running out of time or speed ends the slide after its final step. |
| Rolling | The roll follows its landing direction at `roll_speed` for `roll_duration`. Releasing the button does not interrupt it. |

Both actions count as grounded in snapshots. Losing support cancels either
action. Reset clears queued presses and the landing request from any state.
A low ceiling can delay standing even after the action has ended.

The body accelerates and brakes on the ground, steers and brakes in the air,
applies gravity, and uses `move_and_slide()` once per physics tick. Its forward
axis is local `-Z`. Ground steering redirects existing momentum toward input
before applying acceleration. Normal movement turns toward input on the ground
and in the air, retaining heading on release. At a wall, input within about
20 degrees of head-on keeps its heading. More oblique inward input turns
along the wall. Slides and rolls follow resolved travel. Snapshot speed
always measures actual displacement.

The scene root is a foot-origin `CharacterBody3D`. Its `CollisionShape3D` child
contains a capsule with radius 0.34 m and height 1.36 m, centered at y=0.68 m.
The motor duplicates that shape per instance. Slide and roll lower the capsule
to `slide_capsule_height` while keeping its bottom at the root origin. The
motor checks full-height clearance before standing; it stays low while an
overhead obstacle blocks expansion. Place the visual model under a separate
child pivot so animation never moves the collision body.

## Public API

| Public surface | Contract |
| --- | --- |
| `ShCharacter3D` | `CharacterBody3D` motor script attached to the entry scene. |
| `set_intent(direction: Vector3, jump_pressed: bool, slide_pressed: bool = false) -> void` | Queue horizontal world-space input and held jump/slide-roll levels for the next automatic physics tick. |
| `reset_to(pose: Transform3D) -> void` | Teleport to a world-space foot pose, clear velocity and queued input, and publish a reset snapshot. Ground contact is resolved on the next physics tick. Non-finite transforms are ignored. |
| `snapshot() -> ShCharacterSnapshot` | Return current detached motion facts for late observers. |
| `motion_updated(state: ShCharacterSnapshot)` | Emitted once after each resolved physics tick and once after reset. |
| `ShCharacterSnapshot.grounded: bool` | Whether the locomotion state has resolved grounded contact. |
| `ShCharacterSnapshot.speed: float` | Resolved horizontal travel speed in metres per second, after collision response. |
| `ShCharacterSnapshot.vertical_speed: float` | Current vertical body velocity in metres per second. |
| `ShCharacterSnapshot.facing: Vector3` | Normalized world-space horizontal facing direction. |
| `ShCharacterSnapshot.was_reset: bool` | True in the reset snapshot and until the next physics resolution, so presentation can clear jump/fall/landing blends without inferring a real fall. |
| `ShCharacterSnapshot.sliding: bool` | True while the bounded slide action is active; release can end it early. |
| `ShCharacterSnapshot.rolling: bool` | True throughout the bounded roll after an accepted buffered landing. |

Snapshot fields are read-only properties. Each signal carries a detached
snapshot, so a listener cannot change what another listener sees. Calls to
`set_intent()` or `reset_to()` from inside a `motion_updated` callback are
rejected to keep signal delivery coherent. Startup begins airborne and becomes
grounded only after a physics tick confirms support. Resetting a grounded body
returns it to airborne until support is resolved again.

## Tuning

`jog_speed`, `walk_input_magnitude`, `ground_acceleration`, `ground_braking`,
`air_acceleration`, `air_braking`, and `turn_speed` are exported under the
Movement group. `jump_velocity` and `gravity` are exported under Jump.
`slide_min_speed`, `slide_speed_boost`, `slide_min_launch_speed`,
`slide_max_speed`, `slide_duration`, `slide_deceleration`,
`slide_capsule_height`, `roll_buffer_window`, `roll_min_fall_speed`,
`roll_duration`, and `roll_speed` are exported under Slide and Land Roll.
Speeds are metres per second; accelerations are metres per second squared.

`tests/sh_character/examples/basic_character.gd` is a standalone runnable
example. It creates its own floor and character and prints the resolved walk
snapshot. The motor also has physics and transition tests, an addon
boundary check with a negative control, and a clean-project portability proof.

```sh
godot --headless --path . --script res://tools/launch.gd -- -- --headless --script res://tests/sh_character/examples/basic_character.gd
godot --headless --path . --script res://tests/run_all.gd -- --filter sh_character
```

Breaking API or scene changes require a major version update and a migration
note here. Additive fields or optional tuning may use a minor version update.
