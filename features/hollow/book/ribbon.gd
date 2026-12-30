extends Control
## A single tracked thought, shown on a stitched ribbon in the corner of the
## screen. The owner supplies the thought and opens the journal on request.

signal journal_requested()

const SAFE := preload("res://ui/layout/safe_area.gd")
const TITLE: Font = preload("res://ui/menu/berry_journal_font.tres")
const WORDS: Font = preload("res://assets/fonts/lora/Lora.ttf")
const CLOTH_EDGE := Color("633e4a")
const CLOTH := Color("875365")
const CLOTH_LIGHT := Color("a36b79")
const THREAD := Color("e5b39a")
const CREAM := Color("fff0d0")
const PAPER := Color("f2d8b2")
const PAPER_EDGE := Color("a77858")
const INK := Color("593945")
const QUIET := Color("795747")
const LEAF := Color("91a65a")
const GOLD := Color("d3a956")

var _thought: Dictionary = {}
var _expanded := false
var _header: Button
var _journal: Button
var _shield: Control
var _reading: ScrollContainer
var _words: VBoxContainer
var _card := Rect2()
var _head_rect := Rect2()
var _paper_rect := Rect2()
var _reading_rect := Rect2()
var _inset := Vector2(20, 78)
var _compact_override := -1
var _built := false

func _init() -> void:
	name = "ThoughtRibbon"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	_shield = Control.new()
	_shield.name = "PaperHitArea"
	_shield.mouse_filter = Control.MOUSE_FILTER_STOP
	_shield.focus_mode = Control.FOCUS_NONE
	add_child(_shield)
	_header = _button("Thought", CREAM)
	_header.name = "ExpandThought"
	_header.pressed.connect(toggle_expanded)
	_reading = ScrollContainer.new()
	_reading.name = "ThoughtWords"
	_reading.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_reading.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_reading.focus_mode = Control.FOCUS_ALL
	_reading.accessibility_name = "Thought details"
	_reading.gui_input.connect(_read_input)
	_reading.get_v_scroll_bar().changed.connect(queue_redraw)
	_reading.get_v_scroll_bar().value_changed.connect(func(_v: float): queue_redraw())
	_reading.focus_entered.connect(queue_redraw)
	_reading.focus_exited.connect(queue_redraw)
	add_child(_reading)
	_words = VBoxContainer.new()
	_words.name = "DescriptionAndChecklist"
	_words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reading.add_child(_words)
	_journal = _button("Open journal", INK)
	_journal.name = "OpenJournal"
	_journal.pressed.connect(_open_journal)
	_built = true
	resized.connect(_render)
	visibility_changed.connect(_visibility_changed)
	_render()

func _button(words: String, color: Color) -> Button:
	var button := Button.new()
	button.text = words
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.clip_text = true
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.focus_mode = Control.FOCUS_ALL
	button.add_theme_font_override("font", TITLE)
	for state in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		var clear := StyleBoxEmpty.new()
		clear.content_margin_left = 48 if words == "Thought" else 29
		clear.content_margin_right = 27 if words == "Thought" else 5
		clear.content_margin_top = 0
		clear.content_margin_bottom = 0
		button.add_theme_stylebox_override(state, clear)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(state, color)
	button.focus_entered.connect(queue_redraw)
	button.focus_exited.connect(queue_redraw)
	button.mouse_entered.connect(queue_redraw)
	button.mouse_exited.connect(queue_redraw)
	add_child(button)
	return button

## The default layout follows the viewport. A host can supply the same compact
## setting used by its pause book when its canvas has a different scale.
func configure(compact: bool) -> void:
	_compact_override = int(compact)
	_layout()

func use_automatic_layout() -> void:
	_compact_override = -1
	_layout()

## Optional space below other corner controls, in viewport design units.
func set_inset(inset: Vector2) -> void:
	_inset = inset.max(Vector2.ZERO)
	_layout()

func present(thought: Dictionary) -> void:
	if thought == _thought:
		return
	var old_id := str(_thought.get("id", ""))
	var new_id := str(thought.get("id", ""))
	_thought = thought.duplicate(true)
	if old_id != new_id or not _has_thought():
		_expanded = false
	_render()

func _has_thought() -> bool:
	return not str(_thought.get("title", "")).strip_edges().is_empty()

func is_expanded() -> bool:
	return _expanded

