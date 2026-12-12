# Nature Obstacle Course Adaptive comparison

[Paired gameplay video](adaptive-comparison.mp4) · [Exact replay inputs and measured outcomes](adaptive-reference-inputs.json) · [Original production baseline](README.md) · [Ramp and uneven-ground playtest](als-grounded-playtest.md)

Open Title → Play → Roaming Atlas → Nature Course to play Adaptive. Hold the right mouse button while grounded to face the camera heading while sidestepping or backing up. Release it to return to travel-facing. The Course journal still supplies checkpoint reset and return to Atlas. To replay Baseline through the same route, use the developer argument `godot --path . -- --nature-baseline`.

Both profiles ran on the same candidate build and course fixtures in Godot 4.7.2 Forward Mobile on Apple M1 with Metal 4.0 at 1280 × 720. Scripted player inputs ran at 60 physics ticks per second and the paired video plays at 30 fps. Cases share the spawn, starting camera, input timing, and reset fixture phase. Most views use the production following camera. The matched side view shows clearance beneath the 0.90 m roof.

- All 13 shipped baseline replays finished within 3 mm of their published endpoints in both profiles, with the same recorded movement states and durations. This includes the repeat reversal, irregular roots, both high vaults, Branch Ledge, the translating platform, swimming, and the pebble route.
- The 0.20 m and 0.35 m steps clear from level approaches. The 0.40 m rise stays blocked. The 1.30 m roof is passable standing, the 0.90 m roof is passable while ducking, and the 0.50 m roof blocks both profiles. Adaptive stops and reverses under the middle roof and restores standing after clearing it. The sustained approach speed is capped at 4.80 m/s. Sampled resolved speed briefly reached 4.83 m/s with collision correction.
- Right mouse produced sideways and backward facing poses while the matched travel endpoint stayed the same. Small camera changes preserve support and larger stationary changes show a turn step. The unchanged movement input also completes the release into sprint and jump/landing replays.
- Across the 27 paired cases, 195 steady Adaptive foot-to-target samples had a maximum error of 2.01 cm. The measurement uses the foot after applying the pose and the current transformed target on moving support. It covers the sampled steady contact intervals.
