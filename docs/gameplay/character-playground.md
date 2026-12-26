# Rooftop Gym (New Chibi)

Choose **Play** from the title screen, select **Rooftop Gym (New Chibi)** in
the Roaming Atlas, then choose **Play**. This solo comparison course uses the
Rooftop Gym layout and starting view with Chibi's new movement. The original
**Rooftop Gym** remains the default destination with its existing runner,
stations and HUD. Its existing **Join by IP** route is available with LAN
enabled in developer settings.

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
  from walking through jogging to running. Full movement reaches 4.8 m/s.
  Hold **Shift** or click and hold the **left stick** to sprint at 6 m/s. Pale
  wind trails appear behind Chibi at sprint speed and fade as she slows. The
  touch stick uses the same analog speed range. Hold **Grip** (**Left Shift** / **RT** / touch
  **GRIP**) to catch a swing or pole perch. Balance stations accept a walking
  approach without Grip.
- **Space** or gamepad **A** jumps. Near a clear obstacle or ledge, **Jump**
  also triggers vaulting, mantling, climbing up from a ledge hang, or kicking
  off a wall run. Hold **C** or **Ctrl**, or gamepad **B**, to slide, cancel an
  active traversal or drop from a ledge/wall run, or press it shortly before
  landing from a jump to roll. Once attached to a station, releasing **Grip**
  leaves Chibi attached. Press **Jump** to backflip from the rope swing or
  **Slide** for a clean fall.
- In water, move down the bank to wade and begin swimming in the deep basin.
  Steer with the same movement and camera controls. Hold **Slide** to dive or
  **Jump** to rise, including with the landscape touch buttons. Release movement
  to glide to a stop. Swim toward a shallow bank to regain footing and walk out.
  At the surface, swim into a reachable pool edge and hold **Jump** to pull
  yourself up. Chibi keeps the mask on until both hands are free.
  In a roofed tunnel the camera moves closer and **Jump** only raises Chibi
  as far as the roof allows. The camera eases back to your chosen zoom on exit.
- Chibi’s forehead goggles move over her eyes and the snorkel deploys when
  swimming begins. They stay fitted at the surface and underwater, then retract
  as she returns to wading. Reset restores the dry gear pose.
- The mouse starts captured on desktop. Hold **W** and turn the camera to
  steer. Mouse movement, right-stick look and touch look steer the same way
  as Rooftop Gym. Holding or releasing the right mouse button leaves steering
  unchanged. The view stays where you point it.
- Use the mouse wheel, vertical two-finger touchpad scroll, or pinch to zoom.
  Scroll up or pinch outward to move closer; scroll down or pinch inward to
  move farther. Hold **Alt** to show the pointer temporarily; releasing Alt
  captures it again.
- Press **M** or **D-pad up** for the Map, **J** or **D-pad down** for the
  Journal, and **I** or gamepad **Y** for the inventory. Once the Journal is
  open, the D-pad moves between its controls.
- Press **R** or gamepad **Back/View** to reset. Press **Escape**, gamepad
  **Start**, or the touch **Pause** button to open the Journal. Use **Resume**
  to continue or **Return to Atlas** in **Options** to reselect the Rooftop Gym
  (New Chibi) postcard. Pause stops movement and camera zoom.

On a landscape touchscreen, drag the lower-left stick to move, drag the open
right side to look, and use **Jump**, **Slide**, **Grip**, **Reset**, and
**Pause** on the screen. Separate fingers can move, look, and hold an action at
the same time.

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
On slopes and moving platforms, her supporting foot follows the surface as
the other foot lifts. Standing on a moving platform carries her with it.
During a slide she lowers onto a forearm with one leg bent, then rises toward
the next step. A landing roll tucks across her shoulder and back before she
returns to a crouch and stands. Her pose follows the slope under her.
In the internal small-course fixture, when Chibi cannot fit under the raised
platform, her feet settle while you hold the direction. Steer away to move
again. Running or jumping nearly straight into its low wall keeps Chibi facing
it, even with a slight sideways tilt of the stick. Steer diagonally to move
along the wall, or steer away to leave it.

Chibi bends her knees just before takeoff, with 50 ms of preparation on
level ground. A tap is enough to jump and you can keep steering through
the takeoff. If she reaches an edge during preparation, she jumps as the
ground falls away.

