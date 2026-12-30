extends Control
## Two illustrated leaves of Chibi's journal. This control only presents the
## supplied snapshot. It never queries the world for a friend's position.

signal track(id: StringName)

const SHEET := preload("res://features/hollow/book/atlas/sheet.gd")
const SURVEY := preload("res://features/hollow/book/atlas/projection.gd")
const TITLE_FONT: Font = preload("res://ui/menu/berry_journal_font.tres")
const WORD_FONT: Font = preload("res://assets/fonts/lora/Lora.ttf")
const INK := Color("593945")
const QUIET := Color("795747")
const LINE := Color("a57557")
const GOLD := Color("b28b4c")

class PenButton extends Button:
	var active := false
	func _init() -> void:
		focus_mode = Control.FOCUS_ALL
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		for state in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
			var clear := StyleBoxEmpty.new()
			clear.content_margin_left = 4.
			clear.content_margin_right = 4.
			clear.content_margin_top = 1.
			clear.content_margin_bottom = 1.
			add_theme_stylebox_override(state, clear)
		for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			add_theme_color_override(state, Color("593945"))
		add_theme_color_override("font_disabled_color", Color("947b69"))
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)
		focus_entered.connect(queue_redraw)
		focus_exited.connect(queue_redraw)
	func _draw() -> void:
		var ink := Color("593945")
		var pale := Color("a57557")
		var w := size.x
		var h := size.y
		if active or has_focus() or is_hovered():
			draw_colored_polygon(PackedVector2Array([Vector2(2, h - 5), Vector2(4, 5), Vector2(w - 4, 4), Vector2(w - 2, h - 5)]), Color("d6b27b", .23))
		draw_polyline(PackedVector2Array([Vector2(3, h - 5), Vector2(w * .48, h - 3), Vector2(w - 3, h - 5)]), ink if active or has_focus() else pale, 1.7 if active or has_focus() else 1., true)
		if has_focus():
			for x in [3., w - 3.]:
				var d := 6. if x < w * .5 else -6.
				draw_line(Vector2(x, 5), Vector2(x + d, 5), ink, 1.5, true)
				draw_line(Vector2(x, 5), Vector2(x, 11), ink, 1.5, true)

var _model: Dictionary = {}
var _zone := "town"
var _selected_id := ""
var _sheet: SHEET
var _title: Label
var _sub: Label
var _place_title: Label
var _stage: Label
var _reading: ScrollContainer
var _words: Label
var _town: PenButton
var _hollow: PenButton
var _plus: PenButton
var _minus: PenButton
var _fit: PenButton
var _home: PenButton
var _pan: PenButton
var _track: PenButton
var _outer_tab: Button
var _outer_next: Button
var _outer_resume: Button
var _built := false
var _frame_key := ""
var _frame_player := Vector3.INF

func _init() -> void:
	name = "IllustratedSurvey"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	_title = _label("MapHeading", TITLE_FONT, INK)
	_title.text = "Chibi's map"
	_sub = _label("MapInstructions", WORD_FONT, QUIET)
	_sub.text = "Drawn as I explore"
	_town = _button("Town", _switch.bind("town"))
	_hollow = _button("Hollow", _switch.bind("hollow"))
	_sheet = SHEET.new()
	_sheet.name = "SurveySheet"
	add_child(_sheet)
	_sheet.selected.connect(_choose)
	_sheet.pan_changed.connect(_pan_changed)
	_place_title = _label("PlaceName", TITLE_FONT, INK)
	_place_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_place_title.max_lines_visible = 2
	_place_title.add_theme_constant_override("line_spacing",0)
	_place_title.clip_text = true
	_place_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_stage = _label("PlaceStage", WORD_FONT, QUIET)
	_reading = ScrollContainer.new()
	_reading.name = "PlaceNotes"
	_reading.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_reading.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_reading.focus_mode = Control.FOCUS_ALL
	_reading.accessibility_name = "Map notes"
	add_child(_reading)
	_words = Label.new()
	_words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_words.add_theme_font_override("font", WORD_FONT)
	_words.add_theme_color_override("font_color", QUIET)
	_reading.add_child(_words)
	_reading.focus_entered.connect(queue_redraw)
	_reading.focus_exited.connect(queue_redraw)
	_minus = _button("−", _sheet.zoom_by.bind(1. / 1.35))
	_minus.accessibility_name = "Zoom out"
	_plus = _button("+", _sheet.zoom_by.bind(1.35))
	_plus.accessibility_name = "Zoom in"
	_fit = _button("Whole sheet", _sheet.whole)
	_home = _button("My place", _go_home)
	_pan = _button("Pan", _sheet.toggle_pan)
	_pan.tooltip_text = "Select Pan, then use the directional controls."
	_track = _button("Track thought", _request_track)
	_built = true
	resized.connect(_layout)
	_refresh()

