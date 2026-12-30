extends "res://tests/sandboxed_test.gd"
## The carved case and folded seed papers preserve the prop contract.

const CASE := preload("res://features/hollow/glen/blooms/seed_case.gd")
const PAPER := preload("res://features/hollow/glen/blooms/case_paper.gd")
const ART := preload("res://features/hollow/glen/blooms/pressed.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL: " + message)

func _run() -> void:
	var dawn: ArrayMesh = PAPER.packet("0000")
	var bumble: ArrayMesh = PAPER.packet("0100")
	var freckles: ArrayMesh = PAPER.packet("2024")
	_check(dawn != null and dawn.get_surface_count() > 0, "A folded packet has a mesh")
	_check(PAPER.packet("0000") == dawn, "Repeated packets reuse their mesh")
	_check(dawn != bumble and bumble != freckles, "Each line has its own labelled seal")
	_check(PAPER.packet("bad") == null, "Invalid lines have no packet")
	var bounds := dawn.get_aabb()
	_check(bounds.size.x < 0.22 and bounds.size.z < 0.35 and bounds.size.y < 0.05,
		"The folded stack fits its original well")
	var view := CASE.new()
	view.set_filled(true)
	view.preview_packets(["0000", "0100", "2024"])
	view.select_line("0100")
	root.add_child(view)
	view.setup()
	for packet in view._packets:
		_check(packet.visible and packet.mesh != null, "The case displays its selected previews")
	view.set_open(true)
	view.advance(1.0)
	_check(view._hinge.rotation.x < -1.8, "The carved lid opens on its original hinge")
	_check(view._selected == 0 and view.camera_anchor().origin.is_finite(), "The existing selection and camera remain usable")
	_check((view.brush_grip() * CASE.brush_tip()).is_finite(), "The brush retains its grip")
	view.set_filled(false)
	for packet in view._packets:
		_check(not packet.visible, "Empty cases hide their papers")
	view.set_open(false)
	view.advance(1.0)
	_check(is_zero_approx(view._hinge.rotation.x), "The lid closes")
	_check(ART.fit(Rect2(0, 0, 64, 88)).has_area(), "The pressed drawing fits a small page")
	view.free()
	if failures == 0:
		print("PASS: Carved case, folded packets and pressed studies")
	quit(1 if failures else 0)
