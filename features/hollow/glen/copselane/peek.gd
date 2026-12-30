extends RefCounted
## A wrong guess lets Chibi hear the rustle at the other leaf. Only a real
## look at the prints or a nose against the paper creates a lasting memory.
const NEST := preload("res://features/hollow/glen/copselane/nook.gd")
const WAY := NEST.WAY
const S := NEST.SCENT
const B := S.B
const LINES := NEST.GARDEN.RAIN.SILL
const PRESS := NEST.PRESS
const LISTEN := 0
const LIFT := 1
const PRINTS := 2
const BROWSE := 3
const SHARE := 4
const FAMILIAR := 5
const ANSWER := 6
const CONTACT := .86
const FACE := Vector3(.0,.64,-.58)

var yard: Node3D
var nook: NEST
var side := 0
var packet := 0
var packets: Array[String] = []
var word := ""
var answer := ""
var _day := -1
var _side := -1
var _night := false
var _met := false
var _wrong := false
var _touched := false
var _turned := false
var _locked := false
var _age := .0
var _hold := .0
var _open := .0
var _gift := .0
var _distance := INF
var _held := Vector3.ZERO
var touch_gap := INF
var _sniff := .0
var _sneeze := .0

func begin(host: Node3D) -> void:
	yard = host
	nook = yard.nook
	var p: RefCounted = host.play
	var d: Dictionary = host.glen.record.state
	_day = int(d.minute/S.H.DAY)
	_side = WAY.side(d)
	_night = S.awake(d)
	_met = S.today(d)
	if not WAY.can_look(d) or p.index!=_side or p.expected!=[_day,_night]:
		p.done = true
		return
	nook.begin(d)
	packets.clear()
	packet = 0
	side = 0
	word = ""
	answer = ""
	_wrong = false
	_turned = false
	_touched = false
	_locked = false
	_age = .0
	_hold = .0
	_open = .0
	_gift = .0
	_distance = INF
	touch_gap = INF

func finish() -> void:
	if nook:
		nook.finish()
	nook = null
	yard = null
	packets.clear()

func turning() -> bool:
	return is_instance_valid(yard) and yard.play.stage in [LISTEN,BROWSE]

func choose(dir: int) -> void:
	if not turning() or dir==0:
		return
	if yard.play.stage==LISTEN:
		side = posmod(side+dir,2)
	else:
		packet = posmod(packet+dir,packets.size())
		nook.pages.print_line(packets[packet])
		yard.play.cue("rustle",nook.position+nook.pages.position,packet)

func _same_walk(d: Dictionary) -> bool:
	return int(d.minute/S.H.DAY)==_day and S.awake(d)==_night and WAY.can_look(d) \
		and yard.glen.record.owns() and not yard.glen.day.away

func _browse(d: Dictionary) -> void:
	var p: RefCounted = yard.play
	if _met or S.today(d):
		p.step(FAMILIAR,.42)
		var old := S.current(d)
		if not old.is_empty():
			answer = "You still smell %s on my fingers." % B.detail(old.code,B.SCENT)
		return
	packets.clear()
	# Every seed stays in the book. A pressed copy is all the little
	# visitor needs. Include names and keep the current selection first.
	var first: String = d.selected
	if d.lines.has(first):
		packets.append(first)
	for code: String in d.lines:
		if code!=first:
			packets.append(code)
	if packets.is_empty():
		p.done = true
		return
	packet = 0
	nook.pages.print_line(packets[packet])
	p.step(BROWSE,.52)

func press() -> void:
	var p: RefCounted = yard.play
	var d: Dictionary = yard.glen.record.state
	if not _same_walk(d):
		p.done = true
		return
	match p.stage:
		LISTEN:
			_wrong = _night and side!=_side
			_touched = false
			_turned = false
			p.step(LIFT,1.29)
		PRINTS,FAMILIAR,ANSWER:
			p.done = true
		BROWSE:
			word = packets[packet]
			if not S.eligible(d,word):
				p.done = true
				return
			_age = .0
			_locked = false
			p.step(SHARE,2.23)

func _rustling(p: RefCounted) -> void:
	_hold = .0
	_open = .0
	var age: float = p.age
	if p.stage==LIFT:
		_hold = smoothstep(.01,.38,age)
		_open = smoothstep(.38,.98,age)
		if _wrong:
			_open *= 1.-smoothstep(.93,1.36,age)
			_hold *= 1.-smoothstep(1.34,1.61,age)
		if _open>.18 and not _turned:
			_turned = true
			p.cue("rustle",nook.position+nook.leaves.bed(side),side)
		elif _wrong and age>1.03 and not _touched:
			_touched = true
			p.cue("rustle",nook.position+nook.leaves.bed(_side),1+_side)
	elif p.stage==PRINTS:
		_open = 1.
		_hold = 1.
	elif p.stage in [BROWSE,SHARE,ANSWER,FAMILIAR]:
		_open = 1.
		_hold = 1.-smoothstep(.0,.33,age) if p.stage in [BROWSE,FAMILIAR] else .0

