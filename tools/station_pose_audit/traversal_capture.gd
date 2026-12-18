extends SceneTree
## Film the live New Chibi Gym traversal routes. Launch through tools/launch.gd.

const GYM := preload("res://levels/rooftop_gym/rooftop_gym_new_chibi.tscn")
const HANDS := [ShSupportTarget.SLOT_LEFT_HAND, ShSupportTarget.SLOT_RIGHT_HAND]

var gym: Node3D
var actor: ShCharacter3D
var traversal: ShTraversalController
var presenter: ChibiAnimationPresenter
var receiver: ShPoseReceiver
var camera: Camera3D
var output := "/tmp/chibi-traversal-audit"
var view := "side"
var bare := false
var cases := PackedStringArray(["low", "medium", "high", "ledge", "wall"])
var case_name := "setup"
var action := "settle"
var forward := Vector3.FORWARD
var rows: Array[Dictionary] = []
var contacts: Dictionary = {}
var seen: Dictionary = {}
var contact_physics_frame := -1
var contact_process_frame := -1
var capturing := false
var probe_skeleton: Skeleton3D
var skin_probes: Dictionary = {}
var obstacle: CollisionShape3D
var clipping: Dictionary = {}


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg == "--bare":
			bare = true
		elif arg.begins_with("--cases="):
			cases = arg.trim_prefix("--cases=").split(",", false)
		elif arg.begins_with("--view="):
			view = arg.trim_prefix("--view=")
		elif arg.begins_with("--output="):
			output = arg.trim_prefix("--output=")
	if view not in ["side", "three-quarter"]:
		printerr("Unknown view: ", view)
		quit(1)
		return
	for route in cases:
		if route not in ["low", "medium", "high", "ledge", "wall"]:
			printerr("Unknown route: ", route)
			quit(1)
			return
	if bare and output == "/tmp/chibi-traversal-audit":
		output = "/tmp/chibi-traversal-audit-bare"
	DirAccess.make_dir_recursive_absolute(output)
	Engine.physics_ticks_per_second = 60
	gym = GYM.instantiate() as Node3D
	root.add_child(gym)
	current_scene = gym
	for _tick in 5:
		await physics_frame
	var player := gym.get_node("Player") as ChibiPlayer
	player.set_controls_enabled(false)
	actor = player.chibi
	traversal = actor.get_node("TraversalController") as ShTraversalController
	presenter = actor.get_node("AnimationPresenter") as ChibiAnimationPresenter
	receiver = presenter.pose_receiver
	presenter.pose_modifier.use_physics_interpolation = false
	if bare:
		presenter.pose_modifier.active = false
	else:
		_bind_skin_probes()
		for group in ["lower_body", "thigh", "shin", "shoe", "head"]:
			if not skin_probes.has(group):
				printerr("Missing imported skin probes for ", group)
				quit(1)
				return
		presenter.pose_modifier.modification_processed.connect(_on_modified)
	camera = Camera3D.new()
	root.add_child(camera)
	camera.current = true
	camera.fov = 42.0
	capturing = true
	process_frame.connect(_on_frame)
	for route in cases:
		case_name = route
		action = "settle"
		if route in ["low", "medium", "high"]:
			var bar_name := {"low": "VaultBar_Low", "medium": "VaultBar_Med", "high": "VaultBar_High"}[route] as String
			await _bar(gym.get_node("Zone1_FlowAndSlides/" + bar_name) as Node3D)
		elif route == "ledge":
			await _ledge(gym.get_node("Zone2_WallRunAndLedges/LedgeFlat_180") as Node3D)
		else:
			await _wall()
		actor.clear_intent()
		action = "recover"
		await _step(10)
	capturing = false
	var file := FileAccess.open(output.path_join("traversal.json"), FileAccess.WRITE)
	if file == null:
		printerr("Cannot write traversal trace to ", output)
		quit(1)
		return
	file.store_string(JSON.stringify({"engine": Engine.get_version_info(),
		"renderer": RenderingServer.get_current_rendering_method(), "resolution": str(root.size),
		"view": view, "pose_modifier": "disabled" if bare else "enabled",
		"cases": cases, "seen": seen, "rows": rows}, "  "))
	file.close()
	print("Traversal capture (pose modifier ", "disabled" if bare else "enabled", "): ",
		rows.size(), " process frames at ", output)
	var missing := false
	var required := {"low": ["vault_kong"], "medium": ["vault_speed"], "high": ["mantle"],
		"ledge": ["ledge_hang", "mantle"], "wall": ["wall_run"]}
	for route in cases:
		for kind in required[route]:
			if not seen.get(route + "/" + kind, false):
				printerr("Route did not enter traversal: ", route, "/", kind)
				missing = true
	quit(1 if missing else 0)


func _step(count: int) -> void:
	for _tick in count:
		await physics_frame
		await process_frame


