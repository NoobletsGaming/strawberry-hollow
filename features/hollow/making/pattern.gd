extends CanvasLayer
## The actual bridge rolls up into a working model at the wood pile.
## The drawing immediately above it is a choice, never a purchase.
const TYPE := preload("res://assets/fonts/lora/Lora.ttf")
const HONEY := Color("ffd884")
const INK := Color("4d282c")
const PAPER := Color("fff1ce")
const SLATE := Color("422a30")
const MOSS := Color("395a45")
const RED := Color("8f384d")
const CLOUD := Color(0.12,0.06,0.1,0.24)
const PITCH := 640.0
const BRIDGE := preload("res://features/hollow/making/woven_bridge.gd")
const BAYS := ["First", "Second", "Third", "Fourth", "Lacing"]
signal closed
signal packed(ticket: int)
var deck := [0,0,0,0]
var lacing := 0
var blueprint := true
var bay := 0
var armed := false
var _board := Control.new()
var _keeper: Node
var _bridge: BRIDGE
var _here := Vector3.ZERO
var _mode := &"keys"
var _clock := 0.0
var _quiet := 0.0
var _pointer := ""
var _over := ""
var _held := {}
var _flash := ""
var _until := 0.0
var _card: StyleBoxFlat
var _scale := 1.0
var _wide := Vector2.ZERO
# An unpaid sketch belongs only to this mounted workshop.
var _sketch := {}
var _confirm := false


func setup(host: Node, view: BRIDGE, where: Vector3) -> void:
	hide()
	layer = 42
	_keeper = host
	_bridge = view
	_here = where
	_board.name = "PatternBook"
	_board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_board)
	_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_board.draw.connect(_paint)
	_card = StyleBoxFlat.new()
	_card.set_corner_radius_all(14)
	_card.set_border_width_all(1)
	_card.shadow_color = CLOUD
	_card.shadow_size = 3


func start(mode: StringName) -> bool:
	if visible:
		return false
	_mode = mode
	_clock = 0.0
	_until = 0.0
	_flash = ""
	deck = [0,0,0,0]
	lacing = 0
	blueprint = true
	bay = 0
	if not _show_model():
		return false
	_clear()
	show()
	return true


func _show_model() -> bool:
	var panels: Array = _sketch.deck if _confirm else deck
	var ties: int = _sketch.lacing if _confirm else lacing
	if not _bridge.preview(panels,ties):
		return false
	_bridge._wood.position += _here - BRIDGE.SAMPLE
	return true


func _clear() -> void:
	_pointer = ""
	_over = ""
	_held.clear()
	_quiet = 0.0
	armed = false


func forget() -> void:
	_sketch.clear()
	_confirm = false


func _keep() -> void:
	if not blueprint:
		_sketch = {"deck":deck.duplicate(), "lacing":lacing, "bay":bay} \
			if deck.has(1) or lacing != 0 or bay != 0 else {}


func finish() -> void:
	if visible:
		_keep()
	_confirm = false
	hide()
	_clear()


func advance(delta: float) -> void:
	if not visible or delta <= 0.0:
		return
	_clock += delta
	_until -= delta
	if not armed and _held.is_empty() and _pointer.is_empty():
		_quiet += delta
		armed = _quiet > 0.20
	_board.queue_redraw()


func _layout() -> void:
	var size := _board.size
	_scale = maxf(0.01,minf(size.x/PITCH,size.y/340.0))
	_wide = size/_scale


func _zones() -> Dictionary:
	var mid := _wide.x*0.5
	var y := _wide.y-60.0
	var keys := {"leave":Rect2(mid-300,14,79,40)}
	if _confirm:
		return {"leave":Rect2(mid-198,y,193,46), "new":Rect2(mid+5,y,193,46)}
	if blueprint:
		if not _sketch.is_empty():
			keys["new"] = Rect2(mid+211,14,88,40)
		keys["take"] = Rect2(mid-198,y,193,46)
		keys["own"] = Rect2(mid+5,y,193,46)
	else:
		keys["flip"] = Rect2(mid-271,y,174,46)
		keys["next"] = Rect2(mid-87,y,154,46)
		keys["take"] = Rect2(mid+78,y,193,46)
		for i in 5:
			keys[str(i)] = Rect2(mid-183+i*74,y-43,70,37)
	return keys


func _button_at(point: Vector2) -> String:
	_layout()
	var zones := _zones()
	for key in zones:
		if (zones[key] as Rect2).has_point(point/_scale):
			return key
	return ""


