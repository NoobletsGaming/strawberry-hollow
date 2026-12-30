extends "res://tests/sandboxed_test.gd"
## Detail and silhouette checks for the two swept Rainwater roots.
## Run alongside test_glen_root_arch, which checks triangle clearance.

const ARCH := preload("res://features/hollow/glen/rain/root_arch.gd")

var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures < 15:
			push_error("FAIL: " + label)

func _run() -> void:
	var arch := ARCH.new()
	root.add_child(arch)
	arch.setup()
	var triangles := 0
	for side: int in [ARCH.LEFT, ARCH.RIGHT]:
		for i in 33:
			var t := float(i)/32.0
			var centre := ARCH.root_point(side, t)
			_check(ARCH.root_surface(side, t, 0.0).distance_to(ARCH.root_surface(side, t, TAU)) < 0.00001,
				"Bark closes at the angular seam")
			for j in 24:
				var p := ARCH.root_surface(side, t, TAU*float(j)/24.0)
				var r := p.distance_to(centre)/ARCH.root_radius(t)
				_check(p.is_finite() and r > 0.72 and r < 1.17, "Folded bark stays close to the root")
		var item := arch.get_node("WestRoot" if side < 0 else "EastRoot") as MeshInstance3D
		var arrays := item.mesh.surface_get_arrays(0)
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var kinds: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
		var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var coords: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var clearance := INF
		var min_drop := INF
		var tie_at := Vector3.ZERO
		var ends := 0
		for k in kinds.size():
			if absf(kinds[k].x-5.0) > 0.02:
				continue
			var pos := positions[k]
			var x := absf(pos.x - ARCH.arch_centre(side).x)
			clearance = minf(clearance,x-ARCH.CLEAR_HALF_WIDTH)
			if coords[k].y < .0001:
				tie_at = pos
			elif coords[k].y > .999:
				ends += 1
				min_drop = minf(min_drop,tie_at.y-pos.y)
		_check(ends>20 and min_drop>.057,"Both loose ends hang below the knot even in a breeze")
		_check(clearance>.003,"Cloth and thread clear of every paper height")
		print("Root ",side," tie drop ",min_drop," extra side gap ",clearance)
		var gills := 0
		for kind: Vector2 in kinds:
			if absf(kind.x-7.4) < 0.02:
				gills += 1
		_check(gills >= 80, "The layered shelves have gill surfaces")
		triangles += int(indices.size()/3.0)
	_check(triangles < 30000, "Both roots fit the existing triangle budget")
	_check(arch.find_children("*", "CollisionObject3D", true, false).is_empty(), "Detail adds no collision")
	arch.free()
	print("Rain arch detail checks ", checks, " failures ", failures, " triangles ", triangles)
	quit(1 if failures else 0)
