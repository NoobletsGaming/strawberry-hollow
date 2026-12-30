extends "res://tests/sandboxed_test.gd"
## The family picture remains optional, and previewing never moves the saved player.

const OPENING := preload("res://levels/act_i/opening.tscn")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	if ok:
		print("PASS: ", label)
	else:
		failures += 1
		push_error("FAIL: " + label)

func _run() -> void:
	var opening: Node = OPENING.instantiate()
	opening.set("automatic", false)
	root.add_child(opening)
	opening._on_ride_finished()
	opening.advance(7.1)
	opening.set_player_position(Vector3(5, 0.17, 8))
	for _i in 3:
		for pressed: bool in [true, false]:
			var pad := InputEventJoypadButton.new()
			pad.button_index = JOY_BUTTON_X
			pad.pressed = pressed
			root.push_input(pad, true)
		opening.advance(0.9)
	_check(opening.photo_ready and opening.phase == &"wait",
		"The mapped controller action invites the photo without moving Chibi")
	opening._on_request_pressed()
	_check(not opening.photo_choices.previewing() and opening.phase == &"wait",
		"The picture cannot start from far away")
	opening.set_player_position(Vector3(0.5, -0.45, 3.5))
	var before: Transform3D = opening.runner.global_transform
	var lens: Transform3D = opening.photo_camera.global_transform
	opening._on_request_pressed()
	_check(opening.photo_choices.previewing(), "The pose sheet opens beside the family")
	opening.photo_choices._select(1)
	_check(opening.photo_pose == &"bunny", "A pose can be selected before joining")
	_check(opening.photo_choices.feet_before_preview().is_equal_approx(before.origin),
		"Saving during the preview retains the player's original feet")
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	opening.photo_choices._input(escape)
	_check(not opening.photo_choices.previewing() and opening.phase == &"wait"
		and opening.runner.global_transform.is_equal_approx(before)
		and opening.photo_camera.global_transform.is_equal_approx(lens),
		"Cancel restores free play and the original camera")
	opening._on_request_pressed()
	opening.photo_choices._select(2)
	opening.photo_choices._join_photo()
	_check(opening.phase == &"photo" and opening.photo_pose == &"silly"
		and opening._photo_start.is_equal_approx(before.origin),
		"Joining starts the real photograph from the original position")
	opening.advance(3.1)
	_check(opening.shutter_count == 1, "The chosen pose reaches the shutter")
	print("MOVING_DAY_PHOTO ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(1 if failures else 0)