func _place(position: Vector3, direction: Vector3) -> void:
	forward = direction.normalized()
	actor.clear_intent()
	actor.reset_to(Transform3D(Basis.IDENTITY, position))
	await _step(6)


func _bar(bar: Node3D) -> void:
	obstacle = bar.get_node_or_null("CollisionShape3D") as CollisionShape3D
	await _place(Vector3(bar.global_position.x, 0.0, bar.global_position.z + 1.15), Vector3.FORWARD)
	for frame in 65:
		action = "approach" if frame < 4 else "vault"
		actor.set_intent(Vector3.FORWARD, frame >= 4 and frame <= 8, false)
		await physics_frame
		await process_frame


func _ledge(ledge: Node3D) -> void:
	obstacle = ledge.get_node_or_null("CollisionShape3D") as CollisionShape3D
	await _place(Vector3(ledge.global_position.x + 2.25, 0.0, ledge.global_position.z), Vector3.LEFT)
	action = "grab"
	for frame in 60:
		actor.set_intent(Vector3.LEFT, frame >= 3 and frame <= 10, false)
		await physics_frame
		await process_frame
		if traversal.get_active_kind() == ShTraversalOffer.Kind.LEDGE_HANG:
			break
	action = "hang"
	await _step(12)
	action = "climb"
	for frame in 60:
		actor.set_intent(Vector3.LEFT, frame >= 1 and frame <= 4, false)
		await physics_frame
		await process_frame


func _wall() -> void:
	obstacle = null
	await _place(Vector3(-18.75, 0.0, 2.5), Vector3(-0.18, 0, -1))
	action = "wall-run"
	for _frame in 130:
		actor.set_intent(Vector3(-0.18, 0.0, -1.0).normalized(),
			actor.global_position.z < 0.35 and actor.is_on_floor(), false)
		await physics_frame
		await process_frame


func _bind_skin_probes() -> void:
	# Convert sampled imported skin vertices to bone-local influences once.
	# The samples then follow the actual rig pose after each modifier pass.
	var groups := {}
	for node in actor.find_children("*", "MeshInstance3D", true, false):
		var instance := node as MeshInstance3D
		if not instance.is_visible_in_tree():
			continue
		var skin := instance.skin
		var skeleton := instance.get_node_or_null(instance.skeleton) as Skeleton3D
		if skin == null or instance.mesh == null or skeleton == null:
			continue
		if probe_skeleton != null and probe_skeleton != skeleton:
			continue
		probe_skeleton = skeleton
		var bindings := []
		for index in skin.get_bind_count():
			var bone := skin.get_bind_bone(index)
			var bone_name := skin.get_bind_name(index)
			if not bone_name.is_empty():
				bone = skeleton.find_bone(bone_name)
			bindings.append({"bone": bone, "pose": skin.get_bind_pose(index)})
		for surface in instance.mesh.get_surface_count():
			var arrays := instance.mesh.surface_get_arrays(surface)
			if arrays[Mesh.ARRAY_BONES] == null or arrays[Mesh.ARRAY_WEIGHTS] == null:
				continue
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var bones = arrays[Mesh.ARRAY_BONES]
			var weights = arrays[Mesh.ARRAY_WEIGHTS]
			if vertices.is_empty():
				continue
			var stride := int(bones.size() / vertices.size())
			if stride != 4 and stride != 8:
				continue
			for vertex in vertices.size():
				var influences := []
				var votes := {}
				for influence in stride:
					var offset := vertex * stride + influence
					var bind := int(bones[offset])
					var weight := float(weights[offset])
					if weight <= 0.0 or bind < 0 or bind >= bindings.size():
						continue
					var binding: Dictionary = bindings[bind]
					var bone: int = binding.bone
					if bone < 0 or bone >= skeleton.get_bone_count():
						continue
					var group := _skin_group(skeleton.get_bone_name(bone))
					votes[group] = float(votes.get(group, 0.0)) + weight
					var point := (binding.pose as Transform3D) * vertices[vertex]
					influences.append({"bone": bone, "point": point, "weight": weight})
				var best := ""
				var best_weight := 0.0
				for group: String in votes:
					if float(votes[group]) > best_weight:
						best = group
						best_weight = float(votes[group])
				if best.is_empty() or best_weight < 0.5:
					continue
				if not groups.has(best):
					groups[best] = []
				groups[best].append(influences)
	# Keep the sample count bounded while spreading it across each surface.
	for group: String in groups:
		var all: Array = groups[group]
		var selected := []
		var count := mini(all.size(), 128)
		for i in count:
			selected.append(all[int((float(i) + 0.5) * float(all.size()) / float(count))])
		skin_probes[group] = selected


func _skin_group(bone_name: String) -> String:
	var name := bone_name.to_lower()
	if name.contains("thigh"):
		return "thigh"
	if name.contains("calf") or name.contains("shin"):
		return "shin"
	if name.contains("foot") or name.contains("toe") or name.contains("ball"):
		return "shoe"
	if name.contains("pelvis") or name.contains("hip"):
		return "lower_body"
	if name.contains("head"):
		return "head"
	return ""


