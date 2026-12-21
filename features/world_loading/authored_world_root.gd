class_name AuthoredWorldRoot
extends Node3D
## Runtime composition of one validated authored revision. The candidate can
## be built in an isolated SubViewport and published as the SceneTree's main
## scene only after its terrain, stream cells, and spawn have been checked.

signal streaming_focus_changed(world_position: Vector3)
signal authoring_context_changed(context: Dictionary)

const CELL_SIZE_M := 64.0
const HEIGHT_SAMPLES_PER_CELL := 4096
const TERRAIN_REGION_SIZE := 64
const TERRAIN_VERTEX_SPACING := 1.0
const TERRAIN_COLLISION_MASK := 1
const DESIGNER_SELECTION_COLLISION_LAYER := 1 << 19
const MAX_STAGE_CELLS := 64

const RunnerLevelEntry := preload("res://features/world_loading/adaptive_world_entry.gd")
const DeveloperBuild := preload("res://features/building/developer_build.gd")
const SKY_SHADER: Shader = preload("res://features/sky/world_sky.gdshader")
const WORLD_SKY_SCRIPT: Script = preload("res://features/sky/world_sky.gd")
const INTERACTIVE_MEADOW_SCRIPT: Script = preload("res://features/vegetation/interactive_meadow/interactive_meadow.gd")
const PLANT_RESPONSE_SCRIPT: Script = preload("res://features/vegetation/plant_response/plant_proximity_response.gd")
const LIVING_WORLD_SCRIPT: Script = preload("res://features/living_world/living_world.gd")
const WorldChunkStreamerScript: Script = preload("res://features/world_streaming/world_chunk_streamer.gd")
const WorldFormatScript: Script = preload("res://addons/sh_world_format/world_format.gd")
const WorldAuthoringEditsScript: Script = preload("res://features/world_authoring/edits/world_authoring_edits.gd")
const WorldAuthoringFeatureAdapterScript: Script = preload("res://features/world_authoring/world_authoring_feature_adapter.gd")
const TerrainAuthoringAdapterScript: Script = preload("res://features/terrain/authoring/terrain_authoring_adapter.gd")
const TerrainWaterRuntimeScript: Script = preload("res://features/water/authoring/authored_terrain_water_runtime.gd")
const Terrain3DAdapterScript: Script = preload("res://addons/sh_terrain/terrain3d_adapter.gd")
const TerrainBrushScript: Script = preload("res://addons/sh_terrain/brush.gd")
const WorldFixtureRuntimeScript: Script = preload("res://features/world_editor/fixtures/world_fixture_runtime.gd")
const WorldAuthoringServiceScript: Script = preload("res://features/world_authoring/world_authoring_service.gd")
const WorldAuthoringPlaytestScript: Script = preload("res://features/world_authoring/world_authoring_playtest.gd")
const WorldSaveServiceScript: Script = preload("res://features/living_world/world_save_service.gd")
const PaintedGrass := preload("res://features/vegetation/painted_grass/painted_grass_runtime.gd")
const GrassImpact := preload("res://features/vegetation/grass_impact/runner_grass_impact.gd")
const AmbientBreeze := preload("res://features/environment/woodland/ambient_breeze.gd")


class AuthoringAuthority extends RefCounted:
	var owner_id := 0
	var actor_id: StringName = &""
	var actor_kind: StringName = &"developer"

	func _init(root_id: int, stable_actor_id: StringName = &"local_editor",
			kind: StringName = &"developer") -> void:
		owner_id = root_id
		actor_id = stable_actor_id
		actor_kind = kind

var world_session: WorldSession
var _developer_build: DeveloperBuild
var runner: Node3D
var plant_proximity_response: PlantProximityResponse
var streamer: WorldChunkStreamer
var terrain: Node3D
var terrain_water_runtime: AuthoredTerrainWaterRuntime
var world_sky: Node
var authoring_service: WorldAuthoringService
var fixture_runtime: WorldFixtureRuntime

var _world_data: Dictionary = {}
var _render_snapshot: Dictionary = {}
var _terrain_baseline_snapshot: Dictionary = {}
var _terrain_seed_revision_id := ""
var _runner_entry: Variant = RunnerLevelEntry.new()
var _runner_read: RefCounted
var _asset_scenes: Dictionary = {}
var _environment_resources: Dictionary = {}
var _chunk_root: Node3D
var _grass_inputs: PaintedGrass.Inputs
var _atlas_destination_id: StringName = &""
var _activation_requested := false
var _activation_complete := false
var _streaming_focus := Vector3.ZERO
var _focus_overridden := false
var _stage_error_code: StringName = &"ok"
var _stage_error_detail := ""
var _staging_world_host: SubViewport
var _source_kind: StringName = &""
var _revision_source_kind: StringName = &""
var _revision_head: WorldRevisionStore.Head
var _working_head: WorldRevisionStore.Head
var _revision_store: WorldRevisionStore
var _persistent_edits: WorldAuthoringEdits
var _active_edits: WorldAuthoringEdits
var _observed_edits: WorldAuthoringEdits
var _authoring_feature_adapters: Dictionary = {}
var _edit_authority: AuthoringAuthority
var _authoring_setup_error := ""
var _fixture_runtime_setup_error := ""
var _readiness_hold_serial := 1
var _readiness_holds: Dictionary = {}
var _handoff_serial := 1
var _handoff_leases: Dictionary = {}
var _committing_handoff_id := 0
var _playtest: WorldAuthoringPlaytest
var _playtest_head: WorldRevisionStore.Head
var _playtest_source_kind: StringName = &""
var _playtest_start_assets: Dictionary = {}
var _pre_playtest_snapshot: Dictionary = {}
var _pre_playtest_assets: Dictionary = {}
var _pre_playtest_runner_state: Dictionary = {}
var _pre_playtest_session_process_mode := Node.PROCESS_MODE_INHERIT
var _pre_playtest_time_group := false


func configure_candidate(prepared: Dictionary) -> void:
	_world_data = prepared.duplicate(false)
	_asset_scenes = prepared.get("asset_scenes", {}).duplicate()
	_environment_resources = prepared.get("environment_resources", {}).duplicate()
	_atlas_destination_id = StringName(str(prepared.get("atlas_destination_id", "")))
	_render_snapshot = _canonical_snapshot(prepared)
	var baseline_value: Variant = prepared.get("terrain_baseline_snapshot")
	_terrain_baseline_snapshot = _canonical_snapshot(baseline_value) \
		if baseline_value is Dictionary else _canonical_snapshot(prepared)
	_terrain_seed_revision_id = str(prepared.get("terrain_seed_revision_id", ""))
	_source_kind = StringName(str(prepared.get("source_kind", "")))
	_revision_source_kind = StringName(str(prepared.get("revision_source_kind", "")))
	_edit_authority = AuthoringAuthority.new(get_instance_id())
	fixture_runtime = WorldFixtureRuntimeScript.new() as WorldFixtureRuntime
	fixture_runtime.name = "WorldFixtureRuntime"
	add_child(fixture_runtime)
	var fixture_setup_error := fixture_runtime.configure_world(self, _render_snapshot,
		TERRAIN_COLLISION_MASK)
	if not fixture_setup_error.is_empty():
		_fixture_runtime_setup_error = "Fixture runtime rejected the validated world: %s." % fixture_setup_error
	_revision_head = prepared.get("revision_head") as WorldRevisionStore.Head
	_working_head = prepared.get("revision_working_head") as WorldRevisionStore.Head
	if _source_kind == &"revision" and _revision_source_kind.is_empty():
		_revision_source_kind = &"working"
	if _revision_source_kind == &"working":
		if _working_head == null:
			_authoring_setup_error = "A local working revision did not include its current revision head."
		else:
			_initialize_persistent_authoring()
	_build_static_world_nodes()
	_build_runner()