func _label(node_name: String, font: Font, color: Color) -> Label:
	var label := Label.new()
	label.name = node_name
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", font)
	label.add_theme_color_override("font_color", color)
	add_child(label)
	return label

func _button(words: String, action: Callable) -> PenButton:
	var button := PenButton.new()
	button.text = words
	button.add_theme_font_override("font", TITLE_FONT)
	button.pressed.connect(action)
	add_child(button)
	return button

## The supplied points use +X east and -Z north in the named survey.
## Optional bounds are Rect2 values keyed by zone.
func present(model: Dictionary) -> void:
	if model == _model: return
	var previous := str(_model.get("zone", ""))
	var previous_track := str(_model.get("tracked", ""))
	_model = model.duplicate(true)
	var current := str(_model.get("zone", "town"))
	if current not in ["town", "hollow"]: current = "town"
	# A refresh must keep the leaf the reader opened by hand. Follow the
	# player only when the actual survey changes.
	if previous != current:
		_zone = current
		_selected_id = ""
	elif previous_track != str(_model.get("tracked", "")):
		_selected_id = ""
	_sync()

func _player() -> Vector3:
	var value: Variant = _model.get("player", Vector3.INF)
	return value if value is Vector3 else Vector3.INF

func _marks() -> Array:
	var result := []
	var raw: Variant = _model.get("marks", [])
	if not raw is Array: return result
	for mark in raw:
		if not mark is Dictionary or str(mark.get("zone", "")) not in ["town", "hollow"]: continue
		var p: Variant = mark.get("point")
		if p is Vector3 and p.is_finite() and str(mark.get("stage", "")) in ["outline", "visited", "rumour", "last_seen", "search"]:
			result.append(mark)
	return result

func _selected() -> Dictionary:
	for mark: Dictionary in _marks():
		if str(mark.get("kind", "")) != "path" and str(mark.get("id", "")) == _selected_id and str(mark.get("zone", "")) == _zone:
			return mark
	return {}

func _available(zone: String) -> bool:
	if str(_model.get("zone", "town")) == zone: return true
	for mark: Dictionary in _marks():
		if str(mark.zone) == zone: return true
	return false

func _sync() -> void:
	if not _built: return
	var raw: Variant = _model.get("bounds", {})
	var bounds: Dictionary = raw if raw is Dictionary else {}
	var facing: Variant = _model.get("facing", Vector3.FORWARD)
	_sheet.present(_zone, _marks(), _player(), facing if facing is Vector3 else Vector3.FORWARD, bounds, str(_model.get("zone", "town")))
	if _selected().is_empty():
		_selected_id = ""
		var origin: Vector2 = _sheet._view().center
		if _player().is_finite() and _zone == str(_model.get("zone", "town")):
			origin = SURVEY.xz(_player())
		var tracked := str(_model.get("tracked", ""))
		var best := INF
		for mark: Dictionary in _marks():
			if str(mark.zone) != _zone or str(mark.get("kind", "")) == "path": continue
			var distance := SURVEY.xz(mark.point).distance_squared_to(origin)
			if not tracked.is_empty() and str(mark.get("track", "")) == tracked:
				distance -= 1000000000.
				if str(mark.get("stage", "")) == "search": distance -= 1000000000.
			if distance < best:
				best = distance
				_selected_id = str(mark.get("id", ""))
	_sheet.select_id(_selected_id)
	_frame_if_needed()
	_refresh()

