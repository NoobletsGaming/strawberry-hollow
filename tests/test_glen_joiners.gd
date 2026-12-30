extends "res://tests/sandboxed_test.gd"
## The temporary helpers use the real Grove rigs and report actual skinned palms.

const JOINERS := preload("res://features/hollow/glen/visitors/joiners.gd")
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + detail)


func _anchors(height: float, work_height: float) -> Dictionary:
	return {
		"a": Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-0.58, height, 0.02)),
		"b": Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(0.58, height, 0.02)),
		"work_a": Vector3(-0.46, work_height, -0.075),
		"work_b": Vector3(0.46, work_height, -0.075),
		"tool": Vector3(0.46, work_height, -0.075)
	}


func _run() -> void:
	var helpers := JOINERS.new()
	root.add_child(helpers)
	helpers.setup()
	var keeper := helpers.get_node("ReedKeeper") as Node3D
	var joiner := helpers.get_node("Joiner") as Node3D
	_check(not keeper.visible and not joiner.visible, "Helpers start out of sight")
	helpers.present({}, 0, "together")
	_check(not keeper.visible, "Incomplete anchors leave the helpers hidden")
	var floor := _anchors(0.0, 0.18)
	helpers.present(floor, 0, "together")
	for i in 32:
		helpers.advance(0.05, 12.0, Vector3.INF, Vector3.INF)
	_check(keeper.visible and joiner.visible, "Both helpers arrive")
	_check(helpers.work_frame(0).origin.distance_to(floor.a.origin) < 0.001 and
		helpers.work_frame(1).origin.distance_to(floor.b.origin) < 0.001, "Their stances settle on the supplied floor")
	for pair: Array in [[0, "r"], [1, "l"], [1, "r"]]:
		var hand: Vector3 = helpers.hand_point(pair[0], pair[1])
		var target: Vector3 = helpers.target_point(pair[0], pair[1])
		_check(hand.is_finite() and target.is_finite() and hand.distance_to(target) < 0.09,
			"The palm reaches its work point or tool grip")
	_check(not helpers.hand_point(3, "l").is_finite(), "Unknown hands have no point")
	var held := helpers.get_node("HeldReed") as Node3D
	var tool := helpers.get_node("HandTool") as Node3D
	_check(held.visible and tool.visible, "The temporary reed and tool are present")
	_check((held.transform * Vector3.BACK).distance_to(held.transform.origin) > 0.1, "The reed has a local frame")
	helpers.celebrate()
	helpers.advance(0.70, 12.0, Vector3.INF, Vector3.INF)
	_check(helpers.target_point(0, "l").is_finite(), "A free hand can lift for the shared celebration")
	var roof := _anchors(0.22, 0.73)
	roof["show_reed"] = false
	helpers.present(roof, 2, "roof")
	for i in 32:
		helpers.advance(0.05, 18.0, Vector3.INF, Vector3.INF)
	_check(helpers.work_frame(0).origin.distance_to(roof.a.origin) < 0.001 and not held.visible,
		"Roof work moves to its new stance and respects caller-owned material")
	helpers.finish()
	for i in 24:
		helpers.advance(0.05, 18.0, Vector3.INF, Vector3.INF)
	_check(not keeper.visible and not joiner.visible and not tool.visible, "The helpers leave cleanly")
	helpers.present(floor, 0, "delegated")
	helpers.finish(true)
	_check(not keeper.visible and not joiner.visible, "Immediate cleanup is available on load")
	helpers.free()
	if failures == 0:
		print("PASS: Glen joiners")
	quit(1 if failures else 0)
