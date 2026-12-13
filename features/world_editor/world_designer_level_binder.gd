extends WorldDesignerHost

## Game-owned composition for a published AuthoredWorldRoot. This binder is
## loaded by ChibiRunnerLevelEntry only after the world has been published.

const WORLD_COLLISION_MASK := AuthoredWorldRoot.TERRAIN_COLLISION_MASK
const WORLD_FOCUS_RAY_LENGTH_M := 4096.0
const PlacementWorldAuthoringAdapterScript := preload("res://features/world_editor/placement_world_authoring_adapter.gd")
const PlacementPanelScript := preload("res://features/world_editor/world_designer_placement_panel.gd")
const WorldFixtureAuthoringAdapterScript := preload("res://features/world_editor/fixtures/world_fixture_authoring_adapter.gd")
const WorldFixturePanelScript := preload("res://features/world_editor/fixtures/world_fixture_panel.gd")
const TerrainAuthoringAdapterScript := preload("res://features/terrain/authoring/terrain_authoring_adapter.gd")
const TerrainPanelScript := preload("res://features/world_editor/world_designer_terrain_panel.gd")
const ToolSelectorScript := preload("res://features/world_editor/world_designer_tool_selector.gd")
const FoliageAuthoringAdapterScript := preload("res://features/vegetation/brush_authoring/foliage_world_authoring_adapter.gd")
const FoliagePanelScript := preload("res://features/world_editor/world_designer_foliage_panel.gd")
const BrushLibraryScript := preload("res://features/vegetation/brush_authoring/my_brushes_library.gd")
const WaterAuthoringAdapterScript := preload("res://features/water/authoring/water_authoring_adapter.gd")
const WaterPanelScript := preload("res://features/world_editor/world_designer_water_panel.gd")

var _authored_root: AuthoredWorldRoot
var _runner_read: ChibiRunnerReadView
var _runner_input: ChibiInput
var _touch_hud: TouchControlsHUD
var _runner_collision_rid: RID
var _terrain: Node
var _prior_clipmap_target: Variant
var _clipmap_override_active := false
var _authoring_workspace: WorldAuthoringEdits
var _authoring_authority: RefCounted
var _authoring_edit_port: WorldDesignerEditPort
var _authoring_feature_adapters: Array[WorldAuthoringFeatureAdapter] = []
var _placement_authoring_adapter: WorldAuthoringFeatureAdapter
var _fixture_authoring_adapter: WorldFixtureAuthoringAdapter
var _placement_panel: WorldDesignerPlacementPanel
var _fixture_panel: WorldFixturePanel
var _terrain_authoring_adapter: WorldAuthoringFeatureAdapter
var _terrain_panel: WorldDesignerTerrainPanel
var _foliage_authoring_adapter: WorldAuthoringFeatureAdapter
var _foliage_panel: WorldDesignerFoliagePanel
var _water_authoring_adapter: WorldAuthoringFeatureAdapter
var _water_panel: WorldDesignerWaterPanel
var _brush_library: MyBrushesLibrary
var _brush_library_scope: SaveScope
var _tool_selector: WorldDesignerToolSelector
var _active_tool_feature: StringName = &"placement"
var _tool_activations: Dictionary = {}


