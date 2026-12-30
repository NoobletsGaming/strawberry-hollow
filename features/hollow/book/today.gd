extends Control
## The two leaves of Chibi's journal. All positions are in the pause book's
## design coordinates. The wrapper supplies a snapshot and owns progression.

signal track(id: StringName)
signal archive_requested()

const STUDY := preload("res://features/hollow/book/illustrations/ink_study.gd")
const TITLE_FONT: Font = preload("res://ui/menu/berry_journal_font.tres")
const WORD_FONT: Font = preload("res://assets/fonts/lora/Lora.ttf")
const INK := Color("593945")
const QUIET := Color("795747")
const LINE := Color("a57557")
const WASH := Color("b36d70")
const GOLD := Color("b28b4c")
const PAPER := Color("f2d9b7")

## An ink mark with a generous hit area. Native Button handling supplies
## keyboard, gamepad, mouse and touch activation and accessibility.
class InkButton extends Button:
	var mark: StringName = &"line"
	var chosen := false
	var primary := false
	var tracked := false

	func _init() -> void:
		focus_mode = Control.FOCUS_ALL
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		alignment = HORIZONTAL_ALIGNMENT_LEFT
		clip_text = true
		text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		for state in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
			var clear := StyleBoxEmpty.new()
			clear.content_margin_left = 27.0
			clear.content_margin_right = 4.0
			clear.content_margin_top = 0.0
			clear.content_margin_bottom = 0.0
			add_theme_stylebox_override(state, clear)
		for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			add_theme_color_override(state, Color("593945"))
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)
		focus_entered.connect(queue_redraw)
		focus_exited.connect(queue_redraw)

	func _draw() -> void:
		var ink := Color("593945")
		var faded := Color("986b53")
		var mid := size.y * 0.5
		var lift := chosen or has_focus() or is_hovered()
		if lift:
			# A slightly uneven stroke follows the grain of the page.
			var underline := PackedVector2Array([Vector2(2, size.y - 3), Vector2(size.x * 0.38, size.y - 2), Vector2(size.x * 0.76, size.y - 3.5), Vector2(size.x - 2, size.y - 3)])
			draw_polyline(underline, ink if has_focus() else faded, 1.8 if has_focus() else 1.2, true)
		if has_focus():
			for x in [1.0, size.x - 1.0]:
				var inward := 5.0 if x < 2.0 else -5.0
				draw_line(Vector2(x, 5), Vector2(x + inward, 5), ink, 1.5, true)
				draw_line(Vector2(x, 5), Vector2(x, 11), ink, 1.5, true)
		match mark:
			&"row":
				if primary:
					var star := PackedVector2Array([Vector2(12, mid - 7), Vector2(14, mid - 2), Vector2(20, mid), Vector2(14, mid + 2), Vector2(12, mid + 7), Vector2(10, mid + 2), Vector2(5, mid), Vector2(10, mid - 2), Vector2(12, mid - 7)])
					draw_polyline(star, ink, 1.4, true)
				else:
					draw_arc(Vector2(12, mid), 5.8, 0.0, TAU, 20, faded, 1.35, true)
				if tracked:
					draw_circle(Vector2(12, mid), 2.8, ink, true, -1, true)
			&"bookmark":
				var ribbon := PackedVector2Array([Vector2(7, mid - 8), Vector2(17, mid - 7), Vector2(17, mid + 8), Vector2(12, mid + 4), Vector2(7, mid + 8), Vector2(7, mid - 8)])
				draw_polyline(ribbon, ink if chosen else faded, 1.35, true)
				if chosen:
					draw_line(Vector2(10, mid - 4), Vector2(14, mid - 4), ink, 1.3, true)
			&"previous", &"next":
				var direction := -1.0 if mark == &"previous" else 1.0
				draw_polyline(PackedVector2Array([Vector2(12 - direction * 3, mid - 5), Vector2(12 + direction * 3, mid), Vector2(12 - direction * 3, mid + 5)]), ink, 1.8, true)
			&"track":
				draw_arc(Vector2(12, mid), 7.0, 0, TAU, 24, ink, 1.4, true)
				if tracked:
					draw_circle(Vector2(12, mid), 3.0, ink, true, -1, true)
				else:
					draw_line(Vector2(9, mid + 3), Vector2(15, mid - 3), ink, 1.5, true)
			&"archive":
				draw_polyline(PackedVector2Array([Vector2(5, mid - 5), Vector2(12, mid - 3), Vector2(19, mid - 5), Vector2(19, mid + 5), Vector2(12, mid + 7), Vector2(5, mid + 5), Vector2(5, mid - 5)]), ink, 1.35, true)
				draw_line(Vector2(12, mid - 3), Vector2(12, mid + 7), ink, 1.1, true)

