# 08 · Persistence strategy

**Proposed**, except where marked verified. [Index](README.md) · [Audit risks R1–R3](01-current-architecture-audit.md#risks) · [Roadmap](11-migration-roadmap.md)

## Today (verified)

Everything that saves goes through the [`sh_save` addon](../../../addons/sh_save/README.md) (#102): one participant per record, one file per participant, written at the `SaveHub` moments with a temporary file, a load-check and a backup. A file that fails to load is set aside and never copied over a backup, which fixes R1.

| Record | Scope and file | Holds |
| --- | --- | --- |
| `settings` | app, `user://app/settings.json` | Preferences and wardrobe; unknown keys kept |
| `world_clock` | app, `user://app/world_clock.json` | Day count, moon, day length |
| `building` | world `intro`, `user://worlds/intro/building.json` | Room arrangement (host-only) |
| LAN identity | `user://colony_lan_identity.bin` | Guest identity; a device id, not a record, written directly |

Inventory, picked-up items, position and encounter state are not saved. The simulation joins as the world record `sim` in #9.

The earlier files (`user://homes/intro_home.json`, `user://world_clock.json`, `user://settings.cfg`) are no longer read: development saves were discarded, not migrated.

## What the simulation save needs

| Need | Proposal |
| --- | --- |
| World identity | `world_id`, one file per world, plus a small manifest holding the clock |
| Entity identity | World-wide `int`, saved `next_id`, never reused. Authored things also carry a text key from level data, never a NodePath |
| Definitions | A registry from stable name to `.tres`. Renames recorded in an alias table |
| Format | `{schema, world_id, tick, rng_state, next_id, entities[], tasks[]}` as JSON at first |
| Types | The loader converts numbers explicitly (see R2) |
| Versions | `schema` integer, ordered migration functions, a fixture file kept per old version |
| Unknown content | **Quarantine the entry and keep it.** One unknown definition must not reject the world |
| Safety | Write temporary, re-read **and load-check**, then rotate. A file that fails to load is moved aside and never copied over a backup |
| When | On an interval, on level change, on quit, and on Android backgrounding |
| Authored changes | Save only differences from the level's authored layout, including removals |
| Size | Split by cell, and move to a binary format, only when measured save time needs it |

Synthetic JSON timings on this Mac: 10,000 small rows saved in 20 ms and loaded in 6 ms; 50,000 in 97 ms and 31 ms ([10](10-performance-and-benchmarks.md#synthetic-simulation)). A real entity has more fields, so expect several times that; saving 50,000 on the main thread would hitch.

## Compatibility with what exists

- Building keeps its own file and IDs. Do not merge it into the world save in this phase.
- A link from the simulation to a building item is a text key (`home/<id>`); a missing item removes the linked entity gracefully.
- No existing save needs converting for the first slice.

## Tests required

Round trip; old-version fixture; unknown definition; truncated file; two failed loads in a row keep the original; and "same seed, same inputs, same state after save, load and continue".
