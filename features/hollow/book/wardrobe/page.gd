extends Control
## The Gear leaf in the story book. It records what Chibi wears, carries and
## holds. Changing her outfit still happens in the world.

const PORTRAIT := preload("res://features/hollow/book/wardrobe/portrait.gd")
const STUDY := preload("res://features/hollow/book/wardrobe/study.gd")
const TITLE: Font = preload("res://ui/menu/berry_journal_font.tres")
const WORDS: Font = preload("res://assets/fonts/lora/Lora.ttf")
const INK := Color("593945")
const QUIET := Color("795747")
const RULE := Color("a57557")
const GOLD := Color("b28b4c")
const GROUPS: Array[StringName] = [&"wearing", &"carrying", &"hand"]
const GROUP_NAMES := ["Wearing", "Carrying", "In hand"]

class Mark extends Button:
	var picked := false
	var row := false

	func _init() -> void:
		focus_mode = Control.FOCUS_ALL
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		clip_text = true
		text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_style()
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)
		focus_entered.connect(queue_redraw)
		focus_exited.connect(queue_redraw)

	func configure_row(value: bool) -> void:
		row = value
		_style()

	func _style() -> void:
		for state in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
			var box := StyleBoxEmpty.new()
			box.content_margin_left = 25 if row else 3
			box.content_margin_right = 3
			add_theme_stylebox_override(state, box)
		for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			add_theme_color_override(state, Color("593945"))

	func _draw() -> void:
		var ink := Color("593945")
		var faint := Color("a57557")
		var y := size.y * 0.5
		if row:
			draw_arc(Vector2(12, y), 5.5, 0, TAU, 22, ink if picked else faint, 1.3, true)
			if picked:
				draw_circle(Vector2(12, y), 2.8, ink, true, -1, true)
		if picked or has_focus() or is_hovered():
			draw_polyline(PackedVector2Array([Vector2(2, size.y - 3), Vector2(size.x * 0.41, size.y - 2),
				Vector2(size.x * 0.79, size.y - 3), Vector2(size.x - 2, size.y - 2)]), ink if has_focus() else faint, 1.8 if has_focus() else 1.2, true)
		if has_focus():
			draw_line(Vector2(2, 5), Vector2(10, 5), ink, 1.5, true)
			draw_line(Vector2(size.x - 10, 5), Vector2(size.x - 2, 5), ink, 1.5, true)

var _model := {"wear": {}, "entries": []}
var _group := 0
var _selected: StringName = &""
var _back := false
var _heading: Label
var _subtitle: Label
var _detail: Label
var _words: Label
var _empty: Label
var _caption: Label
var _portrait: PORTRAIT
var _study: STUDY
var _turn: Mark
var _tabs: Array[Mark] = []
var _rows: Array[Mark] = []
var _outer_tab: Button
var _outer_next: Button
var _outer_resume: Button
var _built := false

func _init() -> void:
	name = "ChibiGear"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	_heading = _label("GearHeading", TITLE, INK)
	_heading.text = "Gear"
	_subtitle = _label("GearSubtitle", WORDS, QUIET)
	_subtitle.text = "Chibi’s things"
	_detail = _label("ItemTitle", TITLE, INK)
	_detail.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_words = _label("ItemWords", WORDS, QUIET)
	_words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_words.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_empty = _label("EmptyGear", WORDS, QUIET)
	_empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_caption = _label("PlateCaption", WORDS, QUIET)
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for i in GROUPS.size():
		var tab := _mark(GROUP_NAMES[i], false, _switch.bind(i))
		_tabs.append(tab)
	for i in 6:
		var row := _mark("", true, _select.bind(i))
		_rows.append(row)
	_turn = _mark("Turn around", false, _turn_portrait)
	_portrait = PORTRAIT.new()
	_portrait.name = "WornPortrait"
	_portrait.turned.connect(_portrait_turned)
	add_child(_portrait)
	_study = STUDY.new()
	_study.name = "ItemStudy"
	add_child(_study)
	_built = true
	resized.connect(_refresh)

func _ready() -> void:
	_refresh()

func _label(id: String, font: Font, color: Color) -> Label:
	var label := Label.new()
	label.name = id
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", font)
	label.add_theme_color_override("font_color", color)
	add_child(label)
	return label

