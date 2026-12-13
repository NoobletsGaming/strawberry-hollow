class_name AuthoredWorldRoot
extends Node3D
## Runtime composition of one validated authored revision. The candidate can
## be built in an isolated SubViewport and published as the SceneTree's main
## scene only after its terrain, stream cells, and spawn have been checked.

signal streaming_focus_changed(world_position: Vector3)

const CELL_SIZE_M := 64.0
const HEIGHT_SAMPLES_PER_CELL := 4096
const TERRAIN_REGION_SIZE := 64
const TERRAIN_VERTEX_SPACING := 1.0
const TERRAIN_COLLISION_MASK := 1
const MAX_STAGE_CELLS := 64

const RunnerLevelEntry := preload("res://features/runner/movement/chibi_runner_level_entry.gd")
const SKY_SHADER: Shader = preload("res://features/sky/world_sky.gdshader")
const WORLD_SKY_SCRIPT: Script = preload("res://features/sky/world_sky.gd")
const LIVING_WORLD_SCRIPT: Script = preload("res://features/living_world/living_world.gd")
const WorldChunkStreamerScript: Script = preload("res://features/world_streaming/world_chunk_streamer.gd")
const WorldFormatScript: Script = preload("res://addons/sh_world_format/world_format.gd")

var world_session: WorldSession
var runner: ParkourController
var streamer: WorldChunkStreamer
var terrain: Node3D
var world_sky: Node

var _world_data: Dictionary = {}
var _runner_entry := RunnerLevelEntry.new()
var _runner_read: ChibiRunnerReadView
var _asset_scenes: Dictionary = {}
var _environment_resources: Dictionary = {}
var _chunk_root: Node3D
var _atlas_destination_id: StringName = &""
var _activation_requested := false
var _activation_complete := false
var _streaming_focus := Vector3.ZERO
var _focus_overridden := false
var _stage_error_code: StringName = &"ok"
var _stage_error_detail := ""
var _staging_world_host: SubViewport


func configure_candidate(prepared: Dictionary) -> void:
	_world_data = prepared.duplicate(false)
	_asset_scenes = prepared.get("asset_scenes", {}).duplicate()
	_environment_resources = prepared.get("environment_resources", {}).duplicate()
	_atlas_destination_id = StringName(str(prepared.get("atlas_destination_id", "")))
	_build_static_world_nodes()
	_build_runner()


func _ready() -> void:
	if _activation_requested and not _activation_complete:
		await _publish_after_scene_swap()


func _physics_process(_delta: float) -> void:
	if not _activation_complete or not is_instance_valid(streamer):
		return
	if _focus_overridden:
		streamer.update_interest(_streaming_focus)
	elif _runner_read != null and _runner_read.is_available():
		streamer.update_interest(_runner_read.get_world_position())


func stage_world() -> SHWorldFormat.Result:
	var manifest: Dictionary = _world_data.get("manifest", {})
	var chunks: Dictionary = _world_data.get("chunks", {})
	if manifest.is_empty() or chunks.is_empty() or chunks.size() > MAX_STAGE_CELLS:
		return _fail_stage(&"world_runtime_limit", "Runtime terrain staging requires 1 to %d indexed cells." % MAX_STAGE_CELLS)
	if not _world_data.get("environment_resources", {}) is Dictionary \
			or not _environment_resources.has("terrain_assets") \
			or not _environment_resources.has("terrain_material"):
		return _fail_stage(&"missing_environment_asset", "A registered woodland terrain preset is incomplete.")
	if not is_instance_valid(runner):
		return _fail_stage(&"runner_unavailable", "The trusted shared Chibi runner could not be staged.")
	if not await _build_terrain(chunks):
		return _fail_stage(&"terrain_unavailable", "Terrain3D could not stage the validated height regions.")
	_build_streamer(chunks)
	var initial_cells := _initial_interest_cells(chunks, _spawn_position(manifest))
	if not await _wait_for_cells_ready(initial_cells):
		return _fail_stage(&"chunk_unavailable", "One or more validated placement cells could not become physics ready.")
	await get_tree().physics_frame
	await get_tree().physics_frame
	if not _validate_spawn_support(manifest):
		return _fail_stage(&"spawn_unavailable", "The authored spawn is not supported by clear terrain collision.")
	return SHWorldFormat.Result.success({
		"root": self,
		"identity": {
			"level_id": manifest.level_id,
			"revision_id": manifest.revision_id,
			"display_name": manifest.display_name,
		},
		"focus_position": _spawn_position(manifest),
		"world_session": null,
	})


