extends CanvasLayer
## The little paper selector belongs to the cottage preview. The host owns
## confirmation, costs and cancellation. Nothing here changes the garden.

signal choice_changed(perch: String)

const FONT := preload("res://assets/fonts/lora/Lora.ttf")
const INK := Color("422c32")
const LEAF := Color("28534a")
const PAPER := Color("fff1cd")
const RUST := Color("91453b")
const GILT := Color("eaba70")
const CARD := Vector2(280, 176)
const PREVIOUS := Rect2(12, 106, 112, 57)
const NEXT := Rect2(156, 106, 112, 57)
const LABELS := {"left": "Flower side", "right": "Window side", "packed": "Put away"}
const PADS := [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT,
	JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]
const KEYS := [KEY_A, KEY_D, KEY_LEFT, KEY_RIGHT]

## The host supplies a bool-returning gate while a book or pause is open.
## An unassigned callable permits standalone use.
var can_interact: Callable
var selected := ""

var _active := false
var _blocked := false
var _scheme := &"keys"
var _choices := ["left", "right"]
var _down := {}
var _capture := ""
var _direction := 0
var _start := Vector2.ZERO
var _dragged := false
var _hover := 0
var _paper := Control.new()
var _previous := Button.new()
var _next := Button.new()
var _wash := StyleBoxFlat.new()


func _init() -> void:
	name = "BarkWrenPicker"
	layer = 39
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_paper)
	_paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_paper.size = CARD
	_paper.draw.connect(_draw_paper)
	_make_button(_previous, "Previous perch", -1)
	_make_button(_next, "Next perch", 1)
	_wash.bg_color = PAPER
	_wash.border_color = Color("ad7952")
	_wash.set_border_width_all(2)
	_wash.set_corner_radius_all(17)
	_wash.shadow_color = Color("35253060")
	_wash.shadow_size = 7
	_wash.shadow_offset = Vector2(0, 4)
	hide()


func _make_button(button: Button, title: String, direction: int) -> void:
	# Pointer and pad events are reconciled in _route. The actual buttons give
	# assistive technology a way to invoke the same actions.
	button.accessibility_name = title
	button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.focus_mode = Control.FOCUS_NONE
	button.flat = true
	button.self_modulate.a = 0.0
	_paper.add_child(button)
	button.pressed.connect(func(): step(float(direction)))


func _ready() -> void:
	set_process(_active)
	_layout()
	get_viewport().size_changed.connect(_layout)


func _enter_tree() -> void:
	Input.joy_connection_changed.connect(_pad_connection)


func _exit_tree() -> void:
	if Input.joy_connection_changed.is_connected(_pad_connection):
		Input.joy_connection_changed.disconnect(_pad_connection)
	_clear_capture()


## An empty or unknown saved perch means the wren has yet to be made.
func begin(saved: String, scheme := &"keys") -> void:
	_choices = ["left", "right"]
	if saved in LABELS:
		_choices.append("packed")
	selected = saved if saved in _choices else "left"
	_active = true
	set_process(true)
	_scheme = scheme
	_blocked = not _allowed()
	_clear_capture()
	_quarantine()
	if is_inside_tree():
		_layout()
	_refresh()
	visible = not _blocked


func finish() -> void:
	_active = false
	set_process(false)
	_clear_capture()
	_hover = 0
	hide()


## One signed step wraps through the currently available perches.
func step(delta: float) -> void:
	if not _active or not _allowed() or not is_finite(delta) or is_zero_approx(delta):
		return
	var index := _choices.find(selected)
	selected = _choices[posmod(index + (1 if delta > 0.0 else -1), _choices.size())]
	_refresh()
	choice_changed.emit(selected)


func _allowed() -> bool:
	return not can_interact.is_valid() or bool(can_interact.call())


func _process(_delta: float) -> void:
	_sync_gate()


func _sync_gate() -> void:
	if not _active:
		return
	var blocked := not _allowed()
	if blocked != _blocked:
		_blocked = blocked
		visible = not blocked
		_clear_capture()
		_hover = 0
		if not blocked:
			_quarantine()
		_paper.queue_redraw()


func _layout() -> void:
	if not is_inside_tree():
		return
	var area := get_viewport().get_visible_rect().size
	var zoom := minf(1.12, minf(area.x * 0.44 / CARD.x, area.y * 0.49 / CARD.y))
	zoom = maxf(0.1, zoom)
	_paper.scale = Vector2.ONE * zoom
	_paper.position = Vector2(area.x - CARD.x * zoom - maxf(10.0, area.x * 0.025),
		maxf(8.0, area.y * 0.035))
	_previous.position = PREVIOUS.position
	_previous.size = PREVIOUS.size
	_next.position = NEXT.position
	_next.size = NEXT.size
	# A resized target must never inherit a press started at an old location.
	_clear_capture()
	_paper.queue_redraw()


func _refresh() -> void:
	_paper.accessibility_name = "Bark Wren, %s, %d of %d" % [LABELS[selected],
		_choices.find(selected) + 1, _choices.size()]
	_paper.queue_redraw()


