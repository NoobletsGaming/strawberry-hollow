extends "res://tests/sandboxed_test.gd"
## Run through the guarded test runner. This checks the presentation contract
## without changing the route's saved state.

const COMPANY := preload("res://features/hollow/glen/visitors/company.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + detail)

func _run() -> void:
	var company := COMPANY.new()
	root.add_child(company)
	company.setup()
	company.setup()
	var state := {"visits": {"bee": -1, "butterfly": -1, "snail": -1, "moth": -1},
		"paint": [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0], "focus": ""}
	var crowns := [Vector3(39.0, 2.8, -35.0)]
	company.advance(0.1, 9.0, 0, state, crowns)
	for actor: String in ["bee", "butterfly", "snail", "moth"]:
		_check(company.point(actor).is_finite(), actor + " has a visible point")
	_check(not company.point("unknown").is_finite(), "Unknown actor has no point")
	_check(company.paint_sites().size() == 12, "Butterfly has twelve paint sites")
	_check(company.brush_sites().size() == 5, "Bee has five brush sites")
	var fixed_sites: Array[Vector3] = company.paint_sites()
	_check(fixed_sites[0].distance_to(fixed_sites[6]) > 0.3, "Wing sides are distinct")
	state["focus"] = "butterfly"
	state["paint"][0] = 3
	company.respond("butterfly", "paint")
	company.advance(0.1, 9.0, 0, state, crowns)
	var focused := company.paint_sites()
	company.advance(0.1, 9.0, 0, state, crowns)
	var stable := company.paint_sites()
	_check(focused[0].distance_to(stable[0]) < 0.04, "Focused painting remains steady")
	state["snack"] = {"actor": "bee", "amount": 0.5}
	state["brushed"] = true
	state["friends"] = {"bee": 3, "snail": 2}
	company.advance(0.5, 9.0, 0, state, crowns)
	var cups: Dictionary = company.get("_cups")
	_check((cups["bee"] as Node3D).visible, "Tea appears for the invited bee")
	_check(not (cups["snail"] as Node3D).visible, "Other visitors do not receive a cup")
	state["snack"] = {"actor": "snail", "amount": 0.5}
	company.advance(0.1, 9.0, 0, state, crowns)
	_check((cups["snail"] as Node3D).visible, "The postmaster can share tea")
	_check(not (cups["bee"] as Node3D).visible, "The previous cup is cleared")
	state["snack"] = {"actor": "", "amount": 0.0}
	company.respond("bee", "tea")
	company.advance(0.3, 9.0, 0, state, crowns)
	_check((cups["bee"] as Node3D).visible, "A tea response can animate a brief visit")
	company.advance(2.0, 9.0, 0, state, crowns)
	_check(not (cups["bee"] as Node3D).visible, "A brief tea visit ends")
	state["focus"] = ""
	state["visits"]["bee"] = 0
	for i in 80:
		company.advance(0.1, 9.0, 0, state, crowns)
	_check(company.point("bee").distance_to(crowns[0]) < 0.3, "Bee reaches the flowering crown")
	state["visits"]["bee"] = -2
	state["visits"]["butterfly"] = -2
	company.advance(0.1, 20.0, 1, state, crowns)
	_check(not company.point("bee").is_finite(), "Absent bee has no point")
	_check(company.brush_sites().is_empty(), "Absent bee has no brush sites")
	_check(company.paint_sites().is_empty(), "Absent butterfly has no paint sites")
	state["visits"]["bee"] = -1
	company.advance(0.1, 20.0, 1, state, crowns)
	var home := company.point("bee")
	for i in 120:
		company.advance(0.1, 20.0, 1, state, crowns)
	_check(company.point("bee").distance_to(home) < 0.12, "Idle motion does not drift")
	company.queue_free()
	if failures == 0:
		print("PASS: Glen visitor presentation contract")
	quit(1 if failures else 0)