func _ready() -> void:
	if _activation_requested and not _activation_complete:
		await _publish_after_scene_swap()


func _enter_tree() -> void:
	if _grass_inputs != null:
		call_deferred("_restore_grass_inputs")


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
	if not _fixture_runtime_setup_error.is_empty():
		return _fail_stage(&"fixture_runtime_unavailable", _fixture_runtime_setup_error)
	if not _authoring_setup_error.is_empty():
		return _fail_stage(&"authoring_workspace_unavailable", _authoring_setup_error)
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
	if not _build_streamer(chunks):
		return _fail_stage(&"fixture_runtime_unavailable", "The authored fixture runtime could not attach to the placement streamer.")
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


## Enable the local-world Pause → Options route through this root's typed entry.
func configure_pause_atlas_return() -> bool:
	if not WorldFormatScript.is_canonical_uuid(String(_atlas_destination_id)):
		return false
	if not is_instance_valid(_runner_entry.hud):
		return false
	_runner_entry.hud.pause_atlas_return_destination = _atlas_destination_id
	return _runner_entry.hud.pause_atlas_return_destination == _atlas_destination_id


## The editor-facing service bundle for this live shared entry. Pinned and
## historical sources have no durable writer; a disposable playtest exposes
## only its isolated transaction workspace.
func authoring_context() -> Dictionary:
	var edits := _current_authoring_workspace()
	var reason := _edit_block_reason()
	var current_head := authoring_service.current_head() if authoring_service != null \
		else (_playtest_head if _playtest != null else _revision_head)
	var context_source_kind := _revision_source_kind if not _revision_source_kind.is_empty() else _source_kind
	return {
		"root": self,
		"world_session": world_session,
		"streamer": streamer,
		"fixture_runtime": fixture_runtime,
		"edits": edits,
		"feature_adapters": _authoring_feature_adapters.values(),
		"terrain_baseline_snapshot": _terrain_baseline_snapshot,
		"terrain_seed_revision_id": _terrain_seed_revision_id,
		"authoring_service": null if _playtest != null else authoring_service,
		"revision_store": null if _playtest != null else _revision_store,
		"revision_head": current_head.copy() if current_head != null else null,
		"authority": _edit_authority,
		"can_edit": edits != null and reason == &"",
		"edit_block_reason": reason,
		"playtest": _playtest,
		"source_kind": &"playtest" if _playtest != null else context_source_kind,
		"playtest_source_kind": _playtest_source_kind,
	}


## Snapshot source for read-only developer inspection. Mutable workspaces supply
## their current transaction view; pinned and named worlds use the validated
## published snapshot.
func authoring_snapshot() -> Dictionary:
	var snapshot := _active_edits.snapshot() if _active_edits != null else _render_snapshot
	return snapshot.duplicate(true)


## Register one trusted game-owned feature bridge for this authored world.
## The manifest cannot select a script or resource; only runtime composition
## code can register an adapter.
func register_authoring_feature_adapter(adapter: WorldAuthoringFeatureAdapter) -> bool:
	if adapter == null or not is_instance_valid(adapter):
		return false
	var kind := adapter.feature_kind
	if kind.is_empty() or kind == &"placement.move" \
			or not adapter.has_method("accepts_intent") \
			or not adapter.has_method("build_patch_plan") \
			or not adapter.has_method("validate_patch") \
			or not adapter.has_method("stage_patch") \
			or not adapter.has_method("commit_patch") \
			or not adapter.has_method("rollback_patch") \
			or not adapter.has_method("finalize_patch"):
		return false
	var existing: WorldAuthoringFeatureAdapter = _authoring_feature_adapters.get(kind)
	if existing != null:
		return existing == adapter
	_authoring_feature_adapters[kind] = adapter
	if is_inside_tree():
		authoring_context_changed.emit(authoring_context())
	return true


## Begin an isolated playtest from a loader-validated snapshot with the same
## level identity and terrain. Its edits never share the persistent workspace.
func begin_playtest(prepared: Dictionary) -> bool:
	if not is_publication_ready() or _playtest != null \
			or not _prepared_playtest_is_compatible(prepared):
		return false
	if not _developer_mode_enabled() or not _role_can_author(world_session.role):
		return false
	var start_snapshot := _canonical_snapshot(prepared)
	var playtest_assets: Dictionary = prepared.get("asset_scenes", {}).duplicate()
	var starting_workspace := WorldAuthoringPlaytestScript.from_validated_snapshot(
		start_snapshot, Callable(self, "_make_authoring_workspace")) as WorldAuthoringPlaytest
	if starting_workspace == null:
		return false
	_pre_playtest_snapshot = _canonical_snapshot(_render_snapshot)
	if _active_edits != null:
		_pre_playtest_snapshot = _canonical_snapshot(_active_edits.snapshot())
	_pre_playtest_assets = _asset_scenes.duplicate()
	_playtest_start_assets = playtest_assets.duplicate()
	_playtest_head = prepared.get("revision_head") as WorldRevisionStore.Head
	_playtest_source_kind = StringName(str(prepared.get("revision_source_kind",
		prepared.get("source_kind", ""))))
	_pre_playtest_time_group = is_in_group(&"world_time_level")
	_pre_playtest_session_process_mode = world_session.process_mode
	_pre_playtest_runner_state = _capture_runner_state()
	_playtest = starting_workspace
	_set_active_workspace(_playtest.workspace)
	if is_instance_valid(_developer_build):
		_developer_build.begin_disposable_playtest()
	_set_playtest_isolation(true)
	if not _replace_rendered_snapshot(start_snapshot, playtest_assets):
		_playtest.close()
		_playtest = null
		_set_active_workspace(_persistent_edits)
		if is_instance_valid(_developer_build):
			_developer_build.end_disposable_playtest()
		_set_playtest_isolation(false)
		_clear_playtest_restore_state()
		return false
	authoring_context_changed.emit(authoring_context())
	return true


## Discard every playtest edit and rebuild its working view from the exact
## frozen snapshot that began this overlay.
func reset_playtest() -> bool:
	if _playtest == null or _playtest.workspace == null:
		return false
	var target := _playtest.starting_snapshot()
	var previous := _canonical_snapshot(_render_snapshot)
	if not _replace_rendered_snapshot(target, _playtest_start_assets):
		return false
	if not _playtest.reset():
		_replace_rendered_snapshot(previous, _asset_scenes)
		return false
	_set_active_workspace(_playtest.workspace)
	if is_instance_valid(_developer_build):
		_developer_build.reset_disposable_playtest()
	authoring_context_changed.emit(authoring_context())
	return true


## Return to the live entry's original source and restore its world/player
## session. A failed replacement leaves the playtest overlay available.
func end_playtest() -> bool:
	if _playtest == null:
		return false
	if not _replace_rendered_snapshot(_pre_playtest_snapshot, _pre_playtest_assets):
		return false
	var finished := _playtest
	_playtest = null
	finished.close()
	_set_active_workspace(_persistent_edits)
	if is_instance_valid(_developer_build):
		_developer_build.end_disposable_playtest()
	_set_playtest_isolation(false)
	_restore_runner_state(_pre_playtest_runner_state)
	_clear_playtest_restore_state()
	authoring_context_changed.emit(authoring_context())
	return true