## Leave a manually moved page alone until the survey or tracked thought changes.
func _frame_if_needed() -> void:
	if not _built or _sheet.size.x <= 1. or _sheet.size.y <= 1.: return
	var player := _player() if _zone == str(_model.get("zone", "town")) else Vector3.INF
	var key := _zone + "/" + str(_model.get("tracked", ""))
	var moved := player.is_finite() and _frame_player.is_finite() and player.distance_to(_frame_player) > (7. if _zone == "town" else 2.5)
	if key == _frame_key and not moved: return
	var mark := _selected()
	var a := SURVEY.xz(player) if player.is_finite() else Vector2.ZERO
	var b := SURVEY.xz(mark.point) if not mark.is_empty() else a
	if not player.is_finite(): a = b
	_sheet.frame_points(a, b)
	_frame_key = key
	_frame_player = player

func _switch(zone: String) -> void:
	if zone == _zone or not _available(zone): return
	_zone = zone
	_selected_id = ""
	_sheet.panning = false
	_sync()

func _choose(id: String) -> void:
	_selected_id = id
	_sheet.select_id(id)
	_refresh()

func _go_home() -> void:
	if not _player().is_finite(): return
	var point := SURVEY.xz(_player())
	_sheet.frame_points(point, point)
	_refresh()

func _pan_changed() -> void:
	_refresh()

func _request_track() -> void:
	var id := StringName(str(_selected().get("track", "")))
	if id != &"" and str(id) != str(_model.get("tracked", "")): track.emit(id)

func _refresh() -> void:
	if not _built: return
	var mark := _selected()
	var old := _place_title.text
	_place_title.text = str(mark.get("title", "An unwritten page"))
	_place_title.accessibility_name = _place_title.text
	if size.x > 1.: _note_layout(size.x < 1000.)
	_stage.text = {
		"outline": "Seen from afar", "visited": "Explored", "rumour": "Heard about",
		"last_seen": "Last seen", "search": "Search area"
	}.get(str(mark.get("stage", "")), "Choose a drawing")
	_words.text = str(mark.get("words", "The rest of the page will fill as I explore."))
	if old != _place_title.text: _reading.scroll_vertical = 0
	var id := str(mark.get("track", ""))
	var tracking := not id.is_empty() and id == str(_model.get("tracked", ""))
	_track.visible = not id.is_empty()
	_track.disabled = tracking
	_track.text = "Tracking" if tracking else "Track thought"
	_town.active = _zone == "town"
	_hollow.active = _zone == "hollow"
	_town.disabled = not _available("town")
	_hollow.disabled = not _available("hollow")
	_home.disabled = _zone != str(_model.get("zone", "town")) or not _player().is_finite()
	_pan.active = _sheet.panning
	_sub.text = "Drag or pinch to explore" if not _sheet.panning else "Use directions to move the map"
	_rewire()
	queue_redraw()

func _place(control: Control, rect: Rect2, font_size: int = 0) -> void:
	control.position = rect.position
	control.size = rect.size
	if font_size > 0: control.add_theme_font_size_override("font_size", font_size)

