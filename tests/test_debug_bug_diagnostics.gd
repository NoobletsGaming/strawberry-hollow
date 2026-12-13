extends "res://tests/sandboxed_test.gd"

const Diagnostics := preload("res://settings/debug_bug_diagnostics.gd")


class TestCameraController:
	extends Node
	var active_camera: Camera3D


class TestTouchHUD:
	extends Node
	var menu_open := true
	var _expression_picker: Node


class TestLevel:
	extends Node3D
	var _camera_ctrl: Node
	var _touch_hud: Node


var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var level := TestLevel.new()
	level.name = "DebugDiagnosticsFixture"
	var runner_scene := load("res://features/runner/chibi_runner.tscn") as PackedScene
	if runner_scene == null:
		push_error("Could not load the packed Chibi runner for diagnostics.")
		quit(1)
		return
	var runner := runner_scene.instantiate() as ParkourController
	if runner == null:
		push_error("Could not instantiate the packed Chibi runner for diagnostics.")
		quit(1)
		return
	runner.name = "ChibiRunner"
	runner.set_physics_process(false)
	runner.set_process(false)
	var camera_controller := TestCameraController.new()
	camera_controller.name = "TestCameraController"
	var bound_camera := Camera3D.new()
	bound_camera.position = Vector3(1.0, 2.0, 3.0)
	camera_controller.active_camera = bound_camera
	var viewport_camera := Camera3D.new()
	viewport_camera.position = Vector3(4.0, 5.0, 6.0)
	var hud := TestTouchHUD.new()
	hud.name = "TestTouchHUD"
	level._camera_ctrl = camera_controller
	level._touch_hud = hud
	level.add_child(runner)
	level.add_child(camera_controller)
	level.add_child(bound_camera)
	level.add_child(viewport_camera)
	level.add_child(hud)
	root.add_child(level)
	current_scene = level
	viewport_camera.make_current()
	if runner.chibi_input != null:
		runner.chibi_input.set_menu_open(true)

	var diagnostics := Diagnostics.new() as Node
	diagnostics.name = "DebugBugDiagnosticsTest"
	root.add_child(diagnostics)
	_check(root.get_node_or_null("DebugBugReporter") != null, "reporter autoload is present in the project")
	await process_frame
	await process_frame
	await process_frame
	var polling_snapshot: Dictionary = diagnostics.capture_snapshot()
	var player_snapshot: Dictionary = polling_snapshot.get("player", {})
	var camera_snapshot: Dictionary = player_snapshot.get("camera", {})
	_check(_camera_position_matches(camera_snapshot, Vector3(1.0, 2.0, 3.0)),
		"player camera snapshot uses the level-bound camera controller")
	var scene_snapshot: Dictionary = polling_snapshot.get("scene", {})
	_check(scene_snapshot.get("menu_open") == true and scene_snapshot.get("menu_page") == "pause_menu",
		"menu snapshot reads state through the level-bound touch HUD")
	camera_controller.active_camera = null
	var viewport_snapshot: Dictionary = diagnostics.capture_snapshot()
	var viewport_player: Dictionary = viewport_snapshot.get("player", {})
	_check(_camera_position_matches(viewport_player.get("camera", {}), Vector3(4.0, 5.0, 6.0)),
		"viewport camera remains the fallback when the level controller has no active camera")
	camera_controller.active_camera = bound_camera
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
	level.queue_free()
	await process_frame
	if _failures.is_empty():
		print("Debug diagnostics checks passed.")
		quit(0)
	else:
		for failure in _failures:
			printerr("FAIL: " + failure)
		quit(1)


func _camera_position_matches(camera_data: Dictionary, expected: Vector3) -> bool:
	var position: Variant = camera_data.get("position", null)
	return position is Array and position.size() == 3 \
		and is_equal_approx(float(position[0]), expected.x) \
		and is_equal_approx(float(position[1]), expected.y) \
		and is_equal_approx(float(position[2]), expected.z)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
