extends "res://tests/sandboxed_test.gd"

const RootScript := preload("res://features/world_loading/authored_world_root.gd")
const PlantResponseScript := preload("res://features/vegetation/plant_response/plant_proximity_response.gd")
const PAINTED_CLOVER := "res://assets/environment/woodland/valley_understory/painted_clover.glb"
const VIOLET_TUSSOCK := "res://assets/environment/woodland/valley_understory/violet_tussock.glb"

var _checks := 0
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_check(PlantResponseScript.is_rooted_scene_path(PAINTED_CLOVER)
		and PlantResponseScript.is_rooted_scene_path(VIOLET_TUSSOCK),
		"painted clover and violets use the rooted-plant response definitions")
	var world_root := RootScript.new() as AuthoredWorldRoot
	root.add_child(world_root)
	var clover := _instance(PAINTED_CLOVER)
	world_root.add_child(clover)
	world_root.call("_mount_plant_proximity_response")
	var response := world_root.get_node_or_null(^"PlantProximityResponse") as PlantProximityResponse
	_check(response != null and response.is_plant_registered(clover),
		"the authored-world mount registers painted clover already in a ready chunk")
	var violets := _instance(VIOLET_TUSSOCK)
	world_root.add_child(violets)
	await process_frame
	await process_frame
	_check(response != null and response.is_plant_registered(violets),
		"later streamed rooted plants register through the level node-added hook")
	world_root.remove_child(clover)
	clover.free()
	await process_frame
	_check(response != null and response.get_registered_plant_count() == 1,
		"unloading a cell unregisters its plant response")
	root.remove_child(world_root)
	root.add_child(world_root)
	await process_frame
	await process_frame
	_check(response != null and response.is_plant_registered(violets),
		"the plant response recovers after authored-root reparent during publication")
	root.remove_child(world_root)
	world_root.free()
	_finish()


func _instance(scene_path: String) -> Node3D:
	var packed := ResourceLoader.load(scene_path, "PackedScene") as PackedScene
	if packed == null:
		_check(false, "rooted foliage scene loads: " + scene_path.get_file())
		return Node3D.new()
	var instance := packed.instantiate() as Node3D
	if instance == null:
		_check(false, "rooted foliage scene instantiates: " + scene_path.get_file())
		return Node3D.new()
	return instance


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("PASS: ", message)
	else:
		_failures += 1
		printerr("FAIL: ", message)


func _finish() -> void:
	print("=== FOLIAGE PLANT RESPONSE: %d checks, %d failures ===" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