func _exit_tree() -> void:
	# The staging handoff can detach and reattach a live root. The impact
	# despawns on exit and the breeze disconnects its scene-tree listeners.
	if _grass_inputs != null and is_instance_valid(_grass_inputs.breeze):
		_grass_inputs.breeze.request_ready()
	# AuthoredWorldLoader temporarily detaches a validated candidate from its
	# staging SubViewport before publishing it as current_scene. Preserve its
	# route index across that handoff; the runtime is a child and needs explicit
	# cleanup only when this world is genuinely leaving the SceneTree.
	if fixture_runtime != null and not is_instance_valid(_staging_world_host):
		fixture_runtime.close()
	for token_value: Variant in _readiness_holds.keys():
		_release_readiness_hold(int(token_value))
	for lease_value: Variant in _handoff_leases.values():
		var lease: Dictionary = lease_value
		var streamer_lease: Dictionary = lease.get("streamer_lease", {})
		if is_instance_valid(streamer) and not streamer_lease.is_empty():
			streamer.rollback_factory_replacements(streamer_lease)
		if lease.get("handoff_kind", &"move") == &"feature":
			var adapter := lease.get("feature_adapter") as WorldAuthoringFeatureAdapter
			var feature_lease: Variant = lease.get("feature_lease")
			if adapter != null and feature_lease != null:
				adapter.rollback_patch(self, feature_lease)
		_release_handoff_hold(lease)
	_handoff_leases.clear()
	if _playtest != null:
		_playtest.close()
	if _observed_edits != null and _observed_edits.committed.is_connected(_on_authoring_committed):
		_observed_edits.committed.disconnect(_on_authoring_committed)
	_free_detached_chunks()


func _initialize_persistent_authoring() -> void:
	var loader_script := load("res://features/world_loading/authored_world_loader.gd") as Script
	if loader_script == null:
		_authoring_setup_error = "The shared authored-world loader could not be loaded."
		return
	_revision_store = loader_script.local_revision_store(
		Callable(self, "_authorize_revision_write")) as WorldRevisionStore
	if _revision_store == null:
		_authoring_setup_error = "The local revision store could not be configured."
		return
	_persistent_edits = _make_authoring_workspace(_render_snapshot)
	if _persistent_edits == null:
		_authoring_setup_error = "The validated local revision could not bind a transaction workspace."
		return
	var manifest: Dictionary = _render_snapshot.get("manifest", {})
	authoring_service = WorldAuthoringServiceScript.new(
		str(manifest.get("level_id", "")), _persistent_edits,
		_revision_store, _working_head) as WorldAuthoringService
	if authoring_service == null:
		_authoring_setup_error = "The local authoring save service could not be created."
		return
	_set_active_workspace(_persistent_edits)


func _session_authoring_services() -> Array[WorldService]:
	var services: Array[WorldService] = []
	if authoring_service != null:
		services.append(authoring_service)
	return services


func _canonical_snapshot(source: Dictionary) -> Dictionary:
	var manifest: Variant = source.get("manifest")
	var chunks: Variant = source.get("chunks")
	if not manifest is Dictionary or not chunks is Dictionary:
		return {}
	return {"manifest": manifest, "chunks": chunks.duplicate(false)}


func _make_authoring_workspace(snapshot: Dictionary) -> WorldAuthoringEdits:
	var canonical := _canonical_snapshot(snapshot)
	if canonical.is_empty():
		return null
	var workspace := WorldAuthoringEditsScript.new() as WorldAuthoringEdits
	if workspace == null:
		return null
	var bound := workspace.bind(canonical, _authoring_bindings(workspace))
	if not bound.succeeded:
		workspace.close()
		return null
	return workspace


func _authoring_bindings(workspace: WorldAuthoringEdits) -> Dictionary:
	var workspace_id := workspace.get_instance_id()
	return {
		"authorize": Callable(self, "_authorize_edit"),
		"cell_for_position": Callable(self, "_cell_for_authoring_position"),
		"local_for_position": Callable(self, "_local_for_authoring_position"),
		"world_for_position": Callable(self, "_world_for_authoring_position"),
		"cell_in_scope": Callable(self, "_authoring_cell_in_scope"),
		"footprint_local_bounds": Callable(self, "_authoring_footprint"),
		"validate_move": Callable(self, "_validate_authoring_move"),
		"validate_patch": Callable(self, "_validate_authoring_patch"),
		"cells_ready": Callable(self, "_authoring_cells_ready"),
		"stage_handoff": Callable(self, "_stage_authoring_handoff").bind(workspace_id),
		"stage_patch": Callable(self, "_stage_authoring_patch").bind(workspace_id),
		"commit_handoff": Callable(self, "_commit_authoring_handoff"),
		"rollback_handoff": Callable(self, "_rollback_authoring_handoff"),
		"max_footprint_cells": 64,
	}


func _current_authoring_workspace() -> WorldAuthoringEdits:
	if _playtest != null:
		return _playtest.workspace
	return _persistent_edits


func _set_active_workspace(workspace: WorldAuthoringEdits) -> void:
	if _observed_edits == workspace:
		_active_edits = workspace
		if _observed_edits != null \
				and not _observed_edits.committed.is_connected(_on_authoring_committed):
			_observed_edits.committed.connect(_on_authoring_committed)
		return
	if _observed_edits != null and _observed_edits.committed.is_connected(_on_authoring_committed):
		_observed_edits.committed.disconnect(_on_authoring_committed)
	_observed_edits = workspace
	_active_edits = workspace
	if _observed_edits != null and not _observed_edits.committed.is_connected(_on_authoring_committed):
		_observed_edits.committed.connect(_on_authoring_committed)


func _edit_block_reason() -> StringName:
	if not is_publication_ready():
		return &"world_not_ready"
	if not _developer_mode_enabled():
		return &"developer_mode_required"
	if not _role_can_author(world_session.role):
		return &"guest"
	if _current_authoring_workspace() == null:
		return &"read_only_source"
	if _playtest == null:
		if _revision_source_kind != &"working" or authoring_service == null:
			return &"read_only_source"
		if not authoring_service.session_write_eligible():
			return authoring_service.session_write_block_reason()
	return &""


func _developer_mode_enabled() -> bool:
	var tree := get_tree()
	var policy := tree.root.get_node_or_null(^"DeveloperConsolePolicy") if tree != null else null
	return is_instance_valid(policy) and bool(policy.call("is_developer_mode_enabled"))


func _role_can_author(role: WorldSession.Role) -> bool:
	return role == WorldSession.Role.LOCAL or role == WorldSession.Role.HOST


func _authorize_edit(authority: RefCounted, _operation: StringName,
		placement_id: StringName) -> bool:
	if authority == null or authority != _edit_authority:
		return false
	if not is_publication_ready() or not _role_can_author(world_session.role):
		return false
	if not _edit_authority.actor_kind in [&"developer", &"human", &"ai", &"host"]:
		return false
	if _operation in [&"feature_preview", &"feature_prepare", &"feature_apply", &"feature_inverse"] \
			and not _authoring_feature_adapters.has(placement_id):
		return false
	return _edit_block_reason() == &""


func _authorize_revision_write(_operation: StringName, level_id: String) -> bool:
	if not _developer_mode_enabled() or _playtest != null or _revision_source_kind != &"working" \
			or not is_instance_valid(world_session) or not world_session.is_running() \
			or not _role_can_author(world_session.role):
		return false
	var manifest: Dictionary = _render_snapshot.get("manifest", {})
	return str(manifest.get("level_id", "")) == level_id


func _cell_for_authoring_position(position: Vector3) -> Vector2i:
	return WorldFormatScript.cell_for_position(position)


func _local_for_authoring_position(position: Vector3) -> Vector3:
	return WorldFormatScript.local_for_position(position)


func _world_for_authoring_position(cell: Vector2i, local_position: Vector3) -> Vector3:
	return WorldFormatScript.world_for_position(cell, local_position)