func bind_authored_world(
	world_root: AuthoredWorldRoot,
	runner: Node3D,
	runner_input: ChibiInput,
	touch_hud: TouchControlsHUD,
	runner_read: ChibiRunnerReadView,
	runner_collision_rid: RID
) -> bool:
	if not is_instance_valid(world_root) or not is_instance_valid(runner) \
			or not is_instance_valid(runner_read) \
			or not is_instance_valid(runner_input) or not is_instance_valid(touch_hud):
		return false
	var sky := world_root.world_sky as WorldSky
	if not is_instance_valid(sky):
		return false
	if not _bind_brush_library(world_root):
		return false
	_authored_root = world_root
	_runner_read = runner_read
	_runner_input = runner_input
	_touch_hud = touch_hud
	_runner_collision_rid = runner_collision_rid
	_terrain = world_root.terrain
	_fixture_authoring_adapter = WorldFixtureAuthoringAdapterScript.new() \
		as WorldFixtureAuthoringAdapter
	if _fixture_authoring_adapter == null:
		return false
	_fixture_authoring_adapter.setup_runtime(world_root.fixture_runtime)
	if not world_root.register_authoring_feature_adapter(_fixture_authoring_adapter):
		return false
	_placement_authoring_adapter = PlacementWorldAuthoringAdapterScript.new() as WorldAuthoringFeatureAdapter
	if _placement_authoring_adapter == null:
		return false
	(_placement_authoring_adapter as PlacementWorldAuthoringAdapter).setup_fixture_adapter(
		_fixture_authoring_adapter)
	if not world_root.register_authoring_feature_adapter(_placement_authoring_adapter):
		return false
	var terrain_context := world_root.authoring_context()
	var baseline_value: Variant = terrain_context.get("terrain_baseline_snapshot", {})
	var terrain_baseline: Dictionary = baseline_value if baseline_value is Dictionary else {}
	_terrain_authoring_adapter = TerrainAuthoringAdapterScript.new(terrain_baseline,
		str(terrain_context.get("terrain_seed_revision_id", ""))) as WorldAuthoringFeatureAdapter
	if _terrain_authoring_adapter == null \
			or not world_root.register_authoring_feature_adapter(_terrain_authoring_adapter):
		return false
	_foliage_authoring_adapter = FoliageAuthoringAdapterScript.new() as WorldAuthoringFeatureAdapter
	if _foliage_authoring_adapter == null \
			or not world_root.register_authoring_feature_adapter(_foliage_authoring_adapter):
		return false
	_water_authoring_adapter = WaterAuthoringAdapterScript.new() as WorldAuthoringFeatureAdapter
	if _water_authoring_adapter == null \
			or not world_root.register_authoring_feature_adapter(_water_authoring_adapter):
		return false
	var context := WorldDesignerContext.new()
	context.world_root = world_root
	context.runner = runner
	context.sky = sky
	context.focus_query = Callable(self, "_query_authored_world_focus")
	context.runner_position_query = Callable(_runner_read, "get_world_position")
	context.set_streaming_focus = Callable(world_root, "set_streaming_focus")
	context.restore_runner_streaming_focus = Callable(world_root, "restore_runner_streaming_focus")
	context.retain_runner_support = Callable(self, "_retain_runner_support")
	context.release_runner_support = Callable(self, "_release_runner_support")
	context.entry_denial_reason = Callable(self, "_check_designer_entry_policy")
	context.active_denial_reason = Callable(self, "_active_denial_reason")
	context.set_world_modal = Callable(touch_hud, "set_world_modal")
	context.guard_system_back = Callable(touch_hud, "guard_system_back")
	context.clear_gameplay_input = Callable(self, "_clear_runner_input")
	var authoring_state := world_root.authoring_context()
	_set_authoring_binding(authoring_state, false)
	context.edit_port = _authoring_edit_port
	context.authority_context = _authoring_authority
	context.write_denial_reason = Callable(self, "_write_denial_reason")
	bind(context)
	if not bind_hud(touch_hud):
		return false
	opened.connect(_on_editor_opened)
	closed.connect(_on_editor_closed)
	if not world_root.authoring_context_changed.is_connected(_on_authoring_context_changed):
		world_root.authoring_context_changed.connect(_on_authoring_context_changed)
	return true


func _bind_brush_library(world_root: AuthoredWorldRoot) -> bool:
	var tree := world_root.get_tree()
	var scene_root := tree.root if tree != null else null
	var save_hub := scene_root.get_node_or_null(^"SaveHub") if scene_root != null else null
	var app_value: Variant = save_hub.get("app") if is_instance_valid(save_hub) else null
	_brush_library_scope = app_value as SaveScope if app_value is SaveScope else null
	if _brush_library_scope == null or _brush_library_scope.is_closed():
		push_warning("My Brushes is unavailable because the app save scope is missing.")
		return false
	for participant: SaveParticipant in _brush_library_scope.participants():
		if participant.key == &"my_brushes" and participant is MyBrushesLibrary:
			_brush_library = participant as MyBrushesLibrary
			return true
	_brush_library = BrushLibraryScript.new() as MyBrushesLibrary
	if _brush_library == null or not _brush_library_scope.register(_brush_library):
		push_warning("My Brushes could not register with the app save scope.")
		return false
	return true


