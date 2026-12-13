class_name WorldFixturePanel
extends PanelContainer

## Contextual controls for the small approved set of gameplay fixtures. The
## panel submits typed intents through Designer Mode's active host and leaves
## preview, Apply/Cancel, and history with the shared editor session.

const OperationScript := preload("res://addons/sh_world_editor/types/sh_world_editor_operation.gd")
const FixtureIntent := preload("res://features/world_editor/fixtures/world_fixture_intent.gd")
const FixturePolicy := preload("res://features/world_editor/fixtures/world_fixture_policy.gd")
const PlacementReference := preload("res://features/world_editor/types/world_placement_reference.gd")

const PANEL_COLOR := Color("#f7e8d5")
const INK_COLOR := Color("#3b342f")
const BERRY_COLOR := Color("#a33647")
const BORDER_COLOR := Color("#c9a47f")
const PANEL_WIDTH := 320.0
const PANEL_GAP := 14.0

var _host: WorldDesignerHost
var _world_root: AuthoredWorldRoot
var _editor: Node
var _placement_tool: WorldDesignerPlacementTool
var _selected_ids: Array[StringName] = []
var _form: VBoxContainer
var _status: Label
var _pending_route_creation := false


func bind(host: WorldDesignerHost, world_root: AuthoredWorldRoot,
		editor: Node, placement_tool: WorldDesignerPlacementTool) -> bool:
	if not is_instance_valid(host) or not is_instance_valid(world_root) \
			or not is_instance_valid(editor) or not is_instance_valid(placement_tool) \
			or not placement_tool.has_signal("selection_changed") \
			or not placement_tool.has_signal("bubble_hidden") \
			or not placement_tool.has_signal("preview_active_changed"):
		return false
	_host = host
	_world_root = world_root
	_editor = editor
	_placement_tool = placement_tool
	if not _placement_tool.is_connected("selection_changed",
		Callable(self, "_on_selection_changed")):
		_placement_tool.connect("selection_changed", Callable(self, "_on_selection_changed"))
	if not _placement_tool.is_connected("bubble_hidden",
		Callable(self, "_on_bubble_hidden")):
		_placement_tool.connect("bubble_hidden", Callable(self, "_on_bubble_hidden"))
	if not _placement_tool.is_connected("preview_active_changed",
		Callable(self, "_on_preview_active_changed")):
		_placement_tool.connect("preview_active_changed",
			Callable(self, "_on_preview_active_changed"))
	if not _host.edit_result.is_connected(_on_edit_result):
		_host.edit_result.connect(_on_edit_result)
	_build_ui()
	return true


func attach_to_editor() -> bool:
	if not is_instance_valid(_editor) or not _editor.has_method("add_overlay_control") \
			or get_parent() != null:
		return false
	if not bool(_editor.call("add_overlay_control", self)):
		return false
	_layout_panel()
	return true


func refresh_selection() -> void:
	_refresh_selection()


func detach_from_editor() -> void:
	if is_instance_valid(_placement_tool):
		if _placement_tool.is_connected("selection_changed",
				Callable(self, "_on_selection_changed")):
			_placement_tool.disconnect("selection_changed", Callable(self, "_on_selection_changed"))
		if _placement_tool.is_connected("bubble_hidden",
				Callable(self, "_on_bubble_hidden")):
			_placement_tool.disconnect("bubble_hidden", Callable(self, "_on_bubble_hidden"))
		if _placement_tool.is_connected("preview_active_changed",
				Callable(self, "_on_preview_active_changed")):
			_placement_tool.disconnect("preview_active_changed",
				Callable(self, "_on_preview_active_changed"))
	if is_instance_valid(_host) and _host.edit_result.is_connected(_on_edit_result):
		_host.edit_result.disconnect(_on_edit_result)
	if is_instance_valid(_editor) and _editor.has_method("remove_overlay_control"):
		_editor.call("remove_overlay_control", self)
	elif is_instance_valid(self):
		queue_free()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", _panel_style())
	resized.connect(_layout_panel)


func _build_ui() -> void:
	if _form != null:
		return
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 7)
	add_child(column)
	var title := Label.new()
	title.text = "Fixture settings"
	title.add_theme_color_override("font_color", INK_COLOR)
	title.add_theme_font_size_override("font_size", 17)
	column.add_child(title)
	_form = VBoxContainer.new()
	_form.add_theme_constant_override("separation", 6)
	column.add_child(_form)
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.add_theme_color_override("font_color", Color("#64564a"))
	column.add_child(_status)
	custom_minimum_size.x = PANEL_WIDTH
	visible = false


