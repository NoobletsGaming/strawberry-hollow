# FSM adoption handoff for #125

This guide records the tested API and integration boundaries for the reusable `sh_fsm` library. The owner of each game behavior remains responsible for choosing whether and when to adopt it.

## Runtime API and ownership

A `ShFsmBuilder` compiles declared `ShFsmStateId`, `ShFsmEventId`, and `ShFsmTransition` values into an immutable, indexed `ShFsmDefinition`. Build failures return ordered `Array[String]` diagnostics and no definition. Lookups use `StringName` keys. Compare `a.key == b.key` when two ID objects may represent the same state.

Each actor or other owner creates its own `ShFsmMachine` and `ShFsmHooks` while sharing a definition. Connect observers before `start()` to receive initial entry. `send()` uses the current source state and the supplied typed `ShFsmEvent`. A subclass can carry typed payload such as actor, target, or order IDs. Hooks check guards synchronously and return `ShFsmDecision.allow()` or `ShFsmDecision.reject(reason)`. Unknown guards fail closed.

A successful `start()` commits the initial state and calls entry. A successful `send()` checks guards, calls exit, commits the target and resets time, then calls entry. Both emit `transitioned`. A refused outer request emits `rejected` and preserves state, elapsed time and revision. Its candidate target is diagnostic only.

With history enabled, the machine records each outer outcome before it emits the signal. Writes attempted from guards, hooks or synchronous observers return `BUSY` without another record or signal. Late observers read `current_state()` or `snapshot()`.

The owner calls `advance(delta_seconds)` with finite nonnegative time. It evaluates its own deadlines and sends a typed event at the chosen boundary. `advance()` does not trigger transitions, hooks, signals, or history entries. History is bounded diagnostic state and must not be used to restore durable work. Save accepted orders and progress through the owning save participant.

In this adapter sketch, the signal handler is the only publisher. The caller uses the direct result for request feedback. The owner supplies the definition, hook provider and application callbacks.

```gdscript
var machine: ShFsmMachine

func bind_motion(definition: ShFsmDefinition, owner_hooks: ShFsmHooks) -> ShFsmResult:
	machine = ShFsmMachine.new(definition, owner_hooks)
	machine.transitioned.connect(_on_transitioned)
	return machine.start()

func request_jump() -> ShFsmResult:
	return machine.send(ShFsmEvent.new(ShFsmEventId.new(&"request_jump")))

func _on_transitioned(result: ShFsmResult) -> void:
	# Initial entry also emits this signal. Bind the initial view separately.
	if result.source != null:
		publish_accepted_mode(result.target)
```

For current ownership rules, see [actor state machines](actor-state-machines.md) and [world architecture](world-architecture.md). See the full public surface in the [addon README](../../addons/sh_fsm/README.md), the [timed gate](../../addons/sh_fsm/tests/examples/timed_gate.gd), and the [typed worker orders](../../addons/sh_fsm/tests/examples/two_workers.gd).

## Runtime dependency manifest

| Unit | Repository path | Lifetime and responsibility |
| --- | --- | --- |
| Builder and shared graph | `addons/sh_fsm/sh_fsm_builder.gd`, `addons/sh_fsm/sh_fsm_definition.gd` | Validate stable IDs and hold read-only indexed rules |
| Per-owner runtime | `addons/sh_fsm/sh_fsm_machine.gd`, `addons/sh_fsm/sh_fsm_hooks.gd` | Hold live state and time, run guards and effects, emit results |
| Value types | `addons/sh_fsm/types/sh_fsm_state_id.gd`, `addons/sh_fsm/types/sh_fsm_event_id.gd`, `addons/sh_fsm/types/sh_fsm_event.gd`, `addons/sh_fsm/types/sh_fsm_transition.gd`, `addons/sh_fsm/types/sh_fsm_build_result.gd`, `addons/sh_fsm/types/sh_fsm_decision.gd`, `addons/sh_fsm/types/sh_fsm_result.gd`, `addons/sh_fsm/types/sh_fsm_snapshot.gd` | Carry typed IDs, requests, rules, decisions, and read views |
| Verification only | `addons/sh_fsm/tests/` | Tests, isolated examples, benchmark, and portability harness |

`sh_fsm` uses Godot core GDScript and `RefCounted`. It has no game class or autoload dependencies, scene processing, plugin registration, project setting, resource file, or runtime write. Godot discovers the `class_name` scripts when it scans the project. Copy the complete `addons/sh_fsm/` directory to install it.

If #131 adopts the library, declare one dependency direction from `addons/sh_character/` to `addons/sh_fsm/`. Keep the reverse dependency absent. #132 owns the independent installation check for both the generic addon and configured Chibi preset. Game services and their bridges stay in their owning adapters.

## Current Chibi baseline

Adaptive uses the character runtime. The old serialized chart and its HUD debugger were retired in #142. Keep reusable transition logic independent of level scenes and player presentation.

## Boundaries for #127 and #129

#127 may read accepted mode, speed, phase, and contact data in a separate decision instance. The character layer supplies clip mappings, offsets, gait and interpolation. Godot AnimationTree owns native playback and blending. The FSM elapsed clock cannot replace sampled animation clip phase. Compare the same takeoff, transfer, recovery, and first-stride inputs against the frozen #126 baseline.

#129 may coordinate acquire, hold, and release intent. Keep the single ordered post-animation modifier, support-local anchors, body correction, and every bone write outside the library. Replay support loss, cancellation, respawn, and moving contacts with #129's 3 cm criterion and missing-sample check. Motion and the pose solver retain their current owners.

#130 retains service adapters. Activities own completion, villagers use world-owned orders and authoritative time, and objects own their rules. Persistence, progression credit, and scoped announcements remain external. A transition record is diagnostic and never the source of durable truth.

## Open design decisions

Version 1 is a flat graph. Reconsider hierarchy when #30 supplies concrete duplicated motion paths. Hierarchy would need agreed parent fallback, denial precedence, ancestor exit and entry order, and timer behavior.

## Verification

Run the focused suite and independent project harness.

```sh
godot --headless --path . --script res://tests/run_all.gd -- --filter sh_fsm
godot --headless --path . --script res://tests/run_all.gd -- --only addons/sh_fsm/tests/test_sh_fsm_portability.gd
```

The portability harness creates a disposable minimal project outside the checkout, copies the addon and examples, imports it, runs both examples and the boundary check, then seeds a forbidden `WorldClock` dependency in another disposable copy and requires the scanner to reject it.

Run the examples and benchmark through the throwaway-profile launcher when changing the API.

```sh
godot --headless --path . --script res://tools/launch.gd -- -- --headless --script res://addons/sh_fsm/tests/examples/timed_gate.gd
godot --headless --path . --script res://tools/launch.gd -- -- --headless --script res://addons/sh_fsm/tests/examples/two_workers.gd
godot --headless --path . --script res://tools/launch.gd -- -- --headless --script res://addons/sh_fsm/tests/benchmark_fsm.gd
```

The benchmark uses repeated warm trials and has no performance threshold. Record hardware, engine, settings, results, and remaining review decisions on [issue #137](https://github.com/NoobletsGaming/strawberry-hollow/issues/137). The normal menu and level flow check is a smoke check and does not establish movement parity.
