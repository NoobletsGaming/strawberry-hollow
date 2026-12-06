@tool
extends EditorPlugin

const PLACEMENT_SCRIPT: Script = preload("res://features/water/river/river_placement_3d.gd")
const SECTION_SCRIPT: Script = preload("res://features/water/river/river_section_3d.gd")
const WATERFALL_SCRIPT: Script = preload("res://features/water/river/river_waterfall_3d.gd")
const WATER_BODY_SCRIPT: Script = preload("res://features/water/scripts/water_body_3d.gd")
const WATER_PROFILE_SCRIPT: Script = preload("res://features/water/scripts/water_profile.gd")
const WATER_BODY_SCENE: PackedScene = preload("res://features/water/water_body_3d.tscn")
const DEFAULT_WATER_PROFILE: Resource = preload("res://features/water/profiles/default_water_profile.tres")
const RIVER_GIZMO_SCRIPT: Script = preload("res://addons/chibi_river/river_gizmo.gd")

enum WaterMode { STILL, FLOWING }
enum PlacementKind { NONE, STILL, RIVER }

var river_gizmo: EditorNode3DGizmoPlugin
var placement_panel: ScrollContainer
var status_label: Label
var help_label: Label
var place_button: Button
var finish_button: Button
var add_point_button: Button
var remove_point_button: Button
var refit_button: Button
var add_waterfall_button: Button
var connect_water_button: Button
var mode_option: OptionButton
var surface_height_control: SpinBox
var max_depth_control: SpinBox
var flow_speed_control: SpinBox
var waterfall_width_control: SpinBox
var profile_picker: EditorResourcePicker

var _placement: Node3D
var _waterfall: Node3D
var _terrain: Node3D
var _water_body: Node3D
var _water_fixture: Node
var _placement_kind: int = PlacementKind.NONE
var _water_mode: int = WaterMode.STILL
var _finish_after_next_point: bool = false
var _syncing_controls: bool = false
var _default_surface_height: float = 0.0
var _default_max_depth: float = 1.2
var _default_flow_speed: float = 0.7
var _default_waterfall_width: float = 1.0
var _default_water_profile: Resource = DEFAULT_WATER_PROFILE


func _enter_tree() -> void:
	set_input_event_forwarding_always_enabled()
	river_gizmo = RIVER_GIZMO_SCRIPT.new()
	river_gizmo.undo_redo = get_undo_redo()
	add_node_3d_gizmo_plugin(river_gizmo)
	_build_panel()
	add_control_to_dock(DOCK_SLOT_RIGHT_BL, placement_panel)
	get_editor_interface().get_selection().selection_changed.connect(_on_selection_changed)
	get_undo_redo().history_changed.connect(_on_editor_history_changed)
	get_undo_redo().version_changed.connect(_on_editor_history_changed)
	scene_changed.connect(_on_scene_changed)
	_refresh_selection()
	_refresh_panel()


func _exit_tree() -> void:
	var selection := get_editor_interface().get_selection()
	if selection.selection_changed.is_connected(_on_selection_changed):
		selection.selection_changed.disconnect(_on_selection_changed)
	var undo_redo := get_undo_redo()
	if undo_redo.history_changed.is_connected(_on_editor_history_changed):
		undo_redo.history_changed.disconnect(_on_editor_history_changed)
	if undo_redo.version_changed.is_connected(_on_editor_history_changed):
		undo_redo.version_changed.disconnect(_on_editor_history_changed)
	if scene_changed.is_connected(_on_scene_changed):
		scene_changed.disconnect(_on_scene_changed)
	if placement_panel != null:
		remove_control_from_docks(placement_panel)
		placement_panel.queue_free()
	if river_gizmo != null:
		remove_node_3d_gizmo_plugin(river_gizmo)


