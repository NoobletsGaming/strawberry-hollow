extends "res://tests/sandboxed_test.gd"
## The rounded petal skins retain the six poses and the interaction surfaces.

const FORM := preload("res://features/hollow/glen/blooms/flower_form.gd")
const FIRST_PETAL := 11 * 10 + 4 * 13 * 10 + 5 * 6 * 5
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
	for pair in [[0, 0], [1, 0], [2, 0], [3, 0], [4, 0], [5, 0], [0, 1], [2, 2]]:
		var kind: int = pair[0]
		var form: int = pair[1]
		var mesh: ArrayMesh = FORM.new().build(kind, form)
		var base: Array = mesh.surface_get_arrays(0)
		var shapes: Array = mesh.surface_get_blend_shape_arrays(0)
		var touch: Dictionary = mesh.get_meta(&"glen_tickle_sites")
		var pollen: Dictionary = mesh.get_meta(&"glen_pollen")
		var rows := 11 if kind == 1 else 15
		var sides := 8 if kind == 1 else 10
		# The pass uses the same vertex and material budget as the previous mesh.
		var count: int = FORM.COUNTS[kind]
		var expected := FIRST_PETAL + count * rows * sides
		expected += 9 * 8 + 5 * 15 * 10 if kind == 0 else 0
		expected += 5 * 15 * 10 if form == 2 else 0
		expected += 25 * 5 * 7 if kind == 1 else 5 * 7 + 12 * (5 * 6 + 5 * 7)
		var valid: bool = shapes.size() == 5 and base[Mesh.ARRAY_VERTEX].size() == expected
		for pose in 6:
			var surface: Array = base if pose == 0 else shapes[pose - 1]
			var vertices: PackedVector3Array = surface[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = surface[Mesh.ARRAY_NORMAL]
			for i in vertices.size():
				if not vertices[i].is_finite() or not normals[i].is_finite():
					valid = false
					break
			var ids: PackedInt32Array = touch.indices
			var sites: PackedVector3Array = touch.poses[pose]
			for i in 3:
				valid = valid and sites[i].distance_to(vertices[ids[i]]) < 0.0001
			var anthers: PackedVector3Array = pollen.poses
			valid = valid and anthers[pose].distance_to(vertices[int(pollen.vertex)]) < 0.0001
			if pose == 5 and (kind == 0 or kind == 5):
				# Neighbouring bell lobes nearly meet at the mouth.
				var end := FIRST_PETAL + 14 * 10
				valid = valid and vertices[end + 2].distance_to(vertices[end + 15 * 10 + 8]) < 0.035
			elif pose == 5:
				# The rounded end still has thickness between its two skins.
				var lip := FIRST_PETAL + (rows - 3) * sides
				valid = valid and vertices[lip].distance_to(vertices[lip + int(sides / 2.0)]) > 0.004
		_check(valid, "%s form %d keeps rounded surfaces, landmarks and topology" % [FORM.SPECIES[kind], form])
	quit(1 if failures else 0)
