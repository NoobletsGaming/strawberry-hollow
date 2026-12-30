extends CanvasLayer
## A small field label beside the selected physical envelope. The same page
## works with two shoulder buttons, arrow keys, a thumb, or a mouse.
const FONT := preload("res://assets/fonts/lora/Lora.ttf")
const G := preload("res://features/hollow/glen/garden.gd")
const B := G.BOOK
const ART := preload("res://features/hollow/glen/blooms/pressed.gd")
const INK := Color("422c32")
const LEAF := Color("28534a")
const PAPER := Color("fff1cd")
const RUST := Color("91453b")
const GILT := Color("eaba70")
const NATIVES := ["Seedling Meadows","Silken Grove","Rainwater Hollow","Moonlit Woods","Autumn Glade","Frostbound Woods"]
var glen: Node3D
var cabinet: Node3D
var _root := Control.new()
var _slip := Control.new()
var _text := LineEdit.new()
var _sleeve := StyleBoxFlat.new()
var _lines := []
var _at := 0
var _press := {}
var _ease := 0.0
var _last_size := Vector2.ZERO
var _direction := 0
var _swipe := 0.0
var _notice := ""
var _timeout := 0.0
var edit := false
var code := ""
var _boxes := [Rect2(16,17,50,50),Rect2(276,17,50,50),Rect2(65,290,212,42)]

func setup(host: Node3D, prop: Node3D) -> void:
	glen = host
	cabinet = prop
	layer = 41
	add_child(_root)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_slip)
	_slip.size = Vector2(342,350)
	_slip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_slip.draw.connect(_draw_label)
	_slip.add_child(_text)
	_text.position = Vector2(102,74)
	_text.size = Vector2(220,48)
	_text.visible = false
	_text.max_length = 18
	_text.placeholder_text = "A name for this flower"
	_text.accessibility_name = "Flower name"
	_text.add_theme_font_override(&"font",FONT)
	_text.add_theme_font_size_override(&"font_size",21)
	_text.text_submitted.connect(_name)
	_sleeve.bg_color = PAPER
	_sleeve.set_corner_radius_all(22)
	_sleeve.border_color = Color("bc7645")
	_sleeve.set_border_width_all(3)
	_sleeve.shadow_size = 8
	_sleeve.shadow_color = Color("28182368")
	hide()

func browse() -> void:
	_lines = glen.record.state.lines.keys()
	# The source list is finite. Stabilise page order across a JSON reload.
	_lines.sort()
	_at = maxi(0,_lines.find(glen.record.state.selected))
	_ease = 0
	_timeout = 0
	_press.clear()
	_swipe = 0
	_direction = 0
	_page(0)
	_layout()
	cabinet.set_open(true)
	show()

func close() -> void:
	_end_edit()
	_press.clear()
	cabinet.set_open(false)
	hide()

func _layout() -> void:
	var viewport := _root.size
	_last_size = viewport
	var zoom := minf(1.28,minf(viewport.x*.41/342.0,(viewport.y-162.0)/350.0))
	zoom = maxf(.58,zoom)
	_slip.scale = Vector2.ONE*zoom
	_slip.position = Vector2(viewport.x-342*zoom-maxf(12.0,viewport.x*.042),maxf(9.0,(viewport.y-350*zoom-93)*.5))

func _page(step: int) -> void:
	_at = posmod(_at+step,_lines.size())
	code = _lines[_at]
	var neighbours := []
	if _lines.size() > 2:
		neighbours.append(_lines[posmod(_at-1,_lines.size())])
	neighbours.append(code)
	if _lines.size() > 1:
		neighbours.append(_lines[(_at+1)%_lines.size()])
	cabinet.select_line(code)
	cabinet.preview_packets(neighbours)
	_slip.accessibility_name = "%s, %s, %s." % [G.title(glen.record.state,code),B.detail(code,1),B.detail(code,2)]
	_slip.queue_redraw()

func _write() -> void:
	if edit:
		_name(_text.text)
		return
	edit = true
	_text.text = glen.record.state.labels.get(code,"")
	_text.show()
	_text.grab_focus()
	_text.select_all()
	_slip.queue_redraw()

func _name(value: String) -> void:
	if not edit:
		return
	var text := value.strip_edges()
	if text != "" and not G.permitted_name(text):
		return
	if glen._commit("name",-1,{"code":code,"label":text}):
		_notice = glen._brief
		_timeout = 1.65
		_end_edit()

func _end_edit() -> void:
	edit = false
	_text.release_focus()
	_text.hide()
	_slip.queue_redraw()

