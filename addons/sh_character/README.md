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
at 0.7.0. The motor, pose, and traversal modules have no persistence and write no files.
Version 0.7.0 adds the optional mantle-only traversal request. Existing calls
retain their previous classification and behavior.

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

`set_intent(direction, jump_pressed, slide_pressed, facing_direction)` drops the Y component and preserves the
horizontal input magnitude up to 1. The `jog_speed` property caps travel at 4.8 m/s by default, and the
default `walk_input_magnitude` is 0.375, which requests 1.8 m/s. Smaller input
magnitudes scale speed smoothly. The caller chooses camera-relative or
world-relative input before calling the motor. Supply a horizontal `facing_direction`
for strafing, backpedaling or turning in place. The default zero heading keeps
travel-facing behavior for existing callers. This example's second pass moves
right while holding its previous world-space heading.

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
| External | An external controller drives foot position, velocity hint, optional facing, preparation load, and support state without gravity or `move_and_slide()`. Input edges and held levels are still sampled every physics tick. |

Both actions count as grounded in snapshots. Losing support cancels either
action. Reset clears queued presses and the landing request from any state.
A low ceiling can delay standing even after the action has ended.

Set `jump_anticipation_seconds` to give an accepted jump a brief preparation
on the ground. A jump starts immediately by default. During preparation the
motor continues to steer and resolve grounded travel. Releasing the button
leaves the accepted jump queued. If the body leaves support during preparation,
it launches at the edge and starts moving up on the next physics step. A
slide accepted on the same tick still takes priority over the initial press.
A slide pressed during preparation leaves the jump queued. Clearing intent
or resetting cancels preparation.