func _exit_tree() -> void:
	super._exit_tree()


func _on_authoring_context_changed(authoring_state: Dictionary) -> void:
	_set_authoring_binding(authoring_state, true)


func _set_authoring_binding(authoring_state: Dictionary, update_host: bool) -> void:
	var workspace_value: Variant = authoring_state.get("edits")
	var workspace := workspace_value as WorldAuthoringEdits if workspace_value is WorldAuthoringEdits else null
	var authority_value: Variant = authoring_state.get("authority")
	var authority := authority_value as RefCounted if authority_value is RefCounted else null
	var next_adapters: Array[WorldAuthoringFeatureAdapter] = []
	for adapter_value: Variant in authoring_state.get("feature_adapters", []):
		if adapter_value is WorldAuthoringFeatureAdapter:
			next_adapters.append(adapter_value as WorldAuthoringFeatureAdapter)
	if workspace == _authoring_workspace and authority == _authoring_authority \
			and _same_feature_adapters(next_adapters, _authoring_feature_adapters):
		if update_host:
			refresh_edit_permissions()
		return
	var next_port: WorldDesignerEditPort
	if workspace != null and authority != null:
		next_port = WorldDesignerEditPort.new(workspace, next_adapters)
	_authoring_workspace = workspace
	_authoring_authority = authority
	_authoring_feature_adapters = next_adapters
	_authoring_edit_port = next_port
	if update_host:
		update_edit_binding(_authoring_edit_port, _authoring_authority)


func _same_feature_adapters(
	left: Array[WorldAuthoringFeatureAdapter],
	right: Array[WorldAuthoringFeatureAdapter]
) -> bool:
	if left.size() != right.size():
		return false
	for index in left.size():
		if left[index] != right[index]:
			return false
	return true


func _write_denial_reason(_action: StringName) -> String:
	if not is_instance_valid(_authored_root) or not _authored_root.is_inside_tree():
		return "The authored world is changing."
	var authoring_state := _authored_root.authoring_context()
	if bool(authoring_state.get("can_edit", false)):
		return ""
	var reason := StringName(str(authoring_state.get("edit_block_reason", &"read_only_source")))
	match reason:
		&"developer_mode_required":
			return "Developer access is disabled."
		&"guest":
			return "World editing is unavailable to guests."
		&"recovery_ack_required":
			return "World recovery must be acknowledged before editing."
		&"session_not_running", &"world_not_ready":
			return "The authored world is not ready for editing."
		&"workspace_unavailable":
			return "The world editing workspace is unavailable."
		&"read_only_source":
			return "This world is read-only."
		_:
			return "World editing is unavailable right now."


func _check_designer_entry_policy() -> String:
	var world_reason := _published_world_denial_reason()
	if not world_reason.is_empty():
		return world_reason
	if not is_instance_valid(_touch_hud) or not _touch_hud.is_inside_tree():
		return "Designer Mode is unavailable because the HUD is changing."
	var tree := _authored_root.get_tree()
	if tree == null or tree.paused or _touch_hud.menu_open \
			or _touch_hud.is_gameplay_input_suppressed():
		return "Close the current menu before opening Designer Mode."
	if _runner_input.is_menu_open():
		return "Close the current world preview before opening Designer Mode."
	var console_session := _touch_hud.get_node_or_null(^"GameConsoleSession")
	if console_session == null or not console_session.has_method("is_developer_mode_enabled"):
		return "Designer Mode is unavailable because developer access is missing."
	if not bool(console_session.call("is_developer_mode_enabled")):
		return "Enable developer mode on the title screen by pressing the strawberry three times."
	if not _touch_hud.is_solo_console_session():
		return "Designer Mode is only available in a solo session."
	if not _runner_read.is_grounded():
		return "Designer Mode is unavailable until Chibi is grounded."
	return ""


func _active_denial_reason() -> String:
	var world_reason := _published_world_denial_reason()
	if not world_reason.is_empty():
		return world_reason
	if not is_instance_valid(_touch_hud):
		return "Designer Mode is unavailable because the HUD is changing."
	var console_session := _touch_hud.get_node_or_null(^"GameConsoleSession")
	if console_session == null or not console_session.has_method("is_developer_mode_enabled") \
			or not bool(console_session.call("is_developer_mode_enabled")):
		return "Developer access changed while Designer Mode was open."
	if not _touch_hud.is_solo_console_session():
		return "Designer Mode ended because this is no longer a solo session."
	return ""


