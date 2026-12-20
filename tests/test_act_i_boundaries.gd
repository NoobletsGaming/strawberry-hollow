extends "res://tests/sandboxed_test.gd"
## Inspect the loaded Act I ground and the placed woodland, in survey metres.

const LEVEL := "res://levels/act_i/act_i.tscn"
const TRAIL := [Vector2(84, -5), Vector2(101, -5), Vector2(115, 2),
	Vector2(122, 15), Vector2(132, 22), Vector2(145, 23), Vector2(151, 38),
	Vector2(161, 49), Vector2(176, 53), Vector2(184, 66), Vector2(198, 77),
	Vector2(211, 79), Vector2(217, 79)]
# Test outward from the route at child height. Endpoints stay inside the
# saved terrain. A screen can be either rising ground or placed foliage.
const OUTWARD := [
	[Vector2(122, 15), Vector2(122, -110)],
	[Vector2(132, 22), Vector2(140, -110)],
	[Vector2(161, 49), Vector2(161, 175)],
	[Vector2(184, 66), Vector2(184, 175)],
	[Vector2(198, 77), Vector2(225, 175)],
	[Vector2(217, 79), Vector2(250, 79)],
]
var _failures := 0
var _terrain_data: Object
var _foliage: Array[Transform3D] = []


func _initialize() -> void:
	call_deferred("_run")


func _point(p: Vector2, h: float) -> Vector3:
	return Vector3(p.x, h, -p.y)


func _height(p: Vector2) -> float:
	return _terrain_data.call("get_height", _point(p, 0))


# The dummy renderer does not return individual instance transforms reliably.
# Read the serialized 3x4 row-major buffer, which is also used by the GPU.
func _instance_transform(buffer: PackedFloat32Array, index: int) -> Transform3D:
	var i := index * 12
	return Transform3D(Basis(
		Vector3(buffer[i], buffer[i + 4], buffer[i + 8]),
		Vector3(buffer[i + 1], buffer[i + 5], buffer[i + 9]),
		Vector3(buffer[i + 2], buffer[i + 6], buffer[i + 10])),
		Vector3(buffer[i + 3], buffer[i + 7], buffer[i + 11]))


func _run() -> void:
	var packed := load(LEVEL) as PackedScene
	_check(packed != null, "Act I loads")
	if packed == null:
		quit(1)
		return
	var level := packed.instantiate() as Node3D
	root.add_child(level)
	for _frame in 8:
		await physics_frame
		await process_frame
	var terrain := level.get_node_or_null("Terrain") as Terrain3D
	var boundaries := level.get_node_or_null("NaturalBoundaries") as Node3D
	_check(terrain != null and boundaries != null, "terrain and natural boundaries loaded")
	if terrain != null and boundaries != null:
		_terrain_data = terrain.get("data")
		_check(_terrain_data != null, "saved terrain data available")
		if _terrain_data != null:
			_collect_foliage(boundaries)
			_check_relief()
			_check_screens()
			_check_trail(boundaries, terrain)
			_check_landing_view(terrain)
			_check_fences(boundaries)
	level.free()
	await process_frame
	print("ACT_I_BOUNDARIES %s failures=%d" % ["PASS" if _failures == 0 else "FAIL", _failures])
	quit(0 if _failures == 0 else 1)


func _collect_foliage(boundaries: Node3D) -> void:
	# Store transforms of the actual unit sphere meshes in world space.
	for group_name: String in ["Canopy", "Understory"]:
		var group := boundaries.get_node_or_null(group_name)
		_check(group != null, group_name + " exists")
		if group == null:
			continue
		for node in group.find_children("*", "MultiMeshInstance3D", true, false):
			var multi: MultiMesh = node.multimesh
			if multi == null or multi.mesh == null:
				continue
			var buffer := multi.buffer
			_check(buffer.size() == multi.instance_count * 12, "foliage buffer contains all transforms")
			if buffer.size() != multi.instance_count * 12:
				continue
			for i in multi.instance_count:
				_foliage.append(node.global_transform * _instance_transform(buffer, i))
	_check(_foliage.size() > 20, "placed foliage volumes %d" % _foliage.size())