# Names on a single line use the large type. A longer thought gets a
# second line of its own, with the ruled line and text flowing below it.
func _note_layout(small:bool) -> void:
	var x := 578. if small else 849.
	var y := 126. if small else 273.
	var w := 221. if small else 234.
	var font_size := 21 if small else 28
	var word := _place_title.text
	while font_size > (17 if small else 21) and TITLE_FONT.get_string_size(word,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x > w - 4:
		font_size -= 1
	var wrap := TITLE_FONT.get_string_size(word,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x > w-4.
	if wrap:
		font_size = 18 if small else 22
		while font_size > (15 if small else 18) and TITLE_FONT.get_multiline_string_size(
				word,HORIZONTAL_ALIGNMENT_LEFT,w-4.,font_size).y > TITLE_FONT.get_height(font_size)*2.+3.:
			font_size-=1
	var h := ceilf(TITLE_FONT.get_height(font_size))*2.+7. if wrap else (29. if small else 39.)
	_place(_place_title, Rect2(x, y, w, h), font_size)
	_place(_stage, Rect2(x, y+h+4, w, 22 if small else 25), 14 if small else 17)
	var start := y+h+(28. if small else 38.)
	var bottom := 274. if small else 504.
	_place(_reading, Rect2(x, start, w, bottom-start-6))
	_words.add_theme_font_size_override("font_size", 15 if small else 20)
	_place(_track, Rect2(x, bottom, w, 34 if small else 39), 16 if small else 21)

func _layout() -> void:
	if not _built or size.x < 1.: return
	var small := size.x < 1000.
	_place(_title, Rect2(138, 68, 292, 37) if small else Rect2(177, 198, 395, 54), 29 if small else 43)
	_place(_sub, Rect2(140, 104, 340, 22) if small else Rect2(462, 248, 263, 23), 14 if small else 17)
	_place(_town, Rect2(504, 69, 108, 35) if small else Rect2(593, 207, 112, 39), 18 if small else 23)
	_place(_hollow, Rect2(615, 69, 126, 35) if small else Rect2(708, 207, 140, 39), 18 if small else 23)
	_place(_sheet, Rect2(139, 130, 425, 178) if small else Rect2(180, 273, 648, 271))
	_note_layout(small)
	var bx := 139. if small else 180.
	var widths := [38., 38., 111., 91., 98.] if small else [47., 47., 147., 125., 121.]
	for pair in [[_minus, widths[0]], [_plus, widths[1]], [_fit, widths[2]], [_home, widths[3]], [_pan, widths[4]]]:
		var button: Control = pair[0]
		var bw: float = pair[1]
		_place(button, Rect2(bx, 315 if small else 550, bw, 38 if small else 41), 16 if small else 21)
		bx += bw + (4. if small else 7.)
	_rewire()
	_frame_if_needed()
	queue_redraw()

func wire_bookmarks(active: Button, next: Button, resume: Button) -> void:
	_outer_tab = active
	_outer_next = next
	_outer_resume = resume
	_rewire()

func _rewire() -> void:
	if not _built or not is_inside_tree() or not is_instance_valid(_outer_tab) or not is_instance_valid(_outer_next) or not is_instance_valid(_outer_resume): return
	var controls: Array[Control] = []
	if not _town.disabled: controls.append(_town)
	if not _hollow.disabled: controls.append(_hollow)
	controls.append_array([_sheet, _minus, _plus, _fit])
	if not _home.disabled: controls.append(_home)
	controls.append_array([_pan, _reading])
	if _track.visible and not _track.disabled: controls.append(_track)
	_outer_tab.focus_neighbor_bottom = _outer_tab.get_path_to(controls[0])
	_outer_tab.focus_next = _outer_tab.get_path_to(controls[0])
	_outer_next.focus_previous = _outer_next.get_path_to(controls[-1])
	_outer_resume.focus_neighbor_top = _outer_resume.get_path_to(controls[-1])
	for i in controls.size():
		var c := controls[i]
		var before: Control = _outer_tab if i == 0 else controls[i - 1]
		var after: Control = _outer_next if i == controls.size() - 1 else controls[i + 1]
		c.focus_previous = c.get_path_to(before)
		c.focus_next = c.get_path_to(after)
		c.focus_neighbor_top = c.get_path_to(before)
		c.focus_neighbor_left = c.get_path_to(before)
		c.focus_neighbor_bottom = c.get_path_to(after)
		c.focus_neighbor_right = c.get_path_to(after)

func _draw() -> void:
	if not _built or size.x < 1.: return
	var small := size.x < 1000.
	var x := 578. if small else 849.
	var y := _place_title.position.y + _place_title.size.y + 1.
	var w := 220. if small else 234.
	draw_polyline(PackedVector2Array([Vector2(x, y), Vector2(x + w * .5, y + 1), Vector2(x + w, y - 1)]), Color(LINE, .7), 1.2, true)
	draw_circle(Vector2(x + w - 1, y - 1), 2., Color(GOLD, .9), true, -1, true)
	draw_rect(Rect2(_sheet.position - Vector2(2, 2), _sheet.size + Vector2(4, 4)), Color(LINE, .8), false, 1.3, true)
	if _sheet.has_focus(): draw_rect(Rect2(_sheet.position, _sheet.size).grow(4), Color(INK, .7), false, 1.2, true)
	if _reading.has_focus(): draw_rect(Rect2(_reading.position, _reading.size).grow(2), Color(INK, .7), false, 1.2, true)
