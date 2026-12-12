class_name FirstStepsValleyController
extends Node3D

## Sends Chibi back to the Valley entrance if they fall out.

const LevelProgressProvider := preload("res://ui/hud/journal_level_progress_provider.gd")
const ReliefSurfaceShader := preload("res://levels/first_steps/terrain/materials/relief_surface_shader.gd")
const WaterCausticSurfaceShader := preload("res://levels/first_steps/terrain/materials/water_caustic_surface_shader.gd")
const FootprintSurfaceShader := preload("res://levels/first_steps/terrain/materials/footprint_surface_shader.gd")
const ValleyFootsteps := preload("res://levels/first_steps/terrain/valley_footsteps.gd")
const BoulderMossResponse := preload("res://levels/first_steps/environment/scripts/boulder_moss_response.gd")
const WorldChunkStreamer := preload("res://features/world_streaming/world_chunk_streamer.gd")
const LanRegionSessionScript := preload("res://features/network/session_lan/lan_region_session.gd")
const CHUNK_INDEX_PATH := "res://config/first_steps_chunks.json"
const WATER_CAUSTIC_RECEIVER_GROUP: StringName = &"water_caustic_receivers"
const DEVELOPER_START_GROUP: StringName = &"first_steps_developer_starts"
const DEFAULT_CAMERA_PITCH := -0.22

@export var runner_path: NodePath = NodePath("ChibiRunner")
@export var safe_spawn_path: NodePath = NodePath("SafeSpawn")
@export var terrain_path: NodePath = NodePath("GroveTerrain")
@export_range(-100.0, 0.0, 0.5) var fall_limit_y: float = -24.0
@export var chunk_streaming_enabled: bool = true
@export_group("Developer start")
@export var developer_section_start_path: NodePath = NodePath("DeveloperStarts/NeutralReviewStart")
@export var developer_section_start_enabled: bool = true
@export_group("Water caustics")
@export var water_body_path: NodePath = NodePath("CreekWater")

@export_group("Player-centered terrain relief")
@export var relief_enabled: bool = true
@export_range(1, 6, 1) var relief_tessellation_level: int = 6

## This visit's world session, created in _ready() and freed with the level. Pass it down; never look it up.
var world_session: WorldSession

var _runner: ParkourController
var _camera_ctrl: ChibiCameraController
var _touch_hud: TouchControlsHUD
var _safe_spawn: Marker3D
var _developer_starts: Dictionary[StringName, Node3D] = {}
var _journal_progress_provider: LevelProgressProvider
var _chunk_streamer: WorldChunkStreamer
var _chunk_paths: Dictionary[Vector2i, String] = {}
var lan_session: LanRegionSession
var _unavailable_chunk_alerted_cells: Dictionary[Vector2i, bool] = {}


func _get_terrain() -> Terrain3D:
	var terrain := get_node_or_null(terrain_path) as Terrain3D
	if terrain == null and terrain_path != NodePath("CreekTerrain"):
		terrain = get_node_or_null("CreekTerrain") as Terrain3D
	return terrain


func _enter_tree() -> void:
	var creek_terrain := _get_terrain()
	if creek_terrain != null:
		creek_terrain.collision_mode = Terrain3DCollision.FULL_GAME
		if creek_terrain.material != null:
			creek_terrain.material = creek_terrain.material.duplicate() as Terrain3DMaterial


