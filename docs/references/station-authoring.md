# Station authoring

Station behaviours are reusable capability nodes. Attach them to ordinary
collision-ready geometry. The supporting body does not need a station script or
a station-specific root type. A capability owns its authored contact settings
and offers them through the shared typed station contract. The actor's station
consumer—either the legacy runner (`ParkourController`) or New Chibi's
`ParkourStationInteractor` (`features/stations/core/parkour_station_interactor.gd`,
driving `ShCharacter3D` with optional `#129` `ShPoseReceiver` IK)—decides
whether to accept an offer. Station gameplay remains solver-optional and works
end-to-end with no pose receiver attached.

## Add a perch to ordinary geometry

1. Create or select a `StaticBody3D` with an enabled `CollisionShape3D` that
   gives Chibi enough flat top to land on. A visual mesh alone cannot support a
   perch.
2. Add a `ParkourPerchCapability` child node and place its local origin at the
   perch surface. Set **Attachment Offset** in local coordinates for a target
   away from the node origin. The capability's local **-Z** axis marks its
   front.
3. Leave **Support Body** empty to use the nearest ancestor physics body. Set it
   explicitly only when the capability sits outside the body's subtree.
4. Set **Usable Radius** and **Height Tolerance** for the contact area. Choose
   **Allowed Approach Directions** relative to the capability's front, back,
   left and right. Directions classify which side Chibi reaches the attachment
   from at contact. **Front** means the actor is on the local **-Z** side.
   Configure **Allow Hop To** and **Allow Hop From** to restrict how Chibi can
   connect to and leave the perch. **Priority** resolves overlap with other
   valid capabilities. Larger values win.
5. Save the level. The capability node and Inspector values are part of the
   scene, and the support body resolves again when the scene is loaded.

The scene registers capabilities automatically when they enter the tree and
removes them when they leave. No extra level setup is required.

## Transform and support requirements

Set capability and support-body transforms to unit scale with no reflection or
shear. Size collision with the shape resource dimensions. Keep the body and
its `CollisionShape3D` at unit scale. Perch, trampoline, balance, and line
capabilities also require local **Y** to point up. Yaw rotation is supported.
Swing capabilities support rigid rotation in any direction. Unsupported
transforms disable offers and produce an Inspector warning. A balance-rope
anchor may rotate, but must keep unit scale.

Static support capabilities need an enabled collision shape. Leave **Support
Body** empty to use the nearest ancestor `PhysicsBody3D`. Choose **Support
Shape** when only one shape on a multi-shape body should count. Lines and swings
own airborne trigger areas and do not need a support body. The stock pole and
trampoline create their collision bodies at runtime, so they do not need an
Inspector body assignment.

## Put more than one capability on a structure

Add another capability as a sibling under the same physics body, with its own
attachment transform and settings. For example, a single pole may offer both a
perch and a trampoline. When both offers are valid for the same contact,
**Priority** chooses the higher value. Equal priorities use distance to the attachment or the existing hop aim score,
then the scene path. An invalid higher-priority offer does not hide a
valid lower-priority one. Rejected offers do not move the runner or trigger
capability effects.

The example at
[`tests/fixtures/station_capabilities/station_authoring_playtest.tscn`](../../tests/fixtures/station_capabilities/station_authoring_playtest.tscn)
contains two plain `StaticBody3D` branch blocks sized wider than Chibi's
footprint. The brown block has a perch component with a custom anchor, radius
and height tolerance. Its magenta pin marks the anchor, and the capability's
local **-Z** faces the front approach step. The brown block allows front
approaches only. The separate rear step is on the opposite side and exercises
the rejected direction. The blue block carries both perch and trampoline
components. The trampoline has priority 10 on their shared top contact. Its
**Attachment Offset** can place a generic trampoline target on the top
surface, as the stock trampoline does.

## Other reusable station capabilities

- **Balance beam** — Add `ParkourBalanceBeamCapability` to a collision-backed
  structure. Set **Route Start Offset**, **Route End Offset**, **Usable Span**,
  and **Beam Radius** in the Inspector. Local **-Z** is the default direction.
  The capability samples and offers a route over existing collision.
- **Balance rope** — Add `ParkourBalanceRopeCapability` to a support structure.
  Set **Ordered Post Paths** to the route anchors and configure optional
  **Attachment Offsets**, **Grip Heights**, and **Usable Span**. The list order
  defines the rope route.
- **Sloth line and zip line** — Add `ParkourLineCapability` to a line anchor.
  Configure **End Offset**, **Is Zip Line**, sag, and speed values. The
  capability builds an actor-neutral air grab trigger (serving both legacy
  runner and `ShCharacter3D` actors), samples the sagging line and offers
  the typed entry plan. The stock `ParkourLine` scene adapter inherits it and
  provides the cable and pulley visuals.
- **Rope swing** — Add `ParkourRopeSwingCapability` at the authored anchor
  origin. Configure **Rope Length**, **Max Swing Angle Deg**, **Swing Pump
  Accel**, and **Launch Boost Up**. The capability supplies the cable, handle,
  and grab trigger. The stock `ParkourRopeSwing` scene adapter inherits it.

