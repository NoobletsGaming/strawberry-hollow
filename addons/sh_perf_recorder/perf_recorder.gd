extends RefCounted
## Clock driven, bounded frame recorder. Times supplied by the caller are monotonic microseconds.

const SCHEMA_VERSION := 1
const PRE_US := 5_000_000
const POST_US := 2_000_000
const MAX_POST_US := 10_000_000
const MAX_SAMPLES := 2048
const MAX_EVENTS := 512
const MAX_CAPTURES := 5
const MAX_TRIGGERS := 64
const MAX_METRICS := 12
const HIST_STEP_US := 100
const HIST_LINEAR_BINS := 10_001
const HIST_BINS := HIST_LINEAR_BINS + 40
const META_KEYS := [
	"build", "revision", "godot_version", "device_class", "os", "gpu",
	"renderer", "driver", "viewport", "display_resolution", "scale",
	"preset", "effective_fps", "refresh_hz", "vsync",
]

var _active := false
var _fps := 60
var _metadata: Dictionary = {}
var _origin_us := -1
var _latest_us := -1
var _previous_us := -1
var _segment_start_us := 0
var _needs_segment_start := false
var _frames := 0
var _over_budget := 0
var _worst_us := 0
var _gaps := 0
var _slow_streak := 0
var _limit_latched := false
var _suppression_counted := false
var _suppressed := 0
var _evicted := 0

var _samples: Array = []
var _sample_pinned := PackedByteArray()
var _sample_head := 0
var _sample_count := 0
var _discarded_sample_end := -1
var _events: Array = []
var _event_pinned := PackedByteArray()
var _event_head := 0
var _event_count := 0
var _discarded_event_end := -1
var _finished: Array = []
var _pending: Dictionary = {}
var _hist_count := PackedInt64Array()
var _hist_sum := PackedInt64Array()
var _metric_snapshot: Dictionary = {}
var _empty_metrics: Dictionary = {}
var _level_snapshot := ""


## Start a fresh session. Returns false for unsupported targets without changing state.
func start(fps: int, metadata: Dictionary = {}) -> bool:
	if fps != 30 and fps != 60:
		return false
	_fps = fps
	_metadata = _clean_metadata(metadata)
	_active = true
	_origin_us = -1
	_latest_us = -1
	_previous_us = -1
	_segment_start_us = 0
	_needs_segment_start = false
	_frames = 0
	_over_budget = 0
	_worst_us = 0
	_gaps = 0
	_slow_streak = 0
	_limit_latched = false
	_suppression_counted = false
	_suppressed = 0
	_evicted = 0
	_finished.clear()
	_pending.clear()
	_sample_head = 0
	_sample_count = 0
	_discarded_sample_end = -1
	_event_head = 0
	_event_count = 0
	_discarded_event_end = -1
	_samples.resize(MAX_SAMPLES)
	_sample_pinned.resize(MAX_SAMPLES)
	_sample_pinned.fill(0)
	for i in range(MAX_SAMPLES):
		_samples[i] = _new_sample_slot()
	_events.resize(MAX_EVENTS)
	_event_pinned.resize(MAX_EVENTS)
	_event_pinned.fill(0)
	for i in range(MAX_EVENTS):
		_events[i] = {"id": "", "start_us": 0, "end_us": 0}
	_hist_count.resize(HIST_BINS)
	_hist_count.fill(0)
	_hist_sum.resize(HIST_BINS)
	_hist_sum.fill(0)
	_metric_snapshot = {}
	_level_snapshot = ""
	return true


## Call once per main-loop callback. The first call after start or gap is a baseline.
## Metrics are compared with a sanitized snapshot. Caller dictionaries remain caller-owned.
func sample(now_us: int, context: Dictionary = {}) -> void:
	if not _active or now_us < 0:
		return
	_observe(now_us)
	var time_us := now_us - _origin_us
	if time_us < 0:
		return
	_advance(time_us)
	if _previous_us < 0:
		_previous_us = now_us
		if _needs_segment_start:
			_segment_start_us = time_us
			_needs_segment_start = false
		return
	if now_us <= _previous_us:
		return
	var elapsed_us := now_us - _previous_us
	_previous_us = now_us
	_frames += 1
	_worst_us = maxi(_worst_us, elapsed_us)
	if elapsed_us * _fps > 1_000_000:
		_over_budget += 1
	var bin := _hist_bin(elapsed_us)
	_hist_count[bin] += 1
	_hist_sum[bin] += elapsed_us
	_store_sample(time_us, elapsed_us, context)
	if not _pending.is_empty():
		_track_worst((_sample_head - 1 + MAX_SAMPLES) % MAX_SAMPLES)

	var slow := elapsed_us * _fps > 1_250_000
	if slow:
		_slow_streak += 1
	else:
		_slow_streak = 0
		_limit_latched = false
		_suppression_counted = false
	if elapsed_us * _fps >= 2_000_000:
		_trigger("hitch", time_us)
	elif _slow_streak == 3:
		_trigger("sustained", time_us)