## Bind a key or gamepad action to this method if the HUD has a shortcut.
func toggle_expanded() -> void:
	if not _has_thought():
		return
	_expanded = not _expanded
	if not _expanded:
		if _reading.has_focus() or _journal.has_focus():
			_header.grab_focus()
	_render()

func focus_header() -> void:
	if _has_thought() and is_visible_in_tree():
		_header.grab_focus()

func _open_journal() -> void:
	_expanded = false
	_render()
	journal_requested.emit()

func _visibility_changed() -> void:
	if _built and not is_visible_in_tree() and _expanded:
		_expanded = false
		_render()

func _render() -> void:
	if not _built:
		return
	_layout()
	var has_thought := _has_thought()
	_shield.visible = has_thought
	_header.visible = has_thought
	_reading.visible = has_thought and _expanded
	_journal.visible = has_thought and _expanded
	_header.text = str(_thought.get("title", ""))
	_header.tooltip_text = _header.text
	_header.accessibility_name = _header.text
	_header.accessibility_description = "Collapse thought details." if _expanded else "Expand thought details."
	if bool(_thought.get("urgent", false)):
		_header.accessibility_description += " Urgent."
	for child in _words.get_children():
		_words.remove_child(child)
		child.queue_free()
	if has_thought and _expanded:
		var title_size := _header.get_theme_font_size("font_size")
		if TITLE.get_string_size(_header.text, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size).x > _head_rect.size.x - 80:
			_line(_header.text, false, true)
		var description := str(_thought.get("words", ""))
		if not description.is_empty():
			_line(description, false)
		var checklist: Variant = _thought.get("checklist", [])
		if checklist is Array:
			for item in checklist:
				_line("□  " + str(item), true)
		_reading.scroll_vertical = 0
	_layout()
	_wire()
	queue_redraw()

func _line(words: String, check: bool, heading: bool = false) -> void:
	var label := Label.new()
	label.text = words
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_font_override("font", TITLE if check or heading else WORDS)
	label.add_theme_color_override("font_color", INK if check or heading else QUIET)
	label.set_meta("check", check)
	_words.add_child(label)

func _compact() -> bool:
	if _compact_override >= 0:
		return _compact_override == 1
	return OS.has_feature("mobile") or size.y < 560 or (size.x > size.y * 2.1 and size.y < 900)

func _local_safe() -> Rect2:
	if not is_inside_tree():
		return Rect2(Vector2.ZERO, size)
	var view := SAFE.view_bounds(get_viewport())
	var local := get_global_transform_with_canvas().affine_inverse() * view
	var bounds := Rect2(Vector2.ZERO, size)
	var clipped := local.intersection(bounds)
	return clipped if clipped.has_area() else bounds

func _place(control: Control, rect: Rect2, font_size: int = 0) -> void:
	control.position = rect.position
	control.size = rect.size
	if font_size > 0:
		control.add_theme_font_size_override("font_size", font_size)

func _layout() -> void:
	if not _built or size.x < 1 or size.y < 1:
		return
	var small := _compact()
	var safe := _local_safe()
	var width := minf(292.0 if small else 340.0, maxf(100.0, safe.size.x - _inset.x - 12.0))
	var origin := safe.position + _inset
	var head_h := 49.0 if small else 58.0
	var paper_h := minf(182.0 if small else 218.0, maxf(65.0, safe.end.y - origin.y - head_h - 12.0))
	_head_rect = Rect2(origin, Vector2(width, head_h))
	_paper_rect = Rect2(origin + Vector2(7, head_h - 4), Vector2(width - 16, paper_h))
	_card = Rect2(origin, Vector2(width, head_h + (paper_h - 4 if _expanded else 0)))
	_place(_shield, _card)
	var title_size := 18 if small else 22
	var title := str(_thought.get("title", ""))
	while title_size > (15 if small else 17) and TITLE.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size).x > width - 80:
		title_size -= 1
	_place(_header, _head_rect.grow_individual(-4, -2, -5, -2), title_size)
	var footer_h := 33.0 if small else 39.0
	_reading_rect = Rect2(_paper_rect.position + Vector2(12, 10),
		Vector2(_paper_rect.size.x - 24, maxf(18.0, _paper_rect.size.y - footer_h - 19)))
	_place(_reading, _reading_rect)
	_place(_journal, Rect2(_paper_rect.position.x + 8, _paper_rect.end.y - footer_h - 3, _paper_rect.size.x - 16, footer_h), 16 if small else 19)
	_words.add_theme_constant_override("separation", 4 if small else 6)
	for child in _words.get_children():
		if child is Label:
			child.add_theme_font_size_override("font_size", (15 if small else 18) if bool(child.get_meta("check", false)) else (16 if small else 20))
	queue_redraw()

