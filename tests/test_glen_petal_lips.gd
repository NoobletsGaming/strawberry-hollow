extends "res://tests/sandboxed_test.gd"
## The petal skins remain thick and rounded through all six growth poses.
## Run after installing the staged flower_form.gd and bloom.gdshader.

const FORM := preload("res://features/hollow/glen/blooms/flower_form.gd")
const NAMES := ["bell", "star", "cup", "lantern", "plume", "moon"]
## Stem, four leaves and five sepals precede the first petal.
const FIRST_PETAL := 11 * 10 + 4 * 13 * 10 + 5 * 6 * 5
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		push_error("FAIL: " + message)


func _run() -> void:
	for kind in NAMES.size():
		for form in 3:
			var mesh: ArrayMesh = FORM.new().build(kind, form)
			var arrays: Array = mesh.surface_get_arrays(0)
			var shapes: Array = mesh.surface_get_blend_shape_arrays(0)
			var touch: Dictionary = mesh.get_meta(&"glen_tickle_sites")
			var pollen: Dictionary = mesh.get_meta(&"glen_pollen")
			var sides := 8 if kind == 1 else 10
			var rows := 11 if kind == 1 else 15
			var middle := int(float(rows) * 0.5)
			var valid := shapes.size() == 5
			for pose in 6:
				var surface: Array = arrays if pose == 0 else shapes[pose - 1]
				var vertices: PackedVector3Array = surface[Mesh.ARRAY_VERTEX]
				var normals: PackedVector3Array = surface[Mesh.ARRAY_NORMAL]
				for i in vertices.size():
					if not vertices[i].is_finite() or not normals[i].is_finite():
						valid = false
						break
				var ring := FIRST_PETAL + middle * sides
				var thickness := vertices[ring].distance_to(vertices[ring + int(sides * 0.5)])
				if pose == 5:
					# The two skins are separated along the surface normal.
					valid = valid and thickness > (0.008 if kind == 0 or kind == 5 else 0.012)
					if kind != 0 and kind != 5:
						var flank := int(sides * 0.25)
						var wide := vertices[ring + flank].distance_to(vertices[ring + sides - flank])
						var lip := FIRST_PETAL + (rows - 3) * sides
						var lip_width := vertices[lip + flank].distance_to(vertices[lip + sides - flank])
						valid = valid and lip_width > wide * 0.28
				var sites: PackedVector3Array = touch.poses[pose]
				var ids: PackedInt32Array = touch.indices
				for i in 3:
					valid = valid and sites[i].distance_to(vertices[ids[i]]) < 0.0001
				var anthers: PackedVector3Array = pollen.poses
				valid = valid and anthers[pose].distance_to(vertices[int(pollen.vertex)]) < 0.0001
			_check(valid, "%s form %d retains rounded skins and surface landmarks in all poses" % [NAMES[kind], form])
	quit(1 if failures else 0)
