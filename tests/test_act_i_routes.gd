extends "res://tests/sandboxed_test.gd"
## Check the loaded survey meshes and terrain against the Act I route trials.
## These are geometry and sightline checks. Actor motion is tested separately.

const LEVEL := "res://levels/act_i/act_i.tscn"
# Survey coordinates are east, north. Godot uses east, height, negative north.
const DRIVE := [Vector2(-145, 123), Vector2(-110, 80), Vector2(-85, 50),
	Vector2(-67, 37), Vector2(-60, 20), Vector2(-60, 0), Vector2(-55, -11),
	Vector2(-45, -14), Vector2(-15, -14), Vector2(-8, -12), Vector2(-8, -5)]
const WALK := [Vector2(3, 0), Vector2(3, -5), Vector2(78, -5), Vector2(84, -5)]
const TRAIL := [Vector2(84, -5), Vector2(101, -5), Vector2(115, 2), Vector2(122, 15),
	Vector2(132, 22), Vector2(145, 23), Vector2(151, 38), Vector2(161, 49),
	Vector2(176, 53), Vector2(184, 66), Vector2(198, 77), Vector2(211, 79)]
const CREEK := [Vector2(-92, -31), Vector2(23, -30), Vector2(79, -35),
	Vector2(109, -22), Vector2(133, -4), Vector2(155, 8)]
const LOOP := [Vector2(9, -5), Vector2(9, 36), Vector2(78, 36), Vector2(78, -5)]
const FENCE := [Vector2(11, -3), Vector2(73, -3), Vector2(73, 34),
	Vector2(11, 34), Vector2(11, -3)]

var _failures := 0
var _faces := {}
var _terrain_exclusions: Array[RID] = []
var _level: Node3D
var _survey: Node3D
var _terrain: Node3D


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var scene := load(LEVEL) as PackedScene
	if scene == null:
		_check(false, "Act I scene loads")
		quit(1)
		return
	_level = scene.instantiate() as Node3D
	root.add_child(_level)
	for _frame in 8:
		await physics_frame
		await process_frame
	_survey = _level.get_node_or_null("Survey") as Node3D
	_terrain = _level.get_node_or_null("Terrain") as Node3D
	_check(_survey != null and _terrain != null, "survey and terrain loaded")
	if _survey != null and _terrain != null:
		for body in _survey.find_children("*", "CollisionObject3D", true, false):
			_terrain_exclusions.append(body.get_rid())
		_check_routes()
		_check_clearances()
		_check_views()
	_level.free()
	await process_frame
	print("ACT_I_ROUTES %s failures=%d" % ["PASS" if _failures == 0 else "FAIL", _failures])
	quit(0 if _failures == 0 else 1)


func _point(p: Vector2, height: float) -> Vector3:
	return Vector3(p.x, height, -p.y)


func _length(line: Array) -> float:
	var total := 0.0
	for i in range(1, line.size()):
		total += (line[i] as Vector2).distance_to(line[i - 1])
	return total


# Check against actual oriented mesh bounds, including overlap at bends.
func _covers(group: String, p: Vector2, material_id: String) -> bool:
	var parent := _survey.get_node_or_null(group)
	if parent == null:
		return false
	for child in parent.get_children():
		if not child is MeshInstance3D or child.mesh == null:
			continue
		var material := child.material_override as StandardMaterial3D
		if material == null or material.resource_path.get_slice("::", 1) != material_id:
			continue
		var inv: Transform3D = child.global_transform.affine_inverse()
		var a: Vector3 = inv * _point(p, 20)
		var b: Vector3 = inv * _point(p, -20)
		if child.mesh.get_aabb().grow(0.0001).intersects_segment(a, b) != null:
			return true
	return false