func _find(d: Dictionary) -> void:
	var p: RefCounted = yard.play
	if _wrong:
		if p.age>1.63:
			side = _side
			p.step(LISTEN,.23)
		return
	if not _night:
		if p.age>.80 and not _touched:
			_touched = true
			if not S.seen(d) and not p.save("maple_look"):
				return
			answer = "Warm little prints. I’ll come back at dusk."
			if not S.current(d).is_empty():
				answer = "A tiny heel, and here’s the little toe. Sleep tight, little one."
		if p.age>1.21:
			p.step(PRINTS,.24)
	elif p.age>1.43:
		_browse(d)

func _response(code: String,t: float) -> void:
	# These are small answers to the scent, independent of colour and shape.
	# The strong honey note brings a sneeze. Berry gets a second little sniff.
	var pulse := smoothstep(.10,.26,t)*(1.-smoothstep(.30,.50,t))
	var double := smoothstep(.65,.8,t)*(1.-smoothstep(.93,1.28,t))
	match B.gene(code,B.SCENT):
		0:
			answer = "My clover smells like home to you, too."
			_sniff = maxf(_sniff,.85*pulse)
		1:
			answer = "Achoo! That's a lot of honey for one tiny nose."
			_sneeze = smoothstep(.20,.29,t)*(1.-smoothstep(.33,.62,t))
		2:
			answer = "You sit so still when you smell the evening."
			_sniff *= .75
		3:
			answer = "Mmm. Vanilla. It makes me think of breakfast."
			_sniff = maxf(_sniff,pulse*.61+double*.42)
		4:
			answer = "Another sniff? Oh, you like the berries."
			_sniff = maxf(_sniff,maxf(pulse,double))
		_:
			answer = "Sweet hay. Shall I tuck you in?"
			_sneeze = double*.31

func _face(p: RefCounted) -> void:
	_sniff = .0
	_sneeze = .0
	var lifted := NEST.pair(side,_open)
	if _night:
		var amount := nook.rustle()*.17
		if _wrong and p.stage==LIFT:
			amount += .29*smoothstep(.86,1.13,p.age)*(1.-smoothstep(1.13,1.48,p.age))
		lifted[_side] += amount*(1.-lifted[_side])
		if p.stage in [SHARE,ANSWER]:
			_sniff = smoothstep(.45,.74,_age)*(1.-smoothstep(.93,1.19,_age))
			_response(word,_age-CONTACT)
		elif p.stage==FAMILIAR:
			_sniff = .4+.35*sin(7.*p.age)
	var show := _open if side==_side and _night else .0
	var focus := FACE.lerp(Vector3(.0,.15,-.48),_gift)
	var roll := .0
	if p.stage in [BROWSE,FAMILIAR]:
		roll = smoothstep(.15,.63,p.age)
	elif p.stage in [SHARE,ANSWER]:
		roll = 1.
	nook.mood(lifted,show,_sniff,_sneeze,focus,side if p.stage==LISTEN else -1,roll)

func _open_book(p: RefCounted) -> void:
	var draw: bool = p.stage in [BROWSE,SHARE,ANSWER]
	nook.pages.visible = draw and (p.stage!=BROWSE or p.age>.21)
	if not nook.pages.visible:
		return
	# Turn the pressed flower toward the actual nose. The flower remains
	# attached to the paper throughout the advance and retreat.
	var where := nook.nose()
	var left := 1. if side==0 else -1.
	var turn := Basis(Vector3.UP,0. if side==0 else PI)
	var frame := Basis(Vector3.BACK,-left*(.31-.18*_gift))*Basis(Vector3.RIGHT,.08+.54*_gift)*turn
	var arrive := smoothstep(.21,.61,p.age) if p.stage==BROWSE else 1.
	var rest := Vector3(left*.065,.346,-.50).lerp(Vector3(left*.15,.218,-.512),arrive)
	# The paws and cheeks are behind the nose. Tilt the spine away
	# from the cheek and hold still when the little one draws back.
	if not _locked:
		_held = where+Vector3(.0,-.0018,-.0022)
	var meet := _held
	var flower := rest.lerp(meet,_gift)
	nook.pages.transform = Transform3D(frame,flower-frame*PRESS.flower())
	_distance = where.distance_to(nook.pages.transform*PRESS.flower())

