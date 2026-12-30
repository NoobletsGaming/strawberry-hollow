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
	if not stripes.is_empty():
		var stripe := stripes[0] as MeshInstance3D
		var rig := stripe.get_node_or_null(stripe.skeleton) as Skeleton3D
		var details := 0
		if rig != null:
			for joint in rig.get_children():
				if not joint.has_meta("outfit_trainer_detail"): continue
				var attachment := joint as BoneAttachment3D
				_check(attachment != null and attachment.bone_name in ["foot_l", "foot_r"],
					"Trainer detail follows a foot bone")
				for child in joint.get_children():
					var detail := child as MeshInstance3D
					if detail == null: continue
					details += 1
					_check(detail.mesh != null and detail.mesh.get_surface_count() > 0 and detail.material_override != null,
						"Trainer detail retains its own surface and material")
					_check(detail.visible == dressed and (detail.layers != 0) == dressed,
						"Trainer detail follows dressing state")
		_check(details == 4, "Both trainers retain their heel and lace details")
	var travel := runner.find_children("TravelShoe*", "MeshInstance3D", true, false)
	_check(travel.size() == 2, "Both travel shoes exist")
	for shoe: MeshInstance3D in travel:
		_check(shoe.visible == (not in_house), "Travel shoe visibility follows the house visit: " + str(shoe.name))
	var socks := runner.find_children("*Everyday socks*", "MeshInstance3D", true, false)
	_check(not socks.is_empty(), "The shared sock mesh exists")
	for sock: MeshInstance3D in socks:
		_check(sock.visible and sock.layers != 0, "Socks remain available during dressing: " + str(sock.name))

# Compare the actual imported materials by identity through each dressing pass.
func _capture_materials(parts: Array) -> Dictionary:
	var result: Dictionary = {}
	for part: MeshInstance3D in parts:
		var surfaces: Array = []
		for surface in part.mesh.get_surface_count():
			surfaces.append(part.get_active_material(surface))
		result[part] = surfaces
	return result

func _check_native_parts(parts: Array, shown: bool, materials: Dictionary, label: String) -> void:
	_check(not parts.is_empty(), label + " native meshes exist")
	for part: MeshInstance3D in parts:
		_check(part.visible == shown and part.layers == (1 if shown else 0),
			label + " visibility and layers: " + str(part.name))
		_check(part.skin != null and part.get_node_or_null(part.skeleton) is Skeleton3D,
			label + " follows the native skeleton: " + str(part.name))
		var originals: Array = materials[part]
		_check(part.material_override == null, label + " has no replacement material: " + str(part.name))
		for surface in part.mesh.get_surface_count():
			_check(part.get_active_material(surface) == originals[surface],
				label + " keeps its original surface material: " + str(part.name))

func _check_scarf_detail(runner: Node3D) -> void:
	var collar := runner.find_child("Scarf collar", true, false) as MeshInstance3D
	var scarf := runner.find_child("scarf | Outfit", true, false) as MeshInstance3D
	_check(collar != null and scarf != null, "Native scarf and collar exist")
	if scarf == null:
		return
	_check(scarf.mesh.get_surface_count() >= 3, "Scarf retains cloth and embroidery surfaces")
	var embroidery := 0
	for surface in scarf.mesh.get_surface_count():
		var material := scarf.get_active_material(surface)
		if material and "embroider" in material.resource_name.to_lower():
			embroidery += 1
	_check(embroidery >= 2, "Scarf retains both embroidered materials")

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
	scene.call("set_player_position", Vector3(0, -0.45, 3.5))
	scene.call("request_photo_join")
	_step(scene, 20)
	_check(scene.get("phase") == &"inside", "Arrival reaches the playable house")
	# The home and lunch performances have their own full traversal test.
	scene.call("set_player_position", Vector3(1.65, 3.1, -1.68))
	scene.call("request_home_box")
	_step(scene, 6)
	scene.call("set_player_position", Vector3(3.56, 0.1, -4.23))
	scene.call("request_interaction", &"lunch")
	_step(scene, 0.2)
	_check(scene.get("phase") == &"lunch", "Lunch begins on return downstairs")
	_step(scene, 36)
	_check(scene.get("phase") == &"home_complete", "Lunch returns control")