func _build_panel() -> void:
	placement_panel = ScrollContainer.new()
	placement_panel.name = "Chibi Water"
	placement_panel.custom_minimum_size = Vector2(240.0, 240.0)
	placement_panel.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	placement_panel.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	placement_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	placement_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var content := VBoxContainer.new()
	content.name = "WaterPlacementControls"
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	placement_panel.add_child(content)

	var heading := Label.new()
	heading.text = "Water Placement"
	heading.add_theme_font_size_override("font_size", 16)
	content.add_child(heading)

	status_label = Label.new()
	status_label.name = "WaterStatus"
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.custom_minimum_size = Vector2(220.0, 54.0)
	content.add_child(status_label)

	mode_option = OptionButton.new()
	mode_option.name = "WaterMode"
	mode_option.add_item("Still", WaterMode.STILL)
	mode_option.add_item("Flowing", WaterMode.FLOWING)
	mode_option.item_selected.connect(_on_mode_selected)
	_add_labeled_control(content, "Mode", mode_option)

	place_button = Button.new()
	place_button.name = "CreateWater"
	place_button.pressed.connect(_on_place_pressed)
	content.add_child(place_button)

	connect_water_button = Button.new()
	connect_water_button.name = "ConnectWaterBody"
	connect_water_button.text = "Connect Water Body"
	connect_water_button.tooltip_text = "Add a saved WaterBody3D linked to this existing path."
	connect_water_button.pressed.connect(_on_connect_water_pressed)
	content.add_child(connect_water_button)

	finish_button = Button.new()
	finish_button.name = "FinishPlacement"
	finish_button.text = "Finish Placement"
	finish_button.pressed.connect(finish_placement)
	content.add_child(finish_button)

	add_point_button = Button.new()
	add_point_button.name = "AddPoint"
	add_point_button.text = "Add Point at Click"
	add_point_button.pressed.connect(_on_add_point_pressed)
	content.add_child(add_point_button)

	add_waterfall_button = Button.new()
	add_waterfall_button.name = "AddWaterfall"
	add_waterfall_button.text = "Add Waterfall"
	add_waterfall_button.tooltip_text = "Select an upstream RiverSection3D. This connects it to the next downstream section when there is a clear drop."
	add_waterfall_button.pressed.connect(_on_add_waterfall_pressed)
	content.add_child(add_waterfall_button)

	remove_point_button = Button.new()
	remove_point_button.name = "RemovePoint"
	remove_point_button.text = "Remove Point"
	remove_point_button.pressed.connect(remove_selected_point)
	content.add_child(remove_point_button)

	refit_button = Button.new()
	refit_button.name = "RefitToTerrain"
	refit_button.text = "Refit to Terrain"
	refit_button.tooltip_text = "Recompute each waterline from the current Terrain3D surface and the saved bed offset."
	refit_button.pressed.connect(refit_to_terrain)
	content.add_child(refit_button)

	surface_height_control = _make_spin_box("SurfaceHeight", -500.0, 500.0, 0.05)
	surface_height_control.tooltip_text = "Water surface elevation. Set this before Still placement or edit a selected water body."
	surface_height_control.value_changed.connect(_on_surface_height_changed)
	_add_labeled_control(content, "Surface Y", surface_height_control)

	max_depth_control = _make_spin_box("MaxDepth", 0.01, 50.0, 0.01)
	max_depth_control.tooltip_text = "Still-water maximum depth. For flowing water, this is only a fallback when terrain depth sampling is unavailable."
	max_depth_control.value_changed.connect(_on_max_depth_changed)
	_add_labeled_control(content, "Max depth", max_depth_control)

	flow_speed_control = _make_spin_box("FlowSpeed", 0.0, 10.0, 0.05)
	flow_speed_control.tooltip_text = "Edits the selected section, or every section when the path/body is selected. New sections use this value."
	flow_speed_control.value_changed.connect(_on_flow_speed_changed)
	_add_labeled_control(content, "Flow speed", flow_speed_control)

	waterfall_width_control = _make_spin_box("WaterfallWidth", 0.5, 1.5, 0.05)
	waterfall_width_control.allow_lesser = false
	waterfall_width_control.tooltip_text = "Scale the saved waterfall sheet and landing width. Select a waterfall to edit its width."
	waterfall_width_control.value_changed.connect(_on_waterfall_width_changed)
	_add_labeled_control(content, "Fall width", waterfall_width_control)

	profile_picker = EditorResourcePicker.new()
	profile_picker.name = "WaterProfile"
	profile_picker.base_type = "WaterProfile"
	profile_picker.custom_minimum_size = Vector2(0.0, 32.0)
	profile_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	profile_picker.resource_changed.connect(_on_profile_changed)
	_add_labeled_control(content, "Appearance", profile_picker)

	help_label = Label.new()
	help_label.name = "WaterHelp"
	help_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help_label.text = "Still outline: select WaterBody3D and edit its Outline field in the Inspector. Still water has no directional current."
	help_label.custom_minimum_size = Vector2(220.0, 48.0)
	content.add_child(help_label)

	var hint := Label.new()
	hint.name = "PlacementHint"
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.text = "Still: click a horizontal water level. Flowing: select Terrain3D, place a river, then click ordered sections. Escape finishes placement."
	hint.custom_minimum_size = Vector2(220.0, 48.0)
	content.add_child(hint)


func _add_labeled_control(parent: VBoxContainer, label_text: String, control: Control) -> void:
	var row := HBoxContainer.new()
	row.name = "%sRow" % control.name
	var label := Label.new()
	label.text = label_text
	label.custom_minimum_size = Vector2(74.0, 0.0)
	row.add_child(label)
	row.add_child(control)
	parent.add_child(row)


func _make_spin_box(control_name: String, minimum: float, maximum: float, step: float) -> SpinBox:
	var control := SpinBox.new()
	control.name = control_name
	control.min_value = minimum
	control.max_value = maximum
	control.step = step
	control.allow_greater = true
	control.allow_lesser = true
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return control


func _on_mode_selected(index: int) -> void:
	_water_mode = int(mode_option.get_item_id(index))
	_refresh_panel()


func _on_place_pressed() -> void:
	if _water_mode == WaterMode.STILL:
		_placement_kind = PlacementKind.STILL
		_finish_after_next_point = true
		_set_status("Click the view to place still water at Y=%.2f. Change Surface Y first if needed; Escape cancels." % _default_surface_height)
		_refresh_panel()
		return
	begin_placement()


func _on_connect_water_pressed() -> void:
	if not _is_live_placement(_placement):
		_set_status("Select an existing river path before connecting a water body.")
		return
	if _find_water_body_for_placement(_placement) != null:
		_set_status("This river already has a linked WaterBody3D.")
		_refresh_selection()
		_refresh_panel()
		return
	var scene_root := get_editor_interface().get_edited_scene_root()
	if scene_root == null:
		_set_status("Open a scene before connecting a WaterBody3D.")
		return
	var body := _make_river_water_body(scene_root, _placement)
	if body == null:
		_set_status("The river water body could not be created.")
		return
	_add_saved_node(scene_root, body, "Connect water body to river")
	_water_body = body
	_water_fixture = null
	_set_status("Saved WaterBody3D connected to %s." % _placement.name)
	_select_node(_placement)
	_refresh_panel()


func _on_add_point_pressed() -> void:
	if not _is_live_placement(_placement):
		_set_status("Select a river path before adding a point.")
		return
	_placement_kind = PlacementKind.RIVER
	_finish_after_next_point = true
	_set_status("Click Terrain3D once to add a river point.")
	_refresh_panel()


