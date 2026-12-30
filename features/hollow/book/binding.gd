extends Node
## Lend the ordinary pause book the pages that belong to this adventure.
## The HUD keeps its normal pause owner and focus lifecycle. Nobody here
## advances the world or simulates an interaction while the book is open.
const GEAR := preload("res://features/hollow/book/wardrobe/page.gd")
const POCKETS := preload("res://features/hollow/book/wardrobe/model.gd")
const FOLIO := preload("res://features/hollow/book/atlas/spread.gd")
const TODAY := preload("res://features/hollow/book/today.gd")
const PAGES := preload("res://features/hollow/book/pages.gd")
const POST := preload("res://features/hollow/album/postcard.gd")
const BOOK := preload("res://ui/menu/journal/pause_journal.gd")
const STYLE := preload("res://ui/menu/journal/journal_button_style.gd")
var opening: Node
var hud: TouchControlsHUD
var journal: BOOK
var gear: GEAR
var today: TODAY
var atlas: FOLIO
var pages: PAGES
var thoughts
var _confirm: PaperDialog
var _message: Label
var _cancel: Button
var _save: Button
var _load: Button
var _active_mode := &""
var _archive := false
var _hidden: Array[CanvasLayer] = []
var _visible := false
var _input_was := false
var _layer := 0
var _returning := false
var _turning := false
var _was_mouse := Input.MOUSE_MODE_VISIBLE
var _tabs: Array[Control] = []

func setup(s: Node, guide: RefCounted) -> void:
	opening = s
	thoughts = guide
	hud = s.adaptive_actor.hud
	hud.story_book = self
	process_mode = Node.PROCESS_MODE_ALWAYS

func _exit_tree() -> void:
	if is_instance_valid(hud) and hud.story_book==self:
		hud.story_book = null

# The window and the seed case have their own back affordance. Honour
# that focus for shortcuts and for the touch menu in the shared HUD.
func can_open() -> bool:
	if opening._entry_covered:
		return false
	var route = opening.hollow.route
	if not is_instance_valid(route) or not is_instance_valid(route.day):
		return true
	if is_instance_valid(route.day.loom) and route.day.loom.active():
		return false
	var view = route.day.get("window_view")
	if is_instance_valid(view) and view.active:
		return false
	if not is_instance_valid(route.day.glen):
		return true
	# Walking is allowed with Things to Try open. Escape belongs to that
	# list until it folds, even though there is no active garden task yet.
	return not route.day.glen.busy() and not route.day.glen.actions.visible

func _input(event: InputEvent) -> void:
	if opening._leaving or _turning or not is_instance_valid(hud) or hud._console_open:
		return
	var escape := event.is_action_pressed(&"ui_cancel") and not event.is_echo()
	var menu: bool = event is InputEventJoypadButton and event.pressed and event.button_index==JOY_BUTTON_START
	if hud.menu_open:
		if (escape or menu) and not (event is InputEventJoypadButton and event.button_index==JOY_BUTTON_B):
			hud._handle_menu_back()
			get_viewport().set_input_as_handled()
		return
	if get_tree().paused or opening._preparing_bank or hud._world_modal:
		return
	# Give text editing, transient work and the photo picker their own
	# cancellation first. Never take the J in a packet name for a shortcut.
	if get_viewport().gui_get_focus_owner() is LineEdit or opening.photo_choices.previewing():
		return
	if not can_open():
		return
	if event is InputEventJoypadButton and event.button_index==JOY_BUTTON_B:
		return
	var page: int = hud._page_for_menu_shortcut(event)
	if (escape or menu) and not opening._read_problem:
		page = BOOK.Page.OPTIONS
	if page<0 or opening._read_problem:
		return
	if event is InputEventJoypadButton and page!=BOOK.Page.OPTIONS and hud._gameplay_input_suppressed:
		return
	get_viewport().set_input_as_handled()
	open_to(page)

func open_to(page: int) -> void:
	if not hud.menu_open:
		hud.set_menu_open(true)
	if hud.menu_open and is_instance_valid(journal) and journal._active_page!=page:
		journal.select_page(page)

func before_open() -> void:
	thoughts.refresh()
	_visible = hud.visible
	_input_was = hud.is_processing_input()
	_layer = hud.layer
	_was_mouse = Input.mouse_mode
	if not _visible:
		hud.show()
	if not _input_was:
		hud.set_process_input(true)
	hud.layer = 126
	_hidden.clear()
	# The photograph behind the book should contain the world. Pause
	# captions and gestures reappear unchanged when the book is closed.
	for canvas in opening.find_children("*","CanvasLayer",true,false):
		if canvas!=hud and not hud.is_ancestor_of(canvas) and canvas.visible:
			_hidden.append(canvas)
			canvas.hide()
	opening.hollow._clear_inputs()
	if DisplayServer.get_name()!="headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func keep_preview(image: Image) -> void:
	if opening.album.owns():
		opening.album.preview = POST.capture(image,POST.PREVIEW)

func opened(book: BOOK) -> void:
	if journal!=book:
		journal = book
		_bind()
	_archive = false
	_returning = false
	_enable_pages()
	today.show_today()
	journal.select_page(BOOK.Page.OPTIONS)