func _mark(words: String, row: bool, action: Callable) -> Mark:
	var button := Mark.new()
	button.configure_row(row)
	button.text = words
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT if row else HORIZONTAL_ALIGNMENT_CENTER
	button.add_theme_font_override("font", TITLE)
	button.pressed.connect(action)
	add_child(button)
	return button

## Accepts the read-only snapshot returned by wardrobe/model.gd.
func present(model: Dictionary) -> void:
	_model = model.duplicate(true)
	if _built:
		_portrait.present(_model.get("wear", {}))
		_refresh()

func _entries() -> Array:
	var result := []
	var raw: Variant = _model.get("entries", [])
	if raw is Array:
		for entry in raw:
			if entry is Dictionary and entry.get("group", &"") == GROUPS[_group]:
				result.append(entry)
	return result

func _switch(group: int) -> void:
	if group < 0 or group >= GROUPS.size() or group == _group:
		return
	_group = group
	_selected = &""
	_refresh()

func _select(row: int) -> void:
	var entries := _entries()
	if row >= 0 and row < entries.size():
		_selected = StringName(str(entries[row].get("id", "")))
		_refresh()

func _turn_portrait() -> void:
	_back = not _back
	_portrait.set_back(_back)
	_caption.text = "Turning…"
	_turn.text = "Face front" if _back else "Turn around"
	_turn.accessibility_name = _turn.text

func _portrait_turned(back: bool) -> void:
	_caption.text = "Back of outfit" if back else "Front of outfit"

func _refresh() -> void:
	if not _built:
		return
	var entries := _entries()
	var chosen := -1
	for i in entries.size():
		if StringName(str(entries[i].get("id", ""))) == _selected:
			chosen = i
			break
	if chosen < 0 and not entries.is_empty():
		chosen = 0
		_selected = StringName(str(entries[0].get("id", "")))
	for i in _tabs.size():
		_tabs[i].picked = i == _group
		_tabs[i].queue_redraw()
	for i in _rows.size():
		var row := _rows[i]
		row.visible = i < entries.size()
		if row.visible:
			var entry: Dictionary = entries[i]
			row.text = str(entry.get("title", ""))
			var count := int(entry.get("count", 1))
			if count > 1:
				row.text += "  ×%d" % count
			row.accessibility_name = row.text
			row.accessibility_description = str(entry.get("words", ""))
			row.picked = i == chosen
			row.queue_redraw()
	var entry: Dictionary = entries[chosen] if chosen >= 0 else {}
	var wearing := _group == 0 and not entry.is_empty()
	_portrait.visible = wearing
	_study.visible = not wearing and not entry.is_empty()
	_turn.visible = wearing
	_empty.visible = entry.is_empty()
	_empty.text = "Nothing tucked away yet." if _group == 1 else "Chibi’s hands are free."
	_detail.text = str(entry.get("title", "Carrying" if _group == 1 else "In hand"))
	_words.text = str(entry.get("words", "Things gathered on the way will appear here." if _group == 1 else "A tool appears here while Chibi is using it."))
	_caption.text = (("Turning…" if _portrait.is_turning() else ("Back of outfit" if _back else "Front of outfit"))
		if wearing else "Pencil study")
	_caption.visible = not entry.is_empty()
	if not entry.is_empty() and not wearing:
		_study.present(_selected)
	_layout()
	_rewire()
	queue_redraw()

func _place(control: Control, rect: Rect2, font_size := 0) -> void:
	control.position = rect.position
	control.size = rect.size
	if font_size > 0:
		control.add_theme_font_size_override("font_size", font_size)

