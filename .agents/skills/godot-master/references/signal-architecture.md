---
name: godot-signal-architecture
description: "Expert blueprint for signal-driven architecture using \"Signal Up, Call Down\" pattern for loose coupling. Covers typed signals, signal chains, one-shot connections, and AutoLoad event buses. Use when implementing event systems OR decoupling nodes. Keywords signal, emit, connect, CONNECT_ONE_SHOT, CONNECT_REFERENCE_COUNTED, event bus, AutoLoad, decoupling."
---

## Chibi defaults

For Chibi's ownership and world-command boundaries, see [world architecture](../../../../docs/references/world-architecture.md). Signal Up / Call Down is a local ownership convention: inject the dependency the child needs, call the owner or service directly for work, and use local signals to notify observers about resolved outcomes. This skill documents Godot signal mechanics; it does not make signals a persistence, transaction, or multiplayer transport layer.

## Avoid these failure modes

- **NEVER use the legacy string-based `Object.connect()`** — Typos result in silent failures. Always use `signal.connect(_callback)` for compile-time validation.
- **NEVER use signals to dictate behavior top-down** — Signals are past-tense events (e.g., "died"). Use direct method calls for commands (e.g., "kill").
- **NEVER connect a signal twice to the same Callable** — This throws an `ERR_INVALID_PARAMETER` at runtime unless using the `Object.CONNECT_REFERENCE_COUNTED` flag to stack connections.
- **NEVER use a Global Signal Bus for local data** — Pollutes global state and makes debugging harder. Use local connections for scene-specific logic.
- **NEVER assume callbacks must accept all signal arguments** — Use `unbind()` to drop unwanted parameters and keep your API clean.
- **NEVER create circular signal dependencies** — A signals B, B signals back to A? Use a mediator (parent or AutoLoad) to break the loop.
- **NEVER skip signal typing** — `signal moved` without types lacks editor support. Always use `signal moved(dir: Vector2)`.
- **Do not leave a live old emitter connected after retargeting** — Disconnect the previous emitter when the owner changes ([disconnect_ghost_signals.gd](../scripts/signal_architecture_disconnect_ghost_signals.gd)). A connection is removed when its callable's object is freed; this does not perform application-level retargeting.
- **Do not assume signal callbacks are queued** — Signals call listeners immediately by default. If a listener may free or mutate the emitter or tree, define ordering and lifetime explicitly; use deferred delivery only when the frame boundary is intended.
- **NEVER use signals for high-frequency data streams** — Sending 1000+ signals/second (like per-particle updates) is inefficient. Use shared arrays or direct buffers.

---

## Signal Up / Call Down

- **Outcome → observers:** typed, past-tense signals (`health_changed`, `died`, `placement_committed`). A common scene owner wires observers with a matching lifetime.
- **Owner → child/service:** inject the dependency, then use a direct typed call for commands, queries, and operations with an immediate result (`apply_damage`, `play_anim`, `request_plant`). A signal does not replace the returned result.
- **Siblings:** a shared owner mediates, or use a scoped service only when its lifetime and ownership justify it. “Up” and “down” describe responsibility; the emitter and receiver do not have to be adjacent in the node tree.

**Use signals for:** outcomes and facts that observers present or react to.
**Use direct calls for:** requests, validation, commands, queries, and operations that require a result. Do not put required persistence or world mutations only in a signal handler.

