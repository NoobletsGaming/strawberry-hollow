# Character framework replay baseline

[Checkpoint 1 of #125](https://github.com/NoobletsGaming/strawberry-hollow/issues/126) uses the owner-selected [cda4c6c](https://github.com/NoobletsGaming/strawberry-hollow/commit/cda4c6c0286a6068181b6d2441a07abe8dbae69f). Apply the replay tools from this checkpoint to that revision and to the candidate. Keep production behaviours and historical benchmark inputs unchanged. See the [dependency inventory](dependencies.md) for the observations that rely on private implementation details.

## Playback and comparisons

- [Rooftop Gym](rooftop.mp4) shows the jump, wall kick and pole approach. [Rooftop results](rooftop.json) cover eight routes. See [Gym instructions](gym.md).

Two rendered Gym launches each passed 11 route, 54 station and 18 wind checks. All eight routes matched at the recorded precision for position, transition sequence and timing. One recording contained 77 frames and the other 76 because sampling starts on even global physics ticks. Compare case-relative ticks. The traces use simulated actions. The recorder ignores live mouse look on these routes because the inputs contain no look commands. An exploratory run with live cursor movement changed the carry endpoint by 0.213 m. An early Gym run missed zip and swing checks before isolating live input. These runs measure repeatability, not physical mouse behaviour or real-time device performance.

## Migration boundary

Use Adaptive as the primary implementation. Extract shared movement behaviour once and keep legacy-only differences behind the smallest practical temporary compatibility layer. Preserve the current profile assignments until rollout is approved. Keep authored route contracts available to the levels that use them. The [rollout follow-up](https://github.com/NoobletsGaming/strawberry-hollow/issues/142) owns assignment changes and legacy retirement after every level is verified.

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
| [test_first_steps_lan_game](https://github.com/NoobletsGaming/strawberry-hollow/issues/141) | Host 88/89, guest 66/66. Unanswered offer missed its deadline check. | Passed in 37 s |

The archived run also included checks for a level since removed with its dependent tests. Compare individual assertions in the remaining scripts and rerun any discrepancy. A matching pass count alone cannot establish parity.

## Reference observations from the full suite

| Route or system | Result on the frozen game |
| --- | --- |
| Rooftop Gym | 300/300. Early swing release ended at z −33.47 m. Later release reached y 2.20 m, z −33.75 m. Keep [#135](https://github.com/NoobletsGaming/strawberry-hollow/issues/135) visible. |
| Steering and wall run | Full-Flow reversal took 7 ticks with 0.218 m carry at 30, 60 and 120 render FPS in the gym harness. Wall gap 0.295 m, maximum correction 0.048 m. |
| Repaired routes | Both tower suites passed. First Steps reached summit G at 8.00 m. Grove completed 10/10 each on keyboard and simulated touch, zero collider issues. |
| Moving platform | 90 loaded shoe samples, maximum 0.0238 m. Fixed control 98 samples, maximum 0.0229 m. |
| Adaptive traversal fixture | Moving mantle had 140 supported hand samples, maximum reported 0.0000 m. |
| SH FSM | All five scripts passed, including standalone portability. Production movement still uses its original controller. |

## Export conditions

A separate clean archive of the selected SHA was imported and packed with `godot --headless --path . --export-pack "Windows Desktop" /absolute/output/game.pck`. The 278 MiB pack completed with a warning about saving Callables. To smoke-test on this Mac, stage the repository's `addons/terrain_3d/bin/libterrain.macos.debug.framework` at the same relative path under the output directory. Launch there with a disposable HOME and `godot --headless --main-pack game.pck --fixed-fps 60 --quit-after 200`. Without the companion library, Terrain3D failed to load despite exit 0. With it, startup exited 0 with the shutdown diagnostics above. No Windows or Android templates were installed. Native Windows, hardware controller and physical Android checks remain open.

## Rules for owner review

1. Compare the same profile, fixture reset, input order, physics ticks, camera and observation point. Compare headless with headless and rendered with rendered. Keep separate runs for Baseline and Adaptive.
2. Require matching accepted actions, ordered state and clip changes, transition ticks and collision outcomes on repeatable routes. Investigate any mismatch. Use 1 cm as the preliminary endpoint investigation threshold. Preserve raw differences below it.
3. Select loaded limbs from intended support and weight before measuring final skeleton error. Require samples in every required interval. Report missing, wrong-support and over-limit observations separately. A supported contact above 0.03 m fails the criterion. Keep existing exceptions visible for owner review without raising the limit.
4. Compare normal-speed motion, first stride, camera framing, effects, interruptions and control response with the owner. Keep technical results separate from the decision to begin #26 and #27.
