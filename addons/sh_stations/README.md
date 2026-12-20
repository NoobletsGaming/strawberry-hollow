# sh_stations

Reusable station capabilities and actor-local interaction behaviors for Godot.
Ordinary collision bodies can offer several capabilities. Each actor has one
interactor and registers only the behaviors it uses. The character motor owns
movement and collision. An optional pose receiver accepts support-local targets.

## Requirements and installation

Version 0.1.3 was developed with Godot 4.7.2 Mobile. Copy
`addons/sh_stations/`, `addons/sh_character/` and `addons/sh_fsm/` into the
same paths in a Godot project, then import the project. The verified dependency
versions are `sh_character` 0.7.1 and `sh_fsm` at
`5616f67`. Neither dependency imports this addon. No autoload, plugin
registration, stock station scene, character rig or game assets are required.

In 0.1.1, zip and sloth hand targets use the outward normal of the
handle or rope surface. Sloth targets remain on the rope during entry.
The target frame's +Y points away from the surface and -Z follows the
fingers. This is a compatible presentation correction with no input,
movement or API changes.

In 0.1.2, line supports can optionally supply local grip anchors on their
pulley node through `get_pulley_hand_grip_local`. The default retains the
width-based targets for existing supports. The API change is compatible.

In 0.1.3, the climb-wall family (`climb/`) adds `ParkourStationOffer.Mode.CLIMB_WALL`,
appended after the existing modes, and the registry role `CLIMB_WALL`. Interactors
gain `set_climb_presentation` and `claims_traversal_support`. The changes are
compatible.

## Getting started

Add a `ParkourTrampolineCapability` under a collision body. Position the
capability at the top attachment point. Set its support body and optional
support shape when they cannot be found from the parent. A second capability
on the same body can offer another interaction. Give each a priority to choose
which eligible offer wins.

Add a `ParkourStationInteractor` under the actor's `ShCharacter3D`, or set
`character_path` to the motor. Register a fresh behavior per actor before the
interactor enters the scene tree.

Attach this script to a Node with a `ShCharacter3D` child named `Character`.

```gdscript
extends Node

var stations: ParkourStationInteractor

func _ready() -> void:
	stations = ParkourStationInteractor.new()
	stations.register_behavior(ParkourStationOffer.Mode.TRAMPOLINE, ParkourTrampolineBehavior.new())
	stations.register_behavior(ParkourStationOffer.Mode.PERCH, ParkourPerchBehavior.new())
	$Character.add_child(stations)
	stations.station_released.connect(_on_station_released)

func _on_station_released(mode: ParkourStationOffer.Mode, reason: StringName) -> void:
	print(mode, " ", reason)
```

Send movement and jump/slide input to the motor with `set_intent`. Supply
grip with `stations.set_grip_pressed(held)` before the physics tick. Register
the same balance behavior for both balance modes, or the same line behavior
for both line modes, when using both variants on one actor. Never share a
behavior instance between actors. Capabilities discover the scene registry
and collision support through their parent or explicit bindings.

The interactor detects eligible contacts and consumes registered approach
offers during physics processing. Custom integrations can capture a contact,
ask a capability for an offer, select a winner, and request entry. Evaluation
has no side effects. Requests can be rejected for stale contacts, invalid
support, cooldown, blocked motion or an existing same-frame acceptance. Check
`ParkourStationEntryResult.accepted` and `reason` before using a result.
Priority wins first, then score, then the stable scene path. Only one session
is active per actor. Release and reset clear the targets owned by that session.

The [standalone example](examples/standalone_stations.gd) constructs ordinary
bodies and two actors, checks competing offers, cancellation, reset, re-entry
and optional pose targets. After importing a clean project, run it with

```sh
godot --headless --path . --script res://addons/sh_stations/examples/standalone_stations.gd
```

## Family setup

| Family | Setup and controls |
| --- | --- |
| Trampoline | Place the capability at the top of a collision body. Land to bounce, or hold Jump for a powered bounce. |
| Perch | Place the capability at the cap of a collision body. Hold Grip to catch, release Grip to stay, then Jump to hop or dismount, or Slide to drop. |
| Beam and balance rope | Configure the beam route or the rope's ordered post paths and support collision. Walk onto the route without Grip, then Jump or Slide to exit. |
| Sloth and zip line | Set the line end offset and zip mode. Register the line behavior for each mode used. An airborne contact catches automatically. Jump or Slide exits. |
| Swing | Place the capability at the gantry anchor and set the rope length. Hold Grip for an airborne catch, release Grip to stay, then Jump to launch or Slide to drop. |
| Climb wall | Add the capability anywhere on the wall, then register each hold's lip with `add_hold` or `add_box_hold`, marking holds with standing room above as `top_out`. Pass any other wall body to `claim_body`. Move toward the wall in the air to catch a hold. Left/Right shimmies and stops at the hold's ends. Jump with Up hops up or climbs out, Jump with Down hops down or lets go, and Jump with Left/Right leaps to the next hold in reach. Slide lets go. |

Line and swing trigger areas use collision mask `3`, covering actor layers
`1` and `2`, and collision layer `8`. Put the actor body on either detected
layer or adapt the trigger for your project's layers. A line can clear tracked
overlap candidates with `clear_capture_candidates()`.

A climb wall owns its holds: `claims_traversal_support` reports them, and a
`ShTraversalController` whose `external_priority_owner_path` names the
interactor leaves them to the station instead of starting a ledge hang, vault
or wall run there. Hand targets grip each lip with the fingers over it. Each foot
locks onto the first surface within `brace_leg_reach` of the hip when probed
toward the wall at a few downward angles: a hold top to stand on, or a hold face
or the wall to press against. A foot with nothing in reach dangles. All of them are
kept in the capability's space. A hold whose hang would put the feet in a floor
is never caught or hopped to.

The presentation hooks receive semantic keys. `set_hang_presentation` uses
`zip`, `sloth` and `crawl`. `set_swing_presentation` uses `swing`,
`swing_forward` and `swing_back`. An empty StringName clears the respective
cue. The swing hook also supplies lean and pump input. The aerial flip hook
uses its active flag to start or clear the flip cue.

