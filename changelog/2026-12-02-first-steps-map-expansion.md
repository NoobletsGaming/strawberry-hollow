# Optional final checkpoint · Expand First Steps Valley

**Owner** Codex · **Status** Verified within the existing terrain footprint

Add one walkable extension to First Steps using the measured terrain and chunk budgets. The new route should read as part of the Valley and lead back to the existing demo clearing and Atlas entry.

## Strawberry Hollow concept reference

The user supplied the illustrated Strawberry Hollow map on 2026-12-02 as visual inspiration for the expansion. The original is attached in the Codex chat as `WhatsApp Image 2026-12-02 at 03.47.29.jpeg`. The same filename is in Downloads on this workstation. The current [First Steps top-down study](<../source_art/concept_art/Maps/FirstSteps Top Down.png>) remains the starting point for tracing the playable terrain and authored course.

| Reference cue | How to use it in First Steps |
| --- | --- |
| Tree of Life in the middle of the basin | Frame a distinctive landmark tree from the clearing, the crossing, and the higher return path. Use its silhouette as the first navigation cue. |
| Creek, ponds, bridges, and waterfalls | Let the existing creek organize the route. Give the first crossing a clear view of the destination, then use elevation and a short cliff or forest trail to bring the player back toward the clearing. |
| Sweet Pea Commons and Hearthcraft | Keep a broad, readable commons next to the current clearing, with a short spur toward workshops and storage. Leave room for Chibi and the fairy villager to move beside player-built objects. |
| Four Seasons Grove | Put woodland species and palette variation along a trail edge or on a small terrace. Use the shared procedural roster and measure the grove from the main route. |
| Lotus Pavilion, Bumbleburrow, and Moonweavers Glade | Use the low waterside pavilion, warm cliff village, and cool high glade as distinct silhouettes for later areas. Their elevation and lighting suggest clear destinations on the horizon. |

For the first measured expansion, test a loop from the existing clearing to a creek crossing and landmark overlook, then back along a higher trail. Give the walkable path, connector, water, and landmark separate silhouettes. Keep the illustrated area labels as concept cues while the current playable route uses its authored names.

## Checkpoint tasks