## Record a measured span. IDs are stable labels, never free text.
func event(id: String, start_us: int, end_us: int) -> void:
	if not _active or start_us < 0 or end_us < start_us:
		return
	var clean_id := _safe_id(id)
	if clean_id.is_empty():
		return
	_observe(start_us)
	_observe(end_us)
	var start_relative := maxi(0, start_us - _origin_us)
	var end_relative := maxi(start_relative, end_us - _origin_us)
	if _event_count == MAX_EVENTS:
		_discarded_event_end = maxi(_discarded_event_end, int(_events[_event_head].end_us))
	else:
		_event_count += 1
	if _event_pinned[_event_head] != 0:
		_events[_event_head] = {"id": "", "start_us": 0, "end_us": 0}
		_event_pinned[_event_head] = 0
	var slot: Dictionary = _events[_event_head]
	slot.id = clean_id
	slot.start_us = start_relative
	slot.end_us = end_relative
	_event_head = (_event_head + 1) % MAX_EVENTS


## Request a capture even when the current frame is within budget.
func mark(now_us: int) -> void:
	if not _active or now_us < 0:
		return
	_observe(now_us)
	var time_us := now_us - _origin_us
	if time_us < 0:
		return
	_advance(time_us)
	_trigger("manual", time_us)


## End the current continuous timing segment, for example on loss of focus.
func gap() -> void:
	if not _active:
		return
	_gaps += 1
	if not _pending.is_empty():
		_finish(true)
	_sample_head = 0
	_sample_count = 0
	_discarded_sample_end = -1
	_event_head = 0
	_event_count = 0
	_discarded_event_end = -1
	_previous_us = -1
	_needs_segment_start = true
	_slow_streak = 0
	_limit_latched = false
	_suppression_counted = false


## Stop sampling and preserve any partial capture.
func stop() -> void:
	if not _active:
		return
	if not _pending.is_empty():
		_finish(_latest_relative() < int(_pending.end_us))
	_active = false
	_previous_us = -1


## Return independent, JSON compatible snapshots of completed captures.
func captures() -> Array:
	var result: Array = []
	for capture: Dictionary in _finished:
		var copy: Dictionary = capture.duplicate(true)
		for row: Dictionary in copy.samples:
			row.player_position = _vector_array(row.player_position)
			row.camera_direction = _vector_array(row.camera_direction)
		for span: Dictionary in copy.events:
			var overlaps := copy.worst_start_us != null and int(span.start_us) < int(copy.worst_end_us) and int(span.end_us) > int(copy.worst_start_us)
			span.relation = "overlap" if overlaps else "nearby"
		result.append(copy)
	return result


## Session statistics use a fixed histogram; quantiles are approximate for mixed bins.
func summary() -> Dictionary:
	return {
		"schema_version": SCHEMA_VERSION, "active": _active, "target_fps": _fps,
		"budget_ms": 1000.0 / _fps, "duration_us": _latest_relative(),
		"frame_count": _frames, "median_ms": _quantile(0.5),
		"p95_ms": _quantile(0.95), "p99_ms": _quantile(0.99),
		"worst_ms": _worst_us / 1000.0, "over_budget_count": _over_budget,
		"capture_count": _finished.size(), "evicted_capture_count": _evicted,
		"suppressed_capture_count": _suppressed, "gap_count": _gaps,
		"quantiles_approximate": true, "metadata": _metadata.duplicate(true),
	}


func _observe(now_us: int) -> void:
	if _origin_us < 0:
		_origin_us = now_us
	_latest_us = maxi(_latest_us, now_us)


func _latest_relative() -> int:
	return maxi(0, _latest_us - _origin_us) if _origin_us >= 0 else 0