func _on_add_waterfall_pressed() -> void:
	if not _is_live_placement(_placement):
		_set_status("Select a river path or one of its RiverSection3D points before adding a waterfall.")
		return
	var upstream := _explicitly_selected_section() as RiverSection3D
	if upstream == null:
		_set_status("Select the upstream RiverSection3D where the drop starts, then choose Add Waterfall.")
		return
	var sections: Array = _placement.call("get_sections")
	var upstream_index: int = _placement.call("get_section_index", upstream)
	if upstream_index < 0 or upstream_index >= sections.size():
		_set_status("The selected section is not part of this river. Select a river point and try again.")
		return
	if upstream_index + 1 >= sections.size():
		_set_status("There is no next downstream section after %s. Add a river point below the drop, then select the upstream point." % upstream.name)
		return
	var downstream := sections[upstream_index + 1] as RiverSection3D
	var linked_water := _find_water_body_for_placement(_placement)
	if linked_water != null and bool(linked_water.get("river_only")) == false:
		_set_status("This river's linked WaterBody3D renders a flat surface over the drop. Set it to River Only before adding a waterfall; an unlinked river draft can be prepared first.")
		return
	if bool(_placement.call("has_waterfall_record_between", upstream, downstream)):
		_set_status("A waterfall already connects %s to %s." % [upstream.name, downstream.name])
		return
	var geometry_error := _waterfall_pair_error(upstream, downstream)
	if not geometry_error.is_empty():
		_set_status(geometry_error)
		return
	var scene_root := get_editor_interface().get_edited_scene_root()
	if scene_root == null:
		_set_status("Open a scene before adding a waterfall.")
		return
	var waterfall := WATERFALL_SCRIPT.new() as Node3D
	if waterfall == null:
		_set_status("RiverWaterfall3D could not be created. Check the waterfall feature script.")
		return
	waterfall.name = _unique_child_name(_placement, "Waterfall_%02d" % upstream_index)
	waterfall.set("upstream_path", NodePath("../%s" % upstream.name))
	waterfall.set("downstream_path", NodePath("../%s" % downstream.name))
	waterfall.set("width_scale", _default_waterfall_width)

	# Attach briefly so the relative sibling paths resolve during the feature's own validation.
	_placement.add_child(waterfall, true)
	var validation_error := ""
	if waterfall.has_method("get_drop_validation_error"):
		validation_error = String(waterfall.call("get_drop_validation_error"))
	var valid_drop := bool(waterfall.call("is_valid_drop"))
	_placement.remove_child(waterfall)
	if not valid_drop:
		waterfall.free()
		if validation_error.is_empty():
			validation_error = _waterfall_pair_error(upstream, downstream)
		if validation_error.is_empty():
			validation_error = "These river points cannot support a waterfall. Move the downstream point lower and give the fall enough downstream space."
		_set_status(validation_error)
		return

	var undo_redo := get_undo_redo()
	undo_redo.create_action("Add river waterfall", UndoRedo.MERGE_DISABLE, scene_root)
	undo_redo.add_do_method(_placement, "add_child", waterfall, true)
	undo_redo.add_do_property(waterfall, "owner", scene_root)
	undo_redo.add_do_method(_placement, "notify_path_changed")
	undo_redo.add_undo_method(_placement, "remove_child", waterfall)
	undo_redo.add_undo_method(_placement, "notify_path_changed")
	undo_redo.add_do_reference(waterfall)
	undo_redo.commit_action()
	_waterfall = waterfall
	_default_waterfall_width = float(waterfall.get("width_scale"))
	_select_node(waterfall)
	_set_status("Waterfall saved from %s to %s. Move either river point to adjust the lip or landing; edit Fall width here." % [upstream.name, downstream.name])
	_refresh_panel()


func _waterfall_pair_error(upstream: Node3D, downstream: Node3D) -> String:
	if upstream == null or downstream == null or not is_instance_valid(upstream) or not is_instance_valid(downstream):
		return "The selected river points are no longer available. Select the upstream point again."
	var upstream_position := upstream.global_position
	var downstream_position := downstream.global_position
	if not upstream_position.is_finite() or not downstream_position.is_finite():
		return "The selected river points have invalid positions. Move both points to finite positions before adding a waterfall."
	var vertical_drop := upstream_position.y - downstream_position.y
	if vertical_drop <= 0.0:
		return "The next downstream point is higher than the selected point. This reverses the fall; select the upper point or move the downstream waterline lower."
	if vertical_drop < 0.35:
		return "This drop is only %.2f m. Waterfalls need at least 0.35 m of fall; lower the next downstream point." % vertical_drop
	var projected_length := Vector2(downstream_position.x - upstream_position.x, downstream_position.z - upstream_position.z).length()
	if projected_length <= 0.01:
		return "These points share almost the same XZ position. Move the downstream point along the river so the falling sheet has room to land."
	return ""


func _waterfall_invalid_reason(waterfall: Node3D) -> String:
	if waterfall != null and waterfall.has_method("get_drop_validation_error"):
		var detail := str(waterfall.call("get_drop_validation_error"))
		if not detail.is_empty():
			return detail
	if waterfall != null and waterfall.has_method("get_upstream_section") and waterfall.has_method("get_downstream_section"):
		var upstream := waterfall.call("get_upstream_section") as Node3D
		var downstream := waterfall.call("get_downstream_section") as Node3D
		var geometry_error := _waterfall_pair_error(upstream, downstream)
		if not geometry_error.is_empty():
			return geometry_error
	return "The saved waterfall no longer has a valid adjacent drop. Check its section paths and lower the next downstream point."


func _on_selection_changed() -> void:
	_refresh_selection()
	_refresh_panel()


func _on_scene_changed(_root: Node) -> void:
	_placement = null
	_terrain = null
	_water_body = null
	_water_fixture = null
	_placement_kind = PlacementKind.NONE
	_finish_after_next_point = false
	_refresh_selection()
	_refresh_panel()


func _handles(object: Object) -> bool:
	return _is_placement(object) or (_is_section(object) and _is_placement(object.get_parent()))


func _edit(_object: Object) -> void:
	_refresh_selection()
	_refresh_panel()


func _forward_3d_gui_input(camera: Camera3D, event: InputEvent) -> AfterGUIInput:
	if _placement_kind == PlacementKind.NONE:
		return AFTER_GUI_INPUT_PASS
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		finish_placement()
		return AFTER_GUI_INPUT_STOP
	if not (event is InputEventMouseButton):
		return AFTER_GUI_INPUT_PASS
	var mouse_event := event as InputEventMouseButton
	if not mouse_event.pressed or mouse_event.button_index != MOUSE_BUTTON_LEFT:
		return AFTER_GUI_INPUT_PASS
	if Input.is_key_pressed(KEY_ALT):
		return AFTER_GUI_INPUT_PASS

	if _placement_kind == PlacementKind.STILL:
		var still_position := _horizontal_plane_intersection(camera, mouse_event.position, _default_surface_height)
		if still_position == null:
			_set_status("That click does not reach the selected horizontal water level. Adjust Surface Y or the view angle.")
			return AFTER_GUI_INPUT_STOP
		var created_water := _create_still_water(still_position)
		if created_water == null:
			return AFTER_GUI_INPUT_STOP
		_placement_kind = PlacementKind.NONE
		_finish_after_next_point = false
		_set_status("Still WaterBody3D saved at Y=%.2f. Edit Outline in the Inspector or adjust Max depth and Appearance here." % created_water.global_position.y)
		_refresh_panel()
		return AFTER_GUI_INPUT_STOP

	if not _is_live_placement(_placement):
		_set_status("Select a river path before adding points.")
		return AFTER_GUI_INPUT_STOP
	var position := _terrain_intersection(camera, mouse_event.position)
	if position == null:
		_set_status("No Terrain3D surface at that click. Move over a loaded terrain region.")
		return AFTER_GUI_INPUT_STOP
	if add_point_at(position) == null:
		return AFTER_GUI_INPUT_STOP
	if _finish_after_next_point:
		_finish_after_next_point = false
		finish_placement()
	else:
		_set_status("Point added. Continue clicking, or choose Finish Placement.")
	return AFTER_GUI_INPUT_STOP


