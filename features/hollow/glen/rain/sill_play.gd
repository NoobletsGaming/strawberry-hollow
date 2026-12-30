extends RefCounted
## The same slip as the folding mat, with a preview before every change.
## The player may back out all the way to finger contact with no effect.
const G := preload("res://features/hollow/glen/garden.gd")
const W := G.RAIN
const S := W.SILL
const B := S.B
const BROWSE := 0
const CHECK := 1
const REACH := 2
const RESULT := 3
const CONTACT := .58
const RELEASE := 1.24
const SOW := "sill_sow"
const PRESS := "sill_print"
const DUST := "sill_pollen"
const LOOK := "look"
const TINT := ["dd8471","e5ae45","ae8bce","d0a65b","de7b97","74b692"]

var yard: Node3D
var side := 0
var revision := 0
var choices: Array[Dictionary] = []
var cursor := 0
var _plan := ""
var _arg := []
var _carried := ""
var _answer := ""
var _tip := Vector3.ZERO
var _stirred := false
var _reached := false
var _dust_offered := false

func begin(host: Node3D) -> void:
	yard = host
	var p: RefCounted = yard.play
	var d: Dictionary = yard.glen.record.state
	side = p.index
	revision = S.revision(d,side)
	if side not in [0,1] or p.expected!=revision or d.rain.bank[side]<0 or d.rain.cast>=0 or not W.free_hands(d):
		p.done = true
		return
	_browse(d)

func finish() -> void:
	if yard!=null:
		yard.margins.clear_choice()
		yard.margins.advance(yard.glen.record.state,0.0)
	choices.clear()
	_arg.clear()
	yard = null

func _browse(d: Dictionary) -> void:
	var p: RefCounted = yard.play
	p.saved = false
	p.notice = ""
	choices.clear()
	_arg = []
	_plan = ""
	_answer = ""
	revision = S.revision(d,side)
	var flower := S.at(d,side)
	var current: String = flower.get("line","")
	_dust_offered = current!="" and d.brush!=current and S.ready(d,side)
	if current!="":
		choices.append({"code":current,"verb":LOOK})
		if _dust_offered:
			choices.append({"code":current,"verb":DUST})
	var lines: Array = d.lines.keys()
	lines.erase(d.selected)
	lines.push_front(d.selected)
	for code: String in lines:
		if code!=current:
			choices.append({"code":code,"verb":SOW})
	cursor = 0
	_preview()

func _preview() -> void:
	var item := choices[cursor]
	if item.verb==SOW:
		yard.margins.choose(side,item.code)
	else:
		yard.margins.clear_choice()

func choose(dir: int) -> void:
	if yard.play.stage==BROWSE and not choices.is_empty():
		cursor = posmod(cursor+dir,choices.size())
		_preview()

func _action(d: Dictionary) -> String:
	var verb: String = choices[cursor].verb
	if verb==SOW:
		return SOW
	if not S.ready(d,side):
		return LOOK
	if verb==DUST:
		return DUST
	return PRESS if S.print_at(d,side).is_empty() else LOOK

func _reach() -> void:
	var p: RefCounted = yard.play
	p.step(REACH,RELEASE)
	_stirred = false
	_reached = false
	yard.margins.clear_choice()

func press() -> void:
	var p: RefCounted = yard.play
	var d: Dictionary = yard.glen.record.state
	match p.stage:
		BROWSE:
			if revision!=S.revision(d,side):
				p.done = true
				return
			var item := choices[cursor]
			_plan = _action(d)
			_carried = d.brush
			_arg = [revision,item.code if _plan==SOW else S.touch_for(item.code)]
			if _plan==DUST:
				_arg.append(_carried)
			if (_plan==SOW and revision>0) or (_plan==DUST and _carried!=""):
				p.step(CHECK,.32)
				return
			_reach()
		CHECK:
			_reach()
		RESULT:
			p.step(BROWSE,.32)
			_browse(d)

func _contact(d: Dictionary) -> void:
	var p: RefCounted = yard.play
	if revision!=S.revision(d,side) or not W.free_hands(d) or d.rain.cast>=0:
		p.done = true
		return
	var item := choices[cursor]
	if _plan==LOOK or (_plan!=SOW and not S.ready(d,side)):
		_answer = S.hint(d,side)
		if S.ready(d,side):
			_answer = "A little whiff of %s."%B.detail(item.code,B.SCENT)
		return
	if not p.save(_plan,side,_arg):
		return
	_answer = p.notice
	var planting := _plan==SOW
	if planting:
		yard.margins.clear_choice()
	else:
		yard.margins.stir(side)
	var sfx := "plant" if planting else ("brush" if _plan==PRESS else "pollen")
	var species: String = B.MODELS[B.gene(item.code,B.SHAPE)]
	yard.glen.sound.cue(sfx,species,side+3,yard.M.ORIGIN+yard.margins.anchor(side))

