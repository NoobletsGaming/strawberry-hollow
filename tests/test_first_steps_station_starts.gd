extends SceneTree

## Run with Godot --headless --path . --script res://tests/test_first_steps_station_starts.gd
## Add -- --mobile-menu to verify the same developer starts with the touch HUD shown.

const VALLEY := preload("res://levels/first_steps/first_steps_valley.tscn")
const DEVELOPER_STARTS := [
	{"key": KEY_1, "action": &"debug_zone_1", "path": "DryCrossing", "name": "Dry Crossing"},
	{"key": KEY_2, "action": &"debug_zone_2", "path": "RootLedges", "name": "Root Ledges"},
	{"key": KEY_3, "action": &"debug_zone_3", "path": "CanopyGap", "name": "Canopy Gap"},
	{"key": KEY_4, "action": &"debug_zone_4", "path": "WindOverlook", "name": "Wind Overlook"},
]
const HOTBAR_KEYS := [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6]

var _passed := 0
var _failed := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	Engine.physics_ticks_per_second = 60
	var level := VALLEY.instantiate() as Node3D
	root.add_child(level)
	await _ticks(12)
	var controller := level as FirstStepsValleyController
	var runner := level.get_node_or_null("ChibiRunner") as ParkourController
	if controller == null or runner == null or runner.camera_ctrl == null or runner.chibi_input == null:
		_check(false, "First Steps Valley exposes the controller, runner, input, and camera")
		await _finish(level)
		return
	if not OS.is_debug_build():
		_check(false, "DeveloperStart station seeds require a debug build")
		await _finish(level)
		return

	var field := level.get_node_or_null("WindOverlook/WindField") as RunnerWindField3D
	_check(field != null and runner.wind_field == field,
		"the live Valley assigns the authored Wind Overlook provider once")
	var starts := get_nodes_in_group(&"first_steps_developer_starts")
	_check(starts.size() == 4,
		"the four preserved station markers are separate from player recovery Areas")
	_check(get_nodes_in_group(&"first_steps_section_checkpoints").is_empty(),
		"the Valley contains no invisible section recovery triggers")
	var hud := runner.touch_hud
	var mobile_mode := OS.get_cmdline_user_args().has("--mobile-menu")
	hud.set_touch_visible(mobile_mode)
	_check(hud.find_child("SectionRetryPrompt", true, false) == null
		and hud.find_child("RetryButton", true, false) == null,
		"the desktop or touch HUD has no player-facing section Retry control")
	for slot in HOTBAR_KEYS.size():
		var before_key := runner.global_position
		await _tap_key(HOTBAR_KEYS[slot])
		var key_position_error := runner.global_position.distance_to(before_key)
		_check(runner.hotbar.selected_slot == slot and key_position_error < 0.10,
			"plain physical %d selects hotbar slot %d without starting a debug teleport (Δ %.3f m)"
			% [slot + 1, slot + 1, key_position_error])

	for start in DEVELOPER_STARTS:
		var marker := level.get_node_or_null(String(start["path"]) + "/DeveloperStart") as Marker3D
		var action := StringName(start["action"])
		if marker == null:
			_check(false, "%s retains its DeveloperStart marker" % start["name"])
			continue
		_check(marker.is_in_group(&"first_steps_developer_starts")
			and StringName(marker.get_meta("developer_action", "")) == action
			and InputMap.has_action(action),
			"Shift+%d maps directly to the %s DeveloperStart marker" % [int(start["key"]) - KEY_0, start["name"]])
		runner.chibi_input.clear_touch_input()
		var selected_slot_before_debug := runner.hotbar.selected_slot
		await _tap_key(int(start["key"]), 3, true)
		await _ticks(4)
		var position_error := runner.global_position.distance_to(marker.global_position)
		var yaw_error := absf(angle_difference(runner.global_rotation.y, marker.global_rotation.y))
		var camera_yaw_error := absf(angle_difference(runner.camera_ctrl.yaw, marker.global_rotation.y))
		var expected_pitch := float(marker.get_meta("camera_pitch", -0.22))
		_check(position_error < 0.18 and yaw_error < 0.035
			and camera_yaw_error < 0.035 and absf(runner.camera_ctrl.pitch - expected_pitch) < 0.035
			and runner.hotbar.selected_slot == selected_slot_before_debug
			and String(runner.current_state) == "Locomotion" and runner.is_on_floor(),
			"Shift+%d seeds grounded %s and its camera without changing the selected shortcut (Δ %.3f m)"
			% [int(start["key"]) - KEY_0, start["name"], position_error])

		var before_move := runner.global_position
		await _hold_key(KEY_W, 14)
		var moved := Vector2(runner.global_position.x - before_move.x,
			runner.global_position.z - before_move.z).length()
		_check(moved > 0.35 and String(runner.current_state) == "Locomotion",
			"normal movement works after starting at %s (%.2f m)" % [start["name"], moved])

		if String(start["path"]) == "DryCrossing":
			runner.set_physics_process(false)
			var before_r := runner.global_position
			await _tap_key(KEY_R)
			_check(runner.global_position.is_equal_approx(before_r),
				"R has no section recovery effect after the debug start")
			runner.set_physics_process(true)

	runner.chibi_input.clear_touch_input()
	await _finish(level)


func _tap_key(keycode: int, hold_ticks: int = 1, shifted: bool = false) -> void:
	_push_key(keycode, true, shifted)
	await _ticks(maxi(1, hold_ticks))
	_push_key(keycode, false, shifted)
	await _ticks(1)


func _hold_key(keycode: int, ticks: int) -> void:
	_push_key(keycode, true)
	await _ticks(ticks)
	_push_key(keycode, false)
	await _ticks(2)


func _push_key(keycode: int, pressed: bool, shifted: bool = false) -> void:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.physical_keycode = keycode
	event.shift_pressed = shifted
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _ticks(count: int) -> void:
	for _tick in count:
		await physics_frame
		await process_frame


func _check(condition: bool, message: String) -> void:
	if condition:
		_passed += 1
		print("[PASS] ", message)
	else:
		_failed += 1
		printerr("[FAIL] ", message)


func _finish(level: Node) -> void:
	level.queue_free()
	await process_frame
	print("=== First Steps developer starts: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
