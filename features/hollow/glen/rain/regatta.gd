extends RefCounted
## Choose the paper and stamp, fold the corners, then follow the wake. The
## visible page is a rehearsal until the keel touches the live water.
const G := preload("res://features/hollow/glen/garden.gd")
const W := G.RAIN
const R := preload("res://features/hollow/glen/rain/runnels.gd")
const RACE := preload("res://features/hollow/glen/rain/race.gd")
const L := preload("res://features/hollow/glen/rain/landings.gd")
const STAMPS := ["First light","A little bell","Bright wings"]
const DYES := {"":"Petal ink","bilberry":"Bilberry","lilac":"Lilac","marigold":"Marigold"}
const FOLDS := ["Crease","Pinch","Lift the sides","Tuck"]
const HINT := ["Right down the middle.","Two corners make a bow.","Both sides at once.","This corner won’t quite stay in."]
const PAPER := 0
const EMBLEM := 1
const COLOUR := 2
const FOLD := 3
const READY := 4
const CAST := 5
const TRACK := 6
const MEET := 7
const DIVE := 8
const END := 9
var duet := preload("res://features/hollow/glen/rain/counterpoint.gd").new()
var yard: Node3D
var lane := -1
var side := 0
var lines := []
var dyes := []
var line := 0
var colour := 0
var emblem := 0
var folds := 0
var amount := .0
var _first := true
var _stamp := []
var _cast := -1
var _origin := Transform3D.IDENTITY
var _point := Vector3.INF
var _tow := false
var _landing := false

func begin(host: Node3D) -> void:
	yard = host
	var p: RefCounted = yard.play
	var d: Dictionary = yard.glen.record.state
	side = clampi(p.index,0,1)
	lane = RACE.sign_for(side)
	folds = 0
	amount = .0
	_tow = false
	_landing = false
	_point = Vector3.INF
	_origin = Transform3D.IDENTITY
	_stamp = []
	_cast = -1
	_first = d.rain.sketch.is_empty()
	if p.mode=="fold_skiff":
		lines = d.lines.keys()
		lines.erase(d.selected)
		lines.push_front(d.selected)
		dyes = [""]
		dyes.append_array(G.DYES.learned(d))
		line = 0
		emblem = 0
		colour = 0
		yard.desk.place(lane)
		yard.boat.show()
		_preview()
	elif p.mode in ["read_wake","welcome_skiff"]:
		if d.rain.cast>=0:
			_cast = d.rain.cast
			_stamp = d.rain.mark.duplicate()
			p.stage = MEET if p.mode=="welcome_skiff" else TRACK
			if p.mode=="welcome_skiff" and (p.expected!=_cast or _stamp[0]!=side or not W.waiting(d)):
				p.done = true
				return
		else:
			p.stage = END
	elif p.mode=="help_shape":
		yard.glen.pen.start(p.mode,true)
	elif p.mode=="play_splash":
		if d.rain.bank[0]<0 or d.rain.cast>=0 or not yard.skipper.begin(W.level(d.rain,0),G.season(d)):
			p.done = true
			return
		duet.begin(host)
		yard.glen.pen.start(p.mode,true)

func finish() -> void:
	duet.finish()
	yard.skipper.finish()
	yard.desk.hide()
	yard = null

func _preview() -> void:
	# As the central V deepens keep its keel rested on the raised midrib.
	yard.boat.transform = yard.desk.transform.translated_local(Vector3.UP*(.007+.014*smoothstep(.0,.25,amount)))
	yard.boat.fold(amount,lines[line],emblem,dyes[colour],.0)

func choose(dir: int) -> void:
	var p: RefCounted = yard.play
	if p.mode=="play_splash":
		duet.choose(dir)
		return
	if p.mode!="fold_skiff":
		return
	match p.stage:
		PAPER:
			line = posmod(line+dir,lines.size())
		EMBLEM:
			emblem = posmod(emblem+dir,STAMPS.size())
		COLOUR:
			colour = posmod(colour+dir,dyes.size())
		_:
			return
	_preview()
	p.cue("rustle",yard.boat.position,line+emblem)