The body accelerates and brakes on the ground, steers and brakes in the air,
applies gravity, and uses `move_and_slide()` once per physics tick. Its forward
axis is local `-Z`. Ground steering redirects existing momentum toward input
before applying acceleration. Travel-facing movement turns toward input on the
ground and in the air, retaining heading on release. At a wall, input within
about 20 degrees of head-on keeps its approach heading even with an explicit
heading request. More oblique inward input turns along the wall in travel-facing
mode. Slides and rolls own their heading and follow resolved travel. Snapshot
speed measures planar displacement per tick after collision, subtracting
horizontal moving-platform carry while grounded so standing idle on a
moving `AnimatableBody3D` reports zero travel speed. When the body
is grounded against a low ceiling and horizontal velocity is zero, tiny
collision recovery adjustments do not count as steps. This affects reported
motion only. The physics engine still resolves the contact.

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
| `set_intent(direction: Vector3, jump_pressed: bool, slide_pressed: bool = false, facing_direction: Vector3 = Vector3.ZERO) -> void` | Queue world-space planar travel and optional facing plus held jump/slide-roll levels for the next physics tick. Zero or non-finite `facing_direction` selects travel-facing. |
| `clear_intent() -> void` | Clear queued travel and facing along with held or pending actions and the airborne roll buffer. Use when giving up control, such as before pausing. |
| `reset_to(pose: Transform3D) -> void` | Teleport to a world-space foot pose, clear velocity and queued input, and publish a reset snapshot. Ground contact is resolved on the next physics tick. Non-finite transforms are ignored. |
| `launch(launch_velocity: Vector3, launch_position: Vector3 = Vector3.INF, compact_hold_seconds: float = 0.0) -> bool` | Transition into `airborne` from any locomotion state (including `external`), cancel active grounded actions/timers, optionally reposition to a finite `launch_position`, restore standing capsule height when clear (or hold a compact capsule for `compact_hold_seconds` to clear a low overhead bar), and set `velocity` for the next physics tick without emitting `motion_updated` synchronously. Positive `launch_velocity.y` preserves full initial lift on the next tick and publishes `just_jumped == true`. Rejects non-finite velocities, unready machines, and reentrant calls. |
| `is_external_control_active() -> bool` | Whether the locomotion FSM is currently in the `external` state. |
| `begin_external_control(supported: bool = true, start_position: Vector3 = Vector3.INF, capsule_height: float = -1.0) -> bool` | Enter `external` control from any locomotion state, optionally repositioning immediately to a finite `start_position`, cancel active grounded actions and timers, optionally apply a compact `capsule_height` clamped to `[2 * radius, standing_height]` (or restore standing capsule height when clear by default), and zero velocity. Rejects unready machines and reentrant calls. |
| `step_external_motion(target_position: Vector3, velocity_hint: Vector3 = Vector3.ZERO, facing_direction: Vector3 = Vector3.ZERO, preparation_load: float = 0.0, supported: bool = true) -> bool` | Queue the next externally driven foot position, velocity hint, optional horizontal facing direction, clamped preparation load (`0..1`), and snapshot support flag while in `external` control. Rejects calls outside `external`, non-finite inputs, and reentrant calls. |
| `step_external_velocity(target_velocity: Vector3, facing_direction: Vector3 = Vector3.ZERO, supported: bool = false) -> bool` | Queue a collision-resolved 3D velocity step while in `external` control so `ShCharacter3D` calls `move_and_slide()` on the next physics tick. Rejects calls outside `external`, non-finite velocities, and reentrant calls. |
| `set_external_speed_cap(cap: float) -> bool` / `clear_external_speed_cap() -> void` / `get_external_speed_cap() -> float` | Cap or restore grounded horizontal target speed in metres per second (defaults to `INF`, cleared on `reset_to()`). Useful for wading or surface drag without embedding game rules in the motor. |
| `set_external_drift_velocity(drift: Vector3) -> bool` / `clear_external_drift_velocity() -> void` / `get_external_drift_velocity() -> Vector3` | Apply or clear a world-space horizontal drift velocity in metres per second (drops Y, cleared on `reset_to()`). Useful for wind or moving currents. |
| `end_external_control(release_velocity: Vector3 = Vector3.ZERO, release_position: Vector3 = Vector3.INF) -> bool` | Exit `external` control into `airborne`, optionally repositioning to a finite `release_position` and applying `release_velocity` without setting `just_jumped`. Returns `false` if not in `external` control or on invalid/reentrant calls. |
| `dampen_upward_velocity(scale: float) -> bool` | Multiply rising airborne `velocity.y` by `clampf(scale, 0.0, 1.0)` and clear pending initial lift. Returns `false` outside `airborne`, when `velocity.y <= 0.0`, on non-finite `scale`, or on reentrant calls. |
| `snapshot() -> ShCharacterSnapshot` | Return current detached motion facts for late observers. |
| `was_grounded_before_last_move() -> bool` | Whether `is_on_floor()` was true at the start of the latest physics tick, before `move_and_slide()`. Cleared on `reset_to()`. |
| `last_pre_move_vertical_speed() -> float` | Vertical velocity sampled right before `move_and_slide()` on the latest physics tick. Cleared on `reset_to()`. |
| `is_jump_held() -> bool` | Current held level of the jump input from `set_intent()`. |
| `was_jump_pressed_last_tick() -> bool` | Whether a fresh jump press edge was consumed on the latest physics tick. Cleared on `clear_intent()` and `reset_to()`. |
| `is_slide_held() -> bool` | Current held level of the slide/roll input from `set_intent()`. |
| `was_slide_pressed_last_tick() -> bool` | Whether a fresh slide/roll press edge was consumed on the latest physics tick. Cleared on `clear_intent()` and `reset_to()`. |
| `get_intent_direction() -> Vector3` | Latest clamped horizontal world-space movement intent direction. |
| `get_standing_capsule_radius() -> float` | Standing collision capsule radius in metres (defaults to `0.34`). |
| `get_standing_capsule_height() -> float` | Standing collision capsule height in metres (defaults to `1.36`). |
| `get_capsule_center_world() -> Vector3` | World-space center of the currently active collision capsule (`global_position + Vector3.UP * (capsule.height * 0.5)`). |
| `get_locomotion_state_key() -> StringName` | Current locomotion FSM state key (`grounded`, `airborne`, `sliding`, `rolling`, or `external`). |
| `motion_updated(state: ShCharacterSnapshot)` | Emitted once after each resolved physics tick and once after reset. |
| `ShCharacterSnapshot.grounded: bool` | Whether the locomotion state has resolved grounded contact. |
| `ShCharacterSnapshot.speed: float` | Resolved horizontal travel speed in metres per second, after collision response. |
| `ShCharacterSnapshot.vertical_speed: float` | Current vertical body velocity in metres per second. |
| `ShCharacterSnapshot.facing: Vector3` | Normalized world-space horizontal facing direction. |
| `ShCharacterSnapshot.was_reset: bool` | True in the reset snapshot and until the next physics resolution, so presentation can clear jump/fall/landing blends without inferring a real fall. |
| `ShCharacterSnapshot.sliding: bool` | True while the bounded slide action is active; release can end it early. |
| `ShCharacterSnapshot.rolling: bool` | True throughout the bounded roll after an accepted buffered landing. |
| `ShCharacterSnapshot.local_travel: Vector2` | Resolved planar displacement in metres in the facing frame after the latest tick. X is right and Y is forward. |
| `ShCharacterSnapshot.local_velocity: Vector2` | Resolved planar velocity in the same frame in metres per second. |
| `ShCharacterSnapshot.local_intent: Vector2` | Movement input sampled for the latest tick, in the same frame and limited to unit length. |
| `ShCharacterSnapshot.yaw_delta: float` | Change in heading since the start of the latest tick in radians. Positive turns left. |
| `ShCharacter3D.jump_anticipation_seconds: float` | Optional grounded preparation time after accepting a jump. Defaults to 0.0 for immediate takeoff. |
| `ShCharacterSnapshot.jump_anticipation: float` | Fraction of the configured preparation elapsed, from 0 to 1, or the clamped `preparation_load` while in `external` control. Progress 1 is the last grounded preparation step. The value is 0 outside preparation. |
| `ShCharacterSnapshot.just_jumped: bool` | True on the physics tick an accepted jump launches, including an early launch at the edge. |

