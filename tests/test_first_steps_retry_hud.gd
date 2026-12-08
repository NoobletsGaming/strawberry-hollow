extends SceneTree

## Run with Godot --headless --path . --script res://tests/test_first_steps_retry_hud.gd
## Keeps the retired Retry HUD contract from returning on desktop or touch.

const VALLEY_SCENE := preload("res://levels/first_steps/first_steps_valley.tscn")

var _passed := 0
var _failed := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var level := VALLEY_SCENE.instantiate() as Node3D
	root.add_child(level)
	await _ticks(4)

	var runner := level.get_node_or_null("ChibiRunner") as ParkourController
	if runner == null or runner.touch_hud == null:
		_assert(false, "First Steps Valley exposes Chibi and the gameplay HUD")
		await _finish(level)
		return

	var controller := level as FirstStepsValleyController
	var hud := runner.touch_hud
	var mobile_mode := OS.get_cmdline_user_args().has("--mobile-menu")
	hud.set_touch_visible(mobile_mode)
	_assert(hud.get_node_or_null("HUDRoot/SectionRetryPrompt") == null
		and hud.find_child("RetryButton", true, false) == null
		and hud.find_child("CheckpointPanel", true, false) == null,
		"The desktop or landscape-touch HUD has no section checkpoint or Retry card")
	_assert(get_nodes_in_group(&"first_steps_section_checkpoints").is_empty(),
		"The live Valley has no invisible section recovery Areas")
	_assert(not _has_method(controller, &"retry_section")
		and not _has_property(controller, &"active_checkpoint_id"),
		"The Valley controller exposes no player Retry action or active section checkpoint")

	for path in [
		"DeveloperStarts/NeutralReviewStart",
		"DeveloperStarts/ElevatedStart",
		"DeveloperStarts/WestSpurStart",
		"DeveloperStarts/ClearingStart",
	]:
		var marker := level.get_node_or_null(path) as Marker3D
		_assert(marker != null and marker.is_in_group(&"first_steps_developer_starts"),
			"%s retains its editor-authored developer start" % path)

	var start := runner.global_position
	runner.set_physics_process(false)
	_push_key(KEY_R, true)
	await process_frame
	_push_key(KEY_R, false)
	await process_frame
	_assert(runner.global_position.is_equal_approx(start),
		"Pressing R on desktop or touch does not teleport Chibi to a section spawn")
	runner.set_physics_process(true)

	var input := runner.chibi_input
	hud.set_menu_open(true)
	await process_frame
	_assert(paused and hud.menu_open,
		"The pause journal still pauses gameplay after the Retry card is removed")
	var resume := hud.find_child("ResumeButton", true, false) as BaseButton
	if resume != null:
		resume.pressed.emit()
		await process_frame
		_assert(not paused and not hud.menu_open,
			"Resume returns control in the active desktop or landscape-touch layout")
	else:
		_assert(false, "The pause journal retains its Resume control")

	var start_after_pause := runner.global_position
	if mobile_mode:
		input.set_touch_move(Vector2(0.0, -1.0))
	else:
		Input.action_press(&"move_forward")
	await _ticks(20)
	input.set_touch_move(Vector2.ZERO)
	Input.action_release(&"move_forward")
	_assert(runner.global_position.distance_to(start_after_pause) > 0.2,
		"Normal movement remains available after pause and Resume")
	await _finish(level)


func _has_method(node: Object, method: StringName) -> bool:
	for descriptor: Dictionary in node.get_method_list():
		if StringName(descriptor.get("name", "")) == method:
			return true
	return false


func _has_property(node: Object, property: StringName) -> bool:
	for descriptor: Dictionary in node.get_property_list():
		if StringName(descriptor.get("name", "")) == property:
			return true
	return false


func _push_key(keycode: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.physical_keycode = keycode
	event.pressed = pressed
	root.push_input(event, true)


func _ticks(count: int) -> void:
	for _frame in count:
		await physics_frame
		await process_frame


func _assert(condition: bool, description: String) -> void:
	if condition:
		_passed += 1
		print("[PASS] ", description)
	else:
		_failed += 1
		printerr("[FAIL] ", description)


func _finish(level: Node) -> void:
	paused = false
	level.queue_free()
	await process_frame
	print("=== First Steps retired Retry HUD: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
