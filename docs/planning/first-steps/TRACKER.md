# First Steps Valley replacement · living tracker
**Implementation owner** Antigravity. **Creative approval / playtests** project owner. **Active** CP3 scope review. **Implementation tasks completed in active checkpoint** 0/6. **Checkpoints explicitly accepted** 2/6. **Last update** 7 December 2026. **Next action** present spoiler-free CP3 scope (incorporating clearer climb-corner visual cues and richer bark/ledge textures from CP2 feedback) and await owner approval.

| Done | Checkpoint / plan and dated verification record | Owner | Current state | Tasks | User acceptance | Published revision(s) |
|---|---|---|---|---:|---|---|
| [x] | [1 · Blockout, footing and scale](../../../changelog/2026-12-07-grove-01.md) | Antigravity | Published | 6/6 | Accepted (2026-12-07) | `e21d460` (`source-art` `278f571`) |
| [x] | [2 · Climb and route feel](../../../changelog/2026-12-07-grove-02.md) | Antigravity | Accepted & publishing | 6/6 | Accepted (2026-12-07) | Pending commit (`source-art` `first-steps-grove` `e8ebdf6`) |
| [ ] | [3 · Art, landscape and sightlines](../../../changelog/2026-12-07-grove-03.md) | Antigravity | Scope review | 0/6 | Pending | — |
| [ ] | [4 · Inhabitants and discoveries](../../../changelog/2026-12-07-grove-04.md) | Antigravity | Queued | 0/6 | Pending | — |
| [ ] | [5 · Story, sound and return visit](../../../changelog/2026-12-07-grove-05.md) | Antigravity | Queued | 0/6 | Pending | — |
| [ ] | [6 · Cutover, polish and blind playthrough](../../../changelog/2026-12-07-grove-06.md) | Antigravity | Queued | 0/6 | Pending | — |

## Operating rule
At session start, on each completed task, on blockage, and before stopping, reread the live root changelog and this record. Update the single owned row, its dated checkpoint, the current completed-task count, and affected rows in assets.csv and discovery coverage. Mark a box only with its actual evidence. Preserve previous evidence and decisions. When resuming, report active checkpoint, last verified revision, first unfinished action and blockers. Keep project-owner notes spoiler-safe. Private production details can live in linked records. Include the active record link in the root changelog throughout and carry it into the recent-completed entry once all gates close.

An **implemented** task has landed in the working copy. A **verified** checkpoint has reproducible tests on its identified build. **Owner accepted** requires an explicit decision after play or deliberate approval of its stated coverage. **Published** requires a remote commit check. A request for changes reopens the relevant boxes and retains the prior decision in history. Checkpoint advancement requires acceptance and publication. Read changes by other chats before writing the root index. Avoid moving unrelated entries.

## Session handoff
Current owner / date: Antigravity / 2026-12-07
Active task and state: Checkpoint 3 · Scope review (`0/6` tasks); Checkpoint 2 accepted (`2026-12-07`) and publishing
Last good game SHA / art SHA: strawberry-hollow `first-steps-grove` (`dade3a3` + CP2 ready to commit); source-art `first-steps-grove` (`e8ebdf6`, PR-ready over `main` `278f571`)
Working paths and local changes: `source-art/` clean on `first-steps-grove` (`e8ebdf6`); `strawberry-hollow/` staging CP2 files (leaving `generated_images/` untouched)
Play/run procedure: Title → Play → Roaming Atlas → First Steps Valley (normal entry), or launch `res://levels/first_steps/grove_neutral_review.tscn` (isolated neutral climb approach at F, or `Shift+3` inside standard play)
Tests and evidence, including platform: macOS Godot 4.7.2.stable & Blender 5.3.0 — `run_tests.gd` 446/446 pass, `test_first_steps_grove_climb.gd` 8/8 (`10/10` Keyboard + `10/10` Touch HUD, `0` collider issues), `test_menu_level_flow.gd` desktop & `--mobile-menu` PASS, `test_world_chunk_streaming.gd` 90/90 pass; Metal 4.0 Apple M1 1280×720 median 2.728 ms / p95 3.815 ms / 181 draws / 551,358 prims; 7 private captures in `evidence/cp2/`. `npm` unavailable on host (`source-art` JSON/metainfo checked via Python). Physical Android & Windows unverified.
Open issue, reproduction, who can unblock: `test_shared_vegetation_response.gd` deferred to CP3 flora placement. Owner CP2 feedback carried to CP3: clearer corner climb visual cues and richer, more natural bark/ledge textures (`TREE07`/`TREE08`).
Next single action: Present spoiler-free CP3 scope and await owner go-ahead
Decision needed from owner: Approve CP3 scope before CP3 implementation begins
Approval words, date and publication status: CP1 published (`e21d460`); CP2 accepted ("Accept and publish CP2 as-is (mechanics verified), and carry the clearer visual cues and richer bark/ledge textures into CP3", 2026-12-07), `source-art` published (`e8ebdf6`)

