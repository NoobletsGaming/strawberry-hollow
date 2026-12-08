# 04 · Entity and component catalogue

**Proposed, illustrative.** Build a component only when a rule needs it. [Index](README.md) · [Systems](05-system-catalogue.md) · [Persistence](08-persistence-strategy.md)

## Representation

- An entity is an `int` from a world-wide counter that is saved and never reused.
- A component is **data only**, held in a table keyed by ID. Not a Node, not a Resource.
- Mass kinds (plants) use packed columns. Few-of kinds (creatures, fairies, tasks) use small typed `RefCounted` objects. Callers use the same table methods either way.
- Shared, fixed numbers (growth rate, nectar yield) live in a definition `.tres` referenced by a stable `def` name, as `BuildItemDef` does today.

Every component below exists **without a loaded scene**, belongs to `SimWorld`, is created by spawn from a definition and removed with its entity.

## Core set

| Component | Purpose and fields | Written by | Read by | Saved |
| --- | --- | --- | --- | --- |
| `Identity` | What it is: `def`, `spawned_tick`, `origin` (authored or runtime), authored key | spawn only | all | Yes |
| `Place` | Where: `world`, `cell`, `position` | Travel, spawn | Spatial index, views | Yes |
| `Growth` | `stage`, `progress` | Growth | Pollination, views, nectar | Yes |
| `Moisture` | `level` 0–1 | Moisture; water command | Growth, task creation, views | Yes |
| `Nectar` | `amount` | Nectar; bee visit | Decision, views | Yes |
| `Pollination` | `pollinated`, `carried_from` (on the bee), `seeds_ready_tick` | Pollination | Seeds, views | Yes |
| `Needs` | Named values that drift down: `energy`, `grooming`, `colour` | Needs; care commands | Decision, task creation, views | Yes |
| `Travel` | `from`, `to`, `start_tick`, `arrive_tick` | Decision, Travel | Views | Yes |
| `Agent` | `activity`, `target`, `next_think_tick`, `skills` | Decision | Task board, inspector | Activity and target only |
| `Task` | `kind`, `target`, `urgency`, `created_tick`, `reserved_by`, `expires_tick` | Task board only | Decision, inspector | Yes |

`Task` is its own entity, so a reservation has one owner and is visible in the inspector.

## Merged or left out

| Suggested in the brief | Decision |
| --- | --- |
| EntityIdentity, SpawnState, Persistence | `Identity`; everything in `SimWorld` is persisted unless its definition says otherwise |
| Transform, RegionMembership | `Place` |
| SimulationLOD | Derived from distance each time; never stored |
| Pigmentation, Hunger, Grooming, Energy, CreatureNeeds | Entries in `Needs` |
| NectarProduction, SeedProduction, Pollinatable, Pollinator | `Nectar`, `Pollination`, and definition flags |
| Seasonal, EnvironmentalSensitivity, Nutrients | Definition values; add `Nutrients` only when a rule uses it |
| Profession, Skills, TaskAssignment, TaskReservation | `Agent` and `Task` |
| Health, Hibernation, Relationships | Deferred; no rule yet |
| Inventory, Storage, Crafting | Keep `PlayerInventory`; design world storage separately |
| Movement, Flight, Bounce, Climbable, Interactable, Collectable | Stay Godot scene behaviour |
| Placeable, Constructable, Ownership | Stay in building |

## Example compositions

| Thing | Components | View |
| --- | --- | --- |
| Flower | Identity, Place, Growth, Moisture, Nectar, Pollination | plant model, bend from existing plant response |
| Mushroom | Identity, Place, Growth, Moisture | model; bounce stays a scene behaviour |
| Bee | Identity, Place, Needs, Travel, Agent, Pollination (carried) | small flying scene |
| Ladybug | Identity, Place, Needs(colour), Travel | model with a spot-colour shader value |
| Caterpillar | Identity, Place, Needs(grooming, food), Growth | model |
| Spider | Identity, Place, Needs(energy), Agent, a `silk` amount on its definition table when needed | model and web |
| Fairy | Identity, Place, Needs, Travel, Agent | `FairyVisual` (already presentation only) |
| Player-built planter | **Stays a building record.** If it should grow something, a flower entity stores `authored key = home/<item id>` and takes its position from the layout | building view |

The player is not a simulation entity. Commands carry a player ID.