func _authoring_cell_in_scope(cell: Vector2i, manifest: Dictionary) -> bool:
	var bounds: Dictionary = manifest.get("bounds_cells", {})
	var minimum: Array = bounds.get("min", [])
	var maximum: Array = bounds.get("max", [])
	if minimum.size() != 2 or maximum.size() != 2:
		return false
	return cell.x >= int(minimum[0]) and cell.y >= int(minimum[1]) \
		and cell.x <= int(maximum[0]) and cell.y <= int(maximum[1])


func _authoring_footprint(placement: Dictionary) -> AABB:
	return AuthoredWorldCatalog.footprint_local_bounds(placement)


func _validate_authoring_move(before: Dictionary, after: Dictionary,
		_source: Vector2i, _destination: Vector2i, _touched: Array[Vector2i],
		_snapshot: Dictionary) -> StringName:
	if str(before.get("placement_id", "")) != str(after.get("placement_id", "")):
		return &"placement_identity_changed"
	if str(before.get("asset_id", "")) != str(after.get("asset_id", "")):
		return &"asset_identity_changed"
	var footprint := _authoring_footprint(after)
	if footprint.size.x <= 0.0 or footprint.size.y <= 0.0 or footprint.size.z <= 0.0:
		return &"asset_footprint_unavailable"
	var asset_id := str(after.get("asset_id", ""))
	var definition := AuthoredWorldCatalog.asset_definition(asset_id)
	if definition.is_empty():
		return &"asset_not_registered"
	var scale := float(after.get("scale", 1.0))
	if not is_finite(scale) or scale < float(definition.scale_min) \
			or scale > float(definition.scale_max):
		return &"scale_out_of_range"
	var overrides: Dictionary = after.get("overrides", {})
	for override_name: String in definition.overrides:
		if not overrides.has(override_name):
			continue
		var override_definition: Dictionary = definition.overrides[override_name]
		var value: Variant = overrides[override_name]
		if typeof(value) not in [TYPE_FLOAT, TYPE_INT] \
				or not is_finite(float(value)) \
				or float(value) < float(override_definition.min) \
				or float(value) > float(override_definition.max):
			return &"override_out_of_range"
	return &""


func _validate_authoring_patch(
	feature_kind: StringName,
	before_snapshot: Dictionary,
	after_snapshot: Dictionary,
	plan: WorldAuthoringEdits.PatchPlan
) -> Variant:
	if _edit_block_reason() != &"":
		return &"feature_write_not_permitted"
	var adapter := _authoring_feature_adapters.get(feature_kind) as WorldAuthoringFeatureAdapter
	if adapter == null or plan == null or plan.feature_kind != feature_kind \
			or plan.adapter_instance_id != adapter.get_instance_id():
		return &"feature_adapter_not_registered"
	return adapter.validate_patch(before_snapshot, after_snapshot, plan)


func _authoring_cells_ready(cells: Array[Vector2i]) -> bool:
	if not is_instance_valid(streamer):
		return false
	var normalized := _sorted_unique_cells(cells)
	var token := _readiness_hold_serial
	_readiness_hold_serial += 1
	_readiness_holds[token] = {"cells": normalized, "adopted": false, "ready": false}
	for cell: Vector2i in normalized:
		streamer.retain_cell(cell)
	var ready := await _wait_for_cells_ready(normalized)
	if not ready:
		_release_readiness_hold(token)
		return false
	if not _readiness_holds.has(token):
		return false
	var hold: Dictionary = _readiness_holds[token]
	hold["ready"] = true
	_readiness_holds[token] = hold
	call_deferred("_release_unadopted_readiness_hold", token)
	return true


func _release_unadopted_readiness_hold(token: int) -> void:
	var hold: Dictionary = _readiness_holds.get(token, {})
	if not hold.is_empty() and not bool(hold.get("adopted", false)):
		_release_readiness_hold(token)


func _adopt_readiness_hold(cells: Array[Vector2i]) -> int:
	var normalized := _sorted_unique_cells(cells)
	for token_value: Variant in _readiness_holds.keys():
		var token := int(token_value)
		var hold: Dictionary = _readiness_holds[token]
		if bool(hold.get("ready", false)) and not bool(hold.get("adopted", false)) \
				and hold.get("cells", []) == normalized:
			hold["adopted"] = true
			_readiness_holds[token] = hold
			return token
	var token := _readiness_hold_serial
	_readiness_hold_serial += 1
	_readiness_holds[token] = {"cells": normalized, "adopted": true, "ready": true}
	for cell: Vector2i in normalized:
		streamer.retain_cell(cell)
	return token


func _release_readiness_hold(token: int) -> void:
	var hold: Dictionary = _readiness_holds.get(token, {})
	if hold.is_empty():
		return
	_readiness_holds.erase(token)
	if is_instance_valid(streamer):
		for cell: Vector2i in hold.get("cells", []):
			streamer.release_cell(cell)


func _stage_authoring_handoff(before: Dictionary, after: Dictionary,
		changed_cells: Array[Vector2i], touched_cells: Array[Vector2i],
		workspace_id: int) -> Variant:
	if _edit_block_reason() != &"" or _active_edits == null \
			or _active_edits.get_instance_id() != workspace_id \
			or not is_instance_valid(streamer) \
			or _committing_handoff_id != 0:
		return false
	var hold_token := _adopt_readiness_hold(touched_cells)
	var snapshot_before := _active_edits.snapshot()
	var snapshot_after := _snapshot_after_move(snapshot_before, before, after, changed_cells)
	if snapshot_after.is_empty():
		_release_readiness_hold(hold_token)
		return false
	var build := Callable(self, "_build_chunk_from_snapshot").bind(snapshot_after, _asset_scenes)
	var streamer_lease := streamer.stage_factory_replacements(changed_cells, build)
	if streamer_lease.is_empty():
		_release_readiness_hold(hold_token)
		return false
	var lease_id := _handoff_serial
	_handoff_serial += 1
	var lease := {
		"id": lease_id,
		"handoff_kind": &"move",
		"state": &"staged",
		"workspace_id": _active_edits.get_instance_id(),
		"hold_token": hold_token,
		"snapshot_before": snapshot_before,
		"snapshot_after": snapshot_after,
		"streamer_lease": streamer_lease,
	}
	_handoff_leases[lease_id] = lease
	return lease


func _stage_authoring_patch(
	before_snapshot: Dictionary,
	after_snapshot: Dictionary,
	plan: WorldAuthoringEdits.PatchPlan,
	workspace_id: int
) -> Variant:
	if plan == null or _edit_block_reason() != &"" or _active_edits == null \
			or _active_edits.get_instance_id() != workspace_id \
			or not is_instance_valid(streamer) \
			or _committing_handoff_id != 0:
		return false
	var feature_kind := plan.feature_kind
	var adapter := _authoring_feature_adapters.get(feature_kind) as WorldAuthoringFeatureAdapter
	if adapter == null or plan.adapter_instance_id != adapter.get_instance_id():
		return false
	var changed_cells := plan.changed_cells
	var touched_cells := plan.touched_cells
	var hold_token := _adopt_readiness_hold(touched_cells)
	var feature_lease: Variant = adapter.stage_patch(self, before_snapshot, after_snapshot, plan)
	if feature_lease is bool and not feature_lease:
		_release_readiness_hold(hold_token)
		return false
	var build := Callable(self, "_build_chunk_from_snapshot").bind(after_snapshot, _asset_scenes)
	var view_cells := _grass_view_cells(changed_cells, before_snapshot, after_snapshot)
	var streamer_lease := streamer.stage_factory_replacements(view_cells, build)
	if streamer_lease.is_empty():
		var feature_rollback_ok := true
		if feature_lease != null:
			feature_rollback_ok = adapter.rollback_patch(self, feature_lease)
		_release_readiness_hold(hold_token)
		if not feature_rollback_ok:
			push_error("Authored world could not roll back a rejected feature stage.")
		return false
	var lease_id := _handoff_serial
	_handoff_serial += 1
	var lease := {
		"id": lease_id,
		"handoff_kind": &"feature",
		"feature_kind": feature_kind,
		"feature_adapter": adapter,
		"feature_lease": feature_lease,
		"state": &"staged",
		"workspace_id": workspace_id,
		"hold_token": hold_token,
		"snapshot_before": before_snapshot,
		"snapshot_after": after_snapshot,
		"changed_cells": changed_cells,
		"touched_cells": touched_cells,
		"streamer_lease": streamer_lease,
	}
	_handoff_leases[lease_id] = lease
	return lease