func stage_error_code() -> StringName:
	return _stage_error_code


func stage_error_detail() -> String:
	return _stage_error_detail


## Starts the game-owned session after SceneTree accepted this root as the new
## current scene. Candidate staging never opens a SaveHub scope.
func request_publication() -> void:
	_activation_requested = true
	process_mode = Node.PROCESS_MODE_INHERIT
	request_ready()


## Keeps the private physics world alive until Terrain3D has rebuilt its
## native collision bodies in the published SceneTree world.
func retain_staging_world_host(host: SubViewport) -> void:
	_staging_world_host = host


func is_publication_ready() -> bool:
	return _activation_complete and is_instance_valid(world_session) \
		and world_session.is_running()


func is_publication_stage_valid() -> bool:
	return not _activation_complete and is_inside_tree() \
		and is_instance_valid(runner) and is_instance_valid(terrain) \
		and is_instance_valid(streamer) and world_session == null


func set_streaming_focus(world_position: Vector3) -> bool:
	if not world_position.is_finite() or not is_instance_valid(streamer):
		return false
	_streaming_focus = world_position
	_focus_overridden = true
	streamer.update_interest(world_position)
	streaming_focus_changed.emit(world_position)
	return true


func restore_runner_streaming_focus() -> bool:
	if _runner_read == null or not _runner_read.is_available() or not is_instance_valid(streamer):
		return false
	_focus_overridden = false
	_streaming_focus = _runner_read.get_world_position()
	streamer.update_interest(_streaming_focus)
	streaming_focus_changed.emit(_streaming_focus)
	return true


func get_streaming_focus() -> Vector3:
	if _focus_overridden:
		return _streaming_focus
	if _runner_read != null and _runner_read.is_available():
		return _runner_read.get_world_position()
	return _streaming_focus


func cell_for_world_position(world_position: Vector3) -> Vector2i:
	return WorldFormatScript.cell_for_position(world_position)


func is_streaming_cell_ready(cell: Vector2i) -> bool:
	return is_instance_valid(streamer) and streamer.is_chunk_ready(cell)


func retain_streaming_cell(cell: Vector2i) -> void:
	if is_instance_valid(streamer):
		streamer.retain_cell(cell)


func release_streaming_cell(cell: Vector2i) -> void:
	if is_instance_valid(streamer):
		streamer.release_cell(cell)


func return_to_atlas(destination_id: StringName = &"", notice: String = "") -> void:
	if not is_instance_valid(_runner_entry.hud):
		return
	var target_id := destination_id if not destination_id.is_empty() else _atlas_destination_id
	_runner_entry.hud.return_to_atlas(target_id, notice)