- [x] Start after the core demo handoff is current. Use the [terrain measurements](2026-12-02-first-steps-streaming-01-prototype.md) and the verified [existing clearing](2026-12-02-first-steps-streaming-02-valley.md). If there is insufficient quota or device evidence for a larger terrain footprint, record the exact next terrain task for Antigravity and defer this checkpoint.
- [x] Choose an adjacent extension within the verified footprint budget. Keep the authored ground, creek, routes and existing chunk and object IDs stable. Use the connected terrain and add an addressed gameplay chunk using [the local terrain workflow](../levels/first_steps/terrain/README.md) and shared placement definitions.
- [x] Check route continuity and collision both ways, normal Atlas entry, checkpoint retry and the existing colony save. Compare frame pacing and terrain and gameplay residency on the same routes and settings. Record evidence and publish a dedicated checkpoint under the [execution plan](https://github.com/countnoobula/chibis-playground/blob/584f281451ffe3c970cb56ead4f2e3baf0cb3d79/changelog/2026-12-02-chibi-expansion-execution.md).

**Acceptance.** Chibi can enter, explore and return from the extension, with the original trail and saved colony state intact. The checkpoint record includes the new footprint and its measured cost.


## Antigravity starting point

The current route is ready to play through the Valley’s normal Atlas entry. Start from the [desktop terrain measurements](2026-12-02-first-steps-streaming-01-prototype.md), the [12-tree grove baseline](2026-12-02-procedural-trees-grove.md), and the verified route below before expanding farther. The [S11 Ultra check](#s11-ultra-route-check-on-2026-12-02) establishes a native baseline for the released route and the isolated four-, six-, and eight-region footprint. Use the full-route timings as the comparison when adding authored terrain, vegetation, water, and a gameplay chunk.

## Resumed on 2026-12-02

The Mac is on AC power and the user asked to continue. No Android device was visible over USB. Proceed with a route in existing terrain cell `(0, -1)`, where Chibi can explore a new authored area without adding Terrain3D regions. Keep the larger terrain-footprint decision open for a physical-device run. Use the existing [`FirstStepsPlacementRules`](../levels/first_steps/scripts/first_steps_placement_rules.gd) clearing bounds and avoid the original Wind Overlook lane.

The first pass heads northwest from the clearing, crosses the outlet reach on a walkable footbridge, and ends at an oak overlooking the water. Chibi can cross back and follow a higher east bank trail to the clearing. Place the bridge, oak, and checkpoint in the new chunk with the existing checkpoint group and reusable woodland art. Verify the grounded course from normal Atlas entry with both input layouts. Capture the bridge and oak at player camera height, retire and reload the lookout on Retry, reopen the colony save, and verify that the exported index loads both gameplay chunks.


## Verification on 2026-12-02

The [Creek Lookout chunk](../levels/first_steps/chunks/creek_lookout.tscn) uses cell `(0, -1)`. A reusable 15.29 m timber [footbridge](../features/scenery/woodland_footbridge/woodland_footbridge.tscn) spans the outlet, from `(37, 5.69, -38)` to `(24, 4.76, -46)`. Both ends meet surveyed terrain. The bank trail ends at a mature hollow oak and bench, with a separate signed high return on the east bank. Peak gameplay residency is two chunks on the original four terrain regions. The existing water, terrain data, parkour scenes, and save keys carry forward.

- The [normal Atlas route fixture](../tests/test_first_steps_creek_lookout.gd) passed 18 checks headless in each layout and 20 in the desktop rendered pass with captures. It checks both bridge directions on locomotion input, stream readiness, lookout Retry after retirement, and the same saved plant and XP after returning and reopening. Existing clearing traversal passed 34 checks, the integrated colony loop 29, and gameplay 395.
- Apple M1, Godot 4.7.2, Forward Mobile/Metal 4 at 1280×720. The scripted route produced 1,861 wall-clock frame samples with a 17.15 ms p95, 18.12 ms p99 and 33.19 ms max. The test used fixed simulation steps. These are host route measurements. Reviewing the first captures exposed a sign and oak in the camera path. Both were moved outside the walk and camera lanes. The final simulated landscape-touch route at 844×390 passed 20 checks and recorded 17.20 ms p95, 17.72 ms p99 and 24.17 ms max. Final screenshots are under `/tmp/chibi-lookout-touch-final/`.
- The Windows resource pack reopened on the Mac and passed the Atlas route. The Android resource pack includes both chunk entries and the bridge. The [follow-up S11 Ultra check](#s11-ultra-route-check-on-2026-12-02) covers physical Android. A native Windows launch remains open. The user authorized proceeding and publishing the checkpoint. Luna High prepared the reusable bridge under the previously approved fallback.


## S11 Ultra route check on 2026-12-02

The signed arm64 verification APK built from `df0f224` passed all 20 route checks on the Samsung Galaxy Tab S11 Ultra (SM-X936B, Android 16). Godot 4.7.2 ran Forward Mobile on Vulkan 1.3.278 and Mali-G925-Immortalis MC12 at 2960×1848. The probe enters through the exported Title and Atlas, drives the runner with the touch-stick input path, and reopens the local save. It uses a separate app ID and a temporary save. This run covers the physical renderer, layout and gameplay path. It injected movement commands, so physical finger ergonomics were outside the check.

The full route recorded 1,362 engine process-frame intervals. P95 was 34.74 ms, P99 was 38.57 ms, and maximum was 181.65 ms. A mid-route Android process snapshot reported 1,943,421 KiB PSS, with thermal status 0 when sampled. The benchmark leaves the largest hitch unattributed. Route logs and the two device captures are under `/tmp/chibi-s11-verification/`, named `s11-route.log`, `s11-bridge-approach.png` and `s11-creek-lookout.png`.


### Terrain-only footprint comparison

The same S11 Ultra ran four fresh processes in 4 → 6 → 8 → 4 order. The scratch fixture uses a fixed view of original and duplicated 64 m regions, FullGame collision, 2960×1848 output, and VSync. Each case settled for three seconds and sampled six seconds of elapsed time between Godot’s post-draw callbacks. A ray resolved original terrain in every run and hit the copied region in the six- and eight-region cases.

| Regions | Draw intervals | Mean FPS | P95 frame interval | P99 | Maximum | Godot video-memory counter | Process PSS during warmup |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 4 | 719 | 120.00 | 8.99 ms | 10.32 ms | 11.14 ms | 146,512,608 B | 753,577 KiB |
| 6 | 720 | 120.00 | 9.08 ms | 10.66 ms | 12.64 ms | 146,631,392 B | 605,211 KiB |
| 8 | 719 | 119.98 | 9.02 ms | 10.58 ms | 11.12 ms | 146,750,176 B | 604,547 KiB |
| 4 repeat | 719 | 120.01 | 9.02 ms | 10.34 ms | 12.96 ms | 146,512,608 B | 607,543 KiB |

The isolated cases reached the 120 Hz limit with zero intervals at or above 50 ms. The four-region warmup PSS differed by 146,034 KiB between runs, which limits process-memory comparisons from these snapshots. The static footprint result supports an expanded-terrain prototype. The full Valley route’s 34.74 ms P95 and 181.65 ms maximum are the comparison for that prototype’s real gameplay and scenery. Production stays at four regions for this checkpoint.

The terrain fixture, APK, ADB runner, captures, and `s11-footprint.log` are under `/tmp/chibi-s11-terrain-bench/`. The route probe and the regular `Chibi-Lookout.apk` use a separate debug app ID so they can be installed alongside Chibi. Both are under `/tmp/chibi-s11-verification/`. The playable build launched on the tablet and its installed SHA-256 matched the signed APK. The scratch export uses the matching Godot 4.7.2 Android debug Perfetto template. [Official Godot build](https://github.com/godotengine/godot-builds/releases/tag/4.7.2-stable)
