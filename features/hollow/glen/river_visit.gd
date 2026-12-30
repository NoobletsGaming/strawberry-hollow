extends RefCounted
## An unhurried visit on the western shore. The player chooses each
## gesture. No material or crossing changes until the last knot is tied.
const STOPS := preload("res://features/hollow/glen/river_stops.gd")
const FIX := STOPS.FIX
const MAP := STOPS.M
const DRIFT := STOPS.DRIFT
const G := STOPS.G
const PRESS := preload("res://features/hollow/glen/bridge_press.gd")
const PARTS := [0.0,.26,.84,1.0]
const BLOOM := [0.0,.21,.73,1.0]
const STEPS := [["Turn the rails","Lay the planks","Tie the cord"],["Plant together","Call the roots","Open the bloom"]]
const FEEL := [["My little fork fits the first rail.","Eleven boards, here we go.","One good knot should hold us."],
	["I’ll put mine here. You take the other bank.","The two tips are looking for each other.","Cress   ·   There! Give them a little breath."]]
var bank: Node3D
var glen: Node3D
var mode := ""
var value := ""
var index := -1
var stage := 0
var age := 0.0
var progress := 0.0
var wait := 0.0
var done := false
var settled := false
var _home := Transform3D.IDENTITY
var _toward := Vector3.FORWARD
var _cress_goal := Vector3.INF
var _moved := false
var _hiding := false
var _was_visible := true
var _motion := 0.0
var _lines := []
var _near := .0
var _cue := -1
var _cast := false
var _landed := false
var _air := .0

func _line(d: Dictionary) -> Array:
	if mode == "meet_cress":
		if d.river.timber >= 0:
			return [["I’m Chibi","Cress   ·   Was it you? I heard my old bridge creak."],
				["Show me","Cress   ·   I’m Cress. Want to see how I grow a second way across?"]]
		return [["I’m Chibi","Cress   ·   Mind the roots. They’re holding the whole bank up."],
			["Ask her how","Cress   ·   I’m Cress. Give me two seeds and I can grow us a bridge."]]
	match value:
		"whistle":
			return [["Try a whistle","Cress   ·   A blade of grass, pinched between your thumbs."],
				["Try again","That sounded an awful lot like a duck."],
				["Laugh together","Cress   ·   Well, the duck liked it."]]
		"umbrella":
			return [["Tuck in","Cress   ·   When it rains, I keep a dry spot under my hat."],
				["Share the shade","I think she’s made it just a little bigger."]]
		_:
			return [["A spoon?","Cress   ·   My first boat set off without me. I followed in a soup spoon."],
				["And then?","Cress   ·   Sailed right past it. Even had room for a beetle."]]

func begin(shore: Node3D, verb: String, selected: String) -> void:
	bank = shore
	glen = bank.glen
	mode = verb
	value = selected
	index = 1 if mode == "grow_crossing" else (0 if mode in ["build_crossing","lash_together"] else -1)
	stage = 0
	age = 0
	progress = 0
	wait = .38
	_cue = -1
	_near = .0
	_cast = false
	_landed = false
	_air = .0
	done = false
	settled = false
	_moved = false
	_hiding = false
	_motion = 0.0
	var feet: Vector3 = glen.route.traversal.local_feet
	var actor = bank.cress
	var pivot: Node3D = glen.day.garden.hands._pivot
	_home = pivot.transform
	bank.carry.stow()
	if index >= 0:
		var shore_end := MAP.bridge_ends(index)[0]
		var fork_side := .33 if index == 1 else -.44
		_cress_goal = MAP.position_on(Vector2(shore_end.x+fork_side,shore_end.z-1.03),false,false)
		_cress_goal.y -= .04
		if mode != "build_crossing":
			_motion = clampf(actor.position.distance_to(_cress_goal)*.51,.35,2.65)
			actor.gesture("idle",0)
			actor.stroll_to(_cress_goal,_motion)
			actor.aim_at(shore_end)
		else:
			_moved = true
		var hands = glen.work
		var action: StringName = &"plant" if index == 1 else &"build"
		hands.begin(action,shore_end)
		var distance := .43 if index else .51
		var placement := Vector2(shore_end.x-distance,shore_end.z+(.0 if index else .32))
		hands._mark = Transform3D(Basis.looking_at(Vector3.LEFT,Vector3.UP),
			MAP.position_on(placement)-Vector3.UP*.04)
		if index == 0:
			hands._arms = PRESS.new()
			hands._arms.name = "LashThePlank"
			hands._arms.active = false
			glen.opening.player_skeleton().add_child(hands._arms)
		bank.repairs[index].pose(0,0)
		wait = maxf(.78,_motion-.20)
	else:
		glen.opening._disable_runner()
		_hiding = true
		_was_visible = pivot.visible
		pivot.hide()
		if mode != "rill_look":
			_lines = _line(glen.record.state)
			_toward = feet-actor.position
			_toward.y = 0
			_toward = _toward.normalized() if _toward.length() > .12 else Vector3.BACK
			actor.ground(actor.position,actor.position+_toward+Vector3.UP*.63)

