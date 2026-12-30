extends RefCounted
## Stem, stone and moss share one pair of hands. The wet fronts and floating
## landings follow the exact old and new amounts held by the adventure.
const G := preload("res://features/hollow/glen/garden.gd")
const W := G.RAIN
const R := preload("res://features/hollow/glen/rain/runnels.gd")
const CHOICE := ["Still pool","A quiet trickle","Half and half","A quick run","Nursery run"]
const PUSH := .67
const UNROLL := .56
const POUR := 1.56
var yard: Node3D
var before := {}
var dial := 0
var view := .0
var _at := -1
var _point := Vector3.INF
var _wet_sound := false
var _watered := 0

func begin(host: Node3D) -> void:
	yard = host
	var p: RefCounted = yard.play
	before = yard.glen.record.state.rain.duplicate(true)
	dial = int(before.turn)
	view = float(dial)
	_wet_sound = false
	_watered = 0
	_at = 1 if p.index == 5 else -1
	_point = Vector3.INF
	if p.mode != "turn_pebble":
		yard.glen.pen.start(p.mode,true)

func finish() -> void:
	before.clear()
	yard = null

## The spring and the leaf are within reach of each other. Leave the
## decision to the player without replaying the wider approach between them.
func follow_on() -> Dictionary:
	var p: RefCounted = yard.play
	if not p.saved or p.failed or p.stage!=2 or p.mode not in ["lean_leaf","fill_leaf"]:
		return {}
	var d: Dictionary = yard.glen.record.state
	if p.mode=="lean_leaf" and d.rain.lift!=[-1,-1]:
		return {}
	var next := "fill_leaf" if p.mode=="lean_leaf" else "lean_leaf"
	for offer: Dictionary in yard.STOPS.entries(d,"rain_leaf"):
		if offer.verb==next:
			return offer
	return {}

func choose(dir: int) -> void:
	var p: RefCounted = yard.play
	if p.mode!="turn_pebble" or p.stage!=0:
		return
	var target := clampi(dial+dir,-2,2)
	if dial!=target:
		dial = target
		p.cue("rustle",R.STONE_CENTRE,2+dial)

func press() -> void:
	var p: RefCounted = yard.play
	if p.stage>=2:
		var offer := follow_on()
		if not offer.is_empty():
			p.turn_to(offer)
			return
		p.done = true
		return
	if p.stage>0:
		return
	if p.mode=="turn_pebble" and dial==before.turn:
		p.done = true
		return
	p.step(1)

func _lean(delta: float,d: Dictionary) -> Dictionary:
	var p: RefCounted = yard.play
	var t: float = p.age-PUSH if p.stage else -1.0
	if p.stage==1 and t>=.0 and not p.saved:
		var into := W.SILL.spills(d,W.split(before.turn,before.moss>=0),W.DEEP)
		if p.save("rain_tip",before.turn):
			_watered = (1 if into[0]>0 else 0) | (2 if into[1]>0 else 0)
			yard.margins.spill(into)
			p.cue("water",yard.leaf.tip())
	if p.stage and not p.failed:
		yard.tipping(yard.glen.record.state,before,t,delta)
		if t>1.31 and not _wet_sound:
			_wet_sound = true
			p.cue("water",R.pool_landing(1 if before.turn>0 else -1,.4),3)
		if t>=2.73 and p.stage==1:
			p.stage = 2
			p.cooldown = .14
	else:
		yard.settled(d,delta)
	var strength: float = smoothstep(p.hands.arrive()*.52,p.hands.arrive(),p.time) * (1.0-smoothstep(1.28,1.95,t))
	var bend := smoothstep(-.59,-.05,t)*(1.0-smoothstep(1.07,1.7,t))
	p.hands.stem(strength,bend)
	_point = yard.handle.stem_hold().origin
	# Turn from a clear three-quarter portrait onto the whole fork.
	var track := smoothstep(.16,1.69,t)
	var first := Vector3(-1.93,1.32,-.28)
	var aim := Vector3(.0,.637,.25)
	var end := Vector3(.0,.07,-4.59)
	var eye := first.bezier_interpolate(Vector3(-2.6,1.9,-.4),Vector3(-2.5,3.2,-1.06),
		Vector3(-1.41,3.22,-1.54),track)
	aim = aim.lerp(end,track)
	var fov := lerpf(45.0,55.0,track)
	if _watered:
		# Follow overflow only when it reaches a newly sown plant. Cross
		# above the paper passage, then ease down towards the damp soil.
		var both := _watered==3
		var target: Vector3 = yard.margins.anchor(0 if _watered==1 else 1)
		if both:
			target = target.lerp(yard.margins.anchor(0),.5)
		var over := smoothstep(.90,2.72,t)
		var high := Vector3(.24,2.30,1.47) if both else Vector3(.72,1.28,.87)
		eye = eye.lerp(target+high,over)
		aim = aim.lerp(target+Vector3(0,.072,.12),smoothstep(.99,2.66,t))
		fov = lerpf(fov,43.0 if both else 38.0,over)
	return {"eye":eye,"aim":aim,"fov":fov}

