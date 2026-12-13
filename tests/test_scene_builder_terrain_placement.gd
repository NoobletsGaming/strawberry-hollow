extends "res://tests/sandboxed_test.gd"

const STARTER_SCENE_PATH := "res://features/terrain/woodland/woodland_terrain_starter.tscn"

var _failure_count := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await _verify_disposable_starter_resculpt()
	await process_frame
	quit(0 if _failure_count == 0 else 1)


func _verify_disposable_starter_resculpt() -> void:
	var starter_scene := load(STARTER_SCENE_PATH) as PackedScene
	_assert(starter_scene != null, "the independent Woodland Terrain3D starter loads")
	if starter_scene == null:
		return
	var starter := starter_scene.instantiate() as Node3D
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.current = true
	starter.set("collision_mode", Terrain3DCollision.FULL_GAME)
	root.add_child(starter)
	await _wait_physics_frames(8)
	var space: PhysicsDirectSpaceState3D = starter.get_world_3d().direct_space_state
	var before_hit := _raycast(space, Vector2.ZERO)
	_assert(not before_hit.is_empty(), "starter Terrain3D has a pre-resculpt collision surface")
	if before_hit.is_empty():
		camera.queue_free()
		starter.free()
		await process_frame
		return

	var terrain_data: Object = starter.get("data")
	var base_height: float = terrain_data.get_height(Vector3.ZERO)
	var samples: Array[Dictionary] = [
		{"position": Vector3(0.0, 0.0, 0.0), "height": base_height + 6.0},
		{"position": Vector3(-2.0, 0.0, 0.0), "height": base_height + 4.0},
		{"position": Vector3(2.0, 0.0, 0.0), "height": base_height + 4.0},
		{"position": Vector3(0.0, 0.0, -2.0), "height": base_height + 4.0},
		{"position": Vector3(0.0, 0.0, 2.0), "height": base_height + 4.0},
	]
	for sample in samples:
		terrain_data.set_height(sample.position, sample.height)
	terrain_data.update_maps(Terrain3DRegion.TYPE_HEIGHT, false, false)
	var collision: Object = starter.get("collision")
	collision.update()
	await _wait_physics_frames(8)
	var after_hit := _raycast(space, Vector2.ZERO)
	_assert(not after_hit.is_empty(), "Terrain3D collision remains available after in-memory resculpt")
	if not after_hit.is_empty():
		var height_delta: float = after_hit.position.y - before_hit.position.y
		print("Disposable starter resculpt collision moved %.3f m (data %.3f → %.3f m)" % [
			height_delta, base_height, terrain_data.get_height(Vector3.ZERO)])
		_assert(height_delta >= 3.0,
			"five in-memory Terrain3D height samples and collision update move the raycast surface")
	camera.queue_free()
	starter.free()
	await process_frame


func _raycast(physics_space: PhysicsDirectSpaceState3D, xz: Vector2) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(Vector3(xz.x, 80.0, xz.y), Vector3(xz.x, -24.0, xz.y))
	query.collision_mask = 1
	return physics_space.intersect_ray(query)


func _assert(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		_failure_count += 1
		push_error("FAIL: " + message)


func _wait_physics_frames(count: int) -> void:
	for _frame in count:
		await physics_frame
		await process_frame