func _ready() -> void:
	_runner = get_node_or_null(runner_path) as ParkourController
	if _runner != null:
		_camera_ctrl = _runner.camera_ctrl
		_touch_hud = _runner.touch_hud
		var world_sky := get_node_or_null("WorldSky") as WorldSky
		if world_sky != null:
			world_sky.bind_level(_camera_ctrl, _runner.chibi_input, _touch_hud)
		var opening_framing := get_node_or_null("OpeningFraming") as GroveOpeningFraming
		if opening_framing != null:
			opening_framing.bind_camera_ctrl(_camera_ctrl)
	world_session = LivingWorld.open(self, &"first_steps", _runner, true)
	# The playable valley uses physics for ground queries. Terrain3D's 2×2
	# mouse-picking viewport cannot render the creek's screen-space refraction.
	var creek_terrain := _get_terrain()
	var mouse_viewport := creek_terrain.get_node_or_null("MouseViewport") as SubViewport \
		if creek_terrain != null else null
	if mouse_viewport != null:
		mouse_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_journal_progress_provider = LevelProgressProvider.new("First Steps Valley")
	_safe_spawn = get_node_or_null(safe_spawn_path) as Marker3D
	if _runner == null:
		push_error("First Steps Valley could not find its ChibiRunner.")
	else:
		_runner.expression_director.prepare_shared_transitions()
	if _safe_spawn == null:
		push_error("First Steps Valley could not find its SafeSpawn marker.")
	elif is_instance_valid(_camera_ctrl):
		_camera_ctrl.yaw = _safe_spawn.global_transform.basis.get_euler().y
		_camera_ctrl.pitch = DEFAULT_CAMERA_PITCH
		_camera_ctrl.reset_after_teleport()
	_bind_developer_starts()
	if chunk_streaming_enabled:
		_setup_chunk_streaming()
	_setup_lan_session()
	_configure_terrain_relief()
	var use_stock_terrain_shader := _requires_stock_terrain_shader()
	var terrain_material: Terrain3DMaterial
	if creek_terrain != null:
		terrain_material = creek_terrain.material as Terrain3DMaterial
	var footsteps_ready := _runner != null and creek_terrain != null
	var surface_impressions_enabled := footsteps_ready and not use_stock_terrain_shader
	if surface_impressions_enabled:
		surface_impressions_enabled = FootprintSurfaceShader.install(
			creek_terrain.material, creek_terrain.tessellation_level > 0
		)
	if use_stock_terrain_shader and terrain_material != null:
		# The Fold5 Adreno 740 fails to link Terrain3D's patched surface shader.
		# Keep its generated terrain shader and leave footstep particles enabled below.
		terrain_material.shader_override_enabled = false
		print("First Steps Valley: generated Terrain3D surface shader enabled for ",
			RenderingServer.get_video_adapter_name())
	if _runner != null:
		var boulder_moss := BoulderMossResponse.new()
		boulder_moss.name = "BoulderMossResponse"
		add_child(boulder_moss)
		boulder_moss.setup(self, _runner)
	_configure_water_caustics(not use_stock_terrain_shader)
	if footsteps_ready and (surface_impressions_enabled or use_stock_terrain_shader):
		var footsteps := ValleyFootsteps.new()
		footsteps.name = "ValleyFootsteps"
		add_child(footsteps)
		footsteps.setup(_runner, creek_terrain, surface_impressions_enabled)
	if is_instance_valid(_touch_hud):
		_touch_hud.bind_journal_level_progress(_journal_progress_provider)
		_bind_journal_map()


func _bind_journal_map() -> void:
	var geometry := LevelMapGeometry.load_for_scene(scene_file_path)
	var pins: Array[Dictionary] = []
	if _safe_spawn != null:
		pins.append({
			"id": &"trailhead",
			"label": "Trailhead",
			"position": to_local(_safe_spawn.global_position),
			"kind": &"return",
		})
	if geometry != null:
		pins.append_array(geometry.landmarks)
	_touch_hud.bind_level_map(
		geometry, "First Steps Valley", pins, Callable(), _runner.get_map_character_marker.bind(self)
	)


func _requires_stock_terrain_shader() -> bool:
	if OS.get_name() != "Android":
		return false
	var adapter_name := RenderingServer.get_video_adapter_name().to_lower().replace("(tm)", " ")
	adapter_name = adapter_name.strip_edges()
	return adapter_name.begins_with("adreno ") and adapter_name.ends_with(" 740") \
		and RenderingServer.get_current_rendering_method().to_lower() == "mobile" \
		and RenderingServer.get_current_rendering_driver_name().to_lower() == "vulkan"