func _published_world_denial_reason() -> String:
	if not is_instance_valid(_authored_root) or not _authored_root.is_inside_tree():
		return "The authored world is changing."
	var tree := _authored_root.get_tree()
	if tree == null or tree.current_scene != _authored_root or not _authored_root.is_publication_ready():
		return "Designer Mode is available only in the current published world."
	if not is_instance_valid(_runner_read) or not _runner_read.is_available():
		return "The runner is no longer available in this world."
	return ""


func _query_authored_world_focus(screen_position: Vector2) -> ShWorldEditorFocusResult:
	var editor := get_editor_session()
	if editor == null or not is_instance_valid(editor.camera):
		return ShWorldEditorFocusResult.miss("The editor camera is unavailable.")
	var world := editor.camera.get_world_3d()
	if world == null:
		return ShWorldEditorFocusResult.miss("The world viewport is unavailable.")
	var origin := editor.camera.project_ray_origin(screen_position)
	var direction := editor.camera.project_ray_normal(screen_position)
	if not origin.is_finite() or not direction.is_finite() or direction.is_zero_approx():
		return ShWorldEditorFocusResult.miss("The selected screen point is unavailable.")
	var query := PhysicsRayQueryParameters3D.create(
		origin, origin + direction * minf(128.0, WORLD_FOCUS_RAY_LENGTH_M), WORLD_COLLISION_MASK
	)
	var excluded: Array[RID] = []
	if _runner_collision_rid.is_valid():
		excluded.append(_runner_collision_rid)
	query.exclude = excluded
	var hit := world.direct_space_state.intersect_ray(query)
	if hit.is_empty():
		query.to = origin + direction * WORLD_FOCUS_RAY_LENGTH_M
		hit = world.direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return ShWorldEditorFocusResult.miss("No authored world surface was found.")
	var world_position: Vector3 = hit.get("position", Vector3.ZERO)
	if not world_position.is_finite():
		return ShWorldEditorFocusResult.miss("The selected world point is invalid.")
	var cell := _authored_root.cell_for_world_position(world_position)
	if not _authored_root.is_streaming_cell_ready(cell):
		return ShWorldEditorFocusResult.not_ready("That world cell is still loading.")
	return ShWorldEditorFocusResult.hit(world_position)


func _retain_runner_support(world_position: Vector3) -> Array[Vector2i]:
	var retained_cells: Array[Vector2i] = []
	var runner_cell := _authored_root.cell_for_world_position(world_position)
	_authored_root.retain_streaming_cell(runner_cell)
	retained_cells.append(runner_cell)
	var floor_owner_value: Variant = _floor_support_owner_cell()
	if floor_owner_value is Vector2i and not retained_cells.has(floor_owner_value):
		var floor_owner: Vector2i = floor_owner_value
		_authored_root.retain_streaming_cell(floor_owner)
		retained_cells.append(floor_owner)
	return retained_cells


func _release_runner_support(lease: Variant) -> void:
	if not is_instance_valid(_authored_root) or not lease is Array:
		return
	for cell: Vector2i in lease:
		_authored_root.release_streaming_cell(cell)


func _floor_support_owner_cell() -> Variant:
	if not is_instance_valid(_runner_read) or not _runner_read.is_grounded():
		return null
	var world_position := _runner_read.get_world_position()
	var capsule_center := _runner_read.get_capsule_center_world()
	if not world_position.is_finite() or not capsule_center.is_finite():
		return null
	var world := _authored_root.get_world_3d()
	var streamer := _authored_root.streamer
	if world == null or not is_instance_valid(streamer):
		return null
	var query := PhysicsRayQueryParameters3D.create(
		capsule_center + Vector3.UP * 0.08,
		world_position - Vector3.UP * 0.2,
		WORLD_COLLISION_MASK
	)
	var excluded: Array[RID] = []
	if _runner_collision_rid.is_valid():
		excluded.append(_runner_collision_rid)
	query.exclude = excluded
	var hit := world.direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return null
	var collider_value: Variant = hit.get("collider")
	if not collider_value is Node:
		return null
	var collider := collider_value as Node
	for cell: Vector2i in streamer.get_loaded_cells():
		var chunk := streamer.get_chunk(cell)
		if is_instance_valid(chunk) and (chunk == collider or chunk.is_ancestor_of(collider)):
			return cell
	return null


