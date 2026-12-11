# Nature Obstacle Course production baseline

The course was launched through Title → Play → Roaming Atlas → Nature Obstacle Course. The capture uses the shared production runner from main at `8f77f08` with the course fixtures and reset controls in this change.

- [Normal-speed reference clips](production-baseline.mp4)
- [Input timings, sample positions, movement states, and clip frame ranges](reference-inputs.json)
- [Fixture measurements and authoring record](../../../levels/nature_obstacle_course/fixture_record.md)

Godot 4.7.2 ran Forward Mobile on Metal 4.0 with an Apple M1 at 1280 × 720. The capture used the default Chibi appearance, the production following camera, and the course's fixed lighting. The input script sent the same movement actions as the normal player input at 60 physics ticks per second. It captured one frame every two ticks and encoded the result at 960 × 540 and 30 frames per second. The video cuts between cases as the runner returns to each starting position. Frame ranges in the input record are zero-based and inclusive.

The clip shows starts and braking, a repeated sprint reversal and turn, the measured step and slope lanes, a low obstacle into a step-down, a straight vault into a turn and brake, an oblique vault into a cross-sloped landing, irregular roots, a jump across the branch ledge, moving support and wind, a water crossing, and the local pebble route. The two high vaults entered `SpeedVault` for 48 simulation ticks each. The low obstacle used normal locomotion and jump behavior. Chibi cleared the branch ledge with a normal jump and entered `PoolSwim` at the creek. Both sprint reversal runs started and stopped at the same recorded positions.

The Atlas pin and postcard were captured from the playable course at the moss arch with temporary sign and HUD overlays hidden. The pin camera was at `(0, 3.8, -49)` looking toward `(0, 1.6, -59)`. The postcard camera was at `(2, 1.9, -64)` looking toward `(0, 1.28, -59)` with Chibi at Grove Arrival.
