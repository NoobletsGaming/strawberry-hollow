# Compact crouch steps under the middle opening

[Back, front, and side replay](compact-crouch-three-angles.mp4)

The replay starts through the title and Atlas into **Nature Obstacle Course**, at the middle 0.90 m opening in **Gaps and Overhangs**. It shows a straight pass and a separate stop and reverse beneath the roof. Each runs at normal speed and half speed. Back and front are relative to the approach, so the runner turns toward the other camera in the reverse case.

The same fixture, input sequence, starting state, three camera offsets and lighting were used for both revisions. macOS capture used Godot 4.7.2, Forward Mobile and Metal 4.0 on an Apple M1 at 1280 × 720, with one frame per 60 Hz physics tick. The comparison uses the previous Adaptive build at `db17607`. Shoe orientation is measured against the walkable support plane. Knee height is measured from the posed pelvis along the floor normal. The sole marker is taken from the rendered pose after the modifier.

## What changed

The free swinging foot now targets up to 10 cm ahead and 12 cm behind the runner along travel, with 1–5 cm target clearance above the sampled walkable surface. The swing ankle pitch and roll use a 20° limit against the sampled plane. The solver prefers at most 75° of knee flexion. If that would send the shoe outside its reach or floor limits, it uses the bounded shoe placement and a lower knee direction. The planted shoe still uses its accepted support target.

In the straight pass, peak visible forward reach of the free shoe fell from 19.5 cm to 10.7 cm and peak lift above the fixture from 21.1 cm to 5.0 cm. The highest free knee went from 10.2 cm above the pelvis to 2.8 cm above it. The paths and speeds of all six matched replays agree within 1 mm and 0.002 m/s at every recorded grounded tick. The adjacent 0.50 m lane still blocks and the 1.30 m lane still passes standing.

The 75° knee-flex target remains a preference when the compact pose cannot meet reach, clearance and knee geometry together. In the focused test, rendered free-sole clearance was 1.0–6.7 cm, pitch reached 18.0° and roll 16.1°. The same test verifies settled plants and that Chibi can stop, reverse and return to standing after exiting the roof.
