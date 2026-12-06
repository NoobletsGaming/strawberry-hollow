# Fold5 fixes 2 · Resolve Rooftop stalls · 2026-12-01

## Player intent

Rooftop Gym tracks touch input smoothly through the spawn and early course on the unfolded phone. The baseline averaged 53.8–54.8 FPS with six or seven 300–400 ms frame intervals per 20 seconds.

## Approved facial transition fix · 2026-12-01

The user approved keeping Chibi's expressions, preparing transition meshes during loading, and rerunning the Fold5 benchmark. Work uses GPT-6 Luna at Max reasoning effort and command-line verification.

1. Start from [ExpressionFace](../features/runner/expressions/scripts/expression_face.gd) and the existing [Rooftop loading hook](../features/runner/expressions/scripts/expression_director.gd). Extend the loading-time preparation to cover the stable idle blend pairs. Retain CPU-side geometry so other blends and interruptions can start from the currently displayed pose without GPU readback during gameplay. Keep caches scoped to the loaded face and bound the number of retained transition meshes.
2. Preserve the timing, facial animation, cues, manual expression priority, and independent cloud requests. Reuse the existing fall, picker, expression interruption, and wardrobe checks. Check that repeated idle blends use their prepared meshes and verify both directions.
3. Export the optimized build and benchmark the same unfolded 2176 × 1812 Forward Mobile Vulkan view at 60 Hz. Run two 20-second stationary windows with idle expressions enabled. Record both post-draw timing and presented frame pacing, and compare with the all-expressions cloudless baseline. Record startup and thermal conditions. Where a repeatable game-code route is available, exercise movement and Valley without external UI input.
4. Leave the signed uninstrumented build on the device, document verification and limitations, and stop for checkpoint review.

## Implementation and verification

1. Start from the [reviewed Valley fix](2026-12-01-fold5-fixes-01-valley.md) and the original Fold5 measurements summarized below. Use [Rooftop Gym](../levels/rooftop_gym/rooftop_parkour_gym.tscn) through Title and Atlas with the signed Android preset.
2. Capture cold load, two warmed fixed views, and a repeatable spawn-to-first-obstacle touch route. Use per-surface TimeStats for presentation and system trace or render profiler data for attribution. Record the available sources, scheduling and GPU evidence, renderer, refresh, scene transitions, and thermals.
3. Isolate the repeated long gaps and confirm their cause with a reversible comparison. Fix the responsible in-project behavior. If the trace shows a platform issue without an in-project fix, record the evidence and remaining blocker for review.
4. Rerun the fixed views and route with the same settings. Verify the course, touch actions, and pause and resume, run the regression suite, and record frame distributions and the remaining spike count.
5. Request checkpoint review with the evidence. On approval, commit and push this checkpoint and verify its remote commit.

## Review state

The user approved moving to this checkpoint after the Valley fix was pushed as `7755066` and approved the verified Rooftop checkpoint on 2026-12-01. The dedicated Rooftop commit on `origin/main` includes this record, the clear sky, the facial transition fix, and its regression check. The final profiling used command-line tools and in-engine test inputs. Diagnostic code stayed in an isolated checkout and preserved the phone app data.

## Cloudless Rooftop · 2026-12-01

The user deferred the skybox and asked to remove the clouds while tracing the hitch. The playable Rooftop sky becomes the authored clear atmosphere, using its existing mint and peach palette and sunward glow. The debug time-of-day preview retains the sun, moon and lighting controls. The offline panorama remains parked in the evidence folder for possible future cloud work. [Offline sky experiment](<C:/Users/count/Documents/chibi-fold5-rooftop-fix-evidence-20261201/sky-bake/README.md>)