func _commit_authoring_handoff(lease_value: Variant) -> bool:
	if not lease_value is Dictionary or _committing_handoff_id != 0 \
			or _edit_block_reason() != &"":
		return false
	var lease: Dictionary = lease_value
	var lease_id := int(lease.get("id", 0))
	if not _handoff_leases.has(lease_id) or lease.get("state") != &"staged" \
			or _active_edits == null \
			or int(lease.get("workspace_id", 0)) != _active_edits.get_instance_id():
		return false
	if lease.get("handoff_kind", &"move") == &"feature":
		var adapter := lease.get("feature_adapter") as WorldAuthoringFeatureAdapter
		var feature_lease: Variant = lease.get("feature_lease")
		if adapter == null:
			return false
		lease["feature_commit_attempted"] = feature_lease != null
		_handoff_leases[lease_id] = lease
		if feature_lease != null and not adapter.commit_patch(self, feature_lease):
			return false
		lease["feature_committed"] = feature_lease != null
		_handoff_leases[lease_id] = lease
	var streamer_lease: Dictionary = lease.get("streamer_lease", {})
	lease["streamer_commit_attempted"] = true
	_handoff_leases[lease_id] = lease
	if not streamer.commit_factory_replacements(streamer_lease):
		return false
	lease["streamer_committed"] = true
	lease["state"] = &"committed"
	_handoff_leases[lease_id] = lease
	_committing_handoff_id = lease_id
	return true


func _rollback_authoring_handoff(lease_value: Variant) -> bool:
	if not lease_value is Dictionary:
		return false
	var lease: Dictionary = lease_value
	var lease_id := int(lease.get("id", 0))
	if not _handoff_leases.has(lease_id):
		return true
	var stored: Dictionary = _handoff_leases[lease_id]
	var streamer_lease: Dictionary = stored.get("streamer_lease", {})
	var rolled_back := true
	if stored.get("handoff_kind", &"move") == &"feature":
		var adapter := stored.get("feature_adapter") as WorldAuthoringFeatureAdapter
		var feature_lease: Variant = stored.get("feature_lease")
		if adapter == null:
			rolled_back = false
		elif feature_lease != null:
			rolled_back = adapter.rollback_patch(self, feature_lease) and rolled_back
	if not streamer_lease.is_empty():
		var streamer_state := StringName(str(streamer_lease.get("state", &"")))
		var streamer_rollback_ok := streamer_state == &"rolled_back"
		if not streamer_rollback_ok:
			streamer_rollback_ok = is_instance_valid(streamer) \
				and streamer.rollback_factory_replacements(streamer_lease)
		rolled_back = streamer_rollback_ok and rolled_back
	if rolled_back:
		_release_handoff_hold(stored)
		_handoff_leases.erase(lease_id)
		if _committing_handoff_id == lease_id:
			_committing_handoff_id = 0
	return rolled_back


func _release_handoff_hold(lease: Dictionary) -> void:
	_release_readiness_hold(int(lease.get("hold_token", 0)))


func _on_authoring_committed(_receipt: WorldAuthoringEdits.Receipt) -> void:
	if _active_edits == null:
		return
	_render_snapshot = _active_edits.snapshot()
	if _committing_handoff_id == 0:
		return
	var lease_id := _committing_handoff_id
	var lease: Dictionary = _handoff_leases.get(lease_id, {})
	if lease.is_empty() or lease.get("state") != &"committed":
		return
	var streamer_lease: Dictionary = lease.get("streamer_lease", {})
	if not streamer.finalize_factory_replacements(streamer_lease):
		push_error("Authored world could not finalize a committed placement handoff.")
		return
	if fixture_runtime != null and not fixture_runtime.synchronize_snapshot(
			_render_snapshot, _loaded_chunk_map()):
		push_error("Authored world could not synchronize its committed fixture views.")
	if lease.get("handoff_kind", &"move") == &"feature":
		var adapter := lease.get("feature_adapter") as WorldAuthoringFeatureAdapter
		var feature_lease: Variant = lease.get("feature_lease")
		if adapter != null and feature_lease != null:
			adapter.finalize_patch(self, feature_lease)
	_release_handoff_hold(lease)
	_handoff_leases.erase(lease_id)
	_committing_handoff_id = 0
	authoring_context_changed.emit(authoring_context())


func _snapshot_after_move(snapshot: Dictionary, before: Dictionary, after: Dictionary,
		changed_cells: Array[Vector2i]) -> Dictionary:
	var result := _canonical_snapshot(snapshot)
	if result.is_empty():
		return {}
	var chunks: Dictionary = result.chunks
	var placement_id := str(before.get("placement_id", ""))
	var source_cell := Vector2i.ZERO
	var source_count := 0
	for cell: Vector2i in _sorted_unique_cells(changed_cells):
		var placements: Array = chunks.get(cell, {}).get("placements", [])
		for placement: Dictionary in placements:
			if str(placement.get("placement_id", "")) == placement_id:
				source_cell = cell
				source_count += 1
	if placement_id.is_empty() or source_count != 1:
		return {}
	var destination_cell := source_cell
	for cell: Vector2i in changed_cells:
		if cell != source_cell:
			destination_cell = cell
	if not changed_cells.has(source_cell) or not changed_cells.has(destination_cell):
		return {}
	for cell: Vector2i in _sorted_unique_cells(changed_cells):
		var source_chunk: Dictionary = chunks.get(cell, {})
		var chunk: Dictionary = source_chunk.duplicate(false)
		if chunk.is_empty():
			return {}
		var placements: Array = source_chunk.get("placements", []).duplicate(false)
		for index in range(placements.size() - 1, -1, -1):
			if str(placements[index].get("placement_id", "")) == placement_id:
				placements.remove_at(index)
		if cell == destination_cell:
			placements.append(after.duplicate(true))
		chunk["placements"] = placements
		chunks[cell] = chunk
	result["chunks"] = chunks
	return result


