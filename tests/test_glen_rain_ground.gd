extends "res://tests/sandboxed_test.gd"
## Check the new walk, its ground and its physical edge before mounting play.

const MAP := preload("res://features/hollow/glen/land/reach_map.gd")
const LAND := preload("res://features/hollow/glen/land/woodland_clearing.gd")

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

func _hit(faces: PackedVector3Array, a: Vector3, b: Vector3) -> Variant:
	for i in range(0, faces.size(), 3):
		var at: Variant = Geometry3D.segment_intersects_triangle(a, b, faces[i], faces[i+1], faces[i+2])
		if at != null:
			return at
	return null

func _path(path: Array) -> void:
	for i in path.size() - 1:
		var a: Vector2 = path[i]
		var b: Vector2 = path[i+1]
		var last := MAP.floor_y(a)
		var n := maxi(1, ceili(a.distance_to(b) / 0.10))
		for j in n + 1:
			var p := a.lerp(b, float(j) / n)
			var at := MAP.position_on(p)
			_check(MAP.contains(at, true, false, false), "Rain path is walkable with both bridges closed")
			_check(MAP.trail_distance(p) < 0.01, "Rain path follows its worn centre")
			if j > 0:
				_check(absf(MAP.floor_y(p) - last) < 0.050, "Rain path has a gentle grade")
			last = MAP.floor_y(p)

func _run() -> void:
	_check(is_equal_approx(MAP.RAIN_X_MAX, 112.7), "Eastern limit is public")
	for path: Array in [MAP.RAIN_NORTH, MAP.RAIN_SOUTH, MAP.RAIN_BYPASS]:
		_path(path)
	for x: float in [105.5, 106.5, 108.0, 109.5, 110.5]:
		for z: float in [-42.0, -39.5, -37.0, -34.5, -32.0]:
			var p := Vector2(x, z)
			_check(absf(MAP.floor_y(p) - 8.20) < 0.001, "Work surface stays level")
			_check(absf(MAP.turf_height(p) - MAP.floor_y(p)) < 0.008, "Turf and floor meet")
	for view: Vector2 in MAP.RAIN_VIEWS:
		_check(MAP.contains(MAP.position_on(view), true, false, false), "View is reachable on foot")
	_check(not MAP.contains(Vector3(MAP.RAIN_TREE.x, 8.2, MAP.RAIN_TREE.y), true, true, true), "Tree remains solid")
	_check(MAP.contains(Vector3(112.69, 8.2, -37.0), true, false, false), "Inside eastern edge")
	_check(not MAP.contains(Vector3(112.71, 8.2, -37.0), true, true, true), "Outside eastern edge")
	_check(not MAP.contains(Vector3(100.0, 8.2, -26.9), true, true, true), "Outside southern edge")
	_check(not MAP.contains(Vector3(100.0, 8.2, -47.1), true, true, true), "Outside northern edge")
	_check(MAP.contains(Vector3(97.49, 8.2, -26.5), true, true, true), "Old edge retained")
	_check(not MAP.contains(Vector3(97.51, 8.2, -26.5), true, true, true), "Old edge closes outside new seam")
	for p: Vector2 in [MAP.RAIN_TREE, Vector2(113.4, -37.0), Vector2(108.0, -26.0), Vector2(108.0, -48.0)]:
		var safe := MAP.safe_point(Vector3(p.x, 8.2, p.y), true, false, false)
		_check(safe.is_finite() and MAP.contains(safe, true, false, false), "Recovery stays inside the walk")
		_check(_xz(safe).distance_to(MAP.RAIN_TREE) >= 1.85, "Recovery clears the tree")
	var land := LAND.new()
	root.add_child(land)
	land._walk_collision()
	var ground := land.get_node("ReachGround") as StaticBody3D
	var floor_shape := (ground.get_child(0) as CollisionShape3D).shape as ConcavePolygonShape3D
	var wall_shape := (ground.get_child(1) as CollisionShape3D).shape as ConcavePolygonShape3D
	_check(floor_shape != null and wall_shape != null, "Floor and perimeter have physical shapes")
	if floor_shape and wall_shape:
		var floor_faces := floor_shape.get_faces()
		var walls := wall_shape.get_faces()
		for p: Vector2 in [Vector2(97.5, -33.4), Vector2(97.5, -41.4), MAP.RAIN_VIEWS[0],
				MAP.RAIN_VIEWS[1], Vector2(111.15, -37.0)]:
			var hit: Variant = _hit(floor_faces, Vector3(p.x, 15.0, p.y), Vector3(p.x, 0.0, p.y))
			_check(hit != null, "Physical floor covers the extension")
			if hit != null:
				_check(absf((hit as Vector3).y - MAP.floor_y(p)) < 0.06, "Physical floor follows the map")
		for z: float in [-33.4, -41.4]:
			var h := MAP.floor_y(Vector2(97.5, z)) + 1.0
			_check(_hit(walls, Vector3(97.2, h, z), Vector3(97.8, h, z)) == null, "Old wall opens onto each approach")
		var y := MAP.floor_y(Vector2(112.7, -37.0)) + 1.0
		_check(_hit(walls, Vector3(112.4, y, -37.0), Vector3(113.0, y, -37.0)) != null, "Eastern wall contains the walk")
	land.free()
	print("Rain ground checks ", checks, " failures ", failures)
	quit(1 if failures else 0)
