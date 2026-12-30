extends CanvasLayer
## Opening the second leaf reveals the whole set of possible gestures.
## Chibi can still walk, and the garden keeps ticking while we choose.
const TYPE := preload("res://assets/fonts/lora/Lora.ttf")
const INK := Color("4b302b")
const LEAF := Color("2a5549")
const RUST := Color("a64f37")
const PAPER := Color("fff0cc")
const STITCH := Color("cca06a")
const EDGE := Color("915632")
const GOLD := Color("ffd591")
const MINT := Color("c4e1b4")
var glen: Node3D
var paper := Control.new()
var _page := StyleBoxFlat.new()
var _button := StyleBoxFlat.new()
var _tabs: Array[Button] = []
var _boxes: Array[Rect2] = []
var _close := Rect2()
var _zone := ""
var _feet := Vector3.ZERO
var _press := {}
var _hover := -1
var _left := false
var _selected := 0
var _choices := []
var _columns := 1
var _last := Vector2.ZERO
var _rows := 0
var _span := Rect2()
var _begin := 0
var _warm := 0.0

func setup(view: Node3D) -> void:
	glen = view
	layer = 39
	paper.name = "ThingsToTry"
	add_child(paper)
	paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	paper.draw.connect(_draw_list)
	_page.bg_color = PAPER
	_page.set_corner_radius_all(20)
	_page.set_border_width_all(3)
	_page.border_color = EDGE
	_page.shadow_color = Color("30182460")
	_page.shadow_size = 9
	_button.set_corner_radius_all(15)
	hide()

func unfold() -> void:
	if glen.entries.size() < 3 or glen.busy():
		return
	if not visible:
		_feet = glen.route.traversal.local_feet
		_zone = glen.zone
		_hover = -1
		_left = _left_margin()
		_last = Vector2.ZERO
		_warm = .10
		_press.clear()
		show()
	refresh(0)

func _left_margin() -> bool:
	var point: Vector3 = glen.route.traversal.plant_mark
	if glen._target >= 0:
		var bed = glen.beds[glen._target]
		point = bed.position + bed.bloom_point()
	if not point.is_finite():
		return false
	var cam := glen.get_viewport().get_camera_3d()
	var at: Vector3 = glen.to_global(point)
	return cam != null and not cam.is_position_behind(at) and cam.unproject_position(at).x > paper.size.x*.53

func fold() -> void:
	_press.clear()
	_hover = -1
	_zone = ""
	hide()

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		fold()

func _still_here() -> bool:
	return visible and glen._active and not glen.busy() and not glen.opening._is_paused() \
		and not glen.day.away and glen.zone == _zone and glen._free() and glen.entries.size() > 1 \
		and _feet.distance_to(glen.route.traversal.local_feet) < .64

func refresh(delta: float) -> void:
	if not visible:
		return
	if not _still_here():
		fold()
		return
	_warm = maxf(0,_warm-delta)
	# The list can change while a visitor moves from flower to flower.
	# A disappearing action may never transfer its press to the next one.
	if _choices != glen.entries or _last != paper.size or _selected != glen.which:
		_choices = glen.entries.duplicate(true)
		_selected = glen.which
		_layout()
		paper.queue_redraw()

func _layout() -> void:
	_last = paper.size
	# On the smallest supported canvas, keep both action leaves, the
	# narrator's words and the touch stick outside the list.
	var max_rows := maxi(3, floori((_last.y-311.0)/54.0))
	_columns = 1 if _choices.size() <= max_rows else 2
	var count := mini(max_rows*_columns,_choices.size())
	_begin = (_selected / count)*count
	var end := mini(_choices.size(),_begin+count)
	_rows = ceili(float(end-_begin)/_columns)
	var w := minf(268.0,(_last.x*.46-28.0)/_columns)
	var h := 54.0
	var size := Vector2(w*_columns+28,h*_rows+70)
	_span = Rect2(Vector2(36.0 if _left else _last.x-size.x-36, maxf(44.0,(_last.y-size.y-119.0)*.5)),size)
	_close = Rect2(_span.end.x-60,_span.position.y+4,50,49)
	_boxes.clear()
	for i in _choices.size():
		var r := Rect2()
		if i >= _begin and i < end:
			var j := i - _begin
			r = Rect2(_span.position + Vector2(14+w*(j/_rows),53+h*(j%_rows)),Vector2(w,h))
		_boxes.append(r)
	while _tabs.size() < _choices.size()+1:
		var button := Button.new()
		button.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.focus_mode = Control.FOCUS_NONE
		button.flat = true
		button.self_modulate.a = 0.0
		_tabs.append(button)
		paper.add_child(button)
	for i in _tabs.size():
		var tab := _tabs[i]
		var close := i == _choices.size()
		tab.visible = close or i < _boxes.size() and _boxes[i].has_area()
		if tab.visible:
			var r := _close if close else _boxes[i]
			tab.position = r.position
			tab.size = r.size
			tab.accessibility_name = "Close choices" if close else _choices[i].label

func _hit(point: Vector2) -> int:
	if _close.has_point(point):
		return -2
	for i in _boxes.size():
		if _boxes[i].has_point(point):
			return i
	return -1

func _activate(i: int, entry: Dictionary) -> void:
	if not _still_here() or i < 0 or i >= glen.entries.size() or entry != glen.entries[i]:
		return
	# The same central present-time check is used for keyboard and taps.
	glen.which = i
	glen._current = entry
	glen._until = 0.0
	fold()
	glen.card.clear()
	glen._answer(true)

