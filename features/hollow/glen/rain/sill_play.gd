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
const CROSS := "sill_cross"
const GRAIN := preload("res://features/hollow/glen/rain/grain.gd")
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
var _offered := ""
var _answer := ""
var _tip := Vector3.ZERO
var _stirred := false
var _reached := false
var _dust_offered := false
var _phrase := ""
var _voiced := ""
var _beat_age := .0
var _answered := false
var _drops: Node3D
const BEATS := [.24,.54,.84]

## Return a melody only for a close look after the first impression.
## Pressing flowers, growing cuttings and loading the brush retain
## their original touch, timing, feedback and commit points.
func _remember(d: Dictionary, action: String) -> String:
	if action!=LOOK or not W.SONG.earlier(d) or S.print_at(d,side).is_empty() or not S.ready(d,side):
		return ""
	if revision!=S.revision(d,side) or d.rain.cast>=0 or not W.free_hands(d):
		return ""
	var stem := S.at(d,side)
	if S.touch_for(stem.line)!="hum":
		return ""
	return W.SONG.previous(d)

func _withdraw() -> void:
	# Treat a pause or loss of focus as the end of this sound. On resume
	# the original look can complete, without queuing any missed notes.
	if not _phrase.is_empty() and not _answered and _reached:
		_answer = "The flower is resting."
	_phrase = ""
	_voiced = ""
	_answered = false
	if is_instance_valid(_drops):
		if _drops.is_connected("withdrawn",_withdraw):
			_drops.disconnect("withdrawn",_withdraw)
		_drops.stop()
	_drops = null

func _prepare(d: Dictionary) -> void:
	_withdraw()
	_phrase = _remember(d,_plan)
	if not _phrase.is_empty() and yard.glen.record.owns():
		_drops = yard.play.paper.duet.instrument(yard)
		_drops.connect("withdrawn",_withdraw)
		_beat_age = BEATS[0]

func _sing(d: Dictionary, age: float) -> void:
	if _phrase.is_empty() or _answered or age<_beat_age:
		return
	if not is_instance_valid(_drops) or yard.play.inactive() or not yard.glen.record.owns() \
			or _remember(d,_plan)!=_phrase or yard.glen.mode!="tend_sill":
		_withdraw()
		return
	var beat := _voiced.length()
	if beat>=3:
		return
	var index := _phrase.unicode_at(beat)-48
	yard.margins.answer(side,index,d)
	_drops.strike(index,yard.margins.tip(side),true)
	_voiced += str(index)
	if beat==2:
		_answered = true
		_beat_age = age+.22
		_answer = "You know it too! The little song from the pool."
	else:
		_beat_age = maxf(BEATS[beat+1],age+.18)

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
	_withdraw()
	if yard!=null:
		yard.margins.clear_choice()
		yard.margins.advance(yard.glen.record.state,0.0)
	choices.clear()
	_arg.clear()
	yard = null

func _browse(d: Dictionary) -> void:
	_withdraw()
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
	_offered = d.brush
	_dust_offered = current!="" and d.brush!=current and S.ready(d,side)
	if current!="":
		choices.append({"code":current,"verb":LOOK})
		if _dust_offered:
			choices.append({"code":current,"verb":DUST})
			# The living stem stays on screen. A choice describes a trait
			# only. The new packet is only real after the brush lands.
			for option: Dictionary in S.crosses(d,side):
				choices.append({"code":option.code,"verb":CROSS,"locus":option.locus})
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
	if verb==SOW or verb==CROSS:
		return verb
	if not S.ready(d,side):
		return LOOK
	if verb==DUST:
		return DUST
	return PRESS if S.print_at(d,side).is_empty() else LOOK

func _reach() -> void:
	_prepare(yard.glen.record.state)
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
			if _plan==CROSS:
				if not _possible(d,item):
					_wait_for_bloom(d)
					return
				_arg = [revision,S.touch_for(S.at(d,side).line),_carried,item.locus,item.code]
				p.step(CHECK,.32)
				return
			if _plan==DUST:
				_arg.append(_carried)
			if (_plan==SOW and revision>0) or (_plan==DUST and _carried!=""):
				p.step(CHECK,.32)
				return
			_reach()
		CHECK:
			if _plan==CROSS and not _possible(d,choices[cursor]):
				_wait_for_bloom(d)
				return
			_reach()
		RESULT:
			p.step(BROWSE,.32)
			_browse(d)

