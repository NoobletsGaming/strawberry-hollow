extends SceneTree

const WALL_GEOMETRY = preload("res://features/runner/climbing/wall_climb_geometry.gd")

var _failures: int = 0


func _initialize() -> void:
	var test_root := Node3D.new()
	test_root.name = "WallClimbGeometryTestRoot"
	root.add_child(test_root)

	var wall := Node3D.new()
	wall.name = "GroupedWall"
	wall.add_to_group("climbable_wall")
	test_root.add_child(wall)
	_add_box(wall, Vector3(0.0, 1.0, 0.0), Vector3(2.0, 2.0, 0.2))

	var runner := CharacterBody3D.new()
	runner.name = "GeometryProbe"
	runner.collision_layer = 2
	runner.collision_mask = 1
	runner.position = Vector3(0.0, 0.1, 1.2)
	test_root.add_child(runner)
	await physics_frame
	await process_frame

	var face: Dictionary = WALL_GEOMETRY.find_face(runner, Vector3.FORWARD, 2.0)
	_check(not face.is_empty(), "find_face detects the nearest visible grouped wall")
	if not face.is_empty():
		_check(face["wall"] == wall, "face reports the nearest grouped ancestor")
		_check((face["normal"] as Vector3).is_equal_approx(Vector3.BACK), "face normal points outward toward the runner")
		_check((face["right"] as Vector3).is_equal_approx(Vector3.RIGHT), "face right follows the wall plane")

	var contacts: Array[Dictionary] = WALL_GEOMETRY.find_contacts(runner, face, Vector3(0.0, 2.0, 0.1), 0.20)
	_check(not contacts.is_empty(), "find_contacts discovers a broad upward support cap")
	if not contacts.is_empty():
		var support: Dictionary = contacts[0]
		_check(absf((support["point"] as Vector3).y - 2.0) < 0.015, "contact point is on the actual top support")
		_check((support["top_normal"] as Vector3).dot(Vector3.UP) > 0.99, "contact reports the upward top normal")
		_check(support["collider"] is StaticBody3D, "contact returns its static collision body")
		_check((support["local_point"] as Vector3).distance_to(wall.to_local(support["point"])) < 0.001, "contact includes a root-local support point")

	var smooth_only: Dictionary = {"wall": wall, "point": Vector3(0.0, 0.9, 0.1), "normal": Vector3.BACK, "right": Vector3.RIGHT, "up": Vector3.UP}
	var smooth_contacts: Array[Dictionary] = WALL_GEOMETRY.find_contacts(runner, smooth_only, Vector3(0.0, 0.9, 0.1), 0.16)
	_check(smooth_contacts.is_empty(), "a distant wall cap is not reported as a nearby grip")

	var blocker := _add_box(test_root, Vector3(0.0, 1.0, 0.58), Vector3(2.0, 2.0, 0.16))
	await physics_frame
	var blocked_face: Dictionary = WALL_GEOMETRY.find_face(runner, Vector3.FORWARD, 2.0)
	_check(blocked_face.is_empty(), "an unmarked world collider blocks the grouped wall behind it")
	blocker.queue_free()
	await physics_frame

	# Keep this geometry regression independent of a level asset. The authored
	# fixture exercises the generic collision contract used by climbable walls.
	var lip_specs: Array[Dictionary] = [
		{"name": "StartLip", "center": Vector3(-0.65, 0.36, 0.10), "size": Vector3(0.90, 0.12, 0.18), "grip": Vector3(-0.65, 0.42, 0.165)},
		{"name": "OffsetLip", "center": Vector3(0.18, 0.74, 0.16), "size": Vector3(0.72, 0.18, 0.24), "grip": Vector3(0.18, 0.83, 0.255)},
		{"name": "WideLip", "center": Vector3(0.55, 1.15, 0.08), "size": Vector3(1.15, 0.10, 0.14), "grip": Vector3(0.55, 1.20, 0.125)},
		{"name": "BroadTop", "center": Vector3(0.0, 1.80, -0.24), "size": Vector3(3.6, 0.16, 0.58), "grip": Vector3(0.0, 1.88, 0.025)},
	]
	var authored_wall := _make_lip_fixture(test_root, lip_specs)
	authored_wall.position.x = 5.0
	runner.position = Vector3(5.0, 0.1, 1.2)
	await physics_frame
	var authored_face: Dictionary = WALL_GEOMETRY.find_face(runner, Vector3.FORWARD, 2.0)
	_check(not authored_face.is_empty(), "test-authored climbing wall has a visible climb face")
	for lip_spec: Dictionary in lip_specs:
		var grip_center: Vector3 = authored_wall.to_global(lip_spec["grip"])
		var lip_contacts: Array[Dictionary] = WALL_GEOMETRY.find_contacts(runner, authored_face, grip_center, 0.20)
		var found_level := false
		for lip_contact in lip_contacts:
			var local_contact: Vector3 = authored_wall.to_local(lip_contact["point"])
			if absf(local_contact.x - lip_spec["grip"].x) <= 0.20 and absf(local_contact.y - lip_spec["grip"].y) <= 0.02:
				found_level = true
				_check(absf(local_contact.z - lip_spec["grip"].z) <= 0.015,
					"%s support stays near its front edge" % lip_spec["name"])
				break
		_check(found_level, "test-authored wall exposes support at %s" % lip_spec["name"])

	var start_lip := authored_wall.get_node("StartLip") as StaticBody3D
	start_lip.position += Vector3(-0.34, 0.22, 0.04)
	await physics_frame
	await physics_frame
	var moved_center := authored_wall.to_global(Vector3(-0.99, 0.64, 0.205))
	var rearranged := WALL_GEOMETRY.find_contacts(runner, authored_face, moved_center, 0.18)
	var follows_masonry := rearranged.any(func(contact: Dictionary) -> bool:
		return contact["collider"] == start_lip and absf((contact["point"] as Vector3).y - moved_center.y) < 0.015
	)
	var original_center := authored_wall.to_global(lip_specs[0]["grip"])
	var original := WALL_GEOMETRY.find_contacts(runner, authored_face, original_center, 0.12)
	var has_old_grip := original.any(func(contact: Dictionary) -> bool:
		return contact["collider"] == start_lip and absf((contact["point"] as Vector3).y - original_center.y) < 0.015
	)
	_check(follows_masonry and not has_old_grip, "Grip detection follows a rearranged lip")

	if _failures == 0:
		print("PASS: wall climb geometry checks")
	else:
		push_error("%d wall climb geometry check(s) failed" % _failures)
	test_root.queue_free()
	quit(_failures)


func _add_box(parent: Node3D, position: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = position
	body.collision_layer = 1
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	parent.add_child(body)
	return body


func _make_lip_fixture(parent: Node3D, lip_data: Array[Dictionary]) -> Node3D:
	var wall := Node3D.new()
	wall.name = "TestAuthoredLipFixture"
	wall.add_to_group("climbable_wall")
	parent.add_child(wall)
	_add_box(wall, Vector3(0.0, 0.85, -0.16), Vector3(3.0, 1.7, 0.28))
	for lip: Dictionary in lip_data:
		var body := _add_box(wall, lip["center"], lip["size"])
		body.name = lip["name"]
	return wall


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: %s" % message)
	else:
		_failures += 1
		push_error("FAIL: %s" % message)