func _check_relief() -> void:
	# Sample the outer woodland ground and compare it with the walking line.
	var path_max := -INF
	for p: Vector2 in TRAIL:
		var h := _height(p)
		_check(is_finite(h), "trail ground exists at %s" % p)
		path_max = maxf(path_max, h)
	var low := INF
	var high := -INF
	var missing := 0
	for x in range(110, 251, 10):
		for n in range(-110, 181, 10):
			var h := _height(Vector2(x, n))
			if is_finite(h):
				low = minf(low, h)
				high = maxf(high, h)
			else:
				missing += 1
	_check(missing == 0, "woodland ground samples missing %d" % missing)
	print("Woodland relief %.2f to %.2f m; trail maximum %.2f m" % [low, high, path_max])
	_check(high - low > 8.0, "woodland ground has broad elevation variation")
	_check(high - path_max > 6.0, "outer ground rises above the walking line")


func _screens(a: Vector3, b: Vector3) -> bool:
	# Terrain samples precede the endpoint so the endpoint itself cannot
	# count as a screen. Foliage uses its transformed sphere volume.
	for i in range(10, 98):
		var p := a.lerp(b, i / 100.0)
		var h: float = _terrain_data.call("get_height", p)
		if is_finite(h) and h > p.y + 0.15:
			return true
	for transform: Transform3D in _foliage:
		if absf(transform.basis.determinant()) < 0.00001:
			continue
		var inv := transform.affine_inverse()
		var start := inv * a
		var end := inv * b
		var delta := end - start
		var t := clampf(-start.dot(delta) / delta.length_squared(), 0.0, 1.0)
		# A slightly smaller sphere avoids counting the empty corners of
		# faceted foliage as a reliable visual screen.
		if t > 0.10 and t < 0.98 and (start + delta * t).length() < 0.43:
			return true
	return false


func _check_screens() -> void:
	for trial: Array in OUTWARD:
		var a: Vector2 = trial[0]
		var b: Vector2 = trial[1]
		var eye := _point(a, _height(a) + 1.05)
		# Keep the ray level with the player's eye as it leaves the route.
		var side := (b - a).normalized().orthogonal()
		var screened := 0
		for offset: float in [-4.0, 0.0, 4.0]:
			var edge := _point(b + side * offset, eye.y)
			if _screens(eye, edge):
				screened += 1
		_check(screened >= 2, "child-height outward view screened %s to %s (%d/3 rays)" % [a, b, screened])


func _check_trail(boundaries: Node3D, terrain: Terrain3D) -> void:
	var trunk_group := boundaries.get_node_or_null("Trunks/Stem")
	_check(trunk_group is MultiMeshInstance3D, "trunk instances available")
	if trunk_group == null or not trunk_group is MultiMeshInstance3D:
		return
	var multi: MultiMesh = trunk_group.multimesh
	_check(multi != null and multi.instance_count > 0, "trunk instances populated")
	if multi == null:
		return
	var buffer := multi.buffer
	_check(buffer.size() == multi.instance_count * 12, "trunk buffer contains all transforms")
	if buffer.size() != multi.instance_count * 12:
		return
	var nearest := INF
	for i in multi.instance_count:
		var transform: Transform3D = trunk_group.global_transform * _instance_transform(buffer, i)
		var centre := Vector2(transform.origin.x, -transform.origin.z)
		var radius := maxf(transform.basis.x.length(), transform.basis.z.length()) * 0.5
		for j in range(1, TRAIL.size()):
			var a: Vector2 = TRAIL[j - 1]
			var d: Vector2 = TRAIL[j] - a
			var t := clampf((centre - a).dot(d) / d.length_squared(), 0.0, 1.0)
			nearest = minf(nearest, centre.distance_to(a + d * t) - radius)
	print("Nearest trunk surface to trail centre %.2f m" % nearest)
	_check(nearest > 1.3, "trunk surfaces leave trail and player clearance")
	# Confirm the actual collision bodies leave a player-width strip open.
	var shape := SphereShape3D.new()
	shape.radius = 0.35
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	var space := terrain.get_world_3d().direct_space_state
	var hits := 0
	for j in range(1, TRAIL.size()):
		var a: Vector2 = TRAIL[j - 1]
		var b: Vector2 = TRAIL[j]
		var steps := ceili(a.distance_to(b))
		for k in range(steps + 1):
			var p := a.lerp(b, float(k) / steps)
			query.transform = Transform3D(Basis.IDENTITY, _point(p, _height(p) + 0.8))
			for hit in space.intersect_shape(query, 32):
				var collider: Node = hit.collider
				if collider != null and collider.name == &"TreeCollision":
					hits += 1
	_check(hits == 0, "tree collision does not obstruct trail (%d hits)" % hits)


