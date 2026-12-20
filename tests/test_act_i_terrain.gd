extends "res://tests/sandboxed_test.gd"

## Read the saved production regions through both the terrain entry and the
## integrated level. No test writes to the production resources.

const TERRAIN_SCENE := "res://levels/act_i/terrain.tscn"
const LEVEL_SCENE := "res://levels/act_i/act_i.tscn"

# Survey positions are east, north and height in metres. Godot north is -Z.
const SAMPLES := [
	{"name": "cottage ground", "east": 3.0, "north": 0.0, "height": -0.45, "tolerance": 0.15},
	{"name": "pitch control", "east": 42.0, "north": -0.5, "height": 0.0, "tolerance": 0.15},
	{"name": "lake floor", "east": -112.0, "north": 0.0, "height": -3.2, "tolerance": 0.3},
	# get_height reads the lower grid vertex at fractional coordinates.
	# Collision interpolates between vertices at the actual survey point.
	{"name": "bank grip", "east": 215.8, "north": 79.0, "height": -1.333333, "collision_height": -1.6, "tolerance": 0.05},
	{"name": "bank tip", "east": 216.4, "north": 79.0, "height": -1.666667, "collision_height": -1.8, "tolerance": 0.05},
	{"name": "landing", "east": 217.0, "north": 79.0, "height": -2.0, "tolerance": 0.05},
]
const EXTENT_SAMPLES := [
	Vector2(-188.0, -124.0), Vector2(252.0, -124.0),
	Vector2(-188.0, 188.0), Vector2(252.0, 188.0),
]

var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.current = true
	var first := _load_scene(TERRAIN_SCENE)
	if first != null:
		_check_terrain_owner(first)
		root.add_child(first)
		await _settle()
		_check_samples(first, true)
		_check_extents(first)
		first.free()
		await _settle()
	# A second scene load must recover the same heights from the saved regions.
	var level := _load_scene(LEVEL_SCENE)
	if level != null:
		var terrain := level.get_node_or_null("Terrain") as Terrain3D
		root.add_child(level)
		await _settle()
		_check(terrain is Terrain3D, "integrated level has its Terrain3D at Terrain")
		if terrain is Terrain3D:
			_check_terrain_owner(terrain)
			_check_samples(terrain, true)
			_check_extents(terrain)
		_check_landmarks(level)
		await physics_frame
		var deck_ray := PhysicsRayQueryParameters3D.create(Vector3(3, 0.5, 0), Vector3(3, -0.2, 0))
		var deck_hit := level.get_world_3d().direct_space_state.intersect_ray(deck_ray)
		_check(not deck_hit.is_empty() and absf(float(deck_hit.position.y)) < 0.04,
			"cottage threshold remains at survey zero")
		level.free()
	camera.free()
	await process_frame
	print("ACT_I_TERRAIN %s failures=%d" % ["PASS" if _failures == 0 else "FAIL", _failures])
	quit(0 if _failures == 0 else 1)


func _load_scene(path: String) -> Node3D:
	if not ResourceLoader.exists(path):
		_check(false, "scene exists: " + path)
		return null
	var scene := ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	if scene == null:
		_check(false, "scene loads: " + path)
		return null
	var instance := scene.instantiate() as Node3D
	_check(instance != null, "scene instantiates: " + path)
	return instance


func _check_terrain_owner(terrain: Node) -> void:
	_check(terrain is Terrain3D, "terrain entry is Terrain3D")
	if not terrain is Terrain3D:
		return
	_check(terrain.get("collision_mode") == Terrain3DCollision.FULL_GAME,
		"terrain authors full game collision")
	var directory: String = terrain.get("data_directory")
	_check(directory.begins_with("res://levels/act_i/"), "regions belong to Act I: " + directory)
	var dir := DirAccess.open(directory)
	_check(dir != null, "production region directory opens")
	if dir == null:
		return
	var regions := 0
	for file in dir.get_files():
		if file.ends_with(".res"):
			regions += 1
	_check(regions > 0, "production region files exist")


