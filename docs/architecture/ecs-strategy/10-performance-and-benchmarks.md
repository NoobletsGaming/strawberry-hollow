# 10 · Performance and benchmarks

**Measured 8 December 2026** on an Apple M1 (8 GB), Godot 4.7.2 official build, from the editor binary (not an exported release), single run each. Nothing was measured on Windows or Android. [Index](README.md) · [Scaling](06-world-simulation-strategy.md)

## Current levels

Windowed, Mobile renderer on Metal, 1280×720 default, default settings (a fresh temporary user folder, so not your saved graphics choice), vsync off, Chibi standing at spawn, 600 frames sampled after 240.

| | Bedroom and garden | Rooftop Gym | First Steps |
| --- | ---: | ---: | ---: |
| Scene resource load (ms) | 1,270 | 2,534 | 2,851 |
| Instantiate and ready (ms) | 447 | 1,418 | 1,591 |
| Frame, median (ms) | 6.0 | 8.4 | 22.4 |
| Frame, 99th percentile (ms) | 25.6 | 17.1 | 35.6 |
| Frame, worst (ms) | 31 | 142 | 66 |
| Nodes | 1,216 | 1,916 | 930 |
| Scripted nodes | 103 | 117 | 116 |
| Nodes processing / physics | 14 / 4 | 23 / 11 | 30 / 9 |
| Static memory (MB) | 157 | 200 | 173 |
| Video memory (MB) | 357 | 498 | 625 |
| Draw calls | 281 | 593 | 552 |

Each level ran in its own process. These are idle views, not play routes. Godot's `TIME_PROCESS` and `TIME_PHYSICS_PROCESS` monitors did not agree with the measured frame times, so CPU and physics splits are **not reported**; use the editor profiler.

## Synthetic simulation

The same three plant rules written several ways. **This is not the game**: one simple rule set, no tasks, agents, events or views. Median of repeated runs, headless, `--fixed-fps 60`.

| Entities | 100 | 1,000 | 10,000 | 50,000 |
| --- | ---: | ---: | ---: | ---: |
| One tick, packed arrays (ms) | 0.01 | 0.11 | 1.1 | 5.4 |
| One tick, typed objects (ms) | 0.02 | 0.23 | 2.4 | 12.0 |
| One tick, dictionaries (ms) | 0.04 | 0.36 | 3.7 | 18.5 |
| Frame with one scripted `Node3D` each (ms) | 0.02 | 0.18 | 2.0 | 11.8 |
| 100 nearest queries, grid (ms) | 0.15 | 0.20 | 0.61 | 2.3 |
| 100 nearest queries, full scan (ms) | 0.36 | 3.4 | 34 | 170 |
| Build the grid (ms) | 0.05 | 0.27 | 1.8 | 8.3 |
| JSON save / load (ms) | 0.6 / 0.1 | 2.6 / 0.7 | 20 / 5.6 | 97 / 31 |
| JSON size (KB) | 7 | 78 | 797 | 4,030 |

Memory per entity: dictionary about 690 B, typed object about 1.1 KB, bare `Node3D` about 2 KB (no mesh).

### What this does and does not show

- Packed columns are the fastest GDScript form and the leanest choice for mass plants.
- Nodes are **not** slow at small counts. The case for separating data is saving and off-screen life, not speed.
- Querying matters more than storage: use a grid.
- It does not show that a full simulation will be this cheap. Real rules may cost many times more per entity, and a phone is likely several times slower (assumption).

## Test baseline

| Test | Result | Time |
| --- | --- | ---: |
| `run_tests.gd` | 493 passed, 0 failed | 469 s |
| `test_building`, `test_building_save`, `test_intro_home` | pass | 11, 10, 60 s |
| `test_inventory_core` | 26 passed | 1 s |
| `test_world_chunk_streaming` | 90 passed | 37 s |
| `test_shared_vegetation_response` | 645 checks, 0 failures | 67 s |
| `test_first_steps_streamed_clearing` | **4 failures** | 37 s |

The failures are consistent with the empty chunk index (audit R13); the cause was not investigated further. The other standalone tests were not run.

## Budgets

Proposed, to be confirmed on the budget phone: simulation **≤ 1 ms average and ≤ 3 ms worst per frame**; view updates ≤ 1 ms; autosave without a visible hitch (≤ 8 ms on the main thread).

## Reproducible plan

Scripts are in [benchmarks/](benchmarks/). Use a temporary `HOME` so real saves are untouched.

```bash
mkdir -p /tmp/simbench && cp docs/architecture/ecs-strategy/benchmarks/synthetic_sim_bench.gd /tmp/simbench/bench.gd && printf 'config_version=5\n' > /tmp/simbench/project.godot && HOME=/tmp/simbench/home /Applications/Godot.app/Contents/MacOS/Godot --headless --fixed-fps 60 --path /tmp/simbench --script res://bench.gd
```

```bash
HOME=/tmp/simbench/home /Applications/Godot.app/Contents/MacOS/Godot --path . --max-fps 0 --script "$PWD/docs/architecture/ecs-strategy/benchmarks/measure_levels.gd" -- res://levels/rooftop_gym/rooftop_parkour_gym.tscn
```

For each later measurement record: device, OS, build type, renderer, resolution, quality setting, entity counts and mix, then CPU frame, physics frame, simulation time per system, memory, node count, query time, load time, save and load time, and worst frame. Repeat three times; add a ten-minute run for heat on the phone.
