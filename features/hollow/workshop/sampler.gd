extends Control
## The swatches use the very same over-and-under rules as the actual ribbons.
## A change of pattern or colour never commits work.
const STRIP := preload("res://features/hollow/workshop/woven.gd")
const SAFE := preload("res://ui/layout/safe_area.gd")
const TYPE: Font = preload("res://ui/menu/berry_journal_font.tres")
const FACE: Font = preload("res://assets/fonts/lora/Lora.ttf")
const CREAM := Color("fff1ce")
const INK := Color("593641")
const SILK := Color("895365")
const FOLD := Color("ad795d")
const EDGE := Color("d1aa79")
const NAMES := ["Check", "Herringbone", "Diamonds", "Paw prints"]
const DYES := ["Buttercup", "Rosehip", "Sage", "Bilberry", "Marigold", "Lilac"]
const WIDTH := 236.
var work: Node
var _state := {}
var _bounds: Array[Rect2] = []
var _held := ""
var _slot := -1
var _hover := -1
var _keys := {}
var _mode := &"keys"

func start(session: Node) -> void:
	work = session
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	hide()


func close() -> void:
	_state = {}
	_held = ""
	_keys.clear()
	_hover = -1
	_slot = -1
	hide()


func show_design(state: Dictionary, mode: StringName) -> void:
	if _state != state or _mode != mode:
		if _state.get("phase") != state.phase:
			_held = ""
			_hover = -1
			_slot = -1
		_state = state
		_mode = mode
		_bounds.clear()
		var choosing: bool = state.phase == &"choose"
		var finishing: bool = state.phase == &"finish"
		var span := maxf(WIDTH, 28. + 53. * maxf(state.patterns, state.dyes.size())) if choosing else WIDTH
		size = Vector2(span, 238. if choosing else 204. if finishing else 111.)
		if choosing:
			for row in 2:
				var n: int = state.patterns if row == 0 else state.dyes.size()
				var cell := (span - 28.) / n
				for i in n:
					_bounds.append(Rect2(15.5 + cell*i, 43+90*row, cell-3., 55))
		elif finishing:
			_bounds.append(Rect2(16, 60, 204, 54))
			_bounds.append(Rect2(16, 119, 204, 54))
		accessibility_name = "%s, %s" % [NAMES[state.pattern], DYES[state.colour]]
		queue_redraw()
	var safe := SAFE.view_bounds(get_viewport())
	var screen := safe.size
	scale = Vector2.ONE * clampf(minf(screen.y / 525., screen.x / 890.), .82, 1.17)
	position = safe.position + Vector2(18., 16.)
	show()


static func _box(c: CanvasItem, r: Rect2, shade: Color, radius: int, edge: Color, thickness := 1) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = shade
	box.set_corner_radius_all(radius)
	box.set_border_width_all(thickness)
	box.border_color = edge
	box.anti_aliasing_size = .8
	c.draw_style_box(box, r)