func _wire() -> void:
	if not is_inside_tree():
		return
	if not _expanded:
		# A closed ribbon should not trap Tab or directional focus in the HUD.
		_header.focus_previous = NodePath()
		_header.focus_next = NodePath()
		_header.focus_neighbor_top = NodePath()
		_header.focus_neighbor_bottom = NodePath()
		_header.focus_neighbor_left = NodePath()
		_header.focus_neighbor_right = NodePath()
		return
	var chain: Array[Control] = [_header]
	if _expanded:
		chain.append(_reading)
		chain.append(_journal)
	for i in chain.size():
		var current := chain[i]
		var previous := chain[posmod(i - 1, chain.size())]
		var following := chain[(i + 1) % chain.size()]
		current.focus_previous = current.get_path_to(previous)
		current.focus_next = current.get_path_to(following)
		current.focus_neighbor_top = current.get_path_to(previous)
		current.focus_neighbor_bottom = current.get_path_to(following)
		current.focus_neighbor_left = current.get_path_to(previous)
		current.focus_neighbor_right = current.get_path_to(following)

func _read_input(event: InputEvent) -> void:
	if not _reading.has_focus():
		return
	var step := -1 if event.is_action_pressed(&"ui_up") or event.is_action_pressed(&"ui_page_up") else 0
	if event.is_action_pressed(&"ui_down") or event.is_action_pressed(&"ui_page_down"):
		step = 1
	if step == 0:
		return
	var before := _reading.scroll_vertical
	_reading.scroll_vertical += step * 28
	if before != _reading.scroll_vertical:
		_reading.accept_event()

func _draw() -> void:
	if not _built or not _has_thought() or not _head_rect.has_area():
		return
	var p := _head_rect.position
	var w := _head_rect.size.x
	var h := _head_rect.size.y
	if _expanded:
		_paper(_paper_rect)
	# Folded cloth at the left and the swallowtail on the right.
	var outline := PackedVector2Array([p + Vector2(0, 5), p + Vector2(w - 13, 0),
		p + Vector2(w, 4), p + Vector2(w - 7, h * 0.5), p + Vector2(w, h - 5),
		p + Vector2(w - 13, h), p + Vector2(0, h - 3)])
	var shadow := PackedVector2Array()
	for point in outline:
		shadow.append(point + Vector2(1, 3))
	draw_colored_polygon(shadow, Color(CLOTH_EDGE, 0.45))
	draw_colored_polygon(outline, CLOTH)
	outline.append(outline[0])
	draw_polyline(outline, CLOTH_EDGE, 1.8, true)
	# The fine weave is deliberately quiet beneath the lettering.
	for i in range(6, int(w) - 12, 5):
		var x := float(i)
		draw_line(p + Vector2(x, 8), p + Vector2(x - 3, h - 7), Color(THREAD, 0.105), 0.7, true)
	for y in [5.0, h - 6.0]:
		for i in range(8, int(w) - 13, 7):
			draw_line(p + Vector2(i, y), p + Vector2(i + 3.5, y - 0.5), THREAD, 1.1, true)
	_draw_leaf_pin(p + Vector2(25, h * 0.5))
	var tip := p + Vector2(w - 18, h * 0.5)
	var dy := -1.0 if _expanded else 1.0
	draw_polyline(PackedVector2Array([tip + Vector2(-5, -3 * dy), tip + Vector2(0, 3 * dy), tip + Vector2(5, -3 * dy)]), CREAM, 1.8, true)
	if _header.has_focus() or _header.is_hovered():
		draw_line(p + Vector2(47, h - 10), p + Vector2(w - 29, h - 10), Color(CREAM, 0.78), 1.4, true)
	if _expanded:
		var y := _paper_rect.end.y - (36 if _compact() else 42)
		draw_line(Vector2(_paper_rect.position.x + 12, y), Vector2(_paper_rect.end.x - 12, y + 1), Color(PAPER_EDGE, 0.58), 1.0, true)
		_book_mark(Vector2(_paper_rect.position.x + 22, y + 18))
		if _journal.has_focus() or _journal.is_hovered():
			draw_line(Vector2(_paper_rect.position.x + 36, _paper_rect.end.y - 8), Vector2(_paper_rect.end.x - 13, _paper_rect.end.y - 8), INK, 1.4, true)
		if _reading.has_focus():
			draw_rect(_reading_rect.grow(2), Color(INK, 0.70), false, 1.2, true)
		var bar := _reading.get_v_scroll_bar()
		if bar.max_value > bar.page + 1.0:
			var x := _reading_rect.end.x + 3
			var height := _reading_rect.size.y
			var thumb := clampf(height * bar.page / bar.max_value, 7.0, height)
			var offset := (height - thumb) * bar.value / maxf(1.0, bar.max_value - bar.page)
			draw_line(Vector2(x, _reading_rect.position.y), Vector2(x, _reading_rect.end.y), Color(PAPER_EDGE, 0.45), 1.0, true)
			draw_line(Vector2(x, _reading_rect.position.y + offset), Vector2(x, _reading_rect.position.y + offset + thumb), INK, 2.0, true)