func _store_sample(time_us: int, elapsed_us: int, context: Dictionary) -> void:
	if _sample_count == MAX_SAMPLES:
		_discarded_sample_end = maxi(_discarded_sample_end, int(_samples[_sample_head].time_us))
	else:
		_sample_count += 1
	# Finished captures retain slots. Replace a pinned slot only when the ring
	# next reaches it; the captured version remains immutable.
	if _sample_pinned[_sample_head] != 0:
		_samples[_sample_head] = _new_sample_slot()
		_sample_pinned[_sample_head] = 0
	var slot: Dictionary = _samples[_sample_head]
	var level: Variant = context.get("level", "")
	if level is String and level != _level_snapshot:
		_level_snapshot = _safe_id(level)
	slot.frame = _frames
	slot.time_us = time_us
	slot.elapsed_us = elapsed_us
	slot.level = _level_snapshot if level is String else ""
	slot.player_position = _safe_vector(context.get("player_position"))
	slot.camera_direction = _safe_vector(context.get("camera_direction"))
	var metrics: Variant = context.get("metrics")
	if metrics is Dictionary:
		# Compare against our sanitized snapshot, never retain caller data.
		if metrics != _metric_snapshot:
			_metric_snapshot = _clean_metrics(metrics)
		slot.metrics = _metric_snapshot
	else:
		slot.metrics = _empty_metrics
	_sample_head = (_sample_head + 1) % MAX_SAMPLES


func _new_sample_slot() -> Dictionary:
	return {"frame": 0, "time_us": 0, "elapsed_us": 0, "level": "",
		"player_position": null, "camera_direction": null, "metrics": {}}


func _trigger(kind: String, time_us: int) -> void:
	if _limit_latched and kind != "manual":
		if not _suppression_counted:
			_suppressed += 1
			_suppression_counted = true
		return
	if _pending.is_empty():
		_pending = {
			"trigger": kind, "trigger_us": time_us,
			"start_us": maxi(0, time_us - PRE_US),
			"end_us": time_us + POST_US,
			"triggers": [], "trigger_count": 0, "triggers_truncated": false,
			"_worst_row": null,
		}
	else:
		_pending.end_us = mini(int(_pending.trigger_us) + MAX_POST_US,
			maxi(int(_pending.end_us), time_us + POST_US))
	_pending.trigger_count += 1
	if _pending.triggers.size() < MAX_TRIGGERS:
		_pending.triggers.append({"type": kind, "time_us": time_us, "frame": _frames})
	else:
		_pending.triggers_truncated = true
	# A sustained trigger includes all three intervals that caused it.
	var back := 3 if kind == "sustained" else 1
	for i in range(mini(back, _sample_count)):
		var index := (_sample_head - 1 - i + MAX_SAMPLES) % MAX_SAMPLES
		if kind != "manual" or int(_samples[index].time_us) == time_us:
			_track_worst(index, true)


func _track_worst(index: int, include_pretrigger := false) -> void:
	var row: Dictionary = _samples[index]
	if not include_pretrigger and int(row.time_us) < int(_pending.trigger_us):
		return
	var previous: Variant = _pending._worst_row
	if previous == null or int(row.elapsed_us) > int(previous.elapsed_us):
		_pending._worst_row = row
		_sample_pinned[index] = 1


func _advance(time_us: int) -> void:
	if not _pending.is_empty() and time_us > int(_pending.end_us):
		var capped := int(_pending.end_us) == int(_pending.trigger_us) + MAX_POST_US
		_finish(false)
		if capped and _slow_streak > 0:
			_limit_latched = true
			_suppression_counted = false