All capabilities inherit **Enabled**, **Priority**, **Support Body**, and
optional **Support Shape** from `ParkourStationCapability`. Stock beam and
balance-rope roots compose capability nodes with their generated route
geometry and collision. The stock pole, line, trampoline and swing roots inherit
their capabilities, so their existing scene paths and authored settings use
the same typed station offer contract.

## Playtest the example

Open the fixture scene in Godot and use **Run Current Scene (F6)**. It instances
the production `features/runner/chibi_runner.tscn` and leaves its movement
profile unchanged.

On desktop, start on the step and face the brown branch. Hold **W** toward it,
then release **W** to brake near the edge. Press **W** and **Space** together,
release **Space** after the press registers, and keep **W** held for about a
quarter-second while Chibi rises. Release **W** and let Chibi land on the
perch. Tap **Space** again to jump away. Repeat from the rear step behind the
brown branch to confirm the front-only restriction. Use the same approach on
the blue branch to see its higher-priority trampoline take the shared top
contact. The front steps are joined. Walk to the second lane with **D**.

On a landscape touch layout, push the left movement stick toward the brown
branch, then recenter it to brake. Push it forward while tapping the on-screen
**Jump** button. Release **Jump** after the press registers, keep the stick
forward for about a quarter-second while Chibi rises, then recenter it and let
Chibi land. Tap **Jump** again to leave. Repeat from the rear step behind the
brown branch, then use the same sequence on the blue branch. The automated
station authoring check exercises both approaches, the multi-capability route
and perch exit through Chibi's simulated touch input path.

The following command checks authoring and persistence in an isolated test folder.

```sh
godot --headless --path . --script res://tests/run_all.gd -- --filter station_authoring --jobs 1
```

The check saves the fixture as a scene under `user://`, reloads it, checks the
Inspector-authored fields and default support binding, then exercises the
single-perch and multi-capability routes with desktop and simulated landscape
touch input.

## Actor behavior and lifecycle

`ParkourStationInteractor` selects offers and owns the active session for one
actor. Each registered `ParkourStationBehavior` owns its runtime state. The
stock registration maps trampoline, perch, beam and rope balance, zip and sloth
line, and rope swing to their respective behaviors. Beam and rope share one
behavior instance, as do zip and sloth line. Separate actors always need
separate instances.

To supply a behavior for an existing offer mode, create a
`ParkourStationBehavior` subclass and register a fresh instance before the
actor enters the scene tree. Replacement must be explicit. Registration is
closed once the interactor enters the tree.

```gdscript
var behavior := MyPerchBehavior.new()
var registered := interactor.register_behavior(
    ParkourStationOffer.Mode.PERCH, behavior, true
)
assert(registered)
```

The behavior can implement `evaluate` to reject an offer without changing
state, `can_enter` to recheck mutable conditions, and `enter` to acquire
control. A failed `enter` must leave no control or support state behind.
`committed` runs after the interactor installs the session. The interactor
calls `update` while that session is active and `exit` after clearing it.
Call `request_release` to end the session. Release callbacks from an older
session cannot end a later one. Release contact targets and presentation in
`exit`, and clear persistent state in `reset`. The interactor releases any
remaining shared contact targets on exit or reset.

The optional hooks route input and focus loss, cooldown ticks, idle entry
probes and side contacts to each registered instance once. `after_motion`
runs after the active update even after release, allowing swing backflip
presentation to finish during ordinary locomotion. The character remains the
motion authority. Behaviors submit requests through its existing methods.

Designers can reuse the same capability on ordinary geometry or attach
multiple capabilities to one support. Configure the capability's settings
and priority in the Inspector. Keep actor state in the behavior and authored
geometry and tuning in the capability. The
[`test_parkour_station_behavior.gd`](../../tests/test_parkour_station_behavior.gd)
fixture registers a small independent behavior and checks rejection, failed
entry, routing, release, stale callbacks and re-entry.

## Station file layout

| Family | Location and ownership |
| --- | --- |
| Core | `features/stations/core/` contains the offer contract, registry, arbitration, actor interactor, shared contacts and behavior base. |
| Perch | `features/stations/perch/` contains the perch support, capability, behavior and stock pole. |
| Balance | `features/stations/balance/` contains shared footing, bends, support and behavior. The `beam/` and `rope/` folders contain their respective capabilities and stock geometry. |
| Line | `features/stations/line/` contains the line support, entry plan, capability, behavior and stock scene. |
| Swing | `features/stations/swing/` contains swing support, entry plan, capability, behavior, solver and stock cable scene scripts. |
| Trampoline | `features/stations/trampoline/` contains the support, capability, behavior and stock scene. |

The earlier `capabilities/`, `interactor/` and `movement/` folders were
split by family. The stock `pole/`, `balance_beam/`, `balance_rope/` and
`rope_swing/` content moved to the locations above. The shared palette,
moving platform and rotating grip keep their existing locations. Resource UIDs
move with their scripts.

The offer, registry, arbitration, support and lifecycle contracts are candidates
for reuse by other projects. Stock scenes, meshes, visual palettes and the
specific traversal rules and tuning remain game content. The actor integration
currently uses Chibi's station behaviors and the shared character and state
machine APIs. The folder layout alone does not define an independent addon API.
