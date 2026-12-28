extends SceneTree
## Simulates two 100 ms hitches with a complete lead-in and recovery.
## In Strawberry Hollow, start this through tools/launch.gd. See the README.

const Recorder := preload("res://addons/sh_perf_recorder/perf_recorder.gd")


func _initialize() -> void:
	var recorder := Recorder.new()
	recorder.start(60, {"device_class": "synthetic"})
	var now_us := 1_000_000
	for frame in 1000:
		var previous_us := now_us
		now_us += 100_000 if frame == 360 or frame == 840 else 16_000
		if frame == 360:
			# The measured work takes place inside this callback interval.
			recorder.event("scene_attach", previous_us + 10_000, now_us - 10_000)
		recorder.sample(now_us, {"level": "example"})
	recorder.stop()

	var captures := recorder.captures()
	if captures.size() != 2:
		printerr("FAIL: expected two separate hitches, got %d" % captures.size())
		quit(1)
		return

	var overlap := _overlap(captures[0], "scene_attach")
	var second_overlap := _overlap(captures[1], "scene_attach")
	print("Hitch 1: at %.1f s, %.1f ms, measured overlap scene_attach (%.1f ms)" % [
		float(captures[0]["trigger_us"]) / 1_000_000.0, captures[0]["worst_ms"],
		float(overlap.get("end_us", 0) - overlap.get("start_us", 0)) / 1000.0
	])
	print("Hitch 2: at %.1f s, %.1f ms, cause %s" % [
		float(captures[1]["trigger_us"]) / 1_000_000.0, captures[1]["worst_ms"],
		"unknown" if second_overlap.is_empty() else "unresolved"
	])
	print("Measured overlap does not prove causation.")
	if OS.get_cmdline_user_args().has("--json"):
		print("REPORT_JSON " + JSON.stringify({"summary": recorder.summary(), "captures": captures}))
	var ok := not overlap.is_empty() and second_overlap.is_empty()
	if not ok:
		printerr("FAIL: measured overlap and unknown cause were not distinguished")
	quit(0 if ok else 1)


func _overlap(capture: Dictionary, id: String) -> Dictionary:
	for event: Dictionary in capture["events"]:
		if event["relation"] == "overlap" and event["id"] == id:
			return event
	return {}