For a durable mutation, commit first, then notify local observers. A signal is an in-process fact, not a saved result. A late subscriber reads the owner's current snapshot; it cannot recover state by waiting for an earlier signal. Chibi's [planting walk-through](../../../../docs/references/world-architecture.md#worked-example-planting) and [runnable demonstrator](../scripts/signal_architecture_signal_up_call_down_pattern.gd) show an injected world dependency, a typed command result, post-commit notification, and a fresh read after the event.

Run the small demonstrator from the project root with Godot 4.7 or newer:

```sh
godot --headless --path . --script res://.agents/skills/godot-master/scripts/signal_architecture_signal_up_call_down_pattern.gd
```

It prints the local commit signal, the returned typed result, the committed placement and seed state, the late snapshot read, and one idempotent replay. The in-memory authority isolates the communication pattern; the live save and LAN contracts are documented in Chibi's world architecture reference.

## Decision Tree: Where to Connect

| Scope | Pattern | Example |
|-------|---------|------------------|
| Child notifies a scene owner | Local typed signal connection | [signal_up_call_down_pattern.gd](../scripts/signal_architecture_signal_up_call_down_pattern.gd) |
| Owner orchestrates children | Typed methods and injected dependencies | same |
| App-wide fact across scene changes | Autoload bus only when app-wide lifetime is justified | [global_signal_bus_router.gd](../scripts/signal_architecture_global_signal_bus_router.gd) / [global_event_bus.gd](../scripts/signal_architecture_global_event_bus.gd) |
| Linear asynchronous sequence | `await` a signal with explicit timeout and cancellation ownership | [await_signal_sequencing.gd](../scripts/signal_architecture_await_signal_sequencing.gd) / [complex_signal_sequencer.gd](../scripts/signal_architecture_complex_signal_sequencer.gd) |
| Retarget tracking | Disconnect previous still-live emitter before replacement | [disconnect_ghost_signals.gd](../scripts/signal_architecture_disconnect_ghost_signals.gd) |
| One-shot / frame-boundary delivery | `CONNECT_ONE_SHOT` / `CONNECT_DEFERRED` for the intended lifecycle or timing | [one_shot_deferred_connections.gd](../scripts/signal_architecture_one_shot_deferred_connections.gd) |
| Add or drop callback context | `Callable.bind` / `unbind` | [callable_bind_context.gd](../scripts/signal_architecture_callable_bind_context.gd) / [unbind_unwanted_args.gd](../scripts/signal_architecture_unbind_unwanted_args.gd) |

## Available Scripts

- [signal_up_call_down_pattern.gd](../scripts/signal_architecture_signal_up_call_down_pattern.gd) — **START HERE** for scene wiring; runnable intent → command → committed state → outcome → late-read demonstration.
- [global_signal_bus_router.gd](../scripts/signal_architecture_global_signal_bus_router.gd) / [global_event_bus.gd](../scripts/signal_architecture_global_event_bus.gd) — **MANDATORY** before Autoload buses.
- [disconnect_ghost_signals.gd](../scripts/signal_architecture_disconnect_ghost_signals.gd) — **MANDATORY** when switching tracked emitters.
- [await_signal_sequencing.gd](../scripts/signal_architecture_await_signal_sequencing.gd) / [complex_signal_sequencer.gd](../scripts/signal_architecture_complex_signal_sequencer.gd) — **MANDATORY** for multi-step awaits.
- [safe_dynamic_connections.gd](../scripts/signal_architecture_safe_dynamic_connections.gd) — `is_connected` guards.
- [one_shot_deferred_connections.gd](../scripts/signal_architecture_one_shot_deferred_connections.gd) — one-shot / deferred flags.
- [callable_bind_context.gd](../scripts/signal_architecture_callable_bind_context.gd) / [unbind_unwanted_args.gd](../scripts/signal_architecture_unbind_unwanted_args.gd) — bind/unbind.
- [track_signal_emitter_source.gd](../scripts/signal_architecture_track_signal_emitter_source.gd) — `CONNECT_APPEND_SOURCE_OBJECT`.
- [signal_debugger.gd](../scripts/signal_architecture_signal_debugger.gd) / [signal_spy.gd](../scripts/signal_architecture_signal_spy.gd) — debug / test spies.

## Lambda Capture Cleanup (complete)

Godot removes a connection when the connected callable's object is freed. When a still-live owner changes emitters, explicitly disconnect the old connection. For captured lambdas, retain the exact callable and disconnect it when its owner changes; named methods make scene lifecycle easier to inspect.

```gdscript
var my_lambda: Callable
var current_emitter: Node

func _ready() -> void:
    var x := 10
    my_lambda = func(): print(x)
    current_emitter = player
    current_emitter.died.connect(my_lambda)

func _exit_tree() -> void:
    if is_instance_valid(current_emitter) and current_emitter.died.is_connected(my_lambda):
        current_emitter.died.disconnect(my_lambda)
```

Prefer named methods or [disconnect_ghost_signals.gd](../scripts/signal_architecture_disconnect_ghost_signals.gd) when retargeting.

## CONNECT_REFERENCE_COUNTED — Correct Semantics

`CONNECT_REFERENCE_COUNTED` means **multiple identical connects share one connection with a refcount** (connect N times / disconnect N times). It is not general lifecycle management and does not replace explicit retargeting or make captured references safe.

- Connected callable object's free: Godot removes the connection.
- Emitter free: the signal itself is destroyed with its emitter.
- Retargeting: explicitly disconnect from the prior emitter while it is still valid.
- Capturing lambdas: retain and explicitly disconnect the exact callable when the owning scope ends (see above).
- One-shot auto-remove after fire: `CONNECT_ONE_SHOT`.

## Deep recipes (on demand)

> LLM-ignorance rule: if a general agent would not know it before reading, it lives here or in `scripts/` — never delete, only move.

| Topic | Reference |
|-------|-----------|
| Patterns 1–7 + gotchas | [implementation-patterns.md](signal-architecture-implementation-patterns.md) |

## Reference

> Progressive disclosure: open Official Documentation links only when researching a specific API; load Related Skills when routing to a peer domain — do not preload the whole lattice.

### Official Documentation
- [Using signals, Godot 4.7](https://docs.godotengine.org/en/4.7/getting_started/step_by_step/signals.html) — Core emit/connect model and typed GDScript signals.
- [Scene organization, Godot 4.7](https://docs.godotengine.org/en/4.7/tutorials/best_practices/scene_organization.html) — Dependency injection; signals respond to behavior and methods start it.
- [Instancing with signals, Godot 4.7](https://docs.godotengine.org/en/4.7/tutorials/scripting/instancing_with_signals.html) — Spawned scenes communicate outcomes to an owner.
- [Autoloads versus regular nodes, Godot 4.7](https://docs.godotengine.org/en/4.7/tutorials/best_practices/autoloads_versus_regular_nodes.html) — Choose global lifetime only when justified.
- [Singletons (Autoload), Godot 4.7](https://docs.godotengine.org/en/4.7/tutorials/scripting/singletons_autoload.html) — Register app-lifetime services.
- [Signal, Godot 4.7](https://docs.godotengine.org/en/4.7/classes/class_signal.html) — `emit`, typed `Signal.connect`, connection checks, and disconnect semantics.
- [Callable, Godot 4.7](https://docs.godotengine.org/en/4.7/classes/class_callable.html) — `bind()` / `unbind()` for callback context.
- [Object connection flags, Godot 4.7](https://docs.godotengine.org/en/4.7/classes/class_object.html#enumerations) — `CONNECT_ONE_SHOT`, `CONNECT_DEFERRED`, `CONNECT_REFERENCE_COUNTED`, and `CONNECT_APPEND_SOURCE_OBJECT`.
- [GDScript basics, Godot 4.7](https://docs.godotengine.org/en/4.7/tutorials/scripting/gdscript/gdscript_basics.html) — Typed `signal` declarations and `await`.
- [Using SceneTree, Godot 4.7](https://docs.godotengine.org/en/4.7/tutorials/scripting/scene_tree.html) — Enter, ready, and exit lifecycle.
- [Godot notifications, Godot 4.7](https://docs.godotengine.org/en/4.7/tutorials/best_practices/godot_notifications.html) — Initialization and lifecycle timing.
- [Physics introduction, Godot 4.7](https://docs.godotengine.org/en/4.7/tutorials/physics/physics_introduction.html) — Processing and physics timing.

### Related Skills

#### Prerequisites
- [godot-project-foundations](project-foundations.md) — Project layout, Autoload registration, and scene ownership conventions signals plug into.
- [godot-gdscript-mastery](gdscript-mastery.md) — Typed Callables, `await`, and signal syntax required before advanced connect flags and sequencers.
- [godot-autoload-architecture](autoload-architecture.md) — Singleton boot order and ownership rules for global EventBus routers (not for local scene events).

#### Complements
- [godot-composition](composition.md) — Component nodes emit past-tense events; parents compose by connecting those signals and calling down.
- [godot-scene-management](scene-management.md) — Scene swaps and loaders must reconnect or re-emit through buses without ghost listeners.
- [godot-state-machine-advanced](state-machine-advanced.md) — State enter/exit often drives signal fan-out; keeps FSM transitions from becoming circular signal graphs.
- [godot-resource-data-patterns](resource-data-patterns.md) — Prefer Resources for shared config; signals carry change events, not duplicated mutable state blobs.
- [godot-testing-patterns](testing-patterns-expert-testing-patterns.md) — `watch_signals` / spies pair with this skill’s emit contracts for unit and integration tests.
- [godot-ui-containers](ui-containers.md) — Buttons and menus should signal intent upward; controllers call down to update Control trees.

#### Downstream / consumers
- [godot-dialogue-system](dialogue-system.md) — Line/choice completion events should follow signal-up orchestration into UI and quest listeners.
- [godot-ability-system](ability-system.md) — Cooldown, cast, and hit payloads need typed signals so HUD/VFX stay decoupled from ability nodes.
- [godot-combat-system](combat-system.md) — Damage/death/score chains are the classic signal-up fan-out into UI, audio, and progression.
- [godot-performance-optimization](performance-optimization.md) — Escalate when high-frequency emit storms show up; replace per-tick signals with buffers or direct reads.

#### Master
- [godot-master](../SKILL.md) — Library router and mirrored module entry; open when discovering which Domain Skill owns a cross-cutting architecture concern.