func _clear_runner_input() -> void:
	if is_instance_valid(_runner_input):
		_runner_input.clear_touch_input()


func _on_editor_opened() -> void:
	var editor := get_editor_session()
	if editor == null:
		return
	if is_instance_valid(_terrain):
		var prior: Variant = _terrain.get("clipmap_target")
		_prior_clipmap_target = prior
		_terrain.set("clipmap_target", editor.camera)
		if _terrain.get("clipmap_target") == editor.camera:
			_clipmap_override_active = true
		else:
			_terrain.set("clipmap_target", _prior_clipmap_target)
	_detach_editor_panels()
	if _tool_selector != null and is_instance_valid(_tool_selector):
		if _tool_selector.feature_selected.is_connected(_on_tool_selector_feature_selected):
			_tool_selector.feature_selected.disconnect(_on_tool_selector_feature_selected)
		_tool_selector.detach_from_editor()
	_tool_selector = null
	_tool_activations.clear()
	_placement_panel = PlacementPanelScript.new() as WorldDesignerPlacementPanel
	var placement_ready := _placement_panel != null and _placement_panel.bind(
		self, _authored_root, editor, Callable(self, "_placement_id_at_screen_position")) \
		and _placement_panel.attach_to_editor()
	if not placement_ready:
		if is_instance_valid(_placement_panel):
			_placement_panel.detach_from_editor()
		_placement_panel = null
		push_warning("Designer placement catalog could not be attached.")
	else:
		_fixture_panel = WorldFixturePanelScript.new() as WorldFixturePanel
		if _fixture_panel == null or not _fixture_panel.bind(self, _authored_root,
				editor, _placement_panel.placement_tool()) \
				or not _fixture_panel.attach_to_editor():
			if is_instance_valid(_fixture_panel):
				_fixture_panel.detach_from_editor()
			_fixture_panel = null
			push_warning("Designer fixture settings could not be attached.")
	_terrain_panel = TerrainPanelScript.new() as WorldDesignerTerrainPanel
	if _terrain_panel == null or not _terrain_panel.bind(self, _authored_root, editor) \
			or not _terrain_panel.attach_to_editor():
		if is_instance_valid(_terrain_panel):
			_terrain_panel.detach_from_editor()
		_terrain_panel = null
		push_warning("Designer terrain tools could not be attached.")
	_foliage_panel = FoliagePanelScript.new() as WorldDesignerFoliagePanel
	if _foliage_panel == null or not _foliage_panel.bind(
		self, _authored_root, editor, _brush_library) \
			or not _foliage_panel.attach_to_editor():
		if is_instance_valid(_foliage_panel):
			_foliage_panel.detach_from_editor()
		_foliage_panel = null
		push_warning("Designer foliage controls could not be attached.")
	_water_panel = WaterPanelScript.new() as WorldDesignerWaterPanel
	if _water_panel == null or not _water_panel.bind(self, _authored_root,
			editor, _authored_root.terrain_water_runtime):
		if is_instance_valid(_water_panel):
			_water_panel.detach_from_editor()
		_water_panel = null
		push_warning("Designer water controls could not be prepared.")
	else:
		_water_panel.set_active_feature(&"placement")
		if not _water_panel.attach_to_editor():
			_water_panel.detach_from_editor()
			_water_panel = null
			push_warning("Designer water controls could not be attached.")
	if placement_ready and _placement_panel != null:
		if not _placement_panel.tool_selected.is_connected(_on_editor_tool_selected):
			_placement_panel.tool_selected.connect(_on_editor_tool_selected)
	if _terrain_panel != null:
		if not _terrain_panel.tool_selected.is_connected(_on_editor_tool_selected):
			_terrain_panel.tool_selected.connect(_on_editor_tool_selected)
	if _foliage_panel != null:
		if not _foliage_panel.tool_selected.is_connected(_on_editor_tool_selected):
			_foliage_panel.tool_selected.connect(_on_editor_tool_selected)
	if _water_panel != null:
		if not _water_panel.tool_selected.is_connected(_on_editor_tool_selected):
			_water_panel.tool_selected.connect(_on_editor_tool_selected)
	_tool_selector = ToolSelectorScript.new() as WorldDesignerToolSelector
	var selector_ready := _tool_selector != null
	if selector_ready and placement_ready:
		selector_ready = _tool_selector.register_feature(&"placement", "Place")
	if selector_ready and _terrain_panel != null:
		selector_ready = _tool_selector.register_feature(&"terrain", "Terrain")
	if selector_ready and _foliage_panel != null:
		selector_ready = _tool_selector.register_feature(&"foliage", "Foliage")
	if selector_ready:
		selector_ready = _tool_selector.attach_to_editor(editor)
	if selector_ready and _water_panel != null:
		selector_ready = register_tool_feature(&"water", "Water",
			Callable(_water_panel, "select_water_tool"))
	if selector_ready:
		_tool_selector.feature_selected.connect(_on_tool_selector_feature_selected)
		if placement_ready and _placement_panel != null:
			_tool_activations[&"placement"] = Callable(_placement_panel, "select_placement_tool")
		if _terrain_panel != null:
			_tool_activations[&"terrain"] = Callable(_terrain_panel, "select_terrain_tool")
		if _foliage_panel != null:
			_tool_activations[&"foliage"] = Callable(_foliage_panel, "select_foliage_tool")
	else:
		if is_instance_valid(_tool_selector):
			_tool_selector.detach_from_editor()
		_tool_selector = null
		push_warning("Designer tool selector could not be attached.")
	if placement_ready and _placement_panel != null:
		_placement_panel.select_placement_tool()


