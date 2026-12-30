extends CanvasLayer
## Pencil, paper and a furnished preview in the clearing. Edits stay local
## until a separate confirmation. No extra viewport or duplicate world.
const G := preload("res://features/hollow/glen/garden.gd")
const GLYPH := preload("res://features/hollow/glen/blooms/pressed.gd")
const BOOK := preload("res://features/hollow/glen/packets.gd")
const FONT := BOOK.FONT
const BARK := BOOK.INK
const PINE := BOOK.LEAF
const BERRY := BOOK.RUST
const GOLD := BOOK.GILT
const ROWS := ["Plan","Roof","Window","Bedding","Door","Dye"]
const PRES := ["Leaf cottage","Bluebell loft","Mossy nook"]
const ROOFS := ["Folded leaf","Bell petals","Moss tuft"]
const ANGLE := ["Left","A little left","Straight","A little right","Right"]
const LOFT := ["Light","Soft","Snug"]
const CARD := Vector2(372,394)
const TOP := 73.0
const SPACE := 48.0
var page := Control.new()
var _paper := StyleBoxFlat.new()
var _press := {}
var _host: Node
var _site := 0
var _now := 0.0
var _size := Vector2.ZERO
var _lines := []
var _choices := []
var row := 0
var plan := {}
var _tip := ""

func setup(host: Node) -> void:
	_host = host
	layer = 41
	name = "LittlePlans"
	add_child(page)
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.size = CARD
	page.draw.connect(_draw_plan)
	_paper.bg_color = Color("fff2d2")
	_paper.set_corner_radius_all(19)
	_paper.set_border_width_all(2)
	_paper.border_color = Color("b67c50")
	_paper.shadow_color = Color("35253070")
	_paper.shadow_size = 8
	_paper.shadow_offset = Vector2(0,4)
	hide()

func _preset(i: int) -> Dictionary:
	return {"roof":i,"moss":[1,0,2][i],"window":i != 2,
		"turn":[0,-1,1][i],"line":_host.record.state.selected}

func begin(site: int) -> void:
	_site = site
	_now = 0
	_press.clear()
	row = 0
	var d: Dictionary = _host.record.state
	_lines = d.lines.keys()
	_lines.sort()
	plan = G.MAKE.choice(d) if d.house.site >= 0 else _preset(0)
	_layout()
	_preview()
	show()

func finish() -> void:
	_press.clear()
	hide()

func _layout() -> void:
	_size = get_viewport().get_visible_rect().size
	var scale := minf(1.3,minf((_size.x*.435)/CARD.x,(_size.y-145)/CARD.y))
	page.scale = Vector2.ONE*maxf(.58,scale)
	page.position = Vector2(_size.x-CARD.x*page.scale.x-maxf(_size.x*.032,12),maxf(9,(_size.y-CARD.y*page.scale.y-139)*.48))

func step(delta: float) -> void:
	if _size != get_viewport().get_visible_rect().size:
		_layout()
	_now += delta
	page.modulate.a = smoothstep(.10,.36,_now)
	_host.card.ask(delta,&"glen_plan","Keep this plan","Step back",_tip)

func _preview() -> void:
	_host.cottage.preview(_site,plan,row)
	var chosen := "My own"
	for i in 3:
		if plan == _preset(i):
			chosen = PRES[i]
	_choices = [chosen,ROOFS[plan.roof],"Open" if plan.window else "Shuttered",LOFT[plan.moss],ANGLE[plan.turn+2],G.title(_host.record.state,plan.line)]
	_tip = ["I can change any part of this plan.","Which one would she like best in the rain?",
		"Will she want a view, or a quiet place to sleep?","How much moss should I tuck in?",
		"Where would the morning sun fall?","I could match the trim to one of my flowers."][row]
	page.accessibility_name = "%s, %s. %s" % [ROWS[row],_choices[row],_tip]
	page.queue_redraw()

func shift(index: int, amount: int) -> void:
	row = posmod(index,ROWS.size())
	if amount != 0:
		match row:
			0:
				var which := PRES.find(_choices[0])
				if which == -1:
					which = -1 if amount > 0 else 0
				plan = _preset(posmod(which+amount,3))
			1:
				plan.roof = posmod(plan.roof+amount,3)
			2:
				plan.window = not plan.window
			3:
				plan.moss = posmod(plan.moss+amount,3)
			4:
				plan.turn = posmod(plan.turn+2+amount,5)-2
			5:
				plan.line = _lines[posmod(_lines.find(plan.line)+amount,_lines.size())]
	_preview()

func _label(text: String, where: Vector2, width: float, height: int, ink: Color, align := HORIZONTAL_ALIGNMENT_CENTER) -> void:
	var size := height
	while size > 14 and FONT.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x > width:
		size -= 1
	page.draw_string(FONT,where,text,align,width,size,ink)

