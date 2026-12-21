extends "res://tests/sandboxed_test.gd"

const CHIBI := preload("res://features/character/chibi.tscn")
const LINE := preload("res://features/stations/line/parkour_line.tscn")
const Interactor := preload("res://features/stations/core/chibi_station_interactor.gd")

var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await _test_station_motion()
	print("Chibi sloth mount: %d failures" % _failures)
	quit(1 if _failures else 0)


func _test_station_motion() -> void:
	var fixture := Node3D.new()
	root.add_child(fixture)
	current_scene = fixture
	var line := LINE.instantiate() as ParkourLine
	line.position = Vector3(0, 4, 0)
	line.end_offset = Vector3.FORWARD * 12.0
	fixture.add_child(line)
	var actor := CHIBI.instantiate() as ShCharacter3D
	actor.collision_layer = 2
	fixture.add_child(actor)
	var interactor := Interactor.new()
	actor.add_child(interactor)
	await _ticks(4)
	actor.reset_to(Transform3D(Basis.IDENTITY, line.get_line_feet_at(0.5, false)))
	var contact := interactor.capture_station_contact(ParkourStationContact.Opportunity.AIRBORNE_GRAB, 0.0, false)
	var offer := line.make_grab_offer(contact)
	var entered := offer != null and interactor.request_station_entry(offer).accepted
	_check(entered and line.is_line_occupied(), "Real Chibi mounts the sloth line")
	if not entered:
		fixture.queue_free()
		current_scene = null
		return
	# Exercise the same occupied line across hang, crawl and reverse.
	await _ticks(4)
	_check(interactor.has_active_station() and line.is_line_occupied(), "Hang retains the station")
	var initial_distance := interactor.line_distance
	actor.set_intent(Vector3.FORWARD, false)
	await _ticks(20)
	var forward_distance := interactor.line_distance
	var forward_yaw := actor.global_rotation.y
	actor.set_intent(Vector3.BACK, false)
	await _ticks(20)
	var reverse_distance := interactor.line_distance
	var reverse_yaw := actor.global_rotation.y
	actor.set_intent(Vector3.ZERO, false)
	await _ticks(8)
	_check(forward_distance > initial_distance + 0.3 and reverse_distance < forward_distance - 0.3
		and absf(angle_difference(forward_yaw, reverse_yaw)) > 2.8, "Crawl and reversal retain station motion")
	_check(absf(interactor.line_distance - reverse_distance) < 0.02, "Hang holds position when input stops")
	var release_position := actor.global_position
	# A fresh direction on the jump frame must reach locomotion immediately.
	actor.set_intent(Vector3.RIGHT, true)
	await _ticks(2)
	actor.set_intent(Vector3.RIGHT, false)
	_check(not interactor.has_active_station() and not line.is_line_occupied(), "Jump interrupts the mount and frees the line")
	await _ticks(5)
	_check(actor.global_position.x > release_position.x + 0.015,
		"Jump accepts a new lateral direction")
	actor.set_intent(Vector3.ZERO, false)
	await _ticks(43)
	actor.reset_to(Transform3D(Basis.IDENTITY, line.get_line_feet_at(0.5, false)))
	contact = interactor.capture_station_contact(ParkourStationContact.Opportunity.AIRBORNE_GRAB, 0.0, false)
	offer = line.make_grab_offer(contact)
	var reentered := offer != null and interactor.request_station_entry(offer).accepted
	_check(reentered and interactor.has_active_station(), "Re-entry attaches to the line")
	actor.set_intent(Vector3.ZERO, true)
	await _ticks(2)
	actor.set_intent(Vector3.ZERO, false)
	_check(not interactor.has_active_station() and not line.is_line_occupied(),
		"Jump interrupts the live station immediately")
	# Reset while the jump is still in progress. Subsequent mounting
	# must start cleanly and no old station state may return.
	actor.reset_to(Transform3D(Basis.IDENTITY, Vector3(30.0, 4.0, 0.0)))
	await _ticks(4)
	_check(not interactor.has_active_station() and not line.is_line_occupied(), "Reset during the jump leaves no station attachment")
	await _ticks(50)
	actor.reset_to(Transform3D(Basis.IDENTITY, line.get_line_feet_at(0.5, false)))
	contact = interactor.capture_station_contact(ParkourStationContact.Opportunity.AIRBORNE_GRAB, 0.0, false)
	offer = line.make_grab_offer(contact)
	var entered_again := offer != null and interactor.request_station_entry(offer).accepted
	await _ticks(3)
	_check(entered_again and interactor.has_active_station(), "A second re-entry starts normally")
	interactor.release_active_station()
	_check(not interactor.has_active_station() and not line.is_line_occupied(), "Cancellation frees the line immediately")
	fixture.queue_free()
	current_scene = null
	await process_frame
	await process_frame


func _ticks(count: int) -> void:
	for _tick in count:
		await physics_frame


func _check(condition: bool, description: String) -> void:
	if not condition:
		_failures += 1
		printerr("FAIL: ", description)
	else:
		print("PASS: ", description)
