# 03 · Target architecture

**Proposed.** [Index](README.md) · [Components](04-entity-component-catalogue.md) · [Systems](05-system-catalogue.md) · [Persistence](08-persistence-strategy.md)

## Shape

```mermaid
flowchart TB
    subgraph Godot["Godot scenes: what you see and touch"]
        Player[Player controller, camera, animation]
        Views[Views: flower, bee, fairy]
        UI[HUD, journal, debug inspector]
    end
    subgraph Sim["Simulation: plain data, no nodes"]
        World[(SimWorld: IDs and component tables)]
        Sched[Scheduler: fixed ticks]
        Systems[Systems: one rule each]
        Board[(Task board)]
    end
    Clock[WorldClock] --> Sched
    Sched --> Systems
    Systems <--> World
    Systems <--> Board
    Player -- commands --> World
    World -- changes --> Views
    World -- queries --> UI
    World <--> Save[(World save)]
```

## The one rule that matters: one owner per fact

| Fact | Owner | Everyone else |
| --- | --- | --- |
| Time, day count | `WorldClock` | reads |
| Growth, moisture, nectar, needs, tasks | `SimWorld` | reads; asks by command |
| Player position, motion, animation | `ParkourController` | sim receives it as input |
| Arranged furniture | `BuildLayout` (unchanged) | sim does not copy it |
| Sim creature's whereabouts and intent | `SimWorld` | view animates between points |
| Mesh, pose, sound, shader values | View node | never saved, never read by rules |
| Authored definitions | `.tres` resources | read-only at runtime |

A view holds an entity ID and a copy of what it last drew. It never keeps its own moisture. Freeing a view changes nothing.

## Talking both ways

- **Down (sim to scene):** each tick the world collects changed IDs. A `ViewBinder` node creates, updates or frees views for loaded cells. A new view reads current values first, then follows changes, as `world-architecture.md` already requires.
- **Up (scene to sim):** `world.submit(command)` returns accepted or a reason, like `BuildLayout.check`. Example: `WaterPlant(actor, target)`.
- **Between systems:** through component data and the task board. Events are a queued record of what already happened, for sound, UI and the history viewer. A rule must still work if no event arrives.

## Moving creatures

The simulation stores *intent*: from, to, start tick, arrival tick. The view flies the curve. Arrival is decided by the tick, not by collision, so it works with nothing loaded. A creature that needs real physics up close stays a conventional scene.

## Where files go

Organise by subject, not by "components folder" and "systems folder". That way everything about plants is in one place.

```text
addons/sh_sim/           shared core, generic, knows nothing about flowers
  core/                    sim_world.gd (IDs, tables, commands, changes),
                           sim_scheduler.gd (ticks and update rates)
  session/                 world_session.gd, world_service.gd
  services/                sim_service.gd
  events/                  later: scoped event bus (#29)
  views/                   later: view binder (#10)
  debug/                   later: inspector, event history
features/
  living_world/            composes the session for Chibi's levels
  ecology/
    plants/                plant_table, growth_system, moisture_system,
                           plant_view.tscn, defs/*.tres
    pollination/
  creatures/
    needs/
    bee/                   bee_def.tres, bee_view.tscn
  tasks/                   task_board, task_decision_system
tests/
  sh_sim/                  headless, no scenes
```

The shared core is a generic first-party addon, `addons/sh_sim/`. Domain content stays under `features/`. This follows the existing rules: shared systems in one place, levels hold only placements and tuning, one entry scene per placeable feature.

## Dependency direction

```mermaid
flowchart LR
    ui --> views --> sim_core
    domains[ecology, creatures, tasks] --> sim_core
    views --> domains
    levels --> views
```

`addons/sh_sim/core` and the domain rule scripts must not import `Node3D`, `ui/` or `levels/`, and nothing in `addons/sh_sim` may name a path outside the addon or one of the game's autoloads. A headless test enforces both ([T04](11-migration-roadmap.md#t04--simulation-core)).

## Deviations from the candidate in the brief

| Candidate suggested | Proposed instead | Why |
| --- | --- | --- |
| `Transform` component | A position and cell only | Godot owns real transforms |
| Sim handles all persistence | Sim saves the living world; building keeps its own save | Avoids rewriting working code and two owners |
| A new world time system | Extend `WorldClock` | `AGENTS.md` requires one clock |
| Movement in sim | Intent only | Keeps physics and animation in Godot |

## LAN

The host runs the simulation. Guests do not; they would receive changes for nearby cells and send commands. This is **not in the first slice**: current replication sends whole snapshots and has no world commands (audit R15).
