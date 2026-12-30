extends CanvasLayer
## Two leaves at the edge of the clearing. The invitation has no time limit.
## The same shapes are touch targets and shortcuts. No progress meter.

const TYPE := preload("res://assets/fonts/lora/Lora.ttf")
const INK := Color("fff4d8")
const SHADOW := Color("402839")
const BLOSSOM := Color("f6b4a4")
const MINT := Color("b9dec4")

var _paper: Control
var _take: Button
var _back: Button
var _sound: Button
var _phase: StringName
var _over := &""
var _mode := &"keys"
var _shown := 0.0
var _time := 0.0
var _full := false
var _last_size := Vector2.ZERO
var _voice := ""
var _voice_time := 0.0
var _label_time := 0.0
var captions := false
var _notice := ""
var _notice_time := 0.0
var _wash := StyleBoxFlat.new()
var _printed := {}

const LEAF_MARGIN := 76.0
const LEAF_TYPE := 24

# Measure the face we use to print. A final 'm' or 'w' can be wider than
# two letters beside it. Keep the full action and the same hit rectangle.
func _title_face(title: String, width: float) -> Dictionary:
	var known: Dictionary = _printed.get(title, {})
	if known.get("width", -1.0) == width:
		return known
	var usable := maxf(1.0, width - LEAF_MARGIN)
	var points := LEAF_TYPE
	var lines := PackedStringArray([title])
	while points > 19 and _measure(title, points) > usable:
		points -= 1
	if _measure(title, points) > usable:
		var best := _measure(title, points)
		for space in title.length():
			if title[space] != " ":
				continue
			var a := title.left(space)
			var b := title.substr(space + 1)
			var score := maxf(_measure(a, points), _measure(b, points))
			if score < best:
				best = score
				lines = PackedStringArray([a, b])
		while points > 11 and (_measure(lines[0], points) > usable or _measure(lines[-1], points) > usable):
			points -= 1
	var result := {"width":width, "points":points, "lines":lines}
	# Only live page shapes belong here, including any player-named seeds.
	if _printed.size() >= 32:
		_printed.clear()
	_printed[title] = result
	return result

func _measure(words: String, points: int) -> float:
	return ceilf(TYPE.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x)


func _ready() -> void:
	layer = 61
	_wash.set_corner_radius_all(21)
	_paper = Control.new()
	_paper.name = "Invitation"
	add_child(_paper)
	_paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_paper.draw.connect(_paint)
	_take = _target("Accept", "Take the dipper")
	_back = _target("Return", "Maybe later")
	_sound = _target("Captions", "Show sound captions")
	_paper.resized.connect(_layout)
	_layout()
	hide()

func _target(id: String, label: String) -> Button:
	# Pointer input is reconciled with raw touch and controller presses by Adventure.
	var button := Button.new()
	button.name = id
	button.accessibility_name = label
	button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.focus_mode = Control.FOCUS_NONE
	button.flat = true
	button.self_modulate.a = 0.0
	_paper.add_child(button)
	return button

func _layout() -> void:
	if not is_instance_valid(_sound):
		return
	var size := _paper.size
	_last_size = size
	var low := size.y - 93.0
	var width := minf(258.0, (size.x - 68.0) * 0.5)
	var middle := size.x * 0.5
	var placing := _phase == &"placing"
	_take.position = Vector2(middle - width - 9.0, low)
	_take.size = Vector2(width, 66.0)
	_back.position = Vector2(size.x - width - 33.0 if placing else middle + 9.0, low)
	_back.size = Vector2(width, 66.0)
	_sound.position = Vector2(size.x - 77, 18)
	_sound.size = Vector2(53, 48)
	_back.accessibility_name = "Hand back" if placing else "Maybe later"
	_take.visible = _phase == &"offer"
	_back.visible = placing or _take.visible
	_sound.visible = _back.visible