func _gesture(p: RefCounted) -> void:
	# Chibi faces +Z. Her right hand is the one on the viewer's right.
	var right := Vector3(-.109,.174,-.47)
	var left := Vector3(.109,.174,-.47)
	var targets: Array[Vector3] = [right,left]
	var weights := Vector2(.51,.51)
	var mark := nook.leaves.grip(side)
	var lower := _hold*(1.-_open)
	if nook.pages.visible:
		for k in 2:
			var hand := k if side==0 else 1-k
			targets[k] = nook.pages.transform*PRESS.hold(hand,side)
		weights = Vector2.ONE
		lower = .24+.33*_gift
	else:
		targets[1-side] = mark
		weights[1-side] = lerpf(.53,1.,_hold)
	var gaze := nook.leaves.bed(side)
	if _night and nook.hedgehog.visible:
		gaze = nook.nose()
	for i in 2:
		targets[i] += nook.position
	p.hands.maple(nook.position+gaze,targets,weights,lower,nook.pages.visible,_gift,side)

func _after(d: Dictionary,p: RefCounted) -> void:
	if p.stage==LIFT and not p.failed:
		_find(d)
	elif p.stage==SHARE and not p.failed:
		if _age>=CONTACT and not _locked:
			touch_gap = _distance
			_locked = true
			if touch_gap>.004 or not S.eligible(d,word):
				p.done = true
				return
			if not p.save("maple_scent",side,word):
				return
			p.cue("brush",nook.position+nook.nose(),B.gene(word,B.SCENT))
		if _age>=2.25 and p.saved:
			p.step(ANSWER,.20)

func advance(delta: float,d: Dictionary) -> Dictionary:
	var p: RefCounted = yard.play
	if not _same_walk(d) or not nook.visit or p.done:
		p.done = true
		return {"eye":nook.position+Vector3(1.5,1.,.21),"aim":nook.position,"fov":52.}
	if p.stage in [SHARE,ANSWER]:
		# Sample actual touch even when a frame spans the entire hold.
		# Allow the reaction and retreat to start on the next frame.
		_age = _age + delta if _locked else minf(CONTACT,_age+delta)
		# A stronger scent makes Chibi draw the page away before the
		# sneeze. Hold it a little longer for a quiet second sniff.
		var retreat := .30 if B.gene(word,B.SCENT)==1 else .71
		_gift = smoothstep(.03,CONTACT,_age)*(1.-smoothstep(CONTACT+.02,CONTACT+retreat,_age))
	_rustling(p)
	_face(p)
	_open_book(p)
	_gesture(p)
	_after(d,p)
	# Sit just outside the two leaves. Keep the hand, page and animal in
	# profile without putting the controls over the bottom of the book.
	var side_lit := 1. if _side==0 else -1.
	var focus := smoothstep(.3,1.1,_open) if side==_side and _night else .0
	var eye := Vector3(1.48*side_lit,1.21,-1.085).lerp(Vector3(1.28*side_lit,.906,-.858),focus)
	# Let the page turn into view before drawing close to the animal.
	var read_page := nook._last_roll*(1.-.63*_gift)
	eye += Vector3(.093*side_lit,.24,-.073)*read_page
	var aim := Vector3(.0,.321,-.25).lerp(Vector3(side_lit*.111,.302,-.286),focus)
	return {"eye":nook.position+eye,"aim":nook.position+aim,"fov":lerpf(45.,49.,focus)}

func words(_delta: float,_lens: Camera3D) -> Dictionary:
	var p: RefCounted = yard.play
	var title := ""
	var text := ""
	match p.stage:
		LISTEN:
			var which := "Left leaf" if side==0 else "Right leaf"
			p.tabs.update_slip(which,side,2,Color("c98252"),yard.glen.card._mode,p.cycle)
			title = "Lift an edge"
			text = "Which one moved?" if _night else "Two sets of prints. One set goes in."
			if _wrong:
				text = "There! The other stem just bobbed."
		LIFT:
			if _wrong and p.age>.71:
				text = "Only moss. Wait…"
			elif _night and _open>.67:
				text = "Hello, little nose."
		PRINTS,FAMILIAR,ANSWER:
			text = answer
			title = "Goodnight" if _night else "Stand up"
		BROWSE:
			var code: String = packets[packet]
			var paint: Color = PRESS.GRAIN.DARK[B.gene(code,B.MARKS)]
			var label := LINES.label(yard.glen.record.state,code)
			p.tabs.update_slip(label,packet,packets.size(),paint,yard.glen.card._mode,p.cycle)
			text = "This page still smells of %s."%B.detail(code,B.SCENT)
			title = "Share the scent"
		SHARE:
			if _locked:
				text = answer
	return {"label":title,"text":text}