## Discovery coverage
| ID | Private test | Implemented | Verified / evidence |
|---|---|---|---|
| D01 | Shell drip | [ ] | [ ] |
| D02 | Seed lens | [ ] | [ ] |
| D03 | Berry work | [ ] | [ ] |
| D04 | Root underside | [ ] | [ ] |
| D05 | Two cups | [ ] | [ ] |
| D06 | Spider and runnel | [ ] | [ ] |
| D07 | Inward pulse | [ ] | [ ] |
| D08 | Twine and socks | [ ] | [ ] |
| D09 | Juice stain | [ ] | [ ] |
| D10 | First wing | [ ] | [ ] |
| D11 | Return greeting | [ ] | [ ] |
| D12 | Distant breeze | [ ] | [ ] |

## Migration evidence ledger
Expand into one entry per actual consumer identified by the reference search. Update the old dependency, replacement, preserved behaviour, changed paths and proof.
| Old dependency | Expected replacement | State / owner | Regression / evidence |
|---|---|---|---|
| `CreekTerrain` literal lookup in `first_steps_valley_controller.gd` | Exported `terrain_path` (`GroveTerrain`) + Adreno 740 fallback preserved | Verified (CP1) | `run_tests.gd` (438/438), `test_first_steps_grove_blockout.gd` (13/13) |
| `CreekWater` required caustic lookup in `first_steps_valley_controller.gd` | Guard optional empty `water_body_path` in CP1–2; bind runnel in CP3 | Verified (CP1) / Queued (CP3) | `test_first_steps_grove_blockout.gd` (0 errors) |
| `DryCrossing/DeveloperStart` (`developer_section_start_path`) | Normal leaf entry `SafeSpawn` (`A`); dev-only `NeutralReviewStart` (`Shift+1`) + `grove_neutral_review.tscn` | Verified (CP1) | `test_menu_level_flow.gd`, `test_first_steps_grove_blockout.gd` |
| `config/first_steps_chunks.json` (`colony_clearing`, `creek_lookout`) | Empty `gameplay_chunks` for CP1 resident blockout; old chunk files retained for `test_shared_vegetation_response.gd` until CP6 | Verified (CP1) / Queued (CP6) | `test_world_chunk_streaming.gd` (90/90) |
| `levels/first_steps/journal_map.json` + `.journal_map.res` (`dry_crossing`, `clearing`, `creek_lookout`) | Spoiler-safe pins (`trailhead`, `leaf_walk`, `root_rise`, `meadow_square`) + regenerated map mesh | Verified (CP1) | `generate_journal_map.gd` (deterministic `703,710` B), `test_menu_level_flow.gd` |
| `tests/test_menu_level_flow.gd` (`VALLEY_MAP_LABELS`) | Updated spoiler-safe Valley pin IDs/labels; keep portrait, zoom, Back, pause/resume | Verified (CP1) | `test_menu_level_flow.gd` desktop + `--mobile-menu` PASS |
| `tests/test_first_steps_creek.gd` & `tests/first_steps_river_regressions.gd` (called by `run_tests.gd`) | Isolated `tests/fixtures/river_course_fixture.tscn` preserving 100% river/waterfall/swim coverage | Verified (CP1) | `tests/run_tests.gd` (438 passed, 0 failed) |
| `tests/test_shared_vegetation_response.gd` | Expects `CreekVegetation` / `TrailheadCoverEast` / `InteractiveMeadow` / `CreekLookout` | Queued (CP3/CP6) | 263/264 in CP1 (1 expected `CreekVegetation` absence until CP3 flora) |
| `tests/test_first_steps_full_journey.gd` & `tests/test_first_steps_root_ledges.gd` | Update for new grove journey and CP2 bark climb; keep shared climb/swing/glide coverage | Queued (CP2/CP5/CP6) | Standalone scripts |
| `tests/test_first_steps_dry_crossing.gd`, `canopy.gd`, `wind.gd`, `creek_lookout.gd`, `streamed_clearing.gd`, `station_starts.gd`, `retry_hud.gd`, `foliage_response.gd`, `breeze.gd` | Audit per-station drivers; retain shared mechanics fixtures or retire course-specific checks in CP6 | Queued (CP6) | Migration audit |
| `tests/test_first_steps_lan_game.gd` (`VALLEY_SPAWN = (0, 5.08, 34)`) | Update to actual new `SafeSpawn` at `(-15, 2.08, 48)` & new landmarks | Queued (CP5/CP6) | Two-process LAN arrival & transfer |
| `config/roaming_atlas.json` & `docs/gameplay/first-steps-valley.md` | Retain `first_steps` ID/scene in CP1; update copy/art/docs in CP6 | Queued (CP6) | Title to First Steps, pause, return |