## Public entry point used by the placement dock and editor harnesses.
func begin_placement(terrain: Node = null) -> Node3D:
	if _is_live_placement(_placement):
		_placement_kind = PlacementKind.RIVER
		_finish_after_next_point = false
		if _water_body == null:
			_set_status("River draft selected. No runtime WaterBody3D is linked. Connect Water Body when you want to create one; path selection alone does not change it.")
		else:
			_set_status("Click Terrain3D to append points to %s. Its linked water body remains in place." % _placement.name)
		_refresh_panel()
		return _placement

	if terrain == null:
		terrain = _terrain
	if not _is_terrain(terrain):
		for selected in get_editor_interface().get_selection().get_selected_nodes():
			if _is_terrain(selected):
				terrain = selected
				break
	if not _is_terrain(terrain):
		_set_status("Select a Terrain3D node to place a flowing river. Still water does not need Terrain3D.")
		return null
	var scene_root := get_editor_interface().get_edited_scene_root()
	if scene_root == null or (scene_root != terrain and not scene_root.is_ancestor_of(terrain)):
		_set_status("The selected Terrain3D node must belong to the open scene.")
		return null
	var created := _create_river_pair(scene_root, terrain)
	if created.is_empty():
		_set_status("The flowing water path and body could not be created.")
		return null
	_placement = created["placement"]
	_water_body = created["water_body"]
	_water_fixture = null
	_terrain = terrain
	_placement_kind = PlacementKind.RIVER
	_finish_after_next_point = false
	_select_node(_placement)
	_set_status("Click Terrain3D to add ordered river sections. Escape finishes placement. The saved WaterBody3D is linked to this path.")
	_refresh_panel()
	return _placement


func finish_placement() -> void:
	var was_still := _placement_kind == PlacementKind.STILL
	_placement_kind = PlacementKind.NONE
	_finish_after_next_point = false
	if was_still:
		_set_status("Still placement cancelled. No water body was created.")
	elif _is_live_placement(_placement):
		_set_status(_placement_status("Placement finished."))
	else:
		_set_status("Placement finished. Select Terrain3D to start another river.")
	_refresh_panel()


## Adds a path point at a world-space Terrain3D hit.
func add_point_at(world_position: Vector3) -> Node3D:
	if not _is_live_placement(_placement) or not world_position.is_finite():
		return null
	var river := _placement as RiverPlacement3D
	var waterline := river.get_fitted_waterline(world_position)
	if not is_finite(waterline):
		_set_status("No Terrain3D surface data at that point. The path point was skipped.")
		return null
	var sections := river.get_sections()
	var section := RiverSection3D.new()
	section.name = "Section_%02d" % sections.size()
	section.speed = _default_flow_speed
	var index := sections.size()
	if _finish_after_next_point and sections.size() >= 2:
		var point := Vector2(world_position.x, world_position.z)
		index = _nearest_segment(sections, point) + 1
		var start := sections[index - 1]
		var end := sections[index]
		var start_xz := Vector2(start.global_position.x, start.global_position.z)
		var segment := Vector2(end.global_position.x, end.global_position.z) - start_xz
		var fraction := 0.5
		if not segment.is_zero_approx():
			fraction = clampf((point - start_xz).dot(segment) / segment.length_squared(), 0.0, 1.0)
		waterline = lerpf(start.global_position.y, end.global_position.y, fraction)
		section.left_width = lerpf(start.left_width, end.left_width, fraction)
		section.right_width = lerpf(start.right_width, end.right_width, fraction)
		section.bed_offset = lerpf(start.bed_offset, end.bed_offset, fraction)
		section.speed = lerpf(start.speed, end.speed, fraction)
	world_position.y = waterline
	section.position = river.to_local(world_position)
	var undo_redo := get_undo_redo()
	undo_redo.create_action("Add river point", UndoRedo.MERGE_DISABLE, get_editor_interface().get_edited_scene_root())
	undo_redo.add_do_method(river, "insert_section", index, section)
	undo_redo.add_undo_method(river, "remove_section", section)
	undo_redo.add_do_reference(section)
	undo_redo.commit_action()
	_refresh_panel()
	return section


func _nearest_segment(sections: Array[RiverSection3D], point: Vector2) -> int:
	var best_index := 0
	var best_distance := INF
	for index in range(sections.size() - 1):
		var a := sections[index].global_position
		var b := sections[index + 1].global_position
		var closest := Geometry2D.get_closest_point_to_segment(point, Vector2(a.x, a.z), Vector2(b.x, b.z))
		var distance := point.distance_squared_to(closest)
		if distance < best_distance:
			best_distance = distance
			best_index = index
	return best_index


func remove_selected_point() -> bool:
	if not _is_live_placement(_placement):
		_set_status("Select a river path before removing a point.")
		return false
	var sections: Array = _placement.call("get_sections")
	if sections.is_empty():
		_set_status("This river path has no points to remove.")
		return false
	var section: Node3D = _selected_section(sections)
	var index: int = _placement.call("get_section_index", section)
	var undo_redo := get_undo_redo()
	undo_redo.create_action("Remove river point", UndoRedo.MERGE_DISABLE, get_editor_interface().get_edited_scene_root())
	undo_redo.add_do_method(_placement, "remove_section", section)
	undo_redo.add_do_method(_placement, "notify_path_changed")
	undo_redo.add_undo_method(_placement, "insert_section", index, section)
	undo_redo.add_undo_method(_placement, "notify_path_changed")
	undo_redo.add_undo_reference(section)
	undo_redo.commit_action()
	_set_status("Removed point %d. Undo restores it in the same place." % (index + 1))
	_refresh_panel()
	return true