func _turn(delta: float,d: Dictionary) -> Dictionary:
	var p: RefCounted = yard.play
	view = move_toward(view,float(dial),delta*5.3)
	if p.stage==1 and is_equal_approx(view,float(dial)) and p.age>=.32:
		if p.save("rain_turn",dial):
			p.cue("plant",R.STONE_CENTRE,5)
			p.step(2)
	yard.bed(d,view,Vector2.ZERO,W.level(d.rain,0),W.level(d.rain,1),-1.)
	yard.watch(d,false)
	_point = yard.handle.grip(_at)
	var a: float = smoothstep(.11,p.hands.arrive(),p.time)
	a *= (1.0-smoothstep(.0,.34,p.age)) if p.stage==2 else 1.0
	p.hands.stone(_point,a,true)
	var side := float(_at)
	return {"eye":Vector3(.72*side,1.45,-3.49),"aim":Vector3(.4*side,.52,-1.814),"fov":42.0}

func _moss(delta: float,d: Dictionary) -> Dictionary:
	var p: RefCounted = yard.play
	var t: float = p.age-UNROLL if p.stage==1 else (2.0 if p.stage==2 else -1.0)
	if p.stage==1 and t>=.0 and not p.saved:
		if p.save("rain_moss"):
			p.cue("rustle",R.WICK_BASIN)
	var stretch := smoothstep(.0,1.17,t)
	yard.wick.show()
	yard.wick.present(stretch,.0,-signi(before.turn),yard._season)
	yard.wick.advance(delta,G.hour(d))
	var a: float = smoothstep(.12,p.hands.arrive(),p.time)*(1.0-smoothstep(.14,.58,t))
	_point = yard.wick.position+yard.wick.grip_pose().origin
	p.hands.stone(_point,a,false)
	if p.stage==1 and t>1.41:
		p.step(2)
	var roll: Vector3 = yard.wick.position+yard.wick.tip()
	return {"eye":Vector3(-.34,1.68,-3.46),"aim":Vector3(-.27,.43,-1.93).lerp(roll+Vector3.UP*.05,.48*stretch),
		"fov":40.0}

func _bath(delta: float,d: Dictionary) -> Dictionary:
	var p: RefCounted = yard.play
	if p.stage==1 and p.age>.67 and not p.saved:
		if before.look<0:
			p.save("rain_look")
		else:
			p.notice = "Two feet. One cup. Still a very tight fit."
		# A repeat visit has no new ledger command, but still only one splash.
		p.saved = before.look>=0 or p.saved
	if p.stage==1 and p.age>=1.016 and not _wet_sound:
		_wet_sound = true
		p.cue("water",yard.CUP,3)
	if p.stage==1 and p.age>=1.65:
		p.step(2)
	var seen := clampf(p.age/1.52,.0,1.0) if p.stage==1 else (1.0 if p.stage>=2 else .0)
	yard.watch(d,true,seen)
	_point = yard.frog.head()+yard.CUP
	return {"eye":Vector3(-.95,.64,-3.31).lerp(Vector3(-.89,.617,-3.21),seen),
		"aim":yard.CUP+Vector3.UP*.155,"fov":25.5}