func _enable_pages() -> void:
	var can: bool = opening.album.owns()
	for b in [_save,_load]:
		b.disabled = not can
		b.tooltip_text = "" if can else "Open your own adventure from the Atlas to save."

func closed() -> void:
	if is_instance_valid(_confirm):
		_confirm.hide()
	_returning = false
	if is_instance_valid(pages) and pages.visible:
		_close_slots(false)
	for layer in _hidden:
		if is_instance_valid(layer):
			layer.show()
	_hidden.clear()
	hud.layer = _layer
	hud.visible = _visible
	hud.set_process_input(_input_was)
	if DisplayServer.get_name()!="headless" and not opening._leaving and not _turning:
		Input.mouse_mode = _was_mouse
	if is_instance_valid(opening.hollow):
		opening.hollow._clear_inputs()

func _bind() -> void:
	gear = GEAR.new()
	gear.name = "WearingToday"
	for old in journal._gear_overlay.get_children():
		if old is Control:
			old.hide()
	journal._gear_overlay.add_child(gear)
	gear.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	today = TODAY.new()
	today.name = "Today"
	journal._journal_overlay.add_child(today)
	today.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	today.archive_requested.connect(_read_archive)
	today.track.connect(_track)
	atlas = FOLIO.new()
	atlas.name = "DrawnMap"
	atlas.hide()
	journal._design_canvas.add_child(atlas)
	atlas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	atlas.track.connect(_track)
	journal.story_map = atlas
	journal.page_opened.connect(_page)
	var settings := journal._settings_control
	_save = settings._button(settings,"SaveStory","Save",STYLE.Role.ACTION)
	_load = settings._button(settings,"LoadStory","Load",STYLE.Role.ACTION)
	_save.pressed.connect(_show_slots.bind(&"save"))
	_load.pressed.connect(_show_slots.bind(&"load"))
	settings.active_index_changed.connect(_focus_slots)
	_position_actions()
	pages = PAGES.new()
	pages.name = "SavedAdventures"
	pages.hide()
	journal._design_canvas.add_child(pages)
	pages.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pages.save_requested.connect(_save_page)
	pages.load_requested.connect(_load_page)
	pages.back_requested.connect(_close_slots)
	for tab in journal._tab_buttons:
		_tabs.append(tab)
	_tabs.append(journal._resume_button)
	_confirm = PaperDialog.new()
	_confirm.name = "ConfirmReturn"
	_confirm.dialog_title = "Return to the Atlas?"
	_confirm.hide()
	journal.add_child(_confirm)
	_message = Label.new()
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message.custom_minimum_size.y = 64
	_message.add_theme_font_size_override("font_size",22)
	_confirm.body.add_child(_message)
	_cancel = _confirm.add_action("Stay","Cancel")
	_cancel.pressed.connect(_stay)
	var leave := _confirm.add_action("SaveAndReturn","Save and return")
	leave.pressed.connect(_confirm_return)
	_confirm.trap_focus([_cancel,leave])

func _position_actions() -> void:
	var compact: bool = journal._mobile
	# Reserve a row on the left page for the album. Keep the title menu's
	# own layout untouched, including when its developer section is enabled.
	var settings := journal._settings_control
	var crowded := settings._tabs.size() > 4
	settings._index.position = Vector2(164,68) if compact else Vector2(217,164)
	settings._index.size = Vector2(250,212) if compact else Vector2(290,345)
	settings._index.add_theme_constant_override("separation", (2 if crowded else 4) if compact else 10)
	settings._index_heading.add_theme_font_size_override("font_size",24 if compact else 36)
	for tab in settings._tabs:
		tab.custom_minimum_size.y = (33 if crowded else 38) if compact else (44 if crowded else 58)
		tab.add_theme_font_size_override("font_size",(14 if crowded else 18) if compact else 25)
	for i in 2:
		var button: Button = _save if i==0 else _load
		button.size = Vector2(121,44) if compact else Vector2(141,52)
		button.position = Vector2(164+129*i,292) if compact else Vector2(215+153*i,527)
		button.add_theme_font_size_override("font_size",18 if compact else 22)
	_focus_slots(null)

func _focus_slots(_selected: Button) -> void:
	if not is_instance_valid(_load):
		return
	var f := journal._settings_control._footer
	var tabs := journal._settings_control._tabs
	if tabs.is_empty():
		return
	var first: Control = tabs[0]
	var last: Control = tabs.back()
	last.focus_neighbor_bottom = last.get_path_to(_save)
	_save.focus_neighbor_top = _save.get_path_to(last)
	_load.focus_neighbor_top = _load.get_path_to(last)
	_save.focus_neighbor_right = _save.get_path_to(_load)
	_load.focus_neighbor_left = _load.get_path_to(_save)
	_load.focus_neighbor_right = _load.get_path_to(f)
	f.focus_neighbor_left = f.get_path_to(_load)
	_save.focus_neighbor_bottom = _save.get_path_to(first)
	_load.focus_neighbor_bottom = _load.get_path_to(first)
	_save.focus_next = _save.focus_neighbor_right
	_load.focus_previous = _load.focus_neighbor_left
	_load.focus_next = _load.focus_neighbor_right
	_save.focus_previous = _save.focus_neighbor_top