func refit_to_terrain() -> bool:
	if not _is_live_placement(_placement):
		_set_status("Select a river path before refitting.")
		return false
	var before := _capture_snapshot(_placement)
	var refit_result: Dictionary = _placement.call("refit_to_terrain")
	var after := _capture_snapshot(_placement)
	var diagnostics: PackedStringArray = refit_result.get("messages", PackedStringArray())
	var undo_redo := get_undo_redo()
	undo_redo.create_action("Refit river to terrain", UndoRedo.MERGE_DISABLE, get_editor_interface().get_edited_scene_root())
	undo_redo.add_do_method(self, "_apply_snapshot", _placement, after)
	undo_redo.add_undo_method(self, "_apply_snapshot", _placement, before)
	undo_redo.commit_action(false)
	if diagnostics.is_empty():
		_set_status("Refit complete. The saved bed offset and water depth were preserved.")
	else:
		_set_status("Refit complete with notes: %s" % "; ".join(diagnostics))
	_refresh_panel()
	return true


func _apply_snapshot(placement: Node3D, snapshot: Array[Dictionary]) -> void:
	var sections: Array = placement.call("get_sections")
	for i in mini(sections.size(), snapshot.size()):
		var section: Node3D = sections[i]
		section.global_position = snapshot[i].position
		section.set("left_width", snapshot[i].left_width)
		section.set("right_width", snapshot[i].right_width)
		section.set("bed_offset", snapshot[i].bed_offset)
		section.set("speed", snapshot[i].speed)
	placement.call("notify_path_changed")


func _capture_snapshot(placement: Node3D) -> Array[Dictionary]:
	var snapshot: Array[Dictionary] = []
	for section in placement.call("get_sections"):
		snapshot.append({
			"position": section.global_position,
			"left_width": float(section.get("left_width")),
			"right_width": float(section.get("right_width")),
			"bed_offset": float(section.get("bed_offset")),
			"speed": float(section.get("speed")),
		})
	return snapshot


func _selected_section(sections: Array) -> Node3D:
	for selected in get_editor_interface().get_selection().get_selected_nodes():
		if _is_section(selected) and selected.get_parent() == _placement:
			return selected
	return sections[sections.size() - 1]


func _explicitly_selected_section() -> Node3D:
	for selected in get_editor_interface().get_selection().get_selected_nodes():
		if _is_section(selected) and selected.get_parent() == _placement:
			return selected
	return null


func _terrain_intersection(camera: Camera3D, screen_position: Vector2) -> Variant:
	if not _is_live_placement(_placement):
		return null
	var terrain := _get_terrain_for_placement(_placement) as Terrain3D
	if terrain == null or terrain.data == null:
		_set_status("Set the river's Terrain Path to a loaded Terrain3D node.")
		return null
	var origin := camera.project_ray_origin(screen_position)
	var direction := camera.project_ray_normal(screen_position)
	# GPU intersections return the previous frame's result. A click needs a hit on this ray.
	var contact := terrain.get_intersection(origin, direction, false)
	if not contact.is_finite() or contact.z > 3.4e38:
		return null
	# Terrain3D's CPU intersection advances in one-metre steps. Refine the final step.
	var above := contact - direction
	for _refinement in 8:
		var midpoint := above.lerp(contact, 0.5)
		var ground_height := terrain.data.get_surface_height(midpoint)
		if is_finite(ground_height) and midpoint.y <= ground_height:
			contact = midpoint
		else:
			above = midpoint
	return contact


func _horizontal_plane_intersection(camera: Camera3D, screen_position: Vector2, height: float) -> Variant:
	var origin := camera.project_ray_origin(screen_position)
	var direction := camera.project_ray_normal(screen_position)
	var intersection: Variant = Plane(Vector3.UP, height).intersects_ray(origin, direction)
	if intersection == null:
		return null
	var point: Vector3 = intersection
	if not point.is_finite() or (point - origin).dot(direction) < 0.0:
		return null
	return point


func _refresh_selection() -> void:
	_placement = null
	_waterfall = null
	_terrain = null
	_water_body = null
	_water_fixture = null
	for selected in get_editor_interface().get_selection().get_selected_nodes():
		var fixture := _find_water_fixture_ancestor(selected)
		if fixture != null:
			var fixture_body := _editor_water_body(fixture)
			if fixture_body != null and fixture_body.is_inside_tree():
				_water_fixture = fixture
				_water_body = fixture_body
				_placement = _resolve_placement_from_body(_water_body)
				_terrain = _get_terrain_for_placement(_placement)
				_water_mode = WaterMode.STILL
				_default_surface_height = _water_body.global_position.y
				_default_max_depth = float(_water_body.get("max_depth"))
				return
		if _is_waterfall(selected) and _is_placement(selected.get_parent()):
			_waterfall = selected
			_placement = selected.get_parent()
			_water_body = _find_water_body_for_placement(_placement)
			_terrain = _get_terrain_for_placement(_placement)
			_water_mode = WaterMode.FLOWING
			_default_waterfall_width = float(_waterfall.get("width_scale"))
			_sync_defaults_from_water_body()
			return
		if _is_section(selected) and _is_placement(selected.get_parent()):
			_placement = selected.get_parent()
			_water_body = _find_water_body_for_placement(_placement)
			_terrain = _get_terrain_for_placement(_placement)
			_water_mode = WaterMode.FLOWING
			_sync_defaults_from_water_body()
			return
		if _is_placement(selected):
			_placement = selected
			_water_body = _find_water_body_for_placement(_placement)
			_terrain = _get_terrain_for_placement(_placement)
			_water_mode = WaterMode.FLOWING
			_sync_defaults_from_water_body()
			return
		if _is_water_body(selected):
			_water_body = selected
			_placement = _resolve_placement_from_body(_water_body)
			_terrain = _get_terrain_for_placement(_placement)
			_water_mode = WaterMode.FLOWING if _placement != null else WaterMode.STILL
			_sync_defaults_from_water_body()
			return
		if _is_terrain(selected):
			_terrain = selected
			_water_mode = WaterMode.FLOWING
			return
		if selected is Node3D:
			_default_surface_height = selected.global_position.y
			return


