extends "res://tests/sandboxed_test.gd"
## Exercise the actual HUD, pause book and Hollow detach without a playthrough.
const BOOK := preload("res://ui/menu/journal/pause_journal.gd")
const SHEET := preload("res://features/hollow/journal/flyleaf.gd")
const CHART := preload("res://features/hollow/journal/path_home.gd")
var failed := false


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		push_error("FLYLEAF " + message)


func _chart(hud: TouchControlsHUD) -> CHART:
	var chart := CHART.new()
	chart._hud = hud
	chart.geometry = LevelMapGeometry.new()
	chart.geometry.bounds_xz = CHART.PAGE
	chart.geometry.area_name = CHART.NAME
	chart.geometry.mesh = CHART.ART.draw({})
	chart.geometry.landmarks.append(CHART._pin(&"web", "Pip’s web", CHART.project(Vector3(1.7, 0, -0.48))))
	hud.bind_level_map(chart.geometry, CHART.NAME, chart.geometry.landmarks)
	return chart


func _visit(compact: bool) -> void:
	var hud := TouchControlsHUD.new()
	hud.pause_atlas_return_destination = &"intro"
	root.add_child(hud)
	hud.set_menu_open(true)
	var book := hud._journal
	book.configure(compact)
	book.select_page(BOOK.Page.MAP)
	await process_frame
	var empty: Array[Dictionary] = []
	hud.bind_level_map(null, "", empty)
	var sheet := book._map_flyleaf as SHEET
	var tab := book._tab_buttons[BOOK.Page.MAP]
	var chip := tab.get_node_or_null("BookmarkKey") as Label
	var pencil := book._tab_buttons[BOOK.Page.JOURNAL].get_node_or_null("BookmarkKey") as Label
	_check((not chip or not chip.visible) if compact else (chip and chip.visible and chip.text=="M"
		and pencil and pencil.visible and pencil.text=="J" and chip.focus_mode==Control.FOCUS_NONE
		and pencil.mouse_filter==Control.MOUSE_FILTER_IGNORE and chip.position.y+tab.position.y>=0),
		"Wrong shortcut on the stitched tabs")
	if not compact and chip:
		var pad := InputEventJoypadButton.new()
		pad.button_index = JOY_BUTTON_LEFT_STICK
		book._input(pad)
		_check(not chip.visible,"Keyboard cue over controller")
		book._input(InputEventKey.new())
		_check(chip.visible,"Lost keyboard markers")
	_check(book._level_map == null and hud._level_map_geometry == null and hud._level_map_renderer == null,
		"Fresh book allocated a map or a renderer")
	_check(sheet != null and sheet.is_visible_in_tree(), "Missing the first page")
	if sheet == null:
		hud.set_menu_open(false)
		hud.free()
		return
	var requested := BOOK.MOBILE_SIZE if compact else BOOK.DESKTOP_SIZE
	var rounding := sheet.size.distance_to(requested)
	print("SHEET_SIZE ",sheet.size," target=",requested," drift=",rounding)
	_check(rounding < 0.001 and book._design_canvas.size.distance_to(requested)<0.001,
		"Wrong page layout compact=%s leaf=%s book=%s" % [compact,sheet.size,book._design_canvas.size])
	_check(sheet._line.text == "I brought my pencil.\nI’ll find my way."
		and sheet._line.position.x > sheet.size.x * 0.5
		and sheet._line.get_rect().end.x < sheet.size.x, "Note left its page")
	_check(sheet.mouse_filter == Control.MOUSE_FILTER_IGNORE and sheet.focus_mode == Control.FOCUS_NONE
		and sheet._line.mouse_filter == Control.MOUSE_FILTER_IGNORE and sheet._line.focus_mode == Control.FOCUS_NONE
		and tab.has_focus() and tab.focus_neighbor_bottom.is_empty(), "Flyleaf captured input")
	book.select_page(BOOK.Page.JOURNAL)
	var entry := book._field_notes as SHEET
	_check(entry and entry._nameplate and entry._line.text=="Chibi" and entry.is_visible_in_tree() \
		and not sheet.visible and book._journal_area_label.text=="This book belongs to" \
		and not book._pip_field_note_label.visible,"First notes lost the owner's name")
	var pages := preload("res://features/hollow/journal/home_journal.gd").new()
	book.bind_level_progress_provider(pages)
	_check(not is_instance_valid(entry) and is_instance_valid(book._field_notes) \
		and book._journal_area_label.text=="Strawberry Hollow", "Nameplate obscures a real entry")
	book.bind_level_progress_provider(null)
	_check(book._field_notes is SHEET and book._journal_area_label.text=="This book belongs to",
		"Replay did not restore the inside cover")
	book.select_page(BOOK.Page.GEAR)
	_check(not sheet.visible, "Drawing leaked through the next page")
	book.select_page(BOOK.Page.MAP)
	var chart := _chart(hud)
	var view := book._level_map
	_check(not sheet.visible and view != null and view.is_visible_in_tree()
		and view.get_map_geometry() == chart.geometry and view._interaction_active,
		"Chart did not replace drawing immediately")
	if view != null:
		var pin := view.get_entry_focus()
		_check(pin == view._pin_buttons.get(&"web") and tab.get_node_or_null(tab.focus_neighbor_bottom) == pin,
			"Active chart lost its first pin")
		view._set_map_zoom(1.5)
		var touch := InputEventScreenTouch.new()
		touch.index = 3
		touch.device = 1
		touch.pressed = true
		touch.position = view._map_viewport.get_global_transform_with_canvas() * (view._map_viewport.size * 0.5)
		_check(book.handle_map_raw_touch(touch) and not view._raw_touches.is_empty()
			and view.get_map_zoom() > 1.0, "Touch and zoom setup failed")
		view._zoom_slider.grab_focus()
		_check(view._zoom_slider.has_focus(), "Slider never took focus")
		chart.reset()
		_check(sheet.is_visible_in_tree() and not view.visible and not view._interaction_active
			and view.get_map_geometry() == null and view._map_image.texture == null
			and view._pin_buttons.is_empty() and hud._level_map_renderer == null, "Replay kept chart state")
		_check(view._raw_touches.is_empty() and not book.handle_map_raw_touch(touch)
			and is_equal_approx(view.get_map_zoom(), 1.0) and view._map_scroll == Vector2.ZERO
			and tab.has_focus() and tab.focus_neighbor_bottom.is_empty(), "Input survived detach")
		chart = _chart(hud)
		_check(book._level_map == view and view.visible and not sheet.visible
			and view.get_map_geometry() == chart.geometry and view._interaction_active,
			"Replay did not restore a working chart")
		book.select_page(BOOK.Page.GEAR)
		chart.reset()
		_check(not sheet.visible and not view.visible, "Off-page detach revealed the flyleaf")
	hud.set_menu_open(false)
	hud.free()


func _run() -> void:
	await _visit(false)
	await _visit(true)
	var hud := TouchControlsHUD.new()
	hud.pause_atlas_return_destination = &"rooftop_gym"
	root.add_child(hud)
	hud.set_menu_open(true)
	hud._journal.select_page(BOOK.Page.MAP)
	_check(hud._journal._map_flyleaf == null and hud._journal._level_map == null, "Other book changed")
	_check(not hud._journal._tab_buttons[BOOK.Page.MAP].has_node("BookmarkKey"),"Other HUD learned story shortcuts")
	var chart := _chart(hud)
	_check(hud._journal._level_map.visible and hud._journal._level_map.get_map_geometry() == chart.geometry,
		"Other map failed to bind")
	hud.set_menu_open(false)
	hud.free()
	await process_frame
	if not failed:
		print("PASS Hollow flyleaf, compact layout, chart, replay and ordinary HUD")
	quit(1 if failed else 0)
