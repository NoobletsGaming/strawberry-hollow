extends "res://tests/sandboxed_test.gd"
## Check Cress's route-space anchors, short stroll and reversible casting.

const CRESS = preload("res://features/hollow/glen/visitors/cress/cress.gd")
const RIG = preload("res://features/hollow/glen/visitors/cress/rig.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + detail)

func _run() -> void:
	var route := Node3D.new()
	root.add_child(route)
	route.position = Vector3(3.0, 1.0, -4.0)
	route.rotation.y = 0.37
	var cress := CRESS.new()
	route.add_child(cress)
	cress.ground(Vector3(1.0, 0.0, -2.0), Vector3(1.0, 0.5, -1.0))
	var loaded := cress.setup()
	_check(loaded, "Grove rig loads")
	if not loaded:
		route.free()
		quit(1)
		return
	_check(cress.setup(), "Setup is idempotent")
	var eye := Vector3(1.5, 0.8, -1.0)
	var bank := Vector3(1.0, 0.6, 0.0)
	cress.advance(0.05, 16.0, eye, bank)
	var face: Vector3 = cress.face_point()
	var left: Vector3 = cress.hand_point("l")
	_check(face.is_finite() and left.is_finite(), "Face and palm are available in route space")
	_check(face.y > 0.35 and face.y < 0.90, "Face remains above the grounded feet")
	_check(absf(cress.tool_tip().distance_to(left) - 0.190) < 0.008, "Tool follows the real left palm")
	_check(not cress.hand_point("unknown").is_finite(), "Unknown hand has no anchor")
	var rig: RIG = cress.get("_rig")
	_check(route.to_global(face).distance_to(rig.face_world()) < 0.001, "Rotated route conversion is correct")
	cress.gesture("greet", 0.5)
	cress.advance(0.12, 16.0, eye, bank)
	_check(cress.face_point().is_finite() and cress.hand_point("r").is_finite(), "Greeting has a real face and hand")
	cress.gesture("cast", 0.0)
	cress.advance(0.0, 16.0, eye, bank)
	_check(cress.cast_tip().distance_to(cress.tool_tip()) < 0.005, "Uncast stem starts at the tool")
	cress.gesture("cast", 0.5)
	cress.advance(0.0, 16.0, eye, bank)
	var half: float = cress.cast_tip().distance_to(cress.tool_tip())
	cress.gesture("offer", 1.0)
	cress.advance(0.0, 16.0, eye, bank)
	var full: float = cress.cast_tip().distance_to(cress.tool_tip())
	_check(half > 0.1 and full > half + 0.1 and full <= 0.66, "The stem grows toward the bank")
	_check(cress.work_frame("l").origin.distance_to(cress.hand_point("l")) < 0.001, "Work frame follows the palm")
	cress.gesture("unwind", 1.0)
	cress.advance(0.0, 16.0, eye, bank)
	_check(cress.cast_tip().distance_to(cress.tool_tip()) < 0.005, "Unwinding retracts the stem")
	cress.show_tool(false)
	_check(not (cress.get("_tool") as Node3D).visible, "The tool can be hidden for shared work")
	cress.show_tool(true)
	cress.gesture("idle", 0.0)
	cress.advance(0.05, 16.0, eye, bank)
	var l_target: Vector3 = cress.transform * Vector3(-0.055, 0.48, 0.17)
	var r_target: Vector3 = cress.transform * Vector3(0.055, 0.48, 0.17)
	_check(cress.can_reach("l", l_target) and cress.can_reach("r", r_target), "Joint work targets are reachable")
	cress.hands_at(l_target, r_target, 1.0)
	cress.advance(0.05, 16.0, eye, bank)
	_check(cress.hand_point("l").distance_to(l_target) < 0.045, "Left palm follows the work target")
	_check(cress.hand_point("r").distance_to(r_target) < 0.045, "Right palm follows the work target")
	cress.clear_hands()
	var start: Vector3 = cress.position
	var end := start + Vector3(0.8, 0.1, 0.0)
	_check(cress.stroll_to(end, 2.0), "Stroll starts")
	cress.advance(1.0, 16.0, eye, bank)
	_check(cress.busy() and cress.position.distance_to(start.lerp(end, 0.5)) < 0.001, "Stroll follows the sampled shore")
	cress.advance(1.1, 16.0, eye, bank)
	_check(not cress.busy() and cress.position.distance_to(end) < 0.001, "Stroll arrives on the supplied ground")
	route.free()
	if failures == 0:
		print("PASS: Cress rig, route anchors, casting and stroll")
	quit(1 if failures else 0)
