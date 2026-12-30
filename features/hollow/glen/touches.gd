extends Control
## Hit areas are projections of the actual body and wing marks. No timing
## window. Guided taps and direct strokes both work on the same sites.
signal touch(index: int)
signal colour(index: int)
const SWATCH := ["ffe3a9","ee6455","f4aa31","f8e453","6aaa77","54c3c5","6472b8","c477ad"]
var mode := ""
var sites: Array = []
var pressed: Dictionary = {}
var done := {}
var ink := 1
var _swatches: Array[Vector2] = []
var _next := 0
var _time := 0.0
var _ready_for_touch := false
var _on_release := false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hide()

func start(kind: String, on_release := false) -> void:
	mode = kind
	_on_release = on_release
	done.clear()
	pressed.clear()
	sites.clear()
	_swatches.clear()
	_time = 0
	_next = 0
	ink = 1
	_ready_for_touch = false
	visible = true

func stop() -> void:
	pressed.clear()
	mode = ""
	hide()

func project(delta: float, camera: Camera3D, points: Array, next: int, marks: Dictionary) -> void:
	_time += delta
	_ready_for_touch = _time >= .38
	_next = next
	done = marks
	sites.clear()
	for p: Vector3 in points:
		sites.append(camera.unproject_position(p))
	_swatches.clear()
	if mode == "paint":
		for i in 8:
			_swatches.append(Vector2(size.x*.5+(i-3.5)*minf(51.0,size.x*.097),minf(size.y*.077,52.0)))
	queue_redraw()

func _draw() -> void:
	if not _ready_for_touch:
		return
	for i in sites.size():
		if done.has(i):
			continue
		var r := (15.0 + 2.5*sin(_time*3.6)) if i == _next else 8.0
		draw_arc(sites[i],r,0,TAU,32,Color("63443188"),4.0,true)
		draw_arc(sites[i],r,0,TAU,32,Color("fff4d7"),2.1,true)
		if i == _next:
			draw_circle(sites[i],3.3,Color(SWATCH[ink]) if mode == "paint" else Color("fff4d7"))
	for i in _swatches.size():
		var point := _swatches[i]
		var radius := minf(16.0,size.x*.036)
		draw_circle(point+Vector2(0,2),radius+2.5,Color("583523bf"),true,-1,true)
		draw_circle(point,radius+1,Color("fff0d2"),true,-1,true)
		draw_circle(point,radius-2,Color(SWATCH[i]),true,-1,true)
		if i == ink:
			draw_arc(point,radius+4.2,0,TAU,42,Color("fff5db"),2.7,true)

func _nearest(p: Vector2, points: Array, r: float) -> int:
	var hit := -1
	var dist := r*r
	for i in points.size():
		var d := p.distance_squared_to(points[i])
		if mode == "tickle" and done.has(i):
			continue
		if d < dist:
			hit = i
			dist = d
	return hit

func _stroke(p: Vector2, id: int, start_here: bool, end_here: bool, cancelled := false) -> bool:
	if _on_release:
		var spot := _nearest(p,sites,40.0)
		if start_here and not cancelled and spot >= 0 and pressed.is_empty():
			pressed[id] = spot
			return true
		if not pressed.has(id):
			return false
		var original: int = pressed[id]
		if end_here or cancelled:
			pressed.erase(id)
			if not cancelled and original >= 0 and original == spot:
				touch.emit(spot)
		elif original != spot:
			pressed[id] = -1
		return true
	if end_here:
		return pressed.erase(id)
	var shade := _nearest(p,_swatches,24.0)
	if start_here and shade >= 0:
		colour.emit(shade)
		return true
	if not start_here and not pressed.has(id):
		return false
	var index := _nearest(p,sites,40.0)
	if index < 0:
		return false
	if pressed.get(id,-1) != index:
		pressed[id] = index
		touch.emit(index)
	return true

func _input(event: InputEvent) -> void:
	if not visible or not _ready_for_touch or event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	var handled := false
	if mode == "paint" and event is InputEventKey and event.pressed and not event.echo:
		if event.keycode >= KEY_1 and event.keycode <= KEY_8:
			colour.emit(event.keycode-KEY_1)
			handled = true
		elif event.keycode in [KEY_LEFT,KEY_RIGHT]:
			colour.emit(posmod(ink + (1 if event.keycode == KEY_RIGHT else -1),8))
			handled = true
	elif mode == "paint" and event is InputEventJoypadButton and event.pressed \
			and event.button_index in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
		colour.emit(posmod(ink + (1 if event.button_index == JOY_BUTTON_RIGHT_SHOULDER else -1),8))
		handled = true
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		handled = _stroke(event.position,-1,event.pressed,not event.pressed,event.canceled)
	elif event is InputEventMouseMotion:
		handled = _stroke(event.position,-1,false,false)
	elif event is InputEventScreenTouch:
		handled = _stroke(event.position,event.index,event.pressed,not event.pressed or event.canceled,event.canceled)
	elif event is InputEventScreenDrag:
		handled = _stroke(event.position,event.index,false,false)
	if handled:
		get_viewport().set_input_as_handled()
