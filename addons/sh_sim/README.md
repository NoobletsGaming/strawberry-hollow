# sh_sim

A generic simulation core and world session for Godot. It knows nothing about Chibi.

## What belongs here

- Here: mechanisms and generic models. Tables, commands, the scheduler, the session, the service base class.
- Not here: content, tuning, event types, definitions, view scenes and anything that reads a game autoload. Those stay in `features/`.

The same rule applies to every first-party `addons/sh_<name>/` addon.

## Layout

```text
addons/sh_sim/
  core/       SimWorld, SimScheduler, SimTable, SimColumns, SimCommand, SimChanges, SimSystem
  session/    WorldSession, WorldService, WorldInterest, WorldTime
  services/   SimService (runs one SimWorld inside a session)
  save/       SimSave (the world as a saved record: exact floats, keep-checks)
  views/      planned: view binder (#10)
  weather/    planned: weather model (#46, #91)
```

Tests live in `addons/sh_sim/tests/`. The world's event bus is a separate addon, [sh_events](../sh_events/README.md); the simulation's outcomes reach it through `SimService.outcomes_noted`.

## Public interface

### WorldSession

A `Node` that owns one loaded world's services for exactly as long as its level. It is not an autoload.

1. Create it. Set `world_id`, `time` and `role`.
2. `add_service(service)` for each service. Only before `start()`.
3. Add it to the level, then call `start()`.
4. On leaving the tree it saves once (`level_exit`), emits `closing`, closes services in reverse order and releases them.

Signals: `started`, `saving(reason)`, `closing`, `role_changed(role)`.

Other members:

- `save(reason)` asks every service to write. A second request in the same frame is dropped.
- `get_service(type)` and `services()` look services up.
- `role` is `LOCAL`, `HOST` or `GUEST`. A guest must not save the world as its own.
- `interest` and `time` are described below.

Do not move a session to another parent. Hand it down to what needs it (for example `bind_world_session(session)`). Do not find it with `get_parent()`, a group or a fixed path.

### WorldService

The base class for one shared runtime service. Override only the hooks you need, in lifecycle order:

- `_attach(session)`: added to the session. Create what you own.
- `_start()`: every service is attached, so this is where one service may look up another.
- `_physics_step(delta)`: every physics frame while running.
- `_save(reason)`: a save point. Write what you own.
- `_close()`: the session is closing. Release everything.

Give each service a static typed lookup, so nobody uses strings or `has_method`:

```gdscript
static func of(world_session: WorldSession) -> MyService:
	return world_session.get_service(MyService) as MyService if world_session else null
```

### WorldInterest

Where the people in the world are. `track(key, node)` follows a node. `set_position(key, pos)` takes a position someone keeps setting, such as a LAN peer. Read with `position_of`, `positions()`, `keys()`, and `key_of(node)` for the key a tracked node is followed under. Freed nodes drop out on the next read.

### WorldTime

The world's time in game minutes: `now_minutes()`. The game supplies a subclass that reads its own clock. Tests supply one they set by hand. The addon never looks a clock up itself.

### SimWorld

The living world as plain data, with no scene in it. It is the one owner and writer of everything it holds. `SimWorld.new(seed, clock_minute)`. In play, `SimService` creates it; tests create it directly.

- **Entities** are integer IDs from a saved counter and are never reused.
  - `spawn({component: row}) -> int` and `despawn(id) -> bool`
  - `is_alive(id)`, `entity_count()`, `next_id()`
  - `last_updated(id)`, the tick a rule last stepped it
- **Components** are a name and a row of plain values. They can be added and removed at any time.
  - `add_component(id, name, row)`, `remove_component(id, name)`, `has_component(id, name)`
  - `get_component(id, name)` returns a copy.
  - `get_field(id, name, field, fallback)` and `set_field(id, name, field, value)`
  - `components_of(id)`
  - `query([names]) -> PackedInt64Array` returns every entity with all of them, in ascending ID order.
