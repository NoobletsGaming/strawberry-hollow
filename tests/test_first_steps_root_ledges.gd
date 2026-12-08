extends SceneTree

## Standalone West Spur bark climb regression on live First Steps Grove:
## Seeds Chibi via DeveloperStarts/WestSpurStart, walks up ApproachRampF onto
## ClimbApron with real touch-stick input, climbs BarkClimbCorner around the bevel
## corner onto the Station_G summit deck, steps off to test developer reseed, and
## replays the full climb without reloading the scene.

const LEVEL := "res://levels/first_steps/first_steps_valley.tscn"
const CLIMB_HELPER := preload("res://tests/first_steps_grove_climb_checks.gd")

var _passed := 0
var _failed := 0
var _level: Node3D
var _runner: ParkourController


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	Engine.physics_ticks_per_second = 60
	var packed := load(LEVEL) as PackedScene
	if packed == null:
		_check(false, "First Steps Valley loads for the Grove bark climb traversal")
		quit(1)
		return
	_level = packed.instantiate() as Node3D
	root.add_child(_level)
	await _ticks(12)

	_runner = _level.get_node_or_null("ChibiRunner") as ParkourController
	var start_marker := _level.get_node_or_null("DeveloperStarts/WestSpurStart") as Marker3D
	var climb_wall := _level.get_node_or_null("GroveBlockout/WestClimbSpur/BarkClimbCorner") as Node3D
	var input := _runner.chibi_input if _runner != null else null
	var camera := _runner.camera_ctrl if _runner != null else null
	if _runner == null or start_marker == null or climb_wall == null or input == null or camera == null:
		_check(false, "Valley exposes runner, touch input, camera, BarkClimbCorner, and WestSpurStart")
		await _finish()
		return
	if not OS.is_debug_build():
		_check(false, "West Spur climb regression requires a debug build for its developer-start seed")
		await _finish()
		return

	input.set_touch_mode(true)
	_level.call("start_at_developer_section", &"debug_zone_3")
	await _ticks(4)
	_check(Vector2(_runner.global_position.x - start_marker.global_position.x,
			_runner.global_position.z - start_marker.global_position.z).length() < 0.25
		and _runner.is_on_floor(),
		"Standalone climb starts grounded at DeveloperStarts/WestSpurStart")

	var helper := CLIMB_HELPER.new()
	var walk_ok: bool = await helper._walk_f_to_apron(self, _runner, climb_wall)
	_check(walk_ok, "Real touch input walks from WestSpurStart up ApproachRampF onto ClimbApron")

	var first: Dictionary = await helper._run_attempt(self, _runner, climb_wall, CLIMB_HELPER.InputMode.TOUCH, 0)
	_check(bool(first.get("ok", false)) and _runner.global_position.y >= 7.75,
		"First continuous climb rounds the bark corner and lands grounded on summit G (y=%.2f)" % _runner.global_position.y)
	if not bool(first.get("ok", false)):
		await _finish()
		return

	_check(start_marker.is_in_group(&"first_steps_developer_starts"),
		"WestSpurStart remains a debug-only marker separate from gameplay triggers")

	# Step off the east return slope before reseeding without scene reload.
	helper._release_all_inputs(_runner)
	await _ticks(8)
	_runner.chibi_input.set_touch_mode(true)
	var dropped := false
	for _tick in 220:
		var delta := Vector2(-12.0 - _runner.global_position.x, 8.0 - _runner.global_position.z)
		helper._drive_world_dir(_runner, CLIMB_HELPER.InputMode.TOUCH, delta.normalized())
		await physics_frame
		if _runner.global_position.y < 6.8:
			dropped = true
			break
	helper._release_all_inputs(_runner)
	_check(dropped, "Chibi descends below the summit deck before developer reseed")

	_level.call("start_at_developer_section", &"debug_zone_3")
	await _ticks(4)
	var pos_err := Vector2(_runner.global_position.x - start_marker.global_position.x,
		_runner.global_position.z - start_marker.global_position.z).length()
	var target_yaw := start_marker.global_rotation.y
	var yaw_err := absf(angle_difference(_runner.global_rotation.y, target_yaw))
	var cam_err := absf(angle_difference(camera.yaw, target_yaw))
	_check(pos_err < 0.25 and yaw_err < 0.035 and cam_err < 0.035
		and String(_runner.current_state) == "Locomotion",
		"WestSpurStart reseed restores grounded spawn, heading, and camera framing (Δ %.3fm)" % pos_err)

	var second: Dictionary = await helper._run_attempt(self, _runner, climb_wall, CLIMB_HELPER.InputMode.TOUCH, 3)
	_check(bool(second.get("ok", false)) and _runner.global_position.y >= 7.75,
		"Repeated bark climb traversal succeeds after developer reseed without scene reload")
	helper._release_all_inputs(_runner)
	await _finish()


func _ticks(count: int) -> void:
	for _tick in count:
		await physics_frame
		await process_frame


func _finish() -> void:
	if _level != null and is_instance_valid(_level):
		_level.queue_free()
		await process_frame
	var audio_release_deadline := Time.get_ticks_msec() + 200
	while Time.get_ticks_msec() < audio_release_deadline:
		await process_frame
	print("=== FIRST STEPS GROVE ROOT CLIMB: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _check(condition: bool, message: String) -> void:
	if condition:
		_passed += 1
		print("PASS: ", message)
	else:
		_failed += 1
		push_error("FAIL: " + message)