func _measure_clipping() -> Dictionary:
	if probe_skeleton == null or obstacle == null or not obstacle.shape is BoxShape3D:
		return {}
	var half_size := (obstacle.shape as BoxShape3D).size * 0.5
	var to_box := obstacle.global_transform.affine_inverse()
	var to_world := probe_skeleton.global_transform
	var poses := {}
	var result := {}
	for group: String in skin_probes:
		var min_distance := INF
		var inside := 0
		var deepest := Vector3.ZERO
		var samples: Array = skin_probes[group]
		for sample: Array in samples:
			var posed := Vector3.ZERO
			var total := 0.0
			for influence: Dictionary in sample:
				var bone: int = influence.bone
				if not poses.has(bone):
					poses[bone] = probe_skeleton.get_bone_global_pose(bone)
				var weight: float = influence.weight
				posed += ((poses[bone] as Transform3D) * (influence.point as Vector3)) * weight
				total += weight
			if total <= 0.0:
				continue
			var world := to_world * (posed / total)
			var local := to_box * world
			# Signed distance to the box in its local space. Gym boxes have unit scale.
			var q := local.abs() - half_size
			var distance := q.max(Vector3.ZERO).length() + minf(maxf(q.x, maxf(q.y, q.z)), 0.0)
			if distance < 0.0:
				inside += 1
			if distance < min_distance:
				min_distance = distance
				deepest = world
		if is_finite(min_distance):
			result[group] = {"samples": samples.size(), "inside": inside,
				"min_distance_cm": min_distance * 100.0, "nearest_world": _vec(deepest)}
	return result


func _on_modified() -> void:
	contact_physics_frame = Engine.get_physics_frames()
	contact_process_frame = Engine.get_process_frames()
	clipping = _measure_clipping()
	contacts = {}
	for hand: StringName in HANDS:
		var target := receiver.slot_effective_target(hand)
		var entry := {"state": str(receiver.slot_state(hand)), "weight": receiver.slot_weight(hand),
			"token": receiver.slot_token(hand), "loaded": receiver.is_slot_loaded(hand),
			"transferring": receiver.is_slot_transferring(hand)}
		if target != null:
			entry["source"] = ShSupportTarget.Source.keys()[target.source]
			var support := target.get_support()
			var sample := presenter.pose_modifier.measure_slot_contact_world(hand)
			entry["valid"] = sample.get("valid", false)
			if entry.valid:
				var actual: Transform3D = sample.transform
				var expected := receiver.slot_world_transform(hand)
				entry["actual"] = _vec(actual.origin)
				entry["expected"] = _vec(expected.origin)
				entry["error_cm"] = actual.origin.distance_to(expected.origin) * 100.0
				if support != null:
					var anchor := support.global_transform * target.local_transform
					entry["support"] = str(support.get_path())
					entry["anchor"] = _vec(anchor.origin)
					entry["anchor_error_cm"] = actual.origin.distance_to(anchor.origin) * 100.0
		contacts[str(hand)] = entry


func _on_frame() -> void:
	if not capturing or not is_instance_valid(actor):
		return
	var position := actor.global_position
	var side := forward.cross(Vector3.UP).normalized()
	var offset := side * 3.7 + Vector3.UP * 1.55
	if view == "three-quarter":
		offset = side * 3.2 - forward * 2.15 + Vector3.UP * 1.6
	var focus := position + Vector3.UP * 0.90 + forward * 0.20
	var desired := position + offset
	# Keep the camera on the near side of solid obstacles.
	var query := PhysicsRayQueryParameters3D.create(focus, desired)
	query.exclude = [actor.get_rid()]
	var hit := actor.get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		desired = (hit.position as Vector3) + (focus - desired).normalized() * 0.18
	camera.global_position = desired
	camera.look_at(focus, Vector3.UP)
	var kind := str(traversal.get_active_kind_key())
	if not kind.is_empty():
		seen[case_name + "/" + kind] = true
	rows.append({"case": case_name, "action": action, "view": view,
		"pose_modifier": "disabled" if bare else "enabled",
		"process_frame": Engine.get_process_frames(), "physics_frame": Engine.get_physics_frames(),
		"state": str(traversal.get_state_key()), "kind": kind,
		"progress": traversal.get_traversal_progress(), "position": _vec(position),
		"velocity": _vec(actor.velocity), "on_floor": actor.is_on_floor(),
		"camera": _vec(camera.global_position), "contact_physics_frame": contact_physics_frame,
		"contact_process_frame": contact_process_frame, "contacts": contacts.duplicate(true),
		"skin_clipping": clipping.duplicate(true)})


func _vec(v: Vector3) -> Array:
	return [v.x, v.y, v.z]
