extends "res://tests/sandboxed_test.gd"
## Structural checks for the instanced, rooted river flowers.

const FLOWERS := preload("res://features/hollow/glen/land/river_flowers.gd")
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
	var material := StandardMaterial3D.new()
	var totals: Array[int] = []
	for habit in FLOWERS.HABITS:
		var mesh: ArrayMesh = FLOWERS.mesh_for(habit, material)
		var bounds := mesh.get_aabb()
		var arrays := mesh.surface_get_arrays(0)
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var finite := true
		for normal in normals:
			finite = finite and normal.is_finite()
		totals.append(indices.size())
		_check(mesh.get_surface_count() == 1 and indices.size() % 3 == 0 and finite,
			"Habit %d has one indexed, finite surface" % habit)
		_check(bounds.position.y < -0.04 and bounds.end.y > 0.30 and bounds.end.y < 0.50,
			"Habit %d enters the soil and has a varied, low canopy" % habit)
		_check(indices.size() < 4500, "Habit %d stays within the cluster budget" % habit)
	_check(totals[0] != totals[1] or totals[1] != totals[2], "Flower habits have different silhouettes")
	var host := Node3D.new()
	root.add_child(host)
	var frames: Array[Transform3D] = []
	for i in 16:
		frames.append(Transform3D(Basis.IDENTITY, Vector3(float(i), 2.0, -35.0)))
		_check(FLOWERS.habit_at(frames[i].origin) == FLOWERS.habit_at(frames[i].origin),
			"Placement %d selects a stable habit" % i)
	_check(FLOWERS.mount(host, frames, 40.0) == frames.size(), "Every placement is retained")
	_check(host.get_child_count() == FLOWERS.HABITS, "Clusters share four instanced meshes")
	var count := 0
	for child: MultiMeshInstance3D in host.get_children():
		count += child.multimesh.instance_count
		_check(child.visibility_range_end == 40.0, "Each batch respects the bank draw distance")
	_check(count == frames.size(), "Batch counts match the original transforms")
	host.free()
	quit(1 if failures else 0)
