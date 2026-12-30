extends "res://tests/sandboxed_test.gd"
## The same small football rolls in the garden and on the playing field.

const MOTION := preload("res://features/act_opening/ball_motion.gd")
const GATE := preload("res://features/act_opening/road_gate.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL: " + label)

func _run() -> void:
	var motion := MOTION.new()
	var centre := Vector3(0.0, MOTION.RADIUS, 0.0)
	_check(motion.toe_touches(Vector3(-0.3, 0.04, 0), Vector3(0.3, 0.04, 0), centre),
		"A fast toe sweep contacts the ball")
	_check(not motion.toe_touches(Vector3(-0.3, 0.4, 0), Vector3(0.3, 0.4, 0), centre),
		"A raised foot passes above the ball")
	motion.reset(Vector3.ZERO)
	motion._sampled.append(Vector3(0.32, 0.04, 0))
	var bounds := Rect2(-10, -10, 20, 20)
	motion.advance(0.016, Vector3.ZERO, Vector3.LEFT * 2.0, bounds, MOTION.RADIUS)
	_check(motion.kick_count == 0, "Approaching the ball alone does not kick it")
	motion._sampled[0] = Vector3(-0.04, 0.04, 0)
	motion.advance(0.016, Vector3.ZERO, Vector3.LEFT * 2.0, bounds, MOTION.RADIUS)
	_check(motion.kick_count == 1 and motion.velocity.x < 0.0 and motion.swing_angle < 0.0,
		"Toe contact starts the kick and follow-through")
	motion.reset(Vector3.ZERO)
	motion.kick(Vector3.RIGHT, 3.0)
	motion.advance(0.1, Vector3(8, 0, 8), Vector3.ZERO, bounds, MOTION.RADIUS)
	# Quaternions can encode the same rotation with opposite signs. Compare
	# the rotation itself, including the rolling axis, against the travelled arc.
	var expected := Basis(Vector3.FORWARD, 0.3 / MOTION.RADIUS)
	_check(motion.position.is_equal_approx(Vector3(0.3, 0, 0)) and motion.orientation.is_equal_approx(expected),
		"Roll distance uses the ball radius, position=%s orientation=%s" % [motion.position, motion.orientation])
	motion.position = Vector3(42, 0, 3.05)
	motion.velocity = Vector3.BACK
	motion.resolve_front_rail(Vector3(42, 0, 2.9), 42.0, 3.0, 1.45)
	_check(motion.position.z > 3.0 and motion.velocity.z > 0.0, "The ball passes through the field entrance")
	motion.position = Vector3(35, 0, 3.05)
	motion.velocity = Vector3.BACK
	motion.resolve_front_rail(Vector3(35, 0, 2.9), 42.0, 3.0, 1.45)
	_check(motion.position.z < 3.0 and motion.velocity.z < 0.0, "The ball rebounds from the timber boundary")

	var gate := GATE.new()
	root.add_child(gate)
	await physics_frame
	await physics_frame
	var ray := PhysicsRayQueryParameters3D.create(Vector3(-59.5, 1, 1), Vector3(-59.5, 1, -1))
	var space := gate.get_world_3d().direct_space_state
	_check(space.intersect_ray(ray).is_empty(), "The open gate leaves a clear passage")
	gate.set_closed(1.0)
	await physics_frame
	await physics_frame
	_check(not space.intersect_ray(ray).is_empty(), "The closed gate blocks the passage")
	gate.queue_free()
	print("MOVING_DAY_BALL ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(1 if failures else 0)