func _sync_defaults_from_water_body() -> void:
	if _water_body == null or not is_instance_valid(_water_body) or not _water_body.is_inside_tree():
		return
	_default_surface_height = _water_body.global_position.y
	_default_max_depth = float(_water_body.get("max_depth"))
	var selected_profile: Variant = null
	if _water_fixture != null and _has_property(_water_fixture, &"water_profile"):
		selected_profile = _water_fixture.get("water_profile")
	if selected_profile == null:
		selected_profile = _water_body.get("profile")
	if selected_profile is Resource:
		_default_water_profile = selected_profile
	elif _water_body.has_method("get_profile"):
		_default_water_profile = _water_body.call("get_profile")


func _refresh_panel() -> void:
	if placement_panel == null:
		return
	var has_placement := _is_live_placement(_placement)
	var has_water_body := _water_body != null and is_instance_valid(_water_body) and _water_body.is_inside_tree()
	var has_terrain := _is_terrain(_terrain)
	var has_sections := false
	if has_placement:
		var current_sections: Array = _placement.call("get_sections")
		has_sections = not current_sections.is_empty()
	var selected_section := _explicitly_selected_section()
	var has_waterfall := _is_live_waterfall(_waterfall)

	_syncing_controls = true
	mode_option.select(_water_mode)
	mode_option.disabled = _placement_kind != PlacementKind.NONE or has_waterfall
	place_button.text = _place_button_text(has_placement, has_water_body)
	place_button.disabled = _water_mode == WaterMode.FLOWING and not has_placement and not has_terrain
	connect_water_button.visible = _water_mode == WaterMode.FLOWING and has_placement and not has_water_body
	connect_water_button.disabled = not connect_water_button.visible
	finish_button.visible = _placement_kind != PlacementKind.NONE
	add_point_button.visible = _water_mode == WaterMode.FLOWING
	add_point_button.disabled = not has_placement or _placement_kind != PlacementKind.NONE
	add_waterfall_button.visible = _water_mode == WaterMode.FLOWING
	add_waterfall_button.disabled = not has_placement or _placement_kind != PlacementKind.NONE
	remove_point_button.visible = _water_mode == WaterMode.FLOWING
	remove_point_button.disabled = not has_sections or _placement_kind != PlacementKind.NONE
	refit_button.visible = _water_mode == WaterMode.FLOWING
	refit_button.disabled = not has_placement or not has_terrain or _placement_kind != PlacementKind.NONE

	var surface_y := _default_surface_height
	var max_depth := _default_max_depth
	var flow_speed := _default_flow_speed
	var waterfall_width := _default_waterfall_width
	if has_water_body:
		surface_y = _water_body.global_position.y
		max_depth = float(_water_body.get("max_depth"))
	if has_sections:
		var sections: Array = _placement.call("get_sections")
		flow_speed = float(selected_section.get("speed")) if selected_section != null else float(sections[0].get("speed"))
	if has_waterfall:
		waterfall_width = float(_waterfall.get("width_scale"))
	surface_height_control.set_value_no_signal(surface_y)
	max_depth_control.set_value_no_signal(max_depth)
	flow_speed_control.set_value_no_signal(flow_speed)
	waterfall_width_control.set_value_no_signal(waterfall_width)
	profile_picker.edited_resource = _current_water_profile()

	surface_height_control.get_parent().visible = _water_mode == WaterMode.STILL and not has_placement
	surface_height_control.editable = _water_fixture == null
	max_depth_control.editable = _water_fixture == null
	var depth_label := max_depth_control.get_parent().get_child(0) as Label
	depth_label.text = "Fallback depth" if _water_mode == WaterMode.FLOWING else "Max depth"
	flow_speed_control.editable = has_placement and _water_mode == WaterMode.FLOWING
	flow_speed_control.get_parent().visible = _water_mode == WaterMode.FLOWING
	waterfall_width_control.editable = has_waterfall
	waterfall_width_control.get_parent().visible = _water_mode == WaterMode.FLOWING
	if _water_fixture != null:
		help_label.text = "Rooftop pool footprint and waterline come from ChibiPool. Choose a WaterProfile here; the selected profile is saved on the fixture."
	elif has_waterfall:
		var upstream := _waterfall.call("get_upstream_section") as Node3D
		var downstream := _waterfall.call("get_downstream_section") as Node3D
		if not bool(_waterfall.call("is_valid_drop")):
			help_label.text = "Selected waterfall is invalid: %s" % _waterfall_invalid_reason(_waterfall)
		elif upstream != null and downstream != null:
			help_label.text = "Selected waterfall on %s connects %s to %s. Move either river point to adjust the lip or landing; edit Fall width here." % [_placement.name, upstream.name, downstream.name]
		else:
			help_label.text = "Selected waterfall on %s has an unresolved river point. Fix its saved upstream and downstream paths in the Inspector." % _placement.name
	elif has_placement:
		help_label.text = "Flowing outline uses ordered river sections. Select a section to edit its flow speed or choose Add Waterfall to connect it to the next lower section. Select a waterfall to edit its saved width."
	else:
		help_label.text = "Still outline: select WaterBody3D and edit its Outline field in the Inspector. Still water has no directional current."
	_syncing_controls = false

	if _placement_kind == PlacementKind.STILL:
		_set_status("Click a horizontal plane at Y=%.2f to place still water, or Escape to cancel." % _default_surface_height)
	elif _placement_kind == PlacementKind.RIVER:
		if _is_live_placement(_placement):
			_set_status("Click Terrain3D to add ordered river sections. Escape finishes placement.")
		else:
			_set_status("Select a river path or Terrain3D before adding flowing water.")
	elif has_waterfall:
		var upstream := _waterfall.call("get_upstream_section") as Node3D
		var downstream := _waterfall.call("get_downstream_section") as Node3D
		if not bool(_waterfall.call("is_valid_drop")):
			_set_status("Waterfall on %s is invalid: %s. The river surface remains continuous until the drop is repaired.\n%s" % [_placement.name, _waterfall_invalid_reason(_waterfall), _placement_summary()])
		elif upstream != null and downstream != null:
			_set_status("Waterfall selected on %s from %s to %s. Edit Fall width here; the river points control the lip and landing.\n%s" % [_placement.name, upstream.name, downstream.name, _placement_summary()])
		else:
			_set_status("Waterfall selected on %s, but one saved river point cannot be resolved. Repair its paths in the Inspector.\n%s" % [_placement.name, _placement_summary()])
	elif has_placement and not has_water_body:
		_set_status("River draft selected. No runtime WaterBody3D is linked. Connect Water Body to create one; selection alone does not change this draft.\n%s" % _placement_summary())
	elif has_placement:
		_set_status("River path selected with a linked WaterBody3D.\n%s" % _placement_summary())
	elif _water_fixture != null:
		_set_status("Rooftop water selected. Its shoreline and depth follow the authored basin; appearance is saved on the fixture.")
	elif has_water_body:
		_set_status("WaterBody3D selected. Surface height, depth, and appearance edits are saved with this scene.")
	elif has_terrain:
		_set_status("Terrain3D selected. Choose Flowing and Place River to create a saved path and linked water body.")
	else:
		_set_status("Choose Still or Flowing, then place water. Still placement works without Terrain3D.")