var _model: Dictionary = {"thoughts": [], "memories": [], "photo": null, "day": 1}
var _mode: StringName = &"today"
var _selected_id: StringName = &""
var _memory_id: StringName = &""
var _page := 0
var _memory_page := 0
var _heading: Label
var _day: Label
var _detail_heading: Label
var _page_label: Label
var _empty: Label
var _footer: Label
var _today_tab: InkButton
var _memories_tab: InkButton
var _previous: InkButton
var _next: InkButton
var _archive: InkButton
var _track: InkButton
var _rows: Array[InkButton] = []
var _study: STUDY
var _spot: STUDY
var _photo: TextureRect
var _photo_caption: Label
var _reading: ScrollContainer
var _reading_words: VBoxContainer
var _reading_key: Array = []
var _outer_tab: Button
var _outer_options: Button
var _outer_resume: Button
var _photo_visible := false
var _photo_frame := Rect2()
var _reading_rect := Rect2()
var _built := false

func _init() -> void:
	name = "TodayAndMemories"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	_heading = _label("PageHeading", TITLE_FONT, INK)
	_day = _label("DayCaption", WORD_FONT, QUIET)
	_detail_heading = _label("DetailHeading", TITLE_FONT, INK)
	_detail_heading.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_page_label = _label("PageNumber", WORD_FONT, QUIET)
	_page_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty = _label("EmptyPage", WORD_FONT, QUIET)
	_empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_footer = _label("MemoryFooter", WORD_FONT, QUIET)
	_today_tab = _button(&"bookmark", "Today", _switch_mode.bind(&"today"))
	_memories_tab = _button(&"bookmark", "Memories", _switch_mode.bind(&"memories"))
	for i in 3:
		_rows.append(_button(&"row", "", _select_row.bind(i)))
	_spot = STUDY.new()
	_spot.name = "MarginSprig"
	_spot.set_subject("sprig")
	add_child(_spot)
	_previous = _button(&"previous", "", _turn_page.bind(-1))
	_previous.accessibility_name = "Previous journal page"
	_next = _button(&"next", "", _turn_page.bind(1))
	_next.accessibility_name = "Next journal page"
	_archive = _button(&"archive", "Field Notes", func(): archive_requested.emit())
	_track = _button(&"track", "Track this thought", _request_track)
	_study = STUDY.new()
	_study.name = "InkStudy"
	add_child(_study)
	_photo = TextureRect.new()
	_photo.name = "MovingDayPhotograph"
	_photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_photo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_photo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_photo.accessibility_name = "Moving-day photograph"
	add_child(_photo)
	_photo_caption = _label("PhotoCaption", WORD_FONT, QUIET)
	_photo_caption.text = "Moving day"
	_photo_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_reading = ScrollContainer.new()
	_reading.name = "ThoughtDetails"
	_reading.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_reading.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_reading.focus_mode = Control.FOCUS_ALL
	_reading.accessibility_name = "Journal entry details"
	_reading.gui_input.connect(_read_input)
	_reading.focus_entered.connect(queue_redraw)
	_reading.focus_exited.connect(queue_redraw)
	_reading.get_v_scroll_bar().changed.connect(queue_redraw)
	_reading.get_v_scroll_bar().value_changed.connect(func(_value: float): queue_redraw())
	add_child(_reading)
	_reading_words = VBoxContainer.new()
	_reading_words.name = "WordsAndChecklist"
	_reading_words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_reading_words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reading.add_child(_reading_words)
	_built = true
	resized.connect(_on_resized)

func _ready() -> void:
	_refresh()

func _on_resized() -> void:
	_refresh()

func _label(node_name: String, font: Font, hue: Color) -> Label:
	var label := Label.new()
	label.name = node_name
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.focus_mode = Control.FOCUS_NONE
	label.add_theme_font_override("font", font)
	label.add_theme_color_override("font_color", hue)
	add_child(label)
	return label

func _button(role: StringName, words: String, action: Callable) -> InkButton:
	var button := InkButton.new()
	button.mark = role
	button.text = words
	button.add_theme_font_override("font", TITLE_FONT)
	button.pressed.connect(action)
	add_child(button)
	return button