func _detach_editor_panels() -> void:
	if _placement_panel != null and is_instance_valid(_placement_panel):
		if _placement_panel.tool_selected.is_connected(_on_editor_tool_selected):
			_placement_panel.tool_selected.disconnect(_on_editor_tool_selected)
		_placement_panel.detach_from_editor()
	_placement_panel = null
	if _fixture_panel != null and is_instance_valid(_fixture_panel):
		_fixture_panel.detach_from_editor()
		_fixture_panel = null
	if _terrain_panel != null and is_instance_valid(_terrain_panel):
		if _terrain_panel.tool_selected.is_connected(_on_editor_tool_selected):
			_terrain_panel.tool_selected.disconnect(_on_editor_tool_selected)
		_terrain_panel.detach_from_editor()
	_terrain_panel = null
	if _foliage_panel != null and is_instance_valid(_foliage_panel):
		if _foliage_panel.tool_selected.is_connected(_on_editor_tool_selected):
			_foliage_panel.tool_selected.disconnect(_on_editor_tool_selected)
		_foliage_panel.detach_from_editor()
	_foliage_panel = null
	if _water_panel != null and is_instance_valid(_water_panel):
		if _water_panel.tool_selected.is_connected(_on_editor_tool_selected):
			_water_panel.tool_selected.disconnect(_on_editor_tool_selected)
		_water_panel.detach_from_editor()
	_water_panel = null


func _on_editor_closed(_reason: StringName) -> void:
	if _fixture_panel != null and is_instance_valid(_fixture_panel):
		_fixture_panel.detach_from_editor()
	_fixture_panel = null
	if _terrain_panel != null and is_instance_valid(_terrain_panel):
		if _terrain_panel.tool_selected.is_connected(_on_editor_tool_selected):
			_terrain_panel.tool_selected.disconnect(_on_editor_tool_selected)
		_terrain_panel.detach_from_editor()
	_terrain_panel = null
	if _placement_panel != null and is_instance_valid(_placement_panel):
		if _placement_panel.tool_selected.is_connected(_on_editor_tool_selected):
			_placement_panel.tool_selected.disconnect(_on_editor_tool_selected)
		_placement_panel.detach_from_editor()
	_placement_panel = null
	if _foliage_panel != null and is_instance_valid(_foliage_panel):
		if _foliage_panel.tool_selected.is_connected(_on_editor_tool_selected):
			_foliage_panel.tool_selected.disconnect(_on_editor_tool_selected)
		_foliage_panel.detach_from_editor()
	_foliage_panel = null
	if _water_panel != null and is_instance_valid(_water_panel):
		if _water_panel.tool_selected.is_connected(_on_editor_tool_selected):
			_water_panel.tool_selected.disconnect(_on_editor_tool_selected)
		_water_panel.detach_from_editor()
	_water_panel = null
	if _tool_selector != null and is_instance_valid(_tool_selector):
		if _tool_selector.feature_selected.is_connected(_on_tool_selector_feature_selected):
			_tool_selector.feature_selected.disconnect(_on_tool_selector_feature_selected)
		_tool_selector.detach_from_editor()
	_tool_selector = null
	_tool_activations.clear()
	_active_tool_feature = &"placement"
	if _clipmap_override_active:
		if is_instance_valid(_terrain):
			_terrain.set("clipmap_target", _prior_clipmap_target)
		_clipmap_override_active = false
		_prior_clipmap_target = null