The bare swing capability creates a handle target and trigger without meshes.
Add a visual under `get_swing_handle_node()` for the moving handle and draw
the rope from `get_rope_centerline_world()` samples. For lines, subclass
`ParkourLineCapability` and override `_update_capability_visuals()` or
`_update_pulley_visual()` to update your own art.

## Integration hooks

Subclass `ParkourStationInteractor` and override `set_balance_presentation`,
`set_hang_presentation`, `set_swing_presentation` or
`set_aerial_flip_presentation` to drive your own presentation. The base
implementations do nothing. Supply an optional `ShPoseReceiver` with
`set_pose_receiver` to enable contact handoff. The receiver can operate
without a rig. Target solving and rig tuning belong to `sh_character` and
the consuming game.

Subclass `ParkourStationBehavior` for another interpretation of a supported
mode. Override `evaluate`, `can_enter`, `enter`, `committed`, `update` and
`exit` as needed. Call `request_release` with a reason to end a session.
`tick_cooldown`, `before_idle_motion`, `try_airborne_entry`,
`try_grounded_entry`, `after_idle_motion`, `after_motion` and `reset` provide
additional lifecycle hooks. Use the capability and support subclasses for
geometry and callbacks such as bounce acceptance and rider progress. Supply
art, input mappings, animation and local game rules in the consuming project.

## Layout and migration

`core/` owns offers, arbitration, registry, contacts and coordination.
`trampoline/`, `perch/`, `balance/`, `line/`, `swing/` and `climb/` contain the
corresponding capabilities, support contracts and behaviors. Balance has
`beam/` and `rope/` subfolders. The rope path, footing and swing solver
are reusable helpers. Stock meshes, authored scenes and presentation adapters
belong to the game. Override support methods for custom geometry or visuals.

When migrating from the game-local station implementation, update script
paths from `features/stations/core/` and the corresponding family folders to
`addons/sh_stations/`. The public `Parkour*` class names remain unchanged.
Replace the game's default interactor with explicit behavior registration,
input and presentation adapters. Preserve resource UIDs when moving scripts
and update scene references. The Chibi integration remains under
`features/stations/`.

The addon has no runtime file writes or persistence. Runtime state belongs to
the actor or support instance. Godot may write its normal import metadata.

## Verification

From the Strawberry Hollow project, run the isolated boundary and portability
checks through its sandbox runner.

```sh
godot --headless --path . --script res://tests/run_all.gd -- --filter sh_stations
```

The portability check copies the three addons into a fresh Mobile project,
imports it, runs the example and boundary check, then checks that a seeded
game dependency is rejected. The API inventory below lists public declarations
and inherited interfaces remain available on subclasses.

## Public API

Signatures include overrides and hooks declared by each type. Public fields and
constants are listed by name. Follow the source links for types, defaults and
family-specific tuning. Subclasses also expose their inherited interfaces.

### [balance/balance_footing.gd](balance/balance_footing.gd)

Defined in `balance/balance_footing.gd`.

Constants include `STEP_LENGTH`, `FIRST_STEP_LENGTH`, `TOE_LEAD`, `SWING_HEIGHT`, `SETTLE_DURATION`, `IDLE_STAGGER`, `TURN_REACH`, `TURN_STEP_HEIGHT`.

Methods

```gdscript
func reset(progress: float, direction: float, beam_length: float) -> void
func is_settled() -> bool
func is_settling() -> bool
func prepare_turn(progress: float) -> bool
func advance(previous_progress: float, progress: float, delta: float) -> void
func walk_phase() -> float
func foot_at(side: int, interpolation: float) -> Vector3
```

### [ParkourBalanceBeamCapability](balance/beam/parkour_balance_beam_capability.gd)

Defined in `balance/beam/parkour_balance_beam_capability.gd`.

Public fields include `route_start_offset`, `route_end_offset`, `usable_span`, `beam_radius`, `landing_height_tolerance`, `landing_overhang`, `max_landing_impact_speed`.

Methods

```gdscript
func get_station_mode() -> ParkourStationOffer.Mode
func accepts_contact(contact: ParkourStationContact) -> bool
func get_balance_length() -> float
func get_balance_radius() -> float
func get_balance_progress(world_position: Vector3) -> float
func get_balance_feet_at(progress: float) -> Vector3
func get_balance_axis_at(_progress: float) -> Vector3
func get_balance_foot_surface(at: Vector3) -> Transform3D
func get_balance_grip_normal(_wrist: Vector3, _progress: float) -> Vector3
func make_landing_offer(contact: ParkourStationContact) -> ParkourStationOffer
```

### [ParkourBalanceBehavior](balance/parkour_balance_behavior.gd)

Defined in `balance/parkour_balance_behavior.gd`.

On rope bends, the inside hand approaches the collar from the incoming side
and guides along its surface ahead of the actor. Fingers point mostly up,
slightly along travel. The target supplies a downward elbow hint with a
small rearward component. The other hand remains free.
The approach angle and lead angle are controlled by
`BALANCE_ROPE_GUIDE_APPROACH_ANGLE` and `BALANCE_ROPE_GUIDE_LEAD_ANGLE`.
The soft approach clearance scales with the collar radius using
`BALANCE_ROPE_GUIDE_CLEARANCE_RADIUS_SCALE`. It is capped by the guide reach
and fades out before the contact locks.

Public fields include `cooldown`, `progress`, `direction`.

Constants include `Footing`, `BALANCE_COOLDOWN_SECONDS`, `BALANCE_WALK_SPEED`, `BALANCE_INPUT_THRESHOLD`, `BALANCE_TURN_THRESHOLD`, `BALANCE_MAX_UPWARD_SPEED`, `BALANCE_JUMP_OFF_SPEED`, `BALANCE_ROPE_APPROACH_MIN_INTENT_SQ`, `BALANCE_EXIT_CLEARANCE`, `BALANCE_EXIT_HEIGHT_CLEARANCE`, `BALANCE_ROPE_GRIP_LOCK_WEIGHT`, `BALANCE_ROPE_GUIDE_LEAD_ANGLE`, `BALANCE_ENTRY_BLEND_SPEED`, `BALANCE_ENTRY_MIN_DURATION`, `BALANCE_ENTRY_MAX_DURATION`, `BALANCE_ENTRY_SETTLE_LOAD`, `BALANCE_ENTRY_MAX_CARRY_SPEED`.

Methods