func _place_button_text(has_placement: bool, has_water_body: bool) -> String:
	if _water_mode == WaterMode.STILL:
		return "Place Still Water"
	if has_placement:
		return "Add to River" if has_water_body else "Continue River Draft"
	return "Place Flowing River"


func _current_water_profile() -> Resource:
	if _water_body != null and is_instance_valid(_water_body) and _water_body.is_inside_tree():
		if _water_fixture != null and _has_property(_water_fixture, &"water_profile"):
			var fixture_profile: Variant = _water_fixture.get("water_profile")
			if fixture_profile is Resource:
				return fixture_profile
		var body_profile: Variant = _water_body.get("profile")
		if body_profile is Resource:
			return body_profile
		if _water_body.has_method("get_profile"):
			return _water_body.call("get_profile")
	return _default_water_profile


func _on_surface_height_changed(value: float) -> void:
	if _syncing_controls:
		return
	_default_surface_height = value
	if _water_body != null and is_instance_valid(_water_body) and _water_body.is_inside_tree() and _water_fixture == null:
		var position := _water_body.global_position
		position.y = value
		_commit_property_change(_water_body, &"global_position", position, "Set water surface height")
	_refresh_panel()


func _on_max_depth_changed(value: float) -> void:
	if _syncing_controls:
		return
	_default_max_depth = value
	if _water_body != null and is_instance_valid(_water_body) and _water_body.is_inside_tree() and _water_fixture == null:
		_commit_property_change(_water_body, &"max_depth", value, "Set water depth")
	_refresh_panel()


func _on_flow_speed_changed(value: float) -> void:
	if _syncing_controls:
		return
	_default_flow_speed = value
	if not _is_live_placement(_placement):
		_refresh_panel()
		return
	var targets: Array[Node3D] = []
	var selected_section := _explicitly_selected_section()
	if selected_section != null:
		targets.append(selected_section)
	else:
		for section in _placement.call("get_sections"):
			targets.append(section)
	if targets.is_empty():
		_refresh_panel()
		return
	var undo_redo := get_undo_redo()
	var changed := false
	for section in targets:
		if is_equal_approx(float(section.get("speed")), value):
			continue
		if not changed:
			undo_redo.create_action("Set river flow speed", UndoRedo.MERGE_DISABLE, get_editor_interface().get_edited_scene_root())
			changed = true
		undo_redo.add_do_property(section, "speed", value)
		undo_redo.add_undo_property(section, "speed", section.get("speed"))
	if changed:
		undo_redo.commit_action()
	_refresh_panel()


func _on_waterfall_width_changed(value: float) -> void:
	if _syncing_controls:
		return
	_default_waterfall_width = value
	if _is_live_waterfall(_waterfall):
		_commit_property_change(_waterfall, &"width_scale", value, "Set waterfall width")
		if _is_live_placement(_placement):
			_placement.call("notify_path_changed")
	_refresh_panel()


func _on_profile_changed(resource: Resource) -> void:
	if _syncing_controls:
		return
	if resource != null and resource.get_script() != WATER_PROFILE_SCRIPT:
		_set_status("Choose a WaterProfile resource for water appearance.")
		_refresh_panel()
		return
	_default_water_profile = resource
	if _water_body != null and is_instance_valid(_water_body) and _water_body.is_inside_tree():
		if _water_fixture != null and _has_property(_water_fixture, &"water_profile"):
			_commit_property_change(_water_fixture, &"water_profile", resource, "Set rooftop water appearance")
		else:
			_commit_property_change(_water_body, &"profile", resource, "Set water appearance")
	_refresh_panel()


func _commit_property_change(target: Object, property: StringName, value: Variant, action_name: String) -> void:
	if target == null or not is_instance_valid(target):
		return
	var previous: Variant = target.get(property)
	if previous == value:
		return
	var undo_redo := get_undo_redo()
	undo_redo.create_action(action_name, UndoRedo.MERGE_DISABLE, get_editor_interface().get_edited_scene_root())
	undo_redo.add_do_property(target, property, value)
	undo_redo.add_undo_property(target, property, previous)
	undo_redo.commit_action()


func _create_still_water(world_position: Vector3) -> Node3D:
	var scene_root := get_editor_interface().get_edited_scene_root()
	if scene_root == null:
		_set_status("Open a scene before placing water.")
		return null
	var body := WATER_BODY_SCENE.instantiate() as Node3D
	body.name = _unique_child_name(scene_root, "StillWater")
	body.set("outline", PackedVector2Array([
		Vector2(-3.0, -3.0), Vector2(3.0, -3.0), Vector2(3.0, 3.0), Vector2(-3.0, 3.0)
	]))
	body.set("max_depth", _default_max_depth)
	body.set("profile", _default_water_profile)
	if scene_root is Node3D:
		body.position = scene_root.to_local(world_position)
	else:
		body.position = world_position
	_add_saved_node(scene_root, body, "Create still water")
	_water_body = body
	_water_fixture = null
	_placement = null
	_terrain = null
	_select_node(body)
	return body