func _paper(rect: Rect2) -> void:
	var p := rect.position
	var s := rect.size
	draw_rect(Rect2(p + Vector2(2, 3), s), Color(CLOTH_EDGE, 0.25), true)
	var edge := PackedVector2Array([p, p + Vector2(s.x, 0), p + Vector2(s.x - 1, s.y - 9),
		p + Vector2(s.x - 10, s.y), p + Vector2(2, s.y - 1)])
	draw_colored_polygon(edge, PAPER)
	# Tiny fibres catch the light across the folded leaf.
	for i in 95:
		var x := 4.0 + fmod(i * 71.37 + 19.1, maxf(1.0, s.x - 9.0))
		var y := 4.0 + fmod(i * 47.19 + 8.7, maxf(1.0, s.y - 9.0))
		draw_line(p + Vector2(x, y), p + Vector2(x + 2.1 + sin(i) * 0.8, y - 0.4), Color(PAPER_EDGE, 0.12), 0.7, true)
	edge.append(edge[0])
	draw_polyline(edge, PAPER_EDGE, 1.1, true)
	draw_line(p + Vector2(s.x - 10, s.y), p + Vector2(s.x - 10, s.y - 9), PAPER_EDGE, 1.0, true)
	draw_line(p + Vector2(s.x - 10, s.y - 9), p + Vector2(s.x - 1, s.y - 9), PAPER_EDGE, 1.0, true)

func _draw_leaf_pin(c: Vector2) -> void:
	draw_circle(c, 16, CLOTH_EDGE, true, -1, true)
	draw_circle(c, 14, Color("a67b58"), true, -1, true)
	draw_circle(c, 12.5, Color("654d3c"), true, -1, true)
	for axis in [Vector2(-6, -6), Vector2(6, -7), Vector2(6, 3)]:
		var start := c + Vector2(0, 4)
		var end: Vector2 = c + axis
		var normal := (end - start).normalized().orthogonal() * 3.1
		var leaf := PackedVector2Array([start, start.lerp(end, 0.45) + normal, end, start.lerp(end, 0.45) - normal])
		draw_colored_polygon(leaf, LEAF)
		draw_line(start, end, GOLD, 0.9, true)
	draw_line(c + Vector2(-4, 9), c + Vector2(2, 0), GOLD, 1.3, true)
	if bool(_thought.get("urgent", false)):
		draw_circle(c + Vector2(11, -10), 4.3, CLOTH_EDGE, true, -1, true)
		draw_circle(c + Vector2(11, -10), 3.1, Color("e89876"), true, -1, true)
		draw_line(c + Vector2(10, -11), c + Vector2(12, -11), CREAM, 1.0, true)

func _book_mark(c: Vector2) -> void:
	draw_polyline(PackedVector2Array([c + Vector2(-8, -5), c + Vector2(0, -3), c + Vector2(8, -5),
		c + Vector2(8, 5), c + Vector2(0, 7), c + Vector2(-8, 5), c + Vector2(-8, -5)]), INK, 1.3, true)
	draw_line(c + Vector2(0, -3), c + Vector2(0, 7), INK, 1.1, true)