```gdscript
func movement_mode() -> StringName
func tick_cooldown(delta: float) -> void
func evaluate(offer: ParkourStationOffer) -> ParkourStationEntryResult
func can_enter(offer: ParkourStationOffer) -> bool
func enter(offer: ParkourStationOffer) -> bool
func committed(raw_support: ParkourStationSupport) -> void
func exit(reason: StringName, support: ParkourStationSupport) -> void
func reset() -> void
func update(delta: float, raw_support: ParkourStationSupport) -> void
func try_grounded_entry(registry: ParkourStationRegistry) -> bool
func make_step_offer(capability: ParkourStationCapability, contact: ParkourStationContact) -> ParkourStationOffer
func make_side_offer(capability: ParkourStationCapability, contact: ParkourStationContact) -> ParkourStationOffer
```

### [ParkourStationBalanceBend](balance/parkour_station_balance_bend.gd)

Defined in `balance/parkour_station_balance_bend.gd`.

Public fields include `identity`, `start`, `end`, `center`, `turn`, `grip_height`.

Methods

```gdscript
func _init( identity_value: int = -1, start_value: float = 0.0, end_value: float = 0.0, center_value: Vector3 = Vector3.ZERO, turn_value: float = 0.0, grip_height_value: float = 0.0 ) -> void
```

### [ParkourStationBalanceSupport](balance/parkour_station_balance_support.gd)

Defined in `balance/parkour_station_balance_support.gd`.

Methods

```gdscript
func requires_support_collision() -> bool
func requires_upright_transform() -> bool
func get_balance_length() -> float
func get_registry_roles() -> int
func get_balance_radius() -> float
func get_balance_progress(world_position: Vector3) -> float
func get_balance_feet_at(progress: float) -> Vector3
func get_balance_axis_at(_progress: float) -> Vector3
func get_balance_foot_surface(_at: Vector3) -> Transform3D
func get_balance_bend_at(_progress: float, _reach: float) -> ParkourStationBalanceBend
func get_balance_bend_exit_distance() -> float
func get_balance_grip_reach_distance() -> float
func get_balance_grip_radius() -> float
func get_balance_grip( _side: int, _previous_progress: float, _progress: float, _direction: float ) -> Vector4
func get_balance_grip_normal(_wrist: Vector3, _progress: float) -> Vector3
func make_landing_offer(contact: ParkourStationContact) -> ParkourStationOffer
func make_endpoint_offers(contact: ParkourStationContact) -> Array[ParkourStationOffer]
```

### [BalanceRopePath](balance/rope/balance_rope_path.gd)

Defined in `balance/rope/balance_rope_path.gd`.

Public fields include `points`, `distances`, `bends`, `length`.

Constants include `ROPE_RADIUS`, `POST_CLEARANCE`, `MIN_SPAN`, `MAX_GRADE`, `MAX_TURN`, `SAMPLE_SPACING`, `GRIP_REACH_DISTANCE`, `BEND_EXIT_DISTANCE`.

Methods

```gdscript
static func validation_error(anchors: PackedVector3Array) -> String
func build(anchors: PackedVector3Array, grip_heights: PackedFloat32Array) -> void
func at(distance: float) -> Vector3
func tangent_at(distance: float) -> Vector3
func nearest_distance(point: Vector3) -> float
func bend_at(distance: float, margin: float) -> Bend
```

### [ParkourBalanceRopeCapability](balance/rope/parkour_balance_rope_capability.gd)

Defined in `balance/rope/parkour_balance_rope_capability.gd`.

Public fields include `ordered_post_paths`, `attachment_offsets`, `grip_heights`, `usable_span`, `rope_radius`, `grip_reach`, `grip_radius`, `landing_extra_reach`, `landing_height_tolerance`, `endpoint_extra_reach`, `endpoint_height_tolerance`, `minimum_approach_dot`, `max_landing_impact_speed`.

`GUIDE_APPROACH_REACH_SCALE` extends the approach blend relative to
`grip_reach`. The exit blend retains the authored reach.

Constants include `DEFAULT_GRIP_HEIGHT`, `DEFAULT_GRIP_RADIUS`, `DEFAULT_ROPE_RADIUS`, `DEFAULT_LANDING_EXTRA_REACH`, `DEFAULT_ENDPOINT_HEIGHT_TOLERANCE`, `DEFAULT_MIN_APPROACH_DOT`, `DEFAULT_MAX_LANDING_IMPACT_SPEED`, `ROUTE_GEOMETRY`.

Methods

```gdscript
func get_station_mode() -> ParkourStationOffer.Mode
func accepts_contact(contact: ParkourStationContact) -> bool
func get_balance_length() -> float
func get_balance_radius() -> float
func get_balance_grip_radius() -> float
func get_balance_grip_reach_distance() -> float
func get_balance_progress(world_position: Vector3) -> float
func get_balance_feet_at(progress: float) -> Vector3
func get_balance_axis_at(progress: float) -> Vector3
func get_balance_foot_surface(at: Vector3) -> Transform3D
func get_balance_bend_at(progress: float, reach: float) -> ParkourStationBalanceBend
func get_balance_grip( side: int, previous_progress: float, progress: float, direction: float ) -> Vector4
func get_balance_grip_normal(wrist: Vector3, progress: float) -> Vector3
func make_landing_offer(contact: ParkourStationContact) -> ParkourStationOffer
func make_endpoint_offers(contact: ParkourStationContact) -> Array[ParkourStationOffer]
```

### [ParkourClimbBehavior](climb/parkour_climb_behavior.gd)

Defined in `climb/parkour_climb_behavior.gd`.

Public fields include `cooldown`, `phase`.

Enums include `Phase` (`NONE`, `CATCHING`, `HANGING`, `HOPPING`, `TOPPING`, `DROPPING`).

Constants include `HANDS`, `FEET` and the catch, hand, foot, hop, top-out and drop tuning constants.

Methods

```gdscript
func _init() -> void
func movement_mode() -> StringName
func tick_cooldown(delta: float) -> void
func get_hold() -> ParkourClimbHold
func get_hand_grip_label(slot: StringName) -> String
func try_airborne_entry(registry: ParkourStationRegistry) -> bool
func evaluate(offer: ParkourStationOffer) -> ParkourStationEntryResult
func can_enter(offer: ParkourStationOffer) -> bool
func enter(offer: ParkourStationOffer) -> bool
func committed(_support: ParkourStationSupport) -> void
func update(delta: float, _support: ParkourStationSupport) -> void
func exit(reason: StringName, _support: ParkourStationSupport) -> void
func reset() -> void
```