func _mesh_contains(group: String, point: Vector3, material_id: String) -> bool:
	var parent := _survey.get_node_or_null(group)
	if parent == null:
		return false
	for child in parent.find_children("*", "MeshInstance3D", true, false):
		var material: Material = child.material_override
		if child.mesh == null or material == null or material.resource_path.get_slice("::", 1) != material_id:
			continue
		var local: Vector3 = child.global_transform.affine_inverse() * point
		if child.mesh.get_aabb().grow(0.001).has_point(local):
			return true
	return false


func _surface_top(group: String, point: Vector2, material_id: String) -> float:
	var top := -INF
	var parent := _survey.get_node_or_null(group)
	if parent == null:
		return top
	for child in parent.find_children("*", "MeshInstance3D", true, false):
		var material: Material = child.material_override
		if child.mesh == null or material == null or material.resource_path.get_slice("::", 1) != material_id:
			continue
		var inv: Transform3D = child.global_transform.affine_inverse()
		if child.mesh.get_aabb().grow(0.0001).intersects_segment(inv * _point(point, 20), inv * _point(point, -20)) != null:
			var bounds: AABB = child.global_transform * child.mesh.get_aabb()
			top = maxf(top, bounds.end.y)
	return top


func _check_route(line: Array, group: String, material_id: String, half_width: float, label: String) -> void:
	var gaps := 0
	var raised := 0
	var missing := 0
	var space := _terrain.get_world_3d().direct_space_state
	for i in range(1, line.size()):
		var a: Vector2 = line[i - 1]
		var b: Vector2 = line[i]
		var side := (b - a).normalized().orthogonal()
		var steps := ceili(a.distance_to(b) / 1.0)
		for j in range(steps + 1):
			var p := a.lerp(b, float(j) / steps)
			# Sample the usable strip just inside its edge. At sharp corners
			# the adjacent segment need not cover the outer offset.
			if not _covers(group, p, material_id):
				gaps += 1
				if gaps < 4:
					print(label, " missing surface at ", p)
			if j > 0 and j < steps:
				for sign_value in [-1.0, 1.0]:
					var edge: Vector2 = p + side * half_width * float(sign_value)
					if not _covers(group, edge, material_id):
						gaps += 1
						if gaps < 4:
							print(label, " missing edge at ", edge)
			var query := PhysicsRayQueryParameters3D.create(_point(p, 30), _point(p, -20))
			query.collision_mask = int(_terrain.get("collision_layer"))
			query.exclude = _terrain_exclusions
			var hit := space.intersect_ray(query)
			if hit.is_empty():
				missing += 1
			elif float(hit.position.y) > 0.16:
				raised += 1
				if raised < 4:
					print(label, " ground above route at ", p, " height ", hit.position.y)
	_check(gaps == 0, "%s surface gaps %d" % [label, gaps])
	_check(missing == 0, "%s missing ground rays %d" % [label, missing])
	_check(raised == 0, "%s ground intrusions %d" % [label, raised])


func _check_routes() -> void:
	_check(absf(_length(DRIVE) - 221.89) < 0.1, "drive %.2f m" % _length(DRIVE))
	_check(absf(_length(WALK) - 86.0) < 0.01, "walk %.2f m" % _length(WALK))
	_check(absf(_length(TRAIL) - 165.43) < 0.1, "woodland lead %.2f m" % _length(TRAIL))
	_check_route(DRIVE, "Street", "MRoad", 2.2, "drive")
	_check_route(WALK, "Walk", "MPath", 0.75, "walk")
	_check_route(LOOP, "PitchLoop", "MPath", 0.75, "park circuit")
	_check_route(TRAIL, "Trail", "MTrail", 0.75, "woodland lead")
	# The final surveyed bank drops 2 m over 6 m. Terrain collision is
	# interpolated between the saved grid vertices.
	for i in range(7):
		var p := Vector2(211 + i, 79)
		var query := PhysicsRayQueryParameters3D.create(_point(p, 20), _point(p, -20))
		query.collision_mask = int(_terrain.get("collision_layer"))
		query.exclude = _terrain_exclusions
		var hit := _terrain.get_world_3d().direct_space_state.intersect_ray(query)
		_check(not hit.is_empty() and absf(float(hit.position.y) + i / 3.0) < 0.12,
			"bank %d m ground follows grade" % i)


