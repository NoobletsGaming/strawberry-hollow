extends "res://tests/sandboxed_test.gd"

## Run with CHIBI_BALANCE_ROPE_CAPTURE_DIR set to save fixed-camera screenshots.
const GYM := preload("res://levels/rooftop_gym/rooftop_parkour_gym.tscn")
var _runner: ParkourController
var _rope: BalanceRope
var _skeleton: Skeleton3D
var _review_camera: Camera3D
var _capture_dir := ""
var _failed := 0
var _grip_frames := 0
var _grip_error := 0.0
var _wrong_hand_frames := 0
var _supported_frames := 0
var _corner_frames := 0
var _peak_grip := ""


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var gym := GYM.instantiate()
	gym.set("legacy_gym", true)
	root.add_child(gym)
	current_scene = gym
	_runner = gym.get_node("ChibiRunner")
	_skeleton = _runner.find_children("*", "Skeleton3D", true, false).front()
	_rope = gym.get_node("Zone4_AerialCircuit/BalanceRopePractice/BalanceRope")
	if not _check(_rope.posts().size() == 3 and _rope.geometry.bends.size() == 1, "The Rooftop Gym scene loads the three-post rope"):
		quit(1)
		return
	_capture_dir = OS.get_environment("CHIBI_BALANCE_ROPE_CAPTURE_DIR")
	if not _capture_dir.is_empty() and DisplayServer.get_name() != "headless":
		DirAccess.make_dir_recursive_absolute(_capture_dir)
		_review_camera = Camera3D.new()
		_review_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		_review_camera.fov = 41.0
		gym.add_child(_review_camera)
		_runner.touch_hud.hide()

	await _cross(false)
	await _cross(true)
	await _test_reversal()
	await _test_jump_from_post()
	gym.queue_free()
	await process_frame
	print("Balance rope regression finished with %d failures" % _failed)
	quit(0 if _failed == 0 else 1)


func _cross(reverse: bool) -> void:
	var bend := _rope.geometry.bends[0]
	var start_xz := Vector3(-13.55, 0.88, -39.43) if reverse else Vector3(-8.57, 0.88, -34.45)
	var label := "touch-reverse" if reverse else "keyboard-forward"
	await _spawn(start_xz, -PI * 0.5 if reverse else 0.0)
	var pad_position := _runner.global_position
	_set_input(reverse, true)
	var attached := await _wait_for_state("BalanceRope", 80)
	if not _check(attached, "%s walks from the pad onto the rope (%s)" % [label, _runner.global_position]):
		_set_input(reverse, false)
		return
	var entry_progress := _runner._beam_progress if not reverse else _rope.geometry.length - _runner._beam_progress
	_check(entry_progress <= 0.20 and _runner.global_position.distance_to(pad_position) <= 0.85,
		"%s attaches promptly at the pad end (%.3f m onto the route, %.3f m from spawn)" % [
			label, entry_progress, _runner.global_position.distance_to(pad_position)])
	var center := (bend.start + bend.end) * 0.5
	_grip_frames = 0
	_grip_error = 0.0
	_wrong_hand_frames = 0
	_supported_frames = 0
	_corner_frames = 0
	var side := 1 if reverse else 0
	var sample := _observe_bend.bind(side)
	_skeleton.skeleton_updated.connect(sample)
	var reached := await _wait_for_progress(center, reverse)
	_check(reached, "%s reaches the middle with the original approach input (progress %.3f)" % [label, _runner._beam_progress])
	if reached:
		_set_input(reverse, false)
		var stopped_at := _runner._beam_progress
		await _steps(12)
		_check(absf(_runner._beam_progress - stopped_at) < 0.035 and _runner.current_state == "BalanceRope",
			"%s can stop and hold on at the post" % label)
		await _capture(label + "-grip", bend.center, reverse)
		_set_input(reverse, true)
		var clear := bend.start - 0.30 if reverse else bend.end + 0.30
		reached = await _wait_for_progress(clear, reverse)
		_check(reached, "%s guides feet onto the next span while holding the approach input" % label)
	_skeleton.skeleton_updated.disconnect(sample)
	_check(_grip_frames >= 10 and _wrong_hand_frames == 0 and _grip_error < 0.035,
		"%s holds with only the inside hand (%d samples, %.3f m max wrist error%s)" % [
			label, _grip_frames, _grip_error, "" if _grip_error < 0.035 else ", " + _peak_grip])
	_check(_corner_frames >= 10 and _supported_frames == _corner_frames,
		"%s keeps a foot supported during the bend (%d/%d samples)" % [label, _supported_frames, _corner_frames])
	_set_input(reverse, false)
	if reached:
		# Aim along the exit span after the guided part of the turn.
		if reverse:
			_runner.chibi_input.set_touch_move(Vector2.DOWN)
		else:
			Input.action_press(&"move_left")
		var dismounted := await _wait_for_state("Locomotion", 220)
		Input.action_release(&"move_left")
		_runner.chibi_input.set_touch_move(Vector2.ZERO)
		await _steps(8)
		_check(dismounted and _runner.is_on_floor() and not _runner.has_balance_footing(),
			"%s steps off onto the far pad" % label)


