# 11 · Migration roadmap

**Proposed. Only T01 is done.** Each task needs your approval, and under the in-progress issue-first workflow would become a GitHub issue (none was created). [Index](README.md) · [Slice](12-vertical-slice-specification.md) · [Rules](13-agent-architecture-rules.md)

> Historical prototype plan. Its Scene Builder reference describes the editor workflow at the time of this proposal. For current placement guidance, see [World Authoring and Editor Previews](../../references/world-authoring-and-editor.md).

```mermaid
flowchart LR
    T01 --> T04
    T02 --> T04
    T03 --> T05
    T04 --> T05 --> T06 --> T07 --> T08 --> T09 --> T10
```

| Milestone | Tasks | You can test |
| --- | --- | --- |
| M1 Safety | T01, T02, T03 | Your room survives a bad save; one command runs all tests; time has days |
| M2 Core | T04, T05, T06 | A headless world grows, saves and reloads |
| M3 Slice | T07, T08, T09 | Flowers, a bee and a fairy in the Rooftop Gym |
| M4 Judge | T10 | Measurements and a keep, change or remove decision |

**In parallel:** T01, T02 and T03 touch different files. Everything from T04 on is sequential. No existing implementation is replaced, so there is no long period of two versions; the one rule is that a sim-owned fact is never also stored on a node.

Every task ends with: run the test runner, play the affected level, record results, and stop for review.

## T01 · Stop the room save overwriting itself

**Done 8 December 2026, uncommitted, awaiting your review.** `test_building_save`, `test_building`, `test_intro_home` and `test_special_items` pass. Set-aside files are numbered instead of time-stamped; the warning text needed no change.

| | |
| --- | --- |
| Objective | A save the game cannot load is never lost |
| Rationale | Audit R1, reproduced |
| Prerequisites / depends | Your approval / none |
| Existing files | `features/building/layout/build_save.gd`, `build_layout.gd`, `levels/intro_home/intro_home.gd`, `tests/test_building_save.gd` |
| New or changed | Same files |
| Instructions | Decide "damaged" by whether the layout can *load* the file, not whether JSON parses. Move a rejected file to a name that is never overwritten (add a time stamp). Never copy it over `.bak`. Make the warning message true |
| Checklist | Failing test first · fix · message |
| Verify | New cases: wrong version, unknown item, two edits afterwards; original bytes still on disk |
| Output | Fixed save and tests |
| Accept | Reproduction shows the original preserved |
| Risks / rollback | Backup restore behaviour changes / revert the commit; file format unchanged |
| Next | T04 |

## T02 · One command for all tests, away from real saves

| | |
| --- | --- |
| Objective | Run every `test_*.gd` with a temporary user folder and get one result |
| Rationale | R11, R12; needed before any refactor |
| Depends | none |
| Existing files | `tests/`, `tools/ci/`, `.github/workflows/release.yml` |
| New or changed | `tools/run_all_tests.sh` and `.ps1`; known-failure list; workflow change only with separate approval |
| Instructions | Run each test as its own process with a time limit and temporary `HOME` / `APPDATA`. A script error must count as failure, not hang |
| Checklist | Runner · baseline all tests · triage failures (do not "fix" by deleting) |
| Verify | Real save folder gains no files; a deliberately broken test fails the run |
| Output | Baseline table of pass, fail, time |
| Accept | One exit code for the project |
| Risks / rollback | Some tests need a window / remove the script |
| Next | T04 |

## T03 · Give the world clock a day count

| | |
| --- | --- |
| Objective | A saved, ever-increasing `total_game_minutes` on `WorldClock`; hour derived from it |
| Rationale | R3; `AGENTS.md` requires time from the clock and saved stamps |
| Depends | Your answer on offline time |
| Existing files | `features/world_time/world_clock.gd`, `features/sky/world_sky.gd`, `tests/world_sky_checks.gd` |
| New or changed | Clock, its small save, tests |
| Instructions | Keep `time_of_day` readable and settable so the sky is untouched. Setting the hour moves forward to that hour, never back. Add the count to the LAN message |
| Checklist | Counter · day signal · save · LAN field · protocol version bump |
| Verify | Sky checks pass; midnight increments the day; restart keeps it; preview does not move it |
| Output | Monotonic time |
| Accept | Two days of simulated clock give a count of 2,880 minutes |
| Risks / rollback | Guest and host versions must match / revert; extra save file can be ignored |
| Next | T05 |

## T04 · Simulation core

| | |
| --- | --- |
| Objective | `SimWorld` (IDs, tables, commands, changes) and a fixed-step scheduler |
| Rationale | There is no world-state owner today |
| Depends | T01, T02 |
| Existing files | Pattern from `build_layout.gd` |
| New or changed | `addons/sh_sim/`, `addons/sh_sim/tests/` |
| Instructions | `RefCounted` only. No autoload: the world session creates and owns it. Seeded generator held in the world |
| Checklist | IDs · tables · spawn/despawn · commands with reasons · changed set · scheduler · import-boundary test |
| Verify | Headless tests; a test fails if `addons/sh_sim/core` mentions `Node3D`, `res://ui` or `res://levels` |
| Output | Empty but working world |
| Accept | Same seed and steps give identical state twice |
| Risks / rollback | Over-abstraction: build only what T05 needs / delete the folder |
| Next | T05 |