- **Commands:** `submit(command) -> String` checks a `SimCommand` now and queues it for the next tick. It returns the reason it was refused, or `""`. `pending_commands()` counts the queue.
- **Changes:** `take_changes() -> SimChanges` returns what changed since the last call. `revision` rises by one for each non-empty set.
- **Time and randomness:**
  - `tick` counts the ticks run so far.
  - `start_minute` is the clock minute at tick 0, and `minute_of(tick)` converts back.
  - `TICK_MINUTES` is the length of a tick.
  - `rng()` is the world's seeded generator. Rules use it, never the global one.
- **Outcomes to announce:** `note_outcome(kind, id, detail := {})` is for a rule that has just made something worth announcing happen, such as a plant reaching its last stage. The owner takes them with `take_outcomes()` (each `{tick, kind, id, detail}`, in the order noted) and publishes them; `SimService` does this once per frame. Nothing in the simulation reads them back, they are not saved, and none are noted while `records_outcomes` is false (during catch-up). `pending_outcomes()` counts them.
- **One-time outcomes:** `once(key) -> bool` is true the first time only, and the keys are saved: `if world.once(&"seed_meadow"):` seeds a meadow once however often the level loads. `has_happened(key)` asks without marking.
- **Data:** `to_data()` returns the whole world as plain data in a fixed order, and `load_data(data) -> bool` replaces it, changing nothing if the data does not make sense. Queued commands and open changes are not included. Format version 2: `seed` and `rng_state` are decimal strings, and `once` lists the one-time keys. To store a world in a file, use `SimSave`.

### SimScheduler

Advances a world in whole fixed ticks. `SimScheduler.new(world)`.

- `add_system(system)` adds a rule, ordered by `Phase` and then by the order added.
- `systems()` lists the rules in the order they run.
- `step()` runs one tick: apply queued commands, then run every rule that is due.
- `advance_to(clock_minutes, max_ticks := -1) -> int` runs every tick that has fallen due by that clock minute, optionally at most `max_ticks` of them now. The frame rate never changes the result.
- `catch_up(clock_minutes, max_ticks := -1) -> int` catches a loaded world up on time it did not see.
  - It runs the same rules in the same order, stepping by `catch_up_stride()`: the smallest stride the rules allow, or 1 (exact) if a rule's rate does not divide it. The time left over after the last whole stride runs as normal ticks.
  - It notes no outcomes: nobody saw that time, so nothing is announced for it.
  - Beyond `max_ticks`, time is skipped: `start_minute` moves forward, so the world resumes at the clock's minute as if it had waited.
- `Phase`: `ENVIRONMENT`, `PLANTS`, `POLLINATION`, `NEEDS`, `TASKS`, `DECISIONS`, `TRAVEL`.

### SimSystem, SimCommand, SimChanges

A rule extends `SimSystem` and overrides:

- `needs() -> Array[StringName]`: the components an entity must have.
- `phase() -> int`
- `every_ticks() -> int`
- `catch_up_stride() -> int`: the most ticks one catch-up step may cover while still matching normal ticking. The default, `every_ticks()`, keeps catch-up exact. Return more only if the rule does not depend on step size.
- `step(world, elapsed_minutes, ids)`: advance those entities.

A rule keeps no state of its own and never calls another rule.

A request from outside (a player watering a plant) extends `SimCommand`:

- `actor` is the stable ID of the player who asked.
- `check(world) -> String` must change nothing.
- `apply(world)` runs only after `check` passed in the same tick.
- `describe()` names it for the change list.

`SimChanges` is read as arrays: `spawned`, `despawned`, `changed` and `refused`, plus `from_revision`, `to_revision`, `is_empty()` and `components_changed(id)`. A view whose last applied revision is not `from_revision` has missed a set and should read the world afresh.

### Example