func _start_fold() -> void:
	yard.play.step(FOLD)
	yard.play.paper_hands(true)
	yard.glen.pen.start("fold_skiff",true)

func press() -> void:
	var p: RefCounted = yard.play
	var d: Dictionary = yard.glen.record.state
	if p.stage==END:
		p.done = true
		return
	match p.mode:
		"help_shape":
			if p.stage==0:
				p.step(1)
			return
		"play_splash":
			duet.press()
			return
	match p.stage:
		PAPER:
			p.step(EMBLEM)
		EMBLEM:
			if dyes.size()>1:
				p.step(COLOUR)
			else:
				_start_fold()
		COLOUR:
			_start_fold()
		FOLD:
			if folds<4 and absf(amount-float(folds)*.25)<.001:
				folds += 1
				p.cooldown = .34
				p.cue("rustle",yard.boat.position,folds)
		READY:
			_stamp = [side,lines[line],emblem,dyes[colour]]
			_origin = yard.boat.transform
			p.step(CAST)
		TRACK:
			if W.under_way(d):
				if yard.race.phase<.46:
					yard.race.gust_at_bow()
					p.cooldown = .46
					p.cue("rustle",yard.boat.position,4)
			elif W.waiting(d):
				if W.free_hands(d) and p.mode=="fold_skiff":
					p.step(MEET)
				else:
					p.done = true
		MEET:
			if W.waiting(d) and W.free_hands(d) and d.rain.cast==_cast and d.rain.mark[0]==side:
				p.saved = false
				p.notice = ""
				p.step(DIVE)
			else:
				p.done = true

func _desk(delta: float) -> Dictionary:
	var p: RefCounted = yard.play
	if p.stage==FOLD:
		amount = move_toward(amount,float(folds)*.25,delta*.88)
		_preview()
		if amount>=1.0 and folds==4:
			p.step(READY)
			yard.glen.pen.start("fold_skiff",true)
	if p.hands:
		p.hands.creasing(yard.boat.transform,amount)
	var ends: Array = yard.boat.crease(mini(folds,3))
	var mid: Vector3 = ends[0].lerp(ends[1],.54)
	_point = yard.boat.transform*mid
	var shot: Dictionary = yard.boat.shot()
	var pose: Transform3D = yard.boat.transform
	# Leave space above the deck for the small selection arrows.
	var aim: Vector3 = pose*shot.aim
	var offset: Vector3 = shot.eye
	offset.x *= -float(lane)
	if p.hands:
		# The view lowers to the open side of the leaf while the
		# thumb holds the paper. The bow remains above the prompt.
		offset = Vector3(-float(lane)*.733,.387,.567)
		aim = pose*Vector3(float(lane)*.024,.133,.001)
	var eye: Vector3 = pose*offset
	return {"eye":aim+(eye-aim)*(1.44 if p.hands else 1.35),"aim":aim+Vector3.UP*.015,"fov":shot.fov+(13.0 if p.hands else 4.5)}