func _clear_capture() -> void:
	_capture = ""
	_direction = 0
	_dragged = false


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT,
			NOTIFICATION_APPLICATION_PAUSED]:
		_clear_capture()
		_down.clear()
		_hover = 0
		if is_instance_valid(_paper):
			_paper.queue_redraw()
	elif what in [NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_WM_WINDOW_FOCUS_IN,
			NOTIFICATION_APPLICATION_RESUMED] and _active:
		_quarantine()


func _pad_connection(device: int, connected: bool) -> void:
	if connected:
		return
	for id: String in _down.keys():
		if id.begins_with("pad:%d:" % device):
			_down.erase(id)


## Remember controls already held when entering or leaving a modal. A release
## alone cannot turn a page, including a touch that began outside the paper.
func _quarantine() -> void:
	for key: Key in KEYS:
		if Input.is_key_pressed(key) or Input.is_physical_key_pressed(key):
			_down["key:%d" % key] = true
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_down["mouse"] = true
	for device: int in Input.get_connected_joypads():
		for button: JoyButton in PADS:
			if Input.is_joy_button_pressed(device, button):
				_down["pad:%d:%d" % [device, button]] = true


func _hit(point: Vector2) -> int:
	var local := _paper.get_global_transform().affine_inverse() * point
	if PREVIOUS.has_point(local):
		return -1
	if NEXT.has_point(local):
		return 1
	return 0


func _pointer(id: String, point: Vector2, pressed: bool, canceled: bool) -> bool:
	var hit := _hit(point) if _active and not _blocked else 0
	var was_down := _down.has(id)
	if pressed and not canceled:
		if hit == 0:
			return false
		_down[id] = true
		if _active and not _blocked and not was_down and hit != 0 and _capture.is_empty():
			_capture = id
			_direction = hit
			_start = point
			_dragged = false
			_paper.queue_redraw()
			return true
		return _active and not _blocked and hit != 0
	_down.erase(id)
	if _capture != id:
		return false
	var direction := _direction
	var valid := not canceled and not _dragged and not _moved_far(point) \
		and hit == direction and _active and not _blocked
	_clear_capture()
	_paper.queue_redraw()
	if valid:
		step(float(direction))
	return true


func _moved_far(point: Vector2) -> bool:
	return point.distance_to(_start) > maxf(10.0, 12.0 * _paper.scale.x)


func _motion(id: String, point: Vector2) -> bool:
	if _capture != id:
		return false
	# Once dragged, returning to the original button is still a cancellation.
	if _moved_far(point) or _hit(point) != _direction:
		_dragged = true
		_paper.queue_redraw()
	return true


func _button(id: String, direction: int, pressed: bool, repeat: bool) -> bool:
	var was_down := _down.has(id)
	if pressed:
		_down[id] = true
	else:
		_down.erase(id)
	if not _active or _blocked:
		return false
	if pressed and not was_down and not repeat:
		step(float(direction))
	return true


## Separate routing makes the lifecycle and pointer rules testable without
## sending events to the live game viewport.
func _route(event: InputEvent) -> bool:
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return false
	_sync_gate()
	if event is InputEventKey:
		var key: int = event.keycode if event.keycode != 0 else event.physical_keycode
		var identity: int = event.physical_keycode if event.physical_keycode != 0 else key
		var direction := -1 if key in [KEY_A, KEY_LEFT] else 1 if key in [KEY_D, KEY_RIGHT] else 0
		if direction == 0:
			return false
		# Do not consume editor or operating system shortcuts.
		if event.pressed and (event.ctrl_pressed or event.alt_pressed or event.meta_pressed):
			_down["key:%d" % identity] = true
			return false
		return _button("key:%d" % identity, direction, event.pressed, event.echo)
	if event is InputEventJoypadButton:
		if event.button_index not in PADS:
			return false
		var direction := -1 if event.button_index in [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_LEFT_SHOULDER] else 1
		return _button("pad:%d:%d" % [event.device, event.button_index], direction, event.pressed, false)
	if event is InputEventScreenTouch:
		return _pointer("touch:%d" % event.index, event.position, event.pressed, event.canceled)
	if event is InputEventScreenDrag:
		return _motion("touch:%d" % event.index, event.position)
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		return _pointer("mouse", event.position, event.pressed, event.canceled)
	if event is InputEventMouseMotion:
		if _active and not _blocked:
			var hover := _hit(event.position)
			if hover != _hover:
				_hover = hover
				_paper.queue_redraw()
		return _motion("mouse", event.position)
	return false


func _input(event: InputEvent) -> void:
	if not _active and (_down.is_empty() or event.is_pressed()):
		return
	if _active and not _blocked and event.is_pressed() and event.device != InputEvent.DEVICE_ID_EMULATION:
		var scheme := _scheme
		if event is InputEventKey:
			scheme = &"keys"
		elif event is InputEventJoypadButton:
			scheme = &"pad"
		elif event is InputEventScreenTouch:
			scheme = &"touch"
		elif event is InputEventMouseButton:
			scheme = &"mouse"
		if _scheme != scheme:
			_scheme = scheme
			_paper.queue_redraw()
	if _route(event):
		get_viewport().set_input_as_handled()