Snapshot fields are read-only properties. Each signal carries a detached
snapshot, so a listener cannot change what another listener sees. Calls to
`set_intent()`, `clear_intent()`, `reset_to()`, `launch()`,
`begin_external_control()`, `step_external_motion()`, `end_external_control()`,
or `dampen_upward_velocity()` from inside a `motion_updated` callback are
rejected to keep signal delivery coherent. Startup begins airborne and becomes
grounded only after a physics tick confirms support. Resetting a grounded body
returns it to airborne until support is resolved again.

## Tuning

`jog_speed`, `walk_input_magnitude`, `ground_acceleration`, `ground_braking`,
`air_acceleration`, `air_braking`, and `turn_speed` are exported under the
Movement group. `jump_velocity`, `gravity`, and `jump_anticipation_seconds`
are exported under Jump.
`slide_min_speed`, `slide_speed_boost`, `slide_min_launch_speed`,
`slide_max_speed`, `slide_duration`, `slide_deceleration`,
`slide_capsule_height`, `roll_buffer_window`, `roll_min_fall_speed`,
`roll_duration`, and `roll_speed` are exported under Slide and Land Roll.
Speeds are metres per second; accelerations are metres per second squared.

`tests/sh_character/examples/basic_character.gd` is a standalone runnable
example. It creates its own floor and character and prints snapshots for
travel-facing forward movement and independent sideways movement. It also
checks an external speed cap and its removal, horizontal drift and its
removal, and collision-resolved external velocity against measured displacement.
The motor also has physics and transition tests, an addon boundary check with
a negative control, and a clean-project portability proof.

```sh
godot --headless --path . --script res://tools/launch.gd -- -- --headless --script res://tests/sh_character/examples/basic_character.gd
godot --headless --path . --script res://tests/run_all.gd -- --filter sh_character
```

Upgrading from 0.1.0 keeps existing scenes, tuning and three-argument intent
calls valid. New independent facing and local snapshot fields are optional.
Upgrading from 0.2.0 keeps jump timing and snapshot constructors compatible.
Upgrading from 0.3.0 keeps existing motor scenes and APIs unchanged; the ordered
pose and IK modules under `addons/sh_character/pose/` are opt-in.
Upgrading from 0.4.0 keeps existing motor and pose scenes and APIs unchanged;
adaptive traversal under `addons/sh_character/traversal/` is opt-in.
Upgrading from 0.5.2 keeps existing acting adapters and traversal timing.
The vector pelvis hook delegates to the existing Y hook by default. Traversal
hand timing properties retain their previous values until explicitly changed.
Upgrading from 0.5.0 keeps existing motor, pose, and traversal APIs unchanged;
external speed cap, planar drift velocity, and collision-resolved external
velocity stepping are opt-in.

## Optional ordered pose and IK pass (`pose/`)

`addons/sh_character/pose/` provides a rig-agnostic post-animation pose pipeline
that keeps planted hands and feet locked to stationary, translating and rotating
supports without moving the `CharacterBody3D` capsule. With no targets active,
the modifier preserves the authored animation pose and any supplied acting
adapter.

