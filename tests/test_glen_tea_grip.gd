extends "res://tests/sandboxed_test.gd"
## Full-lift contact and release checks for both real visitors.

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
	var bee := company.tea_frame("bee")
	var snail := company.tea_frame("snail")
	tea.begin(bee, snail, bee, snail)
	for phase: float in [0.46, 0.48, 0.51, 0.522, 0.55, 0.59, 0.64, 0.67, 0.682, 0.71, 0.73]:
		tea.advance(0.02, phase)
		company.advance(0.02, 12.0, 0, state, [])
		_check(tea.grip_weight() > 0.999, "Both grips stay engaged through the sip")
		_check(company.tea_contact_error() < 0.001, "The bee paw touches the handle")
		var tip := tea.get("_curl_tip") as MeshInstance3D
		_check(tip.visible and tip.position.distance_to(tea.grip_point("snail")) < 0.001,
			"The snail's curled sole touches the handle")
		var cup := tea.get_node("PostmanCup") as Node3D
		var turn := cup.get_node("CupBody/HandleTurn") as Node3D
		var physical := cup.transform * (turn.transform * (TEA.HANDLE_GRIP * TEA.SNAIL_SIZE))
		_check(physical.distance_to(tea.grip_point("snail")) < 0.001, "The grip lies on the turned handle")
	tea.advance(0.02, 0.76)
	company.advance(0.02, 12.0, 0, state, [])
	_check(tea.grip_weight() < 0.001 and not (tea.get("_curl_tip") as MeshInstance3D).visible,
		"Both contacts release when the cups return")
	tea.finish()
	company.free()
	tea.free()
	if failures == 0:
		print("PASS: Glen tea grips remain in contact through both sips")
	quit(1 if failures else 0)
