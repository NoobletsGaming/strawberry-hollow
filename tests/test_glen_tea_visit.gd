extends "res://tests/sandboxed_test.gd"
## Geometry and handoff checks for the optional bee and postman tea visit.

const TEA := preload("res://features/hollow/glen/visitors/tea_visit.gd")
const COMPANY := preload("res://features/hollow/glen/visitors/company.gd")
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + detail)


func _run() -> void:
	var table := Vector3(35.5, 2.2, -32.1)
	var tea := TEA.new()
	var company := COMPANY.new()
	root.add_child(tea)
	root.add_child(company)
	tea.setup(table)
	company.setup()
	company.bind_tea(tea)
	var state := {"visits": {"bee": -1, "snail": -1, "butterfly": -2, "moth": -2}}
	company.advance(0.05, 12.0, 0, state, [])
	var bee_start: Transform3D = company.tea_frame("bee")
	var snail_start: Transform3D = company.tea_frame("snail")
	var bee_end := Transform3D(Basis(Vector3.UP, 0.3), table + Vector3(3, 0.2, -3))
	var snail_end := Transform3D(Basis(Vector3.UP, -0.2), table + Vector3(-0.5, 0, 1.0))
	var bee_cup := tea.get_node("BeeCup") as Node3D
	var snail_cup := tea.get_node("PostmanCup") as Node3D
	var carry := snail_start * TEA.CARRY
	_check(snail_cup.visible and snail_cup.position.distance_to(carry) < 0.001, "Postman carries his own cup")
	tea.begin(bee_start, snail_start, bee_end, snail_end)
	_check(tea.actor_frame("bee").origin.distance_to(bee_start.origin) < 0.001 and
		tea.actor_frame("snail").origin.distance_to(snail_start.origin) < 0.001, "The visit starts at the actual visitors")
	for phase: float in [0.13, 0.28, 0.35, 0.39, 0.51, 0.522, 0.67, 0.682, 0.76, 0.87, 1.0]:
		tea.advance(0.05, phase)
		company.advance(0.05, 12.0, 0, state, [])
		_check(company.tea_frame("bee").origin.distance_to(tea.actor_frame("bee").origin) < 0.001 and
			company.tea_frame("snail").origin.distance_to(tea.actor_frame("snail").origin) < 0.001,
			"The actual visitors follow the visit frames")
		if is_equal_approx(phase, 0.35):
			_check(tea.greeting() > 0.99, "The guests greet each other")
		if is_equal_approx(phase, 0.51):
			var bee_rim := bee_cup.transform * Vector3(0, TEA.CUP_HEIGHT, -TEA.CUP_RADIUS)
			_check(bee_rim.distance_to(company.tea_mouth("bee").origin) < 0.001, "Bee drinks at the cup rim")
		if is_equal_approx(phase, 0.522):
			var snail_rim := snail_cup.transform * (Vector3(0, TEA.CUP_HEIGHT, -TEA.CUP_RADIUS) * TEA.SNAIL_SIZE)
			_check(snail_rim.distance_to(company.tea_mouth("snail").origin) < 0.001, "Postman drinks at his own cup rim")
	_check(tea.actor_frame("bee").origin.distance_to(bee_end.origin) < 0.001 and
		tea.actor_frame("snail").origin.distance_to(snail_end.origin) < 0.001, "Both leave toward their next destinations")
	_check(snail_cup.position.distance_to(snail_end * TEA.CARRY) < 0.001, "Postman carries the cup away")
	tea.finish()
	_check(not tea.active() and tea.sip("bee") == 0.0, "Finishing releases both visitors")
	company.free()
	tea.free()
	if failures == 0:
		print("PASS: Glen tea visit")
	quit(1 if failures else 0)