```gdscript
class Drying extends SimSystem:
	func needs() -> Array[StringName]:
		return [&"moisture"]
	func phase() -> int:
		return SimScheduler.Phase.PLANTS
	func step(world: SimWorld, minutes: float, ids: PackedInt64Array) -> void:
		for id in ids:
			var level: float = world.get_field(id, &"moisture", &"level", 0.0)
			world.set_field(id, &"moisture", &"level", maxf(0.0, level - 0.01 * minutes))

var world := SimWorld.new(42, 0.0)
var scheduler := SimScheduler.new(world)
scheduler.add_system(Drying.new())
var flower := world.spawn({&"moisture": {&"level": 1.0}})
scheduler.advance_to(30.0)          # 30 ticks of one game minute
var changes := world.take_changes() # changes.changed has the flower
```

### Packed columns

A component that thousands of entities share, such as a plant's moisture, can be stored as packed columns instead of one dictionary per row:

```gdscript
world.define_columns(&"moisture", {&"level": 0.0})
```

The default's type sets each column's type: `float`, `int` or `bool`, `String` or `StringName`. Call it before spawning or loading those entities; rows it already has move across, and the definition survives `load_data`. Every row method (`get_field`, `set_field`, `get_component`, `add_component`, `query`, `to_data`) works the same, and the save has the same shape, so views, the inspector and the save need not know.

A rule reads each column once and writes it back once:

```gdscript
var cols := world.columns(&"moisture")
var levels := cols.floats(&"level")      # a copy, in dense order
var slots := cols.indices(ids)           # each id's dense slot
for i in ids.size():
	levels[slots[i]] -= 0.01
world.write_floats(&"moisture", &"level", levels)
```

Rows are kept in ascending ID order. When `ids` is every row, `query` and `indices` skip their per-entity work. `write_floats` and `write_ints` list the entities whose values changed as one array, merged into `SimChanges.changed` when the set is taken. On an M1 (debug, headless), three plant rules over 10,000 flowers take about 8 ms a tick this way, against about 95 ms through `get_field` and `set_field`. `tests/ecology/bench_plant_rules.gd` measures it.

### SimSave

The world as a saved record. It is plain data and knows nothing about files: the game hands it to whatever stores the record.

- `encode(world) -> Dictionary` returns `to_data()`, with each float that text would not read back exactly written as `"f64:<16 hex digits>"`.
  - About one float64 in ten needs this, because Godot reads its own full-precision text back one unit off in the last place.
  - Row strings starting with `f64:` are reserved.
- `problem(data) -> String` returns why the data cannot be a world, or `""`. It is a cheap shape check, meant for every read and write.
- `decode(world, data, previously_set_aside, set_aside, checks) -> bool` loads the data.
  - It sets aside every entity a keep-check refuses: `set_aside.call(entry, why)`, with the entry as it was written.
  - It offers earlier set-aside entries again, so a build that understands them takes them back.
  - `next_id` stays above every set-aside ID, so none is ever reused.
- `exact(float)` and `number(value)` are the float encoding, on its own.

A keep-check is a Callable taking an entity entry (`{id, updated, components}`) and returning a reason to set it aside, or `""`.

### SimService

Runs one `SimWorld` and its `SimScheduler` inside the session. Each physics frame it runs every tick that `session.time` has reached, up to `max_ticks_per_frame`. Add rules with `scheduler.add_system()` before the session starts. Find it with `SimService.of(session)`. After the frame's ticks it emits `outcomes_noted(outcomes)` with the outcomes the rules noted, if there are any. `add_keep_check(check)` adds a keep-check for the saved world; the checks are in `keep_checks`.

## Dependency rule

Nothing in the addon may name a path outside it (`res://features`, `res://levels`, `res://ui`) or one of the game's autoloads and classes. `core/` is stricter: plain `RefCounted` data with no nodes, no `get_tree()` and no global randomness, so rules run headless. `addons/sh_sim/tests/test_sim_boundary.gd` fails on either.

## Adding a service later

Write the generic service here only if it is a mechanism. Put the Chibi content next to it in `features/`. Then add the service in `features/living_world/living_world.gd`, in `LivingWorld.open()`. Do not add it in a level script. See [features/living_world](../../features/living_world/README.md).
