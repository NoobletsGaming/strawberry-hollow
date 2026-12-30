extends "res://tests/sandboxed_test.gd"
## Geometry, actor marks, visit changes and rendering budget for the Reach verge.

const VERGE := preload("res://features/hollow/glen/land/living_verge.gd")
const MAP := preload("res://features/hollow/glen/land/reach_map.gd")
const WOOD := preload("res://features/hollow/glen/land/woodland_clearing.gd")
const GROUND := preload("res://features/hollow/glen/land/ground.gd")

var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL: " + label)

func _xz(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)

func _rigid(p: Transform3D) -> bool:
	return p.origin.is_finite() and p.basis.x.is_finite() and p.basis.y.is_finite() and \
		p.basis.z.is_finite() and absf(p.basis.determinant() - 1.0) < 0.001

func _triangles(mesh: Mesh) -> int:
	var total := 0
	for i in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(i)
		var indices: Variant = arrays[Mesh.ARRAY_INDEX]
		total += (indices.size() if indices != null and indices.size() > 0 else arrays[Mesh.ARRAY_VERTEX].size()) / 3
	return total

func _run() -> void:
	_check(VERGE.TREE in MAP.TREES, "the favourite tree is an existing Reach tree")
	var greet := VERGE.greet_pose()
	var dig := VERGE.dig_pose()
	var cache := VERGE.cache_pose()
	for pose: Transform3D in [greet, dig, cache]:
		_check(_rigid(pose), "finite rigid actor frame")
		_check(MAP.contains(pose.origin, true, false, false), "actor frame is on the west bank")
		_check(_xz(pose.origin).distance_to(VERGE.TREE) >= 2.38, "actor frame clears the tree")
	var toward := (_xz(cache.origin) - _xz(dig.origin)).normalized()
	_check(Vector2(dig.basis.z.x, dig.basis.z.z).dot(toward) > 0.999, "dig faces the cache")
	_check(_xz(cache.origin).distance_to(_xz(dig.origin)) < 0.4, "cache is within reach")
	_check(_xz(cache.origin).distance_to(VERGE.TREE) > 2.5, "cache sits beyond the trunk")
	_check(VERGE.hollows().size() == 3, "three stable damp hollows")
	var trail := VERGE.trail()
	_check(trail.size() >= 5 and trail[-1].is_equal_approx(greet.origin), "trail reaches the greeting mark")
	var min_tree := INF
	var min_wrack := INF
	for i in trail.size() - 1:
		var a := trail[i]
		var b := trail[i + 1]
		var steps := maxi(1, ceili(_xz(a).distance_to(_xz(b)) / 0.04))
		for j in steps + 1:
			var p := a.lerp(b, float(j) / steps)
			_check(MAP.contains(p, true, false, false), "verge remains on the west bank")
			for tree: Vector2 in MAP.OLD_TREES + MAP.TREES:
				min_tree = minf(min_tree, _xz(p).distance_to(tree))
			min_wrack = minf(min_wrack, _xz(p).distance_to(Vector2(76.0, -40.0)))
	_check(min_tree >= 2.38, "trail clears tree colliders and the walking capsule")
	_check(min_wrack > 1.25, "trail skirts the stormfall bed")
	for p: Vector2 in VERGE.CLOVERS:
		_check(p.distance_to(Vector2(76.0, -40.0)) > 1.4, "clover clears the stormfall bed")
		_check(p.distance_to(VERGE.CACHE) > 0.7, "clover leaves the cache clear")
	var verge := VERGE.new()
	root.add_child(verge)
	verge.set_season(2)
	verge.set_visit(1)
	verge.setup()
	_check(WOOD.X_TILES[1] == 72.0 and WOOD.X_TILES[2] == 80.0 and
		WOOD.Z_TILES[1] == -48.0 and WOOD.Z_TILES[2] == -25.0, "ground tile seams match")
	# At a sampled terrain vertex, the overlay uses the same height.
	for x_range: Vector2 in [Vector2(65.4, 72.0), Vector2(72.0, 80.0), Vector2(80.0, 87.0)]:
		var nx := ceili((x_range.y - x_range.x) / 0.42)
		var nz := ceili(23.0 / 0.42)
		for i in 4:
			var p := Vector2(lerpf(x_range.x, x_range.y, float(i) / nx),
				lerpf(-48.0, -25.0, float(i + 12) / nz))
			_check(absf(verge._ground_sample(p).x - MAP.turf_height(p)) < 0.001,
				"soil uses the rendered ground samples")
	for z: float in [-43.2, -40.0, -38.0]:
		_check(absf(verge._ground_sample(Vector2(72.0 - 0.0001, z)).x -
			verge._ground_sample(Vector2(72.0 + 0.0001, z)).x) < 0.01, "soil is continuous at the tile seam")
	var earth := verge.find_child("DarkEarth", true, false) as MeshInstance3D
	var prints := verge.find_child("PairedPrints", true, false) as MeshInstance3D
	_check(earth != null and prints != null, "soil and prints are mounted")
	if earth != null and prints != null:
		var soil_mat := earth.mesh.surface_get_material(0) as ShaderMaterial
		_check(soil_mat != null and soil_mat.get_shader_parameter("season_tint") == GROUND.SEASONS[2],
			"soil matches the selected season")
		for item: MeshInstance3D in [earth, prints]:
			var verts: PackedVector3Array = item.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			for i in range(0, verts.size(), 47):
				var v := verts[i]
				var h: float = verge._ground_sample(Vector2(v.x, v.z)).x
				_check(v.y - h >= -0.04 and v.y - h <= 0.009, "soil is embedded without a raised rim")
	var count := verge.get_child_count()
	verge.setup()
	_check(verge.get_child_count() == count, "setup is idempotent")
	_check(verge._green.visible and not verge._prints.visible, "second visit has clover without prints")
	# The dummy renderer does not retain MultiMesh GPU buffer writes.
	var frame: Transform3D = verge.posed[0]
	verge.set_visit(2)
	_check(verge._green.visible and verge._prints.visible, "third visit reveals paired prints")
	_check(verge.posed[0].is_equal_approx(frame), "same plants on third visit")
	verge.set_hour(13.0)
	_check(not verge.posed[0].is_equal_approx(frame), "clover turns with the hour")
	_check(verge.posed[0].origin == frame.origin,"clover keeps its roots when it turns")
	if DisplayServer.get_name() != "headless":
		_check(verge.posed[0].is_equal_approx(verge._stems.multimesh.get_instance_transform(0)),"stem mirrors the measured tilt")
	verge.set_visit(0)
	_check(not verge._green.visible and not verge._prints.visible, "first visit stays open and damp")
	verge.set_visit(2)
	_check(verge.find_children("*", "CollisionObject3D", true, false).is_empty(), "no new collision")
	_check(verge.find_children("*", "CollisionShape3D", true, false).is_empty(), "no collision shapes")
	_check(not verge.is_processing() and not verge.is_physics_processing(), "no frame work")
	var draws := 0
	var triangles := 0
	for node: Node in verge.find_children("*", "GeometryInstance3D", true, false):
		if node is MeshInstance3D:
			draws += node.mesh.get_surface_count()
			triangles += _triangles(node.mesh)
		elif node is MultiMeshInstance3D:
			draws += node.multimesh.mesh.get_surface_count()
			triangles += _triangles(node.multimesh.mesh) * node.multimesh.instance_count
	_check(draws <= 8, "at most eight batched surfaces")
	_check(triangles <= 18000, "at most eighteen thousand visible triangles")
	verge.free()
	print("Living verge checks ", checks, " with ", failures, " failures, ", draws, " surfaces and ", triangles, " triangles")
	quit(1 if failures else 0)