### [ParkourClimbHold](climb/parkour_climb_hold.gd)

Defined in `climb/parkour_climb_hold.gd`.

Public fields include `body_ref`, `body_id`, `local_a`, `local_b`, `local_normal`, `top_out`, `label`.

Methods

```gdscript
func _init( body_value: Node3D = null, a_world: Vector3 = Vector3.ZERO, b_world: Vector3 = Vector3.ZERO, normal_world: Vector3 = Vector3.BACK, top_out_value: bool = false, label_value: String = "" ) -> void
func get_body() -> Node3D
func is_valid() -> bool
func world_a() -> Vector3
func world_b() -> Vector3
func world_normal() -> Vector3
func world_tangent() -> Vector3
func length() -> float
func top_y() -> float
func point_at(distance: float) -> Vector3
func distance_of(world_point: Vector3) -> float
func standoff_of(world_point: Vector3) -> float
```

### [ParkourClimbWallCapability](climb/parkour_climb_wall_capability.gd)

Defined in `climb/parkour_climb_wall_capability.gd`.

Public fields include `hang_wall_distance`, `hang_feet_drop`, `shimmy_speed`, `brace_hip_height`, `brace_leg_reach`, `catch_lip_height`, `catch_reach`, `hop_reach_up`, `hop_reach_down`, `hop_reach_side`.

Methods

```gdscript
func get_station_mode() -> ParkourStationOffer.Mode
func get_registry_roles() -> int
func is_available() -> bool
func add_hold( body: Node3D, a_world: Vector3, b_world: Vector3, normal_world: Vector3, top_out: bool = false, label: String = "" ) -> ParkourClimbHold
func add_box_hold( body: Node3D, center_world: Vector3, size: Vector3, normal_world: Vector3, top_out: bool = false ) -> ParkourClimbHold
func clear_holds() -> void
func claim_body(body: Node) -> void
func claims_body(body: Object) -> bool
func get_holds() -> Array[ParkourClimbHold]
func hold_named(label: String) -> ParkourClimbHold
```

### [ParkourStationArbitrator](core/parkour_station_arbitrator.gd)

Defined in `core/parkour_station_arbitrator.gd`.

Methods

```gdscript
static func select_winner(offers: Array[ParkourStationOffer]) -> ParkourStationOffer
```

### [ParkourStationBehavior](core/parkour_station_behavior.gd)

Defined in `core/parkour_station_behavior.gd`.

Public fields include `character`, `interactor`.

Methods

```gdscript
func bind_lifecycle(owner: Node) -> bool
func begin_session(release: Callable) -> void
func end_session() -> void
func evaluate(_offer: ParkourStationOffer) -> ParkourStationEntryResult
func can_enter(_offer: ParkourStationOffer) -> bool
func enter(_offer: ParkourStationOffer) -> bool
func committed(_support: ParkourStationSupport) -> void
func update(_delta: float, _support: ParkourStationSupport) -> void
func exit(_reason: StringName, _support: ParkourStationSupport) -> void
func movement_mode() -> StringName
func tick_cooldown(_delta: float) -> void
func before_idle_motion(_jump_pressed: bool) -> void
func try_airborne_entry(_registry: ParkourStationRegistry) -> bool
func try_grounded_entry(_registry: ParkourStationRegistry) -> bool
func after_idle_motion(_registry: ParkourStationRegistry) -> void
func reset() -> void
func request_release(reason: StringName) -> void
func handle_input(_event: InputEvent) -> void
func clear_input() -> void
func after_motion(_delta: float) -> void
func make_side_offer(_capability: ParkourStationCapability, _contact: ParkourStationContact) -> ParkourStationOffer
```

### [ParkourStationCapability](core/parkour_station_capability.gd)

Defined in `core/parkour_station_capability.gd`.

Public fields include `priority`, `enabled`, `support_body`, `support_shape`.

Enums include `RegistryRole`.

Constants include `TRANSFORM_TOLERANCE`.

Methods

```gdscript
func get_station_mode() -> ParkourStationOffer.Mode
func get_registry_roles() -> int
func get_station_support() -> ParkourStationSupport
func requires_support_collision() -> bool
func creates_support_collision_at_runtime() -> bool
func requires_upright_transform() -> bool
func is_available() -> bool
func has_supported_station_transform() -> bool
static func is_transform_supported(value: Transform3D) -> bool
func register_offer_for_actor(actor: Node, offer: ParkourStationOffer) -> bool
func accepts_contact(_contact: ParkourStationContact) -> bool
func make_landing_offer(_contact: ParkourStationContact) -> ParkourStationOffer
func make_offer(contact: ParkourStationContact, target_value: Vector3 = Vector3.ZERO, score_value: float = 0.0) -> ParkourStationOffer
func stable_key() -> String
func bind_support_body(body: PhysicsBody3D) -> void
func resolved_support_body() -> PhysicsBody3D
func has_valid_support_collision() -> bool
func refresh_support_collision() -> bool
func owns_support_contact(collider: Object, shape_index: int = -1) -> bool
```

### [ParkourStationContact](core/parkour_station_contact.gd)

Defined in `core/parkour_station_contact.gd`.

Public fields include `opportunity`, `position`, `normal`, `incoming_velocity`, `approach_direction`, `impact_velocity`, `was_on_floor`, `target`, `actor_position`, `capsule_center`, `actor_velocity`, `actor_forward`, `capsule_radius`, `movement_mode`, `physics_frame`, `support_shape_index`, `support_body`.

Enums include `Opportunity`.

Methods

```gdscript
func _init( opportunity_value: Opportunity = Opportunity.APPROACH, position_value: Vector3 = Vector3.ZERO, normal_value: Vector3 = Vector3.UP, incoming_velocity_value: Vector3 = Vector3.ZERO, approach_direction_value: Vector3 = Vector3.ZERO, impact_velocity_value: float = 0.0, was_on_floor_value: bool = false, target_value: Vector3 = Vector3.ZERO ) -> void
```

### [ParkourStationContacts](core/parkour_station_contacts.gd)

