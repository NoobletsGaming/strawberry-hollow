extends SceneTree

## Plays the Root Ledges transfer with continuous virtual-stick input, drops
## from the exposed shelf edge, uses a debug marker to reseed the fixture, and
## repeats the same route without reloading the scene.
## Optional non-headless captures: CHIBI_ROOT_LEDGES_CAPTURE_DIR=<folder>
## Godot_v4.7.2-stable_win64_console.exe --fixed-fps 60 --headless --path . --script res://tests/test_first_steps_root_ledges.gd

const LEVEL := "res://levels/first_steps/first_steps_valley.tscn"
const DRIVER := preload("res://tests/first_steps_root_ledges_driver.gd")
const CAPTURE_ENV := "CHIBI_ROOT_LEDGES_CAPTURE_DIR"
const FORWARD_STICK := Vector2(0.0, -1.0)

var _passed := 0
var _failed := 0
var _capture_dir := ""
var _level: Node3D
var _runner: CharacterBody3D
var _driver: RefCounted


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	Engine.physics_ticks_per_second = 60
	_capture_dir = OS.get_environment(CAPTURE_ENV).strip_edges()
	var packed := load(LEVEL) as PackedScene
	if packed == null:
		_check(false, "First Steps Valley loads for the Root Ledges traversal")
		quit(1)
		return
	_level = packed.instantiate() as Node3D
	root.add_child(_level)
	await _ticks(12)
	_runner = _level.get_node_or_null("ChibiRunner") as CharacterBody3D
	_driver = DRIVER.new()
	var start_marker := _level.get_node_or_null("RootLedges/DeveloperStart") as Marker3D
	var shelf := _level.get_node_or_null("RootLedges/MantleShelf") as StaticBody3D
	var camera := _runner.get("camera_ctrl") as Node if _runner != null else null
	var input := _runner.get("chibi_input") as Node if _runner != null else null
	if _runner == null or start_marker == null or shelf == null or camera == null or input == null:
		_check(false, "Valley exposes runner, touch input, camera, root shelf, and DeveloperStart marker")
		await _finish()
		return
	input.call("set_touch_mode", true)
	var controller := _level
	if OS.is_debug_build():
		controller.call("start_at_developer_section", &"debug_zone_2")
		await _ticks(2)
		_check(Vector2(_runner.global_position.x - start_marker.global_position.x,
				_runner.global_position.z - start_marker.global_position.z).length() < 0.15
			and _runner.is_on_floor(),
			"Standalone route uses the authored Root Ledges DeveloperStart marker")
	else:
		_check(false, "Root Ledges regression requires a debug build for its developer-start seed")
		await _finish()
		return

	var first: Dictionary = await _driver.call("drive_from_dry_exit",
		self, _level, _runner, Callable(self, "_check"), _capture_dir)
	_check(bool(first.get("ok", false)), "The reusable DryExit driver completes its first traversal")
	if not bool(first.get("ok", false)):
		await _finish()
		return
	_check(_level.get_node_or_null("RootLedges/DeveloperStart") == start_marker
		and start_marker.is_in_group(&"first_steps_developer_starts"),
		"The Root Ledges debug start remains a marker separate from any player recovery trigger")

	# Step off the side before reseeding for a repeat traversal.
	var collision := shelf.get_node("CollisionShape3D") as CollisionShape3D
	var box := collision.shape as BoxShape3D
	var edge_z := shelf.global_position.z + box.size.z * 0.5
	var top_y := shelf.global_position.y + box.size.y * 0.5
	input.call("clear_touch_input")
	await _ticks(20)
	input.call("set_touch_move", Vector2.RIGHT)
	var walked_off := false
	for _tick in 90:
		await _ticks(1)
		if _runner.global_position.z > edge_z and _runner.global_position.y < top_y - 0.45:
			walked_off = true
			break
	input.call("set_touch_move", Vector2.ZERO)
	_check(walked_off, "Chibi steps off the side of the shelf before the fixture reseed")
	await _capture("drop_from_shelf")
	if not walked_off:
		await _finish()
		return

	controller.call("start_at_developer_section", &"debug_zone_2")
	await _ticks(2)
	var position_error := Vector2(_runner.global_position.x - start_marker.global_position.x,
		_runner.global_position.z - start_marker.global_position.z).length()
	var target_yaw := start_marker.global_rotation.y
	var yaw_error := absf(angle_difference(_runner.global_rotation.y, target_yaw))
	var camera_yaw_error := absf(angle_difference(float(camera.get("yaw")), target_yaw))
	var expected_pitch := float(start_marker.get_meta("camera_pitch", -0.18))
	_check(position_error < 0.12 and yaw_error < 0.03
		and camera_yaw_error < 0.03
		and absf(float(camera.get("pitch")) - expected_pitch) < 0.03
		and String(_runner.get("current_state")) == "Locomotion" and _runner.get_collision_mask_value(1),
		"DeveloperStart fixture reseed restores marker position, heading, camera framing, and locomotion (pos Δ %.3f, yaw Δ %.3f, camera Δ %.3f, pitch %.3f/%.3f)"
		% [position_error, yaw_error, camera_yaw_error, float(camera.get("pitch")), expected_pitch])
	await _capture("developer_start")

	var second: Dictionary = await _driver.call("drive_from_dry_exit",
		self, _level, _runner, Callable(self, "_check"), _capture_dir)
	_check(bool(second.get("ok", false)), "The same loaded valley replays pole → root → mantle after fixture reseed")
	input.call("clear_touch_input")
	await _finish()


func _capture(label: String) -> void:
	if _capture_dir.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image == null or image.is_empty():
		print("CAPTURE skipped for Root Ledges %s: viewport image empty" % label)
		return
	var error := DirAccess.make_dir_recursive_absolute(_capture_dir)
	if error != OK and error != ERR_ALREADY_EXISTS:
		push_warning("Could not create Root Ledges capture folder %s" % _capture_dir)
		return
	var destination := _capture_dir.path_join("root_ledges_%s.png" % label)
	error = image.save_png(destination)
	if error == OK:
		print("CAPTURE: %s (%s)" % [destination, RenderingServer.get_video_adapter_name()])
	else:
		push_warning("Could not save Root Ledges capture %s (error %d)" % [destination, error])


func _ticks(count: int) -> void:
	for _tick in count:
		await physics_frame
		await process_frame


func _finish() -> void:
	if _level != null and is_instance_valid(_level):
		_level.queue_free()
		await process_frame
	var audio_release_deadline := Time.get_ticks_msec() + 250
	while Time.get_ticks_msec() < audio_release_deadline:
		await process_frame
	print("=== FIRST STEPS ROOT LEDGES: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _check(condition: bool, message: String) -> void:
	if condition:
		_passed += 1
		print("PASS: ", message)
	else:
		_failed += 1
		push_error("FAIL: " + message)
