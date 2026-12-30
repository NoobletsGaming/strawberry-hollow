extends "res://tests/sandboxed_test.gd"
## Travel shoes keep the foot sockets and have a sole, upper, cuff and laces.

const SHOES := preload("res://features/act_opening/travel_shoes.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL: " + label)

func _run() -> void:
	var actor := Node3D.new()
	root.add_child(actor)
	for side in ["_l", "_r"]:
		var shoe := MeshInstance3D.new()
		shoe.name = "TravelShoe" + side
		shoe.mesh = SphereMesh.new()
		actor.add_child(shoe)
	SHOES.finish(actor)
	for child in actor.get_children():
		var shoe := child as MeshInstance3D
		_check(shoe != null and shoe.mesh != null, "The shoe remains in its socket")
		if not shoe or not shoe.mesh:
			continue
		_check(shoe.mesh.get_surface_count() == 6, "The shoe has a fabric upper, sole, seams and tread")
		_check(shoe.material_override == null, "The shoe uses its surface finishes")
		for surface in shoe.mesh.get_surface_count():
			var arrays := shoe.mesh.surface_get_arrays(surface)
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			_check(not normals.is_empty(), "The shoe surface has lighting normals")
	var prop := SHOES.prop()
	_check(prop.mesh != null and prop.mesh.get_surface_count() == 6, "The loose shoe uses the same finished model")
	prop.free()
	actor.queue_free()
	print("MOVING_DAY_SHOES ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)