func _stops() -> Array:
	return PARTS if index == 0 else BLOOM

func waiting() -> bool:
	if index == 1 and stage == 1 and not _landed:
		return false
	return wait <= 0 and not settled and not done and (index < 0 or progress >= float(_stops()[stage])-.00001)

func press() -> void:
	if not waiting():
		return
	if mode == "rill_look":
		stage = 1-stage
		wait = .24
	elif index >= 0:
		stage = 2 if mode == "lash_together" and stage == 0 else mini(stage+1,3)
		wait = .12
		var at := MAP.bridge_ends(index)[0]
		glen.sound.cue("plant" if index == 0 else "water","cup",stage+2,at)
	elif stage < _lines.size()-1:
		wait = .26
		stage += 1
		age = 0
	else:
		settled = glen._commit(mode,-1,value)
		done = true

func words() -> Dictionary:
	if mode == "rill_look":
		var ask := "Look closer" if stage == 0 else "See it all"
		match value:
			"drift":
				return {"label":ask,"text":"A plank, just under that clover."}
			"seed":
				var line: String = glen.record.state.river.line
				return {"label":ask,"text":"My %s, still holding on." % G.title(glen.record.state,line) if line != "" else "The two places to plant, one on each bank."}
			_:
				return {"label":ask,"text":glen._current.words}
	if index >= 0:
		if settled:
			return {"label":"","text":glen._brief}
		var n := mini(2,stage)
		var ask := waiting()
		if mode == "lash_together" and ask:
			if stage == 0:
				return {"label":"Hold it steady","text":"Cress   ·   Hold on to your end. I’ll bring the boards across."}
			return {"label":"Pull together","text":"Cress   ·   On three. One, two…"}
		return {"label":STEPS[index][n] if ask else "","text":FEEL[index][n] if ask else ""}
	return {"label":_lines[stage][0] if waiting() else "","text":_lines[stage][1]}

func finish() -> void:
	if not is_instance_valid(bank) or mode == "":
		return
	if index >= 0:
		glen.work.finish()
		bank.repairs[index].visible = index == 1 and glen.record.state.river.living >= 0
		bank.down.hide()
		bank.down.clear_guide()
		if index == 1 and not settled:
			bank.flower.hide()
	if _hiding:
		glen.day.garden.hands._pivot.visible = _was_visible
		glen.opening._enable_runner()
	if mode not in ["rill_look","build_crossing"]:
		bank.cress.gesture("idle",0)
		bank.cress.aim_at(Vector3.INF)
		bank.return_after = 2.6
		bank._waving = 0
		bank._hello = 12.0
		if bank.cress._moving:
			bank.cress.ground(bank.cress.position)
	mode = ""
	index = -1
	_hiding = false

