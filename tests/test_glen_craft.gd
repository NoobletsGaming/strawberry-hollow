extends "res://tests/sandboxed_test.gd"
## Presentation contract for the pollen scarf. Run through the guarded runner.

const SCARF := preload("res://features/hollow/glen/visitors/craft/scarf.tscn")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + detail)

func _run() -> void:
	var anchor := Node3D.new()
	root.add_child(anchor)
	anchor.position = Vector3(3.0, 2.0, -4.0)
	var scarf = SCARF.instantiate()
	var neck := Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0.1, 0.8, 0.0))
	scarf.bind(anchor, neck, 0.65)
	var body := scarf.get_node("WovenScarf") as MeshInstance3D
	_check(body != null and body.mesh != null, "The scarf builds its cloth mesh")
	_check(not body.visible, "Unwoven cloth starts hidden")
	var frame: Transform3D = scarf.neck_frame()
	_check(frame.origin.distance_to(anchor.to_global(neck.origin)) < 0.001, "Neck frame follows the anchor")
	_check(absf(frame.basis.x.length() - 0.65) < 0.001, "Fit scales the whole scarf")
	_check(body.get_blend_shape_value(0) == 0.0, "Cloth starts flat")
	scarf.pose(0.45, 0.0, 0.0, 0.0)
	var flat_edge: Transform3D = scarf.pinch_frame()
	_check(body.visible and scarf.get_node("LooseThread").visible, "Working edge is visible while weaving")
	scarf.pose(0.45, 1.0, 0.0, 0.0)
	var wrapped_edge: Transform3D = scarf.pinch_frame()
	_check(body.get_blend_shape_value(0) > 0.99, "Try-on reaches the collar shape")
	_check(flat_edge.origin.distance_to(wrapped_edge.origin) > 0.05, "Hand target follows the changing cloth")
	scarf.pose(1.0, 1.0, 1.0, 1.0)
	_check(not scarf.get_node("LooseThread").visible, "Finished scarf has no loose weaving edge")
	scarf.pose(-1.0, 3.0, -2.0, 0.0)
	_check(not body.visible and body.get_blend_shape_value(0) > 0.99, "Pose inputs are clamped")
	var second := Node3D.new()
	root.add_child(second)
	second.position = Vector3(-2.0, 1.0, 3.0)
	scarf.bind(second, Transform3D.IDENTITY, 1.0)
	frame = scarf.neck_frame()
	_check(frame.origin.distance_to(second.global_position) < 0.001, "Scarf can transfer to another friend")
	# This standalone test quits immediately. Free the anchors and their scarf
	# synchronously so renderer resources are released before engine shutdown.
	anchor.free()
	second.free()
	if failures == 0:
		print("PASS: Glen craft presentation contract")
	quit(1 if failures else 0)