func _cast_off(delta: float,d: Dictionary) -> Dictionary:
	var p: RefCounted = yard.play
	var level := W.level(d.rain,side)
	var h := smoothstep(.19,1.08,p.age)
	var end := RACE.frame(side,level,0.0,yard.elapsed)
	var position := _origin.interpolate_with(end,h)
	position.origin += Vector3.UP*(.233*4.0*h*(1.0-h)+.052*smoothstep(.0,.18,p.age)*(1.0-h))
	if p.hands:
		p.hands.creasing(position,1.0,p.age)
	yard.boat.transform = position
	var flow := smoothstep(.0,.67,p.age)
	yard.rill.present(-float(d.rain.turn)*.5*R.MAX_ANGLE,flow if lane<0 else .0,flow if lane>0 else .0,W.level(d.rain,0),W.level(d.rain,1))
	yard.rill.travel(.0,true)
	yard.rill.trickle_only()
	if h>=1.0 and not p.saved and not p.failed:
		if p.save("rain_launch",side,_stamp):
			_cast = yard.glen.record.state.rain.cast
			yard.desk.hide()
			p.paper_hands(false)
			p.cue("water",end.origin,side)
			p.step(TRACK)
	# Track the last press from the same side of the mat, lifting over
	# the water only once the paper has left both hands.
	var lift := smoothstep(.18,.98,p.age)
	var start := _origin*Vector3(float(lane)*.024,.133,.001)
	var eye0 := _origin*Vector3(-float(lane)*.733,.387,.567)
	eye0 = start+(eye0-start)*1.44
	var aim := position.origin.lerp(start+Vector3.UP*.015,(1.0-lift)*(1.0-h))
	var eye := eye0.lerp(position.origin+Vector3(1.07*lane,1.37,.64),lift)
	eye += Vector3.UP*(.63*sin(PI*lift))
	return {"eye":eye,"aim":aim,"fov":lerpf(53.0,46.0,lift)}

func _ride(delta: float,d: Dictionary) -> Dictionary:
	var p: RefCounted = yard.play
	yard.settled(d,delta)
	var pose: Transform3D = yard.boat.transform
	var t: float = yard.race.phase
	if p.stage==TRACK and p.mode=="fold_skiff" and W.waiting(d):
		p.step(MEET)
	var bow: Vector3 = pose.origin
	# Match the last shot on the launch, then look up through the arch as
	# the boat crosses the shadow line. A deliberate cut keeps the lens from
	# passing through the wood as it reverses direction. Return along the
	# inside shoulder, keeping the little landing visible beyond the bow.
	var reveal := smoothstep(.20,.47,t)
	var catch := smoothstep(.51,.87,t)
	var eye := bow+Vector3(1.07*lane,1.37,.64)
	var point := bow+Vector3.UP*.031
	var zoom := 46.0
	if t>=.106:
		var wide := Vector3(1.36*lane,.93,-6.20)
		eye = wide.bezier_interpolate(Vector3(.72*lane,.89,-6.28),
			Vector3(.062*lane,1.13,-5.91),Vector3(.30*lane,1.21,-5.45),reveal)
		var framing := smoothstep(.187,.38,t)
		var ahead := Vector3(1.09*lane,.608,-4.160)
		point = ahead.lerp(point,framing)
		zoom = lerpf(54.0,46.0,reveal)
	eye = eye.lerp(Vector3(1.76*lane,.90,-4.85),catch)
	point += Vector3(0,-.129,.365)*catch
	_point = yard.boat.transform*yard.boat.seat_pose().origin
	var jump := smoothstep(.61,.78,t)
	zoom = lerpf(zoom,42.0,jump)
	var line := R.water_mark(lane,W.level(d.rain,side))
	point = point.lerp(line+Vector3.UP*.13,catch*.42)
	if t>.38 and not _tow:
		p.cue("water",line,2)
		_tow = true
	if t>.74 and not _landing:
		if p.mode=="fold_skiff" and _first and t<.986:
			p.cue("open",bow)
		_landing = true
	return {"eye":eye,"aim":point,"fov":zoom}