func _build_static_world_nodes() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = Sky.new()
	var sky_material := ShaderMaterial.new()
	sky_material.shader = SKY_SHADER
	environment.sky.sky_material = sky_material
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.79, 0.84, 0.88, 1.0)
	environment.ambient_light_energy = 0.9
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.fog_enabled = true
	environment.fog_light_color = Color(0.75, 0.83, 0.84, 1.0)
	environment.fog_density = 0.008
	environment.fog_depth_begin = 35.0
	environment.fog_depth_end = 145.0

	var world_environment := WorldEnvironment.new()
	world_environment.name = "WorldEnvironment"
	world_environment.environment = environment
	add_child(world_environment)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation = Vector3(-0.62, 0.54, 0.0)
	sun.light_color = Color(1.0, 0.93, 0.81, 1.0)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	sun.shadow_bias = 0.03
	add_child(sun)

	var fill := DirectionalLight3D.new()
	fill.name = "FillLight"
	fill.rotation = Vector3(0.72, -2.15, 0.0)
	fill.light_color = Color(0.66, 0.79, 0.86, 1.0)
	fill.light_energy = 0.18
	fill.shadow_enabled = false
	add_child(fill)

	world_sky = Node.new()
	world_sky.name = "WorldSky"
	world_sky.set_script(WORLD_SKY_SCRIPT)
	world_sky.set("world_environment", world_environment)
	world_sky.set("sun_light", sun)
	world_sky.set("fill_light", fill)
	world_sky.set("follow_world_clock", true)
	world_sky.set("time_of_day", 17.5)
	world_sky.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(world_sky)


func _build_runner() -> void:
	var manifest: Dictionary = _world_data.get("manifest", {})
	_streaming_focus = _spawn_position(manifest)
	var yaw := deg_to_rad(float(manifest.get("spawn", {}).get("yaw_deg", 0.0)))
	runner = _runner_entry.prepare(_streaming_focus, yaw)
	if runner == null:
		_stage_error_code = &"runner_unavailable"
		_stage_error_detail = "The trusted shared Chibi runner scene could not be instantiated."
		return
	_runner_read = runner.get_read_view()


func _build_terrain(chunks: Dictionary) -> bool:
	if not ClassDB.class_exists("Terrain3D") or not ClassDB.class_exists("Terrain3DRegion"):
		return false
	terrain = ClassDB.instantiate("Terrain3D") as Node3D
	if terrain == null:
		return false
	terrain.name = "Terrain"
	terrain.set("region_size", TERRAIN_REGION_SIZE)
	terrain.set("vertex_spacing", TERRAIN_VERTEX_SPACING)
	terrain.set("assets", _environment_resources.terrain_assets)
	terrain.set("material", _environment_resources.terrain_material.duplicate(true))
	terrain.set("collision_mode", ClassDB.class_get_integer_constant("Terrain3DCollision", "FULL_GAME"))
	terrain.set("collision_shape_size", 16)
	terrain.set("collision_radius", 128.0)
	terrain.set("collision_layer", 1)
	terrain.set("collision_mask", TERRAIN_COLLISION_MASK)
	add_child(terrain)
	await get_tree().process_frame
	terrain.set("region_size", TERRAIN_REGION_SIZE)
	terrain.set("vertex_spacing", TERRAIN_VERTEX_SPACING)
	var terrain_data: Object = terrain.get("data")
	if terrain_data == null:
		return false

	var cells := _sorted_cells(chunks.keys())
	for cell: Vector2i in cells:
		var chunk: Dictionary = chunks[cell]
		var sample_values: Array = chunk.get("height_samples_m", [])
		if sample_values.size() != HEIGHT_SAMPLES_PER_CELL:
			return false
		var height_map := Image.create(TERRAIN_REGION_SIZE, TERRAIN_REGION_SIZE, false, Image.FORMAT_RF)
		for sample_z in TERRAIN_REGION_SIZE:
			for sample_x in TERRAIN_REGION_SIZE:
				var sample_index := sample_z * TERRAIN_REGION_SIZE + sample_x
				height_map.set_pixel(sample_x, sample_z,
					Color(float(sample_values[sample_index]), 0.0, 0.0, 1.0))
		var region := ClassDB.instantiate("Terrain3DRegion") as Resource
		if region == null:
			return false
		region.set("region_size", TERRAIN_REGION_SIZE)
		region.set("location", cell)
		region.set("vertex_spacing", TERRAIN_VERTEX_SPACING)
		region.set("height_map", height_map)
		terrain_data.call("add_region", region, false)
	if terrain_data.call("get_regions_active").size() != chunks.size():
		return false
	terrain_data.call("update_maps")
	terrain_data.call("calc_height_range", true)
	var collision: Object = terrain.get("collision")
	if collision == null or not collision.has_method("build"):
		return false
	collision.call("build")
	return true


