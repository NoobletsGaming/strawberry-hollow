# First Steps Valley replacement · living tracker
**Implementation owner** Antigravity. **Creative approval / playtests** project owner. **Active** CP3 owner playtest. **Implementation tasks completed in active checkpoint** 6/6. **Checkpoints explicitly accepted** 2/6. **Last update** 7 December 2026. **Next action** collect owner CP3 playtest verdict before commit/push.

| Done | Checkpoint / plan and dated verification record | Owner | Current state | Tasks | User acceptance | Published revision(s) |
|---|---|---|---|---:|---|---|
| [x] | [1 · Blockout, footing and scale](../../../changelog/2026-12-07-grove-01.md) | Antigravity | Published | 6/6 | Accepted (2026-12-07) | `e21d460` (`source-art` `278f571`) |
| [x] | [2 · Climb and route feel](../../../changelog/2026-12-07-grove-02.md) | Antigravity | Published | 6/6 | Accepted (2026-12-07) | `2439020` (`source-art` `first-steps-grove` `e8ebdf6`) |
| [ ] | [3 · Art, landscape and sightlines](../../../changelog/2026-12-07-grove-03.md) | Antigravity | Implemented & verified | 6/6 | Awaiting owner playtest | Uncommitted (`first-steps-grove`) |
| [ ] | [4 · Inhabitants and discoveries](../../../changelog/2026-12-07-grove-04.md) | Antigravity | Queued | 0/6 | Pending | — |
| [ ] | [5 · Story, sound and return visit](../../../changelog/2026-12-07-grove-05.md) | Antigravity | Queued | 0/6 | Pending | — |
| [ ] | [6 · Cutover, polish and blind playthrough](../../../changelog/2026-12-07-grove-06.md) | Antigravity | Queued | 0/6 | Pending | — |

## Operating rule
At session start, on each completed task, on blockage, and before stopping, reread the live root changelog and this record. Update the single owned row, its dated checkpoint, the current completed-task count, and affected rows in assets.csv and discovery coverage. Mark a box only with its actual evidence. Preserve previous evidence and decisions. When resuming, report active checkpoint, last verified revision, first unfinished action and blockers. Keep project-owner notes spoiler-safe. Private production details can live in linked records. Include the active record link in the root changelog throughout and carry it into the recent-completed entry once all gates close.

An **implemented** task has landed in the working copy. A **verified** checkpoint has reproducible tests on its identified build. **Owner accepted** requires an explicit decision after play or deliberate approval of its stated coverage. **Published** requires a remote commit check. A request for changes reopens the relevant boxes and retains the prior decision in history. Checkpoint advancement requires acceptance and publication. Read changes by other chats before writing the root index. Avoid moving unrelated entries.

## Session handoff
Current owner / date: Antigravity / 2026-12-07
Active task and state: Checkpoint 4 · Implemented & verified (`6/6` tasks, uncommitted awaiting owner playtest); Checkpoints 1–3 Published (`e21d460`, `2439020`, `3f7f4ce`)
Last good game SHA / art SHA: strawberry-hollow `first-steps-grove` (`bf686ab` + accepted CP4); source-art `first-steps-grove` (`e61178ba714622142fd5cb29ebf172e29d6fc27a`, PR-ready over `main` `278f571`)
Working paths and local changes: `source-art/` & `strawberry-hollow/` on `first-steps-grove` with uncommitted CP4 cast/audio/encounter work (except untracked `generated_images/`)
Play/run procedure: Title → Play → Roaming Atlas → First Steps Valley (normal entry), or launch `res://levels/first_steps/grove_neutral_review.tscn` (isolated neutral review)
Tests and evidence, including platform: macOS Godot 4.7.2.stable & Blender 5.3.0 — `run_tests.gd` 471/471 (`14/14` CP4 checks, `10/10` KB + `10/10` Touch climb), `test_shared_vegetation_response.gd` 645/645 pass, `test_menu_level_flow.gd` desktop & `--mobile-menu` PASS (`near/far 1.90/3.70 m`), `test_world_chunk_streaming.gd` 90/90 pass; Metal 4.0 Forward Mobile Apple M1 1280×720 B=`9.092 ms / p95 10.298 ms / 510 draws`, J/K=`8.486 ms / p95 9.867 ms / 182 draws`; 7 captures in `evidence/cp4/`. `npm` unavailable (`grove_cast.asset.json` validated via Python). Physical Android & Windows unverified.
Open issue, reproduction, who can unblock: Awaiting owner CP4 playtest. Note: run sequential headless Godot tests against a single `HOME` to avoid shader/resource cache lock contention.
Next single action: Await owner CP4 playtest observation & acceptance
Decision needed from owner: Playtest CP4 and give go/adjustments before commit/push
Approval words, date and publication status: CP1–3 published (`e21d460`, `2439020`, `3f7f4ce`/`329b7a4`); CP4 scope approved (`"Let's begin checkpoint 4"`, 2026-12-07) and awaiting playtest verdict