func _run() -> void:
	var scene: Node = OPENING.instantiate()
	scene.set("automatic", false)
	root.add_child(scene)
	current_scene = scene
	var gear: Node = scene.get("gear")
	var home: Node = scene.get("home")
	var runner: Node3D = scene.get("runner")
	var trainers: Array = gear.get("_trainer_parts")
	var scarves: Array = gear.get("_scarf_parts")
	var goggles: Array = gear.get("_goggle_parts")
	var materials := _capture_materials(trainers + scarves + goggles)
	_check(trainers.size() == 6, "All native trainer meshes are collected")
	_check(scarves.size() == 2, "Both native scarf meshes are collected")
	_check(goggles.size() >= 14, "Native goggles and strap are collected")
	_check_scarf_detail(runner)
	_check_native_parts(trainers, false, materials, "Trainers")
	_check_native_parts(scarves, false, materials, "Scarf")
	_check_native_parts(goggles, false, materials, "Goggles")
	var presenter := runner.get_node("AnimationPresenter") as ChibiAnimationPresenter
	_check(presenter.dive_gear == null or not presenter.dive_gear.visible,
		"Adaptive dive gear is hidden")
	_check_footwear(scene, false, false)
	_reach_home_complete(scene)
	_check_footwear(scene, false, true)
	_check(gear.call("door_state") == &"neither", "Door starts with both items missing")
	_check(not gear.call("ready_to_leave"), "Door cannot open without gear")
	_check(not gear.call("can_pick", &"trainers", Vector3(3, 0, -1)), "Gear cannot be picked up downstairs")
	_check(gear.call("can_pick", &"trainers", Vector3(0.81, 3, -1.68)), "Trainers can be selected at the box")
	_check(not _at_request(scene, Vector3(3, 0.1, -1), &"door"), "Door stays shut with neither item")
	_check(scene.get("departure").get("feedback") == &"neither", "Door cues both missing items")
	await _try_closed_door(scene)
	_check(_at_request(scene, Vector3(1.65, 3.1, -1.68), &"trainers"), "Trainers can be taken first")
	_check_footwear(scene, true, true)
	_check(gear.call("door_state") == &"trainers", "Scarf is still missing")
	_check_native_parts(trainers, true, materials, "Worn trainers")
	_check_native_parts(scarves, false, materials, "Unselected scarf")
	_check_native_parts(goggles, false, materials, "Unworn goggles")
	_check(not gear.call("pick", &"trainers"), "An item cannot be taken twice")
	_check(not (home.get("box_trainers") as Node3D).visible and (home.get("box_scarf") as Node3D).visible,
		"Only the selected item leaves the box")
	_check(not _at_request(scene, Vector3(3, 0.1, -1), &"door"), "Door stays shut with trainers only")
	_check(scene.get("departure").get("feedback") == &"trainers", "Door cues missing warmth")
	_check(_at_request(scene, Vector3(1.65, 3.1, -1.68), &"scarf"), "Scarf can follow trainers")
	var box_goggles: Node3D = home.get("goggles")
	_check(box_goggles == gear.get("_goggles") and box_goggles.visible,
		"The box prop moves during the two-handed gesture")
	_check_native_parts(scarves, true, materials, "Worn scarf")
	_check_native_parts(goggles, false, materials, "Goggles before handoff")
	_step(scene, 2)
	_check(gear.call("door_state") == &"ready" and gear.call("ready_to_leave"), "Both items and goggles permit departure")
	_check(int(gear.get("don_count")) == 1, "Goggles are donned once")
	_check(not box_goggles.visible, "The moving box prop is hidden after handoff")
	_check_native_parts(goggles, true, materials, "Worn goggles and band")
	_check_native_parts(trainers, true, materials, "Worn trainers")
	_check_native_parts(scarves, true, materials, "Worn scarf")
	_check(not gear.call("pick", &"scarf") and int(gear.get("don_count")) == 1, "Repeated selection cannot redon goggles")
	# First pass will exercise the door and the late brochure.
	_check(not bool(scene.get("map_taken")), "Brochure remains on the door until departure")
	await _test_walk_and_porch(scene)
	scene.call("replay")
	_check_footwear(scene, false, false)
	_check(scene.get("phase") == &"ride" and gear.call("door_state") == &"neither", "Replay clears dressing")
	_check(int(gear.get("don_count")) == 0 and not bool(scene.get("map_taken")), "Replay clears goggles and map")
	_check(box_goggles.visible and box_goggles.position.is_equal_approx(Vector3(0.81, 3.32, -1.68)),
		"Replay restores the box prop")
	_check_native_parts(trainers, false, materials, "Replay trainers")
	_check_native_parts(scarves, false, materials, "Replay scarf")
	_check_native_parts(goggles, false, materials, "Replay goggles")
	var maps := runner.find_children("FoldedMap", "Node3D", true, false)
	_check(maps.size() == 1 and not (maps[0] as Node3D).visible, "Replay hides the single carried map")
	_reach_home_complete(scene)
	_check(_at_request(scene, Vector3(3, 0.1, -1), &"map"), "Brochure can be collected early")
	_check(not _at_request(scene, Vector3(3, 0.1, -1), &"map"), "Early brochure cannot be collected twice")
	_check(int(scene.get("map_pickup_count")) == 1, "Early map is recorded once")
	_check(maps.size() == 1 and runner.find_children("FoldedMap", "Node3D", true, false).size() == 1
		and (maps[0] as Node3D).visible, "Replay reuses the carried map")
	_check(_at_request(scene, Vector3(1.65, 3.1, -1.68), &"scarf"), "Scarf can be taken first on replay")
	_check(gear.call("door_state") == &"scarf", "Trainers are still missing")
	_check_native_parts(scarves, true, materials, "Scarf selected first")
	_check_native_parts(trainers, false, materials, "Trainers still missing")
	_check(not _at_request(scene, Vector3(3, 0.1, -1), &"door"), "Door stays shut with scarf only")
	_check(scene.get("departure").get("feedback") == &"scarf", "Door cues missing footwear")
	_check(_at_request(scene, Vector3(1.65, 3.1, -1.68), &"trainers"), "Trainers can follow scarf")
	_check_footwear(scene, true, true)
	# Moving during the flourish completes the handoff immediately.
	scene.call("set_player_position", Vector3(1.9, 3.1, -1.68))
	_step(scene, 0.1)
	_check(gear.call("ready_to_leave") and int(gear.get("don_count")) == 1, "Reverse order dons goggles once")
	_check(not box_goggles.visible, "Moving ends the box prop gesture")
	_check_native_parts(goggles, true, materials, "Replayed worn goggles")
	_check_native_parts(trainers, true, materials, "Replayed worn trainers")
	_check_native_parts(scarves, true, materials, "Replayed worn scarf")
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
