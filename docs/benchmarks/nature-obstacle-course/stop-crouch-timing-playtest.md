# Adaptive stop and crouch playtest

[Paired replay](stop-crouch-timing-playtest.mp4) · [Exact inputs and measurements](stop-crouch-timing-inputs.json)

From the title, choose **Play**, select **Nature Obstacle Course** on the Atlas, and press **Play**. In the pause menu, **Previous** and **Next** move to another checkpoint. Use **Reset to checkpoint** to repeat an attempt.

## Stop from a run and a sprint

On **Flat Reference**, build up a run and release movement. Repeat with Sprint held during the approach. Watch from the side if you want to see the weight transfer. The forward shoe should load while Chibi is still slowing, her torso should lean back slightly, and the second shoe should come down into an easy stance. Try moving again before the stance settles to check that she responds immediately.

## Crouch with a planted foot

At **Gaps and Overhangs**, run through the middle opening without triggering a jump or slide. Watch Chibi's hips move over the loaded shoe as the other leg swings. Try releasing movement beneath the roof, then move out in either direction. Check that she stays low until she clears it and stands up as she exits.

## Matched replay

The video compares the previous Adaptive pose at `797807d` with the revised Adaptive pose using the same fixtures, resets, input events, and cameras. Both captures entered through the normal title and Atlas. Godot 4.7.2 rendered on Apple M1 at 1280 × 720 using Forward Mobile and Metal 4.0. Inputs ran at 60 physics ticks per second, with one frame captured every two ticks for 30 fps normal-speed playback. The focused automated flat replay separately compares the revised Adaptive profile with production Baseline on the original pinned inputs.

| Replay | Observed result |
| --- | --- |
| Release from run and sprint | The front shoe was planted while Chibi was still travelling at 2.24 m/s from a run and 2.20 m/s from a sprint. It landed 9.2 cm and 9.3 cm ahead of the body, respectively. The slight backward lean eased as both shoes settled. The paired runs matched their previous speed, sampled positions, and stop points. |
| Resume mid-stop | The front shoe caught during the release, then let go as movement resumed. Before and after replays matched speed and position. |
| Crouch through the 0.90 m opening | The right and left shoe held on alternating strides at 4.8 m/s. The torso and hips shifted toward each loaded foot. The sampled steady sole errors were 0.3 cm or less. Chibi cleared the opening, stopped beneath it in the separate reverse case, and stood as she exited. |
| Adjacent openings | The 0.50 m lane blocked normal movement, and the 1.30 m lane let Chibi through standing. |
| Ramp, root, and rock recheck | Both shoes stayed planted in all 22 settled ramp samples with right mouse released, at heights 11 cm apart. At LowRootB, 67 steady samples were below 0.35 m/s and one was at 1.04 m/s. At Creek Bank Boulder, all 70 steady samples were below 0.35 m/s. A full moving stride on root and rock remains open for playtest. |

The grounded stop and crouch regression passes 31 assertions. On the pinned flat inputs, the unchanged production Baseline and revised Adaptive both reached the same endpoint and peaked at 4.94 m/s. On the 0.90 m fixture, each shoe held its own target for five weighted samples across the stance, with no target drift and at most 0.19 cm final post-IK sole error during full load.
