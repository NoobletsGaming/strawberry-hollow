# Initial device and rendering cases · 1–2 December 2026

Each case observes a different part of Chibi's rendering path. Interpret shader and pipeline errors, Godot app callback intervals, mesh transition work, and Android presentation statistics in the context of the recorded hardware and measurement clock. The [desktop and mobile verification guide](../references/desktop-mobile-verification.md) covers how to collect new measurements.

## First Steps Valley Terrain3D shader compatibility

### Test date

1 December 2026. The baseline reproduction, isolated shader variants, and Fold5 candidate route were run that day.

### Setup

Samsung Galaxy Z Fold5, unfolded in landscape at 2176 × 1812 and 60 Hz. The device ran Android 17 with Godot 4.7.2 and the Forward Mobile renderer on Vulkan. The GPU was Adreno 740. The record reports Vulkan 1.3.128 and leaves the Android Vulkan driver name and build unspecified. The route entered First Steps through Title → Atlas and used the same stabilized spawn view for the shader comparison.

### Control and candidate

The signed baseline APK at revision `34338c5` used the custom Terrain3D fragment changes for footprints and water caustics. A fresh process reproduced a missing ground surface with four shader-link failures and four Vulkan graphics-pipeline creation errors. The main diagnostic variants kept the same terrain data and projection and ran with the displacement buffer enabled. A separate variant switched the buffer off with both custom fragments enabled. The candidate kept Terrain3D's generated stock surface shader active for Android Adreno 740 with Vulkan Forward Mobile. The Valley setup and footsteps then skipped the terrain effects that require the custom terrain fragment path.

### Results

| Diagnostic surface variant | Pipeline errors | Observed terrain result |
| --- | ---: | --- |
| Stock surface shader | 0 | Authored paint and normal shading rendered |
| Footprints only | 3 | Rendered with severe patterned shading |
| Water caustics only | 3 | Rendered with severe patterned shading |
| Footprints and caustics | 4 | Ground failed to render |
| Footprints and caustics, displacement buffer off | 4 | Ground failed to render |

The installed candidate rendered the authored path, banks, rocks, and creek on the Fold5. The final route log reported zero Vulkan pipeline failures, shader-link failures, or fatal exceptions. This case measures render compatibility and correctness through shader and pipeline error counts plus rendered views. Frame-time and presentation samples are absent from this case.

### Limits

Coverage includes the Adreno 740 / Android Vulkan / Forward Mobile combination. Behavior on other Android GPUs and drivers remains unmeasured. Phone play verified the spawn, creek approach, and swim area beside the crossing log. The full dry-log traverse remains unverified. The capture shows mesh props and water together, leaving their caustic contributions unresolved.

### Pinned source

