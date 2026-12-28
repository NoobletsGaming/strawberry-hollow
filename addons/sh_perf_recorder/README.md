# sh_perf_recorder

A clock-driven performance flight recorder for Godot 4.8. It keeps a bounded
history of callback intervals, accepts measured spans from the caller, and
collects a short window around a hitch or manual mark. The owner supplies all
timestamps and context. The recorder has no scene-tree processing, UI,
autoloads, plugin registration, or file writes.

Addon version **0.1.0**. Report schema version **1**. The addon requires Godot
4.8 and has no addon dependencies. Copy `addons/sh_perf_recorder/` to the same
path in another project. The runtime script can be preloaded directly without
registering a global class.

## Quick start

```gdscript
const Recorder := preload("res://addons/sh_perf_recorder/perf_recorder.gd")

var recorder := Recorder.new()

func begin() -> void:
	recorder.start(60, {"device_class": "desktop", "renderer": "mobile"})

func observe_callback() -> void:
	recorder.sample(Time.get_ticks_usec(), {"level": "training"})

func observe_load() -> void:
	var began := Time.get_ticks_usec()
	# Perform the work being measured here.
	recorder.event("scene_attach", began, Time.get_ticks_usec())

func finish() -> void:
	recorder.stop()
	var report := {"summary": recorder.summary(), "captures": recorder.captures()}
	var json := JSON.stringify(report)
	print(json)
```

Call `observe_callback()` once per main-loop callback while recording.
Record a span after the measured operation returns. The timestamps for
samples, events and marks must share the same monotonic microsecond clock.
Call `gap()` once at the start of a suspend, focus gap or other intentional
pause. The next callback establishes a fresh baseline. It finalizes a pending capture as interrupted.
`stop()` also finalizes a pending capture, marking it interrupted if its
post-trigger window is incomplete. `captures()` returns detached snapshots of
completed captures. Use `mark(now_us)` for a manual capture even when the
interval is below the threshold. The caller decides when to run the recorder,
where to display the report and whether to serialize it.

Establish the first sample before recording spans or marks so that it sets the
session origin. Use increasing callback timestamps. Repeated or backward
callback timestamps do not produce intervals. Span timestamps may precede
their delivery.

## Public API

| Method | Purpose |
| --- | --- |
| `start(fps: int, metadata: Dictionary = {}) -> bool` | Start a fresh session at 30 or 60 FPS. An unsupported target returns false without changing the current session. |
| `sample(now_us: int, context: Dictionary = {}) -> void` | Record the elapsed time since the preceding callback. The first callback establishes the time baseline. |
| `event(id: String, start_us: int, end_us: int) -> void` | Record a measured span using the same clock as the samples. |
| `mark(now_us: int) -> void` | Request a manual capture at the given time. |
| `gap() -> void` | Reset the callback baseline at a lifecycle gap. |
| `stop() -> void` | End the session. |
| `captures() -> Array` | Retrieve the bounded capture records. |
| `summary() -> Dictionary` | Retrieve session statistics and capture counters. |

Context may contain `level` as an identifier, `player_position` and
`camera_direction` as `Vector3` values or null, and `metrics` as a dictionary
of named samples. A metric has a numeric or null `value`, a `source`
identifier and an `age_us` age. Supply null for unavailable values and record
their source and age when known. The recorder stores vectors as numeric arrays
for JSON compatibility. Up to 12 metrics are retained per sample. The recorder
compares each input with its sanitized snapshot and reuses the snapshot when
the values match. Changes to the caller's dictionary do not alter older samples.

Metadata accepts `build`, `revision`, `godot_version`, `device_class`, `os`,
`gpu`, `renderer`, `driver`, `viewport`, `display_resolution`, `scale`,
`preset`, `effective_fps`, `refresh_hz` and `vsync`. Dimensions can be
provided as two numeric components. Use short identifiers and safe scalar
values. Keep personal paths, device identifiers, save data and free text out
of all inputs.

## Reading a capture