| Public class | Responsibility |
| --- | --- |
| `ShSupportTarget` | Detached support-local contact target (`slot`, `token`, `WeakRef` + `support_id` + `support_rid`, `local_transform`, `pole_hint_local`, `Intent.LOCKED` / `SOFT_BRACE`, `Source.STATION` / `GROUND` / `TRAVERSAL` / `FIXTURE`, optional `valid_until_physics_frame`). Axis convention: `+Y` outward normal, `-Z` forward along fingers/toes, `+X` right. |
| `ShPoseRigProfile` | Rig-specific bone names, sole/palm offsets, knee/elbow pole hints, bounded pelvis/protraction limits and acquire/release blend times. |
| `ShPoseSlotFsm` | Per-slot `sh_fsm` discrete intent (`free` / `acquiring` / `held` / `releasing`, plus cancel/reset). Keeps all continuous weights and bone math outside `sh_fsm`. |
| `ShPoseReceiver` | Per-actor optional target receiver keyed by `(slot, token)`. Supports hybrid latched holds, `update_local_transform()`, corner transfer blending with clearance arc, station-lock priority over ground sensing, automatic cleanup on freed/exited/expired supports and immediate `on_reset()` clear. |
| `ShPoseActingAdapter` | Optional game-side hook for pre-IK limb acting, pelvis offset, pre-IK torso lean and post-IK independent secondary bones (`bind_skeleton`, `apply_pre_ik_acting`, `compute_pelvis_offset_y`, `compute_pelvis_offset`, `apply_pre_ik_torso`, `apply_post_ik_secondary`). The vector hook receives the body-alignment offset in skeleton space and returns the final offset. Its default adds the existing Y hook. |
| `ShPoseModifier3D` | Single ordered `SkeletonModifier3D` running (1) target validation, (2) pre-IK acting + single pelvis writer + pre-IK torso, (3) foot IK, (4) hand IK, (5) post-IK secondary bones, (6) post-write contact measurement (`measure_slot_contact_world`, `last_pelvis_pose_position`). |
| `ShTwoBoneIK`, `ShBodyAlignmentSolver`, `ShFootIKSolver`, `ShHandIKSolver` | Analytical 2-bone limb IK, bounded multi-limb pelvis alignment (`LOCKED` feet govern drop, `LOCKED` hands govern lift/reach, `SOFT_BRACE` never pulls pelvis), sole alignment and clamped 3D palm alignment. |
| `ShGroundFootSensor` | Optional physics-raycast grounded foot sensor (`Mode.OFF`, `Mode.IDLE_AND_SLOPES`, `Mode.FULL`) that submits `Source.GROUND` targets without moving the capsule or canceling `Source.STATION` locks. |

For up to 0.15 seconds after a slide, uphill foot contacts wait for three
successive non-rising sole-clearance intervals before acquiring a lock. Each
foot settles independently. Flat, downhill and cross-slope travel retain the
usual stance rules.

`ShPoseReceiver.slot_target()` returns the active target or null after release.
`slot_effective_target()` also returns the cached target while its pose fades,
so solvers can retain its intent. The cached target is cleared when the fade
ends or the slot resets. The helper returns null when no active or fading pose
exists. A released support may already have been freed, so check `get_support()`
before using it. Existing `slot_target()` callers retain their active-only behavior.

`ShBodyAlignmentSolver.compute_pelvis_offset()` projects locked feet toward
their reachable ankle positions using the same tilted foot basis as
`ShFootIKSolver.desired_basis()`. It leaves the pelvis in place when the knee
can reach the target and respects the rig's correction limits. Soft braces
remain excluded from pelvis correction throughout release.
The optional final `foot_pull_cache` argument retains each active ground pull
so it can fade during release without chasing the old anchor. Keep a separate
dictionary per character and clear it on reset, skeleton rebinding or when
replacing the solver context. `ShPoseModifier3D` owns and resets this cache
automatically. Cache entries are checked against the receiver and target token.
Existing four-argument calls remain valid and use a fresh cache on each call,
so they do not retain ground pull during release.

