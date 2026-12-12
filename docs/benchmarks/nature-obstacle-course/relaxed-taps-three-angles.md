# Relaxed short-step settle

[Back, front, and side replay](relaxed-taps-three-angles.mp4)

From the title, select **Play**, choose **Nature Obstacle Course** on the Atlas, and use **Flat Reference** in the pause menu. Try a light tap of W, followed by three spaced taps. Watch the second step from the side. The right shoe supports her while the left travels forward. By the time she stops, the left shoe has landed and the two shoes rest slightly staggered.

The video shows one tap and then three spaced taps, each at normal and half speed. The replay entered through the title and Atlas on macOS with Godot 4.7.2, Forward Mobile and Metal 4.0 on Apple M1 at 1280 × 720. The camera starts at the same fixed back, front, and side positions used in the previous review. Every view resets the runner to `(0, 0.22, 22.75)` and lets her settle for 32 physics ticks. Each W press lasts four ticks. The three-press replay uses 14 neutral ticks between presses. Each frame comes from a 60 Hz physics tick. Half speed replays the same captured frames.

The previous Adaptive build at `1b72fca` and the revised build followed the same sampled path and speed. During the second tap, steady support went from five of seven moving samples to seven of seven. The largest movement of either rendered sole in the nine ticks after coming to rest went from 15.2 cm to 0.1 cm. With the short release blend, the swinging shoe moved 2.1 cm on the first frame of the second step and 3.1 cm on the first frame of the third.