A hitch triggers at twice the target frame budget. Three successive
intervals above 125% of budget trigger a sustained capture. Overlapping
triggers merge into the current window. A window starts five seconds before
the first trigger and extends up to two seconds after the latest trigger,
with a ten-second limit after the first trigger. A manual mark can trigger
below budget.

The sample and event rings hold at most 2,048 samples and 512 spans. The
recorder retains five completed captures and up to 64 trigger records per
capture. It counts evicted captures and suppressed slow episodes. Read the
truncation and interruption flags before interpreting a report. Session
quantiles use a fixed histogram and are marked approximate.

A callback interval measures time between callbacks. It does not measure
screen presentation or GPU duration. A measured event with `relation` set to
`overlap` intersects the capture's worst interval. The worst interval is
tracked from the triggering frame onward, excluding independent earlier
pre-roll hitches. A sustained trigger also considers the three intervals that
caused it. A `nearby` event falls within the capture window without intersecting
that interval. Neither proves causation. When there is no measured overlap, the cause remains unknown. Use
a Godot profiler or a matched platform trace to investigate further. Do not
add overlapping spans or infer GPU time by subtraction.

### Schema version 1

`summary()` returns `schema_version`, `active`, `target_fps`, `budget_ms`,
`duration_us`, `frame_count`, `median_ms`, `p95_ms`, `p99_ms`, `worst_ms`,
`over_budget_count`, `capture_count`, `evicted_capture_count`,
`suppressed_capture_count`, `gap_count`, `quantiles_approximate` and
`metadata`. Durations ending in `_us` use microseconds. Values ending in
`_ms` use milliseconds.

Each capture includes `schema_version`, `trigger`, `trigger_us`, `start_us`,
`end_us`, `trigger_count`, `triggers`, `triggers_truncated`, `worst_ms`,
`worst_start_us`, `worst_end_us`, `interrupted`, `samples_truncated`,
`events_truncated`, `samples` and `events`. A trigger contains `type`,
`time_us` and `frame`. A sample includes `frame`, `time_us`, `elapsed_us`,
`level`, `player_position`, `camera_direction` and `metrics`. An event
includes `id`, `start_us`, `end_us` and `relation`. Capture and event
timestamps are relative to the session clock origin. The summary duration
includes gaps between observed timestamps.

[report.schema.json](report.schema.json) describes the JSON wrapper
`{"summary": ..., "captures": ...}`. Both `summary()` and `captures()` carry
the schema version in their records.

Readers should check `schema_version` before interpreting a report and
ignore fields they do not recognize. Version 0.1.0 establishes schema 1.
Breaking API or schema changes will be documented with migration guidance
when introduced. Existing reports remain interpretable with their original
schema version.

## Standalone example and checks

The example simulates 16 ms callbacks with two 100 ms stalls, separated by
more than five seconds. An 80 ms measured scene attachment overlaps the first
stall. The second has no measured overlap and its cause remains unknown.

From a clean Godot 4.8 project containing the addon, import once and run the
example in a disposable user profile. In Strawberry Hollow, the launcher
provides the disposable profile.

```sh
godot --headless --editor --import --path .
godot --headless --path . --script res://tools/launch.gd -- -- --headless --script res://addons/sh_perf_recorder/examples/synthetic_timeline.gd
```

The second command uses Strawberry Hollow's launcher. Outside Strawberry
Hollow, run `godot --headless --path . --script
res://addons/sh_perf_recorder/examples/synthetic_timeline.gd` with an isolated
Godot user-data environment. The example prints the measured overlap and the
unknown cause, and exits nonzero if they are not distinguished. Add
`-- --json` to the example's arguments to emit the complete report on a
single `REPORT_JSON` line.

From Strawberry Hollow, run the addon checks through the test runner.

```sh
godot --headless --path . --script res://tests/run_all.gd -- --filter perf_recorder
```

The boundary test rejects dependencies outside the addon and direct file I/O.
The portability test imports a clean project, runs the example and boundary
check with isolated user data, and confirms a seeded game dependency fails
the boundary check. The test fixture includes only the addon and the minimal
launcher and test scaffolding.
