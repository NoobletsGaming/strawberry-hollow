# sh_events

Scoped buses of typed announcements for Godot. A bus lives exactly as long as its scope (a loaded world, later a player) and releases every listener when the scope ends. It knows nothing about Chibi.

## Layout

```text
addons/sh_events/
  event_bus.gd   EventBus: the base class a game's bus extends
```

Tests live in `addons/sh_events/tests/`. `tests/test_world_events.gd` covers Chibi's world bus inside a world session.

## When to use a bus

A bus carries **announcements**: something has already happened, and its owner has committed it. Name each event in the past tense (`item_picked_up`, `plant_bloomed`).

| Use a bus for | Use something else for |
| --- | --- |
| A fact several unrelated observers may present: a sound, a sparkle, a journal line, an inspector log. | A **request** (water this plant): a direct call or command that can be refused. |
| A fact whose observers live in other scenes than its owner. | A **question** (where is the player): read the owner's state. |
| | **Frequent data** (per-frame contacts, per-tick changes for views): the owner's own service or change list. |
| | A parent or sibling that listens: a local signal, wired by their common owner. |
| | An app-lifetime fact (a setting changed): the autoload's own signal. |

- Nothing may depend on hearing an event. Rules and game logic read the owner's state; events are for presentation and tools.
- A listener that arrives late reads the owner's current state. No event is replayed.
- Payloads are plain data and stable IDs, never nodes, so an event keeps nothing alive and could be serialized.
- A bus is local to this process. Nothing replicates through it: each machine announces what its own owners committed or applied.

## Example

```gdscript
class_name MeadowEvents
extends EventBus

signal flower_picked(entity: int, by: StringName)

func announce_flower_picked(entity: int, by: StringName) -> bool:
	return _announce(&"flower_picked", [entity, by])
```

The owner of the scope creates the bus and closes it when the scope ends:

```gdscript
var events := MeadowEvents.new()   # when the scope opens
events.close()                     # when it ends: every listener is released
```

A listener connects to the typed signal with a named method:

```gdscript
func bind_events(events: MeadowEvents) -> void:
	events.flower_picked.connect(_on_flower_picked)

func _on_flower_picked(entity: int, by: StringName) -> void:
	_play_pick_sound()
```

## EventBus

A `RefCounted`. Subclass it once per scope.

| Member | Meaning |
| --- | --- |
| `_announce(event, args := []) -> bool` | **For the subclass.** Emit the typed signal `event` with `args`, then `announced`. False, emitting nothing, if the bus is closed or declares no such event. Call it from one typed `announce_*()` method per event. |
| signal `announced(event: StringName, args: Array)` | Every event, after its own signal. For tools such as an inspector's log. |
| `close() -> int` | End the scope: disconnect every listener, `announced` included, and announce nothing more. Returns how many connections were released. Safe to call twice. |
| `is_closed() -> bool` | Whether `close()` has run. |
| `events() -> Array[StringName]` | The events the bus declares (its script's signals without `announced`), sorted. |
| `connections() -> Array[Dictionary]` | Every connection: `{event, target, method, named}`. `named` is false for a capturing lambda, which is hard to inspect and release: connect named methods instead. |
| `listener_count() -> int` | How many connections are open. |
| `static live_count() -> int` | Buses not yet freed in this process, for leak tests. |

Delivery is Godot's own: synchronous, in connection order, when the owner announces. A listener with a tree or physics timing need defers its own work (`call_deferred`).

## Dependency rule

Nothing in the addon may name a path outside it, one of the game's autoloads or classes, or another first-party addon's classes. The game declares its events and owns each bus in `features/`. `addons/sh_events/tests/test_events_boundary.gd` fails on any of these, and on a missing README.
