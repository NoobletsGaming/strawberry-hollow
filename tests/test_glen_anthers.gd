extends "res://tests/sandboxed_test.gd"
## Pollen contact must follow the actual anther as the rooted flower leans.

const BED := preload("res://features/hollow/glen/blooms/bed.gd")
const KINDS := ["bell", "star", "cup", "lantern", "plume", "moon"]
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL: " + message)

func _check_surface(bed) -> void:
	var mesh := bed._flower.mesh as ArrayMesh
	var data: Dictionary = mesh.get_meta(&"glen_pollen")
	var vertex: int = data.vertex
	var arrays: Array = mesh.surface_get_arrays(0)
	var morphs: Array = mesh.surface_get_blend_shape_arrays(0)
	var info: Vector2 = arrays[Mesh.ARRAY_TEX_UV2][vertex]
	_check(info.x >= 5.0 and is_equal_approx(info.y, 1.0), "The selected vertex belongs to an anther")
	var value: float = bed._growth * 5.0
	if value > 3.0:
		value = 3.0 + (value - 3.0) * lerpf(bed._opening, 1.0, bed._breath)
	var lower := mini(4, floori(value))
	var a: Vector3 = arrays[Mesh.ARRAY_VERTEX][vertex] if lower == 0 else morphs[lower - 1][Mesh.ARRAY_VERTEX][vertex]
	var b: Vector3 = morphs[lower][Mesh.ARRAY_VERTEX][vertex]
	var lift: Vector3 = bed._lift
	var p := a.lerp(b, smoothstep(0.0, 1.0, value - lower)) + lift * info.y
	var lean: Vector2 = bed._bend * info.y
	var face: Vector3 = data.face
	if lean.length() > 0.00001:
		var axis := Vector3(lean.y, 0.0, -lean.x).normalized()
		p = p.rotated(axis, lean.length())
		face = face.rotated(axis, lean.length())
	var nod: Vector3 = bed._nod
	p += nod * smoothstep(0.08, 1.0, info.y)
	var expected: Vector3 = bed._flower.transform * p
	var expected_face: Vector3 = (bed._flower.basis * face).normalized()
	_check(bed.pollen_point().distance_to(expected) < 0.001, "Pollen point follows the deformed mesh vertex")
	_check(bed.pollen_face().distance_to(expected_face) < 0.001, "Pollen face follows the shader bend")
	_check(absf(bed.pollen_face().length() - 1.0) < 0.0001, "Pollen direction is normalized")

func _run() -> void:
	var bed := BED.new()
	root.add_child(bed)
	bed.setup(0)
	bed.present({}, 0.0, false, 0, false)
	_check(bed.pollen_face() == Vector3.ZERO, "An empty bed has no pollen face")
	_check(bed.pollen_point().is_finite(), "An empty bed has a safe point")
	for kind in KINDS.size():
		for form in 3:
			var plant := {"species": KINDS[kind], "form": form, "seed": 710 + kind * 3 + form, "lean": 0.0}
			bed.open_amount(1.0)
			bed.present(plant, 1.0, false, 0, true)
			bed.advance(2.0, 12.0)
			_check_surface(bed)
			var before: Array[Vector3] = bed.tickle_sites()
			bed.invite_brush(1.0)
			bed.advance(2.0, 12.0)
			if kind in [1, 2, 3]:
				_check(is_equal_approx(bed._invite, 1.0), "Upright flowers accept the invitation")
				_check(absf(bed.pollen_face().y - 0.56) < 0.04, "The mouth turns toward the brush")
				_check(absf(bed.pollen_point().y - 0.76) < 0.07, "The anther comes down to hand height")
				_check(bed.tickle_sites()[0].distance_to(before[0]) > 0.08, "Touch landmarks follow the lean")
			else:
				_check(is_zero_approx(bed._invite), "Hanging and sheltered forms keep their posture")
			_check_surface(bed)
			bed.open_amount(0.3)
			bed.present(plant, 0.92, true, 0, true)
			bed.respond_at("tickle", 1)
			bed.aim_petal(bed.bloom_point() + Vector3(0.05, -0.16, 0.0), 0.5)
			bed.advance(0.11, 12.0)
			_check_surface(bed)
			bed.invite_brush(0.0)
			bed.aim_petal(Vector3.INF, 0.0)
			bed.advance(2.0, 12.0)
			_check(is_zero_approx(bed._invite) and bed._nod.length() < 0.001, "The stem releases the invitation")
	bed.free()
	if failures == 0:
		print("PASS: Pollen contact and brush invitation")
	quit(1 if failures else 0)
