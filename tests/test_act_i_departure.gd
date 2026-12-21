extends "res://tests/sandboxed_test.gd"
## Exercise both dressing orders and the brochure across a replay.

const OPENING := preload("res://levels/act_i/opening.tscn")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if ok:
		print("PASS: ", message)
	else:
		failures += 1
		push_error("FAIL: " + message)

# Weld coincident vertices before counting islands because imported meshes can
# split vertices at UV and normal seams. Each stripe is one connected island.
func _component_root(parents: Dictionary, key: Vector3i) -> Vector3i:
	var root_key := key
	while parents[root_key] != root_key:
		root_key = parents[root_key]
	while parents[key] != key:
		var next: Vector3i = parents[key]
		parents[key] = root_key
		key = next
	return root_key

func _stripe_counts(mesh: ArrayMesh) -> Vector2i:
	var parents: Dictionary = {}
	for surface in mesh.get_surface_count():
		if mesh.surface_get_primitive_type(surface) != Mesh.PRIMITIVE_TRIANGLES:
			return Vector2i(-1, -1)
		var arrays := mesh.surface_get_arrays(surface)
		if arrays[Mesh.ARRAY_VERTEX] == null or arrays[Mesh.ARRAY_INDEX] == null:
			return Vector2i(-1, -1)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		if indices.size() % 3 != 0:
			return Vector2i(-1, -1)
		for i in range(0, indices.size(), 3):
			var keys: Array[Vector3i] = []
			for corner in 3:
				var key := Vector3i((vertices[indices[i + corner]] * 100000.0).round())
				if not parents.has(key):
					parents[key] = key
				keys.append(key)
			var first := _component_root(parents, keys[0])
			parents[_component_root(parents, keys[1])] = first
			parents[_component_root(parents, keys[2])] = first
	var roots: Dictionary = {}
	for key: Vector3i in parents:
		roots[_component_root(parents, key)] = true
	var counts := Vector2i.ZERO
	for key: Vector3i in roots:
		if key.x < 0:
			counts.x += 1
		elif key.x > 0:
			counts.y += 1
	return counts

func _check_footwear(scene: Node, dressed: bool, in_house: bool) -> void:
	var runner: Node3D = scene.get("runner")
	var stripes := runner.find_children("*lavender stripes*", "MeshInstance3D", true, false)
	_check(stripes.size() == 2, "Shared inner and outer lavender stripe meshes exist")
	for stripe: MeshInstance3D in stripes:
		var mesh := stripe.mesh as ArrayMesh
		_check(mesh != null and _stripe_counts(mesh) == Vector2i(2, 2),
			"Each side of both trainers has two stripes: " + str(stripe.name))
		_check(stripe.skin != null and stripe.get_node_or_null(stripe.skeleton) is Skeleton3D,
			"Stripes follow the character skeleton")
		var material := stripe.get_active_material(0) as StandardMaterial3D
		_check(material != null and material.resource_name == "Sneaker stripes | lavender",
			"Stripes use their lavender material")
		if material:
			var color := material.albedo_color
			_check(color.b > color.r and color.r > color.g, "Stripe tint is lavender")
		_check(stripe.visible == dressed and (stripe.layers != 0) == dressed,
			"Stripes appear only after selecting trainers")
	var travel := runner.find_children("TravelShoe*", "MeshInstance3D", true, false)
	_check(travel.size() == 2, "Both travel shoes exist")
	for shoe: MeshInstance3D in travel:
		_check(shoe.visible == (not in_house), "Travel shoe visibility follows the house visit: " + str(shoe.name))
	var socks := runner.find_children("*Everyday socks*", "MeshInstance3D", true, false)
	_check(not socks.is_empty(), "The shared sock mesh exists")
	for sock: MeshInstance3D in socks:
		_check(sock.visible and sock.layers != 0, "Socks remain available during dressing: " + str(sock.name))

func _step(scene: Node, seconds: float) -> void:
	var remaining := seconds
	while remaining > 0.00001:
		var delta := minf(remaining, 0.05)
		scene.call("advance", delta)
		remaining -= delta

