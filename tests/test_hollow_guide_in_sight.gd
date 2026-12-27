extends "res://tests/sandboxed_test.gd"
## Run the actual field and surveyed butterfly on a prescribed walk. The
## open park camera follows the player, never the guide. The full opening
## test covers climbing, the window detour and handoff to the bank.
const FIELD := preload("res://features/act_opening/field_trail.gd")
const SURVEY := preload("res://levels/act_i/layout/survey.tscn")

class Park extends Node3D:
	var runner := CharacterBody3D.new()
	var gameplay_camera := Camera3D.new()

	func player_skeleton() -> Skeleton3D:
		return null

var park := Park.new()
var field := FIELD.new()
var eye := park.gameplay_camera
var failures := 0
var camera_held := true
var max_speed := 0.0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	if ok:
		print("PASS: ", label)
	else:
		failures += 1
		push_error("FAIL: " + label)

func _step(at: Vector3, velocity: Vector3, heading: Vector3, dt: float) -> void:
	park.runner.global_transform = Transform3D(Basis.looking_at(heading), at)
	park.runner.velocity = velocity
	# adaptive_actor.attach sets the field lens and arm. chibi_player.gd
	# supplies the initial pitch and target above Chibi's feet.
	var orbit := Basis.looking_at(heading) * Basis(Vector3.RIGHT, -0.22)
	var pose := Transform3D(orbit, at + Vector3.UP * 0.85 + orbit.z * 2.3)
	eye.global_transform = pose
	var before := field.butterfly.global_position
	# The first discovery can enter from outside this part of the map.
	# Count every displacement once that first position has been set.
	var following := field.invited or field.inviting
	field.advance(dt, at)
	camera_held = camera_held and eye.get_viewport().get_camera_3d() == eye \
		and eye.global_transform.is_equal_approx(pose) and is_equal_approx(eye.fov, 59.0)
	if following:
		max_speed = maxf(max_speed, before.distance_to(field.butterfly.global_position) / dt)

func _readable() -> bool:
	var visitor := field.butterfly.global_position
	if not field.butterfly.is_visible_in_tree() or eye.is_position_behind(visitor):
		return false
	var px := eye.unproject_position(visitor)
	var uv := px / eye.get_viewport().get_visible_rect().size
	# Screen-space clearance for a head-sized disc, independent of the
	# butterfly's depth. A point in the frustum can still hide behind hair.
	var head := park.runner.global_position + Vector3.UP * 1.16
	var centre := eye.unproject_position(head)
	var radius := centre.distance_to(eye.unproject_position(head + eye.global_basis.x * 0.36))
	return uv.x >= 0.15 and uv.x <= 0.85 and uv.y >= 0.14 and uv.y <= 0.78 \
		and px.distance_to(centre) > radius

func _gap() -> float:
	var offset := field.butterfly.global_position - park.runner.global_position
	return Vector2(offset.x, offset.z).length()

func _invite(start: Vector3, speed: float, hz: int, heading := Vector3.RIGHT) -> Vector3:
	field.reset()
	var dt := 1.0 / hz
	var onset := -1
	var greeting := false
	var clear_onset := false
	var clear_after := false
	for i in range(1, roundi(3.8 * hz) + 1):
		var v := Vector3.RIGHT * speed
		_step(start + v * (i * dt), v, heading, dt)
		if i == 3 * hz:
			greeting = field.inviting and not field.objective_visible
		if field.objective_visible and onset < 0:
			onset = i
			clear_onset = _readable()
		if onset > 0 and i == onset + roundi(0.45 * hz):
			clear_after = _readable()
	var tag := " at %.1f m/s, %d Hz, facing %s" % [speed, hz, heading]
	_check(greeting and absf(onset * dt - 3.2) <= dt + 0.0001 and field.invitation_count == 1,
		"One greeting before the objective" + tag)
	_check(clear_onset and clear_after, "Clear of hair at the objective and 0.45 s later" + tag
		+ " (onset=%s, later=%s)" % [clear_onset, clear_after])
	return field.butterfly.global_position