func _finish(interrupted: bool) -> void:
	var first: int = _pending.start_us
	var last := mini(int(_pending.end_us), _latest_relative())
	var rows: Array = []
	var worst: Variant = _pending._worst_row
	var worst_us := 0
	var worst_start: Variant = null
	var worst_end: Variant = null
	if worst != null:
		worst_us = int(worst.elapsed_us)
		worst_end = int(worst.time_us)
		worst_start = int(worst_end) - worst_us
	var found_worst := false
	for i in range(_sample_count):
		var index := (_sample_head - _sample_count + i + MAX_SAMPLES) % MAX_SAMPLES
		var row: Dictionary = _samples[index]
		var t: int = row.time_us
		if t < first or t > last:
			continue
		rows.append(row)
		_sample_pinned[index] = 1
		if is_same(row, worst):
			found_worst = true
	# Keep the worst interval even if a high callback rate wrapped the ring.
	if worst != null and not found_worst and int(worst.time_us) >= first and int(worst.time_us) <= last:
		if rows.size() >= MAX_SAMPLES:
			rows.pop_front()
		rows.push_front(worst)
	var events: Array = []
	for i in range(_event_count):
		var index := (_event_head - _event_count + i + MAX_EVENTS) % MAX_EVENTS
		var row: Dictionary = _events[index]
		if int(row.end_us) < first or int(row.start_us) > last:
			continue
		events.append(row)
		_event_pinned[index] = 1
	var capture: Dictionary = _pending.duplicate()
	capture.erase("_worst_row")
	capture.schema_version = SCHEMA_VERSION
	capture.end_us = last
	capture.worst_ms = worst_us / 1000.0
	capture.worst_start_us = worst_start
	capture.worst_end_us = worst_end
	capture.interrupted = interrupted
	capture.samples_truncated = _discarded_sample_end >= first or first < _segment_start_us
	capture.events_truncated = _discarded_event_end >= first or first < _segment_start_us
	capture.samples = rows
	capture.events = events
	if _finished.size() == MAX_CAPTURES:
		_finished.pop_front()
		_evicted += 1
	_finished.append(capture)
	_pending = {}


func _hist_bin(elapsed_us: int) -> int:
	if elapsed_us <= 1_000_000:
		return ceili(float(elapsed_us) / HIST_STEP_US)
	var bin := HIST_LINEAR_BINS
	var ceiling := 2_000_000
	while elapsed_us > ceiling and bin < HIST_BINS - 1:
		bin += 1
		ceiling *= 2
	return bin


func _quantile(q: float) -> float:
	if _frames == 0:
		return 0.0
	# Median averages the two central ranks; other percentiles use nearest rank.
	var rank := maxi(1, ceili(q * _frames))
	var other := rank
	if q == 0.5 and _frames % 2 == 0:
		other = rank + 1
	var count := 0
	var first_value := -1.0
	for i in range(HIST_BINS):
		var n: int = _hist_count[i]
		if n == 0:
			continue
		count += n
		if count >= rank and first_value < 0:
			first_value = float(_hist_sum[i]) / n
		if count >= other:
			return (first_value + float(_hist_sum[i]) / n) / 2000.0
	return _worst_us / 1000.0


func _safe_vector(value: Variant) -> Variant:
	if value is Vector3 and value.is_finite():
		return value
	return null


func _vector_array(value: Variant) -> Variant:
	if value is Vector3:
		return [value.x, value.y, value.z]
	return null


func _safe_id(value: String) -> String:
	if value.is_empty() or value.length() > 48:
		return ""
	for i in range(value.length()):
		var c := value.unicode_at(i)
		if not ((c >= 65 and c <= 90) or (c >= 97 and c <= 122)
			or (c >= 48 and c <= 57) or c == 95 or c == 46 or c == 45):
			return ""
	return value


func _clean_metrics(input: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for key: Variant in input:
		if result.size() >= MAX_METRICS:
			break
		if not key is String or _safe_id(key).is_empty():
			continue
		var metric: Variant = input[key]
		if not metric is Dictionary:
			continue
		var value: Variant = metric.get("value")
		if not (value is int or (value is float and is_finite(value))):
			value = null
		var source: Variant = metric.get("source", "")
		var age: Variant = metric.get("age_us")
		result[key] = {
			"value": value,
			"source": _safe_id(source) if source is String else "",
			"age_us": maxi(0, age) if age is int else null,
		}
	return result


func _clean_metadata(input: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for key: String in META_KEYS:
		if not input.has(key):
			continue
		var value: Variant = input[key]
		if value is bool or value is int or (value is float and is_finite(value)):
			result[key] = value
		elif value is String:
			# Keep bounded device and renderer labels; reject paths and arbitrary punctuation.
			var ok: bool = value.length() <= 80
			for i in range(value.length()):
				var c: int = value.unicode_at(i)
				if not ((c >= 65 and c <= 90) or (c >= 97 and c <= 122)
					or (c >= 48 and c <= 57) or c in [32, 40, 41, 44, 45, 46, 43, 95]):
					ok = false
					break
			if ok:
				result[key] = value
		elif value is Vector2 and value.is_finite():
			result[key] = [value.x, value.y]
		elif value is Vector2i:
			result[key] = [value.x, value.y]
		elif value is Array and value.size() == 2:
			var a: Variant = value[0]
			var b: Variant = value[1]
			if (a is int or (a is float and is_finite(a))) and (b is int or (b is float and is_finite(b))):
				result[key] = [a, b]
	return result
