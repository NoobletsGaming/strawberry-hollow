extends "res://tests/sandboxed_test.gd"
## The fall has no input gate. The miniature route and map remain replayable.

const BANK := preload("res://features/act_opening/bank_recovery.gd")

class Trail extends Node:
	const ORIGIN := Vector3(1200, 0, 1200)
	var butterfly: Node3D
	var sleeve_marks := 0

	func mark_sleeve() -> void:
		sleeve_marks += 1

	func mini_point(x: float, north: float, h: float) -> Vector3:
		return ORIGIN + Vector3(x, h, -north) * 0.2

	func mini_to_cm(pos: Vector3) -> Vector3:
		var p := (pos - ORIGIN) / 0.2
		return Vector3(p.x, -p.z, p.y)

class Actor extends Node:
	func stage_walk(_speed: float, _delta: float) -> void:
		pass

class Opening extends Node3D:
	var runner := Node3D.new()
	var adaptive_actor := Actor.new()
	var _brochure: Node3D

	func player_skeleton() -> Skeleton3D:
		return null

	func set_player_position(pos: Vector3) -> void:
		runner.global_position = pos

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, message: String) -> void:
	if ok:
		print("PASS: ", message)
	else:
		failures += 1
		push_error("FAIL: " + message)


func _run() -> void:
	var opening := Opening.new()
	root.add_child(opening)
	opening.add_child(opening.runner)
	opening.add_child(opening.adaptive_actor)
	var trail := Trail.new()
	opening.add_child(trail)
	var bank := BANK.new()
	opening.add_child(bank)
	bank.setup(opening, trail)
	_check(not bank.is_miniature and not bank.control_restored, "The fall waits for the slip")
	bank.begin()
	_check(bank.is_miniature and bank.phase == &"slip", "Slip begins without a button")
	_check(is_equal_approx(opening.runner.scale.x, 20.0), "The initial slide uses the large scale")
	bank.advance(1.9)
	_check(bank.phase == &"catch", "The hand catches before the step")
	_check(trail.sleeve_marks == 1, "The slip marks the sleeve once")
	bank.advance(1.5)
	_check(trail.sleeve_marks == 1, "Later phases do not mark the sleeve again")
	_check(bank.phase == &"step" and bank.sigil_light > 0.8, "The sole lights the sigil once")
	bank.advance(0.5)
	_check(bank.phase == &"tumble" and is_zero_approx(bank.sigil_light), "The flash ends during the tumble")
	bank.advance(1.4)
	_check(bank.phase == &"land" and is_equal_approx(opening.runner.scale.x, 1.0),
		"Landing uses the miniature scale")
	bank.advance(2.4)
	_check(bank.phase == &"map", "Recovery opens the map")
	bank.advance(4.5)
	_check(bank.control_restored and bank.phase == &"free", "Movement returns after the first step")
	var landing := trail.mini_to_cm(opening.runner.global_position)
	_check(landing.distance_to(Vector3(3, 0, 0.15)) < 0.01, "The first step ends on the landing")
	_check(bank.can_check_map(opening.runner.global_position) and bank.check_map(), "Map can be checked again")
	_check(not bank.check_map(), "The same map cannot be opened twice")
	bank.advance_free(0.1, trail.mini_point(55, 20, 0))
	_check(not bank.at_meeting(trail.mini_point(55, 20, 0)), "The leaf remains freely explorable")
	_check(not bank.inside_walk_area(trail.mini_point(55, 150, 0)), "The planted edge bounds the walk")
	_check(not bank.inside_walk_area(trail.mini_point(190, 95, 0)), "The clearing cannot be bypassed")
	bank.advance_free(0.1, trail.mini_point(55, 20, -10))
	_check(opening.runner.global_position.is_equal_approx(trail.mini_point(55, 20, 0)),
		"A fall returns to the last safe point")
	bank.advance_free(0.1, trail.mini_point(190, 45, 0))
	_check(bank.meeting_ready and bank.at_meeting(trail.mini_point(190, 45, 0)), "Clearing admits the meeting")
	_check(not bank.at_meeting(trail.mini_point(190, 90, 0)), "The meeting does not start off the route")
	bank.reset()
	_check(not bank.is_miniature and not bank.control_restored and bank.map_checks == 0, "Replay resets the bank")
	bank.begin()
	_check(bank.phase == &"slip" and is_zero_approx(bank.elapsed), "Replay can begin again")
	bank.advance(.9)
	_check(trail.sleeve_marks == 2, "Replay marks the sleeve again")
	opening.queue_free()
	await process_frame
	print("ACT_I_BANK_RECOVERY ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)