[Implementation and verification record at commit `77550665248cd192841471a2ec9e56625693d5f9`](https://github.com/countnoobula/chibis-playground/blob/77550665248cd192841471a2ec9e56625693d5f9/changelog/2026-12-01-fold5-fixes-01-valley.md).

## Rooftop Gym facial mesh transitions on Fold5

### Test date

1 December 2026. A pre-fix probe, a fixed-build rerun, and the matched presentation windows were collected that day.

### Setup

Unfolded Samsung Galaxy Z Fold5, Android 17, Godot 4.7.2, Forward Mobile on Vulkan, Adreno 740, and a 2176 × 1812 app surface at 60 Hz. The record reports Vulkan 1.3.128 and leaves the Android Vulkan driver name and build unspecified. The test held the runner at the default Rooftop spawn under the clear sky with Quality radiance and an active giggle expression. Each SurfaceFlinger window lasted 20 seconds. The fixed build used the production face code with timing markers.

### Control and candidate

The pre-fix control used the signed build based on Valley fix revision `7755066`, where automatic expressions rebuilt face meshes during play. The candidate prepared and reused stable transition meshes during loading while retaining the same visible expressions and cues. Face preparation, including runner face setup, took 0.899 seconds during load.

### Mesh work and Godot frame timing

An initial diagnostic captured six live mesh rebuilds. Main-thread transition work took 179–321 ms inside six `RenderingServer.frame_post_draw` intervals of 188–332 ms, accounting for about 96% of each observed gap. In the later production-code comparison, the instrumented transition path measured 229–257 ms before the fix and 1.26–3.59 ms after preparation. The elapsed marker duration covers mesh readback and rebuild work on the game thread. Forward Mobile can synchronously wait for GPU-backed mesh arrays during that path. The marker measures elapsed main-thread stall time, including any such wait. The candidate reused prepared CPU-side meshes during live transitions. Both fixed 20-second windows recorded zero Godot post-draw intervals of 50 ms or longer. The `frame_post_draw` values measure whole app callback intervals, and SurfaceFlinger records presentation timing separately.

### Android presentation timing

SurfaceFlinger measured the Chibi surface separately from the Godot markers.

| 20-second spawn view | Presented FPS | Present P95 / P99 bins | Intervals ≥50 ms | Largest present bin |
| --- | ---: | ---: | ---: | ---: |
| Pre-fix control | 43.02 | 33 / 33 ms | 6 | 300 ms |
| Fixed run 1 | 43.27 | 33 / 33 ms | 0 | 33 ms |
| Fixed run 2 | 39.24 | 33 / 33 ms | 0 | 33 ms |

The candidate windows recorded 39.24–43.27 presented FPS, compared with 43.02 FPS in the control. Both fixed windows removed the measured presentation intervals of 50 ms or longer while average throughput varied between runs. An independent fixed-view Perfetto sample recorded 42.15 presented FPS, a maximum gap of 33.336 ms, and zero gaps of 50 ms or longer. The Perfetto sample has no matched control trace. Thermal status was 0 for the control and 1 for the fixed windows. The viewport GPU median remained 19.3 ms in fully contained five-second windows.

### Limits

These were short stationary samples on one Fold5. They describe the measured stall behavior in those windows. Sustained or cross-device throughput remains unmeasured. The subsequent cool-and-sustained rebenchmark was closed using these results. Godot transition markers, `frame_post_draw` intervals, and SurfaceFlinger presentation data use distinct measurement paths. The 0.899-second preparation step moves setup work into scene loading and belongs in comparisons of user-visible latency.

### Pinned source

[Implementation and device measurements at commit `1cf3eab17a4f8587bd85e1c708e0055b4050ef7c`](https://github.com/countnoobula/chibis-playground/blob/1cf3eab17a4f8587bd85e1c708e0055b4050ef7c/changelog/2026-12-01-fold5-fixes-02-rooftop.md).

## Rooftop Gym eye-fade warmup on Windows

### Test date

2 December 2026, using fresh Godot caches for the controlled comparison. A separate integration smoke run was recorded on 1 December.

### Setup

Windows with Godot 4.7.2, Forward Mobile renderer, Vulkan 1.4.357, and an RTX 4070 Ti SUPER at 1920 × 1200. The record reports the Vulkan API version and leaves the vendor driver version unspecified. Each process used a separate empty Godot user directory and followed Title → Atlas → Rooftop in the simulated landscape-touch layout. This records the Windows UI flow using simulated touch controls.

### Control and candidate

Both builds used the face bake from `f577f20`. The control had no covered eye-fade warmup. The candidate rendered the prepared eye-fade transition twice in the game viewport while the Atlas clouds covered the scene, then released the temporary face before reveal.

### Results

“First giggle” is the worst Godot post-draw interval from the cue frame through the next 250 ms. This is the app callback interval. Separate CPU-time and display-presentation samples are absent from the case record.

| Windows run | First-giggle post-draw interval | Atlas Play to full reveal | Covered warmup draws |
| --- | ---: | ---: | ---: |
| Control 1 | 74.725 ms | 1,987 ms | 0 |
| Control 2 | 74.710 ms | 2,021 ms | 0 |
| Warmup 1 | 19.986 ms | 2,289 ms | 2 |
| Warmup 2 | 18.817 ms | 2,290 ms | 2 |

The first visible giggle reached the authored closed-eye pose and kept its original sound in all runs. Warmup reduced the observed first-cue post-draw interval in both Windows runs and added about 0.29 seconds before reveal. Pipeline counters reached 58/15/28 for Surface/Draw/Specialization by reveal, then advanced to 60/16/29 at the visible cue. Some pipeline work remained at first use.

### Limits

This comparison reports Godot post-draw timing and pipeline-counter deltas. Display presentation pacing remains unmeasured. The result applies to the recorded Windows renderer, GPU, and cache setup. Android comparison remains unmeasured because the S11 Ultra was disconnected. The source record leaves the Windows refresh rate and VSync settings unspecified.

### Pinned source

[Warmup implementation and fresh-cache comparison at commit `c566a1f75412f846712276f0f654072fb22fcf87`](https://github.com/countnoobula/chibis-playground/blob/c566a1f75412f846712276f0f654072fb22fcf87/changelog/2026-12-01-rooftop-giggle-eye-fade-warmup.md).
