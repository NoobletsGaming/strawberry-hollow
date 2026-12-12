# Nature Obstacle Course production baseline

The course was launched through Title → Play → Roaming Atlas → Nature Obstacle Course. The capture uses the shared production runner from main at `8f77f08` with the course fixtures and reset controls in this change.

- [Normal-speed reference clips](production-baseline.mp4)
- [Input timings, sample positions, movement states, and clip frame ranges](reference-inputs.json)
- [Fixture measurements and authoring record](../../../levels/nature_obstacle_course/fixture_record.md)

Godot 4.7.2 ran Forward Mobile on Metal 4.0 with an Apple M1 at 1280 × 720. The capture used the default Chibi appearance, the production following camera, and the course's fixed lighting. The input script sent the same movement actions as the normal player input at 60 physics ticks per second. It captured one frame every two ticks and encoded the result at 960 × 540 and 30 frames per second. The video cuts between cases as the runner returns to each starting position. Frame ranges in the input record are zero-based and inclusive.

The clip shows starts and braking, a repeated sprint reversal and turn, the measured step and slope lanes, a low obstacle into a step-down, a straight vault into a turn and brake, an oblique vault into a cross-sloped landing, irregular roots, a jump across the branch ledge, moving support and wind, a water crossing, and the local pebble route. The two high vaults entered `SpeedVault` for 48 simulation ticks each. The low obstacle used normal locomotion and jump behavior. Chibi cleared the branch ledge with a normal jump and entered `PoolSwim` at the creek. Both sprint reversal runs started and stopped at the same recorded positions.

The Atlas pin and postcard were captured from the playable course at the moss arch with temporary sign and HUD overlays hidden. The pin camera was at `(0, 3.8, -49)` looking toward `(0, 1.6, -59)`. The postcard camera was at `(2, 1.9, -64)` looking toward `(0, 1.28, -59)` with Chibi at Grove Arrival.

## Adaptive traversal previews

- [Baseline and Adaptive traversal](adaptive-traversal-preview.mp4) shows the same ruins catch, early release, top-out, and sprint vault into a turn. The angled ruins view shows the hand release during the mantle.
- [World interactions](adaptive-world-interactions-preview.mp4) shows the pole-to-beam transfer, rope crossing, swing catch and release, crosswind, shallow water into swimming and back to shore, and course-local carry and placement.

Both previews used the Title and Atlas launch on the Checkpoint 3 development build based on `6a04509`, with Godot 4.7.2 Forward Mobile on Metal 4.0 and an Apple M1. The game ran at 1280 × 720 with 60 Hz physics. The videos play at normal speed at 960 × 540 and 30 fps. Use the [fixture record](../../../levels/nature_obstacle_course/fixture_record.md) for the world inputs and the [original route timings](reference-inputs.json) for the sprint vault and carry sequences.

## Supported corner handoffs

[Normal-speed corner handoffs](corner-handoff-preview.mp4) shows inside and outside turns against bare collision-backed walls, followed by closer views. One hand remains planted while the other reaches and accepts weight. Feet press against reachable wall patches.

The capture used the working corner fix based on `a1ca5fb`, Godot 4.7.2 Forward Mobile / Metal 4.0 on Apple M1, 1280 × 720 with 60 Hz physics. The MP4 plays at normal speed at 960 × 540 and 30 fps. Each case enters through Title and Atlas and resets to its course checkpoint. The automated route also covers shoe rails, cap-only free-leg turns, reversal, and obstruction.
