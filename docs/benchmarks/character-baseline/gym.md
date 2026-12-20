# Rooftop Gym movement baseline

> Historical record. For the retired runner and comparison fixtures, use the linked baseline revision or the [last pre-retirement tree](https://github.com/NoobletsGaming/strawberry-hollow/tree/643829d). Current checks use the [Adaptive Gym](../../../tests/test_rooftop_adaptive_gym.gd).

Frozen project revision: `cda4c6c0286a6068181b6d2441a07abe8dbae69f` (#121 + #138).
Checkpoint 1 records the accepted movement and animation behavior before any
migration work. This is a test harness and baseline record; it does not change
the runner, course, or tuning.

## Replay

Run from the project root with Godot 4.7.2. The script starts the configured
main scene, opens Title → Play → Atlas, selects Rooftop Gym, and launches the
normal gym scene. It selects the character already stored by `GameSettings`;
use an isolated user-data directory for a stock-default comparison. Movement
inputs are sent through `ChibiInput` at 60 physics ticks per second. The replay
does not use recorded touch-device hardware input.

```sh
HOME="$(mktemp -d)" /Applications/Godot.app/Contents/MacOS/Godot \
	--headless --path . --fixed-fps 60 \
	--script res://tools/character_baseline/gym_replay.gd -- \
  --output=/tmp/chibi-gym-baseline.json
```

The headless run records full tick rows and summaries to JSON. To capture a
rendered route for review, pass an absolute image directory. The script saves a
JPEG after every two physics ticks during ground jump, wall run and the pole
cap route. At a steady 60 Hz render rate these are nominal 30 fps source images.
The capture queue drains before the JSON report is written.

```sh
HOME="$(mktemp -d)" /Applications/Godot.app/Contents/MacOS/Godot \
	--path . --resolution 1280x720 --fixed-fps 60 \
  --script res://tools/character_baseline/gym_replay.gd -- \
  --frames=/tmp/chibi-gym-baseline-frames \
  --output=/tmp/chibi-gym-baseline-rendered.json
```

The report stores the engine, renderer, driver, GPU, viewport, frozen revision,
route cases, physics ticks, 3D position and velocity, controller and animation
states, mapped clip phase and length, foot contact cues, supported floor state,
water volume, wind values, and ledge contact snapshot fields. Per-case state
sequences and clip ranges use relative ticks; each tick row also retains the
global physics tick. Position, velocity, and clip phase are rounded to 1 mm or
0.001 phase units for comparison. Capture images are review evidence, not a
performance measurement; synchronous JPEG encoding can affect render pacing.
The harness sets mouse sensitivity to zero for its simulated movement routes;
none of these cases include camera-look input, so live cursor movement cannot
alter the route.

## Captured cases

The replay records the following cases after normal Atlas entry:

| Case | Route and source | Recorded observations |
| --- | --- | --- |
| `ground_run` | Open deck, half input for 52 ticks then full input for 55 | Locomotion state, run animation label, position, velocity, speed, alternating foot contact cues and supported endpoint |
| `ground_jump` | Open-deck ordinary jump, held for 2 ticks then 55 more ticks | Jump, fall, landing and idle state sequence; clip phase and length; endpoint |
| `wall_run_and_kick` | Existing left corridor wall, 11-tick run-up, jump, wall run, kick and opposite-wall transfer | State/clip transition ticks, wall-run endpoint and velocity |
| `station_pole_cap` | Run-up from the starter step, jump to first pole cap | Locomotion, jump, fall and pole-perch sequence; cap endpoint |
| `station_regressions` | Existing `rooftop_station_regressions.gd` helper | Trampoline, beam, pole, crawl-line, zip-line and swing checks; reset, rejection and supported-grip checks |
| `zone5_pool_to_tunnel_swim` | Existing Zone 5 pool into the roofed tunnel | PoolSwim state, water handoff, clip timing and endpoint |
| `wind_tunnel_regressions` | Existing `wind_tunnel_regressions.gd` helper | Lull/peak, headwind/tailwind, slide exit and slide-jump interruption, scarf, bracing, wind reset |
| `jump_interrupted_by_reset` | Jump then respawn at the open-deck spawn | Airborne state, reset state, grounded endpoint and cleared velocity |

The station and wind helpers are run against the same gym scene and runner that
the Atlas launched. They retain their original assertions and add tick traces
around their existing inputs. The existing gym suite also covers vault and
mantle clip timing, ledge IK, fall recovery, landing roll, and state dispatch;
see [`tests/test_gym_parkour.gd`](../../../tests/test_gym_parkour.gd) and
[`tests/parkour_suite_base.gd`](../../../tests/parkour_suite_base.gd). The
normal menu regression remains available separately as
[`tests/test_menu_level_flow.gd`](../../../tests/test_menu_level_flow.gd).

## Headless baseline and repeatability

Record these conditions for the accepted baseline:

- Frozen revision: `cda4c6c0286a6068181b6d2441a07abe8dbae69f`.
- Engine: Godot 4.7.2.
- Physics: 60 Hz; rendered runs cap rendering at 60 FPS and process one physics
  step per rendered frame.
- Viewport: 1280 × 720 in headless mode; Mobile renderer, Metal driver, no GPU
  adapter name. The rendered report has the hardware details.
- Controls: simulated mouse input for Atlas and `ChibiInput` movement; no
  physical touch or gamepad device run.
- Profile and save data: use a separate user-data location; the harness leaves
  the current `GameSettings` character selection untouched.

| Case | Tick count / endpoint | Clip or contact result |
| --- | --- | --- |
| Ground run | 107 ticks; `[4, 0, 20.997]` → `[4, 0, 14.542]` | Idle → Run at tick 6; 3 ground-foot cues; supported endpoint |
| Ground jump | 57 ticks; `[4, 0.081, 21]` → `[4, 0, 21]` | JumpStart → FallLoop at tick 18 → LandSoft at 36 → Idle at 50 |
| Wall run and kick | 58 ticks; `[-18.81, 0, -3.006]` → `[-17.2, 1.327, -6.922]` | Run at 3; JumpStart at 11; WallRunL at 14; WallKick at 34; WallRunR at 57 |
| Station pole cap | 38 ticks; `[0, 0.601, -22.406]` → `[0, 1.2, -25]` | JumpStart at 11; FallLoop at 29; PolePerch at 37 |
| Station regressions | 2,653 ticks; ends at `[4, 0, 21]` | 54/54 helper checks passed across trampoline, beam, pole, crawl line, zip line and swing |
| Pool swim | 129 ticks; `[25.35, 0.425, -34.9]` → `[29.006, -0.911, -34.908]` | PoolSwim remained active through handoff into the roofed tunnel |
| Wind regressions | 642 ticks; ends at `[8, 0, 15]` | 18/18 helper checks passed across wind phases, bracing, slides, jump interruption and reset |
| Interrupted reset | 18 ticks; `[4, 0.081, 21]` → `[4, 0.001, 21]` | JumpStart at tick 0; FallLoop at 10; Idle at 14; supported, zero velocity |

Two headless runs with the command above matched exactly at the stored
precision. All eight case tick counts, state and animation transitions,
positions, velocities, clip samples, contact snapshot fields, water and wind
values, and foot-cue ticks matched. Maximum position deviation was 0 mm. Both
runs passed all 11 direct route checks, 54 station checks and 18 wind checks.
The local JSON files were written outside the checkout and are regenerated with
`--output` when needed.

Godot printed shutdown ObjectDB, resource-in-use and dummy-shader diagnostics
after each direct run despite the passing assertions. These also appeared in
the full-suite shutdown report; see the [baseline README](README.md) for the
run-level context.

Key ordinary-jump clip lengths were JumpStart `0.533 s`, FallLoop `0.533 s`,
and LandSoft `0.433 s`. WallRunL lasted `0.400 s`, and WallKick `0.450 s`;
their last sampled phases were `0.667` and `0.794`. The state transitions above
occurred at the same relative ticks in both runs. Phase `-1` marks a tick where
the AnimationTree exposed no usable normalized phase. It remains explicit in
the raw rows; a clip range stores the first positive length reported later in
that case.

Across the two swing contact samples, hand errors were `0.025 m` and `0.000 m`
with head clearances `0.243 m` and `0.251 m`; both hand values meet the 3 cm
supported-contact criterion. The existing helper also reports misses for
blocked and out-of-reach approaches. The 0.013 m two-tick crawl-rope rebound
and loaded rope bend/length checks are preserved by that suite.

## Contact interpretation and gaps

Every captured tick includes active/inactive contact snapshot state, phase,
progress, committed flag, support names, destination anchor, and planted-foot
flags. No tick in these eight route traces had an active ledge-transfer
snapshot; those inactive values remain in the raw JSON as zero/miss
observations. The station helper additionally measures its authored support
contacts. Preserve the existing 3 cm supported-contact criterion when a tested
limb is intended to carry load, and keep missing or zero-sample contact cases
visible. The pole-cap observation in this replay is a controller state and
root endpoint check, not a new limb-to-pole clearance measurement.

The wall-run route currently records body state and position; it does not
measure each hand or shoe against the wall. The swim route records the active
water handoff, not underwater bone contacts. Headless runs do not provide
rendered animation views or real device input. The rendered JPEG route and
review of the resulting images are recorded separately in the
[baseline README](README.md). Before using this baseline to assess a migration,
agree the allowed tick, endpoint, clip-phase, and contact variation with the
owner.

## Adaptive replay

The live replay now exercises the shared Chibi player on the original Gym.
The frozen baseline above remains historical. Use the sandbox launcher to run
the current replay from the project root.

```sh
godot --headless --path . --script res://tools/launch.gd -- -- \
  --headless --fixed-fps 60 --script res://tools/character_baseline/gym_replay.gd -- \
  --output=/tmp/chibi-adaptive-gym.json
```

For rendered captures, omit the two headless options and pass an absolute
`--frames` directory. The replay samples ground running, jumping, the wall
corridor, swimming and interrupted reset. The separate station and wind
regression suites cover their respective interactions.

The current report records the movement view, position, velocity, grounded
and water flags, and the requested presentation state. Clip phase, foot
contacts, wind weights and detailed station contact telemetry are unavailable
in this report. Empty clip and contact fields do not establish absence of
those effects. The historical reports retain their original schema and values.