func _walk(to: Vector3, check_lead := true) -> void:
	var start := park.runner.global_position
	var direction := start.direction_to(to)
	var n := ceili(start.distance_to(to) / 3.9 * 30.0)
	var velocity := (to - start) * (30.0 / n)
	for i in range(1, n + 1):
		_step(start.lerp(to, float(i) / n), velocity, direction, 1.0 / 30.0)
		if check_lead and i == roundi(n * 0.65):
			var offset := field.butterfly.global_position - park.runner.global_position
			_check(_readable() and offset.dot(direction) > 0.7 and _gap() < 5.0,
				"Leads in view towards %s (offset %s)" % [to, offset])

func _wait_for_return(heading: Vector3, label: String) -> void:
	var feet := park.runner.global_position
	var seen_close := 0
	for tick in 120:
		_step(feet, Vector3.ZERO, heading, 1.0 / 30.0)
		if tick >= 36 and _gap() < 1.65 and _readable():
			seen_close += 1
	_check(seen_close >= 9 and field.objective_visible and field.invitation_count == 1,
		"Returns in view for at least 0.3 s " + label + " (%.2f s)" % (seen_close / 30.0))

func _run() -> void:
	var view := SubViewport.new()
	view.size = Vector2i(1280, 720)
	view.own_world_3d = true
	root.add_child(view)
	view.add_child(park)
	# Use the authored park actors without mounting the house. Its deferred
	# furnishing pass requires the full home sequence in the opening tests.
	var survey := SURVEY.instantiate()
	for item in survey.get_children():
		if item.name not in [&"Ball", &"InvitationButterfly"]:
			item.free()
	park.add_child(survey)
	park.add_child(park.runner)
	eye.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	park.add_child(eye)
	eye.fov = 59.0
	eye.make_current()
	park.add_child(field)
	field.setup(park)
	await process_frame
	# The real first approach leaves the camera looking across the path.
	for direction: Vector3 in [Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT]:
		_invite(Vector3(64.85, 0, 5), 0.0, 60, direction)
	var entry := Vector3(61.55, 0, 5)
	# Opening.advance limits the field's longest substep to 50 ms.
	var slow := _invite(entry, 3.9, 20)
	var fast := _invite(entry, 3.9, 60)
	_check(slow.distance_to(fast) < 0.4, "Comparable running lead at 20 and 60 Hz")
	_walk(Vector3(84, 0, 5))
	_wait_for_return(Vector3.RIGHT, "when Chibi stops")
	_walk(Vector3(84, 0, 15), false)
	_wait_for_return(Vector3.BACK, "after Chibi strays ten metres")
	_walk(Vector3(84, 0, 5), false)
	_walk(Vector3(94, 0, 5))
	_walk(Vector3(88, 0, 5))
	_check(field.invitation_count == 1 and field.objective_visible, "Rejoining never restarts the greeting")
	# A player can also first discover the butterfly beyond the log.
	_invite(Vector3(132, 0, -22), 0.0, 30, Vector3.LEFT)
	_invite(Vector3(132, 0, -22), 0.0, 30)
	for point: Vector3 in [Vector3(145, 0, -23), Vector3(151, 0, -38), Vector3(161, 0, -49),
			Vector3(176, 0, -53), Vector3(184, 0, -66), Vector3(198, 0, -77), Vector3(211, 0, -79)]:
		_walk(point)
	_check(field.at_slip(park.runner.global_position) and field.invitation_count == 1 \
		and field.objective_visible and field.butterfly.is_visible_in_tree(), "One guide reaches the bank")
	field.clear_invitation()
	_check(not field.objective_visible and not field.butterfly.visible, "The bank releases the guide")
	_check(max_speed < 15.0, "No flight jumps during or after invitation (peak %.2f m/s)" % max_speed)
	_check(camera_held, "All camera turns and lens settings stay with the player")
	view.free()
	print("HOLLOW_GUIDE_IN_SIGHT ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(1 if failures else 0)