Defined in `core/parkour_station_contacts.gd`.

Methods

```gdscript
func set_receiver(receiver: ShPoseReceiver) -> void
func set_target( slot: StringName, support: Node3D, local_transform: Transform3D, weight: float = 1.0, intent: ShSupportTarget.Intent = ShSupportTarget.Intent.LOCKED, pole: Vector3 = Vector3.ZERO ) -> void
func release(slot: StringName) -> void
func owns(slot: StringName, support: Node3D) -> bool
func release_all() -> void
```

### [ParkourStationEntryResult](core/parkour_station_entry_result.gd)

Defined in `core/parkour_station_entry_result.gd`.

Public fields include `decision`, `reason`, `accepted`.

Enums include `Decision`.

Methods

```gdscript
func _init(decision_value: Decision = Decision.REJECTED, reason_value: StringName = &"invalid_offer") -> void
static func accept() -> ParkourStationEntryResult
static func reject(reason_value: StringName) -> ParkourStationEntryResult
```

### [ParkourStationInteractor](core/parkour_station_interactor.gd)

Defined in `core/parkour_station_interactor.gd`.

Public fields include `character_path`, `enabled`, `character`, `contacts`.

Constants include `NO_ACTIVE_MODE`, `TRAVERSAL_CONTACT_SLOP`, `TRAVERSAL_PATH_SECTIONS`, `MOVEMENT_MODE_LOCOMOTION`, `MOVEMENT_MODE_TRAMPOLINE_COMPRESS`, `MOVEMENT_MODE_POLE_ATTRACT`, `MOVEMENT_MODE_POLE_PERCH`, `MOVEMENT_MODE_POLE_HOP`, `MOVEMENT_MODE_BALANCE_BEAM`, `MOVEMENT_MODE_BALANCE_ROPE`, `MOVEMENT_MODE_ZIP_LINE`, `MOVEMENT_MODE_SLOTH_LINE`, `MOVEMENT_MODE_ROPE_SWING`, `MOVEMENT_MODE_CLIMB_WALL`.

Signals

```gdscript
signal station_entered(mode: ParkourStationOffer.Mode, support: ParkourStationSupport)
signal station_released(mode: ParkourStationOffer.Mode, reason: StringName)
signal station_offer_rejected(offer: ParkourStationOffer, reason: StringName)
```

Methods

```gdscript
func register_behavior(mode: ParkourStationOffer.Mode, behavior: ParkourStationBehavior, replace_existing := false) -> bool
func set_grip_pressed(pressed: bool) -> void
func is_grip_hold_pressed() -> bool
func has_balance_footing() -> bool
func has_active_station() -> bool
func get_active_mode() -> int
func get_active_support() -> ParkourStationSupport
func get_movement_mode() -> StringName
func get_pose_receiver() -> ShPoseReceiver
func set_pose_receiver(receiver: ShPoseReceiver) -> void
func clear_pose_receiver_override() -> void
func release_active_station(reason: StringName = &"cancelled") -> bool
func swap_active_support(support: ParkourStationSupport) -> bool
func notify_support_entered(support: ParkourStationSupport) -> void
func get_station_registry() -> ParkourStationRegistry
func capture_station_contact( opportunity: ParkourStationContact.Opportunity = ParkourStationContact.Opportunity.APPROACH, impact_velocity: float = 0.0, was_on_floor: bool = false, approach_direction: Vector3 = Vector3.ZERO, position: Vector3 = Vector3.INF, normal: Vector3 = Vector3.UP ) -> ParkourStationContact
func choose_station_offer(offers: Array[ParkourStationOffer]) -> ParkourStationOffer
func evaluate_station_offer(offer: ParkourStationOffer) -> ParkourStationEntryResult
func request_station_entry(offer: ParkourStationOffer) -> ParkourStationEntryResult
func actor_planar_forward() -> Vector3
func planar_direction(delta_vec: Vector3) -> Vector3
func set_balance_presentation(_active: bool, _walk_phase: float = -1.0) -> void
func set_hang_presentation(_mode: StringName = &"", _phase_or_swing: float = 0.0) -> void
func set_swing_presentation( _mode: StringName = &"", _lean_radians: float = 0.0, _pump_sample: Vector2 = Vector2.ZERO ) -> void
func set_aerial_flip_presentation( _active: bool, _pitch_radians: float = 0.0, _progress: float = 0.0, _pivot_height: float = 0.68 ) -> void
func set_climb_presentation( _kind: StringName = &"", _progress: float = 0.0, _hand_side: float = 0.0, _shimmy_velocity: float = 0.0, _shimmy_phase: float = 0.0, _reach: float = 0.0 ) -> void
func claims_traversal_support(body: Object) -> bool
func traversal_segment_clear( from_feet: Vector3, to_feet: Vector3, extra_exclude: Array[RID] = [], capsule_height_override: float = -1.0 ) -> bool
func traversal_path_clear(path: Callable) -> bool
```

### [ParkourStationOffer](core/parkour_station_offer.gd)

Defined in `core/parkour_station_offer.gd`.

Public fields include `mode`, `source`, `support`, `contact`, `target`, `priority`, `score`, `stable_key`.

Enums include `Mode`.

Methods

```gdscript
func _init( mode_value: Mode = Mode.PERCH, source_value: ParkourStationCapability = null, support_value: ParkourStationSupport = null, contact_value: ParkourStationContact = null, target_value: Vector3 = Vector3.ZERO, priority_value: int = 0, score_value: float = 0.0, stable_key_value: String = "" ) -> void
```

### [ParkourStationOfferResolver](core/parkour_station_offer_resolver.gd)

Defined in `core/parkour_station_offer_resolver.gd`.

Public fields include `offer_consumer`.

### [ParkourStationRegistry](core/parkour_station_registry.gd)

Defined in `core/parkour_station_registry.gd`.

Constants include `ROLE_BALANCE_ENDPOINT`, `ROLE_PERCH_HOP_TARGET`, `ROLE_CLIMB_WALL`.

Methods