func _check_samples(terrain: Node3D, check_collision: bool) -> void:
	var data: Object = terrain.get("data")
	_check(data != null, "Terrain3D data is available")
	if data == null:
		return
	_check(terrain.global_transform.is_equal_approx(Transform3D.IDENTITY), "terrain survey transform is identity")
	for sample: Dictionary in SAMPLES:
		var point := Vector3(sample.east, 0.0, -float(sample.north))
		var height: float = data.call("get_height", point)
		_check(is_finite(height) and absf(height - float(sample.height)) <= float(sample.tolerance),
			"%s saved height %.3f m" % [sample.name, height])
		if check_collision:
			# The integrated house sits above this terrain sample.
			var ray_top := -0.2 if sample.name == "cottage ground" else 40.0
			var query := PhysicsRayQueryParameters3D.create(
				Vector3(point.x, ray_top, point.z), Vector3(point.x, -40.0, point.z))
			query.collision_mask = int(terrain.get("collision_layer"))
			# The integrated root crosses the grip. This test measures bare terrain.
			var root_body := terrain.get_node_or_null("../MiniatureStudy/CatchingRoot") as StaticBody3D
			if sample.name == "bank grip" and root_body != null:
				query.exclude = [root_body.get_rid()]
			var hit := terrain.get_world_3d().direct_space_state.intersect_ray(query)
			_check(not hit.is_empty(), "%s has a collision surface" % sample.name)
			if not hit.is_empty() and is_finite(height):
				var expected_collision := float(sample.get("collision_height", sample.height))
				_check(absf(float(hit.position.y) - expected_collision) <= 0.12,
					"%s collision %.3f m matches survey %.3f m" % [sample.name, hit.position.y, expected_collision])


func _check_extents(terrain: Node3D) -> void:
	var data: Object = terrain.get("data")
	if data == null:
		return
	for survey: Vector2 in EXTENT_SAMPLES:
		var height: float = data.call("get_height", Vector3(survey.x, 0.0, -survey.y))
		_check(is_finite(height), "survey extent %s has saved ground" % survey)


func _check_landmarks(level: Node) -> void:
	var origins := {
		"House": Vector3.ZERO,
		"Pitch": Vector3(42.0, 0.0, -17.0),
		"FloweringTree": Vector3(69.0, 0.0, 7.8),
		"Lake": Vector3(-112.0, -1.2, 0.0),
		"Bank": Vector3(211.0, 0.0, -79.0),
	}
	for landmark: String in origins:
		var node := level.get_node_or_null("Survey/" + landmark) as Node3D
		_check(node != null, "survey landmark " + landmark)
		if node != null:
			_check(node.global_position.distance_to(origins[landmark]) < 0.02,
				"%s is at its surveyed origin" % landmark)
	for landmark: String in ["Creek", "Trail"]:
		_check(level.get_node_or_null("Survey/" + landmark) is Node3D, "survey landmark " + landmark)
	var pitch := level.get_node_or_null("Survey/Pitch")
	var fields: Array[AABB] = []
	if pitch != null:
		for child in pitch.get_children():
			if child is MeshInstance3D and child.mesh != null:
				var bounds: AABB = child.global_transform * child.mesh.get_aabb()
				if absf(bounds.size.x - 52.0) < 0.05 and absf(bounds.size.z - 30.0) < 0.05:
					fields.append(bounds)
	_check(fields.size() == 1, "pitch has one 52 by 30 m field surface")
	if fields.size() == 1:
		var bounds := fields[0]
		_check(absf(bounds.position.x - 16.0) < 0.05 and absf(bounds.end.z + 2.0) < 0.05,
			"pitch field matches surveyed edges")
	_check(level.get_node_or_null("ReviewCamera") is Camera3D, "review camera exists")


func _settle() -> void:
	for _frame in 8:
		await physics_frame
		await process_frame


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		_failures += 1
		push_error("FAIL: " + message)
