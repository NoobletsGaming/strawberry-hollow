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
