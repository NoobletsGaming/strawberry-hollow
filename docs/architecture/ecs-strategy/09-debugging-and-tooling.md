# 09 · Debugging and tooling

**Proposed.** A data-only world is invisible unless we build the window into it, so the inspector is part of the first slice. [Index](README.md) · [Vertical slice](12-vertical-slice-specification.md)

## Existing tools to reuse

The state debug toggle on the HUD (`toggle_state_debug`), the sky preview panel, the bug reporter (`settings/debug_bug_reporter.gd`, `debug_bug_diagnostics.gd`) and headless `SceneTree` tests.

## Build with the first slice

| Tool | Shows or does |
| --- | --- |
| Entity inspector | ID, definition, components and values, activity, target, reservation, update level, cell, save status, linked view node. Pick by clicking a view or typing an ID |
| Why line | For an agent, the scored options and which won |
| Event history | Last few hundred events, filterable by ID |
| Time controls | Pause the simulation, step one tick, run faster. Uses a debug scale and never rewrites the saved clock |
| Text dump | Whole world to readable JSON, for bug reports and agents |
| Headless runner | Load a scenario, run N game days, print totals; fail on a broken invariant |

## Later

Per-system timing overlay, cell overlay, task debugger, dependency graph from system headers, entity search.

## Invariants the runner checks

No value outside its range; no task pointing at a missing entity; no entity reserving two tasks; no duplicate IDs; population within caps; save then load equals the world in memory.

## Determinism

Same build, same seed, same commands should give the same result on one machine. That is enough for tests and bug replay. Matching across machines is not required, because the LAN host is authoritative.

## For AI agents

The text dump and headless runner let an agent check behaviour without a window or screenshots. Run tests with a temporary `HOME` (or an override) so they never write into your real save folder (audit R12).
