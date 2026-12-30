extends "res://tests/sandboxed_test.gd"
## Dad steps into a nearby lane while leaving room around Mum.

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
	var stage = opening.stage
	stage.animate(0.0, &"wait", 0, 0.0)
	var facing: Vector3 = stage.father.global_basis.z
	facing.y = 0.0
	facing = facing.normalized()
	var lateral := facing.cross(Vector3.UP).normalized()
	var anchor: Vector3 = stage.father_rig.rest_toe("r") + facing * 0.241 + Vector3.UP * 0.032
	var centre := anchor + facing * 0.8 + lateral * 0.43
	stage.ball_motion.reset(centre)
	stage.ball_motion.kick(-facing, 3.0)
	for i in 5:
		stage._step_dad(0.05, centre)
		stage.pose(stage.father, stage.DAD_WAIT + stage._dad_step, stage.DAD_LOOK + stage._dad_step)
	_check(stage._dad_step.length() > 0.15, "Dad takes a short step for the offset ball")
	_check(stage.father.global_position.distance_to(stage.to_global(stage.MUM_WAIT)) >= 0.68,
		"Dad's step leaves space for Mum")
	stage.ball_motion.velocity = Vector3.ZERO
	for i in 8:
		stage._step_dad(0.05, centre)
	_check(stage._dad_step.length() < 0.001, "Dad returns to his mark after the ball stops")
	opening.queue_free()
	await opening.tree_exited
	await process_frame
	print("MOVING_DAY_DAD_SHUFFLE ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(1 if failures else 0)