func _ink(words: String, y: float, size: int, colour := INK, x := 23.0, line_width := 296.0) -> void:
	while size > 13 and FONT.get_string_size(words,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x > line_width:
		size -= 1
	_slip.draw_string(FONT,Vector2(x,y),words,HORIZONTAL_ALIGNMENT_CENTER,line_width,size,colour)

func _draw_label() -> void:
	if code == "":
		return
	var d: Dictionary = glen.record.state
	var ancestry: Dictionary = d.lines[code]
	_slip.draw_style_box(_sleeve,Rect2(0,0,342,350))
	for row in [70,188,277]:
		for i in 35:
			_slip.draw_line(Vector2(29+i*8,row),Vector2(33+i*8,row),Color("b88b63ac"),1.0,true)
	for i in 2:
		var p: Vector2 = _boxes[i].get_center()
		_slip.draw_circle(p,21,LEAF,true,-1,true)
		var delta := 4.0 if i == 0 else -4.0
		_slip.draw_polyline(PackedVector2Array([p+Vector2(delta,-8),p+Vector2(-delta,0),p+Vector2(delta,8)]),PAPER,2.4,true)
	_ink("My seeds  ·  %s / %s" % [_at+1,_lines.size()],49,19,RUST,66,210)
	ART.draw(_slip,Rect2(15,74,85,111),code)
	if not edit:
		_ink(G.title(d,code),108,26,LEAF,99,223)
	_ink(B.detail(code,0)+"  ·  "+B.detail(code,3),140,17,INK,99,223)
	_ink(B.detail(code,1).capitalize()+"  ·  "+B.detail(code,2),167,17,INK,99,223)
	if ancestry.is_empty():
		_ink("From "+NATIVES[B.gene(code,0)],217,17,RUST)
		_ink("A seed I can sow again.",249,17,LEAF)
	else:
		_ink(G.title(d,ancestry.mother)+"   ×   "+G.title(d,ancestry.donor),216,18,RUST)
		_ink("I kept the "+B.TRAITS[ancestry.locus]+" of "+G.title(d,ancestry.donor)+".",243,17)
	if d.shared.has(code):
		_ink("Sent a cutting",267,14,LEAF)
	var r: Rect2 = _boxes[2]
	_slip.draw_rect(r.grow(-3.0),LEAF,true)
	for x in [r.position.x+3,r.end.x-3]:
		_slip.draw_circle(Vector2(x,r.get_center().y),18.0,LEAF,true,-1,true)
	_ink("Keep this name" if edit else "Name a flower",318,18,PAPER)

func step(delta: float) -> void:
	if _last_size != _root.size:
		_layout()
	_ease += delta
	_timeout = maxf(_timeout-delta,0)
	_slip.modulate.a = smoothstep(.20,.45,_ease)
	if _direction != 0 and not edit:
		_swipe -= delta
		if _swipe <= 0:
			_page(_direction)
			_swipe = .26
	if edit:
		glen.card.clear()
	else:
		var note := _notice if _timeout > 0.0 else "Turn the page with the arrows."
		glen.card.ask(delta,&"pick_packet","Take a packet","Close",note)

func _hit(p: Vector2) -> int:
	var local := _slip.get_global_transform().affine_inverse()*p
	for i in 3:
		if (_boxes[i] as Rect2).grow(5.0).has_point(local):
			return i
	return -1

func _tap(p: Vector2, id: int, down: bool, cancel: bool) -> bool:
	var hit := _hit(p)
	if down:
		if hit == -1:
			return false
		_press[id] = hit
		return true
	var held: int = _press.get(id,-1)
	_press.erase(id)
	if held == -1:
		return false
	if held == hit and not cancel:
		if held == 2:
			_write()
		elif not edit:
			_page(-1 if held == 0 else 1)
	return true

func _input(event: InputEvent) -> void:
	if not visible or _ease < .32 or glen.day.away or glen.opening._is_paused() \
			or event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	var handled := false
	if event is InputEventKey and event.pressed and not event.echo:
		if edit:
			if event.keycode == KEY_ESCAPE:
				_end_edit()
				handled = true
		elif event.keycode in [KEY_LEFT,KEY_RIGHT,KEY_A,KEY_D]:
			_page(-1 if event.keycode in [KEY_LEFT,KEY_A] else 1)
			handled = true
		elif event.keycode == KEY_N:
			_write()
			handled = true
	elif event is InputEventJoypadButton and event.pressed:
		if not edit and event.button_index in [JOY_BUTTON_DPAD_LEFT,JOY_BUTTON_DPAD_RIGHT,JOY_BUTTON_LEFT_SHOULDER,JOY_BUTTON_RIGHT_SHOULDER]:
			_page(-1 if event.button_index in [JOY_BUTTON_LEFT_SHOULDER,JOY_BUTTON_DPAD_LEFT] else 1)
			handled = true
		elif event.button_index == JOY_BUTTON_Y:
			_write()
			handled = true
		elif edit and event.button_index == JOY_BUTTON_B:
			_end_edit()
			handled = true
	elif event is InputEventJoypadMotion and event.axis == JOY_AXIS_LEFT_X:
		_direction = signi(roundi(event.axis_value)) if absf(event.axis_value) >= .65 else 0
		if not _direction:
			_swipe = 0.0
	elif event is InputEventScreenTouch:
		handled = _tap(event.position,event.index,event.pressed,event.canceled)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		handled = _tap(event.position,-1,event.pressed,event.canceled)
	if handled:
		get_viewport().set_input_as_handled()
