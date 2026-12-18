# Chibi contact baseline

This diagnostic instantiates the playable Chibi scene on a synthetic surface.
It changes no game settings. Run it through the launcher from the project root
with a disposable HOME. Use the Mobile renderer for matched pictures.

```sh
HOME=/tmp/243-home godot --headless --path . --script res://tools/launch.gd -- \
  -- --headless --fixed-fps 60 --script \
  res://tools/character_baseline/chibi_contact_baseline.gd -- \
  --suite=all --out=/tmp/243-all
python3 tools/character_baseline/summarize_chibi_contacts.py /tmp/243-all/samples.jsonl
```

For rendered still pairs, omit the child's `--headless` and
`--fixed-fps 60`. Add `--rendering-method mobile` before `--script` and
`--render` after the second separator. Fixed FPS can advance physics before
the rendered frame is captured on a busy renderer. Check `frames.jsonl` for
`matched`, `mismatched` and `dropped` entries and the final capture counts.
Only matched pairs should be used for frame-specific comparisons. `--suite=focus` covers steady travel and transitions.
`--suite=review` selects uphill and downhill walking, and `--suite=landing`
selects the jump and landing. `--suite=quick` runs the uphill pair.
`--suite=cinema --view=rear` or `--view=side` can be combined with Godot's
`--write-movie /absolute/path/view.avi` option. The movie includes an input
label. Run each view separately with the same options.
`--suite=platforms --view=side` records translating and rotating platforms at
walk, jog and run speeds, plus cross-slope jog and run, each with sensing OFF
and default. Use `--fixed-fps 60 --write-movie /absolute/path/platforms.avi`
for the movie and write samples to a separate output directory.

`--suite=body --view=side` compares body alignment OFF and ON with ground
sensing unchanged. Cases 0–11 cover held slides and landing rolls on flat,
uphill and downhill surfaces. Cases 12–15 cover a crest and cross-slope.
Slides and steady travel run for 90 ticks. Rolls run for 145 ticks to include
recovery. The diagnostic roll jump uses 7 m/s initial velocity so the uphill
landing meets the normal roll threshold. The script presses slide while
descending and checks that rolling and subsequent grounded recovery occur.
Body surfaces are static and settle for three physics ticks before each
spawn. Check `jump_velocity`, `sliding`, `rolling` and `grounded` in the
samples. Run with `--fixed-fps 60 --write-movie /absolute/path/body.avi`
for continuous footage, with a separate output directory for samples.
Body samples also record `torso_lean_deg` and `torso_side_deg` from the
world-space direction between `spine_01` and `spine_02`, relative to the
actor's facing and world up. Check `torso_valid` before using them.
The `skin_clearance` field reports the minimum signed distance in metres
from sampled skinned vertices to the fixture plane for each region. Negative
values indicate penetration. It includes belly, back, shoulder, forearm,
hand, head, thigh, calf and shoe. The deterministic sample contains up to
160 vertices per region and uses the imported skin weights and bind poses.
`skin_rest_error_max_m` checks reconstruction at rest on a small subset.
These measurements exclude unskinned accessories and do not establish full
mesh clearance. Use `--view=ground` for a closer ground-level view, or
`--view=side` for the existing gameplay-distance side view.
Add `--actions=off` to run the same cases with only the new action
correction disabled. Other pose layers and the motor remain active.

Samples are taken on the modifier's completion signal, once per physics
frame. The presenter updates stride phase before the ground sensor, then
advances animation after sensing. The sensor can therefore raycast the
previous animation pose. The recorded phase is the current phase, and the
contact is measured after the modifier's writes. Rendered frames are captured
after drawing. `frames.jsonl` records the requested and captured physics frames
when available, along with the process frame and capture status.

Expected stance is a provisional phase estimate, independent of target state.
It uses left contact at phase 0 and right contact at 0.5, with stance lasting
0.60, 0.44 or 0.40 cycles for walk, jog or run. These windows require owner
review and clip inspection. The synthetic plane provides signed sole height
and support-local position. Target normal error is measured against that
plane. A read-only modifier samples the pelvis before the pose modifier.
`pelvis_offset` is the difference between the final and sampled local pelvis
positions, including acting and body alignment. `pelvis_probe_current` indicates
whether both were sampled in the same physics frame. The sampled contact is the preset sole point, which can differ
from the lowest mesh vertex. OFF disables the ground sensor and retains other
pose sources.

The summary reports fully weighted targets at weight ≥ 0.95, nominal swing
locks, nominal double support, and maximum per-step support-local drift
within nominal stance. These are diagnostics and do not establish approved
contact windows or a pass. The fixture does not exercise live station
producers. Its requested speeds are input magnitudes scaled by 4.8 m/s;
resolved speed on a slope can differ.