func _check_landing_view(terrain: Terrain3D) -> void:
	var landing := Vector2(217, 79)
	var ground := _height(landing)
	var eye := ground + 1.05
	var near_rise := 0.0
	var above_ray := 0
	for d in range(1, 13):
		var h := _height(landing + Vector2(d, 0))
		_check(is_finite(h), "landing east ground at %d m" % d)
		if d <= 5:
			near_rise = maxf(near_rise, absf(h - ground))
		# A 15-degree ray is the more restrictive of the 15–20 degree views.
		if h >= eye + d * tan(deg_to_rad(15.0)):
			above_ray += 1
	print("Landing east: near ground change %.2f m, upward ray hits %d" % [near_rise, above_ray])
	_check(near_rise < 0.8, "landing has a near-level foreground")
	_check(above_ray == 0, "landing has no immediate terrain wall in the upward view")
	var space := terrain.get_world_3d().direct_space_state
	for east: float in [218.0, 219.2, 219.6, 220.0]:
		var p := Vector2(east, 79)
		var height := _height(p)
		var query := PhysicsRayQueryParameters3D.create(_point(p, 10), _point(p, -10))
		query.collision_mask = int(terrain.get("collision_layer"))
		var hit := space.intersect_ray(query)
		_check(is_finite(height) and absf(height + 2.0) <= 0.01,
			"Pip seat ground at %.1f m is -2 m (%.3f)" % [east, height])
		_check(not hit.is_empty() and absf(float(hit.position.y) + 2.0) <= 0.01,
			"Pip seat collision at %.1f m is -2 m" % east)


func _check_fences(boundaries: Node3D) -> void:
	var body := boundaries.get_node_or_null("GardenEdge") as StaticBody3D
	_check(body != null, "garden and pitch collision body exists")
	if body == null:
		return
	var space := body.get_world_3d().direct_space_state
	# Test the closed garden gate, the pitch rail and the open gap below it.
	for trial: Array in [
		[Vector3(6.6, _height(Vector2(6.6, 6)) + 0.83, -4.5),
			Vector3(6.6, _height(Vector2(6.6, 6)) + 0.83, -7.5), true, "closed garden gate"],
		[Vector3(42, 0.85, 4), Vector3(42, 0.85, 2), true, "pitch rail"],
		[Vector3(42, 0.3, 4), Vector3(42, 0.3, 2), false, "gap below pitch rail"],
	]:
		var query := PhysicsRayQueryParameters3D.create(trial[0], trial[1])
		var hit := space.intersect_ray(query)
		var hits_fence: bool = not hit.is_empty() and hit.collider == body
		_check(hits_fence == trial[2], "%s collision matches the view" % trial[3])


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		_failures += 1
		push_error("FAIL: " + message)
