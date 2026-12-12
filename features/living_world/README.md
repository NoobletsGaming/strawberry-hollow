# Living world

Chibi's composition of a loaded world. It decides which `addons/sh_sim` services a level gets and connects them to the game's own clock and save moments. The addon stays generic; the game-specific wiring is here.

## What is here

- `living_world.gd`: `LivingWorld.open()` creates and starts a level's session.
- `world_clock_time.gd`: a `WorldTime` that reads the `WorldClock` autoload.
- `save_points_bridge.gd`: a service that forwards `SavePoints` moments to the session.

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

Planned: the event bus (#29), the world save (#9, through #102) and the view binder (#10).

## Bridges

`SavePointsBridge` forwards the `SavePoints` moments `close`, `exit`, `background` and `interval` to `session.save()`. It does not forward `scene_changed`. That arrives after the old level is gone, so the session saves itself with reason `level_exit` when it leaves the tree.

The `sh_save` addon (#102) replaces this bridge. The world save becomes a world-scope participant there.
