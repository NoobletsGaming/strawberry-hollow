extends RefCounted
## One borrowed pair of hands and one active choice. The world clock keeps
## moving. Only the committed action goes into the adventure.
const G := preload("res://features/hollow/glen/garden.gd")
const W := G.RAIN
const R := preload("res://features/hollow/glen/rain/runnels.gd")
const MAP := preload("res://features/hollow/glen/rain/shape.gd")
const HANDS := preload("res://features/hollow/glen/rain/reach.gd")
const TABS := preload("res://features/hollow/glen/ferry_tabs.gd")
const WATER := preload("res://features/hollow/glen/rain/work.gd")
const PAPER := preload("res://features/hollow/glen/rain/regatta.gd")
const NEAR := ["lean_leaf","fill_leaf","turn_pebble","lay_wick","small_bath"]
const LIVE := ["lean_leaf","fill_leaf","turn_pebble","lay_wick"]
const NONE := -100

var yard: Node3D
var glen: Node3D
var hands: HANDS
var tabs := TABS.new()
var water := WATER.new()
var paper := PAPER.new()
var mode := ""
var index := -1
var expected: Variant
var stage := 0
var age := .0
var time := .0
var cooldown := .0
var notice := ""
var done := false
var saved := false
var failed := false
var _body: Node3D
var _visible := true
var _touch := NONE
var _down := Vector2.ZERO
var _used := false

func setup(host: Node3D) -> void:
	yard = host
	glen = host.glen
	glen.card.add_child(tabs)

func begin(verb: String,place: int,arg: Variant) -> void:
	if mode != "":
		finish()
	mode = verb
	index = place
	expected = arg
	age = .0
	stage = 0
	time = .0
	cooldown = .45
	done = false
	saved = false
	failed = false
	notice = ""
	_touch = NONE
	_used = false
	glen.opening._disable_runner()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	yard.scene = true
	_body = glen.day.garden.hands._pivot
	_visible = _body.visible
	if mode in LIVE:
		hands = HANDS.new()
		hands.active = false
		glen.opening.player_skeleton().add_child(hands)
		hands.begin(yard,mode,1 if index==5 and mode!="lay_wick" else -1)
		cooldown = hands.arrive()+.085
	else:
		_body.hide()
	if mode in NEAR:
		water.begin(yard)
	else:
		paper.begin(yard)

func paper_hands(active: bool) -> void:
	if active and not hands:
		# The model belongs to the existing player. The close-up takes
		# over its pivot, then gives it back before tracking the boat.
		hands = HANDS.new()
		hands.active = false
		glen.opening.player_skeleton().add_child(hands)
		hands.begin(yard,mode,paper.lane)
	elif not active and is_instance_valid(hands):
		hands.finish()
		hands = null
		_body.hide()

func turn_to(offer: Dictionary) -> void:
	# Keep the same close camera, body and input owner while Chibi takes the
	# small step between the spring and the rain leaf. Nothing is spent here.
	water.finish()
	glen.pen.stop()
	tabs.close()
	_touch = NONE
	mode = offer.verb
	index = offer.site
	expected = offer.value
	glen.mode = mode
	glen._current = offer
	glen.card.clear()
	glen.card.show()
	stage = 0
	age = .0
	time = .0
	saved = false
	notice = ""
	hands.change_stance(mode)
	cooldown = hands.arrive()+.085
	yard.settled(glen.record.state,.0)
	water.begin(yard)

func finish() -> void:
	if mode == "":
		return
	tabs.close()
	glen.pen.stop()
	if is_instance_valid(hands):
		hands.finish()
		hands = null
	if is_instance_valid(_body):
		_body.visible = _visible
	if mode in NEAR:
		water.finish()
	else:
		paper.finish()
	yard.release()
	_touch = NONE
	_body = null
	mode = ""
	glen.opening._enable_runner()

func inactive() -> bool:
	return mode=="" or failed or done or glen.day.away or glen.opening._is_paused()

func step(to: int,delay := .24) -> void:
	stage = to
	age = .0
	cooldown = delay
	_touch = NONE
	glen.pen.stop()
	tabs.close()

func save(verb: String,slot := -1,value: Variant = "") -> bool:
	if saved or failed:
		return false
	saved = glen._commit(verb,slot,value)
	notice = glen._brief
	if not saved:
		failed = true
		glen.pen.stop()
		tabs.close()
		cooldown = .15
		return false
	return true

func cue(effect: String,point: Vector3,variation := 0) -> void:
	glen.sound.cue(effect,"bell",variation+4,MAP.ORIGIN+point)

func touch(slot: int) -> void:
	if slot==0 and _touch==NONE:
		press()

func press() -> void:
	if cooldown>.0:
		return
	if failed:
		done = true
	elif not inactive():
		if mode in NEAR:
			water.press()
		else:
			paper.press()

func cycle(direction: int) -> void:
	if inactive() or time<.32:
		return
	if mode in NEAR:
		water.choose(direction)
	else:
		paper.choose(direction)

func _pointer(p: Vector2,id: int,down: bool,cancel: bool) -> bool:
	if down and not cancel:
		var size: Vector2 = glen.get_viewport().get_visible_rect().size
		if _touch!=NONE or p.y<maxf(87.0,size.y*.20) or p.y>size.y*.73 or p.x<size.x*.14 or p.x>size.x*.86:
			return false
		_touch = id
		_down = p
		_used = false
		return true
	if _touch!=id:
		return false
	_touch = NONE
	if not cancel and not _used and p.distance_to(_down)<22.0:
		press()
	return true

func _drag(p: Vector2,id: int) -> bool:
	if _touch!=id:
		return false
	var dx := p.x-_down.x
	if absf(dx)>=43:
		_used = true
		cycle(1 if dx>.0 else -1)
		_down = p
	return true

func input(event: InputEvent) -> void:
	if inactive() or event.device==InputEvent.DEVICE_ID_EMULATION:
		return
	if not ((mode=="turn_pebble" and stage==0) or (mode=="fold_skiff" and stage<=2)):
		return
	var used := false
	if event is InputEventScreenTouch:
		used = _pointer(event.position,event.index,event.pressed,event.canceled)
	elif event is InputEventScreenDrag:
		used = _drag(event.position,event.index)
	elif event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		used = _pointer(event.position,-1,event.pressed,event.canceled)
	elif event is InputEventMouseMotion:
		used = _drag(event.position,-1)
	if used:
		glen.get_viewport().set_input_as_handled()

func shot(delta: float) -> Dictionary:
	time += delta
	age += delta
	cooldown = maxf(.0,cooldown-delta)
	if hands:
		hands.move(delta)
	var d: Dictionary = glen.record.state
	var picture: Dictionary = water.advance(delta,d) if mode in NEAR else paper.advance(delta,d)
	var size: Vector2 = glen.get_viewport().get_visible_rect().size
	var ratio := size.x/maxf(1.0,size.y)
	var eye: Vector3 = picture.eye
	var aim: Vector3 = picture.aim
	var scale_here := clampf(1.47/ratio,1.0,1.97)
	picture.eye = MAP.ORIGIN+aim+(eye-aim)*scale_here
	picture.aim = MAP.ORIGIN+aim
	return picture

func words(delta: float,lens: Camera3D) -> Dictionary:
	if failed:
		return {"label":"Back","text":notice}
	return water.words(delta,lens) if mode in NEAR else paper.words(delta,lens)

func pointer(delta: float,lens: Camera3D,point: Vector3) -> void:
	if point.is_finite():
		glen.pen.project(delta,lens,[yard.to_global(point)],0,{})