## Accepts a complete snapshot or a partial update. The selected entry stays
## open as data changes whenever its ID is still present.
func present(model: Dictionary) -> void:
	for key in ["thoughts", "memories", "photo", "day", "draw_pressing"]:
		if model.has(key):
			_model[key] = model[key].duplicate(true) if model[key] is Array or model[key] is Dictionary else model[key]
	if _built:
		_refresh()

func show_today() -> void:
	_switch_mode(&"today")

func show_memories() -> void:
	_switch_mode(&"memories")

func _switch_mode(mode: StringName) -> void:
	_mode = mode
	_refresh()

func _entries() -> Array:
	var values: Variant = _model.get("thoughts" if _mode == &"today" else "memories", [])
	return values if values is Array else []

func _entry_id(entry: Dictionary) -> StringName:
	return StringName(str(entry.get("id", "")))

func _selected_index(entries: Array) -> int:
	var wanted := _selected_id if _mode == &"today" else _memory_id
	if wanted != &"":
		for i in entries.size():
			if entries[i] is Dictionary and _entry_id(entries[i]) == wanted:
				return i
	if _mode == &"today":
		for i in entries.size():
			if entries[i] is Dictionary and bool(entries[i].get("tracked", false)):
				return i
		for i in entries.size():
			if entries[i] is Dictionary and bool(entries[i].get("main", false)):
				return i
	return 0 if not entries.is_empty() else -1

func _capacity() -> int:
	return 2 if size.x < 1000.0 else 3

func _current_page() -> int:
	return _page if _mode == &"today" else _memory_page

func _set_page(value: int) -> void:
	if _mode == &"today":
		_page = value
	else:
		_memory_page = value

func _remember(entry: Dictionary) -> void:
	if _mode == &"today":
		_selected_id = _entry_id(entry)
	else:
		_memory_id = _entry_id(entry)

func _select_row(row: int) -> void:
	var entries := _entries()
	var index := _current_page() * _capacity() + row
	if index >= 0 and index < entries.size() and entries[index] is Dictionary:
		_remember(entries[index])
		_refresh()

func _turn_page(direction: int) -> void:
	var entries := _entries()
	var count := ceili(float(entries.size()) / _capacity())
	if count <= 1:
		return
	var page := posmod(_current_page() + direction, count)
	_set_page(page)
	var index := page * _capacity()
	if entries[index] is Dictionary:
		_remember(entries[index])
	_refresh()

func _request_track() -> void:
	if _mode != &"today":
		return
	var entries := _entries()
	var index := _selected_index(entries)
	if index >= 0 and entries[index] is Dictionary:
		var entry: Dictionary = entries[index]
		var id := _entry_id(entry)
		if id != &"" and not bool(entry.get("tracked", false)):
			track.emit(id)

