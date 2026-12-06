# Galaxy Tab S11 Ultra Rooftop hitch isolation · 2026-12-01

**Closure · 2026-12-04.** The user accepted the S11 Ultra hitch investigation.

## Player intent

Chibi should start running and jump from standstill without a visible interruption on the Galaxy Tab S11 Ultra. The follow-up should establish which action reproduces the gap and what the timing says about its cause.

## Verification plan

1. Reuse the signed checkpoint 2 gameplay APK and the normal Title and Atlas entry. Start each trial at the same Rooftop spawn. Compare a short forward run without a jump with a jump from standstill. Repeat both, and repeat the standing jump in the same level session to identify first-use behavior.
2. Record Chibi's presentation intervals separately from the game surface's buffer and CPU scheduling evidence. Mark each action before injection and capture the observed starting view. Count intervals of at least 50 ms, document the largest interval, and align grabs and traces to the action window.
3. Inspect the body animation, impact effects and expression code. Compare regular standing jumps with body animation frozen and with dust disabled in separate trials of the same isolated diagnostics APK. Verify each takeoff and landing. Restore the signed gameplay APK after the instrumented runs.
4. Preserve the raw evidence and report confirmed findings separately from remaining hypotheses. Review the results with the user.

## Review state

The user requested the comparison with Luna Max subagents and reauthorized the tablet. The controlled diagnostic verified the first-use dust hitch and the signed gameplay build is restored. The result is ready for user review.

## Signed gameplay build · 2026-12-01

Four fresh Title → Atlas → Rooftop launches used checkpoint 2's uninstrumented signed APK at `1cf3eab`. The tablet used Vulkan Forward Mobile on ARM Mali-G925-Immortalis MC12 with a 2960 × 1848 landscape surface and 120 Hz display mode. The action order was run, jump, jump, run. Each run used a 700 ms movement input from the same starting view and no jump input. Each jump run used zero movement input and repeated the standing jump in the same session. Thermal status ranged from 0 to 2 across the four runs. [Capture script](<C:/Users/count/Documents/chibi-tab-s11-ultra-evidence-20261201/isolation/run-actions.ps1>) · [Presentation interval query](<C:/Users/count/Documents/chibi-tab-s11-ultra-evidence-20261201/isolation/action-presentation.sql>)

| Shot | Worst interval | Gaps ≥50 ms |
| --- | ---: | ---: |
| Run only, trial 1 | 41.67 ms | 0 |
| Run only, trial 2 | 41.67 ms | 0 |
| First standing jump, trial 1 | 150.00 ms | 1 |
| First standing jump, trial 2 | 141.66 ms | 2 |
| Second standing jump, trial 1 | 33.35 ms | 0 |
| Second standing jump, trial 2 | 25.01 ms | 0 |

The table uses Chibi's advancing SurfaceView and the first two seconds after each input marker. All four pre-action idle windows had zero gaps of at least 50 ms. The longest intervals began 52.75–55.70 ms after the standing jump marker. The next game buffer was first dequeued 116.83–122.62 ms into the gap, and the Vulkan thread slept for 102–111 ms. Godot worker activity and a thread named `mali-compiler` were visible in each gap. This places much of the lost time before the next app buffer entered the display queue. Scheduling and buffer events alone do not identify the exact worker task. [First jump trace](<C:/Users/count/Documents/chibi-tab-s11-ultra-evidence-20261201/isolation/jump-1.perfetto-trace>) · [Second jump trace](<C:/Users/count/Documents/chibi-tab-s11-ultra-evidence-20261201/isolation/jump-2.perfetto-trace>) · [Run-only sample](<C:/Users/count/Documents/chibi-tab-s11-ultra-evidence-20261201/isolation/run-2-action-presentation.csv>)