static func cloth(c: CanvasItem, centre: Vector2, width: float, design: int) -> void:
	if design < 0:
		return
	var fibre: Array = STRIP.COLOURS[STRIP.dye_of(design)]
	var left := centre - Vector2.ONE * width * .5
	var u := width / STRIP.COUNT
	_box(c, Rect2(left, Vector2.ONE * width).grow(1.7), fibre[2], 4, INK)
	for i in STRIP.COUNT:
		for j in STRIP.COUNT:
			var pattern := STRIP.pattern_of(design)
			var across := STRIP.over(i, j, pattern)
			var begin := left + Vector2(i, j) * u
			var side := Vector2(1., 0.) if across else Vector2(0., 1.)
			var cell := Rect2(begin + .35 * side, Vector2.ONE * (u + .3) - side * .85)
			if pattern == 3 and STRIP.acorn(i,j):
				var colour: Color = fibre[2] if j == 4 else fibre[3] if j < 4 else fibre[1]
				c.draw_rect(Rect2(begin, Vector2(u+.45, u-.22)), colour)
				continue
			c.draw_rect(cell, fibre[0] if across else fibre[3])
			c.draw_line(cell.position, cell.position + side.orthogonal() * (-u if across else u), fibre[1], .57, true)


	if STRIP.pattern_of(design)==3:
		for print_at: Vector3 in STRIP.TRACKS:
			for shape: Vector4 in STRIP.PADS:
				var offset := Vector2(print_at.x,print_at.y)+Vector2(shape.x,shape.y).rotated(print_at.z)
				var a := centre+width*offset
				var rad := maxf(.61,shape.z*width)
				var dy := Vector2(0.,maxf(0.,shape.w-shape.z)*width).rotated(print_at.z)
				if not dy.is_zero_approx(): c.draw_line(a-dy,a+dy,fibre[2],rad*2+.49,true)
				c.draw_circle(a-dy,rad+.29,fibre[2],true,-1,true)
				c.draw_circle(a+dy,rad+.29,fibre[2],true,-1,true)
				c.draw_circle(a,rad,STRIP.THREAD,true,-1,true)
				if not dy.is_zero_approx():
					c.draw_line(a-dy,a+dy,STRIP.THREAD,rad*1.43,true)


func _words(text: String, start: Vector2, extent: float, pixels: int, colour: Color, title := false) -> void:
	draw_string(TYPE if title else FACE, start, text, HORIZONTAL_ALIGNMENT_CENTER, extent, pixels, colour)


func _draw() -> void:
	if _state.is_empty():
		return
	var frame := Rect2(Vector2.ZERO, size)
	_box(self, Rect2(Vector2(1.2, 4.8), size), Color("40203548"), 16, Color.TRANSPARENT)
	_box(self, frame, CREAM, 15, INK, 2)
	_box(self, frame.grow(-6.), Color("f9e8c5"), 11, EDGE)
	var code := int(_state.code)
	match _state.phase:
		&"choose":
			var n := int(_state.patterns)
			var dye_index: int = _state.dyes.find(_state.colour)
			_words(NAMES[_state.pattern], Vector2(0,31), size.x, 20, INK, true)
			_words(DYES[_state.colour], Vector2(0,121), size.x, 20, INK, true)
			for index in _bounds.size():
				var r := _bounds[index]
				var selected: bool = index == int(_state.pattern) or index == n + dye_index
				var active := index == _hover or index == _slot
				_box(self, r.grow(-1.), SILK if selected else Color("fff6da") if active else Color("eed6ae"),
					9, INK if active or selected else EDGE, 2 if active else 1)
				var centre := r.get_center()
				if index < n:
					cloth(self, centre, 36., STRIP.design(index, _state.colour))
				else:
					var shades: Array = STRIP.COLOURS[_state.dyes[index-n]]
					draw_circle(centre,20.,shades[2], true,-1,true)
					draw_circle(centre,17.5,shades[0], true,-1,true)
					for k in range(-2,3):
						var mid := centre + Vector2(-1.4,4.8)*k
						var axis := Vector2(1,.29)*(15.-1.6*absf(k))
						draw_line(mid-axis,mid+axis,shades[1],1.8,true)
					draw_line(centre+Vector2(-8,-13),centre+Vector2(7,14),shades[3],2.5,true)
			var hint := "Tap to choose" if _mode in [&"touch", &"mouse"] else "Left & right   ·   Up & down"
			_words(hint,Vector2(2,216), size.x-4,13,INK)
		&"finish":
			_words("Keep this one", Vector2(0,37), WIDTH, 22, INK, true)
			for index in 2:
				var r := _bounds[index]
				var picked: bool = work.to_stool == (index == 0)
				var previous := int(_state.stool if index == 0 else _state.rack)
				_box(self,r,SILK if picked else CREAM,9,INK if picked or index == _hover else EDGE)
				if previous < 0:
					draw_arc(r.position + Vector2(27,27),16.,.0,TAU,26,EDGE,1.5,true)
				else:
					cloth(self,r.position+Vector2(27,27),30.,previous)
				var hue := CREAM if picked else INK
				_words("My stool" if index == 0 else "Briar’s rack",r.position+Vector2(48,23),148,17,hue,true)
				var label := "Free" if previous < 0 else "Already here" if previous == code else "Replace this one"
				_words(label,r.position+Vector2(48,42),148,13,hue)
			_words("Tap to change" if _mode in [&"touch", &"mouse"] else "Up or down to change",Vector2(0,191),WIDTH,13,INK)
		_:
			cloth(self,Vector2(40,39),42.,code)
			_words(NAMES[_state.pattern], Vector2(65,33), WIDTH-76, 18, INK, true)
			_words(DYES[_state.colour], Vector2(65,55), WIDTH-76, 16, SILK)
			for i in 4:
				var point := Vector2(19+i*51,82)
				var percent := clampf(float(_state.progress) * 4. - i, 0., 1.)
				draw_line(point,point+Vector2(43,0),EDGE,4.5,true)
				if percent > 0.:
					var span := Vector2(percent*43.,0)
					if i % 2:
						point.x += 43.
						span = -span
					draw_line(point,point+span,SILK,4.5,true)
					draw_circle(point+span, 3., SILK, true,-1,true)