func _greet(d: Dictionary) -> Dictionary:
	var p: RefCounted = yard.play
	var level := W.level(d.rain,side)
	var gaze := Vector3(lane*1.76,.84,-4.86)
	var t: float = p.age if p.stage==DIVE else 4.8+p.age
	var elapsed: float = yard.race.greeting(_stamp,level,t,gaze)
	if elapsed>=.0 and p.stage==DIVE and not p.saved and not p.failed:
		if p.save("rain_greet",side,_cast):
			p.cue("water",RACE.dive_point(lane,level),1)
	if elapsed>=2.32 and p.stage==DIVE:
		p.step(END)
	var face: Vector3 = yard.frog.head()
	var bench: Vector3 = yard.landings.frog_stump(lane)
	var first := smoothstep(.0,.80,t)
	var leap := smoothstep(1.40,2.62,t)
	var close := Vector3(.35*lane,.85,-5.22)
	var eye := gaze.lerp(close,first)
	eye = eye.lerp(Vector3(.27*lane,1.10,-5.02),leap)
	var p0 := Vector3(lane*1.11,R.water_mark(lane,level).y+.09,-5.72)
	var aim := p0.lerp(bench+Vector3.UP*.073,first)
	aim = aim.lerp(face,.27+.62*leap)
	return {"eye":eye,"aim":aim,"fov":lerpf(36.0,42.0,leap)}

func _shape(d: Dictionary) -> Dictionary:
	var p: RefCounted = yard.play
	var growth := .0
	if p.stage==1:
		growth = smoothstep(.16,2.23,p.age)
		if growth>=1.0:
			if p.save("rain_bank",side):
				p.cue("plant",L.shape_tip(lane,1.0))
				p.step(END)
	elif p.stage==END:
		growth = 1.0
	var left := growth if lane<0 else float(d.rain.bank[0]>=0)
	var right := growth if lane>0 else float(d.rain.bank[1]>=0)
	yard.landings.present(W.level(d.rain,0),W.level(d.rain,1),left,right)
	var poses: Array[Transform3D] = []
	for i in 2:
		var frame: Transform3D = yard.landings.helper_pose(lane,i,growth)
		var lead := 1.0-smoothstep(.17,.80,growth)
		# Start shoulder to shoulder. As the wick grows the pair turn onto
		# the same slope. Mirror the starting order with the new approach
		# so neither has to cross through the other in the west.
		frame.origin.x += lane*lead*.12*(1 if i else -1)
		frame.origin.z += lead*(.085 if i else -.085)
		var below: float = yard.landings.helper_floor(lane,Vector2(frame.origin.x,frame.origin.z),growth)
		frame.origin.y = below+L.SOLE_HEIGHT
		poses.append(frame)
	# A pair at different heights meet over the same portion of soil.
	# Sample the mound at the feet, so each shell tilts with its slope.
	var meeting := poses[0].origin.lerp(poses[1].origin,.50)
	meeting.x += .083*lane*smoothstep(.05,.52,growth)
	for i in 2:
		var at := poses[i].origin
		var tangent := (meeting-at).slide(Vector3.UP).normalized()
		var p0 := Vector2(at.x,at.z)
		var dx := Vector2(.045,0.0)
		var dz := Vector2(0.0,.045)
		var bank = yard.landings
		var sy: float = bank.helper_floor(lane,p0-dx,growth)-bank.helper_floor(lane,p0+dx,growth)
		var sz: float = bank.helper_floor(lane,p0-dz,growth)-bank.helper_floor(lane,p0+dz,growth)
		var up := Vector3(sy,.09,sz).normalized()
		var pose := Basis.looking_at(-tangent.slide(up).normalized(),up)
		# A bevel can be higher just beyond the climbing feet. Pitch the
		# face up over it rather than pushing the nose into the new sand.
		var snout := at+pose*Vector3(0,.024,.082)
		var sill: float = bank.helper_floor(lane,Vector2(snout.x,snout.z),growth)
		var tip := clampf(atan2(sill+.016-snout.y,.082),0.,.66)
		poses[i].basis = pose*Basis(Vector3.RIGHT,-tip)
		poses[i] = yard.global_transform*poses[i]
	var action := sin(PI*growth)
	yard.beetles.helper_pose(yard.elapsed,poses,action,yard.to_global(meeting))
	_point = yard.to_local(yard.beetles.mark(0,"harness"))
	# Stay on the open side. Follow the working feet rather than the
	# breathing shell, with the tip just beyond them in the frame.
	var target := yard.to_local(poses[0].origin.lerp(poses[1].origin,.50))
	target.y += .018-.058*growth
	target.z += .015
	var eye := target+Vector3(.95*lane,.85,-.51)*(.84+.29*growth)
	return {"eye":eye,"aim":target,"fov":38.0}

