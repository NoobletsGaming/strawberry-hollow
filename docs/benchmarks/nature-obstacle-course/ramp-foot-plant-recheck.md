# Ramp foot-plant correction and recheck

[Paired replay](ramp-foot-plant-recheck.mp4) · [Exact replay inputs and measurements](ramp-foot-plant-inputs.json) · [Playtest routes and before evidence](als-grounded-playtest.md)

Play **Nature Course**, select **Steps and Grades**, and stop sideways on the 30° ramp. Keep movement and right mouse released. Check that the uphill and downhill shoes rest at different heights, then move across the ramp and stop again. Use the [root and rock routes](als-grounded-playtest.md) to check each loaded foot while the other leg swings.

Both profiles used the same revised gameplay build, spawn, follow-up input, and fixed inspection cameras. Capture used Godot 4.7.2 Forward Mobile on Apple M1 with Metal 4.0 at 1280 × 720, 60 physics ticks per second and 30 fps playback. The run paired the unchanged production Baseline with the revised Adaptive profile. Each steady sample uses the accepted plant flag and post-IK sole against its transformed contact target.

| Replay | Outcome |
| --- | --- |
| Stand sideways on the 30° ramp | With no movement or right mouse, both Adaptive feet were planted in all 22 samples of the settled window. The targets were 11 cm apart in height and showed zero drift at the replay’s 1 mm resolution. The maximum steady sole-to-target error for the whole ramp-stand case was 0.03 cm. The same feet stayed planted after the right mouse release. |
| Cross-slope run and return | Both profiles completed the same path and returned to rest. The Adaptive replay recorded 14 steady samples on the ramp, including one while travelling at or above 0.35 m/s. The dedicated automated regression also verifies that intentional movement releases an idle plant. |
| Fitted roots | Both profiles completed the approach-to-landing route. The isolated replay seeded Chibi on the fitted root, let her settle, then used ordinary Move along it. Adaptive recorded 66 steady sole samples on LowRootB, with a maximum error of 0.03 cm. The approach run still recorded its steady moving samples on the landing pad. |
| Creek Bank Boulder | The low-edge route registered an Adaptive steady sample on stone collision. The separate top-to-downslope replay registered 70 steady sole samples on the boulder’s raised moss collision, with a maximum error of 0.29 cm. Both rock routes matched Baseline travel. |

The root and boulder support samples above were collected below 0.35 m/s. These clips confirm that Chibi can settle onto the actual root and rock surfaces. Neither replay captured a steady sample on that geometry while moving at or above 0.35 m/s. Keep moving contact through a full stride on roots and rocks as an open playtest check. [Issue #93](https://github.com/NoobletsGaming/strawberry-hollow/issues/93)
