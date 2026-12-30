extends "res://tests/sandboxed_test.gd"
## Gatherable geometry, local hand contacts and regrowth contracts.

const ART := preload("res://features/hollow/glen/blooms/gather_craft.gd")
const PATCH := preload("res://features/hollow/glen/blooms/gather_patch.gd")
const BUNDLE := preload("res://features/hollow/glen/blooms/gather_bundle.gd")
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
	_check(not ART.valid_kind("stone") and ART.patch("stone", 1).is_empty(), "Unknown materials do not make a patch")
	for kind in ART.KINDS:
		var meshes: Dictionary = ART.patch(kind, 4)
		var again: Dictionary = ART.patch(kind, 4)
		var distinct: Dictionary = ART.patch(kind, 5)
		for part in ["ground", "scar", "full", "young"]:
			_check(_finite_mesh(meshes[part]) and meshes[part] == again[part] and meshes[part] != distinct[part],
				"%s %s is finite and cached by its local seed" % [kind, part])
		var patch := PATCH.new()
		root.add_child(patch)
		patch.setup(kind, 4)
		_check(patch._full.visible and not patch._scar.visible, kind + " starts intact")
		patch.respond("gather")
		patch.present("picked")
		patch.advance(1.0, 9.0)
		_check(not patch._full.visible and not patch._young.visible and patch._scar.visible,
			kind + " leaves turned earth and roots when picked")
		patch.present("regrowing", 0.48)
		patch.advance(1.0, 9.0)
		_check(patch._young.visible and patch._full.visible and patch._scar.visible,
			kind + " shows young and mature growth together")
		patch.present("intact")
		patch.advance(1.0, 9.0)
		_check(patch._full.visible and not patch._young.visible and not patch._scar.visible
			and patch.gather_anchor().origin.is_finite(), kind + " recovers to its original form")
		patch.free()
		var bundle := BUNDLE.new()
		root.add_child(bundle)
		bundle.setup(kind, 1.0)
		var large: AABB = bundle.front_bounds()
		var palms: Array[Vector3] = bundle.palm_points()
		_check(_finite_mesh(bundle._visual.mesh) and palms.size() == 2
			and large.grow(0.02).has_point(palms[0]) and large.grow(0.02).has_point(palms[1]),
			kind + " has a finite bundle and two local palm contacts")
		bundle.present(0.0)
		bundle.advance(1.0, 9.0)
		var small: AABB = bundle.front_bounds()
		_check(small.get_volume() < large.get_volume() and bundle.grip().origin.is_finite(),
			kind + " scales down around its grip")
		bundle.free()
	quit(1 if failures else 0)
