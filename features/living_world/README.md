# Living world

Chibi's composition of a loaded world. It decides which `addons/sh_sim` services a level gets and connects them to the game's own clock and save moments. The addon stays generic; the game-specific wiring is here.

## What is here

- `living_world.gd`: `LivingWorld.open()` creates and starts a level's session.
- `world_clock_time.gd`: a `WorldTime` that reads the `WorldClock` autoload.
- `world_save_service.gd`: the world's `sh_save` scope, fed by `SaveHub` moments.
- `sim_record.gd`: the simulation as the world record `sim`.

## Opening a session

Call this once, at the start of the level root's `_ready()`:

```gdscript
world_session = LivingWorld.open(self, &"rooftop_gym", runner, true)
```

- `world_id` is the level's stable id: `intro`, `rooftop_gym`, `first_steps`, `nature_obstacle_course`.
- `runner` is tracked as the `runner` interest source.
- `simulated` adds `SimService`, driven by `WorldClock` through `WorldClockTime`. Pass false for levels without the world clock. `nature_obstacle_course` does this: it has a session without `SimService`.

One session exists per level visit. It is a child of the level and is freed with it on any scene change.

## Handing it down

Each level root keeps a public `world_session` property. It passes the session to what needs it with `bind_world_session(session)`. Nothing finds the session with `get_parent()`, groups, fixed paths or an autoload.

## Plant rules

`open()` installs the shared plant rules (`PlantRules.install`) on every simulated level's scheduler, so a level only has to spawn plants. See [features/ecology/plants](../ecology/plants/README.md).

## Adding a service

1. Write the generic mechanism in an `addons/sh_<name>/` addon, and the Chibi content in `features/`.
2. Add the service in `LivingWorld.open()`, in the right order. Services start in the order added and close in reverse.
3. Give the service a static `of(session)` lookup.
4. Do not add services in level scripts.

Every session also gets a `WorldSaveService`, added last so it closes first. Planned: the event bus (#29), the simulation's save (#9) and the view binder (#10).

## The world save

`WorldSaveService` opens the world's `sh_save` scope at `user://worlds/<world_id>/` when the session is created, and closes it when the session closes. See [sh_save](../../addons/sh_save/README.md).

- Register a world record in it: `WorldSaveService.of(session).scope.register(record)`. Services do this in `_start`, and a level does it after `LivingWorld.open()` returns. The intro room is the `building` record of the `intro` world (`BuildRecord`).
- It passes the `SaveHub` moments `close`, `exit`, `background` and `interval` to `session.save()`, and writes the scope whenever the session saves. It does not pass on `scene_changed`: that arrives after the old level is gone, so the session saves itself with reason `level_exit` as it leaves the tree.
- A guest session's scope has no authority, so host-only records are neither read nor written. The scope follows `role_changed`.

## The simulation's save

A simulated level's world is the world record `sim` (`SimRecord`), at `user://worlds/<world_id>/sim.json`. `open()` registers it after the plant rules have defined their components, so the saved world loads inside `open()`, before the level spawns anything.

- **Loading:**
  - Plants whose definition this build lacks are set aside, kept in the record, and taken back once the definition exists. They do not grow while set aside.
  - The world then catches up on the clock time since it was saved, which is time spent in other levels (the clock waits while the game is closed). It catches up at most `SimRecord.CATCH_UP_CAP_MINUTES`, 7 game days. Beyond that the world resumes as if it had waited.
- **Saving:** at every moment the world scope hears.
- **Host-only:** a LAN guest neither reads nor writes it.
- **One-time outcomes:** use `world.once(key)` for something that should happen once per world, such as seeding a meadow:

```gdscript
var sim := SimService.of(world_session)
if sim.world.once(&"seed_meadow"):
	for at in meadow_spots:
		sim.world.spawn(PlantSpawn.components(MEADOW_FLOWER))
```

## Bridges

`WorldClockTime` reads `WorldClock` for the session's time. `WorldSaveService` is the bridge to `SaveHub`.
