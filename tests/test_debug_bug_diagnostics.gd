extends SceneTree

const Diagnostics := preload("res://settings/debug_bug_diagnostics.gd")

var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var diagnostics := Diagnostics.new() as Node
	diagnostics.name = "DebugBugDiagnosticsTest"
	root.add_child(diagnostics)
	_check(root.get_node_or_null("DebugBugReporter") != null, "reporter autoload is present in the project")
	await process_frame
	await process_frame
	await process_frame
	var polling_snapshot: Dictionary = diagnostics.capture_snapshot()
	var polling_logs := JSON.stringify(polling_snapshot.get("godot_logs", []))
	_check(not polling_logs.contains("Invalid call"), "diagnostics polling runs without nullable conversion errors")
	_check(not polling_logs.contains("Nonexistent"), "diagnostics polling runs without missing-member errors")

	push_warning("diagnostics test warning address 192.0.2.42 path user://private-save.chibi")
	push_error("diagnostics test error address 2001:db8::1 path user://private-save.chibi")
	var snapshot: Dictionary = diagnostics.capture_snapshot()
	var log_text := JSON.stringify(snapshot.get("godot_logs", []))
	_check(log_text.contains("warning"), "Godot warnings appear in the snapshot")
	_check(log_text.contains("error"), "Godot errors appear in the snapshot")
	_check(not log_text.contains("Invalid call"), "diagnostics polling produces no runtime error")
	_check(not log_text.contains("192.0.2.42"), "IPv4 peer addresses are removed from logs")
	_check(not log_text.contains("2001:db8::1"), "IPv6 peer addresses are removed from logs")
	_check(not log_text.contains("private-save"), "user save paths are removed from logs")
	_check(log_text.contains("test_debug_bug_diagnostics.gd"), "logger captures the first GDScript backtrace source")
	var build_info: Dictionary = diagnostics.call("_parse_build_info", {
		"schema_version": 1,
		"target": "windows-debug",
		"preset": "Windows Desktop",
		"export_mode": "debug",
		"built_at_utc": null,
		"godot_version": null,
		"git_revision": null,
		"git_worktree_dirty": null,
	})
	_check(build_info.get("git_revision") == null, "null Git revisions remain null")
	_check(build_info.get("git_worktree_dirty") == null, "null dirty status remains null")
	_check(build_info.get("built_at_utc") == "", "null optional sidecar strings fall back safely")
	_check(diagnostics.call("_parse_build_info", {"schema_version": "invalid"}).is_empty(), "malformed sidecars are ignored")

	for index in range(300):
		diagnostics.record_action("test_action_%d" % index, {
			"result": "ok",
			"note": "tester typed text",
			"peer_address": "192.0.2.123",
			"state": "192.0.2.123",
			"area": "2001:db8::1",
		})
	snapshot = diagnostics.capture_snapshot()
	var action_list: Array = snapshot.get("recent_actions", [])
	var action_text := JSON.stringify(action_list)
	_check(action_list.size() == 256, "action history stays within its entry limit")
	_check(not action_text.contains("tester typed text"), "typed text is not accepted as action detail")
	_check(not action_text.contains("192.0.2.123"), "peer addresses are not accepted as action detail")
	_check(not action_text.contains("2001:db8::1"), "IPv6 addresses are not accepted as action detail")
	_check(not action_text.contains("peer_address"), "peer address fields are excluded")

	var logger: Object = diagnostics.get("_logger")
	for index in range(140):
		logger.call("_append", {"severity": "warning", "message": "bounded logger sample %d" % index})
	snapshot = diagnostics.capture_snapshot()
	var logs: Array = snapshot.get("godot_logs", [])
	_check(logs.size() == 128, "Godot log history stays within its entry limit")
	var expired_logs: Array = logger.call("recent_events", Time.get_ticks_msec() + 60_001)
	_check(expired_logs.is_empty(), "Godot logs older than 60 seconds are filtered out")
	var parsed: Variant = JSON.parse_string(JSON.stringify(snapshot))
	_check(parsed is Dictionary, "capture snapshot is JSON serializable")

	diagnostics.queue_free()
	await process_frame
	if _failures.is_empty():
		print("Debug diagnostics checks passed.")
		quit(0)
	else:
		for failure in _failures:
			printerr("FAIL: " + failure)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