## Adaptive traversal

Away from authored station interactions, Chibi responds to obstacles, ledges,
and vertical walls through the generic `ShTraversalController` pipeline (driving
`ShCharacter3D` external control with optional `#129` `ShPoseReceiver`
`Source.TRAVERSAL` hand locks):

- **Vault & Mantle (Zone 1: `VaultBar_Low`, `VaultBar_Med`, `VaultBar_High`)** —
  Press **Jump** while approaching a clear obstacle. Low thin bars trigger a
  two-hand **Kong Vault**, medium thin bars trigger a one-hand **Speed Vault**,
  and taller or deeper ledges trigger a two-hand pull-up **Mantle** onto the top
  surface. Blocked top clearance, steep surfaces, or unlandable tops safely
  reject and keep ordinary movement control.
- **Ledge Catch, Hang, Shimmy & Climb-Up (Zone 2: `LedgeFlat_180`, and
  `LedgeGripLips`: the 15° `LedgeSlope_15` and the 8 cm `LedgeStep_8cm`)** —
  Jump toward a higher reachable ledge to catch and hang with two-hand contact.
  Each hand grips the lip directly under it, so on a sloped or stepped lip one
  hand sits lower than the other, and the lower hand catches a moment first.
  Steer left or right along the edge to **Shimmy** hand over hand: one hand
  stays planted while the other lifts and re-grips further along. Press
  **Jump** (or steer forward) to **Climb Up**, or press **Slide** (or steer
  away) to drop cleanly.
- **Wall Run & Wall Kick (Zone 2: `WallRun_Left1`, `WallRun_Right1`,
  `WallRun_LandingPad`)** — Jump alongside a tall vertical wall at running speed
  while steering forward along it to latch into a **Wall Run**. Press **Jump**
  mid-run to **Wall Kick** across to an opposite wall or landing pad; re-latching
  the same wall is prevented until Chibi lands. Pressing **Slide**, steering
  away, or running past the end of the wall exits cleanly.
- **Station Priority, Cancellation & Reset** — Authored Rooftop Gym stations
  (`ParkourStationInteractor`) always take priority over adaptive traversal.
  Pressing **Slide**, resetting (`R` / `Back` / touch `Reset`), or losing the
  supporting obstacle releases hand locks and restores normal control safely.

## Rooftop station support

The New Chibi route keeps the Rooftop Gym fixtures for comparison. The player
can run, turn, jump, steer the camera, pause, reset, and return to the Atlas,
and use the supported Aerial Apparatus and course stations through the shared
station capability pipeline (`ParkourStationInteractor` driving `ShCharacter3D`
with optional `#129` `ShPoseReceiver` foot/hand IK):

- **Trampoline (`Trampoline_01`)** — Landing on the mat launches Chibi upward;
  holding Jump reaches a higher rebound, and Slide/roll exits cleanly.
- **Pole perch & hop (`ParkourPole_01..05`)** — Hold **Grip** as you jump onto
  pole caps to perch with foot lock. Release **Grip** to stay perched, steer
  and press **Jump** to hop between poles or jump off, or press **Slide** to drop.
- **Balance rope (`BalanceRopePractice`) & balance beam (`BalanceBeam_01`)** —
  Walk onto either apparatus from either end to balance. Move around the
  rope's corner post, stop by releasing movement, or **Jump** or **Slide** off.
- **Zip line (`ZipLine_01`) & sloth line (`SlothLine_01`)** — Jump into the
  overhead line trigger to latch and ride along the sagging cable; Jump or Slide
  releases cleanly.
- **Rope swing (`RopeSwing_01`)** — Hold **Grip** within reach to catch and
  swing. Releasing **Grip** keeps Chibi attached. Press **Jump** for a 360°
  backflip launch or **Slide** for a clean fall.
- **Moving platform (`TranslatingPlatform`)** — Passive carry with stable idle
  footing and normal walk/jump departure.

Crouch/crawl, tower climbing, `RotatingGrip`, and wind-tunnel
launching remain deferred to follow-up work.
Ordinary course collision still applies. Falling below the course returns Chibi
to the authored start. The original
**Rooftop Gym** remains available for solo play. For developer LAN testing,
press the title strawberry three times and turn on **Enable LAN** in
Title Options → Developer for each process.