func _text(words: String, at: Vector2, width: float, points: int, color: Color) -> void:
	_paper.draw_string(FONT, at, words, HORIZONTAL_ALIGNMENT_LEFT, width, points, color)


func _shape(points: PackedVector2Array, fill: Color, edge: Color, line_width := 1.5) -> void:
	_paper.draw_colored_polygon(points, fill)
	var edge_points := points.duplicate()
	edge_points.append(points[0])
	_paper.draw_polyline(edge_points, edge, line_width, true)


func _wren_ink() -> void:
	# Uneven moss, a forked twig, pale breast and a notched bark wing.
	_shape(PackedVector2Array([Vector2(20,77),Vector2(25,69),Vector2(39,66),Vector2(52,68),
		Vector2(63,67),Vector2(74,74),Vector2(69,79),Vector2(41,82)]), Color("84996b"), LEAF)
	_paper.draw_polyline(PackedVector2Array([Vector2(18,72),Vector2(35,70),Vector2(51,69),Vector2(75,72)]), RUST, 2.0, true)
	_paper.draw_polyline(PackedVector2Array([Vector2(62,70),Vector2(70,64),Vector2(77,63)]), LEAF, 1.5, true)
	_shape(PackedVector2Array([Vector2(29,49),Vector2(20,32),Vector2(21,28),Vector2(33,41),
		Vector2(38,38),Vector2(44,36),Vector2(52,37),Vector2(58,41),Vector2(62,47),
		Vector2(72,50),Vector2(62,53),Vector2(60,60),Vector2(52,66),Vector2(42,66),Vector2(34,61)]),
		Color("ae714c"), INK, 1.7)
	_shape(PackedVector2Array([Vector2(54,48),Vector2(60,51),Vector2(59,58),Vector2(52,64),
		Vector2(45,64),Vector2(48,58)]), Color("f5d59c"), RUST, 1.1)
	_shape(PackedVector2Array([Vector2(35,45),Vector2(44,44),Vector2(51,49),Vector2(49,55),
		Vector2(45,54),Vector2(40,60),Vector2(35,56)]), Color("855238"), INK, 1.2)
	for i in 3:
		var x := 38.0 + i * 3.0
		_paper.draw_line(Vector2(x,50),Vector2(x + 3.5,54),GILT,1.0,true)
	_paper.draw_circle(Vector2(56,44),2.2,INK,true,-1,true)
	_paper.draw_circle(Vector2(56.5,43.5),0.7,PAPER,true,-1,true)
	_paper.draw_polyline(PackedVector2Array([Vector2(41,65),Vector2(41,69),Vector2(37,70)]), INK, 1.4, true)
	_paper.draw_polyline(PackedVector2Array([Vector2(50,65),Vector2(50,69),Vector2(54,70)]), INK, 1.4, true)


func _nav(box: Rect2, direction: int, words: String) -> void:
	var pressed := _direction == direction and not _dragged
	var tint := Color("d9c390") if pressed else Color("ead8aa")
	if _hover == direction and not pressed:
		tint = Color("f1dcab")
	var x := box.position.x
	var y := box.position.y
	var w := box.size.x
	var h := box.size.y
	_shape(PackedVector2Array([Vector2(x+9,y),Vector2(x+w-9,y),Vector2(x+w,y+9),
		Vector2(x+w,y+h-9),Vector2(x+w-9,y+h),Vector2(x+9,y+h),Vector2(x,y+h-9),Vector2(x,y+9)]),
		tint, Color("ad7952"), 1.5)
	var center := Vector2(x + 19 if direction < 0 else x + w - 19, y + h * 0.5)
	_paper.draw_circle(center,11,LEAF,true,-1,true)
	_paper.draw_polyline(PackedVector2Array([center+Vector2(-3*direction,-5),
		center+Vector2(2*direction,0),center+Vector2(-3*direction,5)]), PAPER, 2.0, true)
	_text(words, Vector2(x + (34 if direction < 0 else 8), y + 36), w - 41, 17, INK)


func _draw_paper() -> void:
	_paper.draw_style_box(_wash, Rect2(Vector2.ZERO, CARD))
	_wren_ink()
	_text("Bark Wren", Vector2(90,30), 174, 16, RUST)
	if selected in LABELS:
		_text(LABELS[selected], Vector2(90,61), 180, 23, LEAF)
	var guide := "A / D or arrow keys" if _scheme == &"keys" else "Choose a place"
	if _scheme == &"pad":
		guide = "D-pad or shoulders"
	_text(guide, Vector2(90,83), 180, 14, INK)
	_paper.draw_dashed_line(Vector2(15,95),Vector2(265,95),Color("ad79528c"),1.3,4.0)
	_nav(PREVIOUS,-1,"Previous")
	_nav(NEXT,1,"Next")
	for i in _choices.size():
		var p := Vector2(140, 134 + (i - (_choices.size()-1)*0.5) * 11)
		_paper.draw_circle(p,3.5,LEAF if _choices[i] == selected else Color("bd9d6d"),true,-1,true)
