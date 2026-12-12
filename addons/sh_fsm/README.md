# sh_fsm

A standalone, typed finite state machine library for Godot. Definitions hold
shared transition rules. Each `ShFsmMachine` owns its current state, elapsed
time, revision, and hook provider. The addon has no scene-tree processing,
autoloads, plugin registration, or filesystem writes.

## Install

Copy `addons/sh_fsm/` into the same path in a Godot project. No plugin or
autoload registration is needed. Godot discovers the `class_name` types when
it scans the project. Scripts can then refer to them by class name.

## Quick start

```gdscript
var closed := ShFsmStateId.new(&"closed")
var open := ShFsmStateId.new(&"open")
var open_event := ShFsmEventId.new(&"open")

var builder := ShFsmBuilder.new()
builder.add_state(closed)
builder.add_state(open)
builder.add_event(open_event)
builder.add_transition(ShFsmTransition.new(
	&"open_door", closed, open_event, open
))

var built := builder.build(closed)
if built.definition == null:
	push_error("Invalid state machine: %s" % "; ".join(built.errors))
	return

var machine := ShFsmMachine.new(built.definition, ShFsmHooks.new())
var started := machine.start()
assert(started.accepted)
var changed := machine.send(ShFsmEvent.new(open_event))
if changed.accepted:
	assert(machine.current_state().key == &"open")
```

For guarded transitions, subclass `ShFsmHooks` and override `check`. Return
`ShFsmDecision.allow()` to continue or
`ShFsmDecision.reject(&"domain_reason")` to refuse. Return `null` for a guard
the hook provider does not implement. The machine reports `MISSING_GUARD`.

## Public types

| Type | Public interface |
| --- | --- |
| `ShFsmStateId` | `new(key: StringName) -> ShFsmStateId`. Read-only `key`. Compare IDs with `id.key` because RefCounted object equality compares instances. |
| `ShFsmEventId` | `new(key: StringName) -> ShFsmEventId`. Read-only `key`. Compare IDs with `id.key` because RefCounted object equality compares instances. |
| `ShFsmEvent` | `new(id: ShFsmEventId) -> ShFsmEvent`. Read-only `id`. Subclass it to add typed event payload fields. |
| `ShFsmTransition` | `new(key: StringName, source: ShFsmStateId, event: ShFsmEventId, target: ShFsmStateId, guards: Array[StringName] = [], tag: StringName = &"") -> ShFsmTransition`. Read-only `key`, `source`, `event`, `target`, `guards`, and `tag`. Guard order is declaration order. |
| `ShFsmBuilder` | `new() -> ShFsmBuilder`, `add_state(id: ShFsmStateId) -> void`, `add_event(id: ShFsmEventId) -> void`, `add_transition(edge: ShFsmTransition) -> void`, `build(initial: ShFsmStateId) -> ShFsmBuildResult`. Each build copies declarations into a separate definition. |
| `ShFsmBuildResult` | Read-only `definition: ShFsmDefinition` (null on failure) and detached ordered `errors: Array[String]`. |
| `ShFsmDefinition` | Read-only `initial: ShFsmStateId`, `has_event(id: ShFsmEventId) -> bool`, `find_transition(source: ShFsmStateId, event: ShFsmEventId) -> ShFsmTransition`. The latter returns the sole matching edge or null. |
| `ShFsmDecision` | `allow() -> ShFsmDecision`, `reject(reason: StringName) -> ShFsmDecision`. Read-only `allowed: bool` and `reason: StringName`. |
| `ShFsmSnapshot` | Read-only `started: bool`, `state: ShFsmStateId`, `elapsed_seconds: float`, and `revision: int`. A machine returns a point-in-time snapshot for inspection and guard checks. |
| `ShFsmHooks` | Override `check(guard: StringName, before: ShFsmSnapshot, event: ShFsmEvent) -> ShFsmDecision` for guards. Override `exit_state(change: ShFsmResult, event: ShFsmEvent) -> void` and `enter_state(change: ShFsmResult, event: ShFsmEvent) -> void` for effects. Initial entry calls `enter_state` with a null event. |
| `ShFsmResult` | Read-only `accepted: bool`, `code: Code`, `reason: StringName`, `guard: StringName`, `source: ShFsmStateId`, `event: ShFsmEventId`, `target: ShFsmStateId`, `transition: StringName`, `tag: StringName`, `elapsed_seconds: float`, and `revision: int`. |
| `ShFsmMachine` | `new(definition: ShFsmDefinition, hooks: ShFsmHooks, history_capacity: int = 0) -> ShFsmMachine`, `start() -> ShFsmResult`, `send(event: ShFsmEvent) -> ShFsmResult`, `advance(delta_seconds: float) -> ShFsmResult.Code`, `current_state() -> ShFsmStateId`, `elapsed_seconds() -> float`, `snapshot() -> ShFsmSnapshot`, and `history() -> Array[ShFsmResult]`. Signals are `transitioned(result: ShFsmResult)` and `rejected(result: ShFsmResult)`. |

