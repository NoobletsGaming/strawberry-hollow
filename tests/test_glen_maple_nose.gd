extends "res://tests/sandboxed_test.gd"
## Standalone geometry and pose checks. No clock, saves or scene dependencies.

const NOSE := preload("res://features/hollow/glen/copselane/nose.gd")

var _failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, description: String) -> void:
	if ok:
		print("PASS: ", description)
	else:
		_failures += 1
		push_error("FAIL: " + description)

func _bounds(animal: Node3D) -> AABB:
	var low := Vector3.INF
	var high := -Vector3.INF
	var parts := animal.find_children("*", "MeshInstance3D", true, false)
	for part: MeshInstance3D in parts:
		var arrays := part.mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var to_animal := animal.global_transform.affine_inverse() * part.global_transform
		for vertex in vertices:
			var p: Vector3 = to_animal * vertex
			low = low.min(p)
			high = high.max(p)
	return AABB(low, high - low)

func _geometry(animal: Node3D) -> void:
	var parts := animal.find_children("*", "MeshInstance3D", true, false)
	var triangles := 0
	var clean := not parts.is_empty()
	for part: MeshInstance3D in parts:
		var arrays := part.mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		clean = clean and not vertices.is_empty() and vertices.size() == normals.size()
		triangles += floori(float(indices.size()) / 3.0)
		for vertex in vertices:
			clean = clean and vertex.is_finite()
		for normal in normals:
			clean = clean and normal.is_finite() and normal.length_squared() > 0.5
		for index in indices:
			clean = clean and index >= 0 and index < vertices.size()
	_check(clean, "Every surface has finite vertices, usable normals and valid indices")
	print("Hedgehog surfaces ", parts.size(), ", triangles ", triangles)
	_check(triangles < 25000, "Complete visible rig stays below 25,000 triangles")

func _run() -> void:
	var animal := NOSE.new()
	root.add_child(animal)
	animal.setup()
	var children: int = animal.get_child_count()
	animal.setup()
	_check(animal.get_child_count() == children, "Setup is idempotent")
	_geometry(animal)

	animal.pose(0.0, 1.0, 0.0, 0.0, Vector3.INF)
	var standing := _bounds(animal)
	var end := standing.end
	_check(standing.position.x >= -0.153 and end.x <= 0.153 and
		standing.position.z >= -0.245 and end.z <= 0.245,
		"Neutral animal fits the reserved footprint")
	_check(standing.position.y >= -0.002 and standing.position.y < 0.008 and
		end.y <= 0.290 and end.y > 0.265, "Upright paws meet the ground and crown fits")

	animal.pose(0.0, 0.0, 0.0, 0.0, Vector3.INF)
	var tucked := _bounds(animal)
	_check(tucked.end.y <= 0.195 and tucked.position.y >= -0.002,
		"Tucked crown fits under the 0.195 m leaf")
	var hidden_nose: Vector3 = animal.nose_local()
	animal.pose(0.0, 1.0, 0.0, 0.0, Vector3.INF)
	var neutral_nose: Vector3 = animal.nose_local()
	_check(hidden_nose.distance_to(neutral_nose) > 0.035, "The nose withdraws with the tuck")

	animal.pose(1.2, 1.0, 1.0, 0.0, Vector3(0.5, 0.25, -0.6))
	var right: Vector3 = animal.nose_local()
	var head := animal.get_node("Head") as Node3D
	var saved := head.transform
	animal.pose(1.2, 1.0, 1.0, 0.0, Vector3(-0.5, 0.25, -0.6))
	var left: Vector3 = animal.nose_local()
	_check(right.x > left.x + 0.04, "Gaze turns the real nose toward either target")
	animal.pose(1.2, 1.0, 1.0, 0.0, Vector3(0.5, 0.25, -0.6))
	_check(animal.nose_local().distance_to(right) < 0.00001 and
		head.transform.is_equal_approx(saved), "Pose sampling is reversible")
	animal.pose(1.2, 1.0, 0.0, 1.0, Vector3.INF)
	_check(animal.nose_local().z > neutral_nose.z + 0.01, "A sneeze tucks the snout")
	animal.pose(2.56, 1.0, 0.0, 0.0, Vector3.INF)
	_check(animal._eyes[0].scale.y < 0.06 and animal._eyes[1].scale.y < 0.06,
		"Both lids close during the sampled blink")
	animal.queue_free()
	await process_frame
	quit(0 if _failures == 0 else 1)