func _replace_rendered_snapshot(snapshot: Dictionary, asset_scenes: Dictionary) -> bool:
	var target := _canonical_snapshot(snapshot)
	if target.is_empty() or not _snapshot_world_matches(target):
		return false
	if fixture_runtime != null and not fixture_runtime.validate_snapshot(target).is_empty():
		return false
	var changed: Array[Vector2i] = []
	var all_cells := _sorted_unique_cells(_render_snapshot.get("chunks", {}).keys() \
		+ target.get("chunks", {}).keys())
	for cell: Vector2i in all_cells:
		if _render_snapshot.get("chunks", {}).get(cell, {}) != target.get("chunks", {}).get(cell, {}):
			changed.append(cell)
	var terrain_cells := _terrain_cells_changed(_render_snapshot, target)
	var water_cells := _water_cells_changed(_render_snapshot, target)
	if changed.is_empty() and terrain_cells.is_empty():
		_render_snapshot = target
		_asset_scenes = asset_scenes.duplicate()
		if fixture_runtime != null and not fixture_runtime.synchronize_snapshot(
				target, _loaded_chunk_map()):
			push_error("Authored world could not synchronize fixture views for an unchanged snapshot.")
		return true
	var terrain_lease: Dictionary = {}
	var water_lease: Dictionary = {}
	var runner_adjustment: Dictionary = {"ok": true, "adjust": false}
	if not terrain_cells.is_empty():
		if not is_instance_valid(terrain):
			return false
		var terrain_target := _terrain_render_snapshot(target)
		terrain_lease = Terrain3DAdapterScript.stage_patch(terrain,
			_render_snapshot, terrain_target, terrain_cells)
		if terrain_lease.is_empty():
			return false
		runner_adjustment = TerrainAuthoringAdapterScript.prepare_runner_adjustment(
			self, _render_snapshot, target)
		if not bool(runner_adjustment.get("ok", false)):
			Terrain3DAdapterScript.rollback_patch(terrain_lease)
			return false
	if not water_cells.is_empty():
		if not is_instance_valid(terrain_water_runtime):
			if not terrain_lease.is_empty():
				Terrain3DAdapterScript.rollback_patch(terrain_lease)
			return false
		water_lease = terrain_water_runtime.stage_patch(target, water_cells)
		if water_lease.is_empty():
			if not terrain_lease.is_empty():
				Terrain3DAdapterScript.rollback_patch(terrain_lease)
			return false
	var streamer_lease: Dictionary = {}
	if not changed.is_empty():
		if not is_instance_valid(streamer):
			if not water_lease.is_empty():
				terrain_water_runtime.rollback_patch(water_lease)
			if not terrain_lease.is_empty():
				Terrain3DAdapterScript.rollback_patch(terrain_lease)
			return false
		var build := Callable(self, "_build_chunk_from_snapshot").bind(target, asset_scenes)
		var view_cells := _grass_view_cells(changed, _render_snapshot, target)
		streamer_lease = streamer.stage_factory_replacements(view_cells, build)
		if streamer_lease.is_empty():
			if not water_lease.is_empty():
				terrain_water_runtime.rollback_patch(water_lease)
			if not terrain_lease.is_empty():
				Terrain3DAdapterScript.rollback_patch(terrain_lease)
			return false
	if not terrain_lease.is_empty() and not Terrain3DAdapterScript.commit_patch(terrain_lease):
		if not streamer_lease.is_empty():
			streamer.rollback_factory_replacements(streamer_lease)
		if not water_lease.is_empty():
			terrain_water_runtime.rollback_patch(water_lease)
		Terrain3DAdapterScript.rollback_patch(terrain_lease)
		return false
	if not water_lease.is_empty() and not terrain_water_runtime.commit_patch(water_lease):
		terrain_water_runtime.rollback_patch(water_lease)
		if not terrain_lease.is_empty():
			Terrain3DAdapterScript.rollback_patch(terrain_lease)
		return false
	if not streamer_lease.is_empty() and not streamer.commit_factory_replacements(streamer_lease):
		streamer.rollback_factory_replacements(streamer_lease)
		if not water_lease.is_empty():
			terrain_water_runtime.rollback_patch(water_lease)
		if not terrain_lease.is_empty():
			Terrain3DAdapterScript.rollback_patch(terrain_lease)
		return false
	if not TerrainAuthoringAdapterScript.apply_runner_adjustment(runner_adjustment):
		if not runner_adjustment.is_empty():
			TerrainAuthoringAdapterScript.restore_runner_adjustment(runner_adjustment)
		if not streamer_lease.is_empty():
			streamer.rollback_factory_replacements(streamer_lease)
		if not water_lease.is_empty():
			terrain_water_runtime.rollback_patch(water_lease)
		if not terrain_lease.is_empty():
			Terrain3DAdapterScript.rollback_patch(terrain_lease)
		return false
	_render_snapshot = target
	_asset_scenes = asset_scenes.duplicate()
	if not terrain_lease.is_empty() and not Terrain3DAdapterScript.finalize_patch(terrain_lease):
		push_error("Authored world could not finalize a terrain snapshot replacement.")
	if not water_lease.is_empty() and not terrain_water_runtime.finalize_patch(water_lease):
		push_error("Authored world could not finalize a water snapshot replacement.")
	if not streamer_lease.is_empty() and not streamer.finalize_factory_replacements(streamer_lease):
		push_error("Authored world could not finalize a snapshot replacement.")
	if fixture_runtime != null and not fixture_runtime.synchronize_snapshot(
			_render_snapshot, _loaded_chunk_map()):
		push_error("Authored world could not synchronize fixture views after a snapshot replacement.")
	return true


func _snapshot_world_matches(candidate: Dictionary) -> bool:
	var manifest: Dictionary = candidate.get("manifest", {})
	var current: Dictionary = _render_snapshot.get("manifest", {})
	if str(manifest.get("level_id", "")) != str(current.get("level_id", "")) \
			or manifest.get("bounds_cells", {}) != current.get("bounds_cells", {}) \
			or manifest.get("spawn", {}) != current.get("spawn", {}) \
			or manifest.get("environment", {}) != current.get("environment", {}):
		return false
	var current_chunks: Dictionary = _render_snapshot.get("chunks", {})
	var candidate_chunks: Dictionary = candidate.get("chunks", {})
	if current_chunks.size() != candidate_chunks.size():
		return false
	for cell_value: Variant in current_chunks.keys():
		var cell: Vector2i = cell_value
		if not candidate_chunks.has(cell):
			return false
	return true


func _terrain_cells_changed(before_snapshot: Dictionary,
		after_snapshot: Dictionary) -> Array[Vector2i]:
	var changed: Array[Vector2i] = []
	var before_chunks: Dictionary = before_snapshot.get("chunks", {})
	var after_chunks: Dictionary = after_snapshot.get("chunks", {})
	for cell: Vector2i in _sorted_unique_cells(before_chunks.keys() + after_chunks.keys()):
		if not before_chunks.has(cell) or not after_chunks.has(cell):
			continue
		var before_chunk: Dictionary = before_chunks[cell]
		var after_chunk: Dictionary = after_chunks[cell]
		var before_height: Variant = before_chunk.get("height_samples_m")
		var after_height: Variant = after_chunk.get("height_samples_m")
		if before_height != after_height:
			changed.append(cell)
			continue
		var before_controls: Array = TerrainAuthoringAdapterScript.effective_control_samples(
			cell, before_chunk, _terrain_baseline_snapshot)
		var after_controls: Array = TerrainAuthoringAdapterScript.effective_control_samples(
			cell, after_chunk, _terrain_baseline_snapshot)
		if before_controls != after_controls:
			changed.append(cell)
	return changed


## A tile at a cell edge interpolates the neighbouring height lattice. Rebuild
## that neighbour's grass view too when the source height samples change.
func _grass_view_cells(changed: Array[Vector2i], before: Dictionary,
		after: Dictionary) -> Array[Vector2i]:
	var result := changed.duplicate()
	var before_chunks: Dictionary = before.get("chunks", {})
	var after_chunks: Dictionary = after.get("chunks", {})
	for cell: Vector2i in changed:
		var old_chunk: Dictionary = before_chunks.get(cell, {})
		var new_chunk: Dictionary = after_chunks.get(cell, {})
		if old_chunk.get("height_samples_m") == new_chunk.get("height_samples_m"):
			continue
		for z in range(-1, 2):
			for x in range(-1, 2):
				var neighbour := cell + Vector2i(x, z)
				if result.has(neighbour) or not after_chunks.has(neighbour):
					continue
				for record: Dictionary in after_chunks[neighbour].get("placements", []):
					if AuthoredWorldCatalog.is_grass_patch(str(record.get("asset_id", ""))):
						result.append(neighbour)
						break
	return result


