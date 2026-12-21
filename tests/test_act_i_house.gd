extends "res://tests/sandboxed_test.gd"
## Physical route and sightline trials for the two house checkpoints.
## All positions are in Godot metres (east, height, south).

const LEVEL := "res://levels/act_i/act_i.tscn"
const RUNNER := "res://features/character/chibi_player.tscn"
const QUIET := preload("res://features/act_opening/quiet_house.gd")
const ROUTE := [
	Vector3(3, -0.45, 5), Vector3(3, -0.45, 3.5),
	Vector3(3, 0, 1.1), Vector3(3, 0, -0.2),
	Vector3(2, 0, -2), Vector3(0, 0, -5.5),
	Vector3(-4.35, 0, -6.20), Vector3(-4.25, 0, -7.15),
	Vector3(-3.7, 0, -7.15),
	Vector3(0.55, 3, -7.15), Vector3(1.7, 3, -6.9),
	Vector3(1.65, 3, -3.9), Vector3(1.65, 3, -3.15),
	Vector3(1.65, 3, -1.6), Vector3(4.2, 3, -1.6), Vector3(4.2, 3, -2)
]
var failures := 0
var level: Node3D
var space: PhysicsDirectSpaceState3D


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, description: String) -> void:
	if ok:
		print("PASS: ", description)
	else:
		failures += 1
		push_error("FAIL: " + description)


func _run() -> void:
	level = (load(LEVEL) as PackedScene).instantiate() as Node3D
	root.add_child(level)
	current_scene = level
	for i in 12:
		await physics_frame
	space = level.get_world_3d().direct_space_state
	var house := level.get_node_or_null("Survey/House")
	_check(house != null, "House is present in the normal Act I scene")
	if house == null:
		quit(1)
		return
	for node_name in ["StairRamp", "EastCasement", "BedroomDoor", "FrontDoor", "Bed", "StrawberryBox"]:
		_check(house.get_node_or_null(node_name) != null, "House anchor " + node_name)
	_check_floor_and_clearance()
	_check_views()
	_check_door_and_window_rays()
	_check_window_sightlines(house as Node3D)
	await _walk()
	print("ACT_I_HOUSE ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	level.queue_free()
	for i in 3:
		await process_frame
	quit(0 if failures == 0 else 1)


func _floor_at(p: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.46, p - Vector3.UP * 0.46)
	query.collision_mask = 1
	return space.intersect_ray(query)


func _check_floor_and_clearance() -> void:
	# A narrow upper-body capsule avoids counting the inclined tread itself
	# as an obstruction. The live runner below checks the full capsule.
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.27
	capsule.height = 0.82
	var samples := 0
	var missing := 0
	var blocked := 0
	for i in range(1, ROUTE.size()):
		var a: Vector3 = ROUTE[i - 1]
		var b: Vector3 = ROUTE[i]
		var count := maxi(1, ceili(a.distance_to(b) / 0.1))
		for j in range(count + 1):
			var p := a.lerp(b, float(j) / count)
			var hit := _floor_at(p)
			samples += 1
			if hit.is_empty():
				missing += 1
				if missing < 5:
					print("HOUSE_FLOOR missing ", p)
			else:
				print("HOUSE_FLOOR ", p.x, ",", p.z, ",", hit.position.y)
			var shape_query := PhysicsShapeQueryParameters3D.new()
			shape_query.shape = capsule
			shape_query.collision_mask = 1
			var floor_y: float = hit.position.y if not hit.is_empty() else p.y
			shape_query.transform = Transform3D(Basis.IDENTITY, Vector3(p.x, floor_y + 0.77, p.z))
			var overlaps := space.intersect_shape(shape_query, 1)
			if not overlaps.is_empty():
				blocked += 1
				if blocked < 5:
					print("HOUSE_CLEARANCE blocked ", p, " collider=", overlaps[0].collider.get_path())
	_check(missing == 0, "Route floor support %d samples, %d missing" % [samples, missing])
	_check(blocked == 0, "Upper-body clearance %d blocked samples" % blocked)


func _check_views() -> void:
	var camera := Camera3D.new()
	level.add_child(camera)
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(40.0)) / 1.5))
	var photo := level.get_node("Survey/House/PhotoCameraMark") as Node3D
	var photo_ground := PhysicsRayQueryParameters3D.create(Vector3(0, 2, 8.5), Vector3(0, -2, 8.5))
	photo_ground.collision_mask = 1
	var ground_hit := space.intersect_ray(photo_ground)
	print("HOUSE_PHOTO ground=", ground_hit.get("position"), " mark=", photo.global_position)
	_check(not ground_hit.is_empty() and absf(photo.global_position.y - float(ground_hit.position.y) - 1.1) < 0.05,
		"Photo lens is 1.1 m above measured ground")
	camera.look_at_from_position(photo.global_position, photo.global_position + Vector3(0, tan(deg_to_rad(15)), -1), Vector3.UP)
	# Check angular framing in the prescribed 3:2 photograph.
	for p: Vector3 in [Vector3(3, 4.45, 0), Vector3(3, 1.1, 0), Vector3(-3.8, 5.95, 2.9)]:
		_check(_in_frame(camera, p, 80.0, 1.5), "Photo frame contains %s" % p)
	var window := level.get_node_or_null("WindowReview") as Camera3D
	_check(window != null, "East window review camera exists")
	if window != null:
		_check(window.global_position.distance_to(Vector3(4.2, 4.25, -2)) < 0.01, "Window eye on survey mark")
		var forward := -window.global_basis.z
		_check(forward.dot(Vector3(cos(deg_to_rad(3)), 0, sin(deg_to_rad(3)))) > 0.999, "Window faces 3 degrees south of east")
		_check(_in_frame(window, Vector3(5, 4.45, -2), 56, 1.5), "East opening is framed")
	camera.queue_free()