func _refresh() -> void:
	if not _built:
		return
	var focus_owner: Control = get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var entries := _entries()
	var index := _selected_index(entries)
	var capacity := _capacity()
	var pages := maxi(1, ceili(float(entries.size()) / capacity))
	if index >= 0 and entries[index] is Dictionary:
		_remember(entries[index])
		_set_page(floori(float(index) / capacity))
	else:
		_set_page(0)
	var page := clampi(_current_page(), 0, pages - 1)
	var today_mode := _mode == &"today"
	_heading.text = "Today…" if today_mode else "Memories"
	_day.text = "Day %d  ·  Chibi’s journal" % maxi(1, int(_model.get("day", 1)))
	_today_tab.chosen = today_mode
	_memories_tab.chosen = not today_mode
	_today_tab.queue_redraw()
	_memories_tab.queue_redraw()
	for row in _rows.size():
		var button := _rows[row]
		var item_index := page * capacity + row
		button.visible = row < capacity and item_index < entries.size() and entries[item_index] is Dictionary
		if button.visible:
			var entry: Dictionary = entries[item_index]
			button.text = str(entry.get("title", "Untitled thought" if today_mode else "Untitled memory"))
			button.chosen = item_index == index
			button.primary = today_mode and bool(entry.get("main", false))
			button.tracked = today_mode and bool(entry.get("tracked", false))
			button.accessibility_name = button.text
			button.accessibility_description = ("Main thought. " if button.primary else "Optional thought. ") + ("Tracked." if button.tracked else "") if today_mode else "Journal memory."
			button.queue_redraw()
	_page_label.text = "%d / %d" % [page + 1, pages]
	_previous.visible = pages > 1
	_next.visible = pages > 1
	_empty.visible = index < 0
	_empty.text = "No thoughts yet. New thoughts will appear as you explore." if today_mode else "As you finish thoughts, Chibi will keep their memories here."
	var current: Dictionary = entries[index] if index >= 0 and entries[index] is Dictionary else {}
	_detail_heading.text = str(current.get("title", "A thought" if today_mode else "A memory"))
	var is_tracked := bool(current.get("tracked", false))
	_track.visible = today_mode and not current.is_empty()
	_track.tracked = is_tracked
	_track.text = "Tracking this thought" if is_tracked else "Track this thought"
	_track.accessibility_name = _track.text
	_track.queue_redraw()
	_footer.visible = not today_mode and not current.is_empty()
	_footer.text = "Kept on day %d"%[int(current.day)+1] if current.has("day") else "A memory kept in Chibi’s journal"
	var photo: Variant = _model.get("photo")
	var title := str(current.get("title", ""))
	var photo_entry := String(_entry_id(current)).to_lower().contains("mov") or title.to_lower().contains("moving day") or title.to_lower().contains("photograph")
	_photo_visible = not today_mode and not current.is_empty() and photo is Texture2D and photo_entry
	_photo.texture = photo as Texture2D
	_photo.visible = _photo_visible
	_photo_caption.visible = _photo_visible
	_study.visible = not _photo_visible and not current.is_empty()
	_study.set_subject(title)
	if not today_mode and current.has("code"):
		_study.set_pressing(title,current.code,current.get("sketch",_model.get("draw_pressing",Callable())))
	_update_reading(current)
	_layout()
	_rewire()
	if is_instance_valid(focus_owner) and is_ancestor_of(focus_owner) and not focus_owner.is_visible_in_tree():
		(_today_tab if today_mode else _memories_tab).grab_focus.call_deferred()
	queue_redraw()

func _update_reading(entry: Dictionary) -> void:
	var checklist: Variant = entry.get("checklist", [])
	var key: Array = [_mode, _entry_id(entry), entry.get("words", ""), checklist, entry.get("main", false), entry.get("tracked", false)]
	if key == _reading_key:
		return
	_reading_key = key.duplicate(true)
	for child in _reading_words.get_children():
		_reading_words.remove_child(child)
		child.queue_free()
	if _mode == &"today" and not entry.is_empty():
		var meta := "Main thought" if bool(entry.get("main", false)) else "Optional thought"
		if bool(entry.get("tracked", false)):
			meta += "  ·  Tracked"
		_reading_line(meta, true, true)
	var words := str(entry.get("words", ""))
	if not words.is_empty():
		_reading_line(words, false)
	if _mode == &"today" and checklist is Array:
		for item in checklist:
			_reading_line("□  " + str(item), true)
	_reading.scroll_vertical = 0

func _reading_line(words: String, item: bool, meta: bool = false) -> void:
	var label := Label.new()
	label.text = words
	label.set_meta("small_caption", meta)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", TITLE_FONT if item else WORD_FONT)
	label.add_theme_color_override("font_color", INK if item else QUIET)
	label.add_theme_font_size_override("font_size", (14 if size.x < 1000.0 else 17) if meta else (17 if size.x < 1000.0 else 21))
	_reading_words.add_child(label)

func _read_input(event: InputEvent) -> void:
	if not _reading.has_focus():
		return
	var bar := _reading.get_v_scroll_bar()
	var step := 0
	if event.is_action_pressed(&"ui_up") or event.is_action_pressed(&"ui_page_up"):
		step = -1
	elif event.is_action_pressed(&"ui_down") or event.is_action_pressed(&"ui_page_down"):
		step = 1
	if step != 0 and bar.max_value > bar.page:
		var before := _reading.scroll_vertical
		_reading.scroll_vertical += step * 34
		if before != _reading.scroll_vertical:
			_reading.accept_event()

func _place(control: Control, bounds: Rect2, font_size: int = 0) -> void:
	control.position = bounds.position
	control.size = bounds.size
	if font_size > 0:
		control.add_theme_font_size_override("font_size", font_size)

