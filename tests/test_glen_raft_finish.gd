extends "res://tests/sandboxed_test.gd"
## The reed weave is a visual replacement. Mounts and transfer contacts stay fixed.

const ART := preload("res://features/hollow/glen/blooms/raft_craft.gd")
const WEAVE := preload("res://features/hollow/glen/blooms/raft_weave.gd")
const RAFT := preload("res://features/hollow/glen/blooms/mobile_raft.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL: " + message)

func _run() -> void:
	var valid := true
	for stalk in 7:
		var x := lerpf(-0.432, 0.432, float(stalk) / 6.0)
		var seed := float(stalk) * 1.71
		for t: float in [0.0, 0.15, 0.5, 0.85, 1.0]:
			for j in 9:
				var a := lerpf(WEAVE.ARC_A, WEAVE.ARC_B, float(j) / 8.0)
				var outer := WEAVE.reed_point(t, a, x, seed, false)
				var inner := WEAVE.reed_point(t, a, x, seed, true)
				var normal := WEAVE.reed_normal(t, a, x, seed, false)
				valid = valid and outer.is_finite() and inner.is_finite() and normal.is_finite()
				valid = valid and outer.distance_to(inner) > 0.007 and normal.length() > 0.99
				valid = valid and ART._reed_point(t, a, x, seed, false).is_equal_approx(outer)
	_check(valid, "The curved reeds retain finite, thick walls and matching dew contacts")

	var hull: ArrayMesh = ART.hull(2, false)
	var arrays := hull.surface_get_arrays(0)
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var colours: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var triangles := int(float(indices.size()) / 3.0)
	var has_cotton := false
	for colour: Color in colours:
		if absf(colour.a - WEAVE.CLOTH) < 0.003:
			has_cotton = true
			break
	_check(has_cotton, "The folded cotton ties use the cloth material branch")
	_check(triangles > 1000 and triangles < 85000, "The batched reed hull stays within its close-up budget")
	var box := hull.get_aabb()
	_check(box.size.x < 1.20 and box.size.z < 2.10 and box.position.y > -0.09,
		"The new ties and woven seats stay inside the existing raft envelope")
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for z: float in [-0.355, 0.365]:
		var nearest := INF
		for v: Vector3 in vertices:
			nearest = minf(nearest, v.distance_to(Vector3(0, 0.095, z)))
		_check(nearest < 0.012, "The woven pad meets the pot base at %.3f" % z)

	var raft := RAFT.new()
	root.add_child(raft)
	raft.setup(2)
	raft.present(Plane(Vector3.UP, 0.0), Vector3.ZERO, 2.0, Vector3.BACK, Vector3.BACK)
	raft.advance(0.5)
	for i in 2:
		var pot: MeshInstance3D = raft.pot_node(i)
		var mount: Transform3D = raft.plant_mount(i)
		var base: Vector3 = pot.position
		var hull_frame: Transform3D = (raft.get_node("RockingHull") as Node3D).transform
		_check((hull_frame * (base + Vector3.UP * 0.165)).is_equal_approx(mount.origin),
			"Pot %d retains its original soil mount" % i)
		pot.hide()
		_check(not pot.visible, "Pot %d remains independently transferable" % i)
	_check(raft.finger_point().is_finite() and raft.rider_perch().origin.is_finite(),
		"Hand and guide contacts remain valid")
	raft.free()
	print("Reed hull: %d triangles" % triangles)
	quit(1 if failures else 0)