func _build_streamer(chunks: Dictionary) -> void:
	_chunk_root = Node3D.new()
	_chunk_root.name = "StreamedPlacementCells"
	add_child(_chunk_root)
	streamer = WorldChunkStreamerScript.new() as WorldChunkStreamer
	streamer.name = "WorldChunkStreamer"
	streamer.load_distance = 96.0
	streamer.unload_distance = 128.0
	add_child(streamer)
	streamer.configure_factory(_chunk_root, _sorted_cells(chunks.keys()),
		Callable(self, "_build_chunk"), CELL_SIZE_M)
	streamer.update_interest(_streaming_focus)


func _build_chunk(cell: Vector2i) -> Node3D:
	if not _world_data.get("chunks", {}).has(cell):
		return null
	var chunk_data: Dictionary = _world_data.chunks[cell]
	var chunk_root := Node3D.new()
	chunk_root.name = "Cell_%d_%d" % [cell.x, cell.y]
	for placement: Dictionary in chunk_data.get("placements", []):
		var asset_id := str(placement.get("asset_id", ""))
		var packed: PackedScene = _asset_scenes.get(asset_id) as PackedScene
		if packed == null:
			chunk_root.free()
			return null
		var instantiated: Node = packed.instantiate()
		if not instantiated is Node3D:
			if is_instance_valid(instantiated):
				instantiated.free()
			chunk_root.free()
			return null
		var instance := instantiated as Node3D
		instance.name = "Placement_%s" % str(placement.placement_id).replace("-", "_")
		instance.set_meta(&"placement_id", str(placement.placement_id))
		instance.set_meta(&"asset_id", asset_id)
		var local_position: Array = placement.position_m
		var quaternion: Array = placement.rotation_xyzw
		instance.position = Vector3(float(local_position[0]), float(local_position[1]), float(local_position[2]))
		instance.quaternion = Quaternion(float(quaternion[0]), float(quaternion[1]),
			float(quaternion[2]), float(quaternion[3])).normalized()
		var uniform_scale := float(placement.scale)
		instance.scale = Vector3.ONE * uniform_scale
		if asset_id == "station.balance_beam" and placement.overrides.has("beam_length"):
			instance.set("beam_length", float(placement.overrides.beam_length))
		chunk_root.add_child(instance)
	return chunk_root


func _wait_for_cells_ready(cells: Array[Vector2i]) -> bool:
	if not is_instance_valid(streamer):
		return false
	var deadline := Time.get_ticks_msec() + 20_000
	while Time.get_ticks_msec() < deadline:
		var ready_count := 0
		for cell: Vector2i in cells:
			if streamer.is_chunk_ready(cell):
				ready_count += 1
			elif streamer.has_chunk_failed(cell):
				return false
		if ready_count == cells.size():
			return true
		await get_tree().process_frame
	return false


func _initial_interest_cells(chunks: Dictionary, focus_position: Vector3) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	if not is_instance_valid(streamer):
		return cells
	var radius := maxf(streamer.load_distance, CELL_SIZE_M)
	for cell: Vector2i in _sorted_cells(chunks.keys()):
		var center_x := (float(cell.x) + 0.5) * CELL_SIZE_M
		var center_z := (float(cell.y) + 0.5) * CELL_SIZE_M
		var distance := Vector2(focus_position.x - center_x, focus_position.z - center_z).length()
		if cell == cell_for_world_position(focus_position) or distance <= radius:
			cells.append(cell)
	return cells