func _layout() -> void:
	if not _built or size.x < 1.0:
		return
	var small := size.x < 1000.0
	var heading := Rect2(137, 69, 310, 40) if small else Rect2(177, 198, 424, 57)
	_place(_heading, heading, 29 if small else 43)
	_place(_day, Rect2(139, 108, 306, 22) if small else Rect2(181, 256, 416, 28), 15 if small else 20)
	_place(_today_tab, Rect2(137, 132, 125, 36) if small else Rect2(177, 286, 156, 40), 18 if small else 23)
	_place(_memories_tab, Rect2(269, 132, 174, 36) if small else Rect2(338, 286, 222, 40), 18 if small else 23)
	var row_top := 176.0 if small else 337.0
	var row_height := 44.0 if small else 51.0
	for i in _rows.size():
		_place(_rows[i], Rect2(138 if small else 178, row_top + i * row_height, 306 if small else 420, row_height - 3), 17 if small else 22)
	# An unused row leaves room for a small pressed-sprig study. It never
	# occupies a button's hit area, even on the compact book.
	var shown := 0
	for row in _rows:
		if row.visible:
			shown += 1
	var spot_top := row_top + shown * row_height
	var spot_bottom := 264.0 if small else 491.0
	_spot.visible = shown > 0 and shown < _capacity() and spot_bottom - spot_top >= 35.0
	if _spot.visible:
		var spot_height := minf(82.0 if not small else 39.0, spot_bottom - spot_top - 2.0)
		var spot_size := Vector2(spot_height * 300.0 / 108.0, spot_height)
		var center := Vector2(337 if small else 410, (spot_top + spot_bottom) * 0.5)
		_place(_spot, Rect2(center - spot_size * 0.5, spot_size))
	_place(_empty, Rect2(140, 180, 295, 82) if small else Rect2(181, 345, 402, 112), 17 if small else 22)
	var pager_y := 269.0 if small else 496.0
	_place(_previous, Rect2(139 if small else 180, pager_y, 29, 36) if small else Rect2(180, pager_y, 37, 39), 14)
	_place(_page_label, Rect2(172 if small else 222, pager_y, 74 if small else 95, 35), 15 if small else 19)
	# Arrow buttons use their drawn arrow at the start of their hit area.
	_place(_next, Rect2(246 if small else 319, pager_y, 30 if small else 37, 36 if small else 39), 14)
	_place(_archive, Rect2(138, 323, 202, 43) if small else Rect2(178, 547, 243, 42), 18 if small else 22)
	var right_x := 506.0 if small else 666.0
	var right_w := 294.0 if small else 418.0
	var detail_rect := Rect2(right_x, 73 if small else 199, right_w, 32 if small else 53)
	_place(_detail_heading, detail_rect, 23 if small else 32)
	# Reduce the title gently for long names, retaining the full accessible text.
	var title_size := 23 if small else 32
	while title_size > (16 if small else 22) and TITLE_FONT.get_string_size(_detail_heading.text, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size).x > right_w - 4:
		title_size -= 1
	_detail_heading.add_theme_font_size_override("font_size", title_size)
	_detail_heading.accessibility_name = _detail_heading.text
	var art := Rect2(516, 112, 276, 96) if small else Rect2(676, 267, 399, 139)
	_place(_study, art)
	var photo_size := Vector2(146, 69) if small else Vector2(207, 101)
	var center := art.get_center() + Vector2(0, -5 if small else -4)
	_photo_frame = Rect2(center - photo_size * 0.5 - Vector2(5, 5), photo_size + Vector2(10, 15))
	_place(_photo, Rect2(center - photo_size * 0.5, photo_size))
	_place(_photo_caption, Rect2(center.x - 68, _photo_frame.end.y - 1, 136, 19), 12 if small else 16)
	_reading_rect = Rect2(right_x, 214, right_w, 99) if small else Rect2(right_x, 414, right_w, 109)
	_place(_reading, _reading_rect)
	for child in _reading_words.get_children():
		if child is Label:
			var caption := bool(child.get_meta("small_caption", false))
			child.add_theme_font_size_override("font_size", (14 if small else 17) if caption else (17 if small else 21))
	_reading_words.add_theme_constant_override("separation", 4 if small else 6)
	_place(_track, Rect2(right_x, 322, right_w, 42) if small else Rect2(right_x, 536, right_w, 45), 18 if small else 23)
	_place(_footer, Rect2(right_x, 324, right_w, 38) if small else Rect2(right_x, 538, right_w, 40), 15 if small else 19)
	queue_redraw()