func _hit(at: Vector2) -> int:
	var local := get_global_transform_with_canvas().affine_inverse() * at
	for i in _bounds.size():
		if _bounds[i].has_point(local):
			return i
	return -1


func _input(event: InputEvent) -> void:
	if not visible or not is_instance_valid(work) or not work.active() or work.day.opening._is_paused() \
			or event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventMouseMotion:
		var at := _hit(event.position)
		if at != _hover:
			_hover = at
			queue_redraw()
		return
	if event is InputEventScreenTouch or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		var id := "touch-%d" % event.index if event is InputEventScreenTouch else "mouse"
		var at := _hit(event.position)
		if at < 0 and id != _held:
			return
		get_viewport().set_input_as_handled()
		if event.pressed and not event.canceled and _held == "":
			_held = id
			_slot = at
			work.day.reply._mode = &"touch" if event is InputEventScreenTouch else &"mouse"
		elif id == _held and (not event.pressed or event.canceled):
			var chosen: bool = not event.canceled and _slot == at and at >= 0
			_held = ""
			_slot = -1
			if chosen:
				work.select(at)
		queue_redraw()
		return
	var direction := Vector2i.ZERO
	var source := ""
	if event is InputEventKey:
		if event.echo:
			return
		var key: int = event.keycode if event.keycode else event.physical_keycode
		source = "key-%s" % key
		match key:
			KEY_LEFT, KEY_A: direction.x = -1
			KEY_RIGHT, KEY_D: direction.x = 1
			KEY_UP, KEY_W: direction.y = -1
			KEY_DOWN, KEY_S: direction.y = 1
			KEY_ESCAPE: direction = Vector2i.ONE
			_: return
		work.day.reply._mode = &"keys"
	elif event is InputEventJoypadButton:
		source = "pad-%s-%s" % [event.device, event.button_index]
		match event.button_index:
			JOY_BUTTON_DPAD_LEFT: direction.x = -1
			JOY_BUTTON_DPAD_RIGHT: direction.x = 1
			JOY_BUTTON_DPAD_UP: direction.y = -1
			JOY_BUTTON_DPAD_DOWN: direction.y = 1
			_: return
		work.day.reply._mode = &"pad"
	else:
		return
	get_viewport().set_input_as_handled()
	if not event.pressed:
		_keys.erase(source)
		return
	if _keys.has(source):
		return
	_keys[source] = true
	if direction == Vector2i.ONE:
		work.interrupt()
	elif _state.phase == &"choose":
		var n := int(_state.patterns)
		var k: int = _state.dyes.find(_state.colour)
		work.select(posmod(_state.pattern+direction.x,n) if direction.x else n+posmod(k+direction.y,_state.dyes.size()))
	elif _state.phase == &"finish":
		work.select(1 if work.to_stool else 0)
