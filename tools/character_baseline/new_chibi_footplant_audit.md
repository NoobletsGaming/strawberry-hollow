# New Chibi footplant audit

Run the live New Chibi Gym through the isolated launcher. The route drives the
real actor on the authored course, with the local player wrapper's physics
input disabled. It walks, jogs and sprints at 1.8, 4.8 and 6.0 m/s requested
speed, stops in the middle of the course, continues to the far flat, turns in place,
returns with a jump and landing, and stops on the near flat. The run speed
uses the same 1.25 multiplier as the player's keyboard sprint. Actual speed
can vary with slopes and acceleration.

```sh
godot --headless --path . --script res://tools/launch.gd -- \
  --headless --fixed-fps 60 --script \
  res://tools/character_baseline/new_chibi_footplant_audit.gd -- \
  --mode=default --view=rear --suite=route --out=/tmp/248-default.jsonl
```

Repeat with `--mode=off` to disable ground sensing. The default uses the
project's default ground-foot mode. The `film` suite stops after the walk
and mid-course hold. For continuous footage, omit the child's `--headless` and
add `--rendering-method mobile --resolution 1280x720 --write-movie
/tmp/248-rear-default.avi` before the child's `--script`. Repeat with
`--view=side` or `--view=low` and both modes. Keep output paths distinct.
The launcher uses a disposable profile.

Each JSONL file begins with metadata and contains stage events, per-pose
samples and a final summary. Samples carry physics and process frame IDs,
stage ticks, requested and resolved speed, position, velocity, facing,
stride phase and grounded/jump state. The camera and caption are diagnostic
only. A sample is taken after the pose modifier completes, once per physics
frame. Rendering and physics frames need not correspond one-to-one outside
the fixed-FPS capture.

Each foot records its measured sole, receiver state, loaded flag, weight and
target token. The triangle index and normal come from the course's authored
vertices and indices, evaluated independently of the sensor ray. The
signed sole height is distance along that face's normal. The flat main deck
uses its independently authored box top and face index -2. An index of -1
means no matching surface was found. `over_3cm` flags a loaded sole more
than 3 cm from the plane. Compare `sole_normal_error_deg` with
`target_normal_error_deg` and `target_plane_error_m` to separate target
sampling from pose alignment. `sole_target_error_m` measures distance to
the target. `support_drift_m` measures horizontal sole displacement in
support space between consecutive loaded samples of the same token.
`support_lateral_drift_m` is the absolute component along the actor's
right direction in support space.
`distinct_normals` requires two loaded feet with normals at least 3 degrees
apart. Loaded state describes the receiver's stance, and is not an
independent animation-phase judgment. OFF may have no loaded targets.
The summary counts diagnostic findings and does not imply owner approval.
`sample_frame_gaps` counts skipped physics frame IDs between samples.
`missing_sole_samples` counts invalid sole measurements in any state, while
`missing_loaded` counts those in the loaded state only.

Use `--speeds=3.2` for the additional matched 3.2 m/s pass, or supply a
comma-separated list of requested speeds between 0.5 and 6 m/s. The default
list is `1.8,4.8,6.0`.

Use `--offset-x=-1.25` or `--offset-x=1.25` to replay a straight route
on either side of the course. The offset is in world metres from the
centerline. It applies to every spawn and repeat, and is recorded in the
metadata and nonzero-offset caption. The default is zero. Values from
-2 to 2 m keep the nominal route inside the strip. Inspect the sampled
face normals at each stop because the local slopes vary along the strip.

Use `--path=straight|diagonal|winding` with either `--suite=film` or
`--suite=route`. Straight is the default. The other paths start by moving
along world -Z, steer through the course with real movement input, and
follow the same curve in reverse on the route return. The film stops at
mid-course. Curved paths allow offsets from -0.6 to 0.6 m to stay within
the strip. The camera follows the actor and the caption identifies the path.

The summary counts loaded ticks for each foot, simultaneous loaded ticks,
distinct face ticks, distinct normal ticks, and loaded sole errors over
3 degrees for each foot. Distinct faces can have similar normals. Each
sample also reports `simultaneous_loaded`, `distinct_faces` and per-foot
`over_3deg` when a face can be measured.