func _step(dir: int) -> void:
	glen.which = posmod(glen.which + dir, glen.entries.size())
	glen._current = glen.entries[glen.which]
	glen._until = 0
	_hover = -1
	refresh(0)

func _input(event: InputEvent) -> void:
	if not visible or event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if not _still_here():
		fold()
		return
	if event is InputEventKey or event is InputEventJoypadButton:
		if not event.pressed or event is InputEventKey and event.echo:
			return
		var dir := 0
		var slot := -1
		if event is InputEventKey:
			var k: int = event.keycode if event.keycode else event.physical_keycode
			if k >= KEY_1 and k <= KEY_9:
				slot = k - KEY_1
			elif k == KEY_TAB:
				dir = -1 if event.shift_pressed else 1
			elif k == KEY_ESCAPE:
				get_viewport().set_input_as_handled()
				fold()
				return
		else:
			if event.button_index == JOY_BUTTON_LEFT_SHOULDER:
				dir = -1
			elif event.button_index == JOY_BUTTON_RIGHT_SHOULDER:
				dir = 1
		if dir:
			get_viewport().set_input_as_handled()
			_step(dir)
		elif slot >= 0 and slot < _boxes.size() and _boxes[slot].has_area():
			get_viewport().set_input_as_handled()
			_activate(slot,_choices[slot])
		return
	if event is InputEventMouseMotion or event is InputEventScreenDrag:
		if event is InputEventScreenDrag and event.index != _press.get("owner",-2):
			return
		var hit := _hit(event.position)
		if hit != _hover:
			_hover = hit
			paper.queue_redraw()
		if not _press.is_empty():
			get_viewport().set_input_as_handled()
		return
	if not event is InputEventScreenTouch and not event is InputEventMouseButton:
		return
	if event is InputEventMouseButton and event.button_index != MOUSE_BUTTON_LEFT:
		if event.pressed and _span.has_point(event.position) and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			get_viewport().set_input_as_handled()
			_step(-1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
		return
	var owner: int = event.index if event is InputEventScreenTouch else -1
	var point: Vector2 = event.position
	var hit := _hit(point)
	if event.pressed and not event.canceled:
		if not _span.has_point(point):
			if glen.card.target_at(point) == &"":
				fold()
			return
		get_viewport().set_input_as_handled()
		if _warm > 0 or not _press.is_empty() or hit == -1:
			return
		_press = {"owner":owner,"at":hit,"entry":_choices[hit] if hit >= 0 else {}}
		_hover = hit
		paper.queue_redraw()
	elif owner == _press.get("owner",-2):
		get_viewport().set_input_as_handled()
		var held := _press
		_press = {}
		_hover = -1
		paper.queue_redraw()
		if event.canceled or hit != held.at:
			return
		if hit == -2:
			fold()
		elif hit >= 0:
			_activate(hit,held.entry)

func _draw_list() -> void:
	if not visible or _boxes.is_empty():
		return
	var c := paper
	c.draw_style_box(_page,_span)
	var start := _span.position
	var title := "I could…"
	var keys: bool = glen.card._mode == &"keys"
	if keys:
		title = "Number keys  ·  Tab"
	elif glen.card._mode == &"pad":
		title = "LB   ·   Choices   ·   RB"
	c.draw_string(TYPE,start+Vector2(24,36),title,HORIZONTAL_ALIGNMENT_LEFT,_span.size.x-78,21,RUST)
	var m := _close.get_center()
	c.draw_circle(m,16,LEAF if _hover != -2 else RUST,true,-1,true)
	c.draw_line(m-Vector2(6,6),m+Vector2(6,6),PAPER,2.5,true)
	c.draw_line(m-Vector2(-6,6),m+Vector2(-6,6),PAPER,2.5,true)
	for i in _choices.size():
		var r := _boxes[i]
		if not r.has_area():
			continue
		var pos := r.position
		var active := i == _selected
		var ink := PAPER if active else INK
		if active or _hover == i:
			_button.bg_color = LEAF if active else Color("efd7a6")
			c.draw_style_box(_button,r.grow(-2))
		elif (i - _begin) % _rows > 0:
			c.draw_dashed_line(pos+Vector2(14,0),pos+Vector2(r.size.x-14,0),STITCH,1,4)
		var at := pos+Vector2(24,27)
		if keys and i < 9:
			c.draw_circle(at,13,GOLD if active else STITCH,false,1.5,true)
			c.draw_string(TYPE,at+Vector2(-12,6),str(i+1),HORIZONTAL_ALIGNMENT_CENTER,24,17,ink)
		else:
			var leaf := GOLD if active else RUST
			c.draw_circle(at+Vector2(-3,2),5,leaf,true,-1,true)
			c.draw_circle(at+Vector2(2,-2),6,leaf,true,-1,true)
			c.draw_line(at-Vector2(6,-7),at+Vector2(5,-5),PAPER if not active else LEAF,1.3,true)
		var label: String = _choices[i].label
		var w := r.size.x-51
		var font_size := 22
		while TYPE.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x > w and font_size > 16:
			font_size -= 1
		while TYPE.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x > w and label.length() > 2:
			label = label.left(-2)+"…"
		c.draw_string(TYPE,pos+Vector2(45,27+font_size*.33),label,HORIZONTAL_ALIGNMENT_LEFT,w,font_size,ink)
