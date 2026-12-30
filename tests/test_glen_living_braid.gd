extends "res://tests/sandboxed_test.gd"
## Geometry contract for the shared growing and permanent crossing.

const BRAID := preload("res://features/hollow/glen/land/living_braid.gd")
const SCULPT := preload("res://features/hollow/glen/land/sculpt.gd")
const MAP := preload("res://features/hollow/glen/land/reach_map.gd")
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
	var ends := MAP.bridge_ends(1)
	var half := float(MAP.BRIDGE_HALF[1])
	var s := SCULPT.new()
	BRAID.append_stems(s, ends, half)
	var stem_mat := BRAID.stem_material(ends, half)
	var mesh: ArrayMesh = s.herbs.finish(stem_mat)
	var data := mesh.surface_get_arrays(0)
	var colours: PackedColorArray = data[Mesh.ARRAY_COLOR]
	var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var codes: Dictionary = {}
	for i in colours.size():
		codes[roundi(colours[i].a * 5.0)] = true
		_check_vertex(vertices[i])
	_check(codes.size() == 6, "All three strands grow from both banks")
	_check((stem_mat.get_shader_parameter("growth") as Vector2).is_equal_approx(Vector2.ONE),
		"The permanent stem material is fully grown")
	_check(mesh.get_aabb().size.x > 4.3, "Stems reach both shores")
	for side: float in [-1.0, 1.0]:
		var prototype := SCULPT.new()
		BRAID.append_leaf(prototype, Vector3.ZERO, BRAID.leaf_direction(side, half), 0.18, Color.WHITE)
		var leaf: ArrayMesh = prototype.foliage.finish(StandardMaterial3D.new())
		_check(leaf.get_aabb().size.y > 0.035, "The blade has a raised, rounded profile")
		var indices: PackedInt32Array = leaf.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
		_check(indices.size() < 600, "A shared leaf stays within its triangle budget")
		for j in 10:
			var at := BRAID.leaf_frame(ends, half, side, j)
			var t := (float(j) + 0.5) / 10.0
			var x := lerpf(ends[0].x, ends[1].x, t)
			_check(absf(at.origin.x - (x - 0.19)) < 0.001 and at.origin.is_finite(),
				"Leaf %d on bank %d retains its original mount" % [j, int(side)])
	quit(1 if failures else 0)


func _check_vertex(p: Vector3) -> void:
	if not p.is_finite():
		failures += 1
		push_error("FAIL: Non-finite stem vertex")