```gdscript
static func get_for_scene(scene: Node) -> ParkourStationRegistry
func register_capability(capability: Node, roles: int = 0) -> void
func unregister_capability(capability: Node) -> void
func register_support_body(capability: ParkourStationCapability, body: PhysicsBody3D) -> void
func unregister_support_body(capability: ParkourStationCapability, body: PhysicsBody3D) -> void
func get_capabilities_for_body(body: PhysicsBody3D) -> Array[Node]
func register_actor_interactor(actor_body: Node, interactor: Node) -> void
func unregister_actor_interactor(actor_body: Node, interactor: Node = null) -> void
func get_actor_interactor(actor_body: Node) -> Node
func register_offer(actor: Node, offer: ParkourStationOffer) -> bool
func take_offers_for_actor(actor: Node, physics_frame: int) -> Array[ParkourStationOffer]
func get_capabilities() -> Array[Node]
func get_balance_endpoint_capabilities() -> Array[Node]
func get_perch_hop_capabilities() -> Array[Node]
func get_climb_wall_capabilities() -> Array[Node]
```

### [ParkourStationSupport](core/parkour_station_support.gd)

Defined in `core/parkour_station_support.gd`.

Methods

```gdscript
func is_available() -> bool
```

### [ParkourLineBehavior](line/parkour_line_behavior.gd)

Defined in `line/parkour_line_behavior.gd`.

Public fields include `cooldown`, `progress`, `distance`, `length`, `zip_speed`, `zip_swing_amount`.

Constants include `LINE_HANG_CAPSULE_HEIGHT`, `LINE_MAX_ENTRY_DISTANCE`, `LINE_COOLDOWN_DROP`, `LINE_COOLDOWN_SLOTH_JUMP`, `LINE_COOLDOWN_ZIP_JUMP`, `LINE_COOLDOWN_ZIP_END`, `SLOTH_CRAWL_SPEED`, `SLOTH_INPUT_THRESHOLD`, `SLOTH_END_MARGIN`, `SLOTH_CRAWL_CYCLE_METRES`, `SLOTH_END_FORWARD_SPEED`, `SLOTH_END_UP_SPEED`, `SLOTH_JUMP_FORWARD_SPEED`, `SLOTH_JUMP_UP_SPEED`, `ZIP_MIN_SLOPE_ACCEL`, `ZIP_ENTRY_SETTLE_DURATION`, `ZIP_ENTRY_CATCH_DIP`, `SLOTH_ENTRY_SETTLE_DURATION`, `ZIP_END_MARGIN`, `ZIP_JUMP_FORWARD_RATIO`, `ZIP_JUMP_UP_SPEED`, `ZIP_END_FORWARD_RATIO`, `ZIP_END_UP_SPEED`, `ZIP_FULL_SWING_PROGRESS`, `ZIP_HAND_HALF_SPAN`, `SLOTH_HAND_FORWARD_OFFSET`, `IDLE`, `SETTLING`, `TRAVEL`, `ATTACH`, `SETTLE`, `RELEASE`.

Methods

```gdscript
func _init() -> void
func movement_mode() -> StringName
func tick_cooldown(delta: float) -> void
func evaluate(offer: ParkourStationOffer) -> ParkourStationEntryResult
func can_enter(offer: ParkourStationOffer) -> bool
func enter(offer: ParkourStationOffer) -> bool
func committed(raw_support: ParkourStationSupport) -> void
func update(delta: float, raw_support: ParkourStationSupport) -> void
func exit(reason: StringName, raw_support: ParkourStationSupport) -> void
func reset() -> void
```

### [ParkourLineCapability](line/parkour_line_capability.gd)

Defined in `line/parkour_line_capability.gd`.

Public fields include `end_offset`, `is_zip_line`, `rest_sag`, `loaded_sag`, `zip_speed_min`, `zip_speed_max`.

Constants include `CONNECTOR_REACH`.

Methods

```gdscript
func get_station_mode() -> ParkourStationOffer.Mode
func get_line_length() -> float
func get_line_is_zip() -> bool
func get_line_speed_limits() -> Vector2
func get_line_grab_progress(contact: ParkourStationContact) -> float
func get_line_grab_connector_world(progress: float) -> Vector3
func make_grab_offer( contact: ParkourStationContact, score_value: float = 0.0 ) -> ParkourStationOffer
func can_offer_line_grab(contact: ParkourStationContact) -> bool
func get_line_direction() -> Vector3
func get_rope_world_pos_at_t(t: float) -> Vector3
func get_rope_local_pos_at_u(u_raw: float) -> Vector3
func is_line_occupied() -> bool
func notify_rider_attach(t: float) -> void
func set_rider_progress(t: float) -> void
func notify_rider_release() -> void
func clear_capture_candidates() -> void
```

### [ParkourStationLineEntryPlan](line/parkour_station_line_entry_plan.gd)

Defined in `line/parkour_station_line_entry_plan.gd`.

Public fields include `valid`, `is_zip`, `progress`, `length`, `speed_limits`, `direction`, `target_feet`.

### [ParkourStationLineSupport](line/parkour_station_line_support.gd)

Defined in `line/parkour_station_line_support.gd`.

Methods

```gdscript
func requires_upright_transform() -> bool
func get_line_length() -> float
func get_line_is_zip() -> bool
func get_line_speed_limits() -> Vector2
func get_line_grab_progress(contact: ParkourStationContact) -> float
func can_offer_line_grab(_contact: ParkourStationContact) -> bool
func get_line_direction() -> Vector3
func get_rope_world_pos_at_t(_progress: float) -> Vector3
func get_line_grab_connector_world(progress: float) -> Vector3
func get_pulley_handle_world_pos() -> Vector3
func get_pulley_node() -> Node3D
func get_pulley_hand_grip_local(_side: int) -> Vector3
func get_pulley_handle_half_width() -> float
func get_line_rope_radius() -> float
func get_line_feet_at(progress: float, is_zip: bool) -> Vector3
func is_line_occupied() -> bool
func notify_rider_attach(_progress: float) -> void
func set_rider_progress(_progress: float) -> void
func notify_rider_release() -> void
func make_grab_offer(contact: ParkourStationContact, score_value: float = 0.0) -> ParkourStationOffer
func make_line_entry_plan(contact: ParkourStationContact) -> ParkourStationLineEntryPlan
```

### [ParkourPerchBehavior](perch/parkour_perch_behavior.gd)

Defined in `perch/parkour_perch_behavior.gd`.

Public fields include `cooldown`, `hold_time`, `crunch_load`, `phase`.

Enums include `Phase`.