func _draw() -> void:
	if not _built or size.x < 1:
		return
	var small := size.x < 1000.0
	var x1 := 139.0 if small else 179.0
	var x2 := 444.0 if small else 599.0
	var y := 170.0 if small else 330.0
	draw_polyline(PackedVector2Array([Vector2(x1, y + 1), Vector2(lerpf(x1, x2, 0.37), y), Vector2(x2, y + 1.5)]), Color(LINE, 0.62), 1.2, true)
	var rx := 507.0 if small else 667.0
	var end := 799.0 if small else 1085.0
	var ry := 107.0 if small else 257.0
	draw_polyline(PackedVector2Array([Vector2(rx, ry), Vector2(lerpf(rx, end, 0.54), ry + 1), Vector2(end, ry - 0.5)]), Color(LINE, 0.70), 1.3, true)
	var edge := 318.0 if small else 530.0
	draw_line(Vector2(rx, edge), Vector2(end - 3, edge + 1), Color(LINE, 0.42), 1.0, true)
	# A small ink flourish at the end of the rule.
	draw_circle(Vector2(end - 2, ry), 2.0, Color(GOLD, 0.85), true, -1, true)
	if _reading.has_focus():
		draw_rect(_reading_rect.grow(2.0), Color(INK, 0.72), false, 1.3, true)
	var bar := _reading.get_v_scroll_bar()
	if bar.max_value > bar.page + 1.0 and _reading_rect.has_area():
		var bx := _reading_rect.end.x + 4.0
		var y0 := _reading_rect.position.y + 3.0
		var height := _reading_rect.size.y - 6.0
		var thumb := clampf(height * bar.page / bar.max_value, 10.0, height)
		var offset := (height - thumb) * bar.value / maxf(1.0, bar.max_value - bar.page)
		draw_line(Vector2(bx, y0), Vector2(bx, y0 + height), Color(LINE, 0.32), 1.0, true)
		draw_line(Vector2(bx, y0 + offset), Vector2(bx, y0 + offset + thumb), Color(INK, 0.72), 2.0, true)
	if _photo_visible:
		var c := _photo_frame.get_center()
		draw_set_transform(c, -0.018, Vector2.ONE)
		var frame := Rect2(-_photo_frame.size * 0.5, _photo_frame.size)
		draw_rect(Rect2(frame.position + Vector2(2, 3), frame.size), Color(INK, 0.20), true)
		draw_rect(frame, PAPER, true)
		draw_rect(frame, Color(LINE, 0.78), false, 1.0, true)
		var tape := PackedVector2Array([frame.position + Vector2(-5, 8), frame.position + Vector2(15, -5), frame.position + Vector2(20, 2), frame.position + Vector2(0, 15)])
		draw_colored_polygon(tape, Color(GOLD, 0.48))
		draw_set_transform(Vector2.ZERO)

## Connect this spread to the wrapper's existing book navigation. Every visible
## control is reachable in reading order, including the scrollable entry.
func wire_bookmarks(tab: Button, options: Button, resume: Button) -> void:
	_outer_tab = tab
	_outer_options = options
	_outer_resume = resume
	_rewire()

func _rewire() -> void:
	if not _built or not is_inside_tree() or not is_instance_valid(_outer_tab) or not is_instance_valid(_outer_options) or not is_instance_valid(_outer_resume):
		return
	var marks: Array[Control] = [_today_tab, _memories_tab]
	for row in _rows:
		if row.visible:
			marks.append(row)
	if _previous.visible:
		marks.append(_previous)
		marks.append(_next)
	if not _empty.visible:
		marks.append(_reading)
	if _track.visible:
		marks.append(_track)
	marks.append(_archive)
	_outer_tab.focus_neighbor_bottom = _outer_tab.get_path_to(marks[0])
	_outer_tab.focus_next = _outer_tab.focus_neighbor_bottom
	_outer_options.focus_previous = _outer_options.get_path_to(marks[-1])
	for i in marks.size():
		var mark := marks[i]
		mark.focus_neighbor_top = mark.get_path_to(_outer_tab if i == 0 else marks[i - 1])
		mark.focus_neighbor_bottom = mark.get_path_to(_outer_resume if i == marks.size() - 1 else marks[i + 1])
		mark.focus_neighbor_left = mark.get_path_to(_outer_tab if i == 0 else marks[i - 1])
		mark.focus_neighbor_right = mark.get_path_to(_outer_resume if i == marks.size() - 1 else marks[i + 1])
		mark.focus_previous = mark.get_path_to(_outer_tab if i == 0 else marks[i - 1])
		mark.focus_next = mark.get_path_to(_outer_options if i == marks.size() - 1 else marks[i + 1])
