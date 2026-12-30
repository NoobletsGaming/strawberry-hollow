extends "res://tests/sandboxed_test.gd"
## Checks petiole attachment and the continuous cord path without a renderer.

const BRAID := preload("res://features/hollow/glen/land/living_braid.gd")
const MAP := preload("res://features/hollow/glen/land/reach_map.gd")
const ART := preload("res://features/hollow/glen/land/sculpt.gd")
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
	for side: float in [-1.0, 1.0]:
		var petals := ART.new()
		BRAID.append_leaf(petals, Vector3.ZERO, BRAID.leaf_direction(side, half), 0.18, Color.WHITE)
		var leaf: ArrayMesh = petals.foliage.finish(StandardMaterial3D.new())
		var data := leaf.surface_get_arrays(0)
		for j in 10:
			var frame := BRAID.leaf_frame(ends, half, side, j)
			var along := clampf((frame.origin.x - ends[0].x) / (ends[1].x - ends[0].x), 0.0, 1.0)
			var nearest := INF
			for strand in 3:
				for k in 41:
					var t := clampf(along + (float(k) - 20.0) * 0.0005, 0.0, 1.0)
					nearest = minf(nearest, frame.origin.distance_to(BRAID.stem_centre(t, strand, ends, half)))
			_check(nearest < 0.004, "Leaf %d on side %d begins inside a stem" % [j, int(side)])
			_check(frame.basis.determinant() > 0.0, "The petiole frame is not reflected")
			_check(_clears_stems(frame, data, ends, half), "Blade %d on side %d folds over the braid" % [j, int(side)])
	var last: Vector3 = BRAID.binding_center(0.0, ends, half)
	var longest := 0.0
	for i in range(1, 801):
		var p: Vector3 = BRAID.binding_center(float(i) / 800.0, ends, half)
		if not p.is_finite():
			_check(false, "Cord sample %d is finite" % i)
		longest = maxf(longest, p.distance_to(last))
		last = p
	_check(longest < 0.025, "The cord follows a continuous rounded envelope")
	var mat := BRAID.binding_material(ends, half)
	_check(is_equal_approx(float(mat.get_shader_parameter("span")), ends[1].x - ends[0].x),
		"The cord shader uses the actual crossing span")
	quit(1 if failures else 0)

## Inspect the skins against all three curved strands. Allow the petiole
## and the base of the blade to join, then require a clear rolled edge.
func _clears_stems(frame: Transform3D, data: Array, ends: PackedVector3Array, half: float) -> bool:
	var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = data[Mesh.ARRAY_TEX_UV]
	var samples := 0
	for i in vertices.size():
		if uv[i].y < .26:
			continue
		samples += 1
		var point := frame * vertices[i]
		if point.y - MAP.bridge_y(Vector2(point.x,point.z),1) > .055:
			return false
		var t := (point.x - ends[0].x) / (ends[1].x - ends[0].x)
		for strand in 3:
			for step in range(-5, 6):
				var u := clampf(t + step * .0025, 0.0, 1.0)
				var offset := point - BRAID.stem_centre(u, strand, ends, half)
				var radii := .058 + .019 * sin(PI * u)
				offset.y = maxf(.0, offset.y) / .82
				if offset.length_squared() < radii * radii:
					return false
	return samples >= 64
