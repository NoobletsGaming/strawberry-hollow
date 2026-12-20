extends "res://tests/test_my_worlds_designer_flow.gd"
## Exercises grass through the real local world, Designer and history controls.


func _activate_button(button: BaseButton) -> void:
	# The touch console uses a direct callback rather than emitting pressed.
	if _mobile and is_instance_valid(button) and button.name == &"TouchConsole":
		await _tap_with_raw_touch(button)
		return
	await super._activate_button(button)


func _submit_designer(console_hud: Control, registry: Object, host: Node) -> bool:
	if not await super._submit_designer(console_hud, registry, host):
		return false
	var editor := host.call("get_editor_session") as Node
	if not _check(is_instance_valid(editor), "Designer session is available for grass"):
		return false
	return await _check_grass_flow(current_scene, host, editor)


func _check_grass_flow(world: Node, host: Node, editor: Node) -> bool:
	var panel := world.find_child("WorldDesignerFoliagePanel", true, false) as WorldDesignerFoliagePanel
	if panel == null:
		for child: Node in editor.get_node("CanvasLayer").get_children():
			if child is WorldDesignerFoliagePanel:
				panel = child
				break
	if not _check(is_instance_valid(panel), "The foliage panel is available"):
		return false
	panel.select_foliage_tool()
	var tool := panel.foliage_tool()
	if _mobile and editor.toolbar.pan_button.button_pressed:
		await _activate_button(editor.toolbar.pan_button)
	var grass := _grass_button(panel, "Grass")
	if not _check(is_instance_valid(grass), "Grass is available in Foliage"):
		return false
	await _activate_button(grass)
	if not _check(tool.grass_mode, "Grass mode is active"):
		return false
	if not panel.get("_collapsed"):
		await _activate_button(panel.get("_collapse_button"))
	await physics_frame
	var point := root.get_visible_rect().get_center()
	var hit := editor.call("focus_at_screen_position", point) as ShWorldEditorFocusResult
	if not _check(hit.status == ShWorldEditorFocusResult.Status.HIT, "Grass brush hits ready terrain"):
		return false
	var painted: Dictionary = {}
	for action: String in ["cancel", "paint", "undo", "redo", "select", "undo_edit", "redo_edit", "erase", "undo_erase"]:
		match action:
			"cancel", "paint", "erase":
				if action == "erase":
					if panel.get("_collapsed"):
						await _activate_button(panel.get("_collapse_button"))
					await _activate_button(panel.get("_erase_button"))
					panel.get("_grass_radius").value = 1
					await process_frame
				_grass_pointer(point)
				await _settle_grass(host)
				if not _check(tool.has_preview(), "%s creates a grass preview" % action):
					return false
				await _activate_button(panel.get("_cancel_button" if action == "cancel" else "_apply_button"))
			"undo", "undo_edit", "undo_erase":
				editor.emit_signal("undo_requested")
			"redo", "redo_edit":
				editor.emit_signal("redo_requested")
			"select":
				if panel.get("_collapsed"):
					await _activate_button(panel.get("_collapse_button"))
				panel.get("_body").ensure_control_visible(panel.get("_grass_select"))
				await _settle_grass(host)
				await _activate_button(panel.get("_grass_select"))
				if not panel.get("_collapsed"):
					await _activate_button(panel.get("_collapse_button"))
				await _settle_grass(host)
				_grass_pointer(point)
				await process_frame
				if not _check(not tool.get("_selected_grass").is_empty(), "Select a painted patch"):
					return false
				await _activate_button(panel.get("_collapse_button"))
				await _settle_grass(host)
				panel.get("_body").ensure_control_visible(panel.get("_grass_update"))
				panel.get("_grass_density").value = 44
				panel.get("_grass_wind").button_pressed = false
				await _settle_grass(host)
				await _activate_button(panel.get("_grass_update"))
				await _settle_grass(host)
				if not _check(tool.has_preview(), "Selected settings produce a preview"):
					return false
				await _activate_button(panel.get("_apply_button"))
		await _settle_grass(host)
		var records := _grass_flow_records(world)
		if not _check(records.is_empty() == (action in ["cancel", "undo"]), "%s has expected grass coverage" % action):
			return false
		if action == "paint":
			painted = records.duplicate(true)
		if action in ["redo", "undo_edit"]:
			if not _check(records == painted, "%s restores the original grass" % action):
				return false
		if action in ["select", "redo_edit", "erase", "undo_erase"]:
			var settings_ok := true
			for record: Dictionary in records.values():
				settings_ok = settings_ok and int(record.overrides.density) == 44 and int(record.overrides.wind) == 0
			if not _check(settings_ok, "%s retains selected settings" % action):
				return false
		if action == "redo_edit":
				_edited_grass = records.duplicate(true)
		if action == "erase":
			if not _check(records != _edited_grass, "Partial erase changes coverage masks"):
				return false
		if action == "undo_erase":
			if not _check(records == _edited_grass, "Undo restores exact grass masks and settings"):
				return false
	return true


var _edited_grass: Dictionary = {}


func _grass_flow_records(world: Node) -> Dictionary:
	var records: Dictionary = {}
	for chunk: Dictionary in world.call("authoring_snapshot").chunks.values():
		for record: Dictionary in chunk.placements:
			if record.asset_id == "vegetation.grass_patch":
				records[record.placement_id] = record
	return records


func _grass_pointer(point: Vector2) -> void:
	for down: bool in [true, false]:
		if _mobile:
			var tap := InputEventScreenTouch.new()
			tap.index = 0
			tap.position = point
			tap.pressed = down
			root.push_input(tap, true)
		else:
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			click.position = point
			click.global_position = point
			click.pressed = down
			root.push_input(click, true)


func _settle_grass(host: Node) -> void:
	for frame in 300:
		await process_frame
		if frame >= 5 and host.get("_edit_stage") == &"":
			return


func _grass_button(panel: Node, label: String) -> BaseButton:
	for button: BaseButton in panel.find_children("*", "Button", true, false):
		if button.is_visible_in_tree() and button.text == label:
			return button
	return null
