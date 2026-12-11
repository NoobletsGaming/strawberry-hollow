# Ramp and uneven-ground playtest

[See the ramp correction and terrain recheck](ramp-foot-plant-recheck.md) for updated results. This page preserves the original review captures.

[Paired replay](als-grounded-playtest.mp4) · [Exact inputs and measurements](als-grounded-playtest-inputs.json) · [Original Checkpoint 2 comparison](adaptive-comparison.md)

Open **Title → Play → Roaming Atlas → Nature Course**. In the **Course** pause page, choose a checkpoint and reset before each run. The normal visit uses Adaptive. For Baseline, launch the same build with `godot --path . -- --nature-baseline`.

1. **Stand sideways on a ramp.** From **Steps and Grades**, walk to the middle of the 30° ramp, the second measured ramp from the left when looking toward the far end of the course. Turn across the slope and release movement. Check whether each shoe reaches its own height and holds that contact while the pelvis and knees adjust. Repeat with right mouse held and the camera looking across the ramp.
2. **Run across the ramp at roughly constant elevation.** Start near one side of that ramp and run across its width without aiming up or down the slope. Brake, then run back across. Check that stride picks up with travel and settles when Chibi stops. Use the reversal to judge steering, and watch the loaded shoe as the other swings.
3. **Traverse roots and rocks.** From **Roots and Branches**, turn back toward the ramps to reach the approach side of the fitted roots. Cross toward the moss arch, then try an angled approach. For the rock check, reset at **Gaps and Overhangs**, head left toward the moss-topped Creek Bank Boulder, and try stepping along its low edge. Follow the loaded shoe on each surface as the hips shift and the other shoe swings. The rock replay starts on the low edge to isolate that contact.

## Recorded outcomes

Both profiles used gameplay build `14996e8`, the shipped course, the same starting positions, fixed inspection cameras and scripted inputs. Runs used Godot 4.7.2 Forward Mobile on Apple M1 and Metal at 1280 × 720 and 60 physics ticks per second. The video plays at normal speed with a Baseline/Adaptive split view. Steady samples come from the runner’s planted-foot state with a measured target and post-IK sole. Downward rays show which surface was under each shoe.

| Case | What the replay showed |
| --- | --- |
| Stand sideways on a ramp · 0:00 | The two ground heights differed by 11 cm. In ordinary idle, the downhill shoe stayed about 9 cm above the ramp in both profiles. Holding right mouse gave Adaptive a steady uphill plant. The downhill shoe moved closer but still sat about 5 cm above the ramp after IK. The dual-foot settle and hold check remains open. |
| Run across the ramp · 0:02.87 | Both profiles moved 0.84 m on the outbound pass at the same elevation, braked to rest and responded to the return input. Gait phase advanced with travel and stopped advancing during the pause. One steady ramp contact per profile was recorded on the return. Adaptive was 0.85 cm from its target for that sample. Watch repeated plants during free play to judge cadence and contact consistency. |
| Traverse roots and rocks · 0:04.10 for roots and 0:05.33 for rock | Both profiles crossed the roots and took the same short route off the boulder’s low edge. The inspection views and sole rays show the shoes passing over the roots and rock. The two steady root-route samples per profile came from the landing pad. The capture established no steady plant on the roots or the boulder itself. This contact check remains open. |

The original comparison’s **Slope and cross-slope** and **Irregular roots** shots provide the normal gameplay-camera views. The new replay adds the isolated sideways stand, a level cross-ramp pass and a close inspection of the boulder. Use the original **Walk, run, brake** and **Sprint, reverse, turn** shots to review speed changes alongside the ramp and uneven-ground checks. [Original comparison](adaptive-comparison.md)

ALS v4 provides a reference for speed-driven stride and playback, separate foot sampling and locking, and pelvis adjustment. The two open contact checks are recorded for owner review on the implementation issue. [Stride and playback reference](https://github.com/PanicPetal/ALS-Community/blob/d044fcd9da572212be8de76f4d248063695a38d2/Source/ALSV4_CPP/Private/Character/Animation/ALSCharacterAnimInstance.cpp#L663-L696) · [Foot and pelvis reference](https://github.com/PanicPetal/ALS-Community/blob/d044fcd9da572212be8de76f4d248063695a38d2/Source/ALSV4_CPP/Private/Character/Animation/ALSCharacterAnimInstance.cpp#L310-L467) · [Issue #93](https://github.com/NoobletsGaming/strawberry-hollow/issues/93)
