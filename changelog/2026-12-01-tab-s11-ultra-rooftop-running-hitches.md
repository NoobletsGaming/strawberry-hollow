# Galaxy Tab S11 Ultra Rooftop running hitches · 2026-12-01

## Player intent

The player can run and steer around Rooftop Gym on touch without the intermittent pauses they reported on the S11 Ultra.

## Existing evidence

The jump-dust checkpoint covers the confirmed first-takeoff hitch. The earlier no-jump diagnostic used a 700 ms straight run from spawn and peaked at 41.67 ms in two runs. The longer run-and-jump traces had later gaps in both runs, with incomplete attribution. The new report calls for a sustained route without jump input. [Short run isolation](2026-12-01-tab-s11-ultra-rooftop-hitch-isolation.md#signed-gameplay-build--2026-12-01) · [Longer route traces](2026-12-01-tab-s11-ultra-mali-verification.md#rooftop-gym) · [Jump-dust warmup plan](2026-12-01-rooftop-jump-dust-warmup.md)

## Diagnostic approach

1. Use the normal signed Android build and enter Rooftop through Title and Atlas. Record a 45–60 second grounded route with straight running and repeatable turns. Choose dry route segments that avoid drops, vaults, obstacles that can force airborne movement, and jump input. Repeat the same route cold and again in the same warmed session. Record a stationary view and use a camera-only turn at the same spot if slowdown clusters around corners or newly visible geometry.
2. Use the existing Perfetto SurfaceView analysis to count presentation gaps of at least 50 ms, record the worst interval and tail pacing, and map the gaps to player actions and locations. Verify Chibi remains grounded and record the app build, settings, temperature, 2960 × 1848 landscape surface and observed refresh rate. Keep screenshots and recording out of timed runs.
3. If gaps recur, add diagnostic timings around the events near the gaps. Start with gait changes, foot contacts and footprint publishing, expression transitions, and rendering pipeline activity. Compare CPU scheduling and buffer timing with the capture. If a subsystem remains a candidate, test one diagnostic toggle at a time against the same route before proposing a fix.

## S11 Ultra result · 2026-12-01

On the Galaxy Tab S11 Ultra (SM-X936B, Android 16, Mali-G925-Immortalis MC12), I used a signed diagnostic build from Fold5 checkpoint 2 with Godot 4.7.2 Forward Mobile and Vulkan 1.3.278. Both runs entered Rooftop through Title and Atlas, settled for seven seconds, then followed the same 45-second route through normal game input. The landscape game surface was 2960 × 1848 at 120 Hz, with High graphics, 1.0 render scale, and 2× MSAA. Android thermal status stayed at 2. The skin sensor read 40.3–41.7 °C across the captures. The measurements use the Chibi SurfaceView's presentation times from Perfetto. Function wall-clock timings and Godot pipeline counters follow the [Godot performance skill](https://github.com/thedivergentai/Game-Dev-Agentic-Skills/blob/db004d74c40686ca2f7a35fe067b119a9cda593e/skills/godot-performance-optimization/SKILL.md).

| Automatic Rooftop expressions | Route | Foot contacts | Present rate | P99 gap | Worst gap | Gaps ≥50 ms |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| Enabled | 6 laps, 244.28 m | 162 | 77.79 FPS | 33.35 ms | 83.37 ms | 19 |
| Disabled in the probe | 6 laps, 244.08 m | 164 | 80.43 FPS | 16.79 ms | 16.96 ms | 0 |

Both runs had zero airborne physics ticks. The probe disabled only Rooftop's automatic reaction processing in the comparison run. Running, body animation and foot contacts continued. Each of the 19 gaps ≥50 ms in the enabled run overlapped a face transition call that took at least 10 ms. Nine overlapped calls that interrupted an active facial blend. The largest gap began 2.61 seconds into the route as the face blended from neutral to Bright Smile. The expression call took 81.94 ms out of an 83.37 ms presentation gap. Pipeline counters stayed flat through multiple later hitches while the transition calls remained slow. The first route tried earlier that day caught 83.3 ms gaps from the same Bright Smile entry in two runs and a 25.0 ms maximum in the matched comparison. That route stopped against a step, so the corrected six-lap pair provides the sustained comparison.

The grounded Sprint reaction requests Bright Smile when flow passes its threshold. At checkpoint 2, the shared face code used pose 0 for a cleared face, and the Rooftop prebuild omitted Bright Smile (pose 3). A stable request without a prepared bundle built transition geometry during play. An interrupted request began from the face on screen and bypassed the prepared endpoint lookup, even for a pair with a prepared bundle. Both paths accounted for measured hitches. [Sprint reaction](../levels/rooftop_gym/scripts/rooftop_reactions.gd#L192) · [Shared face blend](../features/runner/expressions/scripts/expression_face.gd)

The revised route has one fresh-launch capture per variant. Both captures also had a separate 350–363 ms presentation gap during the pre-route settle period. That interval is outside the running comparison and remains unattributed. Perfetto reported one failed Android log record per capture, and both route markers and the face records used for the comparison were present. After capturing, I restored and launched the signed gameplay APK, matched the installed APK hash, and confirmed the temporary probe configuration was removed. [Evidence folder](/C:/Users/count/Documents/chibi-tab-s11-ultra-evidence-20261201/running) · [Automatic expressions enabled](/C:/Users/count/Documents/chibi-tab-s11-ultra-evidence-20261201/running/loop-normal-1-presentation.txt) · [Automatic expressions disabled](/C:/Users/count/Documents/chibi-tab-s11-ultra-evidence-20261201/running/loop-faces-off-1-presentation.txt) · [Trace overlap count](/C:/Users/count/Documents/chibi-tab-s11-ultra-evidence-20261201/running/loop-normal-1-face-overlap.txt)

## Proposed fix and acceptance

- [x] Bake common stable face transition meshes into a shared exported resource, covering neutral ↔ Bright Smile, neutral ↔ gentle neutral, and the Rooftop giggle. Load the same asset in both Rooftop and First Steps Valley and record its size and preparation cost.
- [x] Implement an interrupted-blend path that starts from the expression already visible on screen. Reuse the same meshes when a request returns to an endpoint or switches between explicit Neutral and the cleared face. Preserve face, mouth, brows, and eye motion. Check transitions midway through a blend and from a settled pose.
- [x] On a signed S11 Ultra export with automatic reactions enabled, repeat the grounded loop after a fresh launch and again in the warmed process. Record renderer, graphics, display, thermal conditions, worst and tail presentation gaps, and timed face calls. Require zero expression-related gaps ≥50 ms in both runs and verify the sprint route still requests Bright Smile and clears it.
- [x] Exercise the shared face assets from both Atlas destinations in a signed export, including a first expression request, an interrupted request, and a repeat with the alternate face presentation. Check the Rooftop giggle and record the export, device, and Windows visual comparison for review.

## Implementation and Windows verification · 2026-12-01

The user approved implementation and requested the S11 Ultra retest. The shared binary resource contains four pose endpoints and six directed blends per presentation. Rooftop prepares the shared meshes through its reaction setup, and Valley does so when its controller binds the runner. A reversal follows the same face and mouth geometry back to an endpoint. The two-phase mouth blend runs back through the same close/open meshes. Requests for an unbaked pair or a different geometric target in an active blend use the existing dynamic path. The original compatible face and mouth-only variants use shared data, with per-runner fallback for other full-face mesh sources. [Face runtime](../features/runner/expressions/scripts/expression_face.gd) · [Valley setup](../levels/first_steps/scripts/first_steps_valley_controller.gd) · [Shared resource](../features/runner/expressions/face/baked_transitions.res)

Regenerate with Godot 4.7.2 from the project root. The baker rebuilds from the source geometry, strips duplicate CPU mesh data before saving, and validates the reloaded surface arrays. Two bakes matched by SHA-256. The resource is 43,497,067 bytes and took about 97 ms to reload during the Windows bake check. The signed Android game APK grew from 298,717,674 to 342,217,544 bytes. [Baker](../tools/expressions/expression_transition_baker.gd) · [APK resource entries](/C:/Users/count/Documents/chibi-tab-s11-ultra-evidence-20261201/face-fix/Chibi-S11-Face-Fixed-face-entries.txt)

```powershell
godot --headless --path . --script res://tools/expressions/bake_face_transitions_cli.gd
```

The Windows gameplay suite passed all 397 checks. The expression, Rooftop, Valley, and wardrobe checks passed, as did the normal Title/Atlas flow using desktop and landscape touch. The updated regression verifies shared mesh reuse across levels, bright-smile interruptions, neutral/clear redirects, reversed mouth phases, and the mouth-only presentation on Jade and Shaun. Fixed-camera Windows Forward Mobile captures for Chibi and Jade matched the baseline pixel for pixel as Bright Smile starts and after it settles. The pixels immediately before and after interrupting its entry also matched in the fixed build. [Rooftop and Valley regression](../tests/test_rooftop_reactions.gd) · [Gameplay log](/C:/Users/count/Documents/chibi-tab-s11-ultra-evidence-20261201/face-fix/host-gameplay.log) · [Face comparisons](/C:/Users/count/Documents/chibi-tab-s11-ultra-evidence-20261201/face-fix/fixed-visuals)

## S11 Ultra verification · 2026-12-01

I tested a signed build based on `1cf3eab` with the shared face fix. The probe launched through Title and Atlas, kept automatic Rooftop expressions enabled, and ran the same five-waypoint 45-second loop twice with a seven-second idle settle before each window. It used the same S11 Ultra and Godot 4.7.2 Forward Mobile Vulkan 1.3.278, High graphics, 1.0 render scale, 2× MSAA, and the 2960 × 1848 landscape display at 120 Hz. The fresh pass began at the original spawn. The repeat stayed in the same process and began near the end of the prior circuit. Both completed six waypoint circuits with zero airborne physics ticks. The fresh counter printed five because the sixth circuit ended during its rest period and the next lap start had yet to increment it. Six separate circuit completion markers and the measured 244.26 m match the 244.28 m baseline; the warm pass covered 243.61 m. Thermal status was 0 with HAL skin readings of 33.2–38.3 °C, compared with status 2 and 40.3–41.7 °C at baseline.

| Rooftop route with expressions enabled | Present rate | P99 gap | Worst gap | Gaps ≥50 ms | First Bright Smile call |
| --- | ---: | ---: | ---: | ---: | ---: |
| Checkpoint 2 baseline | 77.79 FPS | 33.35 ms | 83.37 ms | 19 | 81.94 ms |
| Fixed, fresh launch | 80.67 FPS | 16.80 ms | 25.03 ms | 0 | 0.99 ms |
| Fixed, same-process repeat | 81.08 FPS | 16.79 ms | 25.03 ms | 0 | 2.33 ms |

The fixed runs timed 48 and 49 expression calls, respectively. The slowest were 2.311 ms and 2.329 ms. Each pass included 19 interruptions, with maxima of 0.197 ms and 0.251 ms. The idle lead-in also logged the usual gentle neutral → giggle → gentle neutral requests. A separate 383.33 ms gap remained in the fresh pre-route settle window. The preparation call took 847.60 ms in Rooftop, including its existing fall-face setup. [SurfaceView presentation times](/C:/Users/count/Documents/chibi-tab-s11-ultra-evidence-20261201/face-fix/probe/runs/expressions-on-2/surface-query.txt) · [Face call timings](/C:/Users/count/Documents/chibi-tab-s11-ultra-evidence-20261201/face-fix/probe/runs/expressions-on-2/face-overlap-query.txt) · [Finalized Perfetto trace](/C:/Users/count/Documents/chibi-tab-s11-ultra-evidence-20261201/face-fix/probe/runs/expressions-on-2/finalized-post-fix.perfetto-trace)

First Steps Valley launched from Atlas in a signed Android export and passed the baked Bright Smile, interruption, clear, and mesh reuse checks for both Chibi and Jade. Their one-time shared face preparation calls took 393.64 ms and 207.24 ms. The first face request in these smoke runs took 27.17 ms and 0.20 ms, respectively. I reinstalled and launched the signed fixed gameplay APK and confirmed the installed hash and removal of the diagnostic configuration. [Valley Chibi log](/C:/Users/count/Documents/chibi-tab-s11-ultra-evidence-20261201/face-fix/valley-smoke-chibi-logcat.txt) · [Valley Jade log](/C:/Users/count/Documents/chibi-tab-s11-ultra-evidence-20261201/face-fix/valley-smoke-jade-logcat.txt) · [Installed build verification](/C:/Users/count/Documents/chibi-tab-s11-ultra-evidence-20261201/face-fix/device-normal-build-verified.txt)

The user approved the verified face mesh checkpoint on 2026-12-01 and authorized the dedicated face fix commit on `origin/main`.
