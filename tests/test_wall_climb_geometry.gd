extends "res://tests/sandboxed_test.gd"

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

	# Adaptive queries discover collision lips without requiring the optional
	# climbable_wall authoring group. Keep the vertical face and top cap separate
	# to exercise the shared collision seam used by untagged course geometry.
	var seam_fixture := Node3D.new()
	seam_fixture.name = "UntaggedSplitLipFixture"
	test_root.add_child(seam_fixture)
	var seam_face := _add_box(seam_fixture, Vector3(20.0, 0.9325, 0.10), Vector3(3.0, 1.865, 0.02))
	var seam_cap := _add_box(seam_fixture, Vector3(20.0, 1.84, 0.005), Vector3(3.0, 0.06, 0.18))
	runner.position = Vector3(20.0, 0.1, 1.2)
	await physics_frame
	await physics_frame
	var adaptive_face: Dictionary = WALL_GEOMETRY.find_adaptive_face(runner, Vector3.FORWARD, 2.0)
	_check(not adaptive_face.is_empty() and adaptive_face["support"] == seam_face,
		"Adaptive discovery finds an untagged collision face")
	_check(adaptive_face.get("wall") == null,
		"Untagged geometry does not need an authored climbable root")
	var adaptive_contacts: Array[Dictionary] = WALL_GEOMETRY.find_adaptive_contacts(
		runner, adaptive_face, Vector3(20.0, 1.87, 0.085), 0.20
	)
	var seam_contact: Dictionary = {}
	for adaptive_contact in adaptive_contacts:
		if adaptive_contact["collider"] == seam_cap:
			seam_contact = adaptive_contact
			break
	_check(not seam_contact.is_empty(),
		"Adaptive discovery accepts a real cap joined to a separate face collider")
	if not seam_contact.is_empty():
		_check(seam_contact.get("face_collider") == seam_face,
			"The lip contact retains the adjacent face collider for revalidation")
		_check((seam_contact["support_local_point"] as Vector3).distance_to(
			seam_cap.to_local(seam_contact["point"])
		) < 0.001, "The untagged lip stores its support-local anchor")
		_check(WALL_GEOMETRY.validate_adaptive_contact(runner, seam_contact),
			"A split-face lip contact validates against current collision")

	# Query each side of an untagged outside corner independently. The caller
	# chooses and sweeps the transition; geometry only supplies both real frames.
	var corner_fixture := Node3D.new()
	corner_fixture.name = "UntaggedCornerFixture"
	test_root.add_child(corner_fixture)
	_add_box(corner_fixture, Vector3(25.0, 0.85, -0.16), Vector3(2.0, 1.7, 0.28))
	_add_box(corner_fixture, Vector3(26.1, 0.85, -0.80), Vector3(0.28, 1.7, 1.5))
	runner.position = Vector3(25.0, 0.1, 1.2)
	await physics_frame
	await physics_frame
	var front_corner_face: Dictionary = WALL_GEOMETRY.find_adaptive_face_from(
		runner, Vector3(25.0, 1.0, 1.0), Vector3.FORWARD, 2.0
	)
	var side_corner_face: Dictionary = WALL_GEOMETRY.find_adaptive_face_from(
		runner, Vector3(27.3, 1.0, -0.80), Vector3.LEFT, 2.0
	)
	var front_corner_contacts: Array[Dictionary] = WALL_GEOMETRY.find_adaptive_contacts(
		runner, front_corner_face, Vector3(25.0, 1.7, 0.0), 0.20
	)
	var side_corner_contacts: Array[Dictionary] = WALL_GEOMETRY.find_adaptive_contacts(
		runner, side_corner_face, Vector3(26.22, 1.7, -0.80), 0.20
	)
	_check(not front_corner_face.is_empty() and not side_corner_face.is_empty()
		and not front_corner_contacts.is_empty() and not side_corner_contacts.is_empty(),
		"Both real faces around an untagged outside corner expose collision contacts")
	if not front_corner_face.is_empty() and not side_corner_face.is_empty():
		_check((front_corner_face["normal"] as Vector3).dot(Vector3.BACK) > 0.98
			and (side_corner_face["normal"] as Vector3).dot(Vector3.RIGHT) > 0.98,
			"Corner queries return support-local approach frames for both faces")

	var shoe_origin := Vector3(25.0, 1.0, 0.13)
	var press := WALL_GEOMETRY.find_wall_press(runner, shoe_origin, Vector3.BACK, 0.21)
	_check(not press.is_empty() and WALL_GEOMETRY.validate_adaptive_contact(runner, press)
		and press["surface_normal"].dot(Vector3.BACK) > 0.99,
		"A shoe press resolves against a real upright patch")
	_check(WALL_GEOMETRY.find_wall_press(runner, shoe_origin, Vector3.BACK, 0.10).is_empty()
		and WALL_GEOMETRY.find_wall_press(runner, shoe_origin + Vector3.UP, Vector3.BACK, 0.21).is_empty(),
		"A distant wall or open space cannot supply a shoe press")
	if not press.is_empty():
		var press_wall := press["collider"] as StaticBody3D
		press_wall.collision_layer = 0
		await physics_frame
		_check(not WALL_GEOMETRY.validate_adaptive_contact(runner, press),
			"Disabling the wall collision releases a pressed shoe")
		press_wall.collision_layer = 1

	# Animatable supports retain a stable local point and surface frame as their
	# world transform translates and rotates.
	var moving_support := AnimatableBody3D.new()
	moving_support.name = "MovingUntaggedLip"
	moving_support.collision_layer = 1
	moving_support.position = Vector3(30.0, 1.75, 0.0)
	test_root.add_child(moving_support)
	var moving_shape := CollisionShape3D.new()
	var moving_box := BoxShape3D.new()
	moving_box.size = Vector3(1.8, 0.14, 0.14)
	moving_shape.shape = moving_box
	moving_support.add_child(moving_shape)
	runner.position = Vector3(30.0, 0.1, 1.2)
	await physics_frame
	await physics_frame
	var moving_face: Dictionary = WALL_GEOMETRY.find_adaptive_face_from(
		runner, Vector3(30.0, 1.75, 1.2), Vector3.FORWARD, 2.0
	)
	var moving_contacts: Array[Dictionary] = WALL_GEOMETRY.find_adaptive_contacts(
		runner, moving_face, Vector3(30.0, 1.82, 0.07), 0.20
	)
	var moving_contact: Dictionary = {}
	for candidate in moving_contacts:
		if candidate["collider"] == moving_support:
			moving_contact = candidate
			break
	_check(not moving_contact.is_empty(), "Adaptive contacts accept an AnimatableBody3D support")
	if not moving_contact.is_empty():
		moving_support.position += Vector3(0.25, 0.10, -0.15)
		moving_support.rotation.y = 0.45
		await physics_frame
		await physics_frame
		var resolved_moving: Dictionary = WALL_GEOMETRY.resolve_adaptive_contact(runner, moving_contact)
		var expected_moving_point: Vector3 = moving_support.to_global(moving_contact["support_local_point"])
		var expected_moving_normal := WALL_GEOMETRY._local_normal_to_world(
			moving_support, moving_contact["support_local_top_normal"]
		)
		var resolved_moving_face: Dictionary = WALL_GEOMETRY.resolve_adaptive_face(runner, moving_face)
		var expected_face_normal := WALL_GEOMETRY._local_normal_to_world(
			moving_support, moving_face["support_local_normal"]
		)
		_check(not resolved_moving.is_empty()
			and (resolved_moving["point"] as Vector3).distance_to(expected_moving_point) < 0.001
			and (resolved_moving["surface_normal"] as Vector3).dot(expected_moving_normal) > 0.999,
			"A moving and rotating support reprojects its local point and orientation")
		_check(not resolved_moving_face.is_empty()
			and (resolved_moving_face["normal"] as Vector3).dot(Vector3(expected_face_normal.x, 0.0, expected_face_normal.z).normalized()) > 0.999,
			"The moving support face frame follows its rotated collision")
		_check(WALL_GEOMETRY.validate_adaptive_contact(runner, moving_contact),
			"A moving AnimatableBody3D contact remains collision-live after rotation")

	# A narrow bar presents a real underside edge that can be wrapped; a broad
	# smooth underside with no nearby edge is not treated as a handhold.
	var underside_bar := _add_box(test_root, Vector3(35.0, 2.30, -5.0), Vector3(1.2, 0.16, 0.16))
	var broad_underside := _add_box(test_root, Vector3(40.0, 2.30, -5.0), Vector3(2.0, 0.16, 2.0))
	await physics_frame
	var bar_contacts: Array[Dictionary] = WALL_GEOMETRY.find_adaptive_underside_contacts(
		runner, Vector3(35.0, 2.22, -5.0), 0.16
	)
	var underside_contact: Dictionary = {}
	for candidate in bar_contacts:
		if candidate["collider"] == underside_bar:
			underside_contact = candidate
			break
	var smooth_underside_contacts: Array[Dictionary] = WALL_GEOMETRY.find_adaptive_underside_contacts(
		runner, Vector3(40.0, 2.22, -5.0), 0.16
	)
	_check(not underside_contact.is_empty(), "A reachable real bar underside exposes a collision contact")
	_check(not smooth_underside_contacts.any(func(contact: Dictionary) -> bool:
		return contact["collider"] == broad_underside
	), "A broad smooth underside without a reachable edge is rejected")
	if not underside_contact.is_empty():
		_check(underside_contact["contact_kind"] == &"underside"
			and WALL_GEOMETRY.validate_adaptive_contact(runner, underside_contact),
			"Underside contact keeps its actual support normal and validates against collision")

	# Requested long ranges are clipped before the first ray can acquire a remote
	# collision surface.
	var bounded_face: Dictionary = WALL_GEOMETRY.find_adaptive_face_from(
		runner, Vector3(20.0, 1.0, 3.0), Vector3.FORWARD, 100.0
	)
	_check(bounded_face.is_empty(), "Adaptive face queries cap their maximum ray reach")

	# Station collision remains owned by beam, pole, rope and trampoline entry.
	var station_face := _add_box(test_root, Vector3(50.0, 1.0, 0.0), Vector3(2.0, 2.0, 0.2))
	station_face.set_meta(&"parkour_top_station", test_root)
	var station_bar := _add_box(test_root, Vector3(55.0, 2.30, -5.0), Vector3(1.2, 0.16, 0.16))
	station_bar.set_meta(&"parkour_top_station", test_root)
	runner.position = Vector3(50.0, 0.1, 1.2)
	await physics_frame
	var ignored_station_face := WALL_GEOMETRY.find_adaptive_face(runner, Vector3.FORWARD, 2.0)
	_check(ignored_station_face.is_empty(), "Adaptive wall discovery leaves dedicated station collision to station entry")
	var ignored_station_underside := WALL_GEOMETRY.find_adaptive_underside_contacts(
		runner, Vector3(55.0, 2.22, -5.0), 0.16
	)
	_check(ignored_station_underside.is_empty(), "Adaptive underside discovery skips station-owned beam and rope collision")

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


func _add_animatable_box(parent: Node3D, position: Vector3, size: Vector3) -> AnimatableBody3D:
	var body := AnimatableBody3D.new()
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
