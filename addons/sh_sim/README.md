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
  events/     planned: scoped event bus (#29)
  views/      planned: view binder (#10)
  weather/    planned: weather model (#46, #91)
```

Tests live in `tests/sh_sim/`.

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

Where the people in the world are. `track(key, node)` follows a node. `set_position(key, pos)` takes a position someone keeps setting, such as a LAN peer. Read with `position_of`, `positions()`, `keys()`. Freed nodes drop out on the next read.

### WorldTime

The world's time in game minutes: `now_minutes()`. The game supplies a subclass that reads its own clock. Tests supply one they set by hand. The addon never looks a clock up itself.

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

### SimService

Runs one `SimWorld` and its `SimScheduler` inside the session. Each physics frame it runs every tick that `session.time` has reached, up to `max_ticks_per_frame`. Add rules with `scheduler.add_system()` before the session starts. Find it with `SimService.of(session)`.

## Dependency rule

Nothing in the addon may name a path outside it (`res://features`, `res://levels`, `res://ui`) or one of the game's autoloads and classes. `core/` is stricter: plain `RefCounted` data with no nodes, no `get_tree()` and no global randomness, so rules run headless. `tests/sh_sim/test_sim_boundary.gd` fails on either.

## Adding a service later

Write the generic service here only if it is a mechanism. Put the Chibi content next to it in `features/`. Then add the service in `features/living_world/living_world.gd`, in `LivingWorld.open()`. Do not add it in a level script. See [features/living_world](../../features/living_world/README.md).
