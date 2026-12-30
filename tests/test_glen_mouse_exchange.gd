extends "res://tests/sandboxed_test.gd"
## Numeric contact and commit checks for the dormouse's seed exchange.

const MOUSE := preload("res://features/hollow/glen/visitors/mouse/mouse.gd")
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + detail)


func _nearest_paw(points: Array[Vector3], target: Vector3) -> float:
	var distance := INF
	for point: Vector3 in points:
		distance = minf(distance, point.distance_to(target))
	return distance


func _run() -> void:
	var mouse := MOUSE.new()
	root.add_child(mouse)
	mouse.setup()
	mouse.carry("")
	mouse.advance(MOUSE.RELEASE_SECONDS + 0.01, 15.0, 1.0, 0.0)
	_check(not mouse.has_seed() and mouse.take_transfer().is_empty(), "A released seed has no transfer event")
	var source := Vector3(0.10, 0.21, 0.22)
	var target := Vector3(-0.10, 0.22, 0.22)
	_check(mouse.can_reach(source) and mouse.can_reach(target), "Both near hands are within reach")
	_check(not mouse.can_reach(Vector3(9.0, 1.0, 0.0)), "A distant hand cannot be reached")
	_check(not mouse.offer_from("hazel", Vector3.INF), "An invalid source is rejected")
	_check(mouse.offer_from("hazel", source), "The mouse accepts a nearby seed")
	mouse.advance(0.0, 15.0, 1.0, 0.0)
	_check(mouse.seed_frame().origin.distance_to(source) < 0.001, "The seed begins at the offered hand")
	_check(_nearest_paw(mouse.paws(), source) < 0.07, "A paw touches the offered seed")
	mouse.advance(MOUSE.TAKE_SECONDS * 0.5, 15.0, 1.0, 0.0)
	_check(absf(mouse.transfer_progress() - 0.5) < 0.001, "The take has a measurable midpoint")
	_check(mouse.take_transfer().is_empty(), "A take does not commit before contact")
	mouse.advance(MOUSE.TAKE_SECONDS * 0.5 + 0.001, 15.0, 1.0, 0.0)
	var event: Dictionary = mouse.take_transfer()
	_check(event.get("kind", 0) == MOUSE.Transfer.RECEIVED and event.get("line", "") == "hazel", "Take commits its seed line once")
	_check(mouse.take_transfer().is_empty() and mouse.seed_phase() == MOUSE.SeedPhase.HOLD, "The take is consumed")
	_check(not mouse.present_to(Vector3(4.0, 1.0, 0.0)), "A distant destination is rejected")
	_check(mouse.present_to(target), "The mouse offers the held seed")
	var tracked := target + Vector3(0.015, 0.0, 0.0)
	_check(mouse.track_transfer(tracked), "A moving hand can be tracked")
	mouse.advance(MOUSE.GIVE_SECONDS * 0.5, 15.0, 1.0, 0.0)
	_check(mouse.has_seed() and mouse.take_transfer().is_empty(), "The seed stays with the mouse before handoff")
	mouse.advance(MOUSE.GIVE_SECONDS * 0.5 + 0.001, 15.0, 1.0, 0.0)
	event = mouse.take_transfer()
	_check(event.get("kind", 0) == MOUSE.Transfer.PRESENTED and event.get("line", "") == "hazel", "Give commits the same seed line")
	_check(not mouse.has_seed() and _nearest_paw(mouse.paws(), tracked) < 0.08, "Paws reach the receiving hand at transfer")
	_check(mouse.take_transfer().is_empty(), "The give is consumed")
	mouse.advance(MOUSE.RETRACT_SECONDS + 0.02, 15.0, 1.0, 0.0)
	_check(mouse.seed_phase() == MOUSE.SeedPhase.EMPTY, "The paws retract after giving")
	mouse.carry("hazel")
	mouse.advance(0.01, 15.0, 1.0, 0.0)
	_check(mouse.has_seed() and mouse.take_transfer().is_empty(), "A saved seed restores without replaying a transfer")
	mouse.respond("greet")
	mouse.advance(0.45, 15.0, 1.0, 0.0)
	var wave_height: float = mouse.paws()[1].y
	mouse.advance(1.5, 15.0, 1.0, 0.0)
	_check(wave_height > mouse.paws()[1].y + 0.045, "A trusted greeting raises and lowers a paw")
	mouse.free()
	if failures == 0:
		print("PASS: Glen mouse seed exchange and greeting")
	quit(1 if failures else 0)
