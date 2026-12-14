# Rooftop Gym (New Chibi)

Choose **Play** from the title screen, select **Rooftop Gym (New Chibi)** in
the Roaming Atlas, then choose **Play**. This solo comparison course uses the
Rooftop Gym layout and starting view with Chibi's new movement. The original
**Rooftop Gym** remains the default destination with its existing runner,
stations, HUD, and **Join by IP** multiplayer route.

The Atlas keeps the stable `character_practice` destination ID so returning
from the new course reselects its postcard. This entry has no
multiplayer join action. Use Reset to return Chibi to the authored starting
position. Both Gyms use the same pause Journal and Rooftop map. The map
shows Chibi’s location and offers travel to the course waypoints.

The small grass-floor practice course with its ramp, raised deck, landing
marker, and low wall remains at
`res://levels/character_playground/character_practice.tscn` as an internal
movement-test fixture. It is no longer an Atlas destination. The collision
notes for that small course appear at the end of the turning section.

## Controls

- **WASD** or the **left stick** moves relative to the camera. Stick tilt moves
  from walking through jogging to running. Hold **Shift** on the keyboard to
  walk at 1.8 m/s. Full movement reaches 4.8 m/s. The touch stick uses the
  same speed range.
- **Space** or gamepad **A** jumps. Hold **C** or **Ctrl**, or gamepad **B**, to
  slide; press it shortly before landing from a jump to roll.
- The mouse starts captured on desktop. Hold **W** and turn the camera to
  steer. Mouse movement, right-stick look and touch look steer the same way
  as Rooftop Gym. Holding or releasing the right mouse button leaves steering
  unchanged. The view stays where you point it.
- Use the mouse wheel, vertical two-finger touchpad scroll, or pinch to zoom.
  Scroll up or pinch outward to move closer; scroll down or pinch inward to
  move farther. Hold **Alt** to show the pointer temporarily; releasing Alt
  captures it again.
- Press **R** or gamepad **Back/View** to reset. Press **Escape**, gamepad
  **Start**, or the touch **Pause** button to open the Journal. Use **Resume**
  to continue or **Return to Atlas** in **Options** to reselect the Rooftop Gym
  (New Chibi) postcard. Pause stops movement and camera zoom.

On a landscape touchscreen, drag the lower-left stick to move, drag the open
right side to look, and use **Jump**, **Slide**, **Reset**, and **Pause** on the
screen. Separate fingers can move, look, and hold an action at the same time.

## Turning and stride

Chibi starts moving immediately. When you steer sideways or reverse course,
she turns smoothly into the new path from the first step, even on short
key taps, and moves with a forward stride. Release or change direction
to interrupt the turn.
Chibi’s body turning never steers the camera.

On a sharp change of direction, Chibi bends into the supporting leg and
pushes off toward the new path. At a run, she carries the lean through
successive corners and steadies her gaze. She brings her chest back upright
when she brakes.
These movements can be interrupted immediately. Stride timing follows actual
ground speed. In a straight run at full speed, Chibi takes a compact step
about every 200 ms.
In the internal small-course fixture, when Chibi cannot fit under the raised
platform, her feet settle while you hold the direction. Steer away to move
again. Running or jumping nearly straight into its low wall keeps Chibi facing
it, even with a slight sideways tilt of the stick. Steer diagonally to move
along the wall, or steer away to leave it.

Chibi bends her knees just before takeoff, with 50 ms of preparation on
level ground. A tap is enough to jump and you can keep steering through
the takeoff. If she reaches an edge during preparation, she jumps as the
ground falls away.

## Rooftop station support

The New Chibi route keeps the Rooftop Gym fixtures for comparison. The player
can run, turn, jump, steer the camera, pause, reset, and return to the Atlas.
The new Chibi does not use the runner-only station abilities yet: trampoline
bounce, balance and perch, rope swing and line travel, tower climbing,
swimming, and wind-tunnel launching are unavailable. Ordinary course collision
still applies. Falling below the course or entering the pool safely returns
Chibi to the authored start. The station abilities are tracked in [Gemini
Neon (#231)](https://github.com/NoobletsGaming/strawberry-hollow/issues/231).