func _page(selected: int) -> void:
	_archive = false
	if selected==BOOK.Page.GEAR:
		gear.present(POCKETS.capture(opening))
		gear.wire_bookmarks(journal._tab_buttons[BOOK.Page.GEAR],
				journal._tab_buttons[BOOK.Page.MAP],journal._resume_button)
	if selected==BOOK.Page.MAP:
		_open_map()
	if selected==BOOK.Page.OPTIONS:
		_position_actions()
	if selected==BOOK.Page.JOURNAL:
		_write_today()

func _write_today() -> void:
	_keep_drawings()
	today.present(thoughts.model())
	for old in [journal._journal_art,journal._journal_heading_label,journal._journal_area_label,
			journal._pip_field_note_label,journal._field_notes]:
		if is_instance_valid(old):
			old.hide()
	today.show()
	today.wire_bookmarks(journal._tab_buttons[BOOK.Page.JOURNAL],
		journal._tab_buttons[BOOK.Page.OPTIONS],journal._resume_button)

func _keep_drawings() -> void:
	var page := journal._field_notes
	if is_instance_valid(page) and page.has_method(&"keep_plans_at_station"):
		page.keep_plans_at_station()

func _read_archive() -> void:
	_keep_drawings()
	_archive = true
	today.hide()
	journal._journal_art.show()
	journal._journal_heading_label.show()
	journal._journal_area_label.show()
	if is_instance_valid(journal._field_notes):
		journal._field_notes.show()
	else:
		journal._pip_field_note_label.show()
	journal._update_journal_content()
	journal._wire_navigation()
	journal.focus_active_page.call_deferred()

func _open_map() -> void:
	atlas.present(thoughts.field.model(thoughts.list,thoughts.current))
	atlas.wire_bookmarks(journal._tab_buttons[BOOK.Page.MAP],
		journal._tab_buttons[BOOK.Page.JOURNAL],journal._resume_button)

func _track(id: StringName) -> void:
	thoughts.track(id)
	if journal._active_page==BOOK.Page.MAP:
		_open_map()
	else:
		_write_today()

func _show_slots(mode: StringName) -> void:
	if not opening.album.owns():
		return
	_active_mode = mode
	journal._settings_control.hide()
	for button in _tabs:
		button.hide()
	pages.show()
	_list_slots()

func _list_slots() -> void:
	var slots = opening.album.slots
	var rows := []
	for i in slots.COUNT+1:
		rows.append(slots.info(i))
	pages.present(_active_mode,rows)

func _close_slots(focus := true) -> void:
	pages.hide()
	for button in _tabs:
		button.show()
	journal._settings_control.show()
	if focus:
		var button := _save if _active_mode==&"save" else _load
		button.grab_focus.call_deferred()
	_active_mode = &""

func _save_page(index: int, title: String) -> void:
	if not pages.visible or _active_mode!=&"save" or _turning:
		return
	var slots = opening.album.slots
	if slots.manual(index,title):
		_list_slots()
		pages.message("Saved. The page is tucked safely away.",true)
	else:
		pages.message(slots.problem,false)

func _load_page(index: int) -> void:
	if not pages.visible or _active_mode!=&"load" or _turning:
		return
	_turning = true
	var slots = opening.album.slots
	if not slots.activate(index):
		_turning = false
		pages.message(slots.problem,false)
		return
	opening._leaving = true
	_reload.call_deferred()

func _reload() -> void:
	if not is_inside_tree():
		return
	var tree := get_tree()
	hud.set_menu_open(false)
	if tree.reload_current_scene()!=OK:
		_turning = false
		opening._leaving = false
		open_to(BOOK.Page.OPTIONS)
		confirm_exit()
		_message.text = "Your page is ready. Reopen the adventure from the Atlas."

func confirm_exit() -> void:
	if _returning:
		return
	_message.text = "We’ll save your place automatically. Your named pages will stay as you left them." \
		if opening.album.owns() else "This visit has no save. Return to the Atlas?"
	var go := _confirm.find_child("SaveAndReturn",true,false) as Button
	go.text = "Save and return" if opening.album.owns() else "Return to Atlas"
	_confirm.show()
	_cancel.grab_focus.call_deferred()

func _confirm_return() -> void:
	if _returning:
		return
	_returning = true
	opening.return_to_atlas()
	if is_instance_valid(opening) and not opening._leaving:
		_returning = false
		_message.text = opening.album.problem

func _stay() -> void:
	_confirm.hide()
	journal._settings_control._footer.grab_focus.call_deferred()

func back() -> bool:
	if _turning:
		return true
	if is_instance_valid(_confirm) and _confirm.visible:
		_stay()
		return true
	if is_instance_valid(pages) and pages.visible:
		pages.back()
		return true
	if _archive:
		_archive = false
		_write_today()
		journal.focus_active_page()
		return true
	return false
