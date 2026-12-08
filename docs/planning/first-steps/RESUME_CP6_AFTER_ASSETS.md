# First Steps Grove — Resumption & Refactor Safety Handbook (Post-Assets CP6)

> **Status:** Checkpoints **1–5** and Checkpoint 6 Tasks **6.1–6.2** are complete, verified, and merged onto `main` in `strawberry-hollow` alongside `source-art` `main` (`e61178b`) so code refactors can proceed safely in parallel.
>
> **Paused scope:** Art-pipeline asset replacement + Checkpoint 6 Tasks **6.3–6.6** resume here as soon as the new asset batch is ready.

---

## 1. Instruction & Reference File Map

Read these files first when resuming after the art drop:

| Document | Role |
|---|---|
| [ASSET_WISHLIST.md](ASSET_WISHLIST.md) | Drop-in `.glb` / PBR / `ALPHA_SCISSOR` / no-bloom / collider-free technical contract + prioritized `WL-P0`..`WL-P3` asset list for curing world sparseness |
| [TRACKER.md](TRACKER.md) | Living implementation tracker, discovery ledger (`D01–D12`), and closed **Migration evidence ledger** |
| [2026-12-07-grove-06.md](https://github.com/NoobletsGaming/strawberry-hollow/blob/ea0bbe826b5ec97a5137ff43a41838f2d02f2949/changelog/2026-12-07-grove-06.md) | Checkpoint 6 task checklist (`6.1–6.2` done, `6.3–6.6` pending), sign-off gate, and dated verification ledger |
| [assets.csv](assets.csv) & [stations.csv](stations.csv) | Full asset row inventory (source master path ↔ runtime path ↔ recipe) and authored station coordinates (`A–N`) |
| [04-art.md](04-art.md) & [05-integration.md](05-integration.md) | Material/lighting rules, palette cohesion, MultiMesh instancing guidelines, and scene/cast/audio hookup architecture |
| [06-verification.md](06-verification.md) & [07-staging-cards.md](07-staging-cards.md) | Discovery ledger (`D01–D12`) verification criteria and matched camera framing / staging cards |
| [00-commission.md](00-commission.md) & [2026-12-07-tree-of-life-direction.md](https://github.com/NoobletsGaming/strawberry-hollow/blob/ea0bbe826b5ec97a5137ff43a41838f2d02f2949/changelog/2026-12-07-tree-of-life-direction.md) | Core creative brief and player-experience principles |
| [first-steps-valley.md](../../gameplay/first-steps-valley.md) | Player- and developer-facing runtime documentation for the cutover scene |

---

## 2. Step-by-Step Resumption Checkpoints (When Assets Arrive)

### Pre-6.3 · Art Pipeline Asset Drop & World-Density Pass
1. Inspect the delivered assets against [ASSET_WISHLIST.md](ASSET_WISHLIST.md) Section 1:
   - Binary `.glb` (glTF 2.0), `+Y` up, `-Z` forward, `1.0` scale (`1 unit = 1 m`), base pivot at `(0, 0, 0)` (`min_y ≈ 0.0`).
   - Foliage uses `ALPHA_SCISSOR` (`MASK`) or opaque geometry (avoid layered `ALPHA_BLEND` cards on Forward Mobile).
   - Focal readability via albedo/silhouette contrast (`emission_enabled = false`; daylight bloom is disabled on Mobile).
   - Pure visual upgrade GLBs omit `-colonly` colliders so handcrafted `StaticBody3D` climb/root/terrain colliders stay authoritative unless explicitly replaced.
2. Land master `.blend` / texture sources under `source-art/` (respecting Git LFS rules) and exported runtime `.glb`s / `MultiMeshInstance3D` scatter packs under `strawberry-hollow/assets/`.
3. Update corresponding rows in [assets.csv](assets.csv) as placeholder/blockout items are replaced, and keep Apple M1 Forward Mobile frame budget healthy (CP5 baseline: `8.3–12.6 ms` median, `153–352` draw calls at `1280×720`).

### Task 6.3 · Asset & Source Parity Audit
- Audit every row in [assets.csv](assets.csv) for exact source master ↔ runtime path parity.
- Validate Git LFS masters, `source-art` ↔ `strawberry-hollow` commit pairing, export recipes, and clean-checkout imports (`--headless --import`).
- Confirm no hero placeholder or unowned temporary media remains in the shipped grove scene (`levels/first_steps/first_steps_valley.tscn`).

### Task 6.4 · Discovery Ledger & Visual Polish
- Run the production discovery ledger (`D01–D12`) end-to-end against [06-verification.md](06-verification.md) and [07-staging-cards.md](07-staging-cards.md).
- Compare matched captures before/after the asset pass; polish bark lip contacts, foyer/leaf camera framing, and the settled ending quiet.
- Verify 360-degree reverse and return camera views while moving across the full route and around the square.

### Task 6.5 · Platform Exports, Performance & Interruption Matrix
- Export fresh Windows and Android builds from the updated tree.
- Exercise normal startup, full loop, and performance metrics on available hardware (report measured deltas against CP5 baseline; explicitly label any device hardware unavailable for local runs).
- Verify failure, pause/resume, reconnect, and late-join LAN cases across the exported/headless checks.

### Task 6.6 · Blind Playthrough, Retired Test Cleanup & Final Closeout
1. Present a clean fresh-visit build with the **spoiler-free prompt** in [2026-12-07-grove-06.md](https://github.com/NoobletsGaming/strawberry-hollow/blob/ea0bbe826b5ec97a5137ff43a41838f2d02f2949/changelog/2026-12-07-grove-06.md):
   > *"Launch normally, take as long as you like, then tell us what happened to you in your own words."*
2. Collect the owner's blind account first, record any issues, patch and retest, then obtain explicit CP6 acceptance.
3. Obtain owner sign-off to clean up or archive the 5 retired old-creek-course drivers left on disk during `6.2`:
   - `tests/test_first_steps_canopy.gd` (swing/zip covered by Rooftop Gym suite in `tests/run_tests.gd`)
   - `tests/test_first_steps_wind.gd` (wind tunnel/glide covered by Rooftop Gym suite in `tests/run_tests.gd`)
   - `tests/test_first_steps_creek_lookout.gd` (chunk streaming covered by `tests/test_world_chunk_streaming.gd`)
   - `tests/test_first_steps_streamed_clearing.gd` (chunk persistence & vegetation covered by `tests/test_world_chunk_streaming.gd` & `tests/test_shared_vegetation_response.gd`)
   - `tests/test_first_steps_dry_crossing.gd` (**important:** currently imported via `extends` by `tests/test_first_steps_full_journey.gd` and `tests/test_footstep_trails.gd`; extract the shared helper methods `_ticks`, `_check`, `_clean_teardown`, `_set_world_move`, `_wait_for_scene`, `_drive_to_point` into a shared helper before deleting `test_first_steps_dry_crossing.gd`).
4. Finalize [TRACKER.md](TRACKER.md), post the closing evidence on [issue #19](https://github.com/NoobletsGaming/strawberry-hollow/issues/19), then commit and verify remotes across both checkouts.

---

## 3. Refactor Safety Invariants (While Refactoring on `main`)

Code refactors landing on `main` while art assets are produced must keep these contracts intact:

1. **Level Entry, Atlas & Controller Wiring**
   - [roaming_atlas.json](../../../config/roaming_atlas.json): `"first_steps"` remains enabled pointing to `res://levels/first_steps/first_steps_valley.tscn`.
   - [first_steps_valley_controller.gd](../../../levels/first_steps/scripts/first_steps_valley_controller.gd): keeps `terrain_path = NodePath("GroveTerrain")` with `_get_terrain()` fallback to `CreekTerrain` for fixtures, and `developer_section_start_path = NodePath("DeveloperStarts/NeutralReviewStart")`.
2. **Isolation & Developer Modes**
   - `levels/first_steps/grove_neutral_review.tscn` and `DeveloperStarts/{NeutralReviewStart,ElevatedStart,WestSpurStart,ClearingStart}` remain intact and cleanly separated from normal `SafeSpawn` gameplay triggers.
3. **Runtime Systems & Group/Node Contracts**
   - `GroveBlockout`, `OpeningFraming`, `GroveMorningDirector`, `ValleyFootsteps`, and `BoulderMossResponse` stay connected cleanly across solo and two-process LAN sessions.
4. **Protected Shared Test Fixtures (Do Not Remove Until `6.6` / Explicit Audit)**
   - [river_course_fixture.tscn](../../../tests/fixtures/river_course_fixture.tscn) (`test_first_steps_river.gd` + `run_tests.gd` creek suite)
   - [valley_terrain_fixture.tscn](../../../tests/fixtures/valley_terrain_fixture.tscn) (`test_interactive_meadow_paint.gd`, `test_first_steps_foliage_response.gd`, `test_footstep_trails.gd`)
   - `levels/first_steps/chunks/{colony_clearing,creek_lookout}.tscn` (`test_shared_vegetation_response.gd`)
   - Keep `tests/test_first_steps_dry_crossing.gd` intact until shared helpers are factored out of the inheritance chain used by `test_first_steps_full_journey.gd` and `test_footstep_trails.gd`.
5. **Post-Refactor Verification Commands (macOS Godot 4.7.2, Run Sequentially)**
   ```sh
   HOME=/tmp/chibi-test-home /Applications/Godot.app/Contents/MacOS/Godot --headless --path strawberry-hollow --fixed-fps 60 -s res://tests/run_tests.gd
   HOME=/tmp/chibi-test-home /Applications/Godot.app/Contents/MacOS/Godot --headless --path strawberry-hollow -s res://tests/test_first_steps_full_journey.gd
   HOME=/tmp/chibi-test-home /Applications/Godot.app/Contents/MacOS/Godot --headless --path strawberry-hollow -s res://tests/test_menu_level_flow.gd
   HOME=/tmp/chibi-test-home /Applications/Godot.app/Contents/MacOS/Godot --headless --path strawberry-hollow --fixed-fps 60 -s res://tests/test_footstep_trails.gd
   HOME=/tmp/chibi-test-home /Applications/Godot.app/Contents/MacOS/Godot --headless --path strawberry-hollow --fixed-fps 60 -s res://tests/test_shared_vegetation_response.gd
   HOME=/tmp/chibi-test-home /Applications/Godot.app/Contents/MacOS/Godot --headless --path strawberry-hollow --fixed-fps 60 -s res://tests/test_world_chunk_streaming.gd
   ```
   Plus two-process LAN checks (`tests/test_first_steps_grove_cp5_lan.gd` & `tests/test_first_steps_lan_game.gd` with shared `CHIBI_LAN_TEST_DIR` and `-- --lan-guest` on the second process).
