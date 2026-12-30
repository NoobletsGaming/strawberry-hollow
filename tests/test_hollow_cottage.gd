extends "res://tests/sandboxed_test.gd"
## The cottage finish leaves the imported shell and its physics usable, and
## can be turned off or rebuilt without accumulating geometry.

const COTTAGE := preload("res://features/hollow/art/cottage/cottage.gd")
const EXTERIOR := preload("res://features/houses/family_house/exterior.glb")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> void:
	if ok:
		print("PASS: ", detail)
	else:
		failures += 1
		printerr("FAIL: ", detail)

func _run() -> void:
	var opening := Node3D.new()
	root.add_child(opening)
	var survey := Node3D.new()
	survey.name = "Survey"
	opening.add_child(survey)
	var house := Node3D.new()
	house.name = "House"
	survey.add_child(house)
	var exterior := EXTERIOR.instantiate() as Node3D
	exterior.name = "Exterior"
	house.add_child(exterior)
	var lantern := Node3D.new()
	lantern.name = "Lantern"
	house.add_child(lantern)
	var homestead := Node3D.new()
	homestead.name = "Homestead"
	survey.add_child(homestead)
	var old_joinery := MeshInstance3D.new()
	old_joinery.name = "Joinery"
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(0, 6.2, 0), Vector3(.2, 6.2, 0),
		Vector3(0, 6.4, 0), Vector3(3, 4, 0), Vector3(3.2, 4, 0), Vector3(3, 4.2, 0)])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 3, 4, 5])
	var old_mesh := ArrayMesh.new()
	old_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	old_joinery.mesh = old_mesh
	homestead.add_child(old_joinery)
	var body := StaticBody3D.new()
	house.add_child(body)
	var collision := CollisionShape3D.new()
	collision.shape = BoxShape3D.new()
	body.add_child(collision)
	var shingle := exterior.find_child("Shingle", true, false) as MeshInstance3D
	var plaster := exterior.find_child("Plaster", true, false) as MeshInstance3D
	_check(shingle != null and plaster != null, "The native exterior supplies shingles and plaster")
	if not shingle or not plaster:
		opening.queue_free()
		quit(1)
		return
	var old_material := plaster.material_override
	var old_visible := shingle.visible
	var original_shapes := house.find_children("*", "CollisionShape3D", true, false).size()
	var layer := COTTAGE.new()
	survey.add_child(layer)
	layer.build(opening)
	var roof := layer.get_node_or_null("CottageFinish/ScallopedClay") as MeshInstance3D
	var skin := layer.get_node_or_null("CottageFinish/Limewash") as MeshInstance3D
	_check(roof != null and roof.mesh != null and roof.mesh.get_surface_count() == 1,
		"Scalloped roof and ridge are one batched mesh")
	_check(skin != null and skin.mesh == plaster.mesh and not shingle.visible and not lantern.visible,
		"The skin follows the original plaster and replaces only redundant dressing")
	_check(house.find_children("*", "CollisionShape3D", true, false).size() == original_shapes
		and collision.get_parent() == body, "No collision shapes are added or replaced")
	_check(old_joinery.mesh != old_mesh and old_joinery.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size() == 3,
		"Only redundant baked dormer triangles are removed")
	var count := layer.get_node("CottageFinish").get_child_count()
	layer.set_finish_enabled(false)
	_check(shingle.visible == old_visible and lantern.visible and plaster.material_override == old_material
		and old_joinery.mesh == old_mesh and not layer.get_node("CottageFinish").visible,
		"The original finish can be restored")
	layer.set_finish_enabled(true)
	_check(not shingle.visible and not lantern.visible and plaster.material_override != old_material,
		"The finish can be enabled again")
	layer.build(opening)
	_check(layer.get_node("CottageFinish").get_child_count() == count,
		"Rebuilding does not duplicate the exterior dressing")
	layer.clear()
	_check(shingle.visible == old_visible and lantern.visible and plaster.material_override == old_material
		and layer.get_child_count() == 0, "Clearing restores every changed source")
	opening.queue_free()
	await process_frame
	print("HOLLOW COTTAGE ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)