func _validate_spawn_support(manifest: Dictionary) -> bool:
	if not is_instance_valid(runner) or not is_instance_valid(terrain):
		return false
	var spawn := _spawn_position(manifest)
	var terrain_data: Object = terrain.get("data")
	if terrain_data == null:
		return false
	var surface_height := float(terrain_data.call("get_surface_height", Vector3(spawn.x, 0.0, spawn.z)))
	if not is_finite(surface_height) or spawn.y < surface_height + 0.5:
		return false
	var viewport: Viewport = get_viewport()
	var world := viewport.find_world_3d() if is_instance_valid(viewport) else null
	if world == null:
		return false
	return _runner_entry.has_spawn_support(
		world.direct_space_state, spawn, surface_height, TERRAIN_COLLISION_MASK
	)


func _publish_after_scene_swap() -> void:
	if _activation_complete:
		return
	var manifest: Dictionary = _world_data.manifest
	var collision: Object = terrain.get("collision") if is_instance_valid(terrain) else null
	if collision != null and collision.has_method("build"):
		collision.call("build")
	var chunks: Dictionary = _world_data.get("chunks", {})
	streamer.configure_factory(_chunk_root, _sorted_cells(chunks.keys()),
		Callable(self, "_build_chunk"), CELL_SIZE_M)
	streamer.update_interest(_spawn_position(manifest))
	var initial_cells := _initial_interest_cells(chunks, _spawn_position(manifest))
	if not await _wait_for_cells_ready(initial_cells):
		_stage_error_code = &"chunk_unavailable"
		_stage_error_detail = "Validated placement cells could not be restored after scene publication."
		push_error(_stage_error_detail)
		return
	await get_tree().physics_frame
	await get_tree().physics_frame
	if not _validate_spawn_support(manifest):
		_stage_error_code = &"spawn_unavailable"
		_stage_error_detail = "Spawn support failed after the staged terrain entered the active physics world."
		push_error(_stage_error_detail)
		return
	if not is_in_group("world_time_level"):
		add_to_group("world_time_level")
	_runner_entry.mount(self)
	terrain.set("clipmap_target", NodePath("../Runner/MainCamera3D"))
	world_session = LIVING_WORLD_SCRIPT.open(self, StringName(str(manifest.level_id)), runner, true)
	if is_instance_valid(world_sky):
		world_sky.process_mode = Node.PROCESS_MODE_INHERIT
		world_sky.call("bind_level", _runner_entry.camera, _runner_entry.input, _runner_entry.hud)
	_runner_entry.activate()
	_activation_complete = is_instance_valid(world_session) and world_session.is_running()
	_focus_overridden = false
	streamer.update_interest(_runner_read.get_world_position())
	if _activation_complete:
		_release_staging_world_host_after_physics()


func _release_staging_world_host_after_physics() -> void:
	var host := _staging_world_host
	if not is_instance_valid(host):
		_staging_world_host = null
		return
	await get_tree().physics_frame
	if is_instance_valid(host) and host.is_inside_tree():
		host.queue_free()
	_staging_world_host = null


func _spawn_position(manifest: Dictionary) -> Vector3:
	var spawn: Dictionary = manifest.get("spawn", {})
	var position: Array = spawn.get("position_m", [0.0, 1.5, 0.0])
	if position.size() != 3:
		return Vector3.ZERO
	return Vector3(float(position[0]), float(position[1]), float(position[2]))


func _sorted_cells(keys: Array) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for key: Variant in keys:
		if key is Vector2i:
			cells.append(key)
	cells.sort_custom(func(left: Vector2i, right: Vector2i) -> bool:
		if left.x == right.x:
			return left.y < right.y
		return left.x < right.x
	)
	return cells


func _fail_stage(code: StringName, detail: String) -> SHWorldFormat.Result:
	_stage_error_code = code
	_stage_error_detail = detail
	return SHWorldFormat.Result.failure(code, detail)
