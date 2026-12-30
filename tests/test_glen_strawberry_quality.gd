extends "res://tests/sandboxed_test.gd"
## Check the inset seeds, rounded sepals and unchanged presentation anchors.

const PLANT := preload("res://features/hollow/glen/blooms/strawberry.gd")
const SKIN := preload("res://features/hollow/glen/blooms/strawberry_skin.gd")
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
	var plant := PLANT.new()
	root.add_child(plant)
	plant.setup(0)
	plant.present(1.0, 3, 1.0, 0, false)
	plant.advance(0.3, 12.0)
	var assets: Dictionary = plant._assets
	var calyx: ArrayMesh = assets.calyx
	var petal: ArrayMesh = assets.petal
	var fruit: ArrayMesh = assets.berry
	var colors: PackedColorArray = petal.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	_check(calyx.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size() == 6 * (12 * 8 + 7 * 5),
		"Six closed, veined sepals retain their expected geometry budget")
	_check(not colors.is_empty() and absf(colors[0].a - 0.5) < 0.02,
		"Petals carry the botanical shader's opaque colour marker")
	var valid := true
	for mesh in [calyx, petal, fruit, assets.green, assets.heart]:
		var arrays: Array = (mesh as ArrayMesh).surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		for i in vertices.size():
			if not vertices[i].is_finite() or not normals[i].is_finite():
				valid = false
				break
	_check(valid, "All strawberry surfaces have finite positions and normals")
	var seeds: MultiMesh = assets.achenes
	var layout: Array[Vector2] = SKIN._layout()
	valid = seeds.instance_count == SKIN.SEED_COUNT
	for i in layout.size():
		# The dummy video driver returns IDENTITY for every MultiMesh instance.
		var seed := SKIN._achene_transform(layout, i)
		if DisplayServer.get_name() != "headless":
			valid = valid and seeds.get_instance_transform(i).is_equal_approx(seed)
		var pocket := SKIN._berry_base(layout[i].x, layout[i].y, layout, true)
		valid = valid and absf(seed.origin.distance_to(pocket) - 0.0008) < 0.0002
		valid = valid and absf(seed.basis.get_scale().z - 0.0045) < 0.0001
	_check(valid, "All 96 achenes sit just inside their original dimple centres")
	var blossom: Node3D = plant._bloom.root
	var crown: Node3D = plant._canopy
	var expected: Vector3 = crown.transform * (blossom.transform * Vector3(0, 0.027, 0))
	_check(plant.bloom_point().distance_to(expected) < 0.0001,
		"The blossom contact follows its moving crown")
	_check(plant.bloom_point().distance_to(plant.berry_point()) > 0.3,
		"The blossom and hanging fruit retain distinct contact sites")
	plant.free()
	quit(1 if failures else 0)
