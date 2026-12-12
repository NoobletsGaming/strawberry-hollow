# Character framework replay baseline

[Checkpoint 1 of #125](https://github.com/NoobletsGaming/strawberry-hollow/issues/126) uses the owner-selected [cda4c6c](https://github.com/NoobletsGaming/strawberry-hollow/commit/cda4c6c0286a6068181b6d2441a07abe8dbae69f). Apply the replay tools from this checkpoint to that revision and to the candidate. Keep production behaviours and historical benchmark inputs unchanged. See the [dependency inventory](dependencies.md) for the observations that rely on private implementation details.

## Playback and comparisons

- [Nature, Baseline on the left and Adaptive on the right](nature-comparison.mp4) shows all 13 [recorded inputs](../nature-obstacle-course/reference-inputs.json) in source order. Each view is 768 × 432. [Baseline results](baseline.json) and [Adaptive results](adaptive.json) include start transforms, camera angles, fixture phases, movement and playback runs, endpoints and carry outcomes.
- [Rooftop Gym](rooftop.mp4) shows the jump, wall kick and pole approach. [Rooftop results](rooftop.json) cover eight routes. See [Gym instructions](gym.md) and [Nature input commands](dependencies.md#input-and-replay-commands).

Both silent recordings use every second physics tick at 30 fps. Cuts between cases include deliberate resets. Frame numbers for each Nature case derive from `start_tick` and `end_tick`, with an image saved on each even simulation tick. The historical JSON supplies actions, not expected positions. For example, both frozen profiles catch the branch after 36 ticks where the older recording jumped across.

Two rendered launches per profile reproduced all 1,397 sampled Nature ticks (1,235 action ticks plus 162 settling ticks). Position, motion state, animation label, playback identifier, camera and fixture phases matched within each profile. Both vaults spent 48 ticks in SpeedVault. Each carry route picked up one pebble and placed it once. The profiles differed in playback on 59 ticks. The selected routes do not exercise every difference between them.

Two rendered Gym launches each passed 11 route, 54 station and 18 wind checks. All eight routes matched at the recorded precision for position, transition sequence and timing. One recording contained 77 frames and the other 76 because sampling starts on even global physics ticks. Compare case-relative ticks. The traces use simulated actions. The recorder ignores live mouse look on these routes because the inputs contain no look commands. An exploratory run with live cursor movement changed the carry endpoint by 0.213 m. An early Gym run missed zip and swing checks before isolating live input. These runs measure repeatability, not physical mouse behaviour or real-time device performance.

## Ground contacts and mantle arrivals

Run twice per profile with a fresh output path. For Baseline replace `--strict` with `--nature-baseline`. Keep the 60 Hz rendered clock so that each physics tick has a final skeleton sample.

```sh
out="$(mktemp -d)"
HOME="$out" godot --path . --resolution 1280x720 --fixed-fps 60 --quit-after 4800 \
  --script res://tools/character_baseline/nature_replay.gd -- \
  --strict --output="$out/contacts.json"
```

Verify that the output exists and contains all seven cases. [Contact results](contacts.json) retain the case summaries and worst landing samples. The command also writes individual pose frames. Both runs of each profile produced identical parsed traces. The moving and fixed controls use the same stride with wind disabled. The two subsequent ruin approaches use the same harness.

| Adaptive case | Missing expected contacts | Wrong support candidates | Peak loaded error on intended support |
| --- | ---: | ---: | ---: |
| Grade30 | 71 / 188 | 0 | 2.26 cm |
| Low root | 1 / 56 | 16 | 1.23 cm |
| Raised moss boulder | 9 / 66 | 16 | 2.45 cm |
| Moving platform | 0 / 14 | 0 | 1.81 cm |
| Fixed control | 0 / 14 | 0 | 1.69 cm |
| Pier arrival | 0 / 40 | 40 | 1.60 cm |
| Broken lintel arrival | 0 / 40 | 0 | 2.29 cm |

Count shortfalls on each frame. Extra contacts elsewhere cannot fill a gap. A shortfall means the probe lacks the expected evidence. It does not by itself prove a visible slip. Select accepted anchors on the intended support at weight ≥ 0.85 while planted or at first full-weight release. Measure the visible sole after `skeleton_updated` in the interpolated support frame.

For [#136](https://github.com/NoobletsGaming/strawberry-hollow/issues/136), also inspect **both** full-weight anchors (weight ≥ 0.999) on grounded frames after the mantle, even on another support or without a planted flag. One correct foot can otherwise conceal a bad landing. Across 40 grounded frames per route, **40/80** pier samples exceeded 3 cm, peaking at **15.18 cm** on the adjacent broken lintel. **5/80** lintel samples exceeded 3 cm, peaking at **5.32 cm**. Strict Adaptive exits 1 with five flagged cases. Baseline stayed in LedgeHang on these approaches and lacks Adaptive anchor telemetry for all seven cases. Diagnostic exit 0 indicates trace creation only. Keep these differences visible until the owner reviews them.

## Reset timing control

Run the following command twice, then repeat without the user argument and its separator.

```sh
HOME="$(mktemp -d)" godot --headless --path . --fixed-fps 60 --script res://tests/test_nature_course_grip_routes.gd -- --immediate-fall-reset
```

The diagnostic keeps the two ticks after the blocker is removed and skips only the following 30 ticks. On [#123](https://github.com/NoobletsGaming/strawberry-hollow/issues/123), the immediate runs missed automatic catches on the inside rail and both press and free-leg approaches. The later Jump catch passed. Two settled runs passed. One additional attempt failed to load the course before reaching the route and was repeated. This distinction matters even if the regular suite stays green.

## Migration boundary

The current game enables Adaptive on Nature only. The developer Baseline switch and Intro Home, First Steps and Rooftop retain their existing assignments. Extract shared actions once. Put Adaptive decisions in the primary implementation, including its grounded gait, clearance and geometry-based traversal. Keep legacy-only differences behind a temporary compatibility layer. Keep authored route contracts available to the levels that use them. The [rollout follow-up](https://github.com/NoobletsGaming/strawberry-hollow/issues/142) owns any later changes to assignments and retirement after verification.

## Reference environment

The December 12 run used Godot 4.7.2 stable ed1daf0bf on macOS 27.2.1 arm64, Apple M1, Jolt Physics. Graphical runs used Forward Mobile on Metal 4.0 at 1280 × 720. Run from the Godot project root. Substitute the installed executable for `godot`. Use fresh disposable user data for direct launches. The suite creates an isolated home per test.

```sh
godot --headless --editor --import --path .
godot --headless --path . --script res://tests/run_all.gd -- --keep
HOME="$(mktemp -d)" godot --headless --path . --script res://tests/test_menu_level_flow.gd -- --mobile-menu
HOME="$(mktemp -d)" godot --path . --resolution 1280x720 --fixed-fps 60 --quit-after 210
```

The clean import completed with a script-reload warning. The normal startup and both menu layouts passed. Mobile layout input was simulated on desktop. The suite reported **91 passes and 3 failures in 356 s** with six workers (exit 1). Other verification processes overlapped parts of that run. ObjectDB leak and resource-in-use messages appeared at shutdown, including on passing runs. Check the individual logs before attributing an error to a migration.

Repeat each failing script separately with `godot --headless --path . --script res://tests/run_all.gd -- --jobs 1 --filter <stem> --keep`.

| Script stem | Six workers | One worker |
| --- | --- | --- |
| [test_footstep_trails](https://github.com/NoobletsGaming/strawberry-hollow/issues/116) | 22/30 assertions. Alternating painted surfaces also failed. | 23/30 in 31 s. Grove, moss and Rooftop trails still failed. |
| [test_nature_adaptive_stop_duck_contacts](https://github.com/NoobletsGaming/strawberry-hollow/issues/140) | 40/41. Forward support and two-foot settle check failed before resume. | Passed in 9 s |
| [test_first_steps_lan_game](https://github.com/NoobletsGaming/strawberry-hollow/issues/141) | Host 88/89, guest 66/66. Unanswered offer missed its deadline check. | Passed in 37 s |

Keep all three scripts enabled. Compare individual assertions and rerun any discrepancy. A matching pass count alone cannot establish parity.

## Reference observations from the full suite

| Route or system | Result on the frozen game |
| --- | --- |
| Rooftop Gym | 300/300. Early swing release ended at z −33.47 m. Later release reached y 2.20 m, z −33.75 m. Keep [#135](https://github.com/NoobletsGaming/strawberry-hollow/issues/135) visible. |
| Steering and wall run | Full-Flow reversal took 7 ticks with 0.218 m carry at 30, 60 and 120 render FPS in the gym harness. Wall gap 0.295 m, maximum correction 0.048 m. |
| Repaired routes | Both tower suites passed. First Steps reached summit G at 8.00 m. Grove completed 10/10 each on keyboard and simulated touch, zero collider issues. |
| Nature session | 66/66 including reset and moving fixtures. The settled blocker-fall sequence in the grip suite does not clear [#123](https://github.com/NoobletsGaming/strawberry-hollow/issues/123). |
| Nature grip routes | 2,158 CORNER limb samples, maximum reported error 0.0003 m. Counts depend on the sampling cadence. |
| Moving platform | 90 loaded shoe samples, maximum 0.0238 m. Fixed control 98 samples, maximum 0.0229 m. |
| Adaptive traversal fixture | Moving mantle had 140 supported hand samples, maximum reported 0.0000 m. This check does not measure the landing soles on the actual course. |
| SH FSM | All five scripts passed, including standalone portability. Production movement still uses its original controller. |

## Export conditions

A separate clean archive of the selected SHA was imported and packed with `godot --headless --path . --export-pack "Windows Desktop" /absolute/output/game.pck`. The 278 MiB pack completed with a warning about saving Callables. To smoke-test on this Mac, stage the repository's `addons/terrain_3d/bin/libterrain.macos.debug.framework` at the same relative path under the output directory. Launch there with a disposable HOME and `godot --headless --main-pack game.pck --fixed-fps 60 --quit-after 200`. Without the companion library, Terrain3D failed to load despite exit 0. With it, startup exited 0 with the shutdown diagnostics above. No Windows or Android templates were installed. Native Windows, hardware controller and physical Android checks remain open.

## Rules for owner review

1. Compare the same profile, fixture reset, input order, physics ticks, camera and observation point. Compare headless with headless and rendered with rendered. Keep separate runs for Baseline and Adaptive.
2. Require matching accepted actions, ordered state and clip changes, transition ticks and collision outcomes on repeatable routes. Investigate any mismatch. Use 1 cm as the preliminary endpoint investigation threshold. Preserve raw differences below it.
3. Select loaded limbs from intended support and weight before measuring final skeleton error. Require samples in every required interval. Report missing, wrong-support and over-limit observations separately. A supported contact above 0.03 m fails the criterion. Keep existing exceptions visible for owner review without raising the limit.
4. Compare normal-speed motion, first stride, camera framing, effects, interruptions and control response with the owner. Keep technical results separate from the decision to begin #26 and #27.
