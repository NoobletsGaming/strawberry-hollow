# First Steps Valley replacement · living tracker
**Implementation owner** Antigravity. **Creative approval / playtests** project owner. **Active** CP5 accepted (committed locally). **Implementation tasks completed in active checkpoint** 6/6. **Checkpoints explicitly accepted** 5/6. **Last update** 8 December 2026. **Next action** ingest new art pipeline assets (`ASSET_WISHLIST.md`) / push on request / proceed to CP6.

| Done | Checkpoint / plan and dated verification record | Owner | Current state | Tasks | User acceptance | Published revision(s) |
|---|---|---|---|---:|---|---|
| [x] | [1 · Blockout, footing and scale](../../../changelog/2026-12-07-grove-01.md) | Antigravity | Published | 6/6 | Accepted (2026-12-07) | `e21d460` (`source-art` `278f571`) |
| [x] | [2 · Climb and route feel](../../../changelog/2026-12-07-grove-02.md) | Antigravity | Published | 6/6 | Accepted (2026-12-07) | `2439020` (`source-art` `first-steps-grove` `e8ebdf6`) |
| [x] | [3 · Art, landscape and sightlines](../../../changelog/2026-12-07-grove-03.md) | Antigravity | Published | 6/6 | Accepted (2026-12-07) | `3f7f4ce` (`source-art` `first-steps-grove` `329b7a4`) |
| [x] | [4 · Inhabitants and discoveries](../../../changelog/2026-12-07-grove-04.md) | Antigravity | Published | 6/6 | Accepted (2026-12-07) | `b926618` (`source-art` `first-steps-grove` `e61178b`) |
| [x] | [5 · Story, sound and return visit](../../../changelog/2026-12-07-grove-05.md) | Antigravity | Accepted & committed locally | 6/6 | Accepted (2026-12-08) | Local `first-steps-grove` (push pending) |
| [ ] | [6 · Cutover, polish and blind playthrough](../../../changelog/2026-12-07-grove-06.md) | Antigravity | Queued | 0/6 | Pending | — |

## Operating rule
At session start, on each completed task, on blockage, and before stopping, reread the live root changelog and this record. Update the single owned row, its dated checkpoint, the current completed-task count, and affected rows in assets.csv and discovery coverage. Mark a box only with its actual evidence. Preserve previous evidence and decisions. When resuming, report active checkpoint, last verified revision, first unfinished action and blockers. Keep project-owner notes spoiler-safe. Private production details can live in linked records. Include the active record link in the root changelog throughout and carry it into the recent-completed entry once all gates close.

An **implemented** task has landed in the working copy. A **verified** checkpoint has reproducible tests on its identified build. **Owner accepted** requires an explicit decision after play or deliberate approval of its stated coverage. **Published** requires a remote commit check. A request for changes reopens the relevant boxes and retains the prior decision in history. Checkpoint advancement requires acceptance and publication. Read changes by other chats before writing the root index. Avoid moving unrelated entries.

## Session handoff
Current owner / date: Antigravity / 2026-12-08
Active task and state: Checkpoint 5 · Accepted & committed locally (`6/6` tasks, `first-steps-grove`); Checkpoints 1–5 accepted (`5/6`); Art pipeline wishlist authored in `ASSET_WISHLIST.md`
Last good game SHA / art SHA: strawberry-hollow `first-steps-grove` (`62d2de44` prior CP4 -> CP5 committed locally); source-art `first-steps-grove` (`e61178ba714622142fd5cb29ebf172e29d6fc27a`)
Working paths and local changes: CP5 committed locally on `strawberry-hollow` `first-steps-grove` (`source-art/` clean at `e61178b`; `generated_images/` left untracked)
Play/run procedure: Title → Play → Roaming Atlas → First Steps Valley (complete narrative visit), or `res://levels/first_steps/grove_neutral_review.tscn` (isolated neutral controls review preserving blind run)
Tests and evidence, including platform: macOS Godot 4.7.2.stable Apple M1 — `run_tests.gd` `485/485` pass (`13/13` CP5 checks, `CP5_TIMING: unhurried_ceremony_s=14.27 sprint_to_bud_opening_s=2.77`, 300s loop pass), `test_shared_vegetation_response.gd` `645/645` pass, `test_world_chunk_streaming.gd` `90/90` pass, `test_menu_level_flow.gd` desktop & `--mobile-menu` PASS, two-process `test_first_steps_grove_cp5_lan.gd` `5/5` host & `7/7` guest pass, two-process `test_first_steps_lan_game.gd` `89/89` host & `66/66` guest pass; Metal 4.0 Forward Mobile (`1280×720`, VSync off) Entrance B=`12.586 ms / p95 13.795 ms / 352 draws`, Square J/K=`8.732 ms / p95 9.971 ms / 210 draws`, Ceremony K/L=`8.302 ms / p95 9.554 ms / 153 draws`; 8 captures in `evidence/cp5/`. Windows export & physical Android unavailable on this host.
Open issue, reproduction, who can unblock: Owner noted grove feels sparse and is upgrading the art pipeline; see `docs/planning/first-steps/ASSET_WISHLIST.md` for prioritized world-density & drop-in specs.
Next single action: Push `first-steps-grove` on request, or ingest new art pipeline assets / begin CP6
Decision needed from owner: Push now or provide first pipeline asset batch
Approval words, date and publication status: CP1–4 published (`e21d460`, `2439020`, `3f7f4ce`/`329b7a4`, `b926618`/`e61178b`, 2026-12-07)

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
| D10 | First wing | [x] | [x] (`D10_birth_welcomed`, `evidence/cp5/03_bud_opening_wing_release_1280x720.png`) |
| D11 | Return greeting | [x] | [x] (`D11_return_cup_nudged`, `evidence/cp5/07_return_greeting_cup_nudged_1280x720.png`) |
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
| `tests/test_first_steps_lan_game.gd` (`VALLEY_SPAWN = (0, 5.08, 34)`) | Update to actual new `SafeSpawn` at `(-15, 2.08, 48)` & `leaf_walk` landmark | Verified (CP5) | Two-process `test_first_steps_lan_game.gd` `89/66` pass + `test_first_steps_grove_cp5_lan.gd` `5/7` pass |
| `config/roaming_atlas.json` & `docs/gameplay/first-steps-valley.md` | Retain `first_steps` ID/scene in CP1; update copy/art/docs in CP6 | Queued (CP6) | Title to First Steps, pause, return |