func _configure_terrain_relief() -> void:
	var creek_terrain := _get_terrain()
	if creek_terrain == null:
		push_error("First Steps Valley could not find its Terrain3D node.")
		return
	if _runner != null:
		creek_terrain.clipmap_target = _runner

	# Keep native displacement off on mobile until it has been checked on devices.
	var is_mobile_device := OS.get_name() in ["Android", "iOS"]
	var use_relief := relief_enabled and not is_mobile_device
	var level := relief_tessellation_level if use_relief else 0
	creek_terrain.tessellation_level = level
	if use_relief:
		var terrain_material := creek_terrain.material as Terrain3DMaterial
		if terrain_material == null:
			push_error("First Steps Valley could not configure terrain relief lighting: Terrain3D has no Terrain3DMaterial.")
			return
		if ReliefSurfaceShader.install(terrain_material):
			terrain_material.set_shader_param("relief_lighting_strength", 1.0)


func _configure_water_caustics(terrain_surface_enabled: bool) -> void:
	if water_body_path.is_empty():
		return
	var creek_terrain := _get_terrain()
	if creek_terrain == null:
		push_error("First Steps Valley could not find its Terrain3D node for water caustics.")
		return
	var water := get_node_or_null(water_body_path) as WaterBody3D
	if water == null:
		push_error("First Steps Valley could not find its CreekWater body for water caustics.")
		return
	var terrain_material := creek_terrain.material as Terrain3DMaterial
	if terrain_material == null:
		push_error("First Steps Valley Terrain3D has no Terrain3DMaterial for water caustics.")
		return
	if terrain_surface_enabled:
		if not WaterCausticSurfaceShader.install(terrain_material):
			return
		# WaterBody3D owns the shared outline, depth, bounds, and profile uniforms. Registering
		# Terrain3DMaterial through the same receiver API keeps them in sync if the body moves.
		water.register_caustic_receiver(terrain_material)
	# Keep the independent caustic receivers on mesh props even when Terrain3D uses
	# its generated surface shader on the Fold5 Adreno 740 Vulkan Mobile path.
	var configured_mesh_ids: Dictionary = {}
	for receiver_root in get_tree().get_nodes_in_group(WATER_CAUSTIC_RECEIVER_GROUP):
		if not is_ancestor_of(receiver_root):
			continue
		_configure_caustic_meshes(receiver_root, water, configured_mesh_ids)


func _configure_caustic_meshes(node: Node, water: WaterBody3D, configured_mesh_ids: Dictionary) -> void:
	if node is MeshInstance3D:
		var mesh_instance := node as MeshInstance3D
		var instance_id := mesh_instance.get_instance_id()
		if not configured_mesh_ids.has(instance_id):
			configured_mesh_ids[instance_id] = true
			var existing_material := mesh_instance.material_override
			if existing_material == null and mesh_instance.mesh != null and mesh_instance.mesh.get_surface_count() > 0:
				existing_material = mesh_instance.get_surface_override_material(0)
				if existing_material == null:
					existing_material = mesh_instance.mesh.surface_get_material(0)
			var already_uses_water_caustics := false
			if existing_material is ShaderMaterial:
				var existing_shader := (existing_material as ShaderMaterial).shader
				already_uses_water_caustics = existing_shader != null and existing_shader.code.contains("water_caustic_light")
			if already_uses_water_caustics:
				water.register_caustic_receiver(existing_material)
			else:
				water.configure_caustic_receiver(mesh_instance)
	for child in node.get_children():
		_configure_caustic_meshes(child, water, configured_mesh_ids)


