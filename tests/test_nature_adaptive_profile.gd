extends SceneTree

## Course-only profile isolation and facing reset regressions.
## Run with: godot --headless --path . --script res://tests/test_nature_adaptive_profile.gd

const COURSE_SCENE := "res://levels/nature_obstacle_course/nature_obstacle_course.tscn"
const RUNNER_SCENE := "res://features/runner/chibi_runner.tscn"

var _checks := 0
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var default_course := await _open_course(true)
	if default_course == null:
		_finish()
		return
	var adaptive_runner := default_course.get_node("Runner") as ParkourController
	var adaptive_input := adaptive_runner.chibi_input
	_check(default_course.get_active_movement_profile() == &"adaptive"
		and adaptive_runner.adaptive_grounded_movement
		and adaptive_runner.anim_ctrl.is_adaptive_traversal_enabled(),
		"The normal Nature Course visit opts its production runner and animation bindings into Adaptive")

	await _send_right_mouse(adaptive_input, true)
	_check(adaptive_input.is_adaptive_facing_active(),
		"Right mouse requests independent facing during an Adaptive course visit")
	default_course.restart_from_checkpoint()
	_check(not adaptive_input.is_adaptive_facing_active()
		and default_course.get_active_movement_profile() == &"adaptive"
		and adaptive_runner.adaptive_grounded_movement,
		"Checkpoint reset clears facing and retains Adaptive")
	await _send_right_mouse(adaptive_input, true)
	adaptive_input.guard_adaptive_facing_until_released()
	_check(not adaptive_input.is_adaptive_facing_active()
		and adaptive_input.is_adaptive_facing_release_guarded(),
		"The input guard blocks an active hold until release")
	await _send_right_mouse(adaptive_input, true)
	_check(not adaptive_input.is_adaptive_facing_active(),
		"The held facing request cannot return before right mouse is released")
	await _send_right_mouse(adaptive_input, false)
	await _send_right_mouse(adaptive_input, true)
	_check(adaptive_input.is_adaptive_facing_active(),
		"A new right mouse hold works after release following checkpoint reset")

	adaptive_input.set_menu_open(true)
	_check(not adaptive_input.is_adaptive_facing_active()
		and adaptive_input.is_adaptive_facing_release_guarded(),
		"Opening pause clears independent facing and guards the held button")
	paused = true
	await _send_right_mouse(adaptive_input, false, true)
	paused = false
	adaptive_input.set_menu_open(false)
	await physics_frame
	await _send_right_mouse(adaptive_input, true, true)
	_check(adaptive_input.is_adaptive_facing_active(),
		"Releasing RMB while the SceneTree is paused allows a fresh hold after resume")

	adaptive_input.set_gameplay_input_suppressed(true)
	_check(not adaptive_input.is_adaptive_facing_active(),
		"Gameplay input suppression clears an active facing request")
	adaptive_input.set_gameplay_input_suppressed(false)
	await _send_right_mouse(adaptive_input, true)
	_check(adaptive_input.is_adaptive_facing_active(),
		"A new right mouse hold works after gameplay input resumes")
	await _send_right_mouse(adaptive_input, false)
	await _send_right_mouse(adaptive_input, true)
	_check(adaptive_input.is_adaptive_facing_active(),
		"A fresh right mouse hold works after suppressed input is released")
	adaptive_input._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_check(not adaptive_input.is_adaptive_facing_active()
		and adaptive_input.is_adaptive_facing_release_guarded(),
		"Losing application focus clears and guards an active facing hold")
	await _send_right_mouse(adaptive_input, true)
	_check(not adaptive_input.is_adaptive_facing_active(),
		"A held facing button stays blocked after focus returns")
	await _send_right_mouse(adaptive_input, false)
	await _send_right_mouse(adaptive_input, true)
	_check(adaptive_input.is_adaptive_facing_active(),
		"A new facing hold works after the focused-window release")

	default_course.queue_free()
	await process_frame
	await process_frame
	_check(not is_instance_valid(adaptive_runner),
		"Freeing the Nature Course visit destroys its Adaptive runner and input owner")

	var baseline_course := await _open_course(false)
	if baseline_course == null:
		_finish()
		return
	var baseline_runner := baseline_course.get_node("Runner") as ParkourController
	_check(baseline_course.get_active_movement_profile() == &"baseline"
		and not baseline_runner.adaptive_grounded_movement
		and not baseline_runner.anim_ctrl.is_adaptive_traversal_enabled()
		and baseline_course.get_node_or_null("RunnerAutomaticReactions") == null,
		"The same Nature Course scene retains its Baseline animation and reaction profile")
	var baseline_start := baseline_course.get_node("Checkpoints/Start") as Marker3D
	baseline_runner.velocity = Vector3(2.0, 0.0, -1.0)
	baseline_course.restart_from_checkpoint()
	_check(baseline_course.get_active_movement_profile() == &"baseline"
		and baseline_runner.global_position.is_equal_approx(baseline_start.global_position)
		and baseline_runner.velocity.length_squared() < 0.0001,
		"Baseline uses the same course checkpoint reset and retains its profile")
	await _send_right_mouse(baseline_runner.chibi_input, true)
	_check(not baseline_runner.chibi_input.is_adaptive_facing_active(),
		"Baseline course input cannot request Adaptive independent facing")
	await _send_right_mouse(baseline_runner.chibi_input, false)

	var production_runner := (load(RUNNER_SCENE) as PackedScene).instantiate() as ParkourController
	_check(not production_runner.adaptive_grounded_movement,
		"The shared production runner remains Baseline outside a course opt-in")
	production_runner.free()
	baseline_course.queue_free()
	await process_frame
	await process_frame
	_finish()


func _open_course(use_adaptive: bool) -> Node3D:
	var packed := load(COURSE_SCENE) as PackedScene
	if not _check(packed != null, "The Nature Course scene resource loads"):
		return null
	var course := packed.instantiate() as Node3D
	course.set("adaptive_grounded_movement_enabled", use_adaptive)
	root.add_child(course)
	current_scene = course
	for _frame in 8:
		await physics_frame
	var runner := course.get_node_or_null("Runner") as ParkourController
	if not _check(runner != null and runner.is_on_floor(),
		"The Nature Course runner reaches a stable ground contact"):
		return null
	return course


func _send_right_mouse(input_owner: ChibiInput, pressed: bool, through_viewport: bool = false) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_RIGHT
	event.button_mask = MOUSE_BUTTON_MASK_RIGHT if pressed else 0
	event.pressed = pressed
	if through_viewport:
		# Preserve global button state as well as normal input delivery. This
		# matters when the game resumes while a device button is still held.
		Input.parse_input_event(event)
		input_owner.get_viewport().push_input(event, true)
	else:
		# Direct dispatch keeps local guard checks independent from OS input state.
		input_owner.call("_input", event)
	await process_frame


func _check(condition: bool, description: String) -> bool:
	_checks += 1
	if condition:
		print("[PASS] ", description)
		return true
	_failures += 1
	printerr("[FAIL] ", description)
	return false


func _finish() -> void:
	print("=== NATURE ADAPTIVE PROFILE: %d checks, %d failures ===" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