The builder rejects blank or duplicate state, event, and transition keys,
missing or undeclared endpoints, undeclared events, duplicate source/event
pairs, self-edges, and an invalid initial state. Diagnostics are ordered by
declaration traversal. A failed build has no usable definition.

## Runtime contract

Call `start()` once to enter the definition's initial state. It returns an
accepted result at revision 1 and invokes `enter_state` after committing the
initial state. The initial result has no source or event, an empty transition
key and tag, the initial target, and zero elapsed seconds.

Call `send(event)` to dispatch against the current state. The machine validates
the event, finds the source/event edge, and evaluates guards in their declared
order. A successful dispatch calls `exit_state`, commits the target and resets
elapsed time, then calls `enter_state`. Guard checks and lifecycle callbacks
are synchronous. The machine holds a write lock while they run. A nested
`start`, `send`, or `advance` returns `BUSY`.

A rejection does not change state, elapsed time, or revision, and does not call
lifecycle callbacks. If an edge matched, a guard rejection result includes its
candidate target, edge key, tag, and failed guard. The machine's committed
state remains the source. Guard checks should be repeatable and side-effect
free. Lifecycle callbacks are non-vetoing effects. Keep the machine and hook
provider free of strong reference cycles. If a hook must refer to its machine,
store a `WeakRef` and check that it is still valid before use.

`advance(delta_seconds)` accepts finite nonnegative values, including zero as
a successful no-op. Negative, non-finite, or overflowing values return
`INVALID_DELTA`. Time advancement does not invoke hooks or change revision.
There is no automatic timeout or per-frame work. The owner evaluates its own
deadlines and sends an event when appropriate.

`current_state()` returns null before start and otherwise the immutable state
ID. `snapshot()` reports the current `started`, `state`, `elapsed_seconds`,
and `revision`. Revision starts at zero, advances for initial entry and each
accepted transition, and stays fixed during time advancement.

The constructor's `history_capacity` defaults to zero. A zero or negative
capacity disables history. A positive capacity stores recent results in a
bounded ring. Results append until it reaches capacity. After that, each new
result replaces the oldest record in constant time. `history()` returns a
detached array in oldest-first order.
Every entry is an immutable `ShFsmResult` with IDs and scalar result data.
History holds no event payloads, hooks or nodes.

After an outer `start()` or `send()` finishes lifecycle callbacks, the machine
records the result and emits one signal. Accepted start and transition results
emit `transitioned`. Refused start and send calls emit `rejected`. History is
updated before signal delivery. The write lock remains held during synchronous
signal delivery, so nested writes return `BUSY` without recording or emitting another
result. `advance()` does not add history or emit either signal. Signals are
live notifications only. A late observer reads the current state from
`current_state()` or `snapshot()`. Deferred callbacks run after dispatch and may
see a newer revision.

The order for an accepted transition is guard checks, exit callback, state
commit, entry callback, history append, then `transitioned`. A rejected
request has no lifecycle callbacks. Its result is recorded before `rejected`
is emitted.

## Examples and benchmark

The timed gate shows a refused request and caller-controlled deadlines.

```sh
godot --headless --path . --script res://tests/sh_fsm/examples/timed_gate.gd
```

The two workers share a graph and handle typed orders independently.

```sh
godot --headless --path . --script res://tests/sh_fsm/examples/two_workers.gd
```

The benchmark compares dispatch and time advancement with history disabled
and with a capacity of 64 records.

```sh
godot --headless --path . --script res://tests/sh_fsm/benchmark_fsm.gd
```

The examples print ordered outcomes for repeatable comparison. To run them
in a clean project, copy `tests/sh_fsm/examples/` alongside the addon and
scan the project with `godot --headless --editor --import --path .`.

## Result codes

The following values belong to `ShFsmResult.Code`.

- `ACCEPTED`
- `NOT_STARTED`
- `ALREADY_STARTED`
- `UNKNOWN_EVENT`
- `NO_TRANSITION`
- `GUARD_REJECTED`
- `MISSING_GUARD`
- `INVALID_INPUT`
- `INVALID_DELTA`
- `BUSY`

The `reason` field contains a stable code reason such as `&"no_transition"`
or the domain reason returned by a rejecting guard. `guard` identifies the
first failing guard. `elapsed_seconds` reports the duration before an accepted
transition, or the unchanged current duration on a rejection. `revision` is
the committed revision for an accepted result and the current revision for a
rejection.

## Scope and files

The public scripts are under `addons/sh_fsm/`. There are no generated files,
saved records, or plugin settings. The addon writes no files at runtime.
Addon checks, examples, and the benchmark are maintained in `tests/sh_fsm/`
and do not add runtime dependencies.
