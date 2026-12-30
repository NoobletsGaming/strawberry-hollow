extends Control
## The protected garden has no automatic recovery. Offer the ordinary book
## leaves only after a deliberate choice, and load only after their confirmation.

const PAGES := preload("res://features/hollow/book/pages.gd")
const STUDY := preload("res://features/hollow/book/illustrations/ink_study.gd")
const STYLE := preload("res://ui/menu/journal/journal_button_style.gd")
const SAFE := preload("res://ui/layout/safe_area.gd")
const POINTER := preload("res://ui/hud/menu_touch_pointer.gd")
const DESKTOP_ART := preload("res://ui/menu/art/pause_journal/desktop_book.png")
const MOBILE_ART := preload("res://ui/menu/art/pause_journal/mobile_book.png")
const DESKTOP := Vector2(1280, 720)
const MOBILE := Vector2(923, 426)
const NOTICE_SIZE := Vector2(600, 194)
const INK := Color("593945")
const QUIET := Color("795747")
const LINE := Color("a57557")

var opening: Node
var _notice: Panel
var _choose: Button
var _atlas: Button
var _words: Label
var _shade: ColorRect
var _canvas: Control
var _art: TextureRect
var _pages: PAGES
var _listed: Array = []
var _busy := false
var _mobile := false
var _pointer := POINTER.new()
var _touch_index := -1


## Mount on the opening's overlay after its protected-read state is known.
func setup(host: Node) -> void:
	opening = host
	_update_notice()


func _update_notice() -> void:
	if _choose:
		_choose.disabled = not _has_page()
		_words.text = "The current garden is protected. No saved page can be opened here." if _choose.disabled else \
			"Your current garden is protected. Choose a saved page to continue. Loading it may lose later progress."
		_focus_notice.call_deferred()


func _ready() -> void:
	name = "GardenReturn"
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	_mobile = OS.has_feature("mobile") or OS.get_cmdline_user_args().has("--mobile-menu")
	_build_notice()
	_build_pages()
	get_viewport().size_changed.connect(_fit)
	SAFE.watch(self, _fit)
	visibility_changed.connect(_release_pointer)
	_fit()


func _build_notice() -> void:
	_notice = Panel.new()
	_notice.name = "GardenNotice"
	_notice.size = NOTICE_SIZE
	var paper := StyleBoxFlat.new()
	paper.bg_color = PAGES.PAPER
	paper.border_color = LINE
	paper.set_border_width_all(2)
	paper.set_corner_radius_all(9)
	paper.shadow_color = Color(0.16, 0.09, 0.10, 0.30)
	paper.shadow_size = 5
	paper.shadow_offset = Vector2(1, 3)
	_notice.add_theme_stylebox_override("panel", paper)
	add_child(_notice)
	var title := _label("The garden and album don’t match", PAGES.TITLE, INK, 27)
	title.position = Vector2(23, 13)
	title.size = Vector2(493, 38)
	_notice.add_child(title)
	var sprig := STUDY.new()
	sprig.set_subject("sprig")
	sprig.position = Vector2(512, 10)
	sprig.size = Vector2(68, 39)
	_notice.add_child(sprig)
	_words = _label("Your current garden is protected. Choose a saved page to continue. Loading it may lose later progress.",
		PAGES.WORDS, QUIET, 19)
	_words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_words.position = Vector2(24, 55)
	_words.size = Vector2(552, 66)
	_notice.add_child(_words)
	_choose = _button("Choose a saved page")
	_choose.position = Vector2(24, 132)
	_choose.size = Vector2(267, 47)
	_notice.add_child(_choose)
	_atlas = _button("Return to Atlas")
	_atlas.position = Vector2(307, 132)
	_atlas.size = Vector2(269, 47)
	_notice.add_child(_atlas)
	_choose.pressed.connect(_open_pages)
	_atlas.pressed.connect(_return_to_atlas)
	_choose.focus_neighbor_right = _choose.get_path_to(_atlas)
	_choose.focus_neighbor_bottom = _choose.get_path_to(_atlas)
	_choose.focus_next = _choose.get_path_to(_atlas)
	_atlas.focus_neighbor_left = _atlas.get_path_to(_choose)
	_atlas.focus_neighbor_top = _atlas.get_path_to(_choose)
	_atlas.focus_next = _atlas.get_path_to(_choose)
	_atlas.focus_previous = _atlas.get_path_to(_choose)
	_choose.focus_previous = _choose.get_path_to(_atlas)


