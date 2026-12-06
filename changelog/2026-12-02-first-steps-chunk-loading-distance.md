# First Steps chunk loading distance

## Player experience

From the clearing exit, the Creek Lookout route should already be in the world. The trail signs, bridge, and oak come into view naturally as sightlines open. Returning along the high trail should bring Chibi back to a clearing that is already ready to use.

## Starting points

- [Valley scene](../levels/first_steps/first_steps_valley.tscn), [Valley controller](../levels/first_steps/scripts/first_steps_valley_controller.gd), and [chunk index](../config/first_steps_chunks.json). The two gameplay chunks use 64 m cells. The baseline controller requested a chunk within 44 m of its center and retained it within 60 m of that center.
- [Shared streamer](../features/world_streaming/world_chunk_streamer.gd) takes the runner’s horizontal position, requests resources in the background, attaches one scene per frame, and reports readiness after collision has had a physics step. It also uses peer positions on the host and supplies the interested cells for LAN snapshots. The [world streaming reference](../docs/references/world-streaming-and-time.md) describes chunk lifetimes and the separate Terrain3D residency budget.
- [Creek Lookout](../levels/first_steps/chunks/creek_lookout.tscn) contains the trail signs, bridge, oak, and traveller. The first trail sign is at approximately `(25, 3.4, -12)`. The terrain surface already spans the route. The Valley uses depth fog beginning at 26 m, so compare matching player-height views to distinguish missing landmarks from normal visibility and terrain occlusion.

## Plan and acceptance

1. Launch through Title and Atlas and walk the existing [Creek Lookout route probe](../tests/test_first_steps_creek_lookout.gd). Log runner position and request, attachment, and readiness timings. Capture the clearing exit, lower trail and bridge approach before tuning.
2. After approval, start with a 64 m request radius and an 88 m retention radius for First Steps. Keep the distances with the level’s chunk configuration and document them in the streaming reference. The measured route will guide final tuning. This uses the existing streamer and authored scenes.
3. Repeat the same views in Godot 4.7.2 Forward Mobile on desktop and simulated landscape touch. Check that Lookout is ready at the clearing exit around `(32, 15)` in X/Z and that the clearing is ready before Chibi reaches the high return trail from the bridge. Exercise both directions, distant retirement and cold Retry, save and reopen, and the shared streamer and gameplay suites. Check LAN interest coverage because the retention radius also affects snapshot membership.
4. Compare activation positions, frame intervals, and active chunk count. The route should stay within the existing two gameplay chunks and four Terrain3D regions. Record renderer, resolution, timings, captures, and any mobile performance work that requires device access. Present the result for checkpoint review and record approval, commit, and push when authorized.

## 2026-12-02 · Baseline investigation

The working assumption is that the report concerns First Steps Valley, where the project currently streams gameplay chunks. The existing route tests readiness at the bridge. The proposed acceptance checks move that observation back to the clearing exit and add coverage on return.

The rendered route launched through Title and Atlas on macOS, Godot 4.7.2, Apple M1, Forward Mobile/Metal 4, 1280 × 720, with fixed 60 Hz simulation and scripted movement. At the clearing exit `(31.61, 14.99)` in X/Z, the Lookout was absent. It became ready at `(24.32, 10.92)`, about 23 m from the first trail sign. The streamer recorded 8.38 ms for the threaded request and 33.41 ms overall through physics readiness. On the high return trail, the clearing became ready at `(44.00, -9.91)`, about 23 m along the trail after the turn onto the high return. The logged activation positions show that the distance threshold limits how early both chunks are available on this run.

The rendered route passed 31 checks, including bridge collision, both directions, retirement, Retry, and save reopening. The standalone headless streaming fixture passed 13 checks. Refreshing Godot's cached imports after the recent shared UI commits resolved missing class and texture errors on the initial launch. The captures at the clearing exit, lower trail, bridge approach, and oak are under `/var/folders/fj/b4f76kfj0p54kvz1f_zs4gj40000gn/T/chibi-chunk-distance-6oxz468c/captures/` on this Mac, alongside `rendered.log` and `fixture.log`. The first two views are distinct route positions. Use the same positions and orientations for the tuned comparison. Physical Android measurement is pending.