## Discovery coverage
| ID | Private test | Implemented | Verified / evidence |
|---|---|---|---|
| D01 | Shell drip | [x] | [x] (`D01_dew_tok_ready`, `assets/audio/grove/SFX_Grove_DewTok.wav`, CP4) |
| D02 | Seed lens | [x] | [x] (`D02_berry_b_revealed`, `evidence/cp4/02_station_b_bee_reveal.png`) |
| D03 | Berry work | [x] | [x] (`D03_porters_settled`, `evidence/cp4/03_station_d_porters_slip.png`) |
| D04 | Root underside | [x] | [x] (Moss-top & damp wood underside intact; CP1–CP4 pass) |
| D05 | Two cups | [x] | [x] (Acorn cups at G/K & `10/10` climb pass) |
| D06 | Spider and runnel | [x] | [x] (`D06_spider_cycles >= 1`, `evidence/cp4/04_station_h_spider_dew.png`) |
| D07 | Inward pulse | [x] | [x] (`D07_bee_pollen_cycles >= 1`, `evidence/cp4/05_station_i_bee_root_light.png`) |
| D08 | Twine and socks | [x] | [x] (`SocksTwigLineJ` & `evidence/cp4/06_station_jk_living_square.png`) |
| D09 | Juice stain | [x] | [x] (`D09_stained_palm_porter`, `evidence/cp4/01_cast_contact_sheet.png`) |
| D10 | First wing | [ ] | [ ] (CP5 queued) |
| D11 | Return greeting | [ ] | [ ] (CP5 queued) |
| D12 | Distant breeze | [x] | [x] (`D12_n_breeze_witnessed`, CP4 checks pass) |

## Migration evidence ledger
Expand into one entry per actual consumer identified by the reference search. Update the old dependency, replacement, preserved behaviour, changed paths and proof.
| Old dependency | Expected replacement | State / owner | Regression / evidence |
|---|---|---|---|
| `CreekTerrain` literal lookup in `first_steps_valley_controller.gd` | Exported `terrain_path` (`GroveTerrain`) + Adreno 740 fallback preserved | Verified (CP1) | `run_tests.gd` (438/438), `test_first_steps_grove_blockout.gd` (13/13) |
| `CreekWater` required caustic lookup in `first_steps_valley_controller.gd` | Guard optional empty `water_body_path` in CP1–2; bind runnel in CP3 | Verified (CP3) | `first_steps_grove_cp3_checks.gd` (`CreekWater` hollow + dry bank pass) |
| `DryCrossing/DeveloperStart` (`developer_section_start_path`) | Normal leaf entry `SafeSpawn` (`A`); dev-only `NeutralReviewStart` (`Shift+1`) + `grove_neutral_review.tscn` | Verified (CP1) | `test_menu_level_flow.gd`, `test_first_steps_grove_blockout.gd` |
| `config/first_steps_chunks.json` (`colony_clearing`, `creek_lookout`) | Empty `gameplay_chunks` for CP1 resident blockout; old chunk files retained for `test_shared_vegetation_response.gd` until CP6 | Verified (CP1) / Queued (CP6) | `test_world_chunk_streaming.gd` (90/90) |
| `levels/first_steps/journal_map.json` + `.journal_map.res` (`dry_crossing`, `clearing`, `creek_lookout`) | Spoiler-safe pins (`trailhead`, `leaf_walk`, `root_rise`, `meadow_square`) + regenerated map mesh | Verified (CP1) | `generate_journal_map.gd` (deterministic `703,710` B), `test_menu_level_flow.gd` |
| `tests/test_menu_level_flow.gd` (`VALLEY_MAP_LABELS`) | Updated spoiler-safe Valley pin IDs/labels; keep portrait, zoom, Back, pause/resume | Verified (CP1) | `test_menu_level_flow.gd` desktop + `--mobile-menu` PASS |
| `tests/test_first_steps_creek.gd` & `tests/first_steps_river_regressions.gd` (called by `run_tests.gd`) | Isolated `tests/fixtures/river_course_fixture.tscn` preserving 100% river/waterfall/swim coverage | Verified (CP1) | `tests/run_tests.gd` (438 passed, 0 failed) |
| `tests/test_shared_vegetation_response.gd` | Expects `CreekVegetation` / `TrailheadCoverEast` / `InteractiveMeadow` / `CreekLookout` | Verified (CP3) | `test_shared_vegetation_response.gd` (631/631 pass, 0 failures) |
| `tests/test_first_steps_full_journey.gd` & `tests/test_first_steps_root_ledges.gd` | Update for new grove journey and CP2 bark climb; keep shared climb/swing/glide coverage | Queued (CP2/CP5/CP6) | Standalone scripts |
| `tests/test_first_steps_dry_crossing.gd`, `canopy.gd`, `wind.gd`, `creek_lookout.gd`, `streamed_clearing.gd`, `station_starts.gd`, `retry_hud.gd`, `foliage_response.gd`, `breeze.gd` | Audit per-station drivers; retain shared mechanics fixtures or retire course-specific checks in CP6 | Queued (CP6) | Migration audit |
| `tests/test_first_steps_lan_game.gd` (`VALLEY_SPAWN = (0, 5.08, 34)`) | Update to actual new `SafeSpawn` at `(-15, 2.08, 48)` & new landmarks | Queued (CP5/CP6) | Two-process LAN arrival & transfer |
| `config/roaming_atlas.json` & `docs/gameplay/first-steps-valley.md` | Retain `first_steps` ID/scene in CP1; update copy/art/docs in CP6 | Queued (CP6) | Title to First Steps, pause, return |