- Compare the live cloud baseline against a cloudless atmosphere in the same isolated APK. Hold Sky radiance mode constant first. Compare another cloudless mode with static radiance if the long gaps persist. Keep the course, shadow and water settings, camera and touch inputs matched.
- Use the [Rooftop sky shader](../levels/rooftop_gym/shaders/rooftop_sky.gdshader), [celestial preview](../levels/rooftop_gym/shaders/rooftop_celestial_sky.gdshader), and the [scene generator](../tools/build_parkour_scenes.gd). Remove live sky marching, noise texture initialization, and cloud phase updates from the Rooftop entry and preview. Preserve the authoring source of the existing clouds for future reuse. No rendering plugin is needed.
- Record Fold5 GPU and CPU frame time where available, per-app presentation gaps, Vulkan queue submissions, a short touch route and images of the clear atmosphere. If the cloudless test retains the long gaps, isolate the submission burst with a further measured toggle. Regenerate only Rooftop, run the desktop and mobile menu flows and gameplay suite, and verify the signed build through Title and Atlas.

## Stock reproduction · 2026-12-01

Used the signed Valley-fix APK at `7755066` without instrumentation. Android reported 443 ms to activity display on cold process launch. After Atlas Play, the 7.3-second capture showed the loading transition and the 11.0-second capture showed the playable Gym. The unfolded 2176 × 1812 surface used Vulkan Forward Mobile and 60 Hz. Thermal status was 2, skin 42.9–43.0 °C, and stock app PSS was 1,329,346–1,331,416 kB at the warmed view. [Cold launch log](<C:/Users/count/Documents/chibi-fold5-rooftop-fix-evidence-20261201/device/rooftop-cold-process-start.txt>) · [Load samples](<C:/Users/count/Documents/chibi-fold5-rooftop-fix-evidence-20261201/device/rooftop-cold-load-timeline.txt>) · [Stock spawn](<C:/Users/count/Documents/chibi-fold5-rooftop-fix-evidence-20261201/device/04-rooftop-baseline-warm-view.png>)

Two stationary 20-second TimeStats deltas used the single advancing Chibi BLAST layer. The current standalone Rooftop route reproduced the long intervals previously seen after visiting Valley in the same process. The long intervals are SurfaceFlinger histogram bins. [Stock frame data](<C:/Users/count/Documents/chibi-fold5-rooftop-fix-evidence-20261201/analysis/stock-frame-pacing.json>)

| Stock run | Frames | Presented FPS | P95 (ms) | P99 (ms) | Intervals ≥50 ms | Largest bin (ms) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 977 | 48.82 | 33 | 33 | 6 | 450 |
| 2 | 1,073 | 53.62 | 16 | 33 | 7 | 400 |

## Timing trace · 2026-12-01

The stationary stock Perfetto capture's `android.surfaceflinger.frame` tracks exposed exact timestamps for the same Chibi BLAST SurfaceView. Six presentation gaps lasted 291.6–341.6 ms. Each had 264–271 Vulkan queue submits on Chibi's VkThread and only one to three `QueuePresentKHR` calls. The thread spent 167–208 ms scheduled on CPU during each gap. The observed per-buffer APP, GPU-fence and SurfaceFlinger phases overlapping these gaps individually peaked around 22 ms. The trace narrows the investigation to a burst of submissions before presentation. Live and cloudless testing will check whether the burst depends on clouds or sky processing. [Stock trace](<C:/Users/count/Documents/chibi-fold5-rooftop-fix-evidence-20261201/device/rooftop-live-baseline.perfetto-trace>) · [Exact presentation gaps](<C:/Users/count/Documents/chibi-fold5-rooftop-fix-evidence-20261201/analysis/live-baseline-present-gaps.txt>) · [Vulkan events during gaps](<C:/Users/count/Documents/chibi-fold5-rooftop-fix-evidence-20261201/analysis/baseline-stall-vulkan-trace-counts.txt>)

The stock touch route moved toward the first pink obstacle with two forward swipes and issued Jump. The screenshots show the input reached the expected course segment. [Route inputs](<C:/Users/count/Documents/chibi-fold5-rooftop-fix-evidence-20261201/device/rooftop-baseline-touch-route.txt>) · [Jump capture](<C:/Users/count/Documents/chibi-fold5-rooftop-fix-evidence-20261201/device/09-rooftop-baseline-route-jump500ms.png>)

## Cloudless implementation and host verification · 2026-12-01

The authored sky uses its clear atmosphere in a single sky pass and caches the static radiance with Quality mode. The scene and Rooftop-only generator no longer initialize the volumetric texture. The controller no longer updates cloud phase on every frame. The debug preview keeps the sun, moon, and lighting controls and restores the authored sky process mode when reset.