**Review state.** The user approved 64 m for loading and 88 m for unloading and asked for before-and-after checks in both directions on desktop and simulated landscape touch.

## 2026-12-02 · Implementation and matched route checks

[The index](../config/first_steps_chunks.json) now defines the two approved distances. The [Valley controller](../levels/first_steps/scripts/first_steps_valley_controller.gd) reads them and checks their order before configuring the streamer. Both exports already include the index. The [route test](../tests/test_first_steps_creek_lookout.gd) now checks that the Lookout is ready at the clearing exit and that the same clearing instance is ready at the start of the high return trail. The [clearing](../tests/test_first_steps_streamed_clearing.gd) and [Fern](../tests/test_first_steps_colony_jobs.gd) checks exercise actual retirement on supported terrain at X/Z `(-59, 34)`, beyond the wider radius. The clearing test counts the clearing instance and its checkpoint independently of the Lookout. The [LAN test](../tests/test_first_steps_lan_game.gd) checks that the spawn snapshot now includes the Lookout.

At 64 m, the Lookout was physics-ready at X/Z `(7.82, 26.89)` on both layouts, about **43 m from the first trail sign**, up from **23 m**. The bridge and signs are visible in the matched clearing-exit captures. The clearing stayed ready at the oak and at the east bridge turnout. At 44 m and 60 m, the clearing disappeared at the oak and returned around X/Z `(44, -9.8)` after the high return leg had begun. The matched return views show the clearing trees in the distance with the new settings. Both rendered runs crossed the bridge each way and passed distant retirement, cold Retry, and save reopening. Peak gameplay residency was two chunks over four Terrain3D regions.

All four runs used Godot 4.7.2, Apple M1, macOS, Forward Mobile/Metal 4, and fixed 60 Hz simulation. Desktop and landscape touch both used the same scripted movement, with the traveller interaction routed through keyboard and touch respectively. Frame intervals came from the post-draw callback. PNG writes were excluded. Activation windows cover the request and the first 100 ms after physics readiness. Each layout had one baseline and one tuned run.

| Layout | Route p95, before → after | Route p99, before → after | Cold Lookout load window maximum | Whole-route intervals ≥50 ms, before → after | Tuned checks |
| --- | ---: | ---: | ---: | ---: | ---: |
| Desktop, 1280 × 720 | 17.41 → 17.59 ms | 18.33 → 18.26 ms | 24.59 → 20.72 ms | 3 → 3 | 32 |
| Simulated landscape touch, 844 × 390 | 17.63 → 17.55 ms | 18.39 → 18.04 ms | 25.04 → 24.19 ms | 2 → 2 | 33 |

No interval reached 50 ms in any chunk activation window, including cold Retry. The tuned Retry window peaked at 24.61 ms on desktop and 24.89 ms in simulated touch. The clearing had no new activation on the tuned return. Whole-route spikes and the ObjectDB exit warning occurred in both settings. The simulation measures the host renderer and layout. Physical Android frame pacing remains open.

The matched captures, route probe, per-phase timings, exports, and regression logs are in `/tmp/chibi-chunk-64-88-hefshg30/`. Compare `clearing-exit.png` and `return-turn.png` in the baseline and tuned folders for each layout.

## Regression and export checks

The gameplay suite passed 396 checks. Headless normal-entry Lookout passed 28 desktop and 29 simulated-touch checks, including the new early readiness and clearing retention assertions. The shared streaming fixture passed 13, the streamed clearing passed 34, and the colony jobs route passed 20. After correcting the clearing test's assumption of only one resident chunk, its rerun confirmed a single clearing checkpoint, grounded retirement and Retry, and source persistence. The two-process LAN project passed in both roles, including the earlier Lookout snapshot, the shared ending, and reconnect.

The Windows data pack passed 27 normal-entry route checks on the Mac against the exported resources and reported 64 m and 88 m at runtime. The Android data ZIP contains those values and both indexed chunk scenes. Logs for the individual checks and both exports are in the evidence directory above.

## 2026-12-02 · Checkpoint approval

The user reviewed the desktop and simulated landscape touch results, approved the checkpoint, and authorized commit and push. The dedicated commit is titled `Tune First Steps chunk loading distances` and its publication branch is `origin/main`.