func _reach_home_complete(scene: Node) -> void:
	_step(scene, 57.2)
	_check(scene.get("phase") == &"wait" and (scene.get("runner") as Node3D).visible,
		"Chibi is visible at the house on arrival")
	_check_footwear(scene, false, false)
	scene.call("request_enter")
	_step(scene, 1.5)
	scene.call("request_enter")
	_step(scene, 1.5)
	scene.call("request_enter")
	_step(scene, 20)
	_check(scene.get("phase") == &"inside", "Arrival reaches the playable house")
	# The home and lunch performances have their own full traversal test.
	scene.call("set_player_position", Vector3(1.65, 3.1, -1.68))
	scene.call("request_home_box")
	_step(scene, 6)
	scene.call("set_player_position", Vector3(3, 0.1, -1))
	_step(scene, 0.2)
	_check(scene.get("phase") == &"lunch", "Lunch begins on return downstairs")
	_step(scene, 36)
	_check(scene.get("phase") == &"home_complete", "Lunch returns control")

func _run() -> void:
	var scene: Node = OPENING.instantiate()
	scene.set("automatic", false)
	root.add_child(scene)
	current_scene = scene
	_check_footwear(scene, false, false)
	_reach_home_complete(scene)
	_check_footwear(scene, false, true)
	var gear: Node = scene.get("gear")
	var home: Node = scene.get("home")
	_check(gear.call("door_state") == &"neither", "Door starts with both items missing")
	_check(not gear.call("ready_to_leave"), "Door cannot open without gear")
	var trainers: Array = gear.get("_trainer_parts")
	_check(trainers.size() >= 4, "Original sneaker, tongue, sole and lace meshes are present")
	for part: MeshInstance3D in trainers:
		_check(not part.visible and part.layers == 0, "Original trainer part starts hidden: " + str(part.name))
	_check(not gear.call("can_pick", &"trainers", Vector3(3, 0, -1)), "Gear cannot be picked up downstairs")
	_check(gear.call("can_pick", &"trainers", Vector3(0.81, 3, -1.68)), "Trainers can be selected at the box")
	_check(not _at_request(scene, Vector3(3, 0.1, -1), &"door"), "Door stays shut with neither item")
	_check(scene.get("departure").get("feedback") == &"neither", "Door cues both missing items")
	await _try_closed_door(scene)
	_check(_at_request(scene, Vector3(1.65, 3.1, -1.68), &"trainers"), "Trainers can be taken first")
	_check_footwear(scene, true, true)
	_check(gear.call("door_state") == &"trainers", "Scarf is still missing")
	for part: MeshInstance3D in trainers:
		_check(part.is_visible_in_tree() and part.layers != 0 and part.material_override == null,
			"Original trainer part is visible with its material: " + str(part.name))
	_check(not gear.call("pick", &"trainers"), "An item cannot be taken twice")
	_check(not (home.get("box_trainers") as Node3D).visible and (home.get("box_scarf") as Node3D).visible,
		"Only the selected item leaves the box")
	_check(not _at_request(scene, Vector3(3, 0.1, -1), &"door"), "Door stays shut with trainers only")
	_check(scene.get("departure").get("feedback") == &"trainers", "Door cues missing warmth")
	_check(_at_request(scene, Vector3(1.65, 3.1, -1.68), &"scarf"), "Scarf can follow trainers")
	_step(scene, 2)
	_check(gear.call("door_state") == &"ready" and gear.call("ready_to_leave"), "Both items and goggles permit departure")
	_check(int(gear.get("don_count")) == 1, "Goggles are donned once")
	var goggles: Node3D = gear.get("_goggles")
	var head_target: Node3D = gear.get("_head_target")
	_check(goggles.get_parent() == head_target and goggles.transform.is_equal_approx(Transform3D.IDENTITY),
		"Goggles remain bound to the head after dressing")
	_check(not gear.call("pick", &"scarf") and int(gear.get("don_count")) == 1, "Repeated selection cannot redon goggles")
	# First pass will exercise the door and the late brochure.
	_check(not bool(scene.get("map_taken")), "Brochure remains on the door until departure")
	await _test_walk_and_porch(scene)
	scene.call("replay")
	_check_footwear(scene, false, false)
	_check(scene.get("phase") == &"ride" and gear.call("door_state") == &"neither", "Replay clears dressing")
	_check(int(gear.get("don_count")) == 0 and not bool(scene.get("map_taken")), "Replay clears goggles and map")
	_check(goggles.get_parent() == gear and not goggles.visible, "Replay unbinds and hides goggles")
	for part: MeshInstance3D in trainers:
		_check(not part.visible and part.layers == 0, "Replay hides original trainer part: " + str(part.name))
	_reach_home_complete(scene)
	_check(_at_request(scene, Vector3(3, 0.1, -1), &"map"), "Brochure can be collected early")
	_check(not _at_request(scene, Vector3(3, 0.1, -1), &"map"), "Early brochure cannot be collected twice")
	_check(int(scene.get("map_pickup_count")) == 1, "Early map is recorded once")
	_check(_at_request(scene, Vector3(1.65, 3.1, -1.68), &"scarf"), "Scarf can be taken first on replay")
	_check(gear.call("door_state") == &"scarf", "Trainers are still missing")
	_check(not _at_request(scene, Vector3(3, 0.1, -1), &"door"), "Door stays shut with scarf only")
	_check(scene.get("departure").get("feedback") == &"scarf", "Door cues missing footwear")
	_check(_at_request(scene, Vector3(1.65, 3.1, -1.68), &"trainers"), "Trainers can follow scarf")
	_check_footwear(scene, true, true)
	_step(scene, 2)
	_check(gear.call("ready_to_leave") and int(gear.get("don_count")) == 1, "Reverse order dons goggles once")
	_check(_at_request(scene, Vector3(3, 0.1, -1), &"door"), "Door opens with the early map already collected")
	_check(int(scene.get("map_pickup_count")) == 1, "Door does not duplicate the early map")
	scene.queue_free()
	for _i in 3:
		await process_frame
	print("ACT_I_DEPARTURE ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)

func _at_request(scene: Node, pos: Vector3, item: StringName) -> bool:
	scene.call("set_player_position", pos)
	return bool(scene.call("request_interaction", item))

func _move(scene: Node, direction: Vector2, frames: int) -> void:
	var player: ChibiPlayer = scene.get("adaptive_actor").get("player")
	player.orient_camera_to(Transform3D.IDENTITY)
	player.set_touch_move(direction)
	for _i in frames:
		await physics_frame
		scene.call("advance", 1.0 / 60.0)
	player.set_touch_move(Vector2.ZERO)

func _try_closed_door(scene: Node) -> void:
	scene.call("set_player_position", Vector3(3, 0.12, -0.85))
	await _move(scene, Vector2(0, 1), 90)
	var runner: CharacterBody3D = scene.get("runner")
	_check(runner.global_position.z < 0.4 and scene.get("phase") == &"home_complete",
		"Adaptive movement cannot cross the closed door")

func _test_walk_and_porch(scene: Node) -> void:
	_check(_at_request(scene, Vector3(3, 0.12, -1), &"door"), "Ready door accepts departure")
	_check(bool(scene.get("map_taken")) and int(scene.get("map_pickup_count")) == 1,
		"Door collects the late brochure once")
	_step(scene, 0.8)
	await _move(scene, Vector2(0, 1), 80)
	var runner: CharacterBody3D = scene.get("runner")
	_check(runner.global_position.z > 1.5 and scene.get("phase") == &"departed",
		"Adaptive movement crosses the open door")
	scene.call("set_player_position", Vector3(2.7, 0.12, 3.2))
	# Let the controller consume the released movement input before timing stillness.
	for _i in 3:
		await physics_frame
		scene.call("advance", 1.0 / 60.0)
	_step(scene, 2.2)
	_check(bool(scene.get("departure").get("look_back_seen")), "Stillness permits the porch look back")
	for _i in 2:
		await process_frame
	var camera := scene.get_viewport().get_camera_3d()
	_check(camera == scene.get("photo_camera"), "Settled look back uses the photograph camera")
	_check(camera != null and camera.global_transform.is_equal_approx(scene.get("photo_lens")),
		"Look back matches the saved photograph lens")
	_check(runner.process_mode != Node.PROCESS_MODE_DISABLED, "Porch leaves movement under player control")
	await _move(scene, Vector2(0, 1), 20)
	for _i in 2:
		await process_frame
	_check(float(scene.get("departure").get("look_weight")) < 0.1, "Movement releases the look back")
	_check(scene.get_viewport().get_camera_3d() == scene.get("gameplay_camera"),
		"Movement restores the player camera")
