extends SceneTree

## Samples the visible pose after the skeleton's complete modifier stack.
const COURSE := preload("res://levels/nature_obstacle_course/nature_obstacle_course.tscn")
const MAX_CONTACT_ERROR := 0.03
const LOADED_WEIGHT := 0.85

var _course: Node3D
var _runner: ParkourController
var _support_group: Node3D
var _samples := 0
var _worst_error := 0.0
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_course = COURSE.instantiate()
	root.add_child(_course)
	current_scene = _course
	await _ticks(3)
	_runner = _course.get_node("Runner") as ParkourController
	var binder := _runner.get_node("ChibiRigBinder") as ChibiRigBinder
	binder.skeleton.skeleton_updated.connect(_sample_supported_feet)
	await _check_mouse_through_reset()
	var roots: Node3D = _course.get_node("FixtureRoutes/IrregularRootCrossings")
	for x: float in [-0.60, -0.30]:
		await _check_crossing(roots, Vector3(x, 0.03, -20.7), 52, 1.0)
	var rock := _course.get_node("FittedWoodlandProps/CreekBankBoulder") as Node3D
	# Start on the walkable facets of the collision-fitted rock and walk over the crest.
	for route: Vector3 in [Vector3(-9.05, 0.80, -11.20), Vector3(-8.8, 0.75, -10.95)]:
		await _check_crossing(rock, route, 34, 0.45)
	binder.skeleton.skeleton_updated.disconnect(_sample_supported_feet)
	_course.queue_free()
	await _ticks(2)
	print("Nature traversal contact checks: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)


func _check_mouse_through_reset() -> void:
	await _right_mouse(true)
	_check(_runner.chibi_input.is_adaptive_facing_active(),
		"Right mouse activates Adaptive camera-facing movement before reset")
	_course.restart_from_checkpoint()
	await _ticks(3)
	_check(_runner.chibi_input.is_adaptive_facing_release_guarded()
		and not _runner.chibi_input.is_adaptive_facing_active(),
		"Checkpoint reset guards the still-held right mouse button")
	await _right_mouse(false)
	_check(not _runner.chibi_input.is_adaptive_facing_release_guarded()
		and not _runner.chibi_input.is_adaptive_facing_active(),
		"Releasing right mouse clears the guard")
	await _right_mouse(true)
	_check(_runner.chibi_input.is_adaptive_facing_active(),
		"A fresh right mouse press works after reset")
	await _right_mouse(false)


func _right_mouse(pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_RIGHT
	event.pressed = pressed
	event.position = Vector2(640.0, 360.0)
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await _ticks(2)


func _check_crossing(surfaces: Node3D, position: Vector3, ticks: int, input_amount: float) -> void:
	_course.restart_from_checkpoint()
	await _ticks(3)
	_runner.reset_for_respawn(position)
	_runner.camera_ctrl.reset_after_teleport(true)
	await _ticks(12)
	_samples = 0
	_worst_error = 0.0
	_support_group = surfaces
	_runner.chibi_input.set_touch_move(Vector2(0.0, -input_amount))
	await _ticks(ticks)
	_runner.chibi_input.set_touch_move(Vector2.ZERO)
	_support_group = null
	print("Moving grounded contacts on %s from %s: %d render samples, max %.4f m" % [
		surfaces.name, position, _samples, _worst_error,
	])
	_check(_samples >= 2 and _worst_error <= MAX_CONTACT_ERROR,
		"Moving Chibi keeps a loaded sole within 3 cm on %s collision" % surfaces.name)


func _sample_supported_feet() -> void:
	if not is_instance_valid(_support_group) or _runner.current_state != "Locomotion" \
			or Vector2(_runner.get_real_velocity().x, _runner.get_real_velocity().z).length() < 0.35:
		return
	var pose := _runner.pose_mod
	for side in 2:
		if pose.get_ground_foot_contact_weight(side) < LOADED_WEIGHT:
			continue
		# Read the accepted support before any probe that rejects a high error.
		var foot: Object = pose._ground_feet[side]
		var support: Node3D = foot.support
		if not foot.planted or not is_instance_valid(support) \
				or (support != _support_group and not _support_group.is_ancestor_of(support)):
			continue
		var target := pose.get_ground_contact_target_world(side)
		var sole := pose.get_visible_sole_world(side)
		_samples += 1
		_worst_error = maxf(_worst_error, target.distance_to(sole))


func _ticks(count: int) -> void:
	for _tick in count:
		await physics_frame
		await process_frame


func _check(condition: bool, description: String) -> void:
	print("PASS: " + description if condition else "FAIL: " + description)
	if not condition:
		_failures += 1
