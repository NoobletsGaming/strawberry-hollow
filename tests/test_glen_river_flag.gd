extends "res://tests/sandboxed_test.gd"
## Checks the two hull mounts, two-sided cloth and visual state contract.

const FLAG := preload("res://features/hollow/glen/blooms/river_flag.gd")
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
	for pots in [1, 2]:
		var mount: Transform3D = FLAG.mount(pots)
		_check(mount.origin.is_finite() and mount.basis.determinant() > 0.99,
			"The %d-pot mount is finite and unmirrored" % pots)
		_check((mount.basis * Vector3.RIGHT).dot(Vector3.FORWARD) > 0.99,
			"The %d-pot pennant trails toward the stern" % pots)
		var tip: Vector3 = mount * FLAG._point(1.0, 0.5)
		_check(tip.is_finite() and tip.x < -0.20 and tip.z < mount.origin.z,
			"The %d-pot cloth clears the middle of the hull" % pots)
	var monotonic := true
	for row in FLAG.ROWS + 1:
		var v := float(row) / FLAG.ROWS
		var last := FLAG._point(0.0, v)
		for col in range(1, FLAG.COLS + 1):
			var p := FLAG._point(float(col) / FLAG.COLS, v)
			monotonic = monotonic and p.is_finite() and p.x > last.x
			last = p
	_check(monotonic, "The swallowtail does not fold back on itself")
	var a := FLAG.new()
	var b := FLAG.new()
	root.add_child(a)
	root.add_child(b)
	a.present("2024", 2, "lilac")
	a.setup()
	b.setup()
	b.present("1111", 0, "bilberry")
	var a_peg := a.get_child(0) as MeshInstance3D
	var b_peg := b.get_child(0) as MeshInstance3D
	var a_panel := a.get_child(1) as MeshInstance3D
	var b_panel := b.get_child(1) as MeshInstance3D
	_check(a.get_child_count() == 2 and a_peg.mesh == b_peg.mesh
		and a_panel.mesh == b_panel.mesh, "Mast and cloth meshes are shared")
	_check(a_panel.material_override != b_panel.material_override,
		"Each flag has its own embroidery and dye")
	_check(a._cloth.get_shader_parameter(&"emblem") == 2 and a._line == "2024",
		"The selected line and flower emblem survive setup")
	a.advance(0.5, 1.0)
	var phase: float = a._phase
	a.advance(INF, 0.0)
	_check(is_finite(phase) and a._phase == phase and a._speed == 1.0,
		"Wind advances safely and ignores non-finite time")
	a.present("invalid", 99, "unknown")
	_check(a._line == "0000" and a._emblem == 2 and a._pigment == "",
		"Unknown inputs use a valid, unpigmented line")
	var shot: Dictionary = a.shot()
	var eye: Vector3 = shot.eye
	var aim: Vector3 = shot.aim
	_check(eye.is_finite() and aim.is_finite() and eye != aim and float(shot.fov) > 0.0,
		"Close view has finite camera marks")
	a.setup()
	_check(a.get_child_count() == 2, "Repeated setup does not add meshes")
	a.free()
	b.free()
	quit(1 if failures else 0)