func _water_cells_changed(before_snapshot: Dictionary,
		after_snapshot: Dictionary) -> Array[Vector2i]:
	var changed: Array[Vector2i] = []
	var before_chunks: Dictionary = before_snapshot.get("chunks", {})
	var after_chunks: Dictionary = after_snapshot.get("chunks", {})
	for cell: Vector2i in _sorted_unique_cells(before_chunks.keys() + after_chunks.keys()):
		if not before_chunks.has(cell) or not after_chunks.has(cell):
			continue
		var before_chunk: Dictionary = before_chunks[cell]
		var after_chunk: Dictionary = after_chunks[cell]
		if before_chunk.get("height_samples_m") != after_chunk.get("height_samples_m") \
				or before_chunk.get("water_volume_samples_m3", []) \
				!= after_chunk.get("water_volume_samples_m3", []):
			changed.append(cell)
	return changed


func _terrain_render_snapshot(snapshot: Dictionary) -> Dictionary:
	var result := _canonical_snapshot(snapshot)
	if result.is_empty():
		return {}
	var chunks: Dictionary = result.chunks.duplicate(false)
	for cell: Vector2i in _sorted_cells(chunks.keys()):
		chunks[cell] = TerrainAuthoringAdapterScript.runtime_render_chunk(
			cell, chunks[cell], _terrain_baseline_snapshot)
	result["chunks"] = chunks
	return result


func _prepared_playtest_is_compatible(prepared: Dictionary) -> bool:
	if not bool(prepared.get("validation_complete", false)) \
			or not prepared.get("asset_scenes", {}) is Dictionary \
			or not prepared.get("environment_resources", {}) is Dictionary:
		return false
	var current_manifest: Dictionary = _render_snapshot.get("manifest", {})
	var candidate: Dictionary = _canonical_snapshot(prepared)
	if candidate.is_empty() or not _snapshot_world_matches(candidate):
		return false
	var candidate_manifest: Dictionary = candidate.manifest
	return str(candidate_manifest.get("level_id", "")) == str(current_manifest.get("level_id", ""))


func _capture_runner_state() -> Dictionary:
	return _runner_entry.capture_playtest_state(_runner_read)


func _restore_runner_state(state: Dictionary) -> void:
	_runner_entry.restore_playtest_state(state)


func _set_playtest_isolation(enabled: bool) -> void:
	if is_instance_valid(_runner_entry.pickup) and _runner_entry.pickup.adventure_record != null:
		_runner_entry.pickup.adventure_record.set_disposable(enabled)
	if enabled:
		if is_in_group(&"world_time_level"):
			remove_from_group(&"world_time_level")
		if is_instance_valid(world_session):
			world_session.process_mode = Node.PROCESS_MODE_DISABLED
			var saves := WorldSaveServiceScript.of(world_session) as WorldSaveService
			if saves != null:
				saves.set_writes_enabled(false)
		return
	if is_instance_valid(world_session):
		world_session.process_mode = _pre_playtest_session_process_mode
		var saves := WorldSaveServiceScript.of(world_session) as WorldSaveService
		if saves != null:
			saves.set_writes_enabled(true)
	if _pre_playtest_time_group and not is_in_group(&"world_time_level"):
		add_to_group(&"world_time_level")


func _clear_playtest_restore_state() -> void:
	_pre_playtest_snapshot.clear()
	_pre_playtest_assets.clear()
	_playtest_start_assets.clear()
	_playtest_head = null
	_playtest_source_kind = &""
	_pre_playtest_runner_state.clear()
	_pre_playtest_time_group = false


func _sorted_unique_cells(values: Array) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for value: Variant in values:
		if value is Vector2i and not cells.has(value):
			cells.append(value)
	cells.sort_custom(func(left: Vector2i, right: Vector2i) -> bool:
		if left.x == right.x:
			return left.y < right.y
		return left.x < right.x
	)
	return cells


func _free_detached_chunks() -> void:
	for lease_value: Variant in _handoff_leases.values():
		var lease: Dictionary = lease_value
		var streamer_lease: Dictionary = lease.get("streamer_lease", {})
		var replacements: Dictionary = streamer_lease.get("replacements", {})
		for replacement: Dictionary in replacements.values():
			var before := replacement.get("before") as Node3D
			if is_instance_valid(before) and before.get_parent() == null:
				before.free()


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
		_stage_error_detail = "The shared Chibi player could not be instantiated."
		return
	_runner_read = (runner as ChibiPlayer).get_read_view()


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
		var chunk: Dictionary = TerrainAuthoringAdapterScript.runtime_render_chunk(
			cell, chunks[cell], _terrain_baseline_snapshot)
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
		var control_map: Image = Terrain3DAdapterScript.control_image_from_samples(
			chunk.get("control_samples_u32"))
		if control_map == null:
			return false
		region.set("control_map", control_map)
		terrain_data.call("add_region", region, false)
	if terrain_data.call("get_regions_active").size() != chunks.size():
		return false
	terrain_data.call("update_maps")
	terrain_data.call("calc_height_range", true)
	var collision: Object = terrain.get("collision")
	if collision == null or not collision.has_method("build"):
		return false
	collision.call("build")
	var interactive_meadow := Node3D.new()
	interactive_meadow.name = "InteractiveMeadow"
	interactive_meadow.set_script(INTERACTIVE_MEADOW_SCRIPT)
	interactive_meadow.set("terrain", terrain)
	interactive_meadow.set("authored_clearings", [])
	interactive_meadow.connect("grass_created", _on_meadow_grass_created)
	add_child(interactive_meadow)
	terrain_water_runtime = TerrainWaterRuntimeScript.new() as AuthoredTerrainWaterRuntime
	if terrain_water_runtime == null:
		return false
	terrain_water_runtime.name = "AuthoredTerrainWaterRuntime"
	add_child(terrain_water_runtime)
	if not terrain_water_runtime.configure_snapshot(_render_snapshot):
		return false
	return true


func _build_streamer(chunks: Dictionary) -> bool:
	_chunk_root = Node3D.new()
	_chunk_root.name = "StreamedPlacementCells"
	add_child(_chunk_root)
	streamer = WorldChunkStreamerScript.new() as WorldChunkStreamer
	streamer.name = "WorldChunkStreamer"
	streamer.load_distance = 96.0
	streamer.unload_distance = 128.0
	add_child(streamer)
	streamer.configure_factory(_chunk_root, _sorted_cells(chunks.keys()),
		Callable(self, "_build_active_chunk"), CELL_SIZE_M)
	streamer.chunk_activated.connect(_on_grass_chunk_activated)
	if fixture_runtime == null or not fixture_runtime.bind_streamer(streamer):
		return false
	streamer.update_interest(_streaming_focus)
	return true


func _build_active_chunk(cell: Vector2i) -> Node3D:
	return _build_chunk_from_snapshot(cell, _render_snapshot, _asset_scenes)


func _loaded_chunk_map() -> Dictionary:
	var loaded: Dictionary = {}
	if not is_instance_valid(_chunk_root):
		return loaded
	for child: Node in _chunk_root.get_children():
		if not child is Node3D or not child.has_meta(&"world_cell"):
			continue
		var cell: Variant = child.get_meta(&"world_cell")
		if cell is Vector2i:
			loaded[cell] = child
	return loaded


