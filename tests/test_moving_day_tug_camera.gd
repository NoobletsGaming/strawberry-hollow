extends "res://tests/sandboxed_test.gd"
## Family framing remains bounded and yields to the player's orbit.

const OPEN := preload("res://levels/act_i/opening.tscn")
const CAMERA := preload("res://features/act_opening/tug_camera.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL: " + message)

func _run() -> void:
	# A nearer silhouette blocks the view, while a distant one does not.
	var face := Vector3(0.10, -0.05, 2.0)
	_check(CAMERA.obstruction(face, Vector3(0.10, -0.05, 1.0), 0.20, 16.0 / 9.0, 65.0) > 0.9,
		"A foreground head obscures the face")
	_check(is_zero_approx(CAMERA.obstruction(face, Vector3(0.10, -0.05, 3.0), 0.20, 16.0 / 9.0, 65.0)),
		"A background head does not obscure the face")
	var origin := Vector3(0, 1.2, 0)
	var child := Vector3(0, 1.1, 0.3)
	var eyes := Vector3(0, 1.5, -1)
	var hand := Vector3(0.2, 1.4, -1)
	var dad := Vector3(1.4, 1.6, -1)
	var bias := CAMERA.choose(origin, 3.0, 0.0, 0.0, 16.0 / 9.0, 65.0, child, eyes, hand, dad)
	var neutral := CAMERA.score(origin, 3.0, 0.0, 0.0, 16.0 / 9.0, 65.0, child, eyes, hand, dad)
	var chosen := CAMERA.score(origin, 3.0, bias.y, bias.x, 16.0 / 9.0, 65.0, child, eyes, hand, dad)
	_check(chosen > neutral + 0.1, "The shoulder view opens a sightline past the child")
	var opening = OPEN.instantiate()
	opening.automatic = false
	root.add_child(opening)
	opening._on_ride_finished()
	opening.advance(7.1)
	var stage = opening.stage
	var controller: ChibiPlayer = opening.adaptive_actor.player
	opening.set_player_position(stage.mother.global_position + Vector3(-0.65, 0.01, 0.0))
	opening.runner.velocity = Vector3.ZERO
	var orbit := Vector2(float(controller.get("_camera_yaw")), float(controller.get("_camera_pitch")))
	for i in 12:
		stage._update_tug_camera(0.05, opening, controller)
	_check(stage._tug_priority and absf(stage._tug_bias.x) <= CAMERA.YAW_LIMIT + 0.001 \
		and absf(stage._tug_bias.y) <= CAMERA.PITCH_LIMIT + 0.001,
		"Near Mum, the temporary camera stays within its limits")
	_check(is_equal_approx(float(controller.get("_camera_yaw")), orbit.x)
		and is_equal_approx(float(controller.get("_camera_pitch")), orbit.y),
		"The authored view does not change the user's orbit")
	controller.look_by(Vector2(35, -12))
	controller._consume_look_input(1.0 / 60.0)
	stage._update_tug_camera(0.05, opening, controller)
	_check(stage._tug_suppressed and stage._tug_bias.is_zero_approx(),
		"A deliberate look immediately releases the camera")
	opening.runner.velocity = Vector3(1.0, 0.0, 0.0)
	stage._update_tug_camera(0.05, opening, controller)
	_check(not stage._tug_priority and stage._tug_bias.is_zero_approx(),
		"Walking leaves the camera under player control")
	opening.queue_free()
	await opening.tree_exited
	await process_frame
	print("MOVING_DAY_TUG_CAMERA ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(1 if failures else 0)