Constants include `COOLDOWN_SECONDS`, `PERCH_MAX_IMPACT_VELOCITY`, `PERCH_ATTRACT_HORIZONTAL_RADIUS`, `PERCH_ATTRACT_MIN_HEIGHT_BELOW`, `PERCH_ATTRACT_MAX_HEIGHT_ABOVE`, `PERCH_ATTRACT_MAX_UPWARD_SPEED`, `PERCH_ATTRACT_SPEED`, `PERCH_ATTRACT_MIN_DURATION`, `PERCH_ATTRACT_MAX_DURATION`, `PERCH_CRUNCH_DURATION`, `PERCH_CRUNCH_PEAK_LOAD`, `PERCH_CROUCH_STEADY_LOAD`, `PERCH_AIM_INPUT_THRESHOLD`, `PERCH_DISMOUNT_MIN_HORIZONTAL_SPEED`, `PERCH_DISMOUNT_JUMP_MULTIPLIER`, `POLE_HOP_SPEED`, `POLE_HOP_MIN_DURATION`, `POLE_HOP_MAX_DURATION`, `POLE_HOP_ARC_RATIO`, `POLE_HOP_MIN_ARC`, `POLE_HOP_MAX_ARC`, `IDLE`, `ATTRACT`, `PERCH`, `HOP`, `START_ATTRACT`, `START_PERCH`, `START_HOP`, `ARRIVE`, `FINISH`.

Methods

```gdscript
func _init() -> void
func movement_mode() -> StringName
func tick_cooldown(delta: float) -> void
func evaluate(offer: ParkourStationOffer) -> ParkourStationEntryResult
func can_enter(offer: ParkourStationOffer) -> bool
func enter(offer: ParkourStationOffer) -> bool
func committed(support: ParkourStationSupport) -> void
func try_airborne_entry(registry: ParkourStationRegistry) -> bool
func update(delta: float, raw_support: ParkourStationSupport) -> void
func exit(reason: StringName, _support: ParkourStationSupport) -> void
func reset() -> void
```

### [ParkourPerchCapability](perch/parkour_perch_capability.gd)

Defined in `perch/parkour_perch_capability.gd`.

Public fields include `attachment_offset`, `usable_radius`, `height_tolerance`, `allowed_approach_directions`, `allow_hop_to`, `allow_hop_from`.

Enums include `ApproachDirection`.

Methods

```gdscript
func can_hop_to() -> bool
func can_hop_from() -> bool
func get_perch_attachment_world() -> Vector3
func get_perch_surface_radius() -> float
func allows_approach_contact(contact: ParkourStationContact, target: Vector3) -> bool
func make_landing_offer(contact: ParkourStationContact) -> ParkourStationOffer
func make_hop_offer(contact: ParkourStationContact, score_value: float) -> ParkourStationOffer
```

### [ParkourStationPerchSupport](perch/parkour_station_perch_support.gd)

Defined in `perch/parkour_station_perch_support.gd`.

Methods

```gdscript
func requires_support_collision() -> bool
func requires_upright_transform() -> bool
func get_station_mode() -> ParkourStationOffer.Mode
func get_registry_roles() -> int
func get_perch_attachment_world() -> Vector3
func get_perch_surface_radius() -> float
func can_hop_to() -> bool
func can_hop_from() -> bool
func hop_distance_limits() -> Vector2
func hop_alignment_threshold() -> float
func make_landing_offer(contact: ParkourStationContact) -> ParkourStationOffer
func make_hop_offer(contact: ParkourStationContact, score_value: float) -> ParkourStationOffer
```

### [ParkourRopeSwingCapability](swing/parkour_rope_swing_capability.gd)

Defined in `swing/parkour_rope_swing_capability.gd`.

Public fields include `rope_length`, `max_swing_angle_deg`, `swing_pump_accel`, `launch_boost_up`, `is_ridden`.

Constants include `Cable`, `CONNECTOR_REACH`, `INTERACTOR_CONNECTOR_REACH`, `GRIP_SPACING`, `GRIP_DROP`, `GRIP_BACKSET`.

Methods

```gdscript
func reset_fixture() -> void
func get_station_mode() -> ParkourStationOffer.Mode
func set_ridden(ridden: bool) -> void
func set_ridden_pose(knot: Vector3, plane_forward: Vector3) -> void
func get_connector_world() -> Vector3
func get_connector_velocity() -> Vector3
func get_hand_grip_world(side: int) -> Vector3
func get_swing_handle_node() -> Node3D
func get_swing_hand_grip_local(side: int) -> Vector3
func get_swing_anchor_world() -> Vector3
func get_swing_rope_length() -> float
func get_swing_max_angle() -> float
func get_swing_pump_accel() -> float
func get_swing_launch_boost() -> float
func get_swing_connector_world() -> Vector3
func get_swing_connector_velocity() -> Vector3
func is_swing_occupied() -> bool
func set_swing_ridden(ridden: bool) -> void
func set_swing_ridden_pose(knot: Vector3, plane_forward: Vector3) -> void
func get_swing_hand_grip_world(side: int) -> Vector3
func make_swing_offer(contact: ParkourStationContact) -> ParkourStationOffer
func get_rope_centerline_world(interpolated: bool = false) -> PackedVector3Array
```

### [ParkourStationSwingEntryPlan](swing/parkour_station_swing_entry_plan.gd)

Defined in `swing/parkour_station_swing_entry_plan.gd`.

Public fields include `valid`, `moving`, `anchor`, `length`, `max_angle`, `pump_accel`, `launch_boost_up`, `connector`, `connector_velocity`, `plane_forward`, `angle`, `target_feet`, `entry_offset`, `angular_velocity`.

### [ParkourStationSwingSupport](swing/parkour_station_swing_support.gd)

Defined in `swing/parkour_station_swing_support.gd`.

Constants include `ParkourSwingSolver`.

Methods