func _check_door_and_window_rays() -> void:
	# The study leaf must physically stop a player crossing its centre.
	var door := PhysicsRayQueryParameters3D.create(Vector3(3.575, 4.1, -4.6), Vector3(3.575, 4.1, -5.1))
	door.collision_mask = 1
	var hit := space.intersect_ray(door)
	_check(not hit.is_empty() and "House/Rooms" in str(hit.collider.get_path()),
		"Closed study door blocks the passage")
	var sight := PhysicsRayQueryParameters3D.create(Vector3(4.2, 4.25, -2),
		Vector3(5.5, 4.25, -2 + 1.3 * tan(deg_to_rad(3))))
	sight.collision_mask = 1
	_check(space.intersect_ray(sight).is_empty(), "Window eye ray clears the opening")


func _check_window_sightlines(house: Node3D) -> void:
	var eye := Vector3(4.2, 4.25, -2)
	var leaves: Array[Node3D] = []
	for path in ["EastCasement/LeafSouth", "EastCasement/LeafNorth", "EastCurtain", "SouthCurtain"]:
		var node := house.get_node_or_null(path) as Node3D
		_check(node != null, "Moving house part exists: " + path)
		if node == null:
			return
		leaves.append(node)
	var meshes := house.find_children("*", "MeshInstance3D", true, false)
	var triangle_meshes := {}
	# Sample the goal span and crown, plus the guide. Collision rays alone miss
	# the visual-only siding, trim, glazing and cloth.
	var targets: Array[Vector3] = []
	for height in [0.3, 1.2, 2.35]:
		for z in [-20.0, -17.0, -14.0]:
			targets.append(Vector3(68, height, z))
	for height in [3.4, 4.5, 6.1]:
		for z in [6.4, 7.8, 9.2]:
			targets.append(Vector3(69, height, z))
	targets.append(Vector3(65, 1.35, 5))
	# Test the actual quiet-room animation at both extremes of the breeze.
	var quiet := QUIET.new()
	level.add_child(quiet)
	quiet.setup(level)
	var rest: Array[Transform3D] = []
	for node in leaves:
		rest.append(node.transform)
	for delta in [0.0, PI / (2.0 * 1.3), PI / 1.3]:
		quiet.advance(delta, true, eye, false)
		if delta > 0:
			for i in leaves.size():
				_check(not leaves[i].transform.is_equal_approx(rest[i]), "Breeze moves " + str(leaves[i].name))
		var blocked := ""
		for target in targets:
			var hit := _mesh_hit(meshes, triangle_meshes, eye, target)
			if not hit.is_empty():
				blocked = "%s toward %s" % [hit, target]
				break
		_check(blocked.is_empty(), "Open window sightlines clear at breeze step %s: %s" % [delta, blocked])
	quiet.reset()
	for i in leaves.size():
		_check(leaves[i].transform.is_equal_approx(rest[i]), "Reset restores " + str(leaves[i].name))
	quiet.queue_free()
	# Close each leaf independently. Its glazing must intersect a ray through
	# the middle of that half of the opening, and its hinge must stay fixed.
	for i in 2:
		var leaf := leaves[i]
		var hinge := Vector3(5, 3.7, -1.4 if i == 0 else -2.6)
		var rotation := Basis(Vector3.UP, deg_to_rad(110.0 if i == 0 else -110.0))
		leaf.transform = Transform3D(rotation, hinge - rotation * hinge) * rest[i]
		var z := -1.7 if i == 0 else -2.3
		var through := eye + (Vector3(5, 4.25, z) - eye) * 1.5
		var leaf_meshes := leaf.find_children("*", "MeshInstance3D", true, false)
		_check(not _mesh_hit(leaf_meshes, triangle_meshes, eye, through).is_empty(), "Closed leaf covers its half: " + str(leaf.name))
		leaf.transform = rest[i]


