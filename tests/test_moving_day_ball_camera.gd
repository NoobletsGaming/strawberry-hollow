extends "res://tests/sandboxed_test.gd"
## The driveway view yields to a deliberate orbit and resets on leaving.

const OPEN := preload("res://levels/act_i/opening.tscn")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL: " + message)

func _run() -> void:
	var opening = OPEN.instantiate()
	opening.automatic = false
	root.add_child(opening)
	opening._on_ride_finished()
	opening._change_phase(&"wait")
	opening._enable_runner()
	var stage = opening.stage
	var controller: ChibiPlayer = opening.adaptive_actor.player
	opening.set_player_position(Vector3(-5.5, 0.18, 7.25))
	var ball := Vector3(-4.8, 0.32, 7.25)
	for i in 12:
		stage._shift_ball_camera(0.05, opening.runner, ball)
	_check(stage._ball_pitch_bias < -0.05 and absf(opening.gameplay_camera.h_offset) > 0.1,
		"The nearby ball raises and offsets the follow view")
	controller.look_by(Vector2(30, 0))
	controller._consume_look_input(1.0 / 60.0)
	for i in 12:
		stage._shift_ball_camera(0.05, opening.runner, ball)
	_check(stage._ball_camera_suppressed and is_zero_approx(stage._ball_pitch_bias)
		and is_zero_approx(opening.gameplay_camera.h_offset), "Orbit releases the authored bias")
	stage._shift_ball_camera(0.05, opening.runner, ball + Vector3.RIGHT * 5.0)
	_check(not stage._ball_camera_suppressed, "A new approach can use the bias again")
	stage._reset_ball_camera()
	_check(is_zero_approx(stage._ball_pitch_bias) and is_zero_approx(opening.gameplay_camera.h_offset),
		"Leaving the driveway restores the normal camera")
	opening.queue_free()
	await opening.tree_exited
	await process_frame
	print("MOVING_DAY_BALL_CAMERA ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(1 if failures else 0)
