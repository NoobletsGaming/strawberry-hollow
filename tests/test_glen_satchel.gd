extends "res://tests/sandboxed_test.gd"
## Wearable attachment, opening, capacity and supply contact contracts.

const SATCHEL := preload("res://features/hollow/glen/blooms/satchel.gd")
const ART := preload("res://features/hollow/glen/blooms/satchel_craft.gd")
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		push_error("FAIL: " + message)


func _finite_mesh(mesh: Mesh) -> bool:
	if mesh == null or mesh.get_surface_count() == 0:
		return false
	var arrays := mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	if points.is_empty() or points.size() != normals.size():
		return false
	for i in points.size():
		if not points[i].is_finite() or not normals[i].is_finite():
			return false
	return true


func _run() -> void:
	_check(_finite_mesh(ART.body()) and _finite_mesh(ART.flap()) and _finite_mesh(ART.strap())
		and _finite_mesh(ART.pocket(-1.0)) and _finite_mesh(ART.pocket(1.0)) and _finite_mesh(ART.roll()),
		"The leaf body, flap, strap, pockets and roll have finite geometry")
	for kind in ART.KINDS:
		_check(_finite_mesh(ART.supply(kind, "2024")), kind + " has a finite supply mesh")
	var skeleton := Skeleton3D.new()
	root.add_child(skeleton)
	var bone := skeleton.add_bone("spine_02")
	skeleton.set_bone_rest(bone, Transform3D(Basis(Vector3.UP, 0.12), Vector3(0.0, 0.61, 0.0)))
	var satchel := SATCHEL.new()
	root.add_child(satchel)
	satchel.setup(0)
	satchel.present([{"kind": "seed", "code": "2024"}, {"kind": "gift", "code": "0100"},
		{"kind": "moss", "code": "0000"}, {"kind": "leaves", "code": "5555"}, {"kind": "bad"}])
	_check(satchel.capacity() == 0 and satchel._items.size() == 4 and not satchel._slots[0].visible,
		"A closed starter satchel stores a visual preview without showing it")
	_check(not satchel.attach_to(skeleton, &"missing"), "A missing bone leaves the satchel alone")
	_check(satchel.attach_to(skeleton), "The harness attaches to the torso bone")
	var mounted: Transform3D = skeleton.get_bone_global_rest(bone) * satchel.transform * satchel.attachment()
	_check(mounted.is_equal_approx(SATCHEL.default_mount()), "The harness reaches the requested rest anchor")
	var clasp: Transform3D = satchel.grip()
	satchel.set_capacity(3)
	satchel.set_open(true)
	satchel.advance(2.0, 10.0)
	_check(satchel.capacity() == 3 and satchel._pockets[0].visible and satchel._pockets[1].visible
		and satchel._roll.visible, "Capacity upgrades unfold the side pockets and tied roll")
	_check(clasp.origin.distance_to(satchel.grip().origin) > 0.08
		and satchel.opening_anchor().origin.is_finite(), "The clasp follows the opening flap")
	var previous := Vector3.INF
	for i in 4:
		var anchor: Transform3D = satchel.slot_anchor(i)
		_check(satchel._slots[i].visible and anchor.origin.is_finite()
			and (i == 0 or anchor.origin.distance_to(previous) > 0.04), "Supply %d has its own hand anchor" % i)
		previous = anchor.origin
	_check(satchel.front_bounds().size.length() > 0.2, "The visible harness and pouch have a local bound")
	var holder := Node3D.new()
	root.add_child(holder)
	_check(satchel.detach_from_bone(holder), "The satchel can move back to a caller-owned parent")
	satchel.free()
	holder.free()
	skeleton.free()
	quit(1 if failures else 0)