func _wait_for_bloom(d: Dictionary) -> void:
	# A living flower can close between a press and its release. Never
	# swap another action under the same finger or spend that pollen.
	var p: RefCounted = yard.play
	if revision!=S.revision(d,side) or not W.free_hands(d) or _carried!=d.brush:
		p.done = true
		return
	_answer = "It closed. I’ll keep the pollen." if not S.ready(d,side) else "I’ll keep the pollen for another flower."
	p.step(RESULT,.18)

func _possible(d: Dictionary, item: Dictionary) -> bool:
	if _offered!=d.brush or _carried!=_offered or revision!=S.revision(d,side) or not W.free_hands(d):
		return false
	for option: Dictionary in S.crosses(d,side):
		if option.code==item.code and option.locus==item.locus:
			return true
	return false

func _contact(d: Dictionary) -> void:
	var p: RefCounted = yard.play
	if revision!=S.revision(d,side) or not W.free_hands(d) or d.rain.cast>=0:
		p.done = true
		return
	var item := choices[cursor]
	if _plan==CROSS and not _possible(d,item):
		_wait_for_bloom(d)
		return
	if _plan==LOOK or (_plan!=SOW and not S.ready(d,side)):
		_answer = S.hint(d,side)
		if S.ready(d,side) and not _answered:
			_answer = "A little whiff of %s."%B.detail(item.code,B.SCENT) if _phrase.is_empty() else "It’s listening…"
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
		if (_dust_offered!=available or _offered!=d.brush) and p._touch==p.NONE:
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
		if _plan!=SOW and S.ready(d,side) and _phrase.is_empty():
			yard.margins.stir(side)
			if _arg[1]!="look":
				p.cue("note",tip,2*side)
	if p.stage==REACH and not _phrase.is_empty():
		_sing(d,age)
	if age>=CONTACT and not _reached:
		_reached = true
		_contact(d)
	# Do not swallow a note if one frame straddles several beats.
	if age>=RELEASE and (_phrase.is_empty() or (_answered and age>=_beat_age)) and not p.failed:
		p.step(RESULT,.18)
	_tip = spot+Vector3.UP*.040 if _plan==SOW or tip.y<spot.y else tip
	if p.hands:
		var aim_hand := _tip
		if _plan==CROSS:
			var approach := spot+Vector3(-.105 if side==0 else .105, .49, -.22)
			aim_hand = GRAIN.cross_grip(_tip,approach)
			# Leave the final brush stroke to the bristles. Reverse the
			# bare fingertip offset used by reach.tend on its way in.
			aim_hand -= Vector3((-.010 if side==0 else .010)*brush,.005,.0)
		p.hands.tend(spot,aim_hand,effort,brush)
		if _plan==CROSS:
			# The twig reaches down to the flower. Keep the wrist above it
			# by easing out of the bare-handed crouch during the stroke.
			p.hands.crouch -= .75*effort
			p.hands._bow -= .26*effort
	# Both little beds are on the east lip of their respective channels.
	# Look in across the grassy side of the peg, clear of the sloping dam.
	var aim := Vector3(spot.x+(.040 if side==0 else .067),.395,spot.z-.058)
	var eye := Vector3(spot.x+(.553 if side==0 else .823),.638,spot.z+(1.650 if side==0 else 1.544))
	if _plan==CROSS:
		eye += Vector3(.31,.23,-.11)*effort
		aim.y += .094*effort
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
	var code: String = _carried if _plan==CROSS else choices[cursor].code
	grain.show_at(_plan.trim_prefix("sill_"),code,p.age,pos,target,G.season(yard.glen.record.state))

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
		if _plan==CROSS:
			return {"label":"Brush it on","text":"Use the %s pollen for one seed?"%S.label(d,_carried)}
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
			text = "For a cross here or back home." if S.both(d) else "For a cross with one of my flowers back home."
	elif use==CROSS:
		label = "Try this cross"
		top = "A little of both"
		var detail := B.detail(code,item.locus)
		match int(item.locus):
			B.SCENT:
				text = "Could its little one smell of %s?"%detail
			B.HABIT:
				text = "A new flower that opens to %s."%detail
			B.MARKS:
				text = "What if the petals had %s?"%detail
	elif use==LOOK and not _remember(d,use).is_empty():
		label = "Hum our tune"
		text = "Would you like to hear the frog’s song?"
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
