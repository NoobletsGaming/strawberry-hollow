# Rooftop jump dust warmup · 2026-12-01

**Closure · 2026-12-04.** The user accepted the S11 Ultra verification.

## Player intent

The first jump after entering Rooftop Gym plays the existing dust puff and responds like a repeat jump. The Atlas clouds conceal the warmup, then reveal the normal spawn and controls.

## Baseline and starting files

On the Galaxy Tab S11 Ultra the first takeoff had a 133–150 ms presentation gap with dust enabled, including 150 ms with the body rig frozen. Both dust-disabled runs peaked near 33 ms during takeoff. First-jump rendering pipeline counts increased with dust enabled. The comparison used Godot 4.7.2, Vulkan Forward Mobile, and a 2960 × 1848 app surface at 120 Hz. [Standing-jump isolation record](2026-12-01-tab-s11-ultra-rooftop-hitch-isolation.md#controlled-standing-jumps--2026-12-01)

- [ChibiJuice](../features/runner/vfx/chibi_juice.gd#L140) spawns the existing [DustPuff scene](../features/runner/vfx/dust_puff.tscn). [OneShotParticles](../features/runner/vfx/one_shot_particles.gd) starts emission as the instance enters the tree and frees it when emission finishes.
- [RooftopGymController](../levels/rooftop_gym/scripts/rooftop_gym_controller.gd#L41) has access to the runner and its effect scene. The [Atlas reveal owner](../ui/menu/scripts/main_menu.gd#L12) already holds the loading cover across the scene change and waits for the first rendered frame. [GameSettings](../settings/game_settings.gd#L431) defers reapplying scene graphics settings on scene change.
- The built-in renderer and existing Android Perfetto harness provide the necessary warmup and measurement paths. [Godot 4.7 pipeline compilation guidance](https://docs.godotengine.org/en/4.7/tutorials/performance/pipeline_compilations.html)

## Planned change

1. Give Rooftop a covered-load preparation hook for Android Vulkan Forward Mobile. Have the Atlas reveal owner call it after the first incoming rendered frame, once the gameplay camera is active and the saved graphics quality is applied. Keep the hook optional for other destinations and use the existing headless reveal path.
2. Reuse the jump's DustPuff scene and shared spawn logic to emit one real burst in the normal gameplay viewport, at an unobstructed point inside the spawn camera's view. Keep the cloud cover closed while the live particles pass through rendering. Start with one additional post-draw boundary after emission and increase the bounded frame wait if the trace shows that the dust draw did not occur. Remove the warmup instance before reveal so it cannot appear as the clouds part. Handle scene exit or missing render frames with the same bounded cleanup path. [Godot RenderingServer](https://docs.godotengine.org/en/4.7/classes/class_renderingserver.html#signals)
3. Arm a temporary Rooftop input guard as the scene enters under the Atlas cover, before the first hidden draw. The clouds ignore input and the runner polls actions directly. Guard both polled actions and HUD input, clear buffered taps made during cover, and restore control after warmup cleanup. Preserve the existing in-game dust scene, jump, landing, facial animation, and audio. [Runner input](../features/runner/movement/chibi_input.gd#L146) · [Cloud layer](../ui/menu/atlas/atlas_cloud_transition.gd#L43)

## S11 Ultra verification

1. Export a signed Android test APK with a diagnostic-only switch for the warmup. Keep the effect and animations active with the switch in either position. On the S11 Ultra, start at Rooftop's default spawn through Title → Atlas. Match the graphics preset, resolution, refresh rate, camera, and thermal range across at least three interleaved fresh-process launches per condition. Reuse the existing standing-jump probe with its six-second settled control and second jump in the same session. Record the cache state separately from the fresh process. Verify a cold-cache case if an isolated cache can be controlled with saves preserved. Treat the performance comparison as inconclusive if the disabled control stops reproducing the original hitch.
2. Capture Perfetto Chibi SurfaceView presentation intervals and marks for dust warmup, cloud reveal, first request, takeoff, and landing. Record Godot's surface and draw pipeline-counter deltas, the worst covered-load gap, and Atlas Play to visible control time. Compare the worst interval in the first 250 ms after the request and report later landing gaps on their own.
3. Confirm a real player can jump as soon as controls are available, then return to Title and reload Rooftop. Capture the first real jump in a separate visual pass and compare dust shape, position, timing, and lifetime. Check the entire reveal for a stray burst and use a normal signed build for the final Atlas and touch check.
4. Run the existing Godot gameplay suite and desktop and simulated-touch menu flow. Check successful launch, the cloud and reveal-owner cleanup, return to Title, and replay. Record added load time, renderer and platform settings, APK identity, raw traces, and matched captures.

## Acceptance

- Every candidate trial preserves takeoff and landing. No presentation interval reaches 50 ms in the first 250 ms across the three candidate trials, with approximately 33 ms as the reference to match.
- The trace shows dust pipeline work under the cover. No dust-related surface or draw compilations recur at first takeoff. The first playable jump shows the authored puff, and no warmup puff appears during reveal.
- Measure the loading cost and aim to add no more than roughly 250 ms to median Atlas Play-to-control time on the tablet. Report the actual trade-off for review.

## Review state

Planning only. The user requested a Luna Max review and the proposed verification. Implementation and tablet runs await plan approval.

## 2026-12-04 · User-accepted closure

The covered warmup shipped in `0ad8d5c`. In the six-process S11 Ultra comparison, first-jump worst frame intervals were 16.77–16.90 ms with warmup and 147.71–162.63 ms when skipped. The median load cost was about 0.26 seconds. The user waived the Fold5 first-jump follow-up. [Comparison results](https://github.com/countnoobula/chibis-playground/blob/584f281451ffe3c970cb56ead4f2e3baf0cb3d79/changelog/2026-12-02-tired-traveller-05-startup-performance-exports.md#2026-12-02--s11-matched-jump-comparison)