func _mesh_hit(meshes: Array[Node], triangle_meshes: Dictionary, start: Vector3, end: Vector3) -> String:
	for node in meshes:
		var instance := node as MeshInstance3D
		if instance == null or instance.mesh == null or not instance.is_visible_in_tree():
			continue
		var inverse := instance.global_transform.affine_inverse()
		var a := inverse * start
		var b := inverse * end
		if instance.mesh.get_aabb().grow(0.0001).intersects_segment(a, b) == null:
			continue
		if not triangle_meshes.has(instance.mesh):
			triangle_meshes[instance.mesh] = instance.mesh.generate_triangle_mesh()
		var triangles: TriangleMesh = triangle_meshes[instance.mesh]
		if triangles != null and not triangles.intersect_segment(a, b).is_empty():
			return str(instance.get_path())
	return ""

func _in_frame(camera: Camera3D, p: Vector3, horizontal_fov: float, aspect: float) -> bool:
	var local := camera.global_transform.affine_inverse() * p
	var tan_half := tan(deg_to_rad(horizontal_fov * 0.5))
	return local.z < 0 and absf(local.x / local.z) < tan_half and absf(local.y / local.z) < tan_half / aspect


func _walk() -> void:
	var runner := (load(RUNNER) as PackedScene).instantiate() as ChibiPlayer
	level.add_child(runner)
	runner.chibi.global_position = ROUTE[0] + Vector3.UP * 0.05
	runner.orient_camera_to(Transform3D.IDENTITY)
	for i in 12:
		await physics_frame
	Engine.physics_ticks_per_second = 360
	Engine.max_physics_steps_per_frame = 16
	Engine.time_scale = 6.0
	var travel: Array = ROUTE.duplicate()
	for i in range(ROUTE.size() - 2, -1, -1):
		travel.append(ROUTE[i])
	var next := 1
	var ticks := 0
	var stair_grounded := 0
	var progress_mark := runner.chibi.global_position
	var mark_tick := 0
	while next < travel.size() and ticks < 12000:
		var p := runner.chibi.global_position
		var target: Vector3 = travel[next]
		var delta := Vector2(target.x - p.x, target.z - p.z)
		var prev: Vector3 = travel[next - 1]
		var from_xz := Vector2(prev.x, prev.z)
		var to_xz := Vector2(target.x, target.z)
		var here := Vector2(p.x, p.z)
		var segment := to_xz - from_xz
		var t := clampf((here - from_xz).dot(segment) / maxf(segment.length_squared(), 0.00001), 0, 1)
		var expected_y := lerpf(prev.y, target.y, t)
		if absf(p.y - expected_y) > 0.65:
			_check(false, "Runner lost floor at %s near waypoint %s" % [p, target])
			break
		if delta.length() < 0.20:
			next += 1
			continue
		var speed := runner.chibi.jog_speed
		runner.set_touch_move(Vector2(delta.normalized().x, delta.normalized().y) * minf(1.0, 0.9 / speed))
		await physics_frame
		ticks += 1
		if ticks - mark_tick >= 180:
			if runner.chibi.global_position.distance_to(progress_mark) < 0.03:
				_check(false, "Runner stalled at %s on waypoint %s" % [runner.chibi.global_position, target])
				break
			progress_mark = runner.chibi.global_position
			mark_tick = ticks
		if p.y > 0.2 and p.y < 2.8 and runner.chibi.is_on_floor():
			stair_grounded += 1
	runner.set_touch_move(Vector2.ZERO)
	_check(next == travel.size(), "Runner reaches window and returns by walking, next=%d at %s ticks=%d" % [next, runner.chibi.global_position, ticks])
	_check(stair_grounded > 10, "Stair traversal has grounded frames (%d)" % stair_grounded)
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60
	Engine.max_physics_steps_per_frame = 8