- `tests/run_tests.gd` passed all 397 checks. The desktop and simulated landscape-touch menu checks passed Title → Atlas → Rooftop → pause and resume. The runs still emitted the existing pose, focus and scarf-preview messages. [Gameplay log](<C:/Users/count/Documents/chibi-fold5-rooftop-fix-evidence-20261201/host/cloudless-production-final-gameplay.log>) · [Desktop menu log](<C:/Users/count/Documents/chibi-fold5-rooftop-fix-evidence-20261201/host/cloudless-production-final-menu-desktop.log>) · [Landscape touch menu log](<C:/Users/count/Documents/chibi-fold5-rooftop-fix-evidence-20261201/host/cloudless-production-final-menu-landscape-touch.log>)
- Windows Vulkan Forward Mobile at 1280 × 720 rendered the clear default sky through the normal Title and Atlas route. Noon, Dusk, and Night changed lighting, and Default restored it. The dusk sun disc was visible and the chosen night view left the moon disc unconfirmed.
- The final cloudless production APK uses Godot 4.7.2, `arm64-v8a`, and verified v2/v3 signatures. The debug celestial discs affect the visible sky while the cubemap uses only the atmosphere, as before. SHA-256 `3811D93EDDA18E90770758617102B8BDC898C36F1A008ED9E03CB70A33A4D097`. [Production APK](<C:/Users/count/Documents/chibi-fold5-rooftop-fix-evidence-20261201/host/Chibi-rooftop-cloudless.apk>) · [Android export log](<C:/Users/count/Documents/chibi-fold5-rooftop-fix-evidence-20261201/host/cloudless-production-final-export.log>)

## Live and cloudless Fold5 comparison · 2026-12-01

Used the same signed diagnostic APK, 2176 × 1812 Forward Mobile Vulkan at 60 Hz, and two 20-second stationary spawn windows per mode. This comparison holds Sky radiance mode at Realtime and changes the visible sky shader. Presentation totals and histogram bins come from the Chibi SurfaceView. GPU ranges are medians from fully contained five-second viewport measurement windows. [Parsed comparison and engine stalls](<C:/Users/count/Documents/chibi-fold5-rooftop-fix-evidence-20261201/analysis/sky-ab-summary.json>)

| Mode | Run | Presented FPS | Present P95 (ms bin) | Present P99 (ms bin) | Intervals ≥50 ms | Largest bin (ms) | Window GPU medians (ms) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Live clouds | 1 | 43.94 | 33 | 33 | 6 | 350 | 16.8–19.2 |
| Live clouds | 2 | 47.54 | 33 | 33 | 6 | 450 | 14.1–16.8 |
| Clear sky | 1 | 53.81 | 16 | 33 | 6 | 400 | 12.2–14.5 |
| Clear sky | 2 | 53.81 | 16 | 33 | 6 | 400 | 14.5 |

The clear sky improved typical frame pacing and reduced measured viewport GPU time. The six long gaps persisted in every window. Godot's post-draw callbacks recorded 307–396 ms stalls in the cloudless windows with no shader pipeline compilation increases during those stalls. Thermal status was 2, with skin temperature near 43 °C. A separate 20-second cloudless Perfetto capture recorded seven 308–425 ms display gaps, each with 255–267 Vulkan queue submits. The same paired pattern persisted, with 925–975 ms between gaps within each pair. [Live diagnostic trace](<C:/Users/count/Documents/chibi-fold5-rooftop-fix-evidence-20261201/device/rooftop-live-probe.perfetto-trace>) · [Cloudless trace](<C:/Users/count/Documents/chibi-fold5-rooftop-fix-evidence-20261201/device/rooftop-cloudless-probe.perfetto-trace>) · [Cloudless queue submits](<C:/Users/count/Documents/chibi-fold5-rooftop-fix-evidence-20261201/analysis/cloudless-probe-hitch-submissions.txt>) · [Cloudless scene capture](<C:/Users/count/Documents/chibi-fold5-rooftop-fix-evidence-20261201/device/cloudless-load-20.png>)