func _build_chunk_from_snapshot(cell: Vector2i, snapshot: Dictionary,
		asset_scenes: Dictionary) -> Node3D:
	var chunks: Dictionary = snapshot.get("chunks", {})
	if not chunks.has(cell):
		return null
	var chunk_data: Dictionary = chunks[cell]
	if not PaintedGrass.valid_chunk(cell, chunk_data):
		return null
	var chunk_root := Node3D.new()
	chunk_root.name = "Cell_%d_%d" % [cell.x, cell.y]
	chunk_root.set_meta(&"world_cell", cell)
	var sample_grass_height := func(point: Vector2) -> float:
		return PaintedGrass.sample_height(snapshot, point)
	for placement: Dictionary in chunk_data.get("placements", []):
		var asset_id := str(placement.get("asset_id", ""))
		if AuthoredWorldCatalog.is_grass_patch(asset_id):
			var tile := PaintedGrass.build_tile(cell, placement, sample_grass_height)
			if tile == null:
				chunk_root.free()
				return null
			tile.name = "Placement_%s" % str(placement.placement_id).replace("-", "_")
			tile.set_meta(&"world_placement_record", placement.duplicate(true))
			tile.bind_inputs(_grass_inputs)
			chunk_root.add_child(tile)
			continue
		var packed: PackedScene = asset_scenes.get(asset_id) as PackedScene
		if packed == null:
			var resolved := AuthoredWorldCatalog.resolve_asset_scenes([asset_id])
			if not bool(resolved.get("ok", false)):
				chunk_root.free()
				return null
			packed = resolved.assets.get(asset_id) as PackedScene
			if packed == null:
				chunk_root.free()
				return null
			asset_scenes[asset_id] = packed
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
		instance.set_meta(&"world_placement_record", placement.duplicate(true))
		var local_position: Array = placement.position_m
		var quaternion: Array = placement.rotation_xyzw
		instance.position = Vector3(float(local_position[0]), float(local_position[1]), float(local_position[2]))
		instance.quaternion = Quaternion(float(quaternion[0]), float(quaternion[1]),
			float(quaternion[2]), float(quaternion[3])).normalized()
		var uniform_scale := float(placement.scale)
		instance.scale = Vector3.ONE * uniform_scale
		if AuthoredWorldCatalog.is_meadow_vegetation_blocker(asset_id):
			instance.add_to_group(&"meadow_vegetation_blocker")
		chunk_root.add_child(instance)
		if fixture_runtime != null and not fixture_runtime.build_placement_runtime(
				self, cell, placement, instance, _prepared_chunk_world_transform(cell)):
			chunk_root.free()
			return null
		# Preflight asset-owned collision before adding the transient editor pick
		# proxy, which the generic static-mesh builder correctly rejects.
		_add_designer_selection_proxy(instance, placement)
	return chunk_root


func _prepared_chunk_world_transform(cell: Vector2i) -> Transform3D:
	var final_cell_transform := Transform3D(Basis.IDENTITY,
		Vector3(float(cell.x) * CELL_SIZE_M, 0.0, float(cell.y) * CELL_SIZE_M))
	return global_transform * final_cell_transform


func _add_designer_selection_proxy(instance: Node3D, placement: Dictionary) -> void:
	var bounds := AuthoredWorldCatalog.footprint_local_bounds(placement)
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0 or bounds.size.z <= 0.0:
		return
	var area := Area3D.new()
	area.name = "DesignerSelectionProxy"
	area.collision_layer = DESIGNER_SELECTION_COLLISION_LAYER
	area.collision_mask = 0
	area.input_ray_pickable = true
	var shape := CollisionShape3D.new()
	shape.name = "Bounds"
	var box := BoxShape3D.new()
	box.size = bounds.size
	shape.shape = box
	shape.position = bounds.position + bounds.size * 0.5
	area.add_child(shape)
	instance.add_child(area)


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
		Callable(self, "_build_active_chunk"), CELL_SIZE_M)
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
	_runner_entry.mount(self, String(manifest.level_id))
	_mount_plant_proximity_response()
	var meadow := get_node_or_null("InteractiveMeadow")
	if _snapshot_has_grass(_render_snapshot) or (meadow != null and bool(meadow.call("has_grass"))):
		_mount_grass_inputs()
	terrain.set("clipmap_target", (runner as ChibiPlayer).camera)
	world_session = LIVING_WORLD_SCRIPT.open(self, StringName(str(manifest.level_id)),
		(runner as ChibiPlayer).chibi, true, _session_authoring_services())
	_developer_build = DeveloperBuild.new()
	_developer_build.name = "DeveloperBuild"
	add_child(_developer_build)
	_developer_build.setup(runner as ChibiPlayer, world_session, _runner_entry.hud)
	if is_instance_valid(_runner_entry.hud):
		_runner_entry.hud.bind_developer_build_entry(_developer_build.enter)
	if is_instance_valid(world_sky):
		world_sky.process_mode = Node.PROCESS_MODE_INHERIT
		world_sky.call("bind_level", null, _runner_entry.input, _runner_entry.hud)
	_runner_entry.activate()
	_activation_complete = is_instance_valid(world_session) and world_session.is_running()
	_focus_overridden = false
	streamer.update_interest(_runner_read.get_world_position())
	if _activation_complete:
		_release_staging_world_host_after_physics()
		_set_active_workspace(_persistent_edits)


func _mount_plant_proximity_response() -> void:
	if plant_proximity_response == null or not is_instance_valid(plant_proximity_response):
		plant_proximity_response = PLANT_RESPONSE_SCRIPT.new() as PlantProximityResponse
		if plant_proximity_response == null:
			push_warning("The authored world could not load rooted plant reactions.")
			return
		plant_proximity_response.name = "PlantProximityResponse"
		add_child(plant_proximity_response)
	plant_proximity_response.bind_actor_level(self, _runner_read as ChibiActorReadView, null)


func _mount_grass_inputs() -> void:
	if _grass_inputs != null:
		return
	var impact := GrassImpact.new()
	impact.name = "RunnerGrassImpact"
	add_child(impact)
	impact.bind_actor(_runner_read as ChibiActorReadView)
	var breeze := AmbientBreeze.new()
	breeze.name = "AmbientBreeze"
	breeze.configure_level(self, null, false)
	add_child(breeze)
	_grass_inputs = PaintedGrass.Inputs.new()
	_grass_inputs.impact = impact
	_grass_inputs.breeze = breeze
	var meadow := get_node_or_null("InteractiveMeadow")
	if meadow != null:
		meadow.call("bind_inputs", _grass_inputs)
	if is_instance_valid(_chunk_root):
		for chunk: Node in _chunk_root.get_children():
			for child: Node in chunk.get_children():
				if child is PaintedGrass:
					child.bind_inputs(_grass_inputs)


func _restore_grass_inputs() -> void:
	if not is_inside_tree() or _grass_inputs == null or not is_instance_valid(runner):
		return
	if is_instance_valid(_grass_inputs.impact) and _grass_inputs.impact.runner_entity < 0:
		_grass_inputs.impact.bind_actor(_runner_read as ChibiActorReadView)


func _on_meadow_grass_created() -> void:
	if _activation_complete and _grass_inputs == null:
		_mount_grass_inputs()


func _on_grass_chunk_activated(_cell: Vector2i, chunk: Node3D) -> void:
	if not _activation_complete or _grass_inputs != null:
		return
	for child: Node in chunk.get_children():
		if child is PaintedGrass:
			_mount_grass_inputs()
			return


func _snapshot_has_grass(snapshot: Dictionary) -> bool:
	for chunk: Dictionary in snapshot.get("chunks", {}).values():
		for record: Dictionary in chunk.get("placements", []):
			if AuthoredWorldCatalog.is_grass_patch(str(record.get("asset_id", ""))):
				return true
	return false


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
	var world_position := Vector3(float(position[0]), float(position[1]), float(position[2]))
	var xz := Vector2(world_position.x, world_position.z)
	var baseline_height: TerrainBrushScript.Result = TerrainBrushScript.sample_height(
		_terrain_baseline_snapshot, xz)
	var current_height: TerrainBrushScript.Result = TerrainBrushScript.sample_height(_render_snapshot, xz)
	if baseline_height.ok and current_height.ok:
		world_position.y = float(current_height.data.height_m) \
			+ (world_position.y - float(baseline_height.data.height_m))
	return world_position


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
