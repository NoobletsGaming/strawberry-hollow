# Living world

Chibi's composition of a loaded world. It decides which `addons/sh_sim` services a level gets and connects them to the game's own clock and save moments. The addon stays generic; the game-specific wiring is here.

## What is here

- `living_world.gd`: `LivingWorld.open()` creates and starts a level's session.
- `world_clock_time.gd`: a `WorldTime` that reads the `WorldClock` autoload.
- `world_save_service.gd`: the world's `sh_save` scope, fed by `SaveHub` moments.
- `sim_record.gd`: the simulation as the world record `sim`.
- `world_events.gd`: `WorldEvents`, the world's typed announcements.
- `world_events_service.gd`: `WorldEventsService`, which owns the bus for the session.

## Opening a session

Call this once, at the start of the level root's `_ready()`:

```gdscript
world_session = LivingWorld.open(self, &"rooftop_gym", runner, true)
```

- `world_id` is the level's stable id, such as `intro` or `rooftop_gym`.
- `runner` is tracked as the `runner` interest source.
- The optional final `role` argument sets the session role before services open. Pass `WorldSession.Role.GUEST` for a LAN guest so durable records never open with authority.
- `simulated` adds `SimService`, driven by `WorldClock` through `WorldClockTime`. Pass false for levels without the world clock.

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