func _physics_process(_delta: float) -> void:
	if _runner == null or _safe_spawn == null:
		return
	if OS.is_debug_build() and developer_section_start_enabled:
		for action in _developer_starts:
			if Input.is_action_just_pressed(action, true):
				start_at_developer_section(action)
				break
	var runner_read_view := _runner.get_read_view()
	var runner_position := runner_read_view.get_world_position()
	if runner_position.y <= fall_limit_y:
		_recover_from_fall()
	if _chunk_streamer != null:
		_chunk_streamer.update_interest(runner_read_view.get_world_position())


func _recover_from_fall() -> void:
	_teleport_runner(_safe_spawn.global_transform, DEFAULT_CAMERA_PITCH)


## Debug-only station starts are authored directly on DeveloperStart markers.
func start_at_developer_section(action: StringName = &"debug_zone_1") -> void:
	if not developer_section_start_enabled or not OS.is_debug_build() or _runner == null:
		return
	var marker: Node3D = _developer_starts.get(action)
	if action == &"debug_zone_1":
		var configured_marker := get_node_or_null(developer_section_start_path) as Node3D
		if configured_marker != null:
			marker = configured_marker
	if not is_instance_valid(marker):
		return
	_teleport_runner(marker.global_transform, float(marker.get_meta("camera_pitch", DEFAULT_CAMERA_PITCH)))


func _bind_developer_starts() -> void:
	for node in get_tree().get_nodes_in_group(DEVELOPER_START_GROUP):
		if not (node is Node3D) or not is_ancestor_of(node):
			continue
		_register_developer_start(node as Node3D)


func _register_developer_start(marker: Node3D) -> void:
	if not is_instance_valid(marker):
		return
	var action := StringName(marker.get_meta("developer_action", ""))
	if action != &"" and InputMap.has_action(action):
		_developer_starts[action] = marker


func _teleport_runner(spawn_transform: Transform3D, camera_pitch: float) -> void:
	_runner.reset_for_respawn(spawn_transform.origin)
	var spawn_rotation := spawn_transform.basis.get_euler()
	_runner.global_rotation = spawn_rotation
	_runner.reset_physics_interpolation()
	if is_instance_valid(_camera_ctrl):
		_camera_ctrl.yaw = spawn_rotation.y
		_camera_ctrl.pitch = camera_pitch
		_camera_ctrl.reset_after_teleport()


func _setup_chunk_streaming() -> void:
	var config := _read_chunk_index()
	if config.is_empty():
		return
	var chunk_size := float(config.get("cell_size_m", 64.0))
	var load_distance := float(config.get("load_distance_m", minf(44.0, chunk_size * 0.70)))
	var unload_distance := float(config.get("unload_distance_m", minf(60.0, chunk_size * 0.95)))
	if not is_finite(load_distance) or not is_finite(unload_distance) \
			or load_distance <= 0.0 or unload_distance <= load_distance:
		push_error("First Steps chunk distances must satisfy 0 < load_distance_m < unload_distance_m.")
		return
	var chunk_values: Variant = config.get("gameplay_chunks", {})
	if not (chunk_values is Dictionary):
		push_error("First Steps chunk index has no gameplay_chunks map.")
		return
	for key: String in chunk_values:
		var parts := key.split(",")
		if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
			push_error("Invalid First Steps chunk cell key: %s" % key)
			continue
		var path := str(chunk_values[key])
		if path.begins_with("res://"):
			_chunk_paths[Vector2i(parts[0].to_int(), parts[1].to_int())] = path
		else:
			push_error("Chunk paths must be res:// paths so they work in exports: %s" % path)
	if _chunk_paths.is_empty():
		return
	var chunk_root := Node3D.new()
	chunk_root.name = "RuntimeChunks"
	add_child(chunk_root)
	_chunk_streamer = WorldChunkStreamer.new()
	_chunk_streamer.name = "WorldChunkStreamer"
	_chunk_streamer.load_distance = load_distance
	_chunk_streamer.unload_distance = unload_distance
	_chunk_streamer.configure(chunk_root, _chunk_paths, chunk_size)
	_chunk_streamer.chunk_activated.connect(_on_chunk_activated)
	_chunk_streamer.chunk_failed.connect(_on_chunk_failed)
	add_child(_chunk_streamer)
	var runner_read_view: ChibiRunnerReadView
	if _runner != null:
		runner_read_view = _runner.get_read_view()
	var interest_position := runner_read_view.get_world_position() if runner_read_view != null else global_position
	_chunk_streamer.update_interest(interest_position)


