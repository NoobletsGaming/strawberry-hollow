extends Control
## Save and load leaves for the pause book. The caller supplies bookmark info
## and performs all storage. This control only collects explicit choices.

signal save_requested(index: int, title: String)
signal load_requested(index: int)
signal back_requested()

const POST := preload("res://features/hollow/album/postcard.gd")
const STUDY := preload("res://features/hollow/book/illustrations/ink_study.gd")
const TITLE: Font = preload("res://ui/menu/berry_journal_font.tres")
const WORDS: Font = preload("res://assets/fonts/lora/Lora.ttf")
const INK := Color("593945")
const QUIET := Color("795747")
const LINE := Color("a57557")
const PAPER := Color("f6e0be")
const GOLD := Color("b28b4c")
const LEAF := Color("51633c")
const ERROR := Color("874233")

enum Stage { PICK, NAME, CONFIRM }

## Fine ink marks and a stitched underline leave the paper visible. Native
## buttons retain their keyboard, gamepad and touch behaviour.
class PageButton extends Button:
	var selected := false
	var kind: StringName = &"action"

	func _init() -> void:
		focus_mode = Control.FOCUS_ALL
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		alignment = HORIZONTAL_ALIGNMENT_LEFT
		clip_text = true
		text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		for state in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
			var clear := StyleBoxEmpty.new()
			clear.content_margin_left = 29.0
			clear.content_margin_right = 4.0
			clear.content_margin_top = 0.0
			clear.content_margin_bottom = 0.0
			add_theme_stylebox_override(state, clear)
		for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			add_theme_color_override(state, Color("593945"))
		add_theme_color_override("font_disabled_color", Color("987e72"))
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)
		focus_entered.connect(queue_redraw)
		focus_exited.connect(queue_redraw)

	func _draw() -> void:
		var ink := Color("593945") if not disabled else Color("987e72")
		var mid := size.y * 0.5
		if selected or has_focus() or is_hovered():
			draw_polyline(PackedVector2Array([Vector2(2, size.y - 3), Vector2(size.x * 0.42, size.y - 2),
				Vector2(size.x * 0.75, size.y - 3.5), Vector2(size.x - 2, size.y - 3)]), ink, 1.8 if has_focus() else 1.2, true)
		if has_focus():
			for x in [1.0, size.x - 1.0]:
				var dx := 5.0 if x < 2 else -5.0
				draw_line(Vector2(x, 5), Vector2(x + dx, 5), ink, 1.5, true)
				draw_line(Vector2(x, 5), Vector2(x, 11), ink, 1.5, true)
		match kind:
			&"slot", &"auto", &"empty", &"damaged":
				var page := PackedVector2Array([Vector2(6, mid - 7), Vector2(17, mid - 7), Vector2(19, mid - 5),
					Vector2(19, mid + 7), Vector2(6, mid + 7), Vector2(6, mid - 7)])
				draw_polyline(page, ink, 1.3, true)
				if kind == &"auto":
					draw_arc(Vector2(12, mid), 3.5, 0, TAU, 16, ink, 1.1, true)
					draw_line(Vector2(12, mid), Vector2(12, mid - 2.5), ink, 1, true)
				elif kind == &"slot":
					draw_line(Vector2(9, mid - 2), Vector2(16, mid - 2), ink, 1.1, true)
					draw_line(Vector2(9, mid + 2), Vector2(15, mid + 2), ink, 1.1, true)
				elif kind == &"damaged":
					draw_line(Vector2(9, mid + 3), Vector2(16, mid - 3), ink, 1.5, true)
			&"back":
				draw_polyline(PackedVector2Array([Vector2(15, mid - 5), Vector2(8, mid), Vector2(15, mid + 5)]), ink, 1.7, true)
			_:
				draw_line(Vector2(6, mid), Vector2(18, mid), ink, 1.6, true)
				draw_polyline(PackedVector2Array([Vector2(14, mid - 4), Vector2(19, mid), Vector2(14, mid + 4)]), ink, 1.6, true)

var _mode: StringName = &"save"
var _slots: Array = [{}, {}, {}, {}, {}]
var _index := 1
var _stage := Stage.PICK
var back_label := "Back to Options"
var _waiting := false
var _pending_name := ""
var _feedback := ""
var _feedback_ok := true
var _rows: Array[PageButton] = []
var _heading: Label
var _subheading: Label
var _detail_title: Label
var _body: Label
var _detail: Label
var _feedback_label: Label
var _caption: Label
var _edit: LineEdit
var _action: PageButton
var _back: PageButton
var _photo: TextureRect
var _study: STUDY
var _frame := Rect2()
var _preview_text := ""
var _preview_texture: Texture2D
var _built := false
var _presented := false

