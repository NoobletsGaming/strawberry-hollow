extends "res://tests/sandboxed_test.gd"
## The return happens at the posed toe, after an incoming kick and wind-up.

const DAD := preload("res://features/act_opening/family/dad.gd")
const RETURN := preload("res://features/act_opening/dad_return.gd")
const BALL := preload("res://features/act_opening/ball_motion.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL: " + label)

func _run() -> void:
	var host := Node3D.new()
	root.add_child(host)
	var dad := DAD.new()
	dad.mount(host)
	dad.place(Vector3.ZERO, 0.0, 0.0, 0.0, 0.0)
	var response := RETURN.new()
	var ball := BALL.new()
	var forward := Vector3.BACK
	var anchor: Vector3 = dad.rest_toe("r") + forward * (RETURN.CONTACT_SIDE + 0.105)
	anchor.y = BALL.RADIUS
	var bounds := Rect2(-10, -10, 20, 20)
	var player := anchor + forward * 2.0
	ball.reset(anchor + Vector3.RIGHT * 1.0 + forward * 0.58)
	ball.kick(-forward, 2.7)
	for i in 60:
		ball.advance(0.01, Vector3(50, 0, 50), Vector3.ZERO, bounds, BALL.RADIUS)
		response.advance(0.01, ball, Vector3(ball.position.x, BALL.RADIUS, ball.position.z), player, dad)
	_check(response.count == 0, "A ball passing outside the foot's reach is not returned")
	response.reset()
	ball.reset(anchor + forward * 0.58)
	ball.kick(-forward, 2.7)
	var wound := false
	var touched := false
	for i in 100:
		ball.advance(0.01, Vector3(50, 0, 50), Vector3.ZERO, bounds, BALL.RADIUS)
		var centre := Vector3(ball.position.x, BALL.RADIUS, ball.position.z)
		response.advance(0.01, ball, centre, player, dad)
		dad.place(Vector3.ZERO, 0.0, 0.0, 0.0, float(i) * 0.01)
		response.pose(dad)
		if response.time >= 0.0 and not response.hit:
			wound = true
			_check(ball.kick_count == 1, "The incoming ball continues until the toe arrives")
		if response.count == 1 and not touched:
			touched = true
			_check(response.contact_error < 0.025, "The posed toe reaches the planned contact point, error=%s" % response.contact_error)
			_check(absf(dad.toe(response.side).distance_to(centre) - BALL.RADIUS) < 0.025,
				"The return starts at the surface of the ball")
			_check(ball.velocity.dot(forward) > 0.0 and ball.kick_count == 2,
				"Dad sends the ball back towards the player")
	_check(wound and touched, "An incoming ball produces a visible wind-up and return")
	host.queue_free()
	print("MOVING_DAY_DAD_RETURN ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(1 if failures else 0)
