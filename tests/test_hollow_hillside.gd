extends "res://tests/sandboxed_test.gd"
## CPU-only placement, missing-terrain and geometry-budget checks. The road
## capture checks the actual terrain and composition from the moving camera.

const HILLSIDE := preload("res://features/hollow/art/hillside.gd")

class HeightField extends RefCounted:
	var max_x := INF
	var samples := 0

	func get_height(p: Vector3) -> float:
		samples += 1
		return 0.027 * p.x + 0.038 * p.z if p.x <= max_x else NAN

class TerrainStub extends Node:
	var data: HeightField

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, message: String) -> void:
	if ok:
		print("PASS: ", message)
	else:
		failures += 1
		push_error("FAIL: " + message)


func _triangles(mesh: Mesh) -> int:
	if not mesh:
		return 0
	var count := 0
	for surface in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices = arrays[Mesh.ARRAY_INDEX]
		count += int((indices.size() if indices != null and not indices.is_empty() else vertices.size()) / 3.0)
	return count


func _instances(hill: Node3D) -> int:
	var count := 0
	for child in hill.get_children():
		if child is MultiMeshInstance3D:
			count += child.multimesh.instance_count
	return count


func _run() -> void:
	var hill := HILLSIDE.new()
	var terrain := TerrainStub.new()
	_check(not hill.build(null) and not hill.build(terrain) and hill.get_child_count() == 0,
		"Absent height data does not create a hillside")
	terrain.data = HeightField.new()
	terrain.data.max_x = -INF
	_check(not hill.build(terrain) and hill.get_child_count() == 0,
		"Nonfinite ground samples are skipped and the build can retry")
	terrain.data.max_x = INF
	terrain.data.samples = 0
	_check(hill.build(terrain), "The hillside builds after height data becomes available")
	_check(terrain.data.samples == HILLSIDE.ORCHARD.size() + HILLSIDE.HEDGES.size() * 3,
		"Every tree and hedge root samples its own height")
	var ground: Vector3 = hill._ground(terrain.data, Vector2(3.0, 41.0))
	_check(ground.is_equal_approx(Vector3(3.0, 0.027 * 3.0 + 0.038 * 41.0, 41.0)),
		"The sampled slope is used for root height")
	var nodes := hill.get_child_count()
	var triangles := 0
	var only_art := true
	for child in hill.get_children():
		if child is MultiMeshInstance3D and child.multimesh:
			triangles += _triangles(child.multimesh.mesh) * child.multimesh.instance_count
		elif child is MeshInstance3D:
			triangles += _triangles(child.mesh)
		else:
			only_art = false
		only_art = only_art and child.get_child_count() == 0
	_check(only_art and nodes <= 10, "Hillside contains at most ten visual batches and no physics")
	_check(_instances(hill) == HILLSIDE.ORCHARD.size() * 3 + HILLSIDE.HEDGES.size() * 3,
		"Each orchard has three connected crowns and each hedge has three clumps")
	_check(triangles > 0 and triangles < 75000, "All visible geometry stays below 75,000 triangles")
	_check(hill.build(terrain) and hill.get_child_count() == nodes, "Repeated builds do not duplicate art")
	hill.free()

	var partial := HILLSIDE.new()
	terrain.data.max_x = 0.0
	_check(partial.build(terrain) and _instances(partial) > 0 and _instances(partial) < _instances_total(),
		"A partially missing terrain keeps only finite-rooted plants")
	partial.free()
	terrain.free()
	quit(1 if failures else 0)


func _instances_total() -> int:
	return (HILLSIDE.ORCHARD.size() + HILLSIDE.HEDGES.size()) * 3
