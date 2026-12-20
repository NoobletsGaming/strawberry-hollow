# Actor state machines

This reference describes the runner and gives design defaults for future actor motion, activities, expressions, and villager orders.

## Current runner

[ChibiPlayer](../../features/character/chibi_player.tscn) owns local input and camera control. The embedded character owns motion. Read accepted movement through the player read view and use the character snapshot for presentation. Keep traversal and station contact resolution with their respective controllers. The HUD observes gameplay through the destination session.

## Typed transition graph

For new stateful behavior, prefer typed state and event IDs. Define each transition with a source, event, target, and any guard. A guard reads actor and world state and returns an allow or reject result. Entry and exit effects run only after a transition is accepted. Keep guards repeatable and free of side effects.

| Source | Event | Target | Guard example |
| --- | --- | --- | --- |
| Locomotion | Jump pressed | Airborne | Actor is grounded and jump is allowed |
| Job available | Order submitted | Working | Actor can perform the order and its target is valid |
| Working | Step completed | Complete | Every required work step is complete |

The table is a design example for future systems. Validate the current source state before applying an event, reject unknown state or event IDs, and report rejected transitions with the guard that failed. Keep event data typed as well, including an actor ID, target ID, or order ID when the transition needs that context.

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
godot --headless --path . --script res://tests/run_all.gd -- --only test_chibi_personality
```

Run the gym parkour tests for changes that affect runner movement or shared state handling.

```sh
godot --headless --path . --script res://tests/run_all.gd -- --only test_rooftop_adaptive_gym
```

For villager work, add checks for two actors with independent orders, a rejected order, and chunk unload followed by return. Keep the existing fall, picker, and Auto interruption case when changing expression priority.