A standing takeoff starts a resident `JumpStart` animation, plays the preloaded jump sound, and instantiates a one-shot GPU dust effect. Face clearing can occur during the standing jump or a run out of idle. Dust is the jump-specific rendering change to isolate first. [Ground jump](../features/runner/movement/parkour_controller.gd#L811) · [Dust effect](../features/runner/vfx/dust_puff.tscn)

## Diagnostic APK preparation · 2026-12-01

Built a signed debuggable arm64 APK from the isolated Android export checkout. One config chooses full rig and effects, frozen body animation with effects, or full body animation with only dust disabled. It records each request, takeoff, landing, and pipeline counter snapshot. APK SHA-256 `014347A74EB8FE3C349866D5F4FE8D064C145E792EB9BB7B03484988BF9C4C5A`. Signature schemes v2 and v3 verified. [Diagnostic setup](<C:/Users/count/Documents/chibi-tab-s11-ultra-evidence-20261201/isolation/README-body-probe.txt>)

ADB initially lost authorization after the build restarted its daemon. The native Windows USB backend exposed the tablet again, and the user approved its USB debugging request. [Device variant harness](<C:/Users/count/Documents/chibi-tab-s11-ultra-evidence-20261201/isolation/run-animation-probe.ps1>)

## Controlled standing jumps · 2026-12-01

Five fresh Rooftop sessions used the same signed diagnostic APK and the default spawn. Each trial settled on the floor, warmed up for six seconds, then performed two standing jumps through ChibiInput. In the body-frozen trial, the probe verified that AnimationTree and all four runtime skeleton modifiers were inactive while physics and dust remained active. In the dust-disabled trials, the probe cleared only the dust-puff scene reference and kept the body rig active. The app recorded two takeoffs and landings for every trial. Android thermal status was 0 before and after each trial. [Exact probe source and config](<C:/Users/count/Documents/chibi-tab-s11-ultra-evidence-20261201/isolation/README-body-probe.txt>) · [Comparison evidence](<C:/Users/count/Documents/chibi-tab-s11-ultra-evidence-20261201/isolation/probe-comparison-summary.txt>)

| Trial | Worst first-takeoff presentation interval | Gaps ≥50 ms at first takeoff |
| --- | ---: | ---: |
| Normal body and dust, trial 1 | 133.342 ms | 1 |
| Body frozen, dust enabled | 149.993 ms | 1 |
| Body active, dust disabled, trial 1 | 33.337 ms | 0 |
| Body active, dust disabled, trial 2 | 33.366 ms | 0 |
| Normal body and dust, repeat | 149.986 ms | 1 |

The takeoff window is the first 250 ms after the in-engine request, using the game SurfaceView present timestamps. In all three dust-enabled trials the gap began about 15–16 ms after the request and overlapped takeoff. Godot added two surface, one draw, and one specialization pipeline compilations between the first request and landing with dust enabled. The corresponding counts stayed flat in both dust-disabled trials. The app traces establish the takeoff dust as the trigger for the 133–150 ms first-jump hitch on this device. One dust-disabled repeat had a separate 50.004 ms gap that began 667 ms after the request, just after landing. [Takeoff analysis query](<C:/Users/count/Documents/chibi-tab-s11-ultra-evidence-20261201/isolation/probe-takeoff-window.sql>) · [Body-frozen trace](<C:/Users/count/Documents/chibi-tab-s11-ultra-evidence-20261201/isolation/probe-body-frozen-1.perfetto-trace>) · [Dust-disabled repeat trace](<C:/Users/count/Documents/chibi-tab-s11-ultra-evidence-20261201/isolation/probe-no-dust-2.perfetto-trace>)

The diagnostic config was removed. The installed APK SHA-256 matched the signed checkpoint 2 gameplay build, and the game was reopened in Rooftop through Title and Atlas. [Restored APK hash](<C:/Users/count/Documents/chibi-tab-s11-ultra-evidence-20261201/isolation/production-restored-installed-hash.txt>) · [Restored Rooftop capture](<C:/Users/count/Documents/chibi-tab-s11-ultra-evidence-20261201/isolation/production-restored-rooftop.png>)

## 2026-12-04 · User-accepted closure

The standing-jump trials identified takeoff dust as the first-use hitch trigger on the S11 Ultra. The later warmup implementation and comparison show the improvement on the same tablet. [Dust warmup](2026-12-01-rooftop-jump-dust-warmup.md) · [Integrated results](https://github.com/countnoobula/chibis-playground/blob/584f281451ffe3c970cb56ead4f2e3baf0cb3d79/changelog/2026-12-02-tired-traveller-05-startup-performance-exports.md)
