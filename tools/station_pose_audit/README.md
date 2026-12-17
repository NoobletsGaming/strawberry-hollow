# Station contact audit

The capture runs the New Chibi Gym beam and rope routes with the live
station interactor and pose modifier. It records contact transforms after the
modifier completes and samples side-follow images during the route.

Run from the project root through the disposable launcher.

```sh
godot --path . --script res://tools/launch.gd -- -- --script res://tools/station_pose_audit/station_capture.gd --rendering-method mobile --resolution 1280x720 -- --atlas --output=/tmp/station-audit
```

The `--atlas` option enters through Title, Play and the New Chibi atlas
destination. Without it the Gym scene opens directly. Add `--entry-only`
to check the entry route alone.

The JSON records unique physics ticks observed at modifier completion.
Contact error compares the modifier's post-write contact with the support's
current transform multiplied by the station's local target. This measures
the solve against the supplied target. The target's timing and placement
still require visual and independent route review. Held state, intent and
weight must be considered together when evaluating loaded contact.

The PNGs are sampled side-follow views every six harness iterations.
Rendering and readback can change elapsed time, so these images do not
constitute a time-accurate playback. The post or character can obscure a
hand in some views.