func _layout() -> void:
	if size.x < 1:
		return
	var small := size.x < 1000
	_place(_heading, Rect2(137, 69, 310, 40) if small else Rect2(177, 198, 424, 57), 29 if small else 43)
	_place(_subtitle, Rect2(139, 108, 306, 22) if small else Rect2(181, 256, 416, 28), 15 if small else 20)
	var left := 138.0 if small else 178.0
	var width := 306.0 if small else 420.0
	var tab_y := 132.0 if small else 286.0
	for i in _tabs.size():
		_place(_tabs[i], Rect2(left + i * width / 3.0, tab_y, width / 3.0 - 3.0, 36 if small else 40), 16 if small else 22)
	var top := 171.0 if small else 337.0
	var step := 33.0 if small else 44.0
	for i in _rows.size():
		_place(_rows[i], Rect2(left, top + i * step, width, step - 2.0), 17 if small else 22)
	var right := 506.0 if small else 666.0
	var rw := 294.0 if small else 418.0
	_place(_detail, Rect2(right, 73 if small else 199, rw, 32 if small else 53), 23 if small else 32)
	var plate := Rect2(right + 14, 113, rw - 28, 137) if small else Rect2(right + 35, 265, rw - 70, 206)
	_place(_portrait, plate)
	_place(_study, plate)
	_place(_turn, Rect2(right + 52, 251, rw - 104, 34) if small else Rect2(right + 92, 473, rw - 184, 39), 16 if small else 21)
	_place(_caption, Rect2(right, 284, rw, 20) if small else Rect2(right, 513, rw, 22), 13 if small else 17)
	_place(_words, Rect2(right, 307, rw, 70) if small else Rect2(right, 538, rw, 58), 17 if small else 21)
	_place(_empty, Rect2(right + 10, 143, rw - 20, 90) if small else Rect2(right + 25, 312, rw - 50, 100), 18 if small else 24)

func _draw() -> void:
	if not _built or size.x < 1:
		return
	var small := size.x < 1000
	var x1 := 139.0 if small else 179.0
	var x2 := 444.0 if small else 599.0
	var y := 170.0 if small else 330.0
	draw_polyline(PackedVector2Array([Vector2(x1, y + 1), Vector2(lerpf(x1, x2, 0.4), y), Vector2(x2, y + 1.5)]), Color(RULE, 0.62), 1.2, true)
	var rx := 506.0 if small else 666.0
	var end := 800.0 if small else 1084.0
	var ry := 107.0 if small else 257.0
	draw_polyline(PackedVector2Array([Vector2(rx, ry), Vector2(lerpf(rx, end, 0.54), ry + 1), Vector2(end, ry - 0.5)]), Color(RULE, 0.7), 1.3, true)
	draw_circle(Vector2(end - 2, ry), 2.0, GOLD, true, -1, true)
	var frame: Rect2 = _portrait.get_rect().grow(3) if small else _portrait.get_rect().grow(5)
	draw_rect(frame, Color(RULE, 0.49), false, 1.0, true)
	for x in [frame.position.x, frame.end.x]:
		for corner_y in [frame.position.y, frame.end.y]:
			draw_circle(Vector2(x, corner_y), 2.0, Color(GOLD, 0.85), true, -1, true)

## Connect this leaf to the surrounding book navigation.
func wire_bookmarks(tab: Button, next: Button, resume: Button) -> void:
	_outer_tab = tab
	_outer_next = next
	_outer_resume = resume
	_rewire()

func _rewire() -> void:
	if not _built or not is_inside_tree() or not is_instance_valid(_outer_tab) \
			or not is_instance_valid(_outer_next) or not is_instance_valid(_outer_resume):
		return
	var chain: Array[Control] = []
	for tab in _tabs:
		chain.append(tab)
	for row in _rows:
		if row.visible:
			chain.append(row)
	if _turn.visible:
		chain.append(_turn)
	_outer_tab.focus_neighbor_bottom = _outer_tab.get_path_to(chain[0])
	_outer_tab.focus_next = _outer_tab.focus_neighbor_bottom
	_outer_next.focus_previous = _outer_next.get_path_to(chain[-1])
	for i in chain.size():
		var current := chain[i]
		var prev: Control = _outer_tab if i == 0 else chain[i - 1]
		var following: Control = _outer_next if i == chain.size() - 1 else chain[i + 1]
		current.focus_previous = current.get_path_to(prev)
		current.focus_next = current.get_path_to(following)
		current.focus_neighbor_top = current.get_path_to(prev)
		current.focus_neighbor_bottom = current.get_path_to(_outer_resume if following == _outer_next else following)
		current.focus_neighbor_left = current.get_path_to(prev)
		current.focus_neighbor_right = current.get_path_to(following)
