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

For hand close-ups, add `--hands --no-images` and use Godot's movie output.
Run the rope twice, once with `--reverse-rope`, to review both directions.
Use `--reverse-view` for the opposite camera side and `--receiver=off` for
the control. For example, from the project root

```sh
godot --path . --script res://tools/launch.gd -- -- --script res://tools/station_pose_audit/station_capture.gd --rendering-method mobile --resolution 1280x720 --fixed-fps 60 --write-movie /tmp/hands.avi -- --hands --no-images --cases=rope,zip,sloth,swing --receiver=on --output=/tmp/hands
```

The trace's `marks` and `events` include process and physics frame numbers
for finding route starts, turns, mounts and releases in the movie. Hand slots
record the measured palm position, +Y axis and finger direction. Active targets
also record the corresponding target axes and angular differences in degrees.
The close-up camera follows the midpoint of available hand targets and falls
back to the actor when no hand target is present. Rope views look along the
route tangent with a slight outward offset, zip and swing views look from the
front, and sloth views look from below the side. Use `--reverse-view` to change
the viewing angle where available.

## Traversal movies

The traversal capture uses the live New Chibi Gym routes from
`tests/test_chibi_traversal_contacts.gd`. Run it through the launcher with a
fresh movie path and output directory. For a side view, use the following
command.

```sh
godot --path . --script res://tools/launch.gd -- -- --script res://tools/station_pose_audit/traversal_capture.gd --rendering-method mobile --resolution 1280x720 --fixed-fps 60 --write-movie /tmp/traversal-side.avi -- --cases=low,medium,high,ledge,wall --view=side --output=/tmp/traversal-side
```

Use `--view=three-quarter` for the second view. The default cases are
`low,medium,high,ledge,wall`, and any subset can be selected with
`--cases=`. The camera follows the actor from the near side and checks the
path for solid obstacles. The Gym supplies the lighting.

For a headless check, omit the movie and rendering options and pass
`--headless` after the launcher's second `--`. The script writes
`traversal.json` with a row per process frame, including the route, input
action, traversal state, actor position and velocity, and camera position.
Hand samples come from the latest completed pose modifier pass. The
`contact_process_frame` and `contact_physics_frame` fields identify that
pass. When a target exists, the sample records the actual hand, receiver
target, support-local anchor transformed to world space, and their errors
in centimetres. Check `seen` and the exit status for missing traversal
states. Use the frame numbers to match cuts in the movie to trace rows.

Each row also contains `skin_clipping` for bars and the ledge. The capture
samples up to 128 imported skin vertices per region, classified by their
bone weights into head, lower body, thigh, shin and shoe. It poses their
weighted influences after the modifier and measures signed distance to the
live collision box. `min_distance_cm` is negative inside the box, and
`inside` counts sampled vertices inside it. `nearest_world` locates the
sample with the smallest distance. The wall route has no selected box.
These are sampled vertex distances to collision geometry. Triangles can
intersect between samples, and the visible obstacle mesh can differ from its
collision box. Review the movie alongside the trace.

For an authored-animation control, append `--bare` and use a separate movie
path and output directory. This disables the entire pose modifier while the
same actor, animation and traversal controller run. The trace marks
`pose_modifier` as `disabled` and omits hand and skin measurements. The
default output directory for this mode is `/tmp/chibi-traversal-audit-bare`.

## Sloth mount movies

The sloth capture follows the live New Chibi Gym approach, jump, catch,
hang, crawl and jump release. The first pass stops directional input during
the catch to show the idle hang. The second keeps moving through the catch.
The camera stays on the same world side and follows the full body. Add
`--reverse` for the alternate angle. Use separate output and movie paths
for each build.

```sh
godot --path . --script res://tools/launch.gd -- -- --script res://tools/station_pose_audit/sloth_capture.gd --rendering-method mobile --resolution 1280x720 --fixed-fps 60 --write-movie /tmp/sloth-ik.avi -- --output=/tmp/sloth-ik
```

The `sloth_frames.json` marks identify the process and physics frames for
each phase, including the player's world position. At 60 FPS the expected
idle phases begin at process frames 20 (approach), 52 (jump), 57 (mounted),
135 (crawl), and 185 (drop). The moving pass begins at 223, 255, 260, 268,
and 328 respectively.
Use the marks from the actual run when comparing movies. The script exits
with a failure if either mount is missed. For a headless check, omit
`--write-movie` and the rendering options and add `--headless` after the
launcher's second `--`.
