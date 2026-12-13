extends SceneTree

const RUNNER_SCENE: PackedScene = preload("res://features/runner/chibi_runner.tscn")

var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var runner := RUNNER_SCENE.instantiate() as ParkourController
	runner.position = Vector3(2.0, 3.0, -4.0)
	var read_view := runner.get_read_view()
	_expect(not read_view.is_available(), "view is unavailable before the runner enters the tree")
	_expect(read_view.get_world_position() == Vector3.ZERO, "unavailable position has a neutral value")
	_expect(read_view.get_capsule_center_world() == Vector3.ZERO, "unavailable capsule center has a neutral value")
	_expect(not read_view.is_grounded(), "unavailable grounded state is false")
	_expect(is_zero_approx(read_view.get_planar_speed()), "unavailable planar speed is zero")
	_expect(read_view.get_movement_mode().is_empty(), "unavailable movement mode is empty")
	_expect(not read_view.has_active_water(), "unavailable water query is false")

	root.add_child(runner)
	await process_frame
	runner.global_position = Vector3(2.0, 3.0, -4.0)
	runner.transition_to("Slide")
	runner.resolved_planar_speed = 3.25
	_expect(read_view.is_available(), "view becomes available when the runner enters the tree")
	_expect(runner.get_read_view() == read_view, "controller returns one cached view")
	_expect(read_view.get_world_position() == Vector3(2.0, 3.0, -4.0), "position reads live runner position")
	_expect(read_view.get_capsule_center_world() == Vector3(2.0, 3.6, -4.0), "capsule center reads the configured capsule")
	_expect(read_view.is_grounded() == runner.is_on_floor(), "grounded query mirrors CharacterBody3D")
	_expect(is_equal_approx(read_view.get_planar_speed(), 3.25), "planar speed reads live runner telemetry")
	_expect(read_view.get_movement_mode() == "Slide", "movement mode reads the current state label")
	_expect(not read_view.has_active_water(), "water query is false when no body is active")

	runner.global_position = Vector3(-1.0, 5.0, 7.0)
	runner.transition_to("Locomotion")
	runner.resolved_planar_speed = 1.75
	_expect(read_view.get_world_position() == Vector3(-1.0, 5.0, 7.0), "position is not a cached snapshot")
	_expect(read_view.get_capsule_center_world() == Vector3(-1.0, 5.6, 7.0), "capsule center updates with position")
	_expect(read_view.get_movement_mode() == "Locomotion", "movement mode updates live")
	_expect(is_equal_approx(read_view.get_planar_speed(), 1.75), "planar speed updates live")

	var second_runner := RUNNER_SCENE.instantiate() as ParkourController
	second_runner.position = Vector3(10.0, 3.0, 0.0)
	root.add_child(second_runner)
	await process_frame
	var second_view := second_runner.get_read_view()
	second_runner.transition_to("Slide")
	var first_state_while_second_slides := runner.get_motion_state_id()
	var second_slide_state := second_runner.get_motion_state_id()
	_expect(second_view.get_movement_mode() == "Slide"
		and read_view.get_movement_mode() == "Locomotion"
		and first_state_while_second_slides != null and second_slide_state != null
		and first_state_while_second_slides.key == &"Locomotion"
		and second_slide_state.key == &"Slide",
		"Each runner owns an independent FSM state and accepted movement mode")
	runner.transition_to("Slide")
	_expect(read_view.get_movement_mode() == "Slide"
		and second_view.get_movement_mode() == "Slide"
		and runner.get_motion_state_id() != null
		and second_runner.get_motion_state_id() != null
		and runner.get_motion_state_id().key == &"Slide"
		and second_runner.get_motion_state_id().key == &"Slide",
		"Transitions update only their runner while both live views remain current")
	second_runner.transition_to("Locomotion")
	_expect(second_view.get_movement_mode() == "Locomotion"
		and read_view.get_movement_mode() == "Slide",
		"Returning one runner to Locomotion leaves the other runner's mode unchanged")
	runner.transition_to("Locomotion")
	second_runner.queue_free()
	await process_frame

	var water := WaterBody3D.new()
	root.add_child(water)
	runner.set_active_water_body(water)
	_expect(read_view.has_active_water(), "water query reports an assigned active body without exposing it")
	runner.set_active_water_body(null)
	_expect(not read_view.has_active_water(), "water query clears after active body removal")
	water.queue_free()
	await process_frame

	root.remove_child(runner)
	_expect(not read_view.is_available(), "view becomes unavailable while the runner leaves the tree")
	_expect(read_view.get_world_position() == Vector3.ZERO, "detached runner position has a neutral value")
	runner.free()
	_expect(not read_view.is_available(), "view becomes unavailable after runner destruction")
	_expect(read_view.get_movement_mode().is_empty(), "destroyed runner mode has a neutral value")

	if _failures.is_empty():
		print("PASS runner read view values and lifetime")
		quit(0)
		return
	for failure in _failures:
		printerr("FAIL " + failure)
	quit(1)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
		printerr(message)
