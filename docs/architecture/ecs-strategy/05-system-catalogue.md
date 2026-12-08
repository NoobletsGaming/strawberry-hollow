# 05 · System catalogue

**Proposed.** A system is a script with one `step(world, elapsed_minutes, ids)` function and no state of its own. [Index](README.md) · [Components](04-entity-component-catalogue.md) · [Scaling](06-world-simulation-strategy.md)

## Order within a tick

```mermaid
flowchart LR
    C[1 Apply commands] --> E[2 Environment] --> N[3 Moisture, Growth, Nectar] --> P[4 Pollination] --> Nd[5 Needs] --> T[6 Task board] --> D[7 Decisions] --> Tr[8 Travel] --> F[9 Publish changes]
```

The order is a fixed list in `sim_scheduler.gd`. No system calls another.

## Catalogue

Rates are starting guesses in real time, to be tuned by measurement.

| System | Does | Reads → writes | Rate | Events out / in |
| --- | --- | --- | --- | --- |
| World time | Part of `WorldClock`: total game minutes | clock → total | every frame | `day_changed` / — |
| Environment (season, weather) | Current season and rain | clock → world values | 1 per game hour | `rain_started` / — |
| Moisture | Dry out; rain wets | environment → `Moisture` | 1 s | `plant_thirsty` on crossing / `watered` |
| Growth | Advance stage when moist and in season | `Moisture` → `Growth` | 2 s | `stage_changed` |
| Nectar | Mature plants refill | `Growth` → `Nectar` | 2 s | `nectar_ready` |
| Pollination | On a bee visit, transfer pollen, set seeds | visit, defs → `Pollination` | on arrival | `pollinated` / `visit_finished` |
| Needs | Values drift | defs → `Needs` | 5 s | `need_low` |
| Task board | Create, reserve, expire, complete tasks | thresholds → `Task` | 1 s | `task_open`, `task_done` |
| Decision | Pick the best option for idle agents | `Task`, `Nectar`, `Needs` → `Agent`, `Travel` | at most N agents per tick | `activity_changed` |
| Travel | Finish journeys, update cell | `Travel` → `Place` | 0.2 s | `arrived` |
| Spatial index | Answer "what is near here" | `Place` → index (not saved) | on change | — |
| Level of detail | Choose which cells update how often | player position → scheduler | 1 s | — |
| Persistence | Save and load | all → file | on interval and exit | `saved`, `save_failed` |
| Construction | **Existing building code**, unchanged | — | on player action | — |

## Per-system contract

Each system file starts with a short header stating its reads, writes, rate and events. Rules:

- **One writer per field.** Commands and care actions go through the owning system's functions.
- **No Node, no scene tree, no `randf()`.** Use the world's seeded generator.
- **Elapsed time is an argument**, so one code path serves live ticks and catch-up.
- **Tests** are headless: build a tiny world, step it, assert values. Minimum per system: normal case, threshold crossing, one large step against many small ones, and missing target.

## Performance notes

- Moisture, Growth and Nectar are the batch candidates: tight loops over packed columns.
- Pollination, task creation and view updates are event-driven; they should not scan.
- Decision is the likely expensive one. Cap agents per tick and query the spatial index, never all entities (a full scan was far slower in [measurements](10-performance-and-benchmarks.md#synthetic-simulation)).
- No threads until a profile shows the main thread cannot keep up. Nodes must only be touched on the main thread.
