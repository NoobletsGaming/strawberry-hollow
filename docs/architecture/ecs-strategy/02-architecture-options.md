# 02 · Architecture options

**Proposed.** [Index](README.md) · [Target](03-target-architecture.md) · [Bevy detail](15-bevy-ecs-feasibility.md) · [Decisions](14-architecture-decision-records.md)

| Option | Meaning here |
| --- | --- |
| A. Scenes | Each flower and bee is a scene with its own script and state |
| B. Node components | Scenes assembled from reusable child nodes (`Growth`, `Moisture`) |
| C. Central simulation | A node-free world model with rule scripts, in GDScript, ECS-style |
| D. Hybrid | C for the living world, A and B for everything else |
| E. Pure ECS | Everything, player and UI included, becomes ECS |
| F. ECS framework | GECS, or Rust with `bevy_ecs` |

Ratings are judgements, from 1 (poor) to 5 (good). For migration cost, 5 is cheapest. Only the performance rows have any measurement behind them.

| Criterion | A | B | C | **D** | E | F: GECS | F: Bevy |
| --- | :-: | :-: | :-: | :-: | :-: | :-: | :-: |
| Runtime performance at scale | 2 | 1 | 4 | **4** | 4 | 2 | 5 |
| Memory | 2 | 1 | 4 | **4** | 4 | 2 | 5 |
| Developer experience | 5 | 4 | 3 | **4** | 1 | 3 | 2 |
| Editor integration | 5 | 5 | 2 | **4** | 1 | 4 | 1 |
| Debugging | 4 | 3 | 3 | **3** | 2 | 3 | 2 |
| Maintainability | 2 | 3 | 4 | **4** | 2 | 3 | 3 |
| AI-agent reliability | 3 | 3 | 4 | **4** | 2 | 2 | 2 |
| Save/load fit | 2 | 2 | 5 | **5** | 4 | 2 | 4 |
| Fits existing code | 5 | 4 | 3 | **5** | 1 | 3 | 2 |
| Large-world, off-screen | 1 | 1 | 5 | **5** | 5 | 2 | 5 |
| Emergent gameplay | 2 | 3 | 5 | **5** | 5 | 4 | 5 |
| Migration cost | 5 | 4 | 3 | **4** | 1 | 3 | 2 |
| Long-term extension | 2 | 3 | 4 | **4** | 3 | 3 | 4 |

## Where each helps

- **A and B** are right for things the player touches directly and that only matter while loaded. Their weakness is not mainly speed: 10,000 trivial scripted nodes cost about 2 ms a frame here. It is that **state disappears with the scene**, so off-screen growth and saving need a second copy.
- **C** gives one home for state that must outlive scenes.
- **D** is C plus honesty about the rest. **Recommended.**
- **E** would rewrite the controller, animation and UI for no player benefit. Rejected.

## Frameworks

| Candidate | Status (researched 8 Dec 2026) | Verdict |
| --- | --- | --- |
| [GECS](https://github.com/csprance/gecs) 9.3.4 | Active GDScript addon; Godot 4.6+ stated, 4.7 not named; licence file says CC0, README says MIT; several major versions this year. Entities extend `Node`; no world save/load found | Not recommended: entities tied to nodes, and saving is still ours to write |
| `godot-bevy` 0.12.0 | Targets Godot 4.6, no `api-4-7` feature | Not recommended now |
| `bevy_ecs` 0.20.1 + `godot` (gdext) 0.5.6 | Both current; gdext has a 4.7 API level | The best route **if** triggers are hit |
| VortarisECS, godot-turbo, glecs, godex | Unstable, no Android binaries, custom engine builds, or dormant | Rejected |

## What would change the answer

- Measured simulation cost on your target phone exceeds the [budget](10-performance-and-benchmarks.md#budgets) after scheduling and level of detail.
- Design needs tens of thousands of individually deciding agents.
- A team member wants to own Rust long term.
