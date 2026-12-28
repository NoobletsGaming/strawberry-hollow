extends "res://tests/sandboxed_test.gd"
## Deterministic tests for the clock-driven recorder. No wall clock or renderer is used.
##
## godot --headless --path . --script res://tests/run_all.gd -- --only addons/sh_perf_recorder/tests/test_perf_recorder.gd

const Recorder := preload("res://addons/sh_perf_recorder/perf_recorder.gd")
const ORIGIN := 10_000_000

var _checks := 0
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + message)
	return condition


func _run() -> void:
	_thresholds()
	_sustained()
	_window_and_events()
	_merge_and_manual()
	_separate_hitches()
	_gaps_and_stop()
	_gap_segments()
	_bounded()
	_overfull_capture()
	_summary_and_json()
	_safe_inputs()
	print("=== PERF RECORDER: %d checks, %d failures ===" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _advance(recorder, now_us: int, duration_us: int, step_us := 16_000) -> int:
	var end_us := now_us + duration_us
	while now_us < end_us:
		now_us = mini(now_us + step_us, end_us)
		recorder.sample(now_us)
	return now_us


func _delta(recorder, now_us: int, elapsed_us: int) -> int:
	var next_us := now_us + elapsed_us
	recorder.sample(next_us)
	return next_us


func _only_capture(recorder, label: String) -> Dictionary:
	var captures: Array = recorder.captures()
	if not _check(captures.size() == 1, "%s produces one completed capture, got %d" % [label, captures.size()]):
		return {}
	return captures[0]


func _thresholds() -> void:
	# Integer microseconds on either side of the exact 1/fps and 2/fps boundaries.
	for fps in [30, 60]:
		var recorder := Recorder.new()
		recorder.start(fps)
		var now_us := ORIGIN
		recorder.sample(now_us)
		var under_budget := floori(1_000_000.0 / fps)
		var over_budget := under_budget + 1
		var below_hitch := floori(2_000_000.0 / fps)
		var hitch := below_hitch + 1
		now_us = _delta(recorder, now_us, under_budget)
		now_us = _delta(recorder, now_us, over_budget)
		now_us = _delta(recorder, now_us, under_budget)
		now_us = _delta(recorder, now_us, below_hitch)
		now_us = _delta(recorder, now_us, under_budget)
		now_us = _advance(recorder, now_us, 2_100_000)
		_check(recorder.captures().is_empty(), "%d FPS: a single interval below twice budget does not trigger" % fps)
		var before: Dictionary = recorder.summary()
		_check(before.over_budget_count == 2, "%d FPS: only the two intervals above budget were counted" % fps)
		now_us = _delta(recorder, now_us, hitch)
		_advance(recorder, now_us, 2_100_000)
		var capture := _only_capture(recorder, "%d FPS boundary hitch" % fps)
		if not capture.is_empty():
			_check(capture.trigger == "hitch", "%d FPS: twice-budget interval is a hitch" % fps)
			_check(is_equal_approx(float(capture.worst_ms), hitch / 1000.0),
				"%d FPS: the measured interval is kept without smoothing" % fps)
		recorder.stop()


func _sustained() -> void:
	for fps in [30, 60]:
		var recorder := Recorder.new()
		recorder.start(fps)
		var now_us := ORIGIN
		recorder.sample(now_us)
		var below := floori(1_250_000.0 / fps)
		var above := below + 1
		for i in 3:
			now_us = _delta(recorder, now_us, below)
		for i in 2:
			now_us = _delta(recorder, now_us, above)
		# An interval at or below 125 percent resets the consecutive count.
		now_us = _delta(recorder, now_us, below)
		for i in 2:
			now_us = _delta(recorder, now_us, above)
		now_us = _advance(recorder, now_us, 2_100_000)
		_check(recorder.captures().is_empty(), "%d FPS: two slow intervals and a reset do not trigger" % fps)
		for i in 3:
			now_us = _delta(recorder, now_us, above)
		_advance(recorder, now_us, 2_100_000)
		var capture := _only_capture(recorder, "%d FPS sustained" % fps)
		if not capture.is_empty():
			_check(capture.trigger == "sustained", "%d FPS: three consecutive slow intervals trigger" % fps)
		recorder.stop()


func _window_and_events() -> void:
	var recorder := Recorder.new()
	recorder.start(60, {"build": "synthetic"})
	recorder.sample(ORIGIN)
	var now_us := _advance(recorder, ORIGIN, 6_000_000)
	# Events are supplied on completion using absolute monotonic times.
	recorder.event("old_work", ORIGIN + 100_000, ORIGIN + 200_000)
	recorder.event("nearby_work", ORIGIN + 5_500_000, ORIGIN + 5_600_000)
	recorder.event("finished_before_hitch", now_us - 1_000, now_us)
	recorder.event("scene_attach", now_us + 10_000, now_us + 90_000)
	now_us = _delta(recorder, now_us, 100_000)
	# A post-trigger event is retained as nearby evidence.
	recorder.event("recovery", now_us + 100_000, now_us + 110_000)
	_advance(recorder, now_us, 2_100_000)
	var capture := _only_capture(recorder, "100 ms synthetic stall")
	if capture.is_empty():
		return
	_check(capture.trigger_us == 6_100_000, "Trigger time is relative to the session origin")
	_check(is_equal_approx(float(capture.worst_ms), 100.0), "The actual 100 ms stall is preserved")
	var samples: Array = capture.samples
	if _check(not samples.is_empty(), "Window contains samples"):
		var first_time: int = samples[0].time_us
		var last_time: int = samples[-1].time_us
		_check(first_time >= 1_100_000 and first_time <= 1_116_000,
			"Lead-in starts at five seconds before the trigger (%d)" % first_time)
		_check(last_time >= 8_084_000 and last_time <= 8_216_000,
			"Recovery extends through approximately two seconds after the trigger (%d)" % last_time)
		var found_spike := false
		for sample in samples:
			if sample.elapsed_us == 100_000:
				found_spike = true
		_check(found_spike, "The triggering sample is in the capture")
	var relations := {}
	for event in capture.events:
		relations[event.id] = event.relation
	_check(not relations.has("old_work"), "Events outside the window are discarded")
	_check(relations.get("scene_attach") == "overlap", "A measured span overlapping the hitch is labelled overlap")
	_check(relations.get("nearby_work") == "nearby", "A prior event is labelled nearby")
	_check(relations.get("finished_before_hitch") == "nearby", "A span ending at hitch start does not overlap")
	_check(relations.get("recovery") == "nearby", "A recovery event is labelled nearby")
	recorder.stop()


func _merge_and_manual() -> void:
	var recorder := Recorder.new()
	recorder.start(60)
	recorder.sample(ORIGIN)
	var now_us := _advance(recorder, ORIGIN, 1_000_000)
	# Manual marks work even when every interval is under budget.
	recorder.mark(now_us)
	now_us = _delta(recorder, now_us, 100_000)
	now_us = _advance(recorder, now_us, 500_000)
	recorder.mark(now_us)
	now_us = _advance(recorder, now_us, 2_100_000)
	var capture := _only_capture(recorder, "Manual mark merged with a hitch and another mark")
	if not capture.is_empty():
		_check(capture.trigger == "manual", "The first trigger identifies the merged capture")
		_check(capture.trigger_count == 3, "All three triggers are counted")
		_check(capture.triggers.size() == 3, "All three trigger records are retained")
		_check(is_equal_approx(float(capture.worst_ms), 100.0), "Merged capture retains the worst interval")
		_check(capture.end_us >= 3_600_000, "A later mark extends recovery")
	# Wait until the earlier hitch has left the five-second lead-in.
	now_us = _advance(recorder, now_us, 5_000_000)
	recorder.mark(now_us)
	_advance(recorder, now_us, 2_100_000)
	var captures: Array = recorder.captures()
	if _check(captures.size() == 2, "A mark after recovery makes a second capture"):
		_check(captures[1].trigger == "manual", "A manual-only capture needs no slow interval")
		_check(captures[1].worst_ms < 16.7, "A manual capture preserves ordinary intervals")
	recorder.stop()


func _separate_hitches() -> void:
	var recorder := Recorder.new()
	recorder.start(60)
	recorder.sample(ORIGIN)
	var now_us := _advance(recorder, ORIGIN, 1_000_000)
	recorder.event("first_work", now_us + 1_000, now_us + 140_000)
	now_us = _delta(recorder, now_us, 150_000)
	now_us = _advance(recorder, now_us, 2_900_000)
	recorder.event("second_work", now_us + 1_000, now_us + 70_000)
	now_us = _delta(recorder, now_us, 80_000)
	_advance(recorder, now_us, 2_100_000)
	var captures: Array = recorder.captures()
	if _check(captures.size() == 2, "Hitches three seconds apart make separate captures"):
		var second: Dictionary = captures[1]
		_check(is_equal_approx(float(second.worst_ms), 80.0),
			"The second capture identifies its own 80 ms hitch, despite the earlier 150 ms sample")
		var relations := {}
		for event in second.events:
			relations[event.id] = event.relation
		_check(relations.get("first_work") == "nearby", "The earlier hitch's work is only nearby")
		_check(relations.get("second_work") == "overlap", "The second hitch's measured work overlaps")
	recorder.stop()


func _gaps_and_stop() -> void:
	var recorder := Recorder.new()
	recorder.start(60)
	recorder.sample(ORIGIN)
	var now_us := _advance(recorder, ORIGIN, 1_000_000)
	recorder.mark(now_us)
	now_us = _advance(recorder, now_us, 100_000)
	recorder.gap()
	var interrupted := _only_capture(recorder, "A gap closes a pending capture")
	if not interrupted.is_empty():
		_check(interrupted.interrupted, "A lifecycle gap is visible in the capture")
	# A suspend or focus gap must not become a multi-second frame interval.
	now_us += 60_000_000
	recorder.sample(now_us)
	now_us = _advance(recorder, now_us, 2_100_000)
	var after_gap: Dictionary = recorder.summary()
	_check(after_gap.gap_count == 1, "One gap is recorded")
	_check(after_gap.worst_ms <= 16.0, "The gap is excluded from frame timing")
	_check(recorder.captures().size() == 1, "Resuming does not create a false hitch")
	now_us = _delta(recorder, now_us, 100_000)
	recorder.stop()
	var captures: Array = recorder.captures()
	if _check(captures.size() == 2, "Stopping keeps the pending hitch"):
		_check(captures[1].interrupted, "Stopping before recovery marks the capture interrupted")
	var stopped: Dictionary = recorder.summary()
	_check(not stopped.active, "Stopping disables recording")
	recorder.sample(now_us + 100_000_000)
	recorder.mark(now_us + 100_000_000)
	recorder.event("after_stop", now_us, now_us + 1)
	var still_stopped: Dictionary = recorder.summary()
	_check(still_stopped.frame_count == stopped.frame_count and recorder.captures().size() == 2,
		"Samples, marks and events after stop do not change the session")
	recorder.start(30)
	var restarted: Dictionary = recorder.summary()
	_check(restarted.active and restarted.target_fps == 30 and restarted.frame_count == 0,
		"A new session resets timing and changes the target")
	_check(recorder.captures().is_empty() and restarted.gap_count == 0, "A new session clears old captures and gaps")
	recorder.stop()


func _gap_segments() -> void:
	var recorder := Recorder.new()
	recorder.start(60)
	recorder.sample(ORIGIN)
	var now_us := _advance(recorder, ORIGIN, 1_000_000)
	recorder.gap()
	now_us += 100_000
	var resumed_us := now_us
	recorder.sample(now_us)
	now_us = _advance(recorder, now_us, 80_000)
	recorder.mark(now_us)
	_advance(recorder, now_us, 2_100_000)
	var capture := _only_capture(recorder, "A mark shortly after a gap")
	if not capture.is_empty():
		var rows: Array = capture.samples
		_check(not rows.is_empty(), "The new segment retains its own samples")
		for row in rows:
			if not _check(int(row.time_us) > resumed_us - ORIGIN,
				"A post-gap capture has no pre-gap samples"):
				break
			if not _check(int(row.elapsed_us) <= 16_000, "No gap-spanning interval is recorded"):
				break
	recorder.stop()


func _bounded() -> void:
	# More samples and events than fit in the pre-trigger rings.
	var recorder := Recorder.new()
	recorder.start(60)
	recorder.sample(ORIGIN)
	var now_us := ORIGIN
	for i in 20_000:
		now_us = _delta(recorder, now_us, 1)
	for i in 600:
		recorder.event("work_%d" % i, ORIGIN + i, ORIGIN + i + 1)
	recorder.mark(now_us)
	_advance(recorder, now_us, 2_100_000)
	var capture := _only_capture(recorder, "Overfull pre-trigger buffers")
	if not capture.is_empty():
		_check(capture.samples_truncated, "Sample overflow is disclosed")
		_check(capture.events_truncated, "Event overflow is disclosed")
		_check(capture.samples.size() <= Recorder.MAX_SAMPLES, "Capture sample count is bounded")
		_check(capture.events.size() <= Recorder.MAX_EVENTS, "Capture event count is bounded")
	recorder.stop()

	# Many marks in one window cannot grow the trigger list without bound.
	recorder.start(60)
	recorder.sample(ORIGIN)
	now_us = _advance(recorder, ORIGIN, 1_000_000)
	for i in 80:
		recorder.mark(now_us)
		if i < 79:
			now_us = _advance(recorder, now_us, 100_000)
	_advance(recorder, now_us, 2_100_000)
	capture = _only_capture(recorder, "Repeated manual marks")
	if not capture.is_empty():
		_check(capture.trigger_count == 80, "Total triggers are counted even if their details are capped")
		_check(capture.triggers_truncated and capture.triggers.size() <= Recorder.MAX_TRIGGERS,
			"Trigger details are bounded and truncation is disclosed")
	recorder.stop()

	# A long slow run has a bounded window and is counted as one suppressed episode.
	recorder.start(60)
	recorder.sample(ORIGIN)
	now_us = ORIGIN
	for i in 130:
		now_us = _delta(recorder, now_us, 100_000)
	now_us = _delta(recorder, now_us, 16_000)
	var slow: Dictionary = recorder.summary()
	_check(slow.suppressed_capture_count == 1, "A continuing run past the maximum window is suppressed once")
	now_us = _delta(recorder, now_us, 100_000)
	_advance(recorder, now_us, 2_100_000)
	var slow_captures: Array = recorder.captures()
	if _check(slow_captures.size() == 2, "A new hitch after recovery can start another capture"):
		_check(slow_captures[0].end_us - slow_captures[0].trigger_us <= Recorder.MAX_POST_US,
			"A continuing trigger cannot extend the capture indefinitely")
	recorder.stop()

	# Separate windows retain only the five most recent captures.
	recorder.start(60)
	recorder.sample(ORIGIN)
	now_us = ORIGIN
	for i in 7:
		recorder.mark(now_us)
		now_us = _advance(recorder, now_us, 8_000_000)
	var retained: Array = recorder.captures()
	var summary: Dictionary = recorder.summary()
	_check(retained.size() == Recorder.MAX_CAPTURES, "Only the most recent five captures are kept")
	_check(summary.evicted_capture_count == 2, "Evictions are counted")
	if retained.size() == Recorder.MAX_CAPTURES:
		_check(retained[0].trigger_us == 16_000_000 and retained[-1].trigger_us == 48_000_000,
			"Oldest captures are evicted in order")
	recorder.stop()


func _overfull_capture() -> void:
	var recorder := Recorder.new()
	recorder.start(60)
	recorder.sample(ORIGIN)
	recorder.event("measured_hitch", ORIGIN + 10_000, ORIGIN + 90_000)
	var now_us := _delta(recorder, ORIGIN, 100_000)
	# Extend recovery by 100 ms, so 2,100 new samples overwrite the hitch
	# in the 2,048-slot ring before the capture is finalized.
	for i in 2100:
		if i == 100:
			recorder.mark(now_us)
		now_us = _delta(recorder, now_us, 1000)
	recorder.stop()
	var capture := _only_capture(recorder, "Overfull post-trigger ring")
	if capture.is_empty():
		return
	_check(capture.samples_truncated and capture.samples.size() <= Recorder.MAX_SAMPLES,
		"Post-trigger overflow is bounded and disclosed")
	_check(is_equal_approx(float(capture.worst_ms), 100.0),
		"The worst interval survives eviction of its sample from the ring")
	_check(capture.worst_start_us == 0 and capture.worst_end_us == 100_000,
		"The overwritten hitch retains its timing")
	var relations := {}
	for event in capture.events:
		relations[event.id] = event.relation
	_check(relations.get("measured_hitch") == "overlap", "The evicted hitch keeps its measured attribution")


func _summary_and_json() -> void:
	var recorder := Recorder.new()
	recorder.start(60, {"build": "synthetic", "renderer": "test"})
	recorder.sample(ORIGIN)
	var now_us := ORIGIN
	for i in 100:
		now_us = _delta(recorder, now_us, 10_000)
	now_us = _delta(recorder, now_us, 20_000)
	recorder.event("scene_attach", now_us + 10_000, now_us + 90_000)
	var context := {
		"level": "rooftop",
		"player_position": Vector3(1, 2, 3),
		"camera_direction": Vector3(0, 0, -1),
		"metrics": {
			"physics_ms": {"value": 4.2, "source": "process", "age_us": 1500},
			"gpu_ms": {"value": null, "source": "unavailable", "age_us": 0},
		},
	}
	now_us += 100_000
	recorder.sample(now_us, context)
	recorder.stop()
	var summary: Dictionary = recorder.summary()
	_check(summary.schema_version == 1 and summary.target_fps == 60, "Summary identifies schema and target")
	_check(summary.metadata.build == "synthetic", "Caller metadata is preserved")
	_check(is_equal_approx(float(summary.budget_ms), 1000.0 / 60.0), "Budget matches target FPS")
	_check(is_equal_approx(float(summary.median_ms), 10.0) and is_equal_approx(float(summary.p95_ms), 10.0),
		"Summary percentiles reflect the healthy majority")
	_check(summary.p99_ms >= summary.p95_ms and summary.p99_ms <= summary.worst_ms,
		"Percentiles remain ordered and bounded")
	_check(is_equal_approx(float(summary.worst_ms), 100.0) and summary.over_budget_count == 2,
		"Summary preserves the worst interval and counts over-budget frames")
	var capture := _only_capture(recorder, "Stopped synthetic report")
	if capture.is_empty():
		return
	var spike := {}
	for sample in capture.samples:
		if sample.elapsed_us == 100_000:
			spike = sample
	if _check(not spike.is_empty(), "The 100 ms sample has context"):
		_check(spike.level == "rooftop", "Samples retain level context")
		_check(spike.player_position == [1.0, 2.0, 3.0] and spike.camera_direction == [0.0, 0.0, -1.0],
			"Position and camera direction use JSON-compatible arrays")
		_check(spike.metrics.physics_ms.value == 4.2 and spike.metrics.physics_ms.source == "process"
			and spike.metrics.physics_ms.age_us == 1500, "Metric value, source and age are retained")
		_check(spike.metrics.gpu_ms.value == null, "Unavailable metrics stay null")
	var report := {"summary": summary, "captures": recorder.captures()}
	var parsed: Variant = JSON.parse_string(JSON.stringify(report))
	if _check(parsed is Dictionary, "The complete report round-trips through JSON"):
		_check(parsed.summary.schema_version == 1 and parsed.captures.size() == 1,
			"JSON retains schema and capture structure")
		_check(parsed.captures[0].events[0].relation == "overlap", "JSON retains measured overlap attribution")


func _safe_inputs() -> void:
	var recorder := Recorder.new()
	recorder.start(60, {
		"build": "synthetic", "revision": "/home/person/file", "gpu": "line\nbreak",
		"scale": NAN, "unknown": "private", "viewport": Vector2i(1280, 720),
	})
	_check(not recorder.start(45), "Unsupported target FPS is rejected")
	var metadata: Dictionary = recorder.summary().metadata
	_check(metadata.build == "synthetic" and metadata.viewport == [1280, 720],
		"Allowed metadata remains JSON compatible")
	_check(not metadata.has("revision") and not metadata.has("gpu") and not metadata.has("scale")
		and not metadata.has("unknown"), "Paths, free text, non-finite numbers and unknown metadata are excluded")
	_check(recorder.summary().active and recorder.summary().target_fps == 60,
		"A rejected target leaves the current session unchanged")
	recorder.sample(ORIGIN)
	recorder.event("../private", ORIGIN + 1_000, ORIGIN + 2_000)
	recorder.event("invalid_range", ORIGIN + 2_000, ORIGIN + 1_000)
	recorder.event("valid_event", ORIGIN + 1_000, ORIGIN + 2_000)
	var context := {
		"level": "/home/person/file", "player_position": Vector3(INF, 0, 0),
		"camera_direction": Vector3.ZERO,
		"metrics": {"bad key": {"value": 2}, "bad_value": {"value": NAN, "source": "free text", "age_us": -5}},
	}
	recorder.sample(ORIGIN + 16_000, context)
	recorder.mark(ORIGIN + 16_000)
	_advance(recorder, ORIGIN + 16_000, 2_100_000)
	var capture := _only_capture(recorder, "Sanitized inputs")
	if capture.is_empty():
		return
	_check(capture.events.size() == 1 and capture.events[0].id == "valid_event",
		"Invalid event IDs and time ranges are dropped")
	var row: Dictionary = capture.samples[0]
	_check(row.level == "" and row.player_position == null and row.camera_direction == [0.0, 0.0, 0.0],
		"Invalid context is excluded while valid vectors are preserved")
	_check(not row.metrics.has("bad key") and row.metrics.bad_value.value == null
		and row.metrics.bad_value.source == "" and row.metrics.bad_value.age_us == 0,
		"Invalid metric IDs, values and sources are sanitized")
	row.level = "changed"
	capture.events[0].id = "changed"
	var fresh: Array = recorder.captures()
	_check(fresh[0].samples[0].level == "" and fresh[0].events[0].id == "valid_event",
		"Changing a returned snapshot does not change the recorder")
	recorder.stop()