func _on_selection_changed(placement_ids: Array, _anchor: Vector3) -> void:
	_selected_ids.clear()
	for value: Variant in placement_ids:
		if value is StringName and not value.is_empty() and not _selected_ids.has(value):
			_selected_ids.append(value)
	_refresh_selection()


func _on_bubble_hidden() -> void:
	visible = false


func _on_preview_active_changed(active: bool) -> void:
	if not visible or _status == null:
		return
	_status.text = "Preview ready. Apply or cancel in the selection bubble." \
		if active else "Preview closed."


func _refresh_selection() -> void:
	if _form == null:
		return
	for child: Node in _form.get_children():
		_form.remove_child(child)
		child.free()
	if _selected_ids.is_empty() or _host.is_read_only():
		visible = false
		return
	var snapshot := _current_snapshot()
	if snapshot.is_empty():
		visible = false
		return
	var placements := _placement_index(snapshot)
	var selected: Array[Dictionary] = []
	for placement_id in _selected_ids:
		var entry: Dictionary = placements.get(String(placement_id), {})
		if not entry.is_empty():
			selected.append(entry)
	if selected.is_empty():
		visible = false
		return
	var selected_beam: Dictionary = _only_single_selected_asset(selected,
		FixturePolicy.BALANCE_BEAM_ASSET)
	var selected_bridge: Dictionary = _only_single_selected_asset(selected,
		FixturePolicy.STATIC_BRIDGE_ASSET)
	var selected_routes := _selected_assets(selected, FixturePolicy.BALANCE_ROPE_ASSET)
	var selected_posts := _selected_post_references(snapshot)
	if not selected_beam.is_empty():
		_build_beam_controls(selected_beam.record)
	elif not selected_bridge.is_empty():
		_build_bridge_controls(selected_bridge.record)
	elif selected_routes.size() == 1:
		_build_existing_route_controls(selected_routes[0].record, selected_posts)
	elif selected_routes.is_empty() and selected_posts.size() >= FixturePolicy.MIN_ROUTE_POSTS:
		_build_new_route_controls(selected_posts)
	else:
		_add_hint("Select a beam or bridge to tune it. Select posts in order to connect a balance rope.")
	visible = true
	_layout_panel()


func _build_beam_controls(record: Dictionary) -> void:
	var overrides: Dictionary = record.get("overrides", {})
	_add_hint("Choose a setting to preview. Apply or cancel in the selection bubble.")
	_add_beam_setting_row("Length (m)", FixturePolicy.BalanceBeamSetting.LENGTH,
		float(overrides.get("beam_length", 8.0)), 1.0, 32.0, 0.25)
	_add_beam_setting_row("Radius (m)", FixturePolicy.BalanceBeamSetting.RADIUS,
		float(overrides.get("beam_radius", 0.14)), 0.05, 1.0, 0.01)


func _add_beam_setting_row(label: String, setting: int, value: float,
		minimum: float, maximum: float, step: float) -> void:
	var row := HBoxContainer.new()
	_form.add_child(row)
	var caption := Label.new()
	caption.text = label
	caption.custom_minimum_size.x = 92.0
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	caption.add_theme_color_override("font_color", INK_COLOR)
	row.add_child(caption)
	var field := SpinBox.new()
	field.min_value = minimum
	field.max_value = maximum
	field.step = step
	field.value = clampf(value, minimum, maximum)
	field.custom_minimum_size.x = 92.0
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(field)
	var preview := _button("Preview", func() -> void:
		var reference := _selected_fixture_reference(FixturePolicy.BALANCE_BEAM_ASSET)
		if reference != null:
			_submit_intent(FixtureIntent.set_balance_beam_setting(
				reference, setting, field.value))
	)
	row.add_child(preview)


func _build_bridge_controls(record: Dictionary) -> void:
	_add_hint("Collision applies to this bridge instance only. Apply or cancel in the selection bubble.")
	var row := HBoxContainer.new()
	_form.add_child(row)
	var modes := OptionButton.new()
	modes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	modes.add_item("Authored default", FixturePolicy.CollisionMode.AUTHORED_DEFAULT)
	modes.add_item("Pass through", FixturePolicy.CollisionMode.DISABLED)
	modes.add_item("Generate mesh collision", FixturePolicy.CollisionMode.MESH_GENERATED)
	var current := int(record.get("overrides", {}).get("collision_mode",
		FixturePolicy.CollisionMode.AUTHORED_DEFAULT))
	var selected_index := modes.get_item_index(current)
	if selected_index >= 0:
		modes.select(selected_index)
	row.add_child(modes)
	row.add_child(_button("Preview", func() -> void:
		var reference := _selected_fixture_reference(FixturePolicy.STATIC_BRIDGE_ASSET)
		if reference != null:
			_submit_intent(FixtureIntent.set_bridge_collision_mode(
				reference, modes.get_selected_id()))
	))


