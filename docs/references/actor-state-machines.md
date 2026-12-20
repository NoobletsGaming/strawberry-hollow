# Actor state machines

This reference describes the runner and gives design defaults for future actor motion, activities, expressions, and villager orders.

## Current runner

[The runner scene](../../features/runner/chibi_runner.tscn) contains the Godot State Charts plugin tree. Its compound states group ledge traversal, wall climbing, and interactive stations. The serialized transitions use named `to_*` events.

[ParkourController](../../features/runner/movement/parkour_controller.gd) owns runner physics and dispatches movement through `current_state`. `transition_to()` performs state-exit cleanup, updates that string, then sends the matching event to the chart. Physics dispatch also matches `current_state`. Keep the chart and controller in sync when touching this integration. `TouchControlsHUD` binds the chart to its optional state debugger and receives separate HUD values from the runner.

The runner exposes `get_contact_snapshot()` for traversal presentation. The snapshot describes the current phase, direction, and the selected source and destination contacts. Physics resolves whether Chibi can step, pull back, push off, or catch. Animation reads that result and poses the body around the resolved contacts. An ordinary ledge can supply contacts through collision geometry. For an authored ledge, a [ParkourLedgeAnchorOffer](../../features/runner/movement/parkour_ledge_anchor_offer.gd) marker sits on the edge as a child of its collision support. Its local +Z points out from the wall and its local +X follows the edge. The runner resolves that marker against the support's current transform.

Expressions have a separate runner-local owner. [RunnerAutomaticReactions](../../features/runner/expressions/scripts/runner_automatic_reactions.gd) observes the current movement state, animation label, floor contact, flow, and scarf phase. Adaptive traversal also reads the runner’s accepted contact snapshot for effort and successful catches. It selects the automatic face. [ExpressionDirector](../../features/runner/expressions/scripts/expression_director.gd) arbitrates held or timed requests for face and cloud outputs. The channels can be controlled independently. Priority wins, with the latest handle winning ties.

The existing [interruption check](../../tests/test_expression_interruptions.gd) records an important contract. During a real fall, the automatic gasp or squeal takes precedence over an ordinary held sleepy request. A high-priority picker choice can interrupt that reaction. Choosing Auto releases the picker request and restores the current automatic fall face while clearing the picker cloud. The separate [manual expression check](../../tests/test_manual_expressions.gd) covers the full expression set, held requests, channels, cancellation, and respawn cleanup.

## Typed transition graph

For new stateful behavior, prefer typed state and event IDs. Define each transition with a source, event, target, and any guard. A guard reads actor and world state and returns an allow or reject result. Entry and exit effects run only after a transition is accepted. Keep guards repeatable and free of side effects.

| Source | Event | Target | Guard example |
| --- | --- | --- | --- |
| Locomotion | Jump pressed | Airborne | Actor is grounded and jump is allowed |
| Job available | Order submitted | Working | Actor can perform the order and its target is valid |
| Working | Step completed | Complete | Every required work step is complete |

The table is a design example for future systems. Current runner transitions remain serialized in the State Charts scene and bridged by string state names and events. A migration can add a typed GDScript facade or typed graph definition around those integrations. Validate the current source state before applying an event, reject unknown state or event IDs, and report rejected transitions with the guard that failed. Keep event data typed as well, including an actor ID, target ID, or order ID when the transition needs that context.

Use shared, read-only definitions for graph shape, transition IDs, guard IDs, and authored parameters. Keep the live state, timers, current order, retries, and progress in an instance owned by one actor. Godot caches loaded resources and returns the cached reference while it is held, so mutating a shared resource can affect other users of that resource. Keep definitions immutable at runtime and place actor-owned values in per-instance nodes or state objects. See the [Godot Resource reference](https://docs.godotengine.org/en/stable/classes/class_resource.html).

Keep the world session scoped to the loaded world. Autoloads suit services that span the application’s lifetime, such as `GameSettings`. A shared graph definition can be a Resource that actors reference directly. [Godot guidance on Autoloads](https://docs.godotengine.org/en/4.7/tutorials/best_practices/autoloads_versus_regular_nodes.html)

## Keep actor concerns separate

Motion owns collision, locomotion, and traversal. An activity owns its work steps, accepted inputs, and completion. Expression arbitration owns face and cloud presentation. An activity can require stable footing, define how to respond to a fall, or request motion toward a target. Expressions can observe those events. The progression service handles XP when it receives an accepted completion. [Activity progression](activity-progression.md)

For future villager jobs, give each step a clear owner.

1. A job selector chooses a valid next goal from world conditions, permissions, and actor needs.
2. A job executor advances the accepted order through work steps, retries, cancellation, and completion.
3. A movement controller follows a route and reports arrival, blockage, or failure.

Player-directed orders and autonomous decisions should enter the same order validation and execution path. Their intent providers can differ. The shared path keeps permission checks, cancellation, movement requests, failure handling, and saved results consistent. Movement systems remain the only owners of actor position.

## World ownership and persistence

The runner and local expression reactions remain actor-local. Future world-owned workers can use the same ownership boundary across streamed chunks.

Store persistent actor state under a stable world ID and actor ID. Save an accepted order and durable work progress with the owning world or chunk. On return after unloading, rebuild the actor view from its shared definition and saved state. Use the [authoritative world clock](world-streaming-and-time.md#authoritative-world-clock) for timed work and schedules. Never require a transient actor node or an observer's signal history to recover an accepted order.

If LAN gains persistent world operations, the host should validate orders and actor identity before committing state. Guests can submit intent and apply accepted state through versioned snapshots and patches. [Godot multiplayer guidance](https://docs.godotengine.org/en/4.7/tutorials/networking/high_level_multiplayer.html)

The pinned [typed PHP state-machine implementation](https://github.com/bonlineza/typed-state-machine/tree/377e011618bf471ef186da6b1334f245d44864b0/src/TypedStateMachines) is a design-pattern reference for explicit typed states and transitions. It is inspiration for the graph shape only. Chibi state behavior belongs in typed GDScript and Godot resources.

## Verification

Run focused expression checks after changing reaction or arbitration behavior.

```sh
godot --headless --path . --script res://tests/run_all.gd -- --only test_manual_expressions
godot --headless --path . --script res://tests/run_all.gd -- --only test_expression_interruptions
```

Run the gym parkour tests for changes that affect runner movement or shared state handling.

```sh
godot --headless --path . --script res://tests/run_all.gd -- --filter parkour
```

For villager work, add checks for two actors with independent orders, a rejected order, and chunk unload followed by return. Keep the existing fall, picker, and Auto interruption case when changing expression priority.