func _choice(which: String) -> void:
	if which.is_empty() or not visible or not armed:
		return
	_quiet = 0.0
	armed = false
	_until = 0.0
	if _confirm:
		if which not in ["new","leave"]:
			return
		_confirm = false
		if which == "leave":
			_show_model()
			return
		_sketch.clear()
		which = "own"
	match which:
		"new":
			_confirm = blueprint and not _sketch.is_empty()
			_show_model()
			return
		"leave":
			if blueprint:
				finish()
				closed.emit()
				return
			_keep()
			blueprint = true
			deck = [0,0,0,0]
			lacing = 0
			bay = 0
		"own":
			blueprint = false
			bay = 0
			if not _sketch.is_empty():
				deck = _sketch.deck.duplicate()
				lacing = _sketch.lacing
				bay = _sketch.bay
		"flip":
			if bay == 4:
				lacing = 1-lacing
			else:
				deck[bay] = 1-int(deck[bay])
		"prev","next":
			bay = posmod(bay+(-1 if which == "prev" else 1),5)
		"take":
			var ticket: int = _keeper.workshop.lift(deck,lacing,blueprint)
			if ticket:
				finish()
				packed.emit(ticket)
				return
			var stock: Dictionary = _keeper.workshop.state()
			_flash = "Try again in a moment."
			if not stock.is_empty():
				if stock.capacity < 2+lacing:
					_flash = "Ask Briar about a wider satchel."
				elif stock.cord < 2+lacing:
					_flash = "There’s cord in the hazel." if stock.ready else "The hazel needs a little time."
				elif deck.has(1) and stock.reeds == 0:
					# The pods can ripen while we keep this drawing open.
					_flash = ""
			_until = 3.6
			return
		_:
			if which.is_valid_int() and int(which) in range(5):
				bay = int(which)
			else:
				return
	_show_model()
	if which == "flip":
		_keeper.turn_page(bay)


func _key(event: InputEvent) -> String:
	if event is InputEventKey:
		var code: int = event.keycode if event.keycode else event.physical_keycode
		match code:
			KEY_Q, KEY_ESCAPE, KEY_BACKSPACE: return "leave"
			KEY_R: return "new" if blueprint and not _sketch.is_empty() else ""
			KEY_E: return "take" if blueprint else "flip"
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE: return "take"
			KEY_D, KEY_RIGHT: return "own" if blueprint else "next"
			KEY_A, KEY_LEFT: return "own" if blueprint else "prev"
	elif event is InputEventJoypadButton:
		match event.button_index:
			JOY_BUTTON_B: return "leave"
			JOY_BUTTON_Y: return "new" if blueprint and not _sketch.is_empty() else ""
			JOY_BUTTON_A: return "take"
			JOY_BUTTON_X: return "own" if blueprint else "flip"
			JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_LEFT_SHOULDER: return "own" if blueprint else "prev"
			JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_RIGHT_SHOULDER: return "own" if blueprint else "next"
	return ""


func pad_removed(device: int) -> void:
	for key: String in _held.keys():
		if key.begins_with("p%d." % device):
			_held.erase(key)


func _notification(event: int) -> void:
	if event in [NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_WM_WINDOW_FOCUS_OUT,
			NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_PAUSED]:
		_clear()


func _input(event: InputEvent) -> void:
	if not visible or event.device == InputEvent.DEVICE_ID_EMULATION or _keeper.opening._is_paused() \
			or _keeper._lost or _keeper._day.away:
		return
	if event is InputEventMouseMotion or event is InputEventScreenDrag:
		if _pointer.is_empty() or not _button_at(event.position).is_empty():
			return
		_pointer = ""
		_over = ""
		return
	var point: bool = event is InputEventScreenTouch or event is InputEventMouseButton
	if point:
		if event is InputEventMouseButton and event.button_index != MOUSE_BUTTON_LEFT:
			return
		_mode = &"touch" if event is InputEventScreenTouch else &"mouse"
		get_viewport().set_input_as_handled()
		var target := _button_at(event.position)
		var contact: String = "p%d" % event.index if event is InputEventScreenTouch else "mouse"
		if event.pressed and not event.canceled:
			if armed and _pointer.is_empty():
				_pointer = contact
				_over = target
		elif contact == _pointer:
			var pick: bool = not event.canceled and _over == target
			_pointer = ""
			_over = ""
			if pick:
				_choice(target)
		return
	var action := _key(event)
	if action == "":
		return
	get_viewport().set_input_as_handled()
	if event is InputEventKey and event.echo:
		return
	_mode = &"keys" if event is InputEventKey else &"pad"
	# Use physical identities. The same key may turn the page from a plan
	# to free work, where a repeated press would alter a different bay.
	var token: String = "k%s" % [event.keycode if event.keycode else event.physical_keycode] if event is InputEventKey \
		else "p%d.%d" % [event.device,event.button_index]
	if not event.pressed:
		_held.erase(token)
	elif not _held.has(token):
		_held[token] = true
		if _pointer.is_empty():
			_choice(action)


func _paper(r: Rect2, fill: Color, edge: Color) -> void:
	_card.bg_color = fill
	_card.border_color = edge
	_board.draw_style_box(_card,r)


