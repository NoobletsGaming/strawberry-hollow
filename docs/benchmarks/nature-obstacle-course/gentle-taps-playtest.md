# Gentle taps and idle stance

Open **Play → Nature Obstacle Course** from the title and pause to select **Flat Reference** with **Previous** or **Next**. Use **Reset to checkpoint** to repeat a pass.

- Tap a movement key briefly and release it. One shoe should support Chibi while the other takes a short step. After a pause, check that both heels settle.
- Try several spaced taps, then tap faster and change direction. Chibi should keep moving through a step already underway without bouncing on both feet.
- Tap once and then hold the key into a normal run. On release, watch the front foot catch her weight and both feet settle into a comfortable stance.

Capture uses Godot 4.7.2 on macOS with Apple M1, Forward Mobile and Metal 4.0 at 1280 × 720, with 60 Hz physics and 30 fps playback. The comparison uses the same course route, runner reset positions, input ticks and cameras. Stable support requires an accepted ground contact. Sole tilt uses the rendered ankle and the shoe's rest frame against the floor normal at the end of each case.

[Paired replay](gentle-taps-playtest.mp4) · [Exact inputs and summary measurements](gentle-taps-playtest-inputs.json)

In the isolated four-tick tap, Chibi moved 9.4 cm, the original support shoe held through all three captured moving samples, and the other shoe advanced 6.7 cm before settling. The earlier build lost both steady shoe contacts during that tap. The revised build settled on both soles for the last ten captured frames of each of the six replays, including repeated taps, a direction change, and a backward tap from idle. Both replays matched the body path and speed at all sampled ticks. The paired footage uses the previous Adaptive build at `8e32a79` as the comparison.