func _build_existing_route_controls(record: Dictionary,
		selected_posts: Array[WorldPlacementReference]) -> void:
	var route_refs := _route_references(record)
	_add_hint("Route has %d linked posts. Select more posts in tap order to replace or extend it." % route_refs.size())
	if selected_posts.is_empty():
		_add_hint("Turn on Multi-select, select this route, then tap the posts in order.")
		return
	var replace_button := _button("Replace route with selected posts", func() -> void:
		var route_reference := _selected_fixture_reference(FixturePolicy.BALANCE_ROPE_ASSET)
		if route_reference != null:
			_submit_intent(FixtureIntent.set_balance_rope_route(route_reference,
				selected_posts))
	)
	replace_button.disabled = selected_posts.size() < FixturePolicy.MIN_ROUTE_POSTS \
		or selected_posts.size() > FixturePolicy.MAX_ROUTE_POSTS
	_form.add_child(replace_button)
	var appended := route_refs.duplicate()
	for post_reference in selected_posts:
		if not _contains_reference(appended, post_reference):
			appended.append(post_reference)
	var append_button := _button("Append selected posts", func() -> void:
		var route_reference := _selected_fixture_reference(FixturePolicy.BALANCE_ROPE_ASSET)
		if route_reference != null:
			_submit_intent(FixtureIntent.set_balance_rope_route(route_reference,
				appended))
	)
	append_button.disabled = appended.size() == route_refs.size() \
		or appended.size() > FixturePolicy.MAX_ROUTE_POSTS
	_form.add_child(append_button)


func _build_new_route_controls(selected_posts: Array[WorldPlacementReference]) -> void:
	_add_hint("Connects posts in tap order and snaps the rope ends to their anchors. The preview is temporary until you Apply.")
	var ordered_posts := selected_posts.duplicate()
	var connect_button := _button("Connect selected posts", func() -> void:
		_pending_route_creation = true
		_submit_intent(FixtureIntent.create_balance_rope_route(ordered_posts))
	)
	connect_button.disabled = ordered_posts.size() > FixturePolicy.MAX_ROUTE_POSTS
	_form.add_child(connect_button)


func _submit_intent(intent: WorldFixtureIntent) -> void:
	if not is_instance_valid(_host) or _host.is_read_only() \
			or intent == null or not intent.validation_code().is_empty():
		return
	if not is_instance_valid(_placement_tool) \
			or not _placement_tool.has_method("request_operation"):
		_status.text = "Select the placement tool before previewing fixture settings."
		return
	_status.text = "Building a preview…"
	# Let the active tool own its preview lifecycle. This routes the operation
	# through the existing session to the host and reveals its Apply/Cancel UI.
	if not bool(_placement_tool.call("request_operation", OperationScript.preview(intent))):
		_pending_route_creation = false
		_status.text = "Select the placement tool before previewing fixture settings."


func _on_edit_result(result: WorldDesignerEditResult) -> void:
	if not visible or result == null:
		return
	if result.succeeded:
		_status.text = "Working revision updated. Use Save to keep it." \
			if result.receipt_id >= 0 else "Preview ready. Apply or cancel in the selection bubble."
		if _pending_route_creation and result.receipt_id >= 0:
			_pending_route_creation = false
			if is_instance_valid(_placement_tool) \
					and _placement_tool.has_method("set_select_mode"):
				_placement_tool.call("set_select_mode", true)
	else:
		_status.text = result.message if not result.message.is_empty() \
			else "That fixture setting could not be previewed."
		_pending_route_creation = false


func _current_snapshot() -> Dictionary:
	if not is_instance_valid(_world_root):
		return {}
	var context := _world_root.authoring_context()
	var edits: Variant = context.get("edits")
	if edits is WorldAuthoringEdits:
		return (edits as WorldAuthoringEdits).snapshot()
	return {}