func _test_jump_from_post() -> void:
	var bend := _rope.geometry.bends[0]
	var middle := (bend.start + bend.end) * 0.5
	var axis := _rope.axis_at(middle)
	await _spawn(_rope.feet_at(middle) + Vector3.UP * 0.10, atan2(-axis.x, -axis.z))
	if _check(await _wait_for_state("BalanceRope", 40), "A gentle landing can attach directly on the bend"):
		_runner.request_jump()
		await _steps(2)
		_check(_runner.current_state == "Locomotion" and not _runner.has_balance_footing() and _runner.velocity.y > 1.0,
			"Jumping from the post releases both contacts immediately")


func _test_reversal() -> void:
	var bend := _rope.geometry.bends[0]
	await _spawn(Vector3(-8.57, 0.88, -34.45), 0.0)
	Input.action_release(&"move_back")
	Input.action_press(&"move_forward")
	var entered := await _wait_for_state("BalanceRope", 80)
	var reached_turn := entered and await _wait_for_progress(bend.start + 0.22, false)
	_check(reached_turn, "A player can approach the bend before reversing")
	if reached_turn:
		Input.action_release(&"move_forward")
		Input.action_press(&"move_back")
		var backed_up := await _wait_for_progress(bend.start - 0.34, true)
		_check(backed_up and _runner.current_state == "BalanceRope",
			"Reversing backs out of the bend onto the approach span")
		if backed_up:
			Input.action_release(&"move_back")
			Input.action_press(&"move_forward")
			var crossed_again := await _wait_for_progress(bend.end + 0.36, false)
			_check(crossed_again and _runner.current_state == "BalanceRope",
				"Reversing and re-entering the bend guides the feet across again")
	Input.action_release(&"move_forward")
	Input.action_release(&"move_back")


func _spawn(position: Vector3, yaw: float) -> void:
	_runner.chibi_input.set_touch_move(Vector2.ZERO)
	_runner.reset_for_respawn(position)
	_runner.rotation.y = yaw
	_runner.camera_ctrl.yaw = 0.0
	await _steps(16)


func _set_input(touch: bool, enabled: bool) -> void:
	if touch:
		_runner.chibi_input.set_touch_move(Vector2.RIGHT if enabled else Vector2.ZERO)
	elif enabled:
		Input.action_press(&"move_forward")
	else:
		Input.action_release(&"move_forward")


func _wait_for_state(state: String, ticks: int) -> bool:
	for i in ticks:
		if _runner.current_state == state:
			return true
		await physics_frame
	return _runner.current_state == state


func _wait_for_progress(progress: float, reverse: bool) -> bool:
	for i in 240:
		if _runner.current_state != "BalanceRope":
			return false
		if (_runner._beam_progress <= progress if reverse else _runner._beam_progress >= progress):
			return true
		await physics_frame
	return false


func _observe_bend(side: int) -> void:
	var grip := _runner.get_balance_rope_grip(side)
	if _runner.get_balance_rope_grip(1 - side).w > 0.001:
		_wrong_hand_frames += 1
	if grip.w < 0.99:
		return
	var wrist := _skeleton.find_bone("hand_l" if side == 0 else "hand_r")
	var skel_world := _skeleton.get_global_transform_interpolated()
	var actual := skel_world * _skeleton.get_bone_global_pose(wrist).origin
	var target := Vector3(grip.x, grip.y, grip.z)
	var error := actual.distance_to(target)
	if error > _grip_error:
		_grip_error = error
		var lower := skel_world * _skeleton.get_bone_global_pose(_skeleton.get_bone_parent(wrist)).origin
		var upper := skel_world * _skeleton.get_bone_global_pose(_skeleton.get_bone_parent(_skeleton.get_bone_parent(wrist))).origin
		_peak_grip = "progress %.3f, weight %.3f, arm %.3f m, target %.3f m from shoulder, wrist offset %s" % [
			_runner._beam_progress, grip.w, upper.distance_to(lower) + lower.distance_to(actual), upper.distance_to(target), actual - target]
	_grip_frames += 1
	_corner_frames += 1
	for foot in 2:
		var contact := _runner.get_balance_foot_target(foot).origin
		var local := _rope.to_local(contact)
		var rope_top := _rope.geometry.at(_rope.geometry.nearest_distance(local))
		if absf(rope_top.y - local.y) < 0.008:
			_supported_frames += 1
			break


func _capture(label: String, center: Vector3, reverse: bool) -> void:
	if _review_camera == null:
		return
	var center_world := _rope.to_global(center)
	var travel_axis := _rope.axis_at(_runner._beam_progress) * _runner._beam_direction
	var radial := _runner.global_position - center_world
	radial.y = 0.0
	var view_from := (travel_axis + radial.normalized() * 0.30).normalized()
	_review_camera.position = center_world + view_from * 3.0 + Vector3.UP * 1.05
	_review_camera.look_at(center_world + Vector3.UP * 0.43)
	_review_camera.make_current()
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var path := _capture_dir.path_join(label + ".png")
	var image := root.get_texture().get_image()
	_check(image.save_png(path) == OK, "Saved %s grip capture to %s" % ["right-hand" if reverse else "left-hand", path])


func _steps(count: int) -> void:
	for i in count:
		await physics_frame


func _check(ok: bool, message: String) -> bool:
	print("%s %s" % ["[PASS]" if ok else "[FAIL]", message])
	if not ok:
		_failed += 1
	return ok