func _setup_lan_session() -> void:
	if _runner == null or _safe_spawn == null:
		return
	var session := LanRegionSessionScript.new() as LanRegionSession
	session.name = "LanSession"
	add_child(session)
	if session.configure(_runner, _camera_ctrl, _touch_hud,
			&"first_steps", _safe_spawn.global_transform):
		lan_session = session
		if session.is_guest_session():
			world_session.role = WorldSession.Role.GUEST
		if is_instance_valid(_touch_hud):
			_touch_hud.set_level_map_companion_marker_provider(
				Callable(session, &"companion_marker_snapshot")
			)
		var director := get_node_or_null("GroveMorningDirector")
		if director != null and director.has_method("bind_lan_session"):
			director.call("bind_lan_session", session)
	else:
		push_warning("First Steps could not initialize its optional LAN presence session.")
		session.queue_free()


func _read_chunk_index() -> Dictionary:
	if not FileAccess.file_exists(CHUNK_INDEX_PATH):
		push_error("First Steps chunk index is missing: %s" % CHUNK_INDEX_PATH)
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(CHUNK_INDEX_PATH))
	if not (parsed is Dictionary):
		push_error("First Steps chunk index is not a JSON object.")
		return {}
	return parsed


func _on_chunk_activated(cell: Vector2i, chunk: Node3D) -> void:
	var water := get_node_or_null(water_body_path) as WaterBody3D
	if water != null:
		var configured_mesh_ids: Dictionary = {}
		for receiver_root in get_tree().get_nodes_in_group(WATER_CAUSTIC_RECEIVER_GROUP):
			if chunk.is_ancestor_of(receiver_root):
				_configure_caustic_meshes(receiver_root, water, configured_mesh_ids)


func _on_chunk_failed(cell: Vector2i, reason: String) -> void:
	push_warning("First Steps Valley could not activate chunk %s: %s" % [cell, reason])
	if _chunk_streamer == null or not _chunk_streamer.is_chunk_unavailable(cell):
		return
	if _unavailable_chunk_alerted_cells.has(cell):
		return
	_unavailable_chunk_alerted_cells[cell] = true
	if is_instance_valid(_touch_hud):
		_touch_hud.show_chunk_unavailable_alert()


## Wait until a streamed cell has been attached and confirmed by the physics server.
func ensure_streamed_cell_ready(cell: Vector2i, max_frames: int = 240) -> bool:
	if _chunk_streamer == null or not _chunk_paths.has(cell):
		return false
	_chunk_streamer.retain_cell(cell)
	var runner_read_view: ChibiRunnerReadView
	if _runner != null:
		runner_read_view = _runner.get_read_view()
	var interest_position := runner_read_view.get_world_position() if runner_read_view != null else global_position
	_chunk_streamer.update_interest(interest_position)
	var ready := await _wait_for_streamed_cell_ready(cell, max_frames)
	_chunk_streamer.release_cell(cell)
	if _runner != null and runner_read_view != null:
		_chunk_streamer.update_interest(runner_read_view.get_world_position())
	return ready


func _wait_for_streamed_cell_ready(cell: Vector2i, max_frames: int) -> bool:
	var cells: Array[Vector2i] = [cell]
	return await _wait_for_streamed_cells_ready(cells, max_frames)