func _twig(x: float, flipped: bool) -> void:
	var origin := Vector2(x,38)
	var side := -1.0 if flipped else 1.0
	var twig := PackedVector2Array()
	for i in 14:
		var t := i/13.0
		var center := origin+Vector2(33*t*side,10*sin(t*PI)-4*t)
		twig.append(center)
		if i in [3,6,9,12]:
			var leaf := Vector2(4.5*side,-9.5 if i % 2 else 8.6)
			page.draw_colored_polygon(PackedVector2Array([center,center+Vector2(-1.1*side,leaf.y*.67),center+leaf,center+Vector2(6.75*side,leaf.y*.32)]),Color("799360"))
	page.draw_polyline(twig,PINE,1.65,true)
	for sign_x: float in [0.0,4.0]:
		page.draw_circle(origin+Vector2(sign_x*side,-1-sign_x),3.8,BERRY,true,-1,true)

func _draw_plan() -> void:
	if _choices.is_empty():
		return
	page.draw_style_box(_paper,Rect2(Vector2.ZERO,CARD))
	_label("A little home",Vector2(60,46),252,30,PINE)
	_twig(27,false)
	_twig(345,true)
	page.draw_dashed_line(Vector2(24,62),Vector2(348,62),Color("ba865d93"),1.6,5.0)
	for i in ROWS.size():
		var pos := Vector2(16,TOP + SPACE*i + SPACE*.5)
		var hue := PINE if row == i else BARK
		if row == i:
			page.draw_rect(Rect2(30,pos.y-21,312,42),Color("ebd9ac"))
			for x in [30,342]:
				page.draw_circle(Vector2(x,pos.y),21,Color("ebd9ac"),true,-1,true)
		_label(ROWS[i],pos+Vector2(10,6),92,18,hue,HORIZONTAL_ALIGNMENT_LEFT)
		_label(_choices[i],pos+Vector2(134,7),154,20,BERRY)
		for j in 2:
			var x := 128.0+199.0*j
			var a := Vector2(x,pos.y)
			var offset := -3.0 if j == 0 else 3.0
			page.draw_circle(a,15.0,PINE if row == i else Color("d7c290"),true,-1,true)
			page.draw_polyline(PackedVector2Array([a+Vector2(-offset,-6.5),a+Vector2(offset,0),a+Vector2(-offset,6.5)]),BOOK.PAPER if row == i else BARK,2.3,true)
	GLYPH.draw(page,Rect2(26,356,30,30),plan.line)
	_label("Try any combination",Vector2(62,378),260,16,PINE)
	page.draw_dashed_line(Vector2(24,355),Vector2(348,355),Color("ba865d93"),1.6,5.0)

func _hit(pos: Vector2) -> Vector2i:
	var p := page.get_global_transform().affine_inverse()*pos
	var index := floori((p.y-TOP)/SPACE)
	if p.x < 3 or p.x >= CARD.x-3 or index < 0 or index >= ROWS.size():
		return Vector2i(-1,0)
	return Vector2i(index,-1 if p.x >= 96 and p.x < 164 else 1 if p.x > 164 or row == index else 0)

func _tap(pos: Vector2, index: int, down: bool, canceled: bool) -> bool:
	var pick := _hit(pos)
	if down:
		if pick.x < 0:
			return false
		_press[index] = pick
		return true
	if not _press.has(index):
		return false
	var pressed: Vector2i = _press[index]
	_press.erase(index)
	if not canceled and pick == pressed:
		shift(pick.x,pick.y)
	return true

func _input(event: InputEvent) -> void:
	if not visible or _now < .30 or _host.day.away or _host.opening._is_paused() \
			or event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	var took := false
	var move := Vector2i.ZERO
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode in [KEY_LEFT,KEY_RIGHT,KEY_A,KEY_D]:
			move.x = -1 if event.keycode in [KEY_LEFT,KEY_A] else 1
		elif event.keycode in [KEY_UP,KEY_DOWN,KEY_W,KEY_S,KEY_TAB]:
			move.y = -1 if event.keycode in [KEY_UP,KEY_W] or event.shift_pressed else 1
	elif event is InputEventJoypadButton and event.pressed:
		if event.button_index in [JOY_BUTTON_DPAD_LEFT,JOY_BUTTON_DPAD_RIGHT,JOY_BUTTON_LEFT_SHOULDER,JOY_BUTTON_RIGHT_SHOULDER]:
			move.x = -1 if event.button_index in [JOY_BUTTON_LEFT_SHOULDER,JOY_BUTTON_DPAD_LEFT] else 1
		elif event.button_index in [JOY_BUTTON_DPAD_UP,JOY_BUTTON_DPAD_DOWN]:
			move.y = -1 if event.button_index == JOY_BUTTON_DPAD_UP else 1
	elif event is InputEventScreenTouch:
		took = _tap(event.position,event.index,event.pressed,event.canceled)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		took = _tap(event.position,-1,event.pressed,event.canceled)
	if move != Vector2i.ZERO:
		shift(row+move.y,move.x)
		took = true
	if took:
		get_viewport().set_input_as_handled()
