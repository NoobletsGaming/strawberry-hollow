extends "res://tests/sandboxed_test.gd"
## Visual rig contracts for the reversible dye press.

const PRESS := preload("res://features/hollow/glen/blooms/dye_press.gd")
const ART := preload("res://features/hollow/glen/blooms/dye_craft.gd")
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, message: String) -> void:
	if ok:
		print("PASS: ", message)
	else:
		failures += 1
		push_error("FAIL: " + message)


func _run() -> void:
	var press := PRESS.new()
	press.present("marigold", 1.0, 0.5, 0.75)
	root.add_child(press)
	press.setup()
	var children := press.get_child_count()
	press.setup()
	_check(children == 7 and press.get_child_count() == children, "Setup is idempotent")
	_check(press._kind == "marigold" and press._mash.visible and press._pool.visible,
		"Presentation before setup is retained")
	var open_y := 0.0
	for kind: String in ART.KINDS:
		press.present(kind, 1.0, 0.0, 0.0)
		var left: Vector3 = press.hand_target(true)
		var right: Vector3 = press.hand_target(false)
		open_y = left.y
		_check(left.distance_to(right) > 0.13 and not press._pool.visible,
			"%s has distinct palms and an initially dry well" % kind)
		press.present(kind, 1.0, 1.0, 0.5)
		var pressed: Vector3 = press.hand_target(true)
		var local_grip := ART.GRIP + Vector3(-0.068, 0.012, 0.0)
		_check(pressed.y < open_y - 0.10 and pressed.distance_to(press._lever.transform * local_grip) < 0.0001,
			"%s palms follow the moving grip" % kind)
		_check(press._pool.visible and press._flow.visible and press._liquid.albedo_color.is_equal_approx(ART.colour(kind)),
			"%s fills the well with its own pigment" % kind)
		press.present(kind, 1.0, 0.0, 1.0)
		_check(press._pool.visible and is_equal_approx(float(press._ribbon_mat.get_shader_parameter("soak")), 1.0),
			"%s stays wet when the handle rises" % kind)
	press.present("unknown", NAN, INF, -1.0)
	_check(press._kind == "bilberry" and not press._mash.visible and not press._pool.visible,
		"Invalid presentation returns to a dry, finite state")
	_check(press.well().is_finite() and press.sprig().is_finite(), "Loading and well marks are finite")
	var base: MeshInstance3D = press.get_node("CarvedPress")
	var bounds := base.mesh.get_aabb()
	_check(bounds.position.x >= -0.376 and bounds.end.x <= 0.376 and
		bounds.position.z >= -0.191 and bounds.end.z <= 0.191, "The base fits the workbank top")
	var second := PRESS.new()
	root.add_child(second)
	second.setup()
	_check((second.get_node("CarvedPress") as MeshInstance3D).mesh == base.mesh,
		"Presses share the carved meshes")
	second.free()
	press.free()
	quit(1 if failures else 0)