func _init() -> void:
	name = "SaveAndLoadPages"
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	_heading = _label("PageHeading", TITLE, INK)
	_subheading = _label("PageCaption", WORDS, QUIET)
	_detail_title = _label("BookmarkTitle", TITLE, INK)
	_detail_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_body = _label("PageDetails", WORDS, QUIET)
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail = _label("PageNote", TITLE, QUIET)
	_detail.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_feedback_label = _label("Result", WORDS, LEAF)
	_feedback_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_caption = _label("PhotoCaption", WORDS, QUIET)
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for i in 5:
		var button := _button("", &"slot", _choose.bind(i))
		_rows.append(button)
	_study = STUDY.new()
	_study.set_subject("sprig")
	add_child(_study)
	_photo = TextureRect.new()
	_photo.name = "SavePreview"
	_photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_photo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_photo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_photo.accessibility_name = "Save snapshot"
	add_child(_photo)
	_edit = LineEdit.new()
	_edit.name = "SaveName"
	_edit.max_length = 36
	_edit.placeholder_text = "Name this save"
	_edit.accessibility_name = "Save name"
	_edit.add_theme_font_override("font", WORDS)
	for state in ["normal", "focus", "read_only"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color("f6e2c4")
		style.border_color = INK if state == "focus" else LINE
		style.set_border_width_all(2 if state == "focus" else 1)
		style.content_margin_left = 8
		style.content_margin_right = 8
		_edit.add_theme_stylebox_override(state, style)
	_edit.add_theme_color_override("font_color", INK)
	_edit.add_theme_color_override("caret_color", INK)
	_edit.text_submitted.connect(func(_text: String): _advance())
	add_child(_edit)
	_action = _button("", &"action", _advance)
	_back = _button(back_label, &"back", back)
	_built = true
	resized.connect(_layout)
	visibility_changed.connect(_on_visibility)

func _label(node_name: String, font: Font, color: Color) -> Label:
	var label := Label.new()
	label.name = node_name
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", font)
	label.add_theme_color_override("font_color", color)
	add_child(label)
	return label

func _button(words: String, kind: StringName, action: Callable) -> PageButton:
	var button := PageButton.new()
	button.text = words
	button.kind = kind
	button.add_theme_font_override("font", TITLE)
	button.pressed.connect(action)
	add_child(button)
	return button

## A complete list of bookmark dictionaries, with empty dictionaries for
## unused slots. A damaged page remains visible and cannot be overwritten.
func present(mode: StringName, slots: Array) -> void:
	if mode != &"save" and mode != &"load":
		return
	var next: Array = []
	for i in 5:
		next.append(slots[i].duplicate(true) if i < slots.size() and slots[i] is Dictionary else {})
	var changed := next != _slots
	var switched := mode != _mode or not _presented
	_presented = true
	_slots = next
	_mode = mode
	_waiting = false
	if switched:
		_stage = Stage.PICK
		_feedback = ""
		_index = _first_page()
	elif changed and _stage != Stage.PICK:
		_stage = Stage.PICK
		_feedback = "The page changed. Please choose it again."
		_feedback_ok = false
	if _built:
		_refresh()
		if switched:
			_focus_later(_rows[_index])

func _first_page() -> int:
	if _mode == &"save":
		for i in range(1, 5):
			if _slots[i].is_empty():
				return i
		return 1
	for i in 5:
		if _available(i):
			return i
	return 0

func _available(index: int) -> bool:
	return not _slots[index].is_empty() and not bool(_slots[index].get("damaged", false))

func _can_act() -> bool:
	if _waiting or bool(_slots[_index].get("damaged", false)):
		return false
	return _index > 0 if _mode == &"save" else _available(_index)

func _choose(index: int) -> void:
	if _stage != Stage.PICK or _waiting:
		return
	_index = clampi(index, 0, 4)
	_feedback = ""
	_refresh()

func _advance() -> void:
	if _waiting:
		return
	match _stage:
		Stage.PICK:
			if not _can_act():
				return
			if _mode == &"save":
				_pending_name = str(_slots[_index].get("name", "My adventure %d" % _index))
				_stage = Stage.NAME
				_edit.text = _pending_name.left(36)
				_refresh()
				_focus_later(_edit)
			else:
				_stage = Stage.CONFIRM
				_refresh()
				_focus_later(_back)
		Stage.NAME:
			_pending_name = _edit.text.strip_edges().replace("\n", " ").replace("\r", " ").left(36)
			if _pending_name.is_empty():
				_pending_name = "My adventure %d" % _index
			if _available(_index):
				_stage = Stage.CONFIRM
				_refresh()
				_focus_later(_back)
			else:
				_send_save()
		Stage.CONFIRM:
			if _mode == &"save":
				if _index > 0 and _available(_index):
					_send_save()
			elif _available(_index):
				var chosen := _index
				_begin_request("Loading page…")
				load_requested.emit(chosen)

func _send_save() -> void:
	if _index <= 0 or bool(_slots[_index].get("damaged", false)):
		return
	var chosen := _index
	var title := _pending_name
	_begin_request("Saving page…")
	save_requested.emit(chosen, title)

func _begin_request(words: String) -> void:
	_stage = Stage.PICK
	_waiting = true
	_feedback = words
	_feedback_ok = true
	_refresh()

## Called by the owner after a request succeeds or fails.
func message(text: String, ok: bool) -> void:
	_waiting = false
	_feedback = text
	_feedback_ok = ok
	if _built:
		_refresh()

## Escape and the visible Back control share the same cancellation path.
func back() -> void:
	if _waiting:
		return
	if _stage == Stage.CONFIRM and _mode == &"save":
		_stage = Stage.NAME
		_edit.text = _pending_name
		_refresh()
		_focus_later(_edit)
	elif _stage != Stage.PICK:
		_stage = Stage.PICK
		_refresh()
		_focus_later(_rows[_index])
	else:
		back_requested.emit()

func _on_visibility() -> void:
	if _built and is_visible_in_tree():
		_focus_later(_rows[_index] if _stage == Stage.PICK else (_edit if _stage == Stage.NAME else _back))
	elif _built and _stage != Stage.PICK:
		_stage = Stage.PICK
		_waiting = false
		_refresh()

func _focus_later(control: Control) -> void:
	if is_inside_tree():
		call_deferred("_focus_if_visible", control)

func _focus_if_visible(control: Control) -> void:
	if is_instance_valid(control) and control.is_visible_in_tree() and control.focus_mode!=Control.FOCUS_NONE \
			and not (control is BaseButton and control.disabled):
		control.grab_focus()
		if control == _edit:
			_edit.select_all()

func _ready() -> void:
	_refresh()

func _slot_name(index: int) -> String:
	if index == 0:
		return "Autosave"
	var words := str(_slots[index].get("name", ""))
	return words if not words.is_empty() else "Page %d" % index

func _playtime(seconds: float) -> String:
	var minutes := maxi(0, floori(seconds / 60.0))
	return "%dh %02dm" % [floori(minutes / 60.0), minutes % 60]

func _refresh() -> void:
	if not _built:
		return
	var saving := _mode == &"save"
	var slot: Dictionary = _slots[_index]
	var damaged := bool(slot.get("damaged", false))
	var populated := _available(_index)
	_heading.text = "Save a page" if saving else "Load a page"
	_subheading.text = "Choose a page for this moment" if saving else "Choose a moment to return to"
	for i in 5:
		var row := _rows[i]
		var data: Dictionary = _slots[i]
		var broken := bool(data.get("damaged", false))
		row.kind = &"damaged" if broken else (&"auto" if i == 0 else (&"empty" if data.is_empty() else &"slot"))
		if i == 0:
			row.text = "Autosave" + ("  ·  Unavailable" if broken else ("  ·  Empty" if data.is_empty() else ""))
		elif broken:
			row.text = "Page %d  ·  Unavailable" % i
		elif data.is_empty():
			row.text = "Page %d  ·  Empty" % i
		else:
			row.text = "%d  ·  %s" % [i, _slot_name(i)]
		row.selected = i == _index
		row.disabled = _stage != Stage.PICK or _waiting
		row.focus_mode = Control.FOCUS_NONE if row.disabled else Control.FOCUS_ALL
		row.accessibility_name = row.text
		row.accessibility_description = "Selected page." if i == _index else ""
		row.tooltip_text = row.text
		row.queue_redraw()
	var picking := _stage == Stage.PICK
	_body.max_lines_visible = 2 if picking else -1
	_body.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS if picking else TextServer.OVERRUN_NO_TRIMMING
	_edit.visible = _stage == Stage.NAME
	_photo.visible = false
	_study.visible = false
	_caption.visible = picking
	_detail.visible = true
	if picking:
		_detail_title.text = _slot_name(_index)
		if damaged:
			_body.text = "This page is unavailable. It will be kept safe."
			_detail.text = "Unavailable page"
		elif populated:
			_body.text = "Day %s  ·  %s\n%s" % [str(slot.get("day", "?")), str(slot.get("clock", "")), str(slot.get("where", "Unknown place"))]
			_detail.text = "Playtime %s%s" % [_playtime(float(slot.get("elapsed", 0.0))), "  ·  Recovered copy" if bool(slot.get("backup", false)) else ""]
		elif _index == 0:
			_body.text = "Autosaves are kept automatically when the adventure records a moment."
			_detail.text = "Automatic page"
		else:
			_body.text = "This page is empty."
			_detail.text = "Choose it to write a new save." if saving else "No save to load."
		var preview := str(slot.get("preview", "")) if populated else ""
		if preview != _preview_text:
			_preview_text = preview
			_preview_texture = POST.texture(preview, POST.PREVIEW) if not preview.is_empty() else null
		_photo.texture = _preview_texture
		_photo.visible = _preview_texture != null
		_study.visible = not _photo.visible
		_caption.text = "Snapshot" if _photo.visible else "No snapshot"
	elif _stage == Stage.NAME:
		_detail_title.text = "Name this save"
		_body.text = "Give this page a name. You can leave it blank to use the page’s default name."
		_detail.text = "Up to 36 characters."
	else:
		_detail_title.text = "Replace this save?" if saving else "Load this page?"
		_body.text = ("“%s” will be replaced with “%s”. This cannot be undone." % [_slot_name(_index), _pending_name]) if saving else ("Return to “%s”? Your current progress will be replaced by this saved moment." % _slot_name(_index))
		_detail.text = "Page %d" % _index if _index > 0 else "Autosave"
	_detail_title.tooltip_text = _detail_title.text
	_body.accessibility_name = _body.text
	_detail.tooltip_text = _detail.text
	_action.text = ("Name this save" if saving else "Review load") if picking else ("Continue" if _stage == Stage.NAME and populated else ("Save page" if _stage == Stage.NAME else ("Replace save" if saving else "Load page")))
	_action.disabled = not _can_act()
	_action.focus_mode = Control.FOCUS_NONE if _action.disabled else Control.FOCUS_ALL
	_back.text = back_label if picking else "Cancel"
	_back.accessibility_name = _back.text
	_back.disabled = _waiting
	_back.focus_mode = Control.FOCUS_NONE if _waiting else Control.FOCUS_ALL
	_feedback_label.text = _feedback
	_feedback_label.visible = not _feedback.is_empty()
	_feedback_label.add_theme_color_override("font_color", LEAF if _feedback_ok else ERROR)
	_feedback_label.accessibility_name = _feedback
	_layout()
	_wire()
	queue_redraw()

func _place(control: Control, rect: Rect2, font_size: int = 0) -> void:
	control.position = rect.position
	control.size = rect.size
	if font_size > 0:
		control.add_theme_font_size_override("font_size", font_size)

func _layout() -> void:
	if not _built or size.x < 1:
		return
	var small := size.x < 1000
	var picking := _stage == Stage.PICK
	_place(_heading, Rect2(137, 69, 310, 40) if small else Rect2(177, 198, 424, 57), 29 if small else 43)
	_place(_subheading, Rect2(139, 109, 307, 22) if small else Rect2(181, 256, 416, 28), 15 if small else 20)
	var row_top := 133.0 if small else 302.0
	var row_step := 39.0 if small else 47.0
	for i in 5:
		_place(_rows[i], Rect2(138 if small else 178, row_top + i * row_step, 306 if small else 420, row_step - 3), 17 if small else 22)
	_place(_back, Rect2(138, 333, 205, 40) if small else Rect2(178, 547, 244, 42), 18 if small else 22)
	var rx := 506.0 if small else 666.0
	var rw := 294.0 if small else 418.0
	var title_size := 23 if small else 32
	while title_size > (16 if small else 22) and TITLE.get_string_size(_detail_title.text, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size).x > rw - 4:
		title_size -= 1
	_place(_detail_title, Rect2(rx, 73 if small else 199, rw, 32 if small else 53), title_size)
	var image_size := Vector2(150, 84) if small else Vector2(240, 135)
	var center := Vector2(rx + rw * 0.5, 157 if small else 337)
	_frame = Rect2(center - image_size * 0.5 - Vector2(6, 6), image_size + Vector2(12, 15)) if picking else Rect2()
	_place(_photo, Rect2(center - image_size * 0.5, image_size))
	var study_size := Vector2(image_size.x, image_size.x * 108.0 / 300.0)
	_place(_study, Rect2(center - study_size * 0.5, study_size))
	_place(_caption, Rect2(rx, _frame.end.y - 1, rw, 17 if small else 21), 12 if small else 16)
	if picking:
		_place(_body, Rect2(rx, 228, rw, 45) if small else Rect2(rx, 429, rw, 61), 17 if small else 21)
		_place(_detail, Rect2(rx, 275, rw, 22) if small else Rect2(rx, 489, rw, 30), 14 if small else 19)
	else:
		var body_height := (89.0 if _stage == Stage.NAME else 132.0) if small else (100.0 if _stage == Stage.NAME else 154.0)
		_place(_body, Rect2(rx, 119 if small else 277, rw, body_height), 18 if small else 24)
		_place(_edit, Rect2(rx, 210, rw, 42) if small else Rect2(rx, 382, rw, 49), 18 if small else 23)
		_place(_detail, Rect2(rx, 259, rw, 32) if small else Rect2(rx, 445, rw, 49), 15 if small else 20)
	_place(_action, Rect2(rx, 302, rw, 40) if small else Rect2(rx, 523, rw, 42), 18 if small else 23)
	_place(_feedback_label, Rect2(rx, 345, rw, 38) if small else Rect2(rx, 568, rw, 31), 14 if small else 18)
	queue_redraw()

func _wire() -> void:
	if not is_inside_tree():
		return
	var chain: Array[Control] = []
	if _stage == Stage.PICK and not _waiting:
		for row in _rows:
			chain.append(row)
	if _edit.visible:
		chain.append(_edit)
	if not _action.disabled:
		chain.append(_action)
	if not _back.disabled:
		chain.append(_back)
	for i in chain.size():
		var current := chain[i]
		var previous := chain[posmod(i - 1, chain.size())]
		var following := chain[(i + 1) % chain.size()]
		current.focus_previous = current.get_path_to(previous)
		current.focus_next = current.get_path_to(following)
		current.focus_neighbor_top = current.get_path_to(previous)
		current.focus_neighbor_bottom = current.get_path_to(following)
		current.focus_neighbor_left = current.get_path_to(_back if current != _back else following)
		current.focus_neighbor_right = current.get_path_to(_action if not _action.disabled and current != _action else following)

func _draw() -> void:
	if not _built or size.x < 1:
		return
	var small := size.x < 1000
	var x1 := 139.0 if small else 179.0
	var x2 := 444.0 if small else 599.0
	var y := 131.0 if small else 293.0
	draw_polyline(PackedVector2Array([Vector2(x1, y + 1), Vector2(lerpf(x1, x2, 0.4), y), Vector2(x2, y + 1.5)]), Color(LINE, 0.62), 1.2, true)
	var rx := 506.0 if small else 666.0
	var end := 799.0 if small else 1084.0
	var ry := 107.0 if small else 257.0
	draw_polyline(PackedVector2Array([Vector2(rx, ry), Vector2(lerpf(rx, end, 0.54), ry + 1), Vector2(end, ry - 0.5)]), Color(LINE, 0.70), 1.3, true)
	draw_circle(Vector2(end - 2, ry), 2.0, Color(GOLD, 0.85), true, -1, true)
	if _frame.has_area():
		draw_rect(Rect2(_frame.position + Vector2(2, 3), _frame.size), Color(INK, 0.19), true)
		draw_rect(_frame, PAPER, true)
		draw_rect(_frame, Color(LINE, 0.75), false, 1.0, true)
		for side in [0.0, 1.0]:
			var corner := Vector2(_frame.position.x if side == 0.0 else _frame.end.x, _frame.position.y)
			var sign_x := 1.0 if side == 0.0 else -1.0
			draw_colored_polygon(PackedVector2Array([corner + Vector2(-sign_x * 4, 6), corner + Vector2(sign_x * 11, -4),
				corner + Vector2(sign_x * 15, 2), corner + Vector2(0, 13)]), Color(GOLD, 0.52))
	var edge := 299.0 if small else 520.0
	draw_line(Vector2(rx, edge), Vector2(end - 3, edge + 1), Color(LINE, 0.42), 1.0, true)