func _placement_index(snapshot: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for cell_value: Variant in snapshot.get("chunks", {}).keys():
		if not cell_value is Vector2i:
			continue
		var cell: Vector2i = cell_value
		var chunk: Dictionary = snapshot.chunks[cell]
		for index in chunk.get("placements", []).size():
			var record: Dictionary = chunk.placements[index]
			result[str(record.get("placement_id", ""))] = {
				"cell": cell,
				"record": record,
				"index": index,
			}
	return result


func _only_single_selected_asset(selected: Array[Dictionary], asset_id: StringName) -> Dictionary:
	if selected.size() != 1:
		return {}
	var entries := _selected_assets(selected, asset_id)
	return entries[0] if entries.size() == 1 else {}


func _selected_assets(selected: Array[Dictionary], asset_id: StringName) -> Array[Dictionary]:
	var matches: Array[Dictionary] = []
	for entry: Dictionary in selected:
		if str(entry.record.get("asset_id", "")) == String(asset_id):
			matches.append(entry)
	return matches


func _selected_post_references(snapshot: Dictionary) -> Array[WorldPlacementReference]:
	var records := _placement_index(snapshot)
	var refs: Array[WorldPlacementReference] = []
	var level_id := StringName(str(snapshot.get("manifest", {}).get("level_id", "")))
	for placement_id in _selected_ids:
		var entry: Dictionary = records.get(String(placement_id), {})
		if entry.is_empty() or str(entry.record.get("asset_id", "")) \
				!= String(FixturePolicy.BALANCE_ROPE_POST_ASSET):
			continue
		var reference := PlacementReference.new(level_id, placement_id,
			FixturePolicy.BALANCE_ROPE_POST_ASSET) as WorldPlacementReference
		if reference.is_valid():
			refs.append(reference)
	return refs
func _selected_fixture_reference(asset_id: StringName) -> WorldPlacementReference:
	var snapshot := _current_snapshot()
	var records := _placement_index(snapshot)
	var matches: Array[Dictionary] = []
	for placement_id in _selected_ids:
		var entry: Dictionary = records.get(String(placement_id), {})
		if not entry.is_empty() and str(entry.record.get("asset_id", "")) == String(asset_id):
			matches.append(entry)
	if matches.size() != 1:
		return null
	return PlacementReference.new(StringName(str(snapshot.manifest.get("level_id", ""))),
		StringName(str(matches[0].record.get("placement_id", ""))),
		asset_id) as WorldPlacementReference


func _route_references(record: Dictionary) -> Array[WorldPlacementReference]:
	var refs: Array[WorldPlacementReference] = []
	for value: Variant in record.get("feature_data", {}).get("ordered_refs", []):
		var reference := PlacementReference.from_wire_record(value) as WorldPlacementReference
		if reference != null:
			refs.append(reference)
	return refs


func _contains_reference(values: Array[WorldPlacementReference],
		reference: WorldPlacementReference) -> bool:
	for value in values:
		if value.same_identity(reference):
			return true
	return false


func _add_hint(message: String) -> void:
	var label := Label.new()
	label.text = message
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_color_override("font_color", INK_COLOR)
	_form.add_child(label)


func _button(label: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = label
	button.custom_minimum_size.y = 42.0
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.focus_mode = Control.FOCUS_ALL
	button.add_theme_color_override("font_color", INK_COLOR)
	button.add_theme_stylebox_override("normal", _button_style(Color("#fff8ed"), BORDER_COLOR))
	button.add_theme_stylebox_override("hover", _button_style(Color("#fff1d3"), Color("#e2b85f")))
	button.add_theme_stylebox_override("pressed", _button_style(Color("#f4d9ac"), BERRY_COLOR))
	button.pressed.connect(callback)
	return button


func _panel_style() -> StyleBoxFlat:
	return _button_style(PANEL_COLOR, BERRY_COLOR)


func _button_style(background: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(2)
	style.set_corner_radius_all(12)
	style.content_margin_left = 12.0
	style.content_margin_right = 12.0
	style.content_margin_top = 10.0
	style.content_margin_bottom = 10.0
	return style


func _layout_panel() -> void:
	if not is_inside_tree():
		return
	var viewport_size := get_viewport_rect().size
	var width := minf(PANEL_WIDTH, maxf(200.0, viewport_size.x - 24.0))
	var top := 76.0
	size = Vector2(width, minf(maxf(1.0, get_combined_minimum_size().y),
		maxf(160.0, viewport_size.y - top - 12.0)))
	position = Vector2(maxf(12.0, viewport_size.x - size.x - 12.0), top)
