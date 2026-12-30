extends "res://tests/sandboxed_test.gd"
## The case is a view. Opening it or replacing the previews must never
## mutate an inventory, and the loose brush shares the mounted grip.

const CASE := preload("res://features/hollow/glen/blooms/seed_case.gd")
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		push_error("FAIL: " + message)


func _run() -> void:
	var case_view := CASE.new()
	case_view.set_filled(true)
	case_view.preview_packets(["0000", "1111", "4444", "5555", "bad"])
	case_view.select_line("4444")
	case_view.show_brush(false)
	root.add_child(case_view)
	case_view.setup()
	_check(case_view._lines.size() == 3 and case_view._selected == 4, "Only three valid previews are shown")
	_check(not case_view._brush.visible, "The mounted brush can be taken before setup")
	for packet in case_view._packets:
		_check(packet.visible and packet.mesh != null and packet.mesh.get_surface_count() > 0,
			"Each folded envelope has geometry")
	case_view.set_open(true)
	case_view.advance(1.0)
	_check(case_view._hinge.rotation.x < -1.8, "The lid opens around its hinge")
	case_view.select_line("bad")
	_check(case_view._selected == 0, "Invalid selection falls back to the first motif")
	case_view.set_filled(false)
	for packet in case_view._packets:
		_check(not packet.visible, "An empty case hides the packets")
	case_view.set_open(false)
	case_view.advance(1.0)
	_check(is_zero_approx(case_view._hinge.rotation.x), "The lid closes")
	var brush := CASE.make_brush()
	_check(brush.get_child_count() == 1 and CASE.brush_tip().distance_to(Vector3.ZERO) > 0.3,
		"The loose brush has a separate grip and tip")
	var grip: Transform3D = case_view.brush_grip()
	_check((grip * CASE.brush_tip()).is_finite() and case_view.camera_anchor().origin.is_finite()
		and case_view.interaction_anchor().is_finite(), "Interaction anchors are finite")
	brush.free()
	case_view.free()
	quit(1 if failures else 0)
