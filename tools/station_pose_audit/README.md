# Station contact audit

The capture runs the New Chibi Gym beam, rope, pole, zip line, sloth line,
swing and trampoline routes with the live station interactor and pose
modifier. Inputs and starting positions follow the Gym integration tests in
`tests/test_chibi_station_*.gd`. The pole route pauses briefly at each perch.
The trampoline route holds Jump for three launches, then moves toward the
high deck.

Run from the project root through the disposable launcher. The following
commands use `godot` for the installed Godot 4.7.2 executable.

```sh
godot --headless --path . --script res://tools/launch.gd -- -- --headless --fixed-fps 60 --script res://tools/station_pose_audit/station_capture.gd -- --atlas --no-images --receiver=both --output=/tmp/station-audit
```

For rendered side-follow images, omit `--no-images` and select the renderer
and resolution. Use a fresh output directory for each run.

```sh
godot --path . --script res://tools/launch.gd -- -- --script res://tools/station_pose_audit/station_capture.gd --rendering-method mobile --resolution 1280x720 --fixed-fps 60 -- --atlas --cases=beam,rope --receiver=on --output=/tmp/station-audit-view
```

`--atlas` enters through Title, Play and the New Chibi Atlas destination.
Without it the Gym opens directly. `--entry-only` stops after entry.
`--cases=` accepts a comma-separated list of `beam,rope,pole,zip,sloth,swing,trampoline`.
`--receiver=on`, `off` or `both` controls the station's optional pose
receiver. The pose modifier and ordinary ground sensing remain active in the
off control. The default runs both modes.
`--reverse-view` swaps the camera side. `--turn-at=4.2` changes the rope
turn threshold in metres and defaults to 4.2. `--reverse-rope` starts on
the opposite pad and crosses the bend in reverse, using the right hand.
It uses the authored bend boundary for the turn. For example, append
`--cases=rope --reverse-rope --reverse-view` to a capture command.
Each route resets the camera yaw and suppresses player mouse input during
the scripted run.

The `contacts.json` file contains outcomes, station events and one row per
observed physics tick after the modifier. Outcomes include endpoint position
and velocity, floor and station state, peak heights and progress, entered
supports, release reasons and loaded/free slot counts. Sloth records forward
and reverse distances, swing records the flip window and release kind, and
trampoline records launch peaks.

Rows identify the receiver setting and its actual availability, capture index,
physics and process frames, movement and animation state, position and
velocity. Each slot records its state, weight, token, transfer and loaded
flags. When a target exists, the row also records its source and intent.
Measured contact error uses the receiver's effective world target.
`support_expected` and `support_error_cm` independently use the support's
current transform and the target's local transform when the support exists.
A released target may retain a cached world pose. Loaded station contacts
require a held slot and station source. Review acquiring, transferring and
releasing slots separately. Locked and soft-brace held samples are counted
separately in the outcome metrics.

The audit writes the trace before returning a failure status for a route
that misses its expected gameplay outcome. Check `failures` and each
outcome's `success` field when reviewing a capture.

Images are sampled every six route iterations and named by route, receiver
setting and iteration. Rendering and readback can change elapsed time.
Use the recorded frame numbers when matching images to rows. The images
are diagnostic stills and do not provide time-accurate playback. A post or
the character can obscure a hand in some views. Repeat with
`--reverse-view` or a different `--turn-at=` value to inspect the other side.