func _hands(delta: float) -> void:
	var work = glen.work
	var points := _stops()
	progress = move_toward(progress,float(points[stage]),delta/(3.7 if index == 0 else 4.05))
	var hand_phase := 0.0
	if stage == 0:
		hand_phase = .29*smoothstep(0,.82,age)
	elif index == 0:
		hand_phase = .29 + .12*smoothstep(0,.12,progress) + .27*smoothstep(.18,.87,progress)
		work._arms.span = progress
	else:
		hand_phase = .29 + .27*smoothstep(.0,.175,progress) + .13*smoothstep(.17,.68,progress)
	if progress >= 1.0 and not settled:
		if not glen._commit(mode,-1,value):
			done = true
			return
		settled = true
		wait = 1.45
		glen.sound.cue("pollen","bell",3,MAP.bridge_ends(index)[1])
	if settled:
		hand_phase = .69+.30*smoothstep(.0,.97,1.45-wait)
		if wait <= 0:
			done = true
	work.act(maxf(.0,hand_phase*float(work.DURATION[work.mode])-float(work._elapsed)))
	if index == 0 and value == "drift":
		bank.repairs[0]._boards[0].mesh = bank.storm.item_node().mesh
	bank.repairs[index].pose(progress,age)
	if index == 1:
		bank.bloom(value,progress,age,delta)
	# The sounds follow the actual boards. The creaks grow softer
	# toward the far bank, then a last one meets the near fastening.
	var beat := FIX.active_piece(index,progress)
	if beat != _cue:
		_cue = beat
		if index == 0 and beat >= 2 and beat <= 12 and beat%2 == 0:
			glen.sound.cue("rustle","bell",beat,bank.repairs[0]._boards[beat-2].position)

func _friend(delta: float, eye: Vector3) -> void:
	if mode == "build_crossing":
		bank._friend(delta,glen.record.state,glen.route.traversal.local_feet,eye)
		return
	var actor = bank.cress
	var subject: Vector3 = glen.route.traversal.local_feet+Vector3.UP*.66
	if index >= 0:
		subject = MAP.bridge_ends(index)[1]+Vector3.UP*.12
		if not actor._moving:
			if not _moved:
				actor.ground(_cress_goal,subject)
				_moved = true
			if progress < .42:
				actor.gesture("cast",smoothstep(0,.42,progress))
			elif progress < .81:
				actor.gesture("offer",smoothstep(.42,.81,progress))
			else:
				actor.gesture("unwind",smoothstep(.81,1.0,progress))
	elif mode != "rill_look":
		actor.gesture("greet" if stage == 0 else "idle",smoothstep(.0,1.55,age))
		actor.aim_at(eye)
	actor.advance(delta,G.hour(glen.record.state),eye,subject)

## Her seed flies from the hollow of the fork to the far root. Both
## halves of the living bridge wait for the player to call them together.
func seed_landed(number: int, at: Vector3) -> void:
	if not _cast or _landed or index != 1 or number != 0:
		return
	_landed = true
	glen.sound.cue("pollen","bell",1,at)

func _breath(delta: float) -> void:
	var landing := MAP.bridge_ends(1)[1]+Vector3.UP*.016
	if not _cast and progress >= .065:
		_cast = true
		if bank.down.release(bank.cress.tool_tip(),landing,value,8,267):
			bank.down.show()
			bank.down.guide(0,landing,1.0,2.8)
	if _cast:
		_air += delta
		bank.down.advance(delta,Vector3(.49,.039,.16))
		# Let the gesture finish even on a missing visual effect.
		if _air > 4.0 and not _landed:
			seed_landed(0,landing)
	if not _landed:
		bank.repairs[1]._seeds[1].hide()

