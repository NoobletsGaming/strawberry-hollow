extends "res://tests/sandboxed_test.gd"
## Check the safe checkpoint format and the shared, deterministic ball.

const RECORD := preload("res://features/act_opening/arrival_record.gd")
const BALL := preload("res://features/act_opening/ball_motion.gd")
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
	var record := {"version": 1, "checkpoint": "bedroom", "window_seen": true,
		"photo_pose": "bunny", "map_taken": false, "invited": false}
	for checkpoint: StringName in [&"home", &"bedroom", &"quiet", &"ready", &"park"]:
		record.checkpoint = str(checkpoint)
		_check(RECORD.valid(record), "Accepts legacy checkpoint " + str(checkpoint))
	record.checkpoint = "log_climb"
	_check(not RECORD.valid(record), "Rejects transient poses")
	record.checkpoint = "park"
	record.window_seen = "true"
	_check(not RECORD.valid(record), "Rejects incorrectly typed flags")
	record.window_seen = true
	record.photo_pose = "unknown"
	_check(not RECORD.valid(record), "Rejects unknown photo poses")
	var current := {"version": 2, "checkpoint": "quiet", "window_seen": true,
		"photo_pose": "smile", "map_taken": false, "invited": false,
		"trainers": false, "scarf": false, "goggles": false}
	_check(RECORD.valid(current), "Accepts the quiet house before packing")
	current.trainers = true
	_check(RECORD.valid(current), "Accepts trainers only")
	current.trainers = false
	current.scarf = true
	_check(RECORD.valid(current), "Accepts scarf only")
	current.goggles = true
	_check(not RECORD.valid(current), "Rejects goggles without both items")
	current.trainers = true
	current.checkpoint = "ready"
	_check(RECORD.valid(current), "Accepts the fully packed house")
	current.checkpoint = "porch"
	_check(not RECORD.valid(current), "Rejects an exit without the map")
	current.map_taken = true
	_check(RECORD.valid(current), "Accepts a packed porch exit")
	current.checkpoint = "park"
	current.invited = true
	_check(RECORD.valid(current), "Accepts the park after meeting the butterfly")
	current.checkpoint = "ready"
	_check(not RECORD.valid(current), "Rejects a butterfly invitation before the park")
	current.invited = false
	current.trainers = "true"
	_check(not RECORD.valid(current), "Rejects non-boolean equipment flags")
	var ball := BALL.new()
	var bounds := Rect2(0, 0, 10, 10)
	ball.reset(Vector3(2, 0, 2))
	ball.advance(0.1, Vector3(1.5, 0, 2), Vector3.RIGHT * 3, bounds)
	_check(ball.kick_count == 1 and ball.position.x > 2, "Running kicks the ball")
	_check(not ball.orientation.is_equal_approx(Basis.IDENTITY), "The ball rolls as it travels")
	var kicked := ball.position
	for _i in 120:
		ball.advance(1.0 / 60.0, Vector3(-20, 0, -20), Vector3.ZERO, bounds)
	_check(ball.position.distance_to(kicked) > 0.1 and ball.velocity.length() < 0.5,
		"The ball rolls and slows without further input")
	ball.reset(Vector3(9.7, 0, 5))
	ball.kick(Vector3.RIGHT, 5)
	ball.advance(0.15, Vector3(-20, 0, -20), Vector3.ZERO, bounds)
	_check(ball.velocity.x < 0 and ball.position.x < 10, "The ball rebounds within the pitch")
	ball.reset(Vector3(2, 0, 2))
	_check(ball.kick_count == 0 and ball.velocity == Vector3.ZERO, "Replay resets the ball")
	print("MOVING_DAY_RECORD ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(1 if failures else 0)