## T05 · Plants: moisture, growth, nectar

| | |
| --- | --- |
| Objective | First three rules and one flower definition |
| Rationale | Smallest chain with a visible result |
| Depends | T03, T04 |
| Existing files | `WorldClock` |
| New or changed | `features/ecology/plants/` |
| Instructions | Packed columns; elapsed minutes as input; `water` command |
| Checklist | Definition · three systems · command · tests |
| Verify | One big step equals many small ones within tolerance |
| Output | A headless growing patch |
| Accept | Dry plant pauses and recovers when watered; never dies |
| Risks / rollback | Catch-up drift / delete folder |
| Next | T06 |

## T06 · Save, load, catch up

| | |
| --- | --- |
| Objective | World file per [08](08-persistence-strategy.md) |
| Rationale | Persistence before presentation, so views never become the truth |
| Depends | T05 |
| Existing files | `build_save.gd` (after T01) |
| New or changed | a world-scope participant of `sh_save` (#102), fixtures, tests |
| Instructions | Load-check before rotating; quarantine unknown entries; cap catch-up |
| Checklist | Write · load · migrate hook · quarantine · background/quit hooks |
| Verify | Every case listed in 08 |
| Output | Durable world |
| Accept | Save, restart, load continues identically |
| Risks / rollback | Format churn: mark the slice save disposable / delete the file |
| Next | T07 |

## T07 · Views and inspector

| | |
| --- | --- |
| Objective | See the patch in the Rooftop Gym and inspect it |
| Rationale | Proves scene sync and debugging |
| Depends | T06 |
| Existing files | `levels/rooftop_gym/`, `plant_proximity_response.gd`, `tools/build_parkour_scenes.gd` |
| New or changed | `addons/sh_sim/views/` (view binder, #10), `plant_view.tscn`, `addons/sh_sim/debug/`, a placement in the gym |
| Instructions | The gym scene is generated: change the generator or add the patch as an instanced scene it preserves. Register in Scene Builder |
| Checklist | Binder · view · water interaction · inspector · pause and step |
| Verify | Free and recreate views mid-run; state unchanged |
| Output | Playable patch |
| Accept | Looks match inspector values |
| Risks / rollback | Gym tests or frame time / remove the placement |
| Next | T08 |

## T08 · Bee and pollination

| | |
| --- | --- |
| Objective | A bee finds nectar and pollinates |
| Rationale | First interaction between things that do not know each other |
| Depends | T07 |
| Existing files | none required |
| New or changed | `features/creatures/bee/`, `features/ecology/pollination/`, spatial index |
| Instructions | Travel as intent; view flies a curve; placeholder art is fine |
| Checklist | Index · decision · travel · pollination · view |
| Verify | Headless: pollination happens with no views; add a second nectar definition and the bee uses it unchanged |
| Output | Visible pollination |
| Accept | Seeds appear; bee code names no plant |
| Risks / rollback | Runaway seeding: cap / remove the bee placement |
| Next | T09 |

## T09 · Fairy watering task

| | |
| --- | --- |
| Objective | Task board; a fairy waters thirsty plants; you can beat her to it |
| Rationale | Proves reservation and player intervention |
| Depends | T08 |
| Existing files | `features/fairies/fairy_visual.tscn` |
| New or changed | `features/tasks/` |
| Instructions | Board is the only writer of reservations; expiry required |
| Checklist | Board · scoring · fairy view · cancel on player action |
| Verify | Two fairies never share a task; removed target releases it |
| Output | Complete slice |
| Accept | Every item in [12](12-vertical-slice-specification.md#acceptance) |
| Risks / rollback | Deadlock: expiry and invariants / remove placement |
| Next | T10 |

## T10 · Measure and decide

| | |
| --- | --- |
| Objective | Measure on Mac, Windows and your Android device; decide whether to continue |
| Rationale | Replace assumptions with numbers |
| Depends | T09 |
| Existing files | `docs/benchmarks/` |
| New or changed | A dated benchmark case; updated [decision records](14-architecture-decision-records.md); agent rules proposed for `AGENTS.md` |
| Instructions | Follow [10](10-performance-and-benchmarks.md#reproducible-plan) |
| Checklist | Measure · compare budgets · record decision |
| Verify | Numbers include device, build type and settings |
| Output | Keep, change, remove, or investigate Bevy |
| Accept | Your recorded decision |
| Risks / rollback | None / not applicable |
| Next | LAN commands and deltas, then a second domain (weather or creature care) |

## Complexity

T01–T03 are small. T04–T06 are small to moderate. T07–T09 are moderate, mostly feel and presentation. LAN support afterwards is the largest single piece. These are relative sizes, not time estimates.

## Deliberately not on this roadmap

Splitting `parkour_controller.gd`, converting building, replacing the state machine, or rewriting the First Steps director. Each may be worth doing; none is needed for emergence.
