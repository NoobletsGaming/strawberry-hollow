# Verification and review

[Master checklist](TRACKER.md)

Start from the normal title flow. Use Godot 4.7 with the Mobile renderer and compare **Baseline** and **Adaptive** after resetting the same checkpoint. Match inputs and their timing, fixture arrangement, camera and lighting, renderer, and resolution. Record normal-speed gameplay views first and a matched close-up when diagnosing contact or weight transfer. Use physical mobile hardware for frame timing and native touch acceptance. [Desktop and mobile verification guide](../../references/desktop-mobile-verification.md)

In steady supported contact, measure the planted hand or foot against its current IK target after the pose is applied. The maximum error during the supported interval is **3 cm**. Use the current transformed target on a moving support. Check that the torso and head clear the surface during transitions. Compare controller paths and outcomes where Baseline and Adaptive share the same movement rules. Where Adaptive introduces a new outcome, check it against the fixture's intended affordance and the player's input.

## Checkpoint 1 · Playable course and baseline

- [ ] **C1 · Atlas.** From Title → Play, reach the Nature Course pin with mouse, keyboard, gamepad, and landscape touch. Launch solo, pause and resume, then return to the Atlas. Check that First Steps is still the default and the established controller route to Rooftop Gym still works. Verify the pin and postcard on an exported build.
- [ ] **C2–C3 · Scene and fixtures.** Walk the course using the production runner. Verify its own terrain and lighting, reachable fixtures, safe reset points, and collision that follows visible surfaces. Confirm the visit creates no progression or building state changes and leaves the global clock alone.
- [ ] **C4–C5 · Comparison.** From a fall, hang, swim, and moving fixture, reset and confirm stale input, velocity, support and animation history clear. Verify spawn, facing, camera, and moving fixture timing repeat. Record reference clips before adapting movement. [Nature Obstacle Course](01-nature-obstacle-course.md)

## Checkpoint 2 · Grounded movement

- [ ] **G1–G2 · Starts, turns, and balance.** Walk to run and sprint, stop at both speeds, change diagonal input, and make 90° and 180° changes of direction. Repeat on flat ground, uphill, downhill, across a slope, and through roots and uneven footholds. Check that stride responds to actual travel, the loaded side is readable, and the planted foot remains stable during redirection.
- [ ] **G3 · Step and duck.** Compare steps below, at, and above the 0.35 m limit on the measured route. Repeat at an angle on irregular geometry. Run under a passable beam, stop and reverse underneath, then exit and stand. Check an impassable overhang, a clearance transition over uneven floor, and a slope too steep to count as walkable. Verify deliberate Jump, vault, and climb entry remain available in their intended situations.
- [ ] **G4 · Transitions.** Jump and land on flat, sloped, and uneven surfaces. Check stumbles or fall recovery where existing rules call for them. Exercise interrupted input and resets, then repeat the same valid route in Baseline and Adaptive to check for path drift. [Grounded movement](02-grounded-movement.md)

## Checkpoint 3 · Traversal and world response

- [ ] **T1–T2 · Grip, reach, corner, and top-out.** Record a catch, left and right transfers without Jump, a midway cancel before the new hand catches, a supported upward push, an inside corner, an outside corner, and a clear top-out. Block a top-out and check that Chibi retains her valid hold. Verify the support-side load, hand and foot contact error, and body clearance. Repeat an approach from different angles.
- [ ] **T3 · Assisted leap.** From a hang and while shimmying, use one directional Jump to catch a valid ledge. Compare a short transfer with a farther or higher one. Check source-side loading, push, lead-hand catch, trailing body motion, and recovery. Try an unreachable target, an obstructed path, a reversal during the initial load, and a target removed during flight. Verify neutral pull-up where valid.
- [ ] **T4–T5 · Undersides and moving grips.** Follow a real grip from wall to underside, travel hand over hand, and try a smooth stretch with no purchase. Test a moving and rotating hold, a support that disappears mid-reach, and a collider that enters the path. Check that Chibi follows valid support or recovers or releases when it changes.
- [ ] **T1–T5 · Unfamiliar geometry.** Rearrange measured pieces, then swap in a collision-ready rock or root that was withheld during tuning. Use the same Adaptive settings with no added grip markers, tags, or route hints. Check that Chibi finds viable grips and declines blocked or out-of-reach paths. [Climbing and traversal](03-climbing-and-traversal.md)
- [ ] **W1–W4 · Combined routes.** Step onto and leave a moving platform, cross the shared balance and rope fixtures, use the pole and swing transfers, wade into swimming and back out, cross wind with readable scarf and body response, then carry an object over uneven ground and try permitted and blocked placements. Confirm the arrangement clears on reset or exit and the saved world is unchanged. Start from the same fixture state for each repeat. [World interactions](04-world-interactions.md)

## Regression, export, and device checks

- [ ] Run the affected standalone checks and the gameplay suite before the final gameplay review. Include Atlas catalog and menu flow, Gym parkour and its vault cases, tower and First Steps climbing, and building and building-save coverage. Repeat the existing vault and uneven-landing comparisons with their matched inputs. [Gym parkour suite](../../../tests/test_gym_parkour.gd) · [Test runner](../../../tests/run_all.gd)
- [ ] Smoke-test the Atlas pin, course art and terrain, pause, reset, comparison controls, and return flow in Windows and Android exports. Verify keyboard, gamepad, and landscape touch.
- [ ] On the same physical mobile device, compare repeated Baseline and Adaptive routes with matched warmup, settings, views, and inputs. Record frame time, pacing and hitches, CPU and GPU timing where available, and any extra cost from probing moving or complex geometry. Identify regressions before closing the checkpoint. [Device profiling procedure](../../references/desktop-mobile-verification.md#device-performance-checks)

```sh
godot --headless --path . --script res://tests/run_all.gd
godot --headless --path . --script res://tests/test_menu_level_flow.gd -- --mobile-menu
```

For each checkpoint, record the build revision, platform, resolution, renderer, test input and starting state, expected and observed results, and capture links. List skipped or failing checks and their reasons. Record the owner's review decision separately from the technical result. Update the [master checklist](TRACKER.md) and the implementation issue before advancing.
