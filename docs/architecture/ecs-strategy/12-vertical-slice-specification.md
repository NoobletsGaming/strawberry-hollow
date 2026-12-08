# 12 · First vertical slice

**Proposed.** [Index](README.md) · [Roadmap T04–T10](11-migration-roadmap.md) · [Tooling](09-debugging-and-tooling.md)

## Is the suggested slice the right one?

Yes, with three adjustments for this repository:

| Adjustment | Reason |
| --- | --- |
| Place it in the **Rooftop Gym** | It is the project's test ground; First Steps is paused for art and you are playing it blind; the bedroom garden has its own save and rules |
| **Solo / host only** | LAN has no world commands yet |
| **Headless first**, then views | Stops scenes becoming the source of truth |

The code still goes in `features/`, so any level can place it.

## What you would experience

A small bed of flowers. They grow and fill with nectar. A bee visits and seed heads appear. Dry flowers droop and stop; a fairy comes with water, or you water them first. Leave for the Atlas, come back, and time has passed for them.

## Contents

| | |
| --- | --- |
| Entities | About 12 flowers (two kinds), 1 bee, 1 fairy |
| Components | Identity, Place, Growth, Moisture, Nectar, Pollination, Travel, Agent, Task |
| Systems | Moisture, Growth, Nectar, Pollination, Task board, Decision, Travel, Persistence |
| Commands | `water`, `plant_seed` (stretch) |
| Views | Flower, bee, fairy, inspector |
| Art | Existing flower models and fairy; placeholder bee |

## Out of scope

Seasons, weather, needs, LAN, building integration, new quests or story.

## Acceptance

| Demonstrates | Passes when |
| --- | --- |
| Reusable components | The second flower kind is only a new `.tres` and model |
| Central simulation | No view script has `_process` logic that changes a fact |
| Entity queries | Bee and fairy find targets through the index and board |
| Communication | No domain script preloads another domain's system |
| Scene sync | Freeing and rebuilding views changes nothing |
| Save/load | Restart restores the same IDs and values |
| Off-screen | 10 game hours away gives the same state as a headless run of 10 hours |
| Debugging | Inspector explains why the fairy chose her task |
| Performance | Slice costs under the [budget](10-performance-and-benchmarks.md#budgets); a 10,000-flower headless run is recorded |
| Nothing broke | Test runner results match the T02 baseline |

## Stop or change course if

- Adding a behaviour keeps requiring edits to the core.
- You find the data view harder to reason about than scenes.
- The slice cannot meet budget on your phone.

Removing it is deleting its folders and one placement.