func _write(rect: Rect2, text: String, height: int, tint: Color) -> void:
	# Request canvas-sized glyphs instead of stretching the small design font.
	# The inverse draw scale keeps the same box and type sizes on every aspect.
	var factor := maxi(1,roundi(_scale))
	var width := rect.size.x*factor
	var size := height*factor
	while size > 11*factor and TYPE.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x > width-10.0*factor:
		size -= factor
	var first := rect.position*factor + Vector2(0,(rect.size.y*factor+TYPE.get_ascent(size)-TYPE.get_descent(size))*0.5)
	_board.draw_set_transform(Vector2.ZERO,0.0,Vector2.ONE*(_scale/factor))
	_board.draw_string(TYPE,first,text,HORIZONTAL_ALIGNMENT_CENTER,width,size,tint)
	_board.draw_set_transform(Vector2.ZERO,0.0,Vector2.ONE*_scale)


func _label(action: String, text: String, key: String, pad: String) -> String:
	var glyph: String = key if _mode == &"keys" else pad if _mode == &"pad" else ""
	var tag := (glyph+"   ") if not glyph.is_empty() else ""
	if action == "take" and _until > 0.0:
		return tag + "Check again"
	return tag+text


func _reed_hint(stock: Dictionary) -> String:
	if _until > 0.0 and not _flash.is_empty():
		return _flash
	if stock.reeds > 0 or not deck.has(1):
		return ""
	var garden: Node = _keeper._garden
	if not is_instance_valid(garden) or not garden.sim.enabled or garden.sim.pending:
		return ""
	# Only the meadow knows when the pods are ripe.
	if garden.sim.state().ready:
		return "Gather reeds from the ripe pods by the cottage."
	return "Let the pods ripen, or try hazel."


func _paint() -> void:
	if not visible:
		return
	_layout()
	_board.draw_set_transform(Vector2.ZERO,0.0,Vector2.ONE*_scale)
	var mid := _wide.x*0.5
	var title: String = "Discard your sketch?" if _confirm else "Briar’s footbridge"
	if not blueprint:
		if bay < 4:
			title = BAYS[bay]+" panel   ·   "+("Hazel" if deck[bay] == 0 else "Woven reeds")
		else:
			title = "Woodbine crosses" if lacing == 0 else "Strawberry double loops"
	var stock: Dictionary = _keeper.workshop.state()
	var hint := "" if _confirm or stock.is_empty() else _reed_hint(stock)
	var extra := not hint.is_empty()
	var belt := Rect2(mid-195,5 if extra else 10,390,71 if extra else 61)
	_paper(belt,PAPER,INK)
	_write(Rect2(mid-191,8 if extra else 14,382,24),title,19,INK)
	if _confirm or stock.is_empty():
		var line := "Start over with four plain hazel panels?" if _confirm else "Try again in a moment."
		_write(Rect2(mid-191,40,382,21),line,14,RED)
	else:
		var cords := 2+lacing
		var bundles := int(deck.has(1))
		var y := 31 if extra else 40
		_write(Rect2(mid-191,y,166,21),"Cords · Need %d, have %d" % [cords,stock.cord],
			14,RED if stock.cord < cords else INK)
		_write(Rect2(mid-25,y,216,21),"Reed bundles · Need %d, have %d" % [bundles,stock.reeds],
			14,RED if stock.reeds < bundles else INK)
		if extra:
			_write(Rect2(mid-191,51,382,20),hint,14,RED if _until > 0.0 else MOSS)
	var labels := {
		"leave":_label("leave","Keep" if _confirm else "Back","Q","B"),
		"new":_label("new","Start fresh" if _confirm else "New","R","Y"),
		"take":_label("take","Lift bundle","E" if blueprint else "Space","A"),
		"own":_label("own","My design" if _sketch.is_empty() else "Resume design","D","X"),
		"flip":_label("flip","Change","E","X"),
		"next":_label("next","Next","D","RB")}
	var zones := _zones()
	for key: String in zones:
		var r: Rect2 = zones[key]
		if key.is_valid_int():
			var i := int(key)
			var active := bay == i
			var word := str(i+1) if i < 4 else "Ties"
			if i < 4 and deck[i] == 1:
				word += "   ///"
			_paper(r,HONEY if active else SLATE,INK if active else HONEY)
			_write(r,word,15,INK if active else PAPER)
		else:
			var color := MOSS if key == "take" else RED if key == "own" or key == "flip" else SLATE
			var pressed := _over == key
			_paper(r,HONEY if pressed else color,HONEY)
			_write(r,labels[key],15 if key == "leave" else 17, INK if pressed else PAPER)
	if not blueprint:
		var sample := _here + BRIDGE.sample_point(bay) - BRIDGE.SAMPLE
		var cam := _keeper.opening.sequence_camera as Camera3D
		var above := cam.unproject_position(_bridge.to_global(sample))/_scale
		above.y -= 24+2.5*sin(_clock*4.3)
		var tip := PackedVector2Array([above+Vector2(-8,-12),above+Vector2(8,-12),above,above+Vector2(-8,-12)])
		_board.draw_colored_polygon(tip.slice(0,3),HONEY)
		_board.draw_polyline(tip,INK,1.5,true)
	_board.draw_set_transform(Vector2.ZERO)