func _create_river_pair(scene_root: Node, terrain: Node) -> Dictionary:
	var river := PLACEMENT_SCRIPT.new() as Node3D
	river.name = _unique_child_name(scene_root, "RiverPlacement")
	river.set("terrain_path", _path_from_new_sibling(scene_root, terrain))
	var body := _make_river_water_body(scene_root, river)
	if body == null:
		river.free()
		return {}
	var undo_redo := get_undo_redo()
	undo_redo.create_action("Create flowing water", UndoRedo.MERGE_DISABLE, scene_root)
	undo_redo.add_do_method(scene_root, "add_child", river, true)
	undo_redo.add_do_property(river, "owner", scene_root)
	undo_redo.add_do_method(scene_root, "add_child", body, true)
	undo_redo.add_do_property(body, "owner", scene_root)
	undo_redo.add_undo_method(scene_root, "remove_child", body)
	undo_redo.add_undo_method(scene_root, "remove_child", river)
	undo_redo.add_do_reference(river)
	undo_redo.add_do_reference(body)
	undo_redo.commit_action()
	return {"placement": river, "water_body": body}


func _make_river_water_body(scene_root: Node, river: Node3D) -> Node3D:
	var body := WATER_BODY_SCENE.instantiate() as Node3D
	if body == null:
		return null
	body.name = _unique_child_name(scene_root, "RiverWater")
	body.set("outline", PackedVector2Array())
	body.set("max_depth", _default_max_depth)
	body.set("profile", _default_water_profile)
	body.set("river_only", true)
	body.set("river_placement_path", _path_from_new_sibling(scene_root, river))
	return body


func _add_saved_node(scene_root: Node, node: Node, action_name: String) -> void:
	var undo_redo := get_undo_redo()
	undo_redo.create_action(action_name, UndoRedo.MERGE_DISABLE, scene_root)
	undo_redo.add_do_method(scene_root, "add_child", node, true)
	undo_redo.add_do_property(node, "owner", scene_root)
	undo_redo.add_undo_method(scene_root, "remove_child", node)
	undo_redo.add_do_reference(node)
	undo_redo.commit_action()


func _path_from_new_sibling(scene_root: Node, target: Node) -> NodePath:
	if target == scene_root:
		return NodePath("..")
	if not target.is_inside_tree():
		return NodePath("../" + String(target.name))
	return NodePath("../" + str(scene_root.get_path_to(target)))


func _unique_child_name(parent: Node, base_name: String) -> String:
	var candidate := base_name
	var suffix := 2
	while parent.has_node(NodePath(candidate)):
		candidate = "%s%d" % [base_name, suffix]
		suffix += 1
	return candidate


func _select_node(node: Node) -> void:
	var selection := get_editor_interface().get_selection()
	selection.clear()
	selection.add_node(node)


func _find_water_fixture_ancestor(node: Node) -> Node:
	var current := node
	while current != null:
		if current.has_method("get_editor_water_body"):
			return current
		current = current.get_parent()
	return null


func _editor_water_body(fixture: Node) -> Node3D:
	if fixture == null or not fixture.has_method("get_editor_water_body"):
		return null
	var body: Variant = fixture.call("get_editor_water_body")
	if body is Node3D and _is_water_body(body):
		return body
	return null


func _resolve_placement_from_body(body: Node3D) -> Node3D:
	if not _is_water_body(body):
		return null
	var path: NodePath = body.get("river_placement_path")
	if path.is_empty():
		return null
	var node := body.get_node_or_null(path)
	return node if _is_placement(node) else null


func _find_water_body_for_placement(placement: Node3D) -> Node3D:
	if not _is_placement(placement):
		return null
	var scene_root := get_editor_interface().get_edited_scene_root()
	return _find_linked_water_body_recursive(scene_root, placement) if scene_root != null else null


func _find_linked_water_body_recursive(node: Node, placement: Node3D) -> Node3D:
	for child in node.get_children():
		if _is_water_body(child):
			var path: NodePath = child.get("river_placement_path")
			if not path.is_empty() and child.get_node_or_null(path) == placement:
				return child
		var nested := _find_linked_water_body_recursive(child, placement)
		if nested != null:
			return nested
	return null


func _get_terrain_for_placement(placement: Node) -> Node3D:
	if not _is_placement(placement):
		return null
	var path: NodePath = placement.get("terrain_path")
	if path.is_empty():
		return null
	var resolved := placement.get_node_or_null(path)
	if _is_terrain(resolved):
		return resolved
	return null


func _placement_summary() -> String:
	if not _is_live_placement(_placement):
		return ""
	var sections: Array = _placement.call("get_sections")
	var summary := "Sections: %d" % sections.size()
	var diagnostics: PackedStringArray = _placement.call("get_diagnostics")
	if not diagnostics.is_empty():
		summary += "\n%s" % diagnostics[0]
		if diagnostics.size() > 1:
			summary += " (+%d more notes)" % (diagnostics.size() - 1)
	return summary


func _has_property(target: Object, property: StringName) -> bool:
	if target == null:
		return false
	for property_info in target.get_property_list():
		if StringName(property_info.get("name", "")) == property:
			return true
	return false


func _is_placement(node: Object) -> bool:
	return node is Node3D and node.get_script() == PLACEMENT_SCRIPT


func _is_section(node: Object) -> bool:
	return node is Node3D and node.get_script() == SECTION_SCRIPT


func _is_waterfall(node: Object) -> bool:
	return node is Node3D and node.get_script() == WATERFALL_SCRIPT


func _is_live_waterfall(node: Object) -> bool:
	return _is_waterfall(node) and node.is_inside_tree()


func _is_water_body(node: Object) -> bool:
	return node is Node3D and node.get_script() == WATER_BODY_SCRIPT


func _is_live_placement(node: Object) -> bool:
	return _is_placement(node) and node.is_inside_tree()


func _is_terrain(node: Object) -> bool:
	return node is Node3D and node.get_class() == "Terrain3D"


func _set_status(message: String) -> void:
	if status_label != null:
		status_label.text = message


func _placement_status(prefix: String) -> String:
	var summary := _placement_summary()
	if _find_water_body_for_placement(_placement) == null:
		return "%s\nNo runtime WaterBody3D is linked; this is a draft.\n%s" % [prefix, summary]
	return "%s\n%s" % [prefix, summary]


func _on_editor_history_changed() -> void:
	_refresh_selection()
	_refresh_panel()