```gdscript
func get_swing_anchor_world() -> Vector3
func get_swing_rope_length() -> float
func get_swing_max_angle() -> float
func get_swing_pump_accel() -> float
func get_swing_launch_boost() -> float
func get_swing_connector_world() -> Vector3
func get_swing_connector_velocity() -> Vector3
func is_swing_occupied() -> bool
func set_swing_ridden(_ridden: bool) -> void
func set_swing_ridden_pose(_knot: Vector3, _plane_forward: Vector3) -> void
func get_swing_hand_grip_world(_side: int) -> Vector3
func get_swing_handle_node() -> Node3D
func get_swing_hand_grip_local(_side: int) -> Vector3
func make_swing_offer(contact: ParkourStationContact) -> ParkourStationOffer
func make_swing_entry_plan( contact: ParkourStationContact, max_entry_distance: float = 0.70 ) -> ParkourStationSwingEntryPlan
```

### [ParkourSwingBehavior](swing/parkour_swing_behavior.gd)

Defined in `swing/parkour_swing_behavior.gd`.

Public fields include `swing_cooldown`, `swing_angle`, `swing_angular_velocity`, `last_swing_release_kind`, `swing_backflip_progress`, `swing_backflip_active`.

Constants include `SWING_HANG_CAPSULE_HEIGHT`, `SWING_MAX_ENTRY_DISTANCE`, `SWING_COOLDOWN_SECONDS`, `SWING_ENTRY_BLEND_DURATION`, `SWING_STEER_DEG_PER_SEC`, `SWING_PUMP_ANIM_THRESHOLD`, `SWING_BACKFLIP_DURATION`, `SWING_BACKFLIP_MAX_INITIAL_TURN_SLOPE`, `Solver`, `IDLE`, `GRIP`, `FLIP`, `ENTER`, `RELEASE`, `START_FLIP`, `FINISH_FLIP`.

Methods

```gdscript
func _init() -> void
func bind_lifecycle(owner: Node) -> bool
func movement_mode() -> StringName
func tick_cooldown(delta: float) -> void
func evaluate(offer: ParkourStationOffer) -> ParkourStationEntryResult
func can_enter(offer: ParkourStationOffer) -> bool
func enter(offer: ParkourStationOffer) -> bool
func committed(raw_support: ParkourStationSupport) -> void
func update(delta: float, raw_support: ParkourStationSupport) -> void
func after_motion(delta: float) -> void
func exit(reason: StringName, raw_support: ParkourStationSupport) -> void
func reset() -> void
```

### [ParkourSwingSolver](swing/parkour_swing_solver.gd)

Defined in `swing/parkour_swing_solver.gd`.

Methods

```gdscript
static func advance( delta_seconds: float, angle: float, angular_velocity: float, rope_length: float, input: float, pump_accel: float, max_angle: float ) -> Vector2
static func maximum_arc(max_angle: float) -> float
static func feet_at(plane_forward: Vector3, knot: Vector3, lean: float) -> Vector3
```

### [swing/rope_swing_cable.gd](swing/rope_swing_cable.gd)

Defined in `swing/rope_swing_cable.gd`.

Public fields include `points`.

Constants include `POINT_COUNT`, `LAST_POINT`, `CONSTRAINT_PASSES`, `MAX_STEP`, `HANDLE_INVERSE_MASS`, `RIDER_SLACK`, `FREE_DAMPING`, `RIDDEN_DAMPING`.

Methods

```gdscript
func _init(hanging_end: Vector3) -> void
func advance(delta: float, gravity: Vector3, ridden: bool, ridden_end: Vector3) -> void
```

### [ParkourStationTrampolineSupport](trampoline/parkour_station_trampoline_support.gd)

Defined in `trampoline/parkour_station_trampoline_support.gd`.

Methods

```gdscript
func requires_support_collision() -> bool
func requires_upright_transform() -> bool
func get_base_bounce_velocity() -> float
func get_super_bounce_multiplier() -> float
func on_bounce_accepted() -> void
func get_bounce_attachment_world() -> Vector3
func get_usable_radius() -> float
func set_compression_depth(_depth: float) -> void
func make_landing_offer(contact: ParkourStationContact) -> ParkourStationOffer
```

### [ParkourTrampolineBehavior](trampoline/parkour_trampoline_behavior.gd)

Defined in `trampoline/parkour_trampoline_behavior.gd`.

Public fields include `cooldown`, `super_bounce_active`, `super_bounce_grace_timer`, `last_velocity`, `last_super_mult`, `pump_tier`, `compression_duration`, `compression_depth`, `compression_progress`.

Enums include `Phase`.

Constants include `COOLDOWN_SECONDS`, `MIN_IMPACT_VELOCITY`, `MAX_PUMP_TIER`, `PASSIVE_VELOCITY_RATIO`, `TIER1_VELOCITY_RATIO`, `TIER2_VELOCITY_RATIO`, `CANCEL_REBOUND_SECONDS`, `MIDAIR_CANCEL_SCALE`, `EVENT_COMPRESS`, `EVENT_CANCEL`, `EVENT_AIRBORNE`, `EVENT_FINISH`, `STATE_IDLE`, `STATE_COMPRESS`, `STATE_CANCEL`, `STATE_AIRBORNE`.

Methods

```gdscript
func _init() -> void
func phase() -> Phase
func evaluate(offer: ParkourStationOffer) -> ParkourStationEntryResult
func movement_mode() -> StringName
func tick_cooldown(delta: float) -> void
func before_idle_motion(jump_pressed: bool) -> void
func after_idle_motion(registry: ParkourStationRegistry) -> void
func clear_pump() -> void
func update(delta: float, raw_support: ParkourStationSupport) -> void
func exit(reason: StringName, raw_support: ParkourStationSupport) -> void
func reset() -> void
func can_enter(offer: ParkourStationOffer) -> bool
func enter(offer: ParkourStationOffer) -> bool
func committed(support: ParkourStationSupport) -> void
```

### [ParkourTrampolineCapability](trampoline/parkour_trampoline_capability.gd)

Defined in `trampoline/parkour_trampoline_capability.gd`.

Public fields include `base_bounce_velocity`, `super_bounce_multiplier`, `attachment_offset`, `usable_radius`, `height_tolerance`, `allowed_approach_directions`.

Enums include `ApproachDirection`.

Signals

```gdscript
signal bounce_accepted
```

Methods

```gdscript
func get_station_mode() -> ParkourStationOffer.Mode
func get_base_bounce_velocity() -> float
func get_super_bounce_multiplier() -> float
func get_bounce_attachment_world() -> Vector3
func on_bounce_accepted() -> void
func make_landing_offer(contact: ParkourStationContact) -> ParkourStationOffer
```
