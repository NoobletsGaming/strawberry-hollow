extends "res://tests/sandboxed_test.gd"
## The visitor uses the same terrain route regardless of the player's camera.

const FIELD := preload("res://features/act_opening/field_trail.gd")
const SURVEY := preload("res://levels/act_i/layout/survey.tscn")

class Park extends Node3D:
	var runner := CharacterBody3D.new()
	var footfalls := preload("res://features/hollow/art/footfalls.gd").new()

	func player_skeleton() -> Skeleton3D:
		return null

var park := Park.new()
var field := FIELD.new()
var eye := Camera3D.new()
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	if ok:
		print("PASS: ", label)
	else:
		failures += 1
		push_error("FAIL: " + label)

func _step(at: Vector3, velocity: Vector3, heading: Vector3, seconds: float) -> void:
	var steps := maxi(1, ceili(seconds * 60.0))
	var dt := seconds / steps
	for _i in steps:
		park.runner.global_transform = Transform3D(Basis.looking_at(heading), at)
		park.runner.velocity = velocity
		eye.global_transform = Transform3D(Basis.looking_at(heading), at - heading * 2.3 + Vector3.UP * 0.9)
		field.advance(dt, at)

func _run() -> void:
	var view := SubViewport.new()
	view.size = Vector2i(1280, 720)
	view.own_world_3d = true
	root.add_child(view)
	view.add_child(park)
	var survey := SURVEY.instantiate()
	for item in survey.get_children():
		if item.name not in [&"Ball", &"InvitationButterfly"]:
			item.free()
	park.add_child(survey)
	park.add_child(park.runner)
	park.add_child(park.footfalls)
	park.add_child(eye)
	eye.make_current()
	park.add_child(field)
	field.setup(park)
	await process_frame
	var entry := Vector3(64.85, 0, 5)
	# A rear-to-front shot arcs around the actor instead of crossing her body.
	var rear := entry + Vector3(0, 1.0, 2.3)
	var front := entry + Vector3(1.20, 1.04, -1.12)
	for i in 21:
		var eye_pos := FIELD._orbit_eye(rear, front, entry, float(i) / 20.0)
		var flat := Vector2(eye_pos.x - entry.x, eye_pos.z - entry.z)
		_check(flat.length() > 0.94, "The invitation lens clears the actor")
	_step(entry, Vector3.ZERO, Vector3.RIGHT, 0.95)
	var nose := park.runner.global_transform * Vector3(0, 1.15, -0.31)
	_check(field.inviting and not field.objective_visible, "The greeting starts before the objective")
	_check(field.butterfly.global_position.distance_to(nose) < 0.08, "The butterfly lands on the nose")
	_step(entry, Vector3.ZERO, Vector3.RIGHT, 2.35)
	_check(field.invited and field.invitation_count == 1 and field.objective_visible,
		"One greeting opens the route")
	# A turn changes only the camera and actor facing. The world perch stays put.
	_step(entry, Vector3.ZERO, Vector3.LEFT, 2.0)
	var perch := field.butterfly.global_position
	_step(entry, Vector3.ZERO, Vector3.BACK, 1.0)
	_check(perch.distance_to(field.butterfly.global_position) < 0.35,
		"Turning does not move the perch to the camera")
	_check(perch.x > entry.x + 1.5, "The perch points towards the woodland")
	# Sprint off the maintained walk. The visitor comes back to meet Chibi.
	_step(Vector3(84, 0, 5), Vector3.RIGHT * 6, Vector3.RIGHT, 2.5)
	_step(Vector3(84, 0, 15), Vector3.BACK * 6, Vector3.BACK, 2.5)
	_step(Vector3(84, 0, 15), Vector3.ZERO, Vector3.LEFT, 2.0)
	_check(field.butterfly.global_position.distance_to(Vector3(84, 1.42, 15)) < 1.2,
		"The visitor comes back during a detour")
	_step(Vector3(84, 0, 5), Vector3.FORWARD * 6, Vector3.FORWARD, 3.0)
	_check(field.butterfly.global_position.x > 85.0,
		"Returning to the path resumes the same forward route")
	# The log is a physical perch, independent of the camera's direction.
	var approach := FIELD.SADDLE - FIELD.LOG_FORWARD * 5.0
	field._fly_pos = FIELD.SADDLE - FIELD.LOG_FORWARD * 1.6 + Vector3.UP * 1.45
	field.butterfly.global_position = field._fly_pos
	field._returning = false
	_step(approach, Vector3.ZERO, FIELD.LOG_FORWARD, 0.9)
	var bark := field._log_perch_point()
	_check(field.log_perching() and field.butterfly.global_position.distance_to(bark) < 0.04,
		"The visitor settles on the log's crown")
	_step(approach, Vector3.ZERO, -FIELD.LOG_FORWARD, 0.45)
	_check(field.log_perching() and field.butterfly.global_position.distance_to(bark) < 0.04,
		"Turning away leaves the visitor on the same piece of bark")
	_step(approach, Vector3.ZERO, FIELD.LOG_FORWARD, 1.4)
	_check(not field.log_perching() and field.butterfly.global_position.distance_to(bark) > 0.5,
		"The visitor opens its wings and leads across the log")
	_step(Vector3(132, 0, -22), Vector3.ZERO, Vector3.LEFT, 5.0)
	_check(field.invitation_count == 1 and field.objective_visible,
		"Crossing the log and returning never restarts the greeting")
	_step(Vector3(211, 0, -79), Vector3.ZERO, Vector3.RIGHT, 5.0)
	_check(field.at_slip(Vector3(211, 0, -79)), "The route reaches the bank")
	field.clear_invitation()
	_check(not field.objective_visible and not field.butterfly.visible, "The bank releases the visitor")
	view.queue_free()
	await process_frame
	print("HOLLOW_GUIDE_IN_SIGHT ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(1 if failures else 0)
