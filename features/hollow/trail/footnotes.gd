extends CanvasLayer
## Short, contextual control reminders. They withdraw once Chibi has done
## something, and wait for another attempt before appearing again.

const TYPE := preload("res://assets/fonts/lora/Lora.ttf")
const PAPER := Color("fff6db")
const WOOD := Color("30222c")
var _root: Control
var _adventure: Node
var _wash := StyleBoxFlat.new()
var _mode := &"keys"
var _hint := ""
var _shown := 0.0
var _text := ""
var _time := 0.0
var _retry_time := 0.0
var _climb := 0.0
var _beam := 0.0
var _water := 0.0

func setup(adventure: Node) -> void:
	_adventure = adventure
	layer = 31
	_mode = adventure._mode
	_wash.set_corner_radius_all(23)
	_root = Control.new()
	_root.name = "FieldNotes"
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.draw.connect(_paint)

func _input(event: InputEvent) -> void:
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.38):
		_mode = &"pad"
	elif event is InputEventScreenTouch or event is InputEventScreenDrag:
		_mode = &"touch"
	elif event is InputEventKey or event is InputEventMouseButton:
		_mode = &"keys"

func caption(label: String) -> void:
	_text = label
	_time = 1.78

func retry(_kind: StringName) -> void:
	_retry_time = 6.0
	_water = 0.0

func advance(delta: float, trail: Node) -> void:
	_time = maxf(0.0, _time - delta)
	_retry_time = maxf(0.0, _retry_time - delta)
	var hint := ""
	if trail.phase == &"trail":
		hint = _help(delta, trail)
	if hint != _hint:
		_hint = hint
		_shown = 0.0
		_root.accessibility_name = hint
		_root.queue_redraw()
	_shown += delta
	if _shown < 0.35 or _time > 0.0 or (_time <= 0.0 and _time + delta > 0.0 and not _text.is_empty()):
		_root.queue_redraw()
	if _time <= 0.0:
		_text = ""

func _help(delta: float, trail: Node) -> String:
	var path = trail.traversal
	var d: float = path.distance_along
	var high: float = path.local_feet.y
	var jump := "A" if _mode == &"pad" else "Jump" if _mode == &"touch" else "Space"
	var grip := "LB" if _mode == &"pad" else "Grip" if _mode == &"touch" else "Left Shift"
	if _retry_time > 0.0 and high < 1.4:
		if _mode == &"touch":
			return "Follow the moss up the right bank"
		var retry_key := "View" if _mode == &"pad" else "R"
		return "Climb the bank   ·   " + retry_key + " to try again"
	if d > 0.6 and d < 6.91 and path.grounded and high < 1.7:
		_climb += delta
		if _climb < 4.0 or fposmod(_climb, 10.0) < 3.0:
			return "Move into the ledge and press " + jump
	if d >= 7.25 and d <= 11.2 and high >= 2.10 and not path.has_balanced:
		_beam += delta
		if _beam < 3.6:
			return "Walk straight along the branch"
	if d >= 15.45 and d < 26.7 and high > 1.43:
		if path.stations.has_active_station() and not path.stations.has_balance_footing():
			return "Press " + jump + " as you swing up"
		if d <= 19.10 and path.grounded:
			_water += delta
			if path.stations.grip_armed:
				return jump + " at the golden leaves"
			if _water < 8.0 or fposmod(_water, 12.0) < 4.0:
				return "Tap " + grip + "   ·   " + jump + " at the edge"
	return ""

func _paint() -> void:
	var centre := _root.size.x * 0.5
	if not _hint.is_empty():
		var y := _root.size.y - (125.0 if _mode == &"touch" else 69.0)
		var minimum := 0.72 if _retry_time > 0.0 else 0.12
		_note(_hint, Vector2(centre, y), lerpf(minimum, 1.0, smoothstep(0.0, 0.19, _shown)))
	if _time > 0.0 and _adventure._saved_cc:
		_note(_text, Vector2(centre, 66.0), smoothstep(0.0, 0.26, _time))

func _note(label: String, at: Vector2, opacity: float) -> void:
	var max_width := _root.size.x * (0.56 if _mode == &"touch" else 0.83)
	var desired := TYPE.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
	var pixels := clampi(floori(26.0 * max_width / maxf(1.0, desired)), 17, 26)
	var width := TYPE.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x
	var pen := at - Vector2(width * 0.5, 0)
	_wash.bg_color = Color(WOOD, 0.76 * opacity)
	_root.draw_style_box(_wash, Rect2(pen - Vector2(24, pixels + 6), Vector2(width + 48, pixels + 22)))
	_root.draw_string_outline(TYPE, pen, label, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, 4, Color(WOOD, opacity))
	_root.draw_string(TYPE, pen, label, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, Color(PAPER, opacity))