## Retain the destination's full runner footprint while a console teleport loads and validates it.
## The caller must finish the returned scope on every success and failure path.
func begin_teleport_destination(position: Vector3, footprint_radius: float) -> Dictionary:
	if not position.is_finite() or not is_finite(footprint_radius) or footprint_radius < 0.0:
		return {"ok": false, "reason": "The destination coordinates are unavailable."}
	var availability := is_teleport_destination_available(position, footprint_radius)
	if not bool(availability.get("ok", false)):
		return availability
	if _chunk_streamer == null:
		return {"ok": true, "cells": []}
	var radius := maxf(footprint_radius, 0.0)
	var minimum := _chunk_streamer.cell_for_position(position - Vector3(radius, 0.0, radius))
	var maximum := _chunk_streamer.cell_for_position(position + Vector3(radius, 0.0, radius))
	var cells: Array[Vector2i] = []
	for x in range(minimum.x, maximum.x + 1):
		for z in range(minimum.y, maximum.y + 1):
			var cell := Vector2i(x, z)
			# Gameplay chunks are sparse views over continuous Terrain3D collision. A missing
			# chunk entry means there is no streamed scene to retain for that cell.
			if _chunk_paths.has(cell):
				cells.append(cell)
	for cell in cells:
		_chunk_streamer.retain_cell(cell)
	_chunk_streamer.update_interest(_runner.global_position if _runner != null else global_position)
	return {"ok": true, "cells": cells}


## Check whether every corner of the standing footprint lies on resident Terrain3D regions.
func is_teleport_destination_available(position: Vector3, footprint_radius: float) -> Dictionary:
	if not position.is_finite() or not is_finite(footprint_radius) or footprint_radius < 0.0:
		return {"ok": false, "reason": "The destination coordinates are unavailable."}
	var terrain := _get_terrain()
	if terrain == null or terrain.data == null:
		return {"ok": false, "reason": "The Valley terrain is unavailable."}
	var region_locations: Array[Vector2i] = terrain.data.get_region_locations()
	var radius := maxf(footprint_radius, 0.0)
	for x_offset in [-radius, 0.0, radius]:
		for z_offset in [-radius, 0.0, radius]:
			var point := Vector3(position.x + float(x_offset), 0.0, position.z + float(z_offset))
			var region: Vector2i = terrain.data.get_region_location(point)
			if not region_locations.has(region):
				return {"ok": false, "reason": "That destination is outside the available Valley terrain."}
	return {"ok": true, "reason": ""}


## Wait for all retained destination cells to finish their physics readiness step.
func wait_for_teleport_destination(cells: Array[Vector2i], max_frames: int = 240) -> bool:
	if cells.is_empty():
		return true
	return await _wait_for_streamed_cells_ready(cells, max_frames)


## Refresh position interest before releasing destination leases so the new runner cell remains loaded.
func finish_teleport_destination(cells: Array[Vector2i], runner_position: Vector3) -> void:
	if _chunk_streamer == null:
		return
	_chunk_streamer.update_interest(runner_position)
	for cell in cells:
		_chunk_streamer.release_cell(cell)
	_chunk_streamer.update_interest(runner_position)


func _wait_for_streamed_cells_ready(cells: Array[Vector2i], max_frames: int) -> bool:
	if _chunk_streamer == null or max_frames <= 0:
		return false
	for cell in cells:
		if not _chunk_paths.has(cell):
			return false
	for _frame in range(max_frames):
		var all_ready := true
		for cell in cells:
			if _chunk_streamer.has_chunk_failed(cell):
				return false
			if not _chunk_streamer.is_chunk_ready(cell):
				all_ready = false
		if all_ready:
			return true
		await get_tree().process_frame
	for cell in cells:
		if not _chunk_streamer.is_chunk_ready(cell):
			return false
	return true


func get_streamed_chunk_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	if _chunk_streamer == null:
		return cells
	for cell in _chunk_paths:
		if _chunk_streamer.is_chunk_ready(cell):
			cells.append(cell)
	cells.sort()
	return cells


func get_streamed_chunk(cell: Vector2i) -> Node3D:
	return _chunk_streamer.get_chunk(cell) if _chunk_streamer != null else null