func _reeds_shot() -> Dictionary:
	if value == "drift":
		var mark := DRIFT.camera_mark(1)
		var board := DRIFT.item_pose().origin
		return {"eye":mark.origin,"aim":board+Vector3.UP*.17,"fov":44.0}
	if value in ["seed","wood"]:
		var i := 1 if value == "seed" else 0
		var ends := MAP.bridge_ends(i)
		var close: bool = i == 1 and glen.record.state.river.living >= 0
		var at := ends[0].lerp(ends[1],.5)
		if close:
			# A tall bell and a low cup need different headroom. Follow
			# the actual bent flower, including its inherited habit.
			var bloom: Vector3 = bank.flower.transform*bank.flower.bloom_point()
			at = bank.flower.position.lerp(bloom,.63+.22*smoothstep(.0,1.0,_near))
		return {"eye":at+(Vector3(-.62,.64,1.03) if close else Vector3(-.8,2.25,3.24)),
			"aim":at - Vector3.UP*(.0 if close else .25),"fov":42.0 if close else 49.0}
	var side := -1 if value == "west" else 1
	var rock := MAP.overlook_pose(0 if side < 0 else 1).origin
	var at := Vector3(MAP.stream_x(rock.z),MAP.water_y(rock.z),rock.z)
	return {"eye":at+Vector3(1.67*side,1.44,-2.85*side),"aim":at+Vector3.UP*.31,"fov":44.0}

func pose(delta: float) -> Dictionary:
	age += delta
	wait = maxf(.0,wait-delta)
	var shot := {}
	if index >= 0:
		_hands(delta)
		var ends := MAP.bridge_ends(index)
		var first := ends[0]
		var mid := first.lerp(ends[1],.50)
		var wide := smoothstep(.075,.34,progress)
		if index == 1 and _cast:
			wide = maxf(wide,smoothstep(0.0,1.23,_air))
		if not _moved:
			wide = maxf(wide,1.0-smoothstep(.0,maxf(.3,_motion-.08),age))
		var close := first+Vector3(.51,1.06,1.94)
		var far := mid+Vector3(-.72,2.09,4.13)
		var near_aim := first+Vector3(-.44,.39,-.09)
		var far_aim := mid+Vector3(-.29,.24,.0)
		var fov := lerpf(43.0,49.0,wide)
		if glen.get_viewport().get_visible_rect().size.aspect() < 1.35:
			far.z += 1.9
			fov += 8.0
		shot = {"eye":close.lerp(far,wide),"aim":near_aim.lerp(far_aim,wide),"fov":fov}
		if index == 0 and progress > .675:
			# Drift down to Chibi's end as the last board settles. Stay
			# long enough for the two turns of flax to cross and tighten.
			var nearer := smoothstep(.675,.84,progress)
			if settled:
				nearer *= smoothstep(.0,.85,wait)
			var cord := first+Vector3(.20,.0,float(MAP.BRIDGE_HALF[0])*.72)
			var distance := 1.36 if glen.get_viewport().get_visible_rect().size.aspect() < 1.35 else 1.0
			shot.eye = far.lerp(cord+Vector3(.71,.89,1.15)*distance,nearer)
			shot.aim = far_aim.lerp(cord+Vector3(-.17,.083,-.025),nearer)
			shot.fov = lerpf(fov,42.0,nearer)
	elif mode == "rill_look":
		shot = _reeds_shot()
		_near = move_toward(_near,float(stage),delta*1.8)
		var detail := smoothstep(.0,1.0,_near)
		var arm: Vector3 = shot.eye-shot.aim
		var turn := .18*detail+.027*sin(age*.75)
		shot.eye = shot.aim+arm.rotated(Vector3.UP,turn)*(1.0-detail*.15)
		shot.fov = float(shot.fov)-detail*9.5
	else:
		var actor := bank.cress as Node3D
		var shoulder := _toward.cross(Vector3.UP)
		var at := actor.position+Vector3.UP*.496
		shot = {"eye":at+_toward*1.25+shoulder*.53+Vector3.UP*.129,
			"aim":at+shoulder*.12,"fov":41.0}
	_friend(delta,shot.eye)
	if index == 1:
		_breath(delta)
	return shot