func advance(delta: float,d: Dictionary) -> Dictionary:
	var p: RefCounted = yard.play
	yard.settled(d,delta)
	# The world can reach the opening hour while the slip is on screen.
	# Keep a chosen seed in view. Never replace it under a pressing finger.
	if p.stage==BROWSE and not choices.is_empty() and revision>0:
		var live: String = S.at(d,side).get("line","")
		var available: bool = live!="" and d.brush!=live and S.ready(d,side)
		if _dust_offered!=available and p._touch==p.NONE:
			var prior: Dictionary = choices[cursor]
			_browse(d)
			cursor = maxi(0,choices.find(prior))
			_preview()
	var spot: Vector3 = yard.margins.anchor(side)
	var tip: Vector3 = yard.margins.tip(side)
	var age: float = p.age if p.stage==REACH else -1.0
	var effort := smoothstep(.0,.52,age)*(1.0-smoothstep(.68,1.18,age))
	var brush := smoothstep(.42,.71,age)
	if age>=.24 and not _stirred:
		_stirred = true
		if _plan!=SOW and S.ready(d,side):
			yard.margins.stir(side)
			if _arg[1]!="look":
				p.cue("note",tip,2*side)
	if age>=CONTACT and not _reached:
		_reached = true
		_contact(d)
	if age>=RELEASE and not p.failed:
		p.step(RESULT,.18)
	_tip = spot+Vector3.UP*.040 if _plan==SOW or tip.y<spot.y else tip
	if p.hands:
		p.hands.tend(spot,_tip,effort,brush)
	# Both little beds are on the east lip of their respective channels.
	# Look in across the grassy side of the peg, clear of the sloping dam.
	var aim := Vector3(spot.x+(.040 if side==0 else .067),.395,spot.z-.058)
	var eye := Vector3(spot.x+(.553 if side==0 else .823),.638,spot.z+(1.650 if side==0 else 1.544))
	return {"eye":eye,"aim":aim,"fov":52.0}

# Called by the existing skeleton modifier once the hand has actually
# moved. Using a previous physics frame here leaves a loose gap on turns.
func show_hand(pos: Vector3) -> void:
	if yard==null or yard.margins.grain==null:
		return
	var grain = yard.margins.grain
	var p: RefCounted = yard.play
	if p.stage!=REACH or p.failed or p.done or _plan==LOOK or choices.is_empty():
		if grain.visible:
			grain.stop()
		return
	var target: Vector3 = yard.margins.anchor(side) if _plan==SOW else _tip
	grain.show_at(_plan.trim_prefix("sill_"),choices[cursor].code,p.age,pos,target,G.season(yard.glen.record.state))

func words(_delta: float,_lens: Camera3D) -> Dictionary:
	var p: RefCounted = yard.play
	if p.stage==RESULT:
		return {"label":"Look again","text":_answer}
	if p.stage==REACH:
		return {"label":"","text":_answer}
	var d: Dictionary = yard.glen.record.state
	if p.stage==CHECK:
		if _plan==SOW:
			return {"label":"Replant","text":"My old seeds will stay in the book."}
		return {"label":"Change pollen","text":"Brush off the %s pollen first?"%S.label(d,_carried)}
	if choices.is_empty():
		return {"label":"","text":""}
	var item := choices[cursor]
	var code: String = item.code
	var use := _action(d)
	var top := S.label(d,code)
	var text := S.hint(d,side)
	var label := "Look closer"
	if use==SOW:
		text = "A seed from my book. It likes %s."%B.detail(code,B.HABIT)
		label = "Try this seed" if revision>0 else "Tuck it in"
	elif item.verb==DUST:
		top = "My pollen brush"
		if use==DUST:
			label = "Take pollen"
			text = "For a cross with one of my flowers back home."
	elif use==PRESS:
		match S.touch_for(code):
			"hum":
				label = "Hum to it"
				text = "A little hum to open it for my print."
			"breath":
				label = "Warm it"
				text = "A puff of breath to open it for my print."
			_:
				label = "Take a print"
				text = "Just the petals, still damp with dew."
	p.tabs.update_slip(top,cursor,choices.size(),Color(TINT[B.gene(code,B.MARKS)]),
		yard.glen.card._mode,p.cycle)
	# A seed packet sits at the edge of a broad view, away from the
	# top of Chibi’s hair. Taps and drawing use the same rectangle.
	var span: Rect2 = p.tabs._span
	if span.size.x+32.<p.tabs.size.x*.38:
		span.position.x = clampf(p.tabs.size.x*.049,16.,p.tabs.size.x*.38-span.size.x)
		p.tabs._span = span
	return {"label":label,"text":text}
