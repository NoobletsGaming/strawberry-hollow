extends "res://tests/sandboxed_test.gd"
## Shared crease points and material continuity in Hazel's parcel.

const PARCEL := preload("res://features/hollow/glen/visitors/hazel/oak_parcel.gd")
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
	var parcel := PARCEL.new()
	root.add_child(parcel)
	parcel.setup()
	for half: float in [PARCEL.HALF_X, PARCEL.HALF_Z]:
		for i in 25:
			var u := float(i) / 12.0 - 1.0
			var side: Vector3 = parcel._side_point(u, 1.0, half)
			var flap: Vector3 = parcel._flap_point(u, 0.0, half, 0.05, true) + Vector3.UP * PARCEL.HEIGHT
			_check(side.distance_to(flap) < 0.00001, "The flap meets its side at the crease")
	var front: Vector3 = parcel._side_point(1.0, 0.53, PARCEL.HALF_X) + Vector3(0, 0, PARCEL.HALF_Z)
	var right: Vector3 = parcel._side_point(-1.0, 0.53, PARCEL.HALF_Z)
	right = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(PARCEL.HALF_X, 0, 0)) * right
	_check(front.distance_to(right) < 0.00001, "Rounded corner mitres meet")
	parcel.ribbon(Color("657f9d"), Color("d8af68"))
	for mat: ShaderMaterial in [parcel._paper_long, parcel._paper_short]:
		_check((mat.get_shader_parameter("ribbon_dye") as Color).is_equal_approx(Color("657f9d")),
			"The ribbon colour is part of each paper surface")
	for which in 2:
		var loop: Array[Vector3] = parcel._bow_points(which, 1.0)
		_check(loop[0].distance_to(loop[loop.size() - 1]) < 0.004,
			"The relaxed bow returns to its knot")
	parcel.reveal(1.0)
	var tip: Vector3 = parcel.gift_tip()
	_check(tip.is_finite() and tip.y >= PARCEL.FLOOR - 0.001, "The swatch remains on the paper")
	parcel.free()
	quit(1 if failures else 0)
