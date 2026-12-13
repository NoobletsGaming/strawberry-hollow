extends "res://tests/sandboxed_test.gd"

## Shared still water and the standalone Rooftop Pool stay placeable as scenes.

const STILL := preload("res://features/water/water_body_3d.tscn")
const POOL := preload("res://levels/rooftop_gym/stations/chibi_pool.tscn")
const SAVE_PATH := "user://water_scene_placement.tscn"

var _ok := true


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _check_reusable_scenes()
	await process_frame
	quit(0 if _ok else 1)


func _check_reusable_scenes() -> void:
	var level := Node3D.new()
	level.name = "WaterScenePlacement"
	root.add_child(level)
	var still := STILL.instantiate() as WaterBody3D
	still.name = "Still"
	still.position = Vector3(-12.0, 4.0, 1.0)
	still.max_depth = 1.25
	level.add_child(still)
	still.owner = level
	var pool := POOL.instantiate() as ChibiPool
	pool.name = "Pool"
	pool.position = Vector3(10.0, 2.0, 3.0)
	level.add_child(pool)
	pool.owner = level
	var packed := PackedScene.new()
	_check(packed.pack(level) == OK and ResourceSaver.save(packed, SAVE_PATH) == OK,
		"Shared Still Water and open-area pool can be placed as reusable scene instances and saved together")
	level.queue_free()
	await process_frame
	if not _ok:
		return
	var reopened_scene := ResourceLoader.load(SAVE_PATH, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	if reopened_scene == null:
		_check(false, "Saved water scene fixture reopens")
		return
	var reopened := reopened_scene.instantiate() as Node3D
	reopened_scene = null
	root.add_child(reopened)
	await physics_frame
	still = reopened.get_node("Still") as WaterBody3D
	pool = reopened.get_node("Pool") as ChibiPool
	_check(still.scene_file_path == STILL.resource_path and pool.scene_file_path == POOL.resource_path,
		"Reopen retains both exact shared scene sources")
	_check(still.position == Vector3(-12.0, 4.0, 1.0) and is_equal_approx(still.max_depth, 1.25),
		"Still Water retains the scene-instance height and depth overrides")
	for offset: Vector3 in [Vector3.ZERO, Vector3(-0.5, 0, -0.5), Vector3(0.5, 0, 0.5)]:
		var point := still.global_position + offset
		_check(is_equal_approx(still.get_surface_height_at(point), 4.0)
			and still.get_current_at(point).is_equal_approx(Vector3.ZERO),
			"Still Water keeps a flat surface and zero current at %s" % point)
	_check(pool.position == Vector3(10.0, 2.0, 3.0) and not pool.fit_existing_deck
		and not pool.underwater_east_opening and is_instance_valid(pool.water_body),
		"Open-area pool retains its sealed body and standalone deck settings")
	if is_instance_valid(pool.water_body):
		var water := pool.water_body
		var deep_point := pool.to_global(Vector3(16.0, ChibiPool.WATER_Y, 0.0))
		_check(is_equal_approx(water.get_surface_height_at(deep_point), 3.45)
			and is_equal_approx(water.max_depth, ChibiPool.POOL_DEPTH)
			and water.get_current_at(deep_point).is_equal_approx(Vector3.ZERO),
			"Standalone pool reconstructs the deep-end surface, depth, and still water")
	reopened.free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))


func _check(condition: bool, description: String) -> void:
	if not condition:
		_ok = false
	print("%s: %s" % ["PASS" if condition else "FAIL", description])