func _label(words: String, font: Font, color: Color, font_size: int) -> Label:
	var label := Label.new()
	label.text = words
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _button(words: String) -> Button:
	var button := Button.new()
	button.text = words
	button.accessibility_name = words
	button.focus_mode = Control.FOCUS_ALL
	STYLE.apply(button, STYLE.Role.ACTION)
	button.add_theme_font_size_override("font_size", 20)
	return button


func _build_pages() -> void:
	_shade = ColorRect.new()
	_shade.name = "PageBackdrop"
	_shade.color = Color(0.13, 0.09, 0.11, 0.58)
	_shade.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_shade)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas = Control.new()
	_canvas.name = "JournalDesignCanvas"
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.size = MOBILE if _mobile else DESKTOP
	add_child(_canvas)
	_art = TextureRect.new()
	_art.name = "JournalArtwork"
	_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art.stretch_mode = TextureRect.STRETCH_SCALE
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_art.texture = MOBILE_ART if _mobile else DESKTOP_ART
	_canvas.add_child(_art)
	_art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pages = PAGES.new()
	_pages.back_label = "Back"
	_canvas.add_child(_pages)
	_pages.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pages.load_requested.connect(_load_page)
	_pages.back_requested.connect(_close_pages)
	# PageButton first advances to the ordinary confirmation. Clarify its
	# consequence after that advance, while preserving its explicit Cancel.
	_pages._action.pressed.connect(_clarify_confirmation)
	_shade.hide()
	_canvas.hide()


func _fit() -> void:
	if not is_instance_valid(_notice) or not is_instance_valid(_canvas) or not is_inside_tree():
		return
	var bounds: Rect2 = SAFE.view_bounds(get_viewport())
	var notice_scale := minf(1.0, minf(bounds.size.x / (NOTICE_SIZE.x + 20), bounds.size.y / (NOTICE_SIZE.y + 20)))
	_notice.scale = Vector2.ONE * maxf(notice_scale, 0.01)
	_notice.position = bounds.position + (bounds.size - NOTICE_SIZE * _notice.scale.x) * 0.5
	var design := MOBILE if _mobile else DESKTOP
	var fit_scale := minf(bounds.size.x / design.x, bounds.size.y / design.y)
	_canvas.scale = Vector2.ONE * maxf(fit_scale, 0.01)
	_canvas.position = bounds.position + (bounds.size - design * _canvas.scale.x) * 0.5


func _can_restore() -> bool:
	return is_instance_valid(opening) and not opening._leaving and opening._read_problem \
		and opening.album.recovery_only and opening.album.can_restore()

func _has_page() -> bool:
	if not _can_restore():
		return false
	for index in 5:
		var page: Dictionary = opening.album.slots.info(index)
		if not page.is_empty() and not page.get("damaged",false):
			return true
	return false


func _focus_notice() -> void:
	if is_instance_valid(_choose) and _choose.is_visible_in_tree():
		(_atlas if _choose.disabled else _choose).grab_focus()


func _list_pages() -> void:
	_listed.clear()
	for i in 5:
		_listed.append(opening.album.slots.info(i))
	_pages.present(&"load", _listed)


func _open_pages() -> void:
	if _busy:
		return
	if not _can_restore():
		_update_notice()
		return
	_notice.hide()
	_shade.show()
	_canvas.show()
	_list_pages()


func _close_pages() -> void:
	if _busy:
		return
	_canvas.hide()
	_shade.hide()
	_notice.show()
	_update_notice()