func enter(phase: StringName, mode: StringName) -> void:
	_phase = phase
	_mode = mode
	_over = &""
	_shown = 0.0
	_label_time = 0.0
	_notice_time = 0.0
	_full = false
	_layout()
	visible = phase in [&"offer", &"placing", &"return", &"decline", &"take"]
	_paper.queue_redraw()

func target_at(pos: Vector2) -> StringName:
	if not visible:
		return &""
	if _take.visible and _take.get_global_rect().has_point(pos):
		return &"take"
	if _back.visible and _back.get_global_rect().has_point(pos):
		return &"back"
	if _sound.visible and _sound.get_global_rect().has_point(pos):
		return &"sound"
	return &""

func hover(pos: Vector2) -> void:
	var hit := target_at(pos)
	if hit != _over:
		_over = hit
		_paper.queue_redraw()

func say(text: String) -> void:
	_voice = text
	_voice_time = 2.4

func toggle_captions() -> void:
	captions = not captions
	_sound.accessibility_name = "Hide sound captions" if captions else "Show sound captions"
	_notice = "Sound captions on" if captions else "Sound captions off"
	_notice_time = 1.6
	_paper.queue_redraw()

func advance(delta: float, mode: StringName, satisfied: bool, count: int) -> void:
	if not visible:
		return
	var prior := _time
	_time += delta
	_shown = minf(1.0, _shown + delta * 3.8)
	_voice_time = maxf(0.0, _voice_time - delta)
	_notice_time = maxf(0.0, _notice_time - delta)
	if mode != _mode:
		_mode = mode
		_label_time = 0.0
		_over = &""
	_label_time += delta
	if _phase == &"placing" and satisfied and not _full:
		_full = true
		_notice = "Plenty of dew."
		_notice_time = 3.1
		_label_time = maxf(_label_time, 6.5)
	elif count > 0:
		_label_time = maxf(_label_time, 6.5)
	# The little glint moves at storybook speed even on a fast monitor.
	if int(_time * 24) != int(prior * 24) or _paper.size != _last_size:
		_paper.queue_redraw()

func _paint() -> void:
	if not visible:
		return
	var view := _paper.size
	var placing := _phase == &"placing"
	if _phase == &"offer":
		_leaf(_take.get_global_rect(), "Take the dipper", "E", "A", true, _over == &"take")
	if _back.visible:
		_leaf(_back.get_global_rect(), "Hand back" if placing else "Maybe later",
			"Q", "B", false, _over == &"back")
		_captions_icon(_sound.get_global_rect().get_center())
	var center := view.x * 0.5
	var h := view.y
	if placing and _label_time < 6.5 and _notice_time <= 0.0:
		var hint := "Aim with arrows   ·   E to pour"
		match _mode:
			&"mouse": hint = "Click the silk to leave a drop"
			&"touch": hint = "Touch the silk to leave a drop"
			&"pad": hint = "Aim with the stick   ·   A to pour"
		_note(hint, Vector2(center, h - 129), _shown * (1.0 - smoothstep(5.3, 6.5, _label_time)))
	if _notice_time > 0.0:
		_note(_notice, Vector2(center, h - 129), minf(1.0, _notice_time * 2.0))
	if captions and _voice_time > 0.0:
		_note(_voice, Vector2(center, 60), minf(1.0, _voice_time * 3.0))

func _note(text: String, at: Vector2, strength: float) -> void:
	var width := TYPE.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
	var color := Color(INK, strength)
	var pen := at - Vector2(width * 0.5, 0.0)
	_wash.bg_color = Color(SHADOW, 0.72 * strength)
	_paper.draw_style_box(_wash, Rect2(pen - Vector2(23, 29), Vector2(width + 46, 42)))
	_paper.draw_string_outline(TYPE, pen, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, 5,
		Color(SHADOW, 0.93 * strength))
	_paper.draw_string(TYPE, pen, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, color)

