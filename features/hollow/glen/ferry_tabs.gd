extends Control
## The little wooden name slip above the work. The large buttons below
## are the regular route controls. Only turning the slip happens here.
const TYPE := preload("res://assets/fonts/lora/Lora.ttf")
const PALE := Color("ffeec7")
const WOOD := Color("593722")
const EDGE := Color("99573d")
const IVY := Color("597347")
const JUTE := Color("d6a365")
const NONE := -100
var _label := ""
var _number := 0
var _total := 0
var _finger := NONE
var _hit := 0
var _hot := Color("9ca95c")
var _mode := &"keys"
var _span := Rect2()
var _strip := StyleBoxFlat.new()
var _change: Callable

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strip.bg_color = PALE
	_strip.border_color = Color("9f693bfd")
	_strip.set_border_width_all(2)
	_strip.set_corner_radius_all(20)
	_strip.shadow_color = Color("29142c56")
	_strip.shadow_size = 3
	_strip.shadow_offset = Vector2(0,2)
	hide()

func update_slip(title: String, index: int, total: int, tint: Color, mode: StringName, change: Callable) -> void:
	_change = change
	_label = title
	_hot = tint
	_mode = mode
	_number = index
	_total = total
	var width := minf(size.x-20.0,372.0)
	_span = Rect2((size.x-width)*.5,clampf(size.y*.037,9.0,27.0),width,47)
	accessibility_name = "%s   %d of %d" % [title,index+1,total]
	show()
	queue_redraw()

func close() -> void:
	_finger = NONE
	_hit = 0
	_change = Callable()
	hide()

func centre(side: int) -> Vector2:
	return _span.get_center()+Vector2(float(side)*(_span.size.x*.5-26),0)

func _part(p: Vector2) -> int:
	for i in [-1,1]:
		if p.distance_to(centre(i)) < 30:
			return i
	return 0

func _turn(direction: int) -> void:
	if _change.is_valid() and _total > 1:
		_change.call(direction)

func _tap(p: Vector2, id: int, down: bool, cancelled: bool) -> bool:
	if down and not cancelled:
		if _finger == NONE and _part(p) != 0:
			_finger = id
			_hit = _part(p)
			queue_redraw()
			return true
	elif _finger == id:
		_finger = NONE
		var chosen := _hit
		_hit = 0
		if not cancelled and chosen == _part(p):
			_turn(chosen)
		queue_redraw()
		return true
	return false

func _input(event: InputEvent) -> void:
	if not visible or not is_visible_in_tree() or event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	var used := false
	if event is InputEventScreenTouch:
		used = _tap(event.position,event.index,event.pressed,event.canceled)
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			used = _tap(event.position,-1,event.pressed,event.canceled)
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_DOWN,MOUSE_BUTTON_WHEEL_UP]:
			_turn(1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1)
			used = true
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode in [KEY_LEFT,KEY_A,KEY_D,KEY_RIGHT]:
			_turn(1 if event.keycode in [KEY_D,KEY_RIGHT] else -1)
			used = true
	elif event is InputEventJoypadButton and event.pressed:
		if event.button_index in [JOY_BUTTON_DPAD_LEFT,JOY_BUTTON_DPAD_RIGHT,JOY_BUTTON_LEFT_SHOULDER,JOY_BUTTON_RIGHT_SHOULDER]:
			_turn(1 if event.button_index in [JOY_BUTTON_DPAD_RIGHT,JOY_BUTTON_RIGHT_SHOULDER] else -1)
			used = true
	if used:
		get_viewport().set_input_as_handled()

func _draw() -> void:
	if not visible or _label == "":
		return
	draw_style_box(_strip,_span)
	var mid := _span.get_center()
	for i in [-1,1]:
		var p := centre(i)
		draw_circle(p,18.5,EDGE if i == _hit else IVY,true,-1,true)
		var x := Vector2(5.0*float(i),0)
		draw_polyline(PackedVector2Array([p-x*.67-Vector2(0,7),p+x*.65,p-x*.67+Vector2(0,7)]),PALE,2.7,true)
		if _mode != &"touch":
			var key := ("L" if i < 0 else "R") if _mode == &"pad" else ("A" if i < 0 else "D")
			draw_string(TYPE,p-Vector2(i*29+9,-5),key,HORIZONTAL_ALIGNMENT_CENTER,18,14,EDGE)
	var w := _span.size.x-141
	var n := 20
	while TYPE.get_string_size(_label,HORIZONTAL_ALIGNMENT_LEFT,-1,n).x > w and n > 15:
		n -= 1
	var message := _label
	while TYPE.get_string_size(message,HORIZONTAL_ALIGNMENT_LEFT,-1,n).x > w and message.length() > 2:
		message = message.left(message.length()-2)+"…"
	draw_string(TYPE,mid+Vector2(-w*.5,n*.32-3.0),message,HORIZONTAL_ALIGNMENT_CENTER,w,n,WOOD)
	var total := mini(11,_total)
	var spot := clampi(_number-clampi(_number-5,0,maxi(0,_total-total)),0,total-1)
	for i in total:
		var p := mid+Vector2(12.0*(i-(total-1)*.5),14)
		if i == spot:
			draw_circle(p,4,WOOD,true,-1,true)
			draw_circle(p,3,_hot,true,-1,true)
		else:
			draw_circle(p,2,JUTE,true,-1,true)