func _look(d: Dictionary) -> Dictionary:
	var level := W.level(d.rain,side)
	var aim := R.water_mark(lane,level)+Vector3(.13*lane,.048,.0)
	return {"eye":aim+Vector3(-.95*lane,1.05,-1.32),"aim":aim,"fov":44.0}

func advance(delta: float,d: Dictionary) -> Dictionary:
	var p: RefCounted = yard.play
	if p.mode=="help_shape":
		return _shape(d)
	if p.mode=="play_splash":
		return duet.advance(delta,d)
	if p.stage<=READY:
		return _desk(delta)
	if p.stage==CAST:
		return _cast_off(delta,d)
	if p.stage==TRACK or p.stage==MEET:
		return _ride(delta,d)
	if p.stage==DIVE or p.stage==END and not _stamp.is_empty():
		return _greet(d)
	return _look(d)

func _choice(text: String,at: int,total: int,shade := Color("a8b367")) -> void:
	var p: RefCounted = yard.play
	p.tabs.update_slip(text,at,total,shade,yard.glen.card._mode,p.cycle)

func words(delta: float,lens: Camera3D) -> Dictionary:
	var p: RefCounted = yard.play
	var d: Dictionary = yard.glen.record.state
	var ask := ""
	var text: String = p.notice
	if p.stage==END:
		if text=="":
			text = "Not quite enough to lift the wood." if d.rain.lift[side]<0 else "There’s my little landing."
			if not W.free_hands(d):
				text = "I’ll come back with both hands free."
		return {"label":"Back to shore","text":text}
	if p.mode=="help_shape":
		if p.stage==0:
			ask = "Work together"
			text = "A little beach here." if side==0 else "A path down to the cuttings."
			p.pointer(delta,lens,_point)
		return {"label":ask,"text":text}
	if p.mode=="play_splash":
		return duet.words(delta,lens)
	match p.stage:
		PAPER:
			_choice(G.title(d,lines[line]),line,lines.size())
			ask = "Take this sheet"
			text = "I can see the flower in the paper."
		EMBLEM:
			_choice(STAMPS[emblem],emblem,STAMPS.size(),Color("d99072"))
			ask = "Mark the bow"
			text = "I’ll know this one when it comes back."
		COLOUR:
			_choice(DYES[dyes[colour]],colour,dyes.size(),Color("a589bd"))
			ask = "Use this ink"
			text = "A drop from my flower press."
		FOLD:
			if folds<4:
				ask = FOLDS[folds]
				text = HINT[folds]
				p.pointer(delta,lens,_point)
		READY:
			ask = "Let it go"
			text = "Under the root and out the other side."
			p.pointer(delta,lens,_point)
		TRACK:
			if W.under_way(d):
				if yard.race.phase<.46:
					ask = "Blow"
				text = "There it goes!" if yard.race.lap>0 else "A puff of wind might help."
				if .106<=yard.race.phase and yard.race.phase<.40:
					text = ""
				elif yard.race.phase>=.73:
					text = "Oh, look at them pull!"
				elif yard.race.phase>=.695:
					text = ""
				elif yard.race.phase>=.62:
					text = "Who’s climbing in?"
				elif yard.race.phase>=.46:
					text = "Wait. It’s turning."
			else:
				ask = "Back to shore"
				text = "I can meet it on the edge of the still pool." if side==0 else "I can meet it by the nursery run."
		MEET:
			ask = "Say hello"
			text = "That’s my corner! Somebody’s stitched it up."
		DIVE:
			if not p.saved:
				text = ""
	return {"label":ask,"text":text}