func _on_editor_tool_selected(feature_kind: StringName) -> void:
	if feature_kind not in [&"placement", &"terrain", &"foliage", &"water"]:
		return
	_active_tool_feature = feature_kind
	if _tool_selector != null and is_instance_valid(_tool_selector):
		_tool_selector.set_active_feature(feature_kind)
	if _fixture_panel != null and is_instance_valid(_fixture_panel) \
			and feature_kind == &"placement":
		_fixture_panel.refresh_selection()
	if _terrain_panel != null and is_instance_valid(_terrain_panel):
		_terrain_panel.set_active_feature(feature_kind)
	if _placement_panel != null and is_instance_valid(_placement_panel):
		_placement_panel.visible = feature_kind == &"placement"
	if _foliage_panel != null and is_instance_valid(_foliage_panel):
		_foliage_panel.set_active_feature(feature_kind)
	if _water_panel != null and is_instance_valid(_water_panel):
		_water_panel.set_active_feature(feature_kind)


## Add a feature label and its activation callback to the shared selector.
## Feature adapters and tools stay owned by their own game-side composition.
func register_tool_feature(
	feature_kind: StringName,
	label: String,
	activation: Callable
) -> bool:
	if _tool_selector == null or not is_instance_valid(_tool_selector) \
			or feature_kind.is_empty() or not activation.is_valid() \
			or _tool_activations.has(feature_kind):
		return false
	if not _tool_selector.register_feature(feature_kind, label):
		return false
	_tool_activations[feature_kind] = activation
	return true


func tool_selector() -> WorldDesignerToolSelector:
	return _tool_selector


func _on_tool_selector_feature_selected(feature_kind: StringName) -> void:
	var activation: Variant = _tool_activations.get(feature_kind)
	if not activation is Callable or not activation.is_valid():
		if _tool_selector != null:
			_tool_selector.set_active_feature(_active_tool_feature)
		return
	var result: Variant = activation.call()
	if not result is bool or not result:
		if _tool_selector != null and is_instance_valid(_tool_selector):
			_tool_selector.set_active_feature(_active_tool_feature)


func _placement_id_at_screen_position(screen_position: Vector2) -> Variant:
	var editor := get_editor_session()
	if editor == null or not is_instance_valid(editor.camera) \
			or not screen_position.is_finite():
		return &""
	var world := editor.camera.get_world_3d()
	if world == null:
		return &""
	var origin := editor.camera.project_ray_origin(screen_position)
	var direction := editor.camera.project_ray_normal(screen_position)
	if not origin.is_finite() or not direction.is_finite() or direction.is_zero_approx():
		return &""
	var query := PhysicsRayQueryParameters3D.create(
		origin,
		origin + direction * WORLD_FOCUS_RAY_LENGTH_M,
		AuthoredWorldRoot.DESIGNER_SELECTION_COLLISION_LAYER
	)
	query.collide_with_areas = true
	query.collide_with_bodies = false
	var hit := world.direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return &""
	var collider_value: Variant = hit.get("collider")
	if not collider_value is Node:
		return &""
	var collider := collider_value as Node
	while collider != null and collider != _authored_root:
		if collider.has_meta(&"placement_id"):
			var world_position: Vector3 = hit.get("position", Vector3.ZERO)
			if collider is Node3D:
				world_position = (collider as Node3D).global_position
			return {
				"placement_id": StringName(str(collider.get_meta(&"placement_id"))),
				"world_position": world_position,
			}
		collider = collider.get_parent()
	return &""