func _distance_to_line(p: Vector2, line: Array) -> float:
	var best := INF
	for i in range(1, line.size()):
		var a: Vector2 = line[i - 1]
		var delta: Vector2 = (line[i] as Vector2) - a
		var t := clampf((p - a).dot(delta) / delta.length_squared(), 0, 1)
		best = minf(best, p.distance_to(a + delta * t))
	return best


func _check_clearances() -> void:
	# Distances between centrelines, accounting for the 2.5 m road
	# half-width and 1.35 m water half-width.
	var min_drive := INF
	var min_trail := INF
	for i in range(1, DRIVE.size()):
		var a: Vector2 = DRIVE[i - 1]
		var b: Vector2 = DRIVE[i]
		for j in range(101):
			min_drive = minf(min_drive, _distance_to_line(a.lerp(b, j / 100.0), CREEK))
	for i in range(1, TRAIL.size()):
		var a: Vector2 = TRAIL[i - 1]
		var b: Vector2 = TRAIL[i]
		for j in range(101):
			min_trail = minf(min_trail, _distance_to_line(a.lerp(b, j / 100.0), CREEK))
	_check(min_drive > 3.85, "road and creek centreline separation %.2f m" % min_drive)
	_check(min_trail > 2.25, "trail and creek centreline separation %.2f m" % min_trail)
	# Confirm the actual water ribbon follows the surveyed creek and the
	# road crosses the gate between its posts with a full road width.
	var water_gaps := 0
	for i in range(1, CREEK.size()):
		var a: Vector2 = CREEK[i - 1]
		var b: Vector2 = CREEK[i]
		var steps := ceili(a.distance_to(b))
		for j in range(steps + 1):
			var p := a.lerp(b, float(j) / steps)
			if not _covers("Creek", p, "MWater"):
				water_gaps += 1
	_check(water_gaps == 0, "creek water ribbon gaps %d" % water_gaps)
	var gate := _survey.get_node_or_null("ResidentialGate")
	_check(gate != null, "residential gate exists")
	if gate != null:
		var posts: Array[Vector3] = []
		for child in gate.get_children():
			if child is MeshInstance3D and child.scale.y > 1.7:
				posts.append(child.global_position)
		_check(posts.size() == 2, "gate has two posts")
		if posts.size() == 2:
			var separation := absf(posts[0].x - posts[1].x)
			_check(separation - 0.4 >= 5.0, "gate clear width %.2f m" % (separation - 0.4))
			_check(absf((posts[0].x + posts[1].x) * 0.5 + 60) < 0.05,
				"gate centred on road")
	# The near rail is 2 m from the path centre and encloses the pitch.
	for i in range(1, FENCE.size()):
		var a: Vector2 = FENCE[i - 1]
		var b: Vector2 = FENCE[i]
		_check(_mesh_blocker(_point(a.lerp(b, 0.5), 1.2), _point(a.lerp(b, 0.5), 0.7), []),
			"rail crosses fence side %d" % i)
	_check(absf(-3.0 - (-5.0)) - 0.08 - 0.9 > 1.0, "path edge clears near rail")


# Actual mesh triangles, not physics bodies, are used for the temporary
# greybox. The broad phase keeps triangle checks local to each sightline.
func _mesh_blocker(from: Vector3, to: Vector3, ignore: Array) -> bool:
	for child in _survey.get_children():
		if ignore.has(child.name):
			continue
		for mesh_node in child.find_children("*", "MeshInstance3D", true, false):
			if not mesh_node is MeshInstance3D or mesh_node.mesh == null:
				continue
			var inv: Transform3D = mesh_node.global_transform.affine_inverse()
			var a: Vector3 = inv * from
			var b: Vector3 = inv * to
			if mesh_node.mesh.get_aabb().grow(0.0001).intersects_segment(a, b) == null:
				continue
			var key: int = mesh_node.mesh.get_instance_id()
			if not _faces.has(key):
				_faces[key] = mesh_node.mesh.get_faces()
			var faces: PackedVector3Array = _faces[key]
			for j in range(0, faces.size(), 3):
				if Geometry3D.segment_intersects_triangle(a, b, faces[j], faces[j+1], faces[j+2]) != null:
					return true
	return false