## Facial transition investigation · 2026-12-01

At stationary Rooftop spawn, Chibi's idle cue timer repeats every 6 simulated seconds. Hmm requests the same Gentle Neutral expression already shown at idle. Giggle requests Delighted at 4.15 simulated seconds and returns to Gentle Neutral after 0.75 seconds. The observed hitch pairs repeat about 6.4 wall-clock seconds apart with roughly 0.94 seconds between gaps within each pair. Facial transitions rebuild meshes on the physics path, reading their vertex and blend-shape arrays. In Godot 4.7.2, Forward Mobile's mesh storage uses synchronous GPU buffer reads for those arrays. [Idle cue timer](../features/runner/vfx/chibi_juice.gd) · [Rooftop reactions](../levels/rooftop_gym/scripts/rooftop_reactions.gd) · [Facial mesh transition](../features/runner/expressions/scripts/expression_face.gd) · [Godot mesh storage](https://github.com/godotengine/godot/blob/4.7.2-stable/servers/rendering/renderer_rd/storage_rd/mesh_storage.cpp) · [Godot RenderingDevice](https://github.com/godotengine/godot/blob/4.7.2-stable/servers/rendering/rendering_device.cpp)

The isolated expression probe measures both sides of each automatic face change on the same engine clock as the frame intervals. Both runs use the clear sky in Quality mode. One run plays the usual face transition, and the other keeps Gentle Neutral during Giggle while leaving the cue timer and audio active. The diagnostic launches through the Title scene and Atlas loader from code. The headless smoke run exercised both settings and logged Giggle in each. [Normal headless probe](<C:/Users/count/Documents/chibi-fold5-rooftop-fix-evidence-20261201/host/expression-probe-auto-launch-headless.log>) · [Held-face headless probe](<C:/Users/count/Documents/chibi-fold5-rooftop-fix-evidence-20261201/host/expression-probe-auto-launch-suppressed-headless.log>)

The first Fold5 run captured all six mesh rebuilds inside the six late frame callbacks in its 20-second window. Three were Gentle Neutral → Delighted and three were Delighted → Gentle Neutral. A rebuild took 179–321 ms of a 188–332 ms frame interval and accounted for about 96% of each gap. [Timed transition overlap](<C:/Users/count/Documents/chibi-fold5-rooftop-fix-evidence-20261201/analysis/expression-A-correlated.json>) · [Raw Fold5 log](<C:/Users/count/Documents/chibi-fold5-rooftop-fix-evidence-20261201/device/expression-A-app-logcat.txt>)

The second run changed one setting in the same signed APK. It held the idle face steady during Giggle, and all three Giggle cues still fired in the 20-second window. The app recorded zero facial transitions and zero frame callback intervals of 50 ms or longer. Both runs used the Godot `RenderingServer.frame_post_draw` clock, so the result establishes the cause of the recurring app stalls. [Held-face analysis](<C:/Users/count/Documents/chibi-fold5-rooftop-fix-evidence-20261201/analysis/expression-B-correlated.json>) · [Raw Fold5 log](<C:/Users/count/Documents/chibi-fold5-rooftop-fix-evidence-20261201/device/expression-B-app-logcat.txt>)

The production build keeps the current facial behavior. The next proposed change is to prepare and reuse the stable face blends during loading and avoid synchronous mesh reads in live transitions. The full checkpoint remains open for the user's review and any approved facial transition work.

## Final Fold5 deployment · 2026-12-01

Removed the temporary probe configuration and installed the signed cloudless APK over the same package, preserving app data. Android resumed the normal Chibi launch activity and Godot reported Vulkan Forward Mobile on the Adreno 740. The launch log had no shader, script or fatal startup error. The phone was left at Title without a final on-device touch route. The cloudless diagnostic had previously reached the default Rooftop spawn on the Fold5, and the final host menu checks exercised Rooftop and pause/resume. [Install metadata](<C:/Users/count/Documents/chibi-fold5-rooftop-fix-evidence-20261201/device/production-cloudless-install-metadata.txt>) · [Title verification](<C:/Users/count/Documents/chibi-fold5-rooftop-fix-evidence-20261201/device/production-cloudless-title-verification.txt>) · [Title launch log](<C:/Users/count/Documents/chibi-fold5-rooftop-fix-evidence-20261201/device/production-cloudless-title-app-logcat.txt>)

## Facial mesh preparation implementation · 2026-12-01

Rooftop's loading hook now pins six pose endpoints, prepares the existing fall face morphs plus the settled-idle-to-gasp morph, and builds the three stable idle blends. Each prepared idle blend carries its mouth and brow meshes and any two-phase mouth geometry. The mouth-only rig prepares the same idle transitions for its overlay. The runner retains CPU-side surface geometry from the input rig and each generated mesh, so another pose can interrupt a blend from the currently visible geometry without a synchronous GPU readback. The generated mesh owns its CPU arrays, and the runner releases the prepared transition resources when its face is released. [Face rendering](../features/runner/expressions/scripts/expression_face.gd) · [Loading hook](../features/runner/expressions/scripts/expression_director.gd)

The focused regression verifies the meshes are prepared before the first giggle, reuses the same face, mouth and brow meshes in both idle directions, and compares halfway eye geometry before and after an interruption. Before the fix the new reuse assertions failed. The fixed Rooftop, manual-expression, interruption and wardrobe checks passed, along with both normal Title and Atlas menu routes. [Baseline reuse regression](<C:/Users/count/Documents/chibi-fold5-face-fix-evidence-20261201/host/baseline-rooftop-reactions.log>) · [Fixed Rooftop regression](<C:/Users/count/Documents/chibi-fold5-face-fix-evidence-20261201/host/rooftop-reactions.log>) · [Interruption regression](<C:/Users/count/Documents/chibi-fold5-face-fix-evidence-20261201/host/expression-interruptions.log>)

Exported the signed cloudless and face-fixed APK in an isolated checkout at `7755066` plus the scoped local changes. This keeps the prior Android display settings for the comparison while preserving the independent responsive-layout work in the shared workspace. Signature schemes v2/v3 were verified. APK SHA-256 `730E70512A70873F64F920D2E8160EA60231A8C70B2FC8CBBD4B58BB1D879B28`. [APK](<C:/Users/count/Documents/chibi-fold5-face-fix-evidence-20261201/host/Chibi-fold5-face-fixed.apk>) · [Exported source diff](<C:/Users/count/Documents/chibi-fold5-face-fix-evidence-20261201/host/production-scope.diff>)

## Facial transition Fold5 rerun · 2026-12-01

The fresh pre-fix control and two fixed windows used the default Rooftop spawn, clear sky with Quality radiance, and an active giggle expression. The unfolded Galaxy Z Fold5 ran Android 17, Godot 4.7.2 Forward Mobile Vulkan on Adreno 740, and a 2176 × 1812 app surface at 60 Hz. The fixed diagnostic APK used the exact production face code with timing markers in its isolated director. Its SHA-256 was `B5039166447A9677BC91C4217F3EB7FB9A673FAF995BD20CC39C5C3B7387C1D8`. [SurfaceFlinger results](<C:/Users/count/Documents/chibi-fold5-face-fix-evidence-20261201/analysis/surface-stats.json>) · [Godot timings](<C:/Users/count/Documents/chibi-fold5-face-fix-evidence-20261201/analysis/engine-stats.json>)

| 20-second spawn view | Presented FPS | Present P95 (ms bin) | Present P99 (ms bin) | Present intervals ≥50 ms | Largest present bin (ms) |
| --- | ---: | ---: | ---: | ---: | ---: |
| Pre-fix control | 43.02 | 33 | 33 | 6 | 300 |
| Fixed, run 1 | 43.27 | 33 | 33 | 0 | 33 |
| Fixed, run 2 | 39.24 | 33 | 33 | 0 | 33 |

The fixed windows each logged three giggle cues and six real mesh transitions. The director spent 1.26–3.59 ms on each fixed transition, compared with 229–257 ms in the pre-fix window. Both fixed windows recorded zero app post-draw intervals of 50 ms or longer. Viewport GPU median remained 19.3 ms in fully contained five-second windows. Android thermal status was 0 in the control and 1 in the fixed runs. The loading-time preparation step, including runner face setup, took 0.899 s. The single launch to the probe start measured 3.90 s for the control and 3.73 s for the fixed build. These are timings for the measured launches.

An independent Perfetto run at the same fixed spawn captured 838 Chibi SurfaceView presentation intervals. It averaged 42.15 presented FPS with a maximum gap of 33.336 ms and zero gaps of 50 ms or longer. App PSS after the TimeStats windows was about 1.27 GB in the control and 1.29 GB in the fixed build, including graphics allocations. [Perfetto trace](<C:/Users/count/Documents/chibi-fold5-face-fix-evidence-20261201/device/optimized-prebuild.perfetto-trace>) · [Exact presentation timestamps summary](<C:/Users/count/Documents/chibi-fold5-face-fix-evidence-20261201/analysis/optimized-perfetto-present-summary.txt>)

The one-time unposed-to-neutral fallback took 78 ms near scene entry in the fixed probe, down from 242 ms in its control launch. This initial fallback uses CPU data and ran before the timed gameplay windows. [Fixed startup and frame log](<C:/Users/count/Documents/chibi-fold5-face-fix-evidence-20261201/device/optimized-prebuild-run1-app-logcat.txt>) · [Control log](<C:/Users/count/Documents/chibi-fold5-face-fix-evidence-20261201/device/pre-fix-control-run1-app-logcat.txt>)

`tests/run_tests.gd` passed 397 of 397. Manual expressions, expression interruptions, Rooftop reactions and wardrobe checks passed. Desktop and landscape-touch menu tests both passed. The gameplay, menu, and wardrobe logs contain engine warnings about pose math, focus, the scarf preview, or cleanup. [Game regression](<C:/Users/count/Documents/chibi-fold5-face-fix-evidence-20261201/host/gameplay.log>) · [Desktop menu flow](<C:/Users/count/Documents/chibi-fold5-face-fix-evidence-20261201/host/menu-desktop.log>) · [Landscape touch menu flow](<C:/Users/count/Documents/chibi-fold5-face-fix-evidence-20261201/host/menu-landscape-touch.log>)

## Fold5 level and movement checks · 2026-12-01

The route probe loaded each scene through the normal Title and Atlas flow, then set movement and jump through `ChibiInput` inside Godot. At the Rooftop spawn it held position for 20 seconds. Over the 12-second route Chibi moved 30.55 m and took off five times, ending grounded. This was a game-code input check. Landscape touch events were covered by the separate host menu simulation. [Rooftop route log](<C:/Users/count/Documents/chibi-fold5-face-fix-evidence-20261201/device/route-rooftop-app-logcat.txt>)

First Steps Valley loaded into its default spawn on the same Forward Mobile Vulkan device. Its 20-second stationary SurfaceFlinger sample averaged 13.49 presented FPS with P95/P99 bins of 86 ms. All 270 presented intervals fell in the 66 or 86 ms bins. This is steady low throughput in a separate scene. [Fold5 presentation data](<C:/Users/count/Documents/chibi-fold5-face-fix-evidence-20261201/analysis/surface-stats.json>) · [Valley launch log](<C:/Users/count/Documents/chibi-fold5-face-fix-evidence-20261201/device/route-first-steps-launch-logcat.txt>)

The First Steps route moved 85.96 m in 12.01 s, recorded seven takeoffs, and ended grounded. Neither route log showed a Vulkan shader or pipeline failure. [Valley route log](<C:/Users/count/Documents/chibi-fold5-face-fix-evidence-20261201/device/route-first-steps-app-logcat.txt>)

Removed the temporary test configuration, installed the signed uninstrumented face-fixed APK with app data preserved, and launched the normal Godot entry point. The Fold5 resumed Chibi at Title and reported Vulkan Forward Mobile on Adreno 740. The benchmark and deployment used command-line tools and in-engine test inputs. The user approved the checkpoint after verification. [Final deployment metadata](<C:/Users/count/Documents/chibi-fold5-face-fix-evidence-20261201/device/final-production-metadata.txt>) · [Final launch log](<C:/Users/count/Documents/chibi-fold5-face-fix-evidence-20261201/device/final-production-app-logcat.txt>)
