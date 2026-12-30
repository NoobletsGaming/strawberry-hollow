extends "res://tests/sandboxed_test.gd"
## The Sunrise verge is a shallow continuous surface with a buried perimeter.
## Exercise the same SurfaceTool helpers and random draws used by planting.

const VERGE := preload("res://features/hollow/trail/scenery/verge.gd")
const BED := preload("res://features/hollow/trail/scenery/planting.gd")

var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	if ok:
		print("PASS: ", label)
	else:
		failures += 1
		printerr("FAIL: ", label)

func _run() -> void:
	var marks := [Vector4(18, 29.66, 31.5, 29.66), Vector4(18, 32.34, 24, 32.34),
		Vector4(23.96, 32.43, 23.96, 45.47), Vector4(23.98, 45.55, 31.52, 45.55),
		Vector4(31.53, 29.77, 31.53, 45.40)]
	var buried := true
	var low := true
	var ridge := false
	var repeatable := true
	var meshes_valid := true
	var rng_preserved := true
	var ref := RandomNumberGenerator.new()
	var bed := BED.new()
	bed.rng.seed = 592745
	ref.seed = 592745
	for mark: Vector4 in marks:
		var a := Vector2(mark.x, mark.y)
		var b := Vector2(mark.z, mark.w)
		var count := ceili(a.distance_to(b) * 3.11)
		for i in 101:
			var t := i / 100.0
			for side: float in [-1.0, 1.0]:
				buried = buried and VERGE.surface(a, b, t, side).y < -0.43
			for u: float in [-1.0, -0.5, 0.0, 0.5, 1.0]:
				var p := VERGE.surface(a, b, t, u)
				low = low and p.is_finite() and p.y < 0.73
				repeatable = repeatable and p.is_equal_approx(VERGE.surface(a, b, t, u))
			ridge = ridge or VERGE.surface(a, b, t, 0.0).y > 0.22
		buried = buried and VERGE.surface(a, b, 0.0, 0.0).y < 0.0 \
			and VERGE.surface(a, b, 1.0, 0.0).y < 0.0
		bed._start(8, 0.0)
		var samples := PackedVector4Array()
		for i in count:
			var mass: float = bed.rng.randf_range(0.59, 1.29)
			var first: float = bed.rng.randf_range(0.7, 1.95)
			var second: float = bed.rng.randf_range(0.7, 1.95)
			var third: float = bed.rng.randf_range(0.7, 1.95)
			samples.append(Vector4(mass, first, second, third))
			for draw in 4:
				ref.randf()
			VERGE.row(bed, a, b, i, count)
		for i in count:
			VERGE.sprig(bed, a, b, i, count, samples[i])
		rng_preserved = rng_preserved and bed.rng.state == ref.state
		var mesh: ArrayMesh = bed._mesh()
		if mesh == null or mesh.get_surface_count() != 1:
			meshes_valid = false
			continue
		var arrays := mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		meshes_valid = meshes_valid and vertices.size() >= (count * VERGE.STEPS + 1) * 9 \
			and normals.size() == vertices.size() and indices.size() % 3 == 0
		for ix: int in indices:
			meshes_valid = meshes_valid and ix >= 0 and ix < vertices.size()
		for normal: Vector3 in normals:
			meshes_valid = meshes_valid and normal.is_finite()
	# The moving cutaway reads a shared span at every vertex of the
	# same flower, including the stamens. It must not spill into posies.
	bed._start(5.0, 0.62)
	var point := Vector3(108.1, 0.0, -144.0)
	bed._bell(point, 1.12, 9.25)
	var bell := bed._mesh().surface_get_arrays(0)
	var anchors: PackedVector2Array = bell[Mesh.ARRAY_TEX_UV]
	var spans: PackedVector2Array = bell[Mesh.ARRAY_TEX_UV2]
	var intact := anchors.size() == spans.size() and anchors.size() > 800
	for j in anchors.size():
		intact = intact and anchors[j].distance_to(Vector2(point.x, point.z)) < 0.005
		intact = intact and spans[j].distance_to(Vector2(5.5, -9.25)) < 0.001
	_check(intact and is_equal_approx(bed.give, 0.62), "A bell parts as one and leaves the next flower untouched")
	bed.free()
	_check(buried, "Sides and ends disappear beneath the ground")
	_check(low and ridge, "The verge has a low, raised, finite crest")
	_check(repeatable, "Surface samples are deterministic")
	_check(meshes_valid, "Every edge and sprig produces a valid indexed mesh")
	_check(rng_preserved, "The planting RNG retains its original four draws per site")
	print("HOLLOW VERGE ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
