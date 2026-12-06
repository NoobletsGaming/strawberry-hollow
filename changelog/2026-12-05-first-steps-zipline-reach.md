# First Steps zipline reach

## 2026-12-05 follow-up

**Owner** Codex · **Checkpoint** 1 of 1 · **Review** The user approved the zipline after playtesting the 40 cm adjustment.

The user reported that the First Steps Valley zipline feels too high for Chibi to reach. The player should be able to read the approach from the swing landing, jump toward the descending line, and catch it with a reasonable timing window.

- [x] Reproduce the miss after the swing with a forward jump from rest. Compare running jumps across the pad and record where each approach catches the line.
- [x] Compare level-local cable heights with the current landing, endpoint, and shared mount rules. Capture the current miss and proposed catch with keyboard and simulated landscape touch.
- [x] Lower `ZipLine` in the [Canopy Gap scene](../levels/first_steps/course/canopy_gap.tscn) from local Y `7.50` to `7.10`, change `end_offset.y` from `-1.50` to `-1.10`, and fit the upper support branch and post to the cable. Move the `ZipCatch` marker toward the earlier catch. The shared [ParkourLine](../features/stations/line/scripts/parkour_line.gd) provides the existing mount and ride behavior.
- [x] Add a stop-then-jump case to the [Canopy Gap replay](../tests/first_steps_canopy_driver.gd) and keep the running route case. Verify that walking off the pad fails to mount, and check swing landing and dismount clearance. Update the [Valley gameplay route](../docs/gameplay/first-steps-valley.md) with the intended jump from the pad.
- [x] Record the player review and publication decision.

**Player acceptance.** Chibi can stop after the swing and catch the cable on a forward jump from the landing. A running jump still works, walking off the pad does not mount, and Chibi rides and dismounts safely at the existing finish.

## 2026-12-05 investigation and prototype

The existing cable starts 1.70 m ahead of the landing marker and 2.88 m above it. Chibi gained about 0.75 m of feet height on a standing jump. The shared line checks that Chibi is airborne and close enough to both the pulley and the hanging pose. A run-up carries Chibi farther down the descending cable where it is lower. The baseline Canopy Gap replay passed 25 checks on Godot 4.7.2 headless. Every running jump in the 10-position sweep caught and completed the route. The current line missed all seven standing forward jumps per input method, including after an actual swing release and stop on the pad. [Baseline log](/tmp/chibi-collision-review.mHtQoR/canopy-baseline.log) · [Running jump sweep](/tmp/chibi-collision-review.mHtQoR/zip-sweep.log)

**Recommendation.** Lower the start by 40 cm and leave the cable endpoint, landing pad, and finish at their existing positions. A 35 cm drop also passed the sampled approaches. The 40 cm option caught near the lip sooner and kept 1.10 m of descent over 8.30 m of horizontal travel. The prototype changed scene instances in memory during testing.

- In the 60 Hz approach trials, keyboard and simulated touch each caught and finished on all seven forward jumps from rest. These covered five positions from the landing marker to 1.40 m toward the lip and two trials offset 0.40 m to either side. The center jump caught after 24 ticks at 3.3% of the cable. Walking off the pad produced no mount with either input. A vertical jump near the lip also caught. Chibi settled within 1.34 m of the finish marker on these forward jumps. [Keyboard trials](/tmp/chibi-zipline-checks/run.lk39YI/recheck-keyboard.log) · [Touch trials](/tmp/chibi-zipline-checks/run.lk39YI/recheck-touch.log)
- The running replay landed from the swing, caught at 8.6% of the cable, and dismounted 1.18 m from the finish marker. The 40 cm prototype caught and finished across the same 10 running jump positions. The first nine caught at 3.3–12.6% of the cable and the latest at 53.1%. In a separate replay, Chibi came to a full stop after the actual swing landing, then caught and finished 1.26 m from the same marker. The earlier catch falls just outside the original marker's test tolerance, so the plan includes moving the marker, with local `(24.50, 5.72, 0)` tested for the earlier catch. [Running jump sweep](/tmp/chibi-zipline-checks/run.lk39YI/candidate-sweep.log) · [Stop and jump replay](/tmp/chibi-zipline-checks/run.lk39YI/stand-route.log)
- Godot 4.7.2 on macOS Apple M1, Forward Mobile over Metal 4.0. A forward jump from rest at the center of the pad missed on the current scene and caught and finished with the lower cable, at 1280 × 720 with keyboard and 844 × 390 with simulated landscape touch. [Desktop baseline](/tmp/chibi-zipline-checks/run.lk39YI/keyboard_baseline_jump.png) · [Desktop catch](/tmp/chibi-zipline-checks/run.lk39YI/keyboard_candidate_catch.png) · [Touch baseline](/tmp/chibi-zipline-checks/run.lk39YI/touch_baseline_jump.png) · [Touch catch](/tmp/chibi-zipline-checks/run.lk39YI/touch_candidate_catch.png)

## 2026-12-05 implementation and verification

The playable Canopy Gap scene starts the cable at world `(24.6074, 6.959607, -16.20106)`. The landing remains at world `(22.9074, 4.479607, -16.20106)` and the cable ends at world `(32.9074, 5.859607, -16.20106)`. The shortened first post and lowered branch follow the new cable start.

- The standalone Canopy Gap regression passed **36/36** checks. It completed both approaches after the real swing landing. The stopped route settled at 0.00 m/s before the jump, caught at 3.3% of the cable, and finished within 1.26 m of the finish marker. [Canopy Gap log](/tmp/chibi-zipline-checks/run.lk39YI/standalone-final.log)
- The full First Steps journey passed **72/72** checks through the configured startup, Atlas, Valley, and Rooftop Gym. The replay waited for title artwork to load in real time before running with fixed 60 Hz physics. The running jump caught at 9.3% of the cable and finished within 1.20 m of the original finish marker. [Full journey log](/tmp/chibi-zipline-release.NWnpYY/journey-retry.log)
- The core suite passed **419/419** checks, including the shared zipline mount, pulley travel, hand grip and head clearance, and release handling in Rooftop Gym. [Core log](/tmp/chibi-zipline-release.NWnpYY/core.log)
- The authored scene geometry was verified in Godot 4.7.2 on macOS Apple M1, Forward Mobile over Metal 4.0, at 1280 × 720 with keyboard and 844 × 390 with simulated landscape touch. The centered jump from rest caught after 24 ticks and finished within 1.32 m of the marker in each run. Walking past the lip produced no mount in either run. [Desktop log](/tmp/chibi-zipline-release.NWnpYY/desktop.log) · [Desktop catch](/tmp/chibi-zipline-release.NWnpYY/keyboard_standing-jump_catch.png) · [Touch log](/tmp/chibi-zipline-release.NWnpYY/touch.log) · [Touch catch](/tmp/chibi-zipline-release.NWnpYY/touch_standing-jump_catch.png)
- The local project launched through its configured startup scene and reached the main menu for the user's playtest. [Launch log](/tmp/chibi-zipline-release.NWnpYY/main-menu.log)

## 2026-12-05 approval for publication

The user playtested First Steps Valley, reported the zipline felt much better, and approved publishing the checkpoint. The dedicated `Lower the First Steps zipline start` commit targets `origin/main`.

The staged game passed all 36 Canopy Gap checks and all 72 full journey checks in Godot 4.7.2. [Staged Canopy Gap log](/tmp/chibi-zipline-publish.LMtfIm/canopy.log) · [Staged full journey log](/tmp/chibi-zipline-publish.LMtfIm/journey.log)
