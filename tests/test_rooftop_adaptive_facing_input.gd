extends SceneTree

## Adaptive facing input stays local to the runner and resets safely in Gym.

const RUNNER_SCENE := "res://features/runner/chibi_runner.tscn"
const LAB_HELPERS := preload("res://tests/movement_lab_test_helpers.gd")

var _checks := 0
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var gym := await LAB_HELPERS.open_gym(self)
	if not _check(gym != null, "Rooftop Gym loads for the character input check"):
		_finish()
		return
	var runner := LAB_HELPERS.runner(gym)
	if not _check(runner != null, "Rooftop Gym provides its production runner"):
		gym.queue_free()
		_finish()
		return
	var safe_spawn := runner.global_position
	var safe_rotation := runner.global_rotation
	_check(not runner.adaptive_grounded_movement
		and not runner.anim_ctrl.is_adaptive_traversal_enabled(),
		"Rooftop keeps its current Baseline profile on normal entry")

	LAB_HELPERS.set_profile(runner, true)
	var adaptive_input := runner.chibi_input
	_check(runner.adaptive_grounded_movement
		and runner.anim_ctrl.is_adaptive_traversal_enabled(),
		"The same production runner can opt into Adaptive for matched comparison runs")
	await _send_right_mouse(adaptive_input, true)
	_check(adaptive_input.is_adaptive_facing_active(),
		"Right mouse requests independent facing during an Adaptive run")
	runner.reset_for_respawn(safe_spawn)
	runner.global_rotation = safe_rotation
	runner.camera_ctrl.reset_after_teleport(true)
	_check(runner.adaptive_grounded_movement and adaptive_input.is_adaptive_facing_active()
		and runner.global_position.distance_to(safe_spawn) < 0.05,
		"A direct shared-runner respawn returns to its start and preserves the selected profile and held facing")
	await _send_right_mouse(adaptive_input, false)
	_check(not adaptive_input.is_adaptive_facing_active(),
		"Releasing the held facing request after respawn clears it")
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
		"A new right mouse hold works after release following respawn")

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
		"Releasing RMB while paused allows a fresh hold after resume")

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

	LAB_HELPERS.set_profile(runner, false)
	await _send_right_mouse(adaptive_input, false)
	await _send_right_mouse(adaptive_input, true)
	_check(not runner.adaptive_grounded_movement
		and not runner.anim_ctrl.is_adaptive_traversal_enabled()
		and not adaptive_input.is_adaptive_facing_active(),
		"Disabling Adaptive restores Baseline input and animation behavior")
	await _send_right_mouse(adaptive_input, false)

	var production_runner := (load(RUNNER_SCENE) as PackedScene).instantiate() as ParkourController
	_check(not production_runner.adaptive_grounded_movement,
		"The shared production runner remains Baseline outside an explicit comparison")
	production_runner.free()
	gym.queue_free()
	await process_frame
	await process_frame
	_finish()


func _send_right_mouse(input_owner: ChibiInput, pressed: bool, through_viewport: bool = false) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_RIGHT
	event.button_mask = MOUSE_BUTTON_MASK_RIGHT if pressed else 0
	event.pressed = pressed
	if through_viewport:
		Input.parse_input_event(event)
		input_owner.get_viewport().push_input(event, true)
	else:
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
	print("=== ROOFTOP ADAPTIVE FACING INPUT: %d checks, %d failures ===" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