func _clarify_confirmation() -> void:
	if _pages._stage == PAGES.Stage.CONFIRM:
		_pages._body.text = "Load “%s”? Progress after this saved page may be lost." % _pages._slot_name(_pages._index)


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not is_instance_valid(_canvas):
		return
	# The project keeps raw touches for gameplay. Forward the same single
	# pointer used by the journal to its native buttons, without claiming
	# touches elsewhere on the notice's underlying scene.
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed and not touch.canceled and _touch_index == -1:
			if _canvas.visible or _notice.get_global_rect().has_point(touch.position):
				_touch_index = touch.index
		if touch.index == _touch_index and _touch_index != -1:
			if not touch.pressed or touch.canceled:
				_touch_index = -1
			_pointer.forward(get_viewport(), event)
			get_viewport().set_input_as_handled()
		elif _canvas.visible:
			get_viewport().set_input_as_handled()
		return
	if event is InputEventScreenDrag and (event as InputEventScreenDrag).index == _touch_index and _touch_index != -1:
		_pointer.forward(get_viewport(), event)
		get_viewport().set_input_as_handled()
		return
	# The gameplay HUD is not in pause-menu mode here. Send pad navigation to
	# the GUI before its gameplay shortcuts can claim the D-pad or A/B.
	if event is InputEventJoypadButton:
		var pad := event as InputEventJoypadButton
		var action: StringName = {JOY_BUTTON_A:&"ui_accept", JOY_BUTTON_B:&"ui_cancel",
			JOY_BUTTON_DPAD_LEFT:&"ui_left", JOY_BUTTON_DPAD_RIGHT:&"ui_right",
			JOY_BUTTON_DPAD_UP:&"ui_up", JOY_BUTTON_DPAD_DOWN:&"ui_down"}.get(pad.button_index, &"")
		get_viewport().set_input_as_handled()
		if action != &"":
			var command := InputEventAction.new()
			command.action = action
			command.pressed = pad.pressed
			get_viewport().push_input(command, true)
		return
	if event.is_action_pressed(&"ui_cancel") and not event.is_echo():
		get_viewport().set_input_as_handled()
		if _canvas.visible and not _busy:
			_pages.back()
		elif _notice.visible and not _busy:
			_return_to_atlas()
		return
	if event is InputEventKey:
		for action in [&"ui_accept", &"ui_left", &"ui_right", &"ui_up", &"ui_down", &"ui_focus_next", &"ui_focus_prev"]:
			if event.is_action(action):
				return
		# No journal, map or hotbar shortcut can escape this protected view.
		get_viewport().set_input_as_handled()


func _release_pointer() -> void:
	if _touch_index != -1 and is_inside_tree() and not is_visible_in_tree():
		_touch_index = -1
		_pointer.reset(get_viewport())


func _exit_tree() -> void:
	if _touch_index != -1:
		_touch_index = -1
		_pointer.reset(get_viewport())


## The book emits this only after Review load and Load page. Check the same
## page again at confirmation, since a save can have changed while it was open.
func _load_page(index: int) -> void:
	if _busy or not _canvas.visible or not _can_restore() or index < 0 or index >= _listed.size():
		_pages.message("This garden can no longer be opened here.", false)
		return
	var slots = opening.album.slots
	var current: Dictionary = slots.info(index)
	if current.is_empty() or bool(current.get("damaged", false)) or current != _listed[index]:
		_list_pages()
		_pages.message("That page changed or is unavailable. Please choose it again.", false)
		return
	_busy = true
	if not slots.activate(index):
		_busy = false
		_pages.message(str(slots.problem), false)
		return
	opening._leaving = true
	_reload.call_deferred()


func _reload() -> void:
	if not is_inside_tree() or not is_instance_valid(opening):
		return
	if get_tree().reload_current_scene() != OK:
		_busy = false
		opening._leaving = false
		_pages.message("Your page is ready. Return to the Atlas and reopen the adventure.", false)


func _return_to_atlas() -> void:
	if not _busy and is_instance_valid(opening) and not opening._leaving:
		opening.return_to_atlas()