`ShPoseModifier3D` eases ground-only pelvis correction independently of the
foot's release time. Loading responds faster than recovery, and changes of
direction are speed limited. Locked station, fixture and traversal targets
retain their immediate alignment response. Set `ground_alignment_enabled` to
false when ground contacts should stop pulling, such as during flight. The
previous ground correction then settles toward neutral. Call
`clear_alignment_recovery()` on a jump, teleport or change of pose authority
to discard the correction immediately without canceling receiver targets.
Character reset and skeleton or receiver rebinding also clear recovery.
`compute_pelvis_offset()` accepts an optional final `include_ground` flag for
callers that need to exclude ground targets from the raw calculation.
`advance_pelvis_offset(current, desired, delta)` advances the eased correction
for callers managing their own per-character state.

`ShHandIKSolver.desired_basis(tip_pose, target_skel, palm_offset)` returns
the bounded hand basis in skeleton space. Callers that calculate wrist reach
can use the same basis as the hand solver. The inputs are the current tip pose,
the target contact frame in skeleton space, and the rig's palm offset.

`ShPoseActingAdapter.compute_pelvis_offset(skeleton, alignment)` receives the
body-alignment offset in skeleton space and returns the final vector. Existing
adapters can continue overriding `compute_pelvis_offset_y(skeleton)`.
The default vector hook adds that Y offset to `alignment`.

Call `ShGroundFootSensor.update()` with the character, skeleton, rig profile,
receiver, motion snapshot and normalized stride phase. The optional cut flag
releases ground contacts during a direction change. Call `clear(receiver)` on
teardown. `IDLE_AND_SLOPES` also senses moving supports and leaves ordinary
flat travel authored. `FULL` enables sensing during flat travel for diagnostics
or callers that choose it. Both moving modes gate each foot by stride phase,
sole height and motion relative to the support. The speed check needs samples
from consecutive physics ticks. The sensor allows for lateral slope height,
retains planted contacts in support space, and releases them on
lift-off, excessive stretch, support loss or reset. Surface normals define the
target's up axis. A changed support can blend through the receiver. Each sensor
releases only its own tokens. The caller supplies the rig's contact offsets and
stride phase, which must match the animation's foot timing.

Near a stride transition, a low, slow incoming sole can briefly share weight
with the outgoing foot. Idle contacts retain their support-local anchors
through braking. Moving supports allow additional lateral displacement while
traveling, with the same trailing-distance limit.
During active travel at 3.5 m/s or faster, a held sole rising at least
0.65 m/s and at least 8 mm above its support releases in late stance.
The sensor waits for the next stance before acquiring that foot again.
The rise speed is measured from consecutive surface clearance samples.
Travel without movement intent retains the normal braking behavior.

`ShSupportTarget.acquire_blend_seconds` and `release_blend_seconds` override
the rig's blend durations for a target and its release. Negative values use
the rig defaults. The ground sensor uses shorter durations for travel contacts
and retains the defaults for idle contacts. Other target producers keep the
rig defaults unless they explicitly set an override.

The [standalone ground contact example](../../tests/sh_character/examples/ground_contacts.gd)
uses a synthetic rig and support to exercise the sensor without game assets.

```gdscript
var receiver := ShPoseReceiver.new()
var target := ShSupportTarget.new(
	ShSupportTarget.SLOT_LEFT_HAND,
	grip_node,
	local_contact_transform,
	ShSupportTarget.Intent.LOCKED,
	ShSupportTarget.Source.STATION
)
var token := receiver.acquire(target)
receiver.update_local_transform(ShSupportTarget.SLOT_LEFT_HAND, token, next_local_transform)
receiver.release(ShSupportTarget.SLOT_LEFT_HAND, token)
```

## Optional adaptive traversal (`traversal/`)

`addons/sh_character/traversal/` provides generic physics-probed adaptive
traversal for `ShCharacter3D`: two-hand Kong vault, one-hand Speed vault,
two-hand pull-up mantle, jump-reachable ledge catch/hang/shimmy/climb-up, and
airborne wall run / directional wall kick. `ShTraversalController` uses
`ShFsmMachine` (`idle`, `vaulting`, `mantling`, `ledge_hanging`,
`wall_running`), runs at `process_physics_priority = 3` (yielding to
higher-priority station interactors), drives motion exclusively through
`ShCharacter3D` external control, tracks moving supports in support-local space,
and optionally submits `ShSupportTarget.Source.TRAVERSAL` hand locks to
`ShPoseReceiver`.