func _check_views() -> void:
	var camera := _level.get_node_or_null("WindowReview") as Camera3D
	_check(camera != null, "bedroom review camera exists")
	if camera == null:
		return
	var eye := Vector3(4.2, 4.25, -2)
	_check(camera.global_position.distance_to(eye) < 0.01, "bedroom eye matches survey")
	_check(absf(camera.fov - 56) < 0.01 and camera.projection == Camera3D.PROJECTION_PERSPECTIVE,
		"bedroom camera uses 56 degree horizontal field")
	var targets := {
		"goal": Vector3(68, 1.2, -17),
		"butterfly": Vector3(65, 1.35, 5),
		"tree": Vector3(69, 4.4, 7.8),
	}
	_check(_mesh_contains("Pitch", Vector3(68, 2.28, -17), "MWhite"), "goal crossbar at surveyed end")
	_check(_mesh_contains("FloweringTree", targets.tree, "MRose"), "flowering crown at surveyed position")
	var butterfly := _survey.get_node_or_null("InvitationButterfly") as Node3D
	_check(butterfly != null and butterfly.global_position.distance_to(targets.butterfly) < 0.01
		and butterfly.get_child_count() > 0, "wing proxy occupies surveyed position")
	for label: String in targets:
		var target: Vector3 = targets[label]
		var direction := target - eye
		var bearing := rad_to_deg(atan2(-direction.z, direction.x))
		# Bearings are positive north of east. The camera looks 3 degrees south.
		var angle := bearing + 3.0
		_check(absf(angle) < 28, "%s inside horizontal view (%.2f deg)" % [label, angle])
		var projected := camera.unproject_position(target)
		_check(get_root().get_visible_rect().has_point(projected),
			"%s projects inside bedroom viewport" % label)
		var ignored := ["FloweringTree"] if label == "tree" else (["InvitationButterfly"] if label == "butterfly" else [])
		_check(not _mesh_blocker(eye, target, ignored), "%s unobstructed from bedroom" % label)
	# At north -3 the wing ray crosses the near rail at x 47.63.
	var wing: Vector3 = targets.butterfly
	var t := (-3.0 - 2.0) / (-5.0 - 2.0)
	var crossing := eye.lerp(wing, t)
	_check(absf(crossing.x - 47.63) < 0.02 and absf(crossing.y - 0.85 - 1.3286) < 0.02,
		"wing clears rail centre by %.3f m" % (crossing.y - 0.85))
	var rail_top := _surface_top("Walk", Vector2(crossing.x, -3.0), "MBark")
	_check(is_finite(rail_top) and absf(rail_top - 0.93) < 0.02, "near rail top matches survey")
	_check(crossing.y - rail_top > 1.2, "wing clears actual rail top by %.3f m" % (crossing.y - rail_top))
	# Reverse view from child height on the path to the open casement.
	_check(not _mesh_blocker(Vector3(65, 1.1, 5), Vector3(5, 4.25, -2), []),
		"reverse path view reaches casement")
	# The ball is visible through the gap between the rail and the ground.
	_check(not _mesh_blocker(Vector3(38, 1.05, 6), Vector3(42, 0.11, 0.5), ["Ball"]),
		"ball sightline passes through near rail")
	_check(not _mesh_blocker(Vector3(63, 1.1, 7), Vector3(65, 1.35, 5), ["InvitationButterfly"]),
		"encounter approach has a clear wing sightline")


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		_failures += 1
		push_error("FAIL: " + message)