Every session gets a `WorldEventsService`, added first so it closes last, and a `WorldSaveService`, added last so it closes first. Planned: the view binder (#10).

## The world save

`WorldSaveService` opens the world's `sh_save` scope at `user://worlds/adventures/<adventure_id>/levels/<world_id>/` for adventure destinations, or the existing `user://worlds/rooftop_gym/` for Gym practice when the session is created, and closes it when the session closes. See [sh_save](../../addons/sh_save/README.md).

- Register a world record in it: `WorldSaveService.of(session).scope.register(record)`. Services do this in `_start`, and a level does it after `LivingWorld.open()` returns. The intro room is the `building` record of the `intro` world (`BuildRecord`).
- It passes the `SaveHub` moments `close`, `exit`, `background` and `interval` to `session.save()`, and writes the scope whenever the session saves. It does not pass on `scene_changed`: that arrives after the old level is gone, so the session saves itself with reason `level_exit` as it leaves the tree.
- A guest session's scope has no authority, so host-only records are neither read nor written. The scope follows `role_changed`.

## The simulation's save

A simulated level's world is the world record `sim` (`SimRecord`), at the world scope’s `sim.json`. `open()` registers it after the plant rules have defined their components, so the saved world loads inside `open()`, before the level spawns anything.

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

## The event bus

Every session has a world event bus, `WorldEvents` (an [sh_events](../../addons/sh_events/README.md) `EventBus`). Get it with `WorldEventsService.events_of(session)`; it is null once the session has closed. When the level unloads, the bus releases every listener, so nothing listens after leaving a level, however often it is visited.

| Event | Sent by | When |
| --- | --- | --- |
| `item_picked_up(actor, item_id, count, at)` | a world pickup (`features/items/scripts/pickup_item.gd`) | after the actor's inventory accepted `count`. `actor` is the actor's `WorldInterest` key (`runner`), or empty. |
| `plant_bloomed(entity, def)` | `WorldEventsService`, from the plant rules' `bloomed` outcome | once per frame, after the ticks in which a plant reached its last stage. Never for time caught up on load. |

- **Listening:** connect a named method while your view exists: `WorldEventsService.events_of(world_session).plant_bloomed.connect(_on_plant_bloomed)`. Not a capturing lambda: those are hard to inspect and release. Read the owner's state when you start; no earlier event is replayed.
- **Pickups:** `open()` hands the session to the level's own pickups (`bind_world_session`). Code that spawns a pickup later binds it the same way.
- **Simulation outcomes:** a rule notes one with `world.note_outcome(kind, id, detail)`. `WorldEventsService._on_outcomes_noted` maps each kind to its event.
- **Adding an event:** one typed signal and one `announce_*()` method in `world_events.gd`, in the issue that first needs it (`plant_watered` for #12, `plant_pollinated` and `seed_set` for #11).

### When to use the bus

The bus is for announcements: past tense, sent after the owner committed the change. Only presentation and tools listen (sounds, sparkles, journal lines, the inspector); no rule or game logic may depend on hearing an event. Do not put these on it:

- Requests (water this plant): a `SimCommand` or a direct call that can be refused.
- Questions (where is the player): the owner's state, `WorldInterest`, #26.
- Frequent data: per-frame contacts (the footprint service, #116) and per-tick changes for views (`SimChanges`, the view binder, #10).
- A parent or sibling that listens: a local signal, such as an inventory's `changed` or a pickup's own `picked_up`.
- App-lifetime facts: the autoload's own signals (`WorldClock`, `GameSettings`).
- The session's lifecycle: `started`, `saving`, `closing`, `role_changed` stay on `WorldSession`.

The bus is local. On a LAN visit each machine announces what its own owners committed or applied; a guest announces a durable change only after applying the host's accepted result.

## Bridges

`WorldClockTime` reads `WorldClock` for the session's time. `WorldSaveService` is the bridge to `SaveHub`.

## Adventure belongings

An adventure has a separate UUID from its Chibi. The active adventure owns
`adventure_inventory.json` at
`user://worlds/adventures/<adventure_id>/`. The version 1 record contains a
revision, private player entries keyed by Chibi ID, and pickup balances keyed by
destination and stable placement ID. The player entry contains inventory,
shortcuts and equipment. The pickup balance contains the item ID and remaining
quantity. The local adapter restores the inventory before binding its shortcuts
and equipment. A practice visit leaves the adventure record unbound.

The pickup owner stages the accepted quantity and the corresponding world
debit in this one record. It writes and checks the record before announcing
success. A rejected or failed write leaves the confirmed state in place. This
keeps the two sides of a pickup in the same file. The level simulation does not
own the pickup balance. See
[adventures and belongings](../../docs/gameplay/adventure-inventory.md) and
[world architecture](../../docs/references/world-architecture.md#adventure-identity-and-save-ownership).

The Intro bedroom garden contains a fixed strawberry pickup with placement ID
`intro_home_strawberry` in destination `intro`. Its authored starting quantity
is used only until a saved balance exists. Reloading the destination restores the
balance. Gym pickups remain disposable and its existing simulation save is
preserved. Production regrowth, story eligibility, catch-up introductions and
Gym accomplishments are future systems. Their rules are documented in
[adventures and belongings](../../docs/gameplay/adventure-inventory.md).

## Recovery and identity binding

Version 1 stores inventory and pickup balances together. The save scope checks
the record before replacement and retains the previous complete file as a
backup. A truncated primary can load its valid backup. If neither file is
usable, the record remains read-only. A primary from a newer version also
blocks writes when an older backup can be read. Unknown item or equipment IDs
remain in the record; a loadout that cannot be restored is not applied or
overwritten. The three-slot shortcut snapshot is accepted and padded to six
when restored. Existing level-only saves remain unassigned.

For LAN admission the host binds the authenticated device token hash to the
Chibi UUID in the adventure record. One device can use several Chibis. The
same Chibi cannot be bound to a different token or to the host’s local Chibi.
The binding is saved before admission. Reconnection uses the stored binding.
This is local device recognition and has no account recovery or cross-device
identity transfer. A lost device token needs a future explicit recovery
workflow. Guests receive their own loadout through the host and cannot write
the host’s files.

## Loot and growth policy

`AdventureInventoryRecord` exposes the host-owned policy methods
`set_loot_mode`, `create_reward_loot` and `claim_loot`. Shared is the default.
An allocation keeps its original mode and eligible recipients once created.
Changing the host setting affects future allocations. The record keeps the
claim history and accepted inventory together.

`record_reward` records a story milestone for eligible Chibis.
`apply_catch_up` grants simple entitlements or queues a personal introduction.
`complete_introduction` resolves that introduction. `obtain_equipment`
checks optional access before granting ownership. Story scenes and lessons
that call these interfaces remain future content.

A pickup may specify a positive regrowth duration. The host stores the harvest
time and duration and derives `pickup_growth_stage` from the adventure clock.
A zero duration leaves the pickup exhausted. Production growth art and tuning
remain future work.
