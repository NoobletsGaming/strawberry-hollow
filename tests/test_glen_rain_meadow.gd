extends "res://tests/sandboxed_test.gd"
## The distant flowers are rooted, grouped and clear of every playable route.

const MEADOW := preload("res://features/hollow/glen/land/rain_meadow.gd")
const RAIN := preload("res://features/hollow/glen/rain/shape.gd")
const MAP := preload("res://features/hollow/glen/land/reach_map.gd")

var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL: " + label)

func _run() -> void:
	var meadow := MEADOW.new()
	root.add_child(meadow)
	meadow.set_season(2)
	meadow.setup()
	var counts: Array[int] = [0, 0, 0]
	var costs: Array[int] = []
	for mesh: ArrayMesh in MEADOW._meshes:
		var data := mesh.surface_get_arrays(0)
		var indices: PackedInt32Array = data[Mesh.ARRAY_INDEX]
		var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
		costs.append(int(float(indices.size()) / 3.0))
		var finite := true
		for p: Vector3 in vertices:
			finite = finite and p.is_finite()
		_check(finite and mesh.get_aabb().size.y < 0.94, "Flower meshes have finite, small bounds")
	var total := 0
	var rooted := true
	var clear := true
	var proper := true
	for group: Dictionary in meadow.frames:
		var kind: int = group.kind
		var places: Array = group.placements
		counts[kind] += places.size()
		total += costs[kind] * places.size()
		for frame: Transform3D in places:
			var p := Vector2(frame.origin.x, frame.origin.z)
			var radius := 0.40 * frame.basis.y.length()
			rooted = rooted and absf(frame.origin.y - (MEADOW._ground(p) - 0.013)) < 0.001
			clear = clear and MEADOW._clear(p, radius) and RAIN.gap(p) >= 0.55 + radius
			clear = clear and MAP.trail_distance(p) >= 1.05 + radius
			proper = proper and frame.origin.is_finite() and frame.basis.determinant() > 0.0
	_check(rooted and clear and proper, "Roots follow the bank and leave the rill and route clear")
	_check(counts[0] > 8 and counts[1] > 8 and counts[2] > 8, "All three habits remain visible")
	_check(total > 0 and total <= MEADOW.LIMIT, "All instances fit the triangle budget")
	_check(meadow._batches.size() > 0 and meadow._batches.size() <= 36, "Batches are spatially bounded")
	for draw: MultiMeshInstance3D in meadow._batches:
		_check(draw.visibility_range_end == 27.0 and draw.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
			"Distance-cull without shadow passes")
	_check(meadow._material.get_shader_parameter("season_tint") != null, "Season is set before setup")
	meadow.set_season(99)
	_check(meadow._season == 3, "Season is clamped")
	var previous := meadow.get_child_count()
	meadow.setup()
	_check(meadow.get_child_count() == previous, "Setup is idempotent")
	var other := MEADOW.new()
	other.setup()
	_check(other.frames == meadow.frames, "The seeded placements are repeatable")
	other.free()
	meadow.free()
	print("Rain meadow habits ", counts, " prototype triangles ", costs, " total triangles ", total)
	quit(1 if failures else 0)