| Public class | Responsibility |
| --- | --- |
| `ShTraversalOffer` | Detached probe result (`Kind.NONE`, `VAULT_KONG`, `VAULT_SPEED`, `MANTLE`, `LEDGE_HANG`, `WALL_RUN`, or typed `rejection_reason`), weak support reference (`get_support_node()`), world contact/landing geometry, `hand_side`, `wall_side`, and support-local hand-plant transforms (`hand_left_local`, `hand_right_local`). Helpers: `is_valid()`, `is_vault()`, `is_wall_run()`, `rejected(reason)`. |
| `ShVaultMantleProbe` | Stateless physics probe (`probe(character, approach_direction, collision_mask, allow_ledge_hang, mantle_only)`) validating front face, overhead ceiling, obstacle height/depth classification, apex and standing landing clearance, slope limits, and support-local hand frames. The last two arguments default to `false`. A ledge hang fits each hand to the lip under it. `fit_ledge_hand(space, mask, exclude, support, edge_xz, travel_direction, top_y)` returns `{"transform": Transform3D}` for one hand's world grip near a point on the lip's front line, sliding off a step in the lip, or `{}` when there is nothing to grip. |
| `ShWallRunProbe` | Stateless physics probe (`probe(character, approach_direction, collision_mask, blocked_support_id)`) validating airborne vertical side walls, floor clearance, upper wall continuation, approach angle/speed, and same-wall re-latch cooldowns. |
| `ShTraversalController` | `Node` controller wiring `character_path`, optional `pose_receiver_owner_path`, and optional `external_priority_owner_path`. Exposes `probe_vault_or_mantle()`, `try_vault_or_mantle()`, `probe_wall_run()`, `try_wall_run()`, `try_wall_kick()`, `try_climb_from_ledge()`, `cancel_traversal()`, `is_traversal_active()`, `get_state_key()`, `get_active_kind()`, `get_active_kind_key()`, `get_traversal_progress()`, `get_hand_side()`, `get_wall_side()`, `get_shimmy_velocity()`, `get_shimmy_phase()`, `get_stepping_hand()`, `get_active_offer()`, `get_last_rejection_reason()`, `set_pose_receiver_override()`, and `clear_pose_receiver_override()`. |

Signals on `ShTraversalController`:

- `traversal_started(kind: ShTraversalOffer.Kind, offer: ShTraversalOffer)`
- `traversal_finished(kind: ShTraversalOffer.Kind, reason: StringName)`
- `traversal_rejected(reason: StringName)`

The controller's `kong_hand_release_progress`, `speed_hand_release_progress` and
`mantle_hand_release_progress` set the fraction of each motion at which hand
targets release. `mantle_hand_plant_progress` delays acquisition on a direct
mantle. A climb from a ledge hang retains its existing grip. The defaults
preserve the earlier timing. Set these properties on the controller instance
before traversal and keep the plant fraction below the release fraction.

Ledge hangs grip each lip with each hand separately. On an uneven lip the
lower hand catches first and the other follows after
`ledge_hand_catch_stagger_seconds` (when the hands differ by at least
`ledge_hand_stagger_min_offset`). `ledge_hang_feet_drop` and
`ledge_hang_wall_distance` place the hanging body under the lip. Shimmying
moves hand over hand: planted hands stay put while the body moves, and a hand
that lags `ledge_hand_step_trigger` behind its place beside the body lifts by
`ledge_hand_step_lift` and re-grips `ledge_hand_stride` ahead over
`ledge_hand_step_seconds`. The body waits while a planted hand lags more than
`ledge_hand_max_lag` (or `ledge_shimmy_speed × ledge_hand_step_seconds`, if
larger). `get_stepping_hand()` returns the lifted hand's slot, or `&""`.

Pass `mantle_only = true` as the third argument to
`probe_vault_or_mantle(direction, allow_ledge_hang, mantle_only)` or
`try_vault_or_mantle(direction, allow_ledge_hang, mantle_only)` to request a
standing landing on the obstacle. This skips vault and ledge-hang classification
while retaining the same support, height, slope, and clearance checks.

```gdscript
var traversal := ShTraversalController.new()
character.add_child(traversal)
traversal.character_path = traversal.get_path_to(character)
# Optional: yield to a higher-priority station interactor exposing is_station_active()
# traversal.external_priority_owner_path = traversal.get_path_to(station_interactor)
if traversal.try_vault_or_mantle(Vector3.FORWARD):
	print("Started traversal: %s" % traversal.get_active_kind_key())
```