func advance(delta: float,d: Dictionary) -> Dictionary:
	match yard.play.mode:
		"lean_leaf":
			return _lean(delta,d)
		"turn_pebble":
			return _turn(delta,d)
		"lay_wick":
			return _moss(delta,d)
		"fill_leaf":
			return _bowl(delta,d)
	return _bath(delta,d)

func _bowl(delta: float,d: Dictionary) -> Dictionary:
	var p: RefCounted = yard.play
	var t: float = p.age-POUR if p.stage else -1.8
	if p.stage==1 and t>=0.0 and not p.saved:
		if p.save("rain_bowl"):
			p.cue("water",yard.bowl.position)
	var carry := smoothstep(-1.32,-.33,t)*(1.0-smoothstep(1.32,2.34,t))
	var grip: float = smoothstep(.25,p.hands.arrive(),p.time)*(1.0-smoothstep(2.28,2.66,t))
	var step := smoothstep(-1.15,-.36,t)*(1.0-smoothstep(1.46,2.24,t))
	var seat := smoothstep(-1.56,-1.07,t)*(1.0-smoothstep(1.99,2.58,t))
	yard.leaf.present(smoothstep(.09,1.17,t),.0,yard._season,seat)
	yard.leaf.advance(delta,G.hour(d))
	yard.handle.follow_stem(yard.leaf.grip_pose())
	yard.handle.step_at(smoothstep(-1.42,-.86,t)*(1.0-smoothstep(2.08,2.54,t)))
	p.hands.step_up(step,1.21*sin(PI*step),delta)
	var swing := smoothstep(-.36,.21,t)*(1.0-smoothstep(.79,1.32,t))
	var tilt: float = yard.leaf.pour_tilt()*swing
	var high: Transform3D = yard.leaf.pour_pose()
	var home: Transform3D = yard.BOWL_HOME
	var handle: Vector3 = yard.bowl.grip_pose().origin
	var low := home*handle
	var target := high*handle
	# Sit the bowl at the handle, not its centre. Bend the legs while
	# lifting so the water stays horizontal until it reaches the spout.
	var hold := low.lerp(target,step)
	hold.y = lerpf(low.y,target.y,carry)
	var axes := Basis(Vector3.UP,lerpf(.50,.60,carry))*Basis(Vector3.RIGHT,tilt)
	var frame := Transform3D(axes,hold-axes*handle)
	yard.dipping(d,frame,tilt,t,delta)
	_point = hold
	p.hands.scoop(frame,grip,carry)
	if t>=2.66 and p.stage==1:
		p.stage = 2
	var aim := Vector3(.49,.50,.27).lerp(Vector3(.49,.73,-.07),carry)
	return {"eye":Vector3(1.65,1.24,-1.52),"aim":aim,"fov":43.0}

func words(delta: float,lens: Camera3D) -> Dictionary:
	var p: RefCounted = yard.play
	if p.stage==2:
		var offer := follow_on()
		return {"label":offer.get("label","All done"),"text":p.notice}
	var label := ""
	var words := ""
	if p.stage==0:
		if p.mode!="turn_pebble":
			p.pointer(delta,lens,_point)
		match p.mode:
			"lean_leaf":
				label = "Push"
				words = "Half the rain for each little pool." if before.turn==0 else ("Left, into the still pool." if before.turn<0 else "Right, past the nursery.")
				var into := W.SILL.spills(yard.glen.record.state,W.split(before.turn,before.moss>=0),W.DEEP)
				if into[0]>0 and into[1]>0:
					words = "Both little gardens will get a drink."
				elif into[0]>0:
					words = "Over the brim, into the shady patch."
				elif into[1]>0:
					words = "Over the brim, into the sunny patch."
			"fill_leaf":
				label = "Pour"
				words = "This one always has a little spring water left."
			"turn_pebble":
				var flow := W.split(dial,before.moss>=0)
				p.tabs.update_slip(CHOICE[dial+2],dial+2,5,Color("69b4a2"),yard.glen.card._mode,p.cycle)
				label = "Set the stone" if dial!=before.turn else "Leave it"
				words = "Still pool  %d     ·     Nursery  %d"%[flow[0],flow[1]]
			"lay_wick":
				label = "Unroll"
				words = "Even a single drop will creep across this moss."
			"small_bath":
				label = "Watch"
				words = "Was that a toe?"
	return {"label":label,"text":words}