func _leaf(rect: Rect2, title: String, key: String, pad: String, take: bool, hot: bool) -> void:
	var c := rect.get_center() + Vector2.UP * ((3.0 if hot else 0.0) - 7.0 * (1.0 - _shown))
	var a := smoothstep(0.0, 1.0, _shown)
	var ink := Color(INK, a)
	var tint := MINT if take else BLOSSOM
	var body := Color("274943") if take else Color("56384c")
	if hot:
		body = body.lightened(0.13)
	var rim := PackedVector2Array()
	var inset := PackedVector2Array()
	var shade := PackedVector2Array()
	for i in 48:
		var angle := TAU * i / 48
		var x := cos(angle)
		var y := sin(angle)
		var dx := signf(x) * pow(absf(x), 0.59)
		var dy := signf(y) * pow(absf(y), 0.74)
		var tip := dx if take else -dx
		var point := Vector2(rect.size.x * 0.496 * dx,
			(rect.size.y * 0.47) * dy * (1.0 - 0.06 * tip) + 3.0 * tip * absf(tip))
		rim.append(c + point)
		shade.append(c + point + Vector2(0, 4))
		inset.append(c + point * Vector2(0.949, 0.81))
	_paper.draw_colored_polygon(shade, Color(SHADOW, 0.30 * a))
	_paper.draw_colored_polygon(rim, Color(body, 0.95 * a))
	rim.append(rim[0])
	_paper.draw_polyline(rim, Color(tint, 0.82 * a), 1.7, true)
	for index in range(0, 48, 2):
		_paper.draw_line(inset[index], inset[index + 1], Color(tint, 0.34 * a), 1.0, true)
	var keyed := _mode == &"pad" or _mode == &"keys"
	var left := c.x - rect.size.x * 0.5
	if keyed:
		var mark := Vector2(left + 33, c.y)
		_paper.draw_circle(mark, 13, Color(tint, a), false, 1.4, true)
		_paper.draw_string(TYPE, mark + Vector2(-14, 6), pad if _mode == &"pad" else key,
			HORIZONTAL_ALIGNMENT_CENTER, 28, 16, ink)
	else:
		var mark := Vector2(left + 32, c.y)
		if take:
			_paper.draw_circle(mark, 5.5, Color(tint, a), true, -1, true)
			_paper.draw_colored_polygon(PackedVector2Array([mark + Vector2(-5, -2),
				mark + Vector2(0, -11), mark + Vector2(5, -2)]), Color(tint, a))
			_paper.draw_arc(mark + Vector2.DOWN, 10.0, 0.15, PI - 0.15, 12, ink, 1.5, true)
		else:
			_paper.draw_arc(mark, 7.0, -PI * 0.8, PI * 0.57, 20, ink, 2.0, true)
			_paper.draw_line(mark + Vector2(-6, -4), mark + Vector2(-5, -10), ink, 2, true)
			_paper.draw_line(mark + Vector2(-6, -4), mark + Vector2(0, -3), ink, 2, true)
	var face := _title_face(title, rect.size.x)
	var points: int = face.points
	var lines: PackedStringArray = face.lines
	var y := c.y + (TYPE.get_ascent(points) - TYPE.get_descent(points)) * .5
	var separation := points + 2.0
	y -= (lines.size() - 1) * separation * .5
	for line in lines:
		var x := c.x + 16.0 - _measure(line, points) * .5
		_paper.draw_string(TYPE, Vector2(roundf(x), roundf(y)), line, HORIZONTAL_ALIGNMENT_LEFT, -1, points, ink)
		y += separation

func _captions_icon(c: Vector2) -> void:
	var a := _shown * (1.0 if _over == &"sound" or captions else 0.79)
	_paper.draw_circle(c, 20, Color(SHADOW, a * 0.72), true, -1, true)
	_paper.draw_arc(c, 19, 0.0, TAU, 36, Color(MINT if captions else INK, a), 1.1, true)
	_paper.draw_string(TYPE, c + Vector2(-20, 5), "CC", HORIZONTAL_ALIGNMENT_CENTER, 40, 14,
		Color(MINT if captions else INK, a))
