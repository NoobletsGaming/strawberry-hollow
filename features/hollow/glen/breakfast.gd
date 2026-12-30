extends Node3D
## A seat saved by friends. Walking past, or deciding against the outing,
## leaves the whole morning free. Only sitting down uses a scene camera.
const G := preload("res://features/hollow/glen/garden.gd")
const PATH := G.WALK
const FRIENDS := preload("res://features/hollow/glen/company_walk.gd")
const TABLE := preload("res://features/hollow/glen/visitors/breakfast/service.tscn")
const GUEST := preload("res://features/hollow/glen/visitors/breakfast/guest.gd")
const PUDDLE := preload("res://features/hollow/glen/land/puddle.gd")
const PORCH := Vector3(26.82,2.2,-38.15)
const LAWN := Vector3(25.78,2.2,-31.88)
const CHAIR := Vector3(25.78,2.2,-33.11)
const SPRING := Vector3(26.31,2.20,-35.1)
const OFFER := Vector3(26.83,2.20,-34.51)
const FLOWER := FRIENDS.DAISY
var glen: Node3D
var day: Node
var route: Node3D
var opening: Node
var table: Node3D
var company := FRIENDS.new()
var guest := GUEST.new()
var neighbours := preload("res://features/hollow/glen/visitors/breakfast/neighbour_hands.gd").new()
var puddle := PUDDLE.new()
var prompt := ""
var _water := Vector3.INF
var _low := 0.0
var _call := 0.0
var _elapsed := 0.0
var _taking := 0.0
var _serving := false
var _prior: Transform3D
var _near := .05
var _fov := 45.0
var _eaten := false
var _appointment := false
var _laid := false
var _chapter := 0
var _quiet := 0.0
var _delivery := false
var _notice := ""
var _solid := StaticBody3D.new()
var _shape := CollisionShape3D.new()

func setup(view: Node3D) -> void:
	glen = view
	day = view.day
	route = day.route
	opening = day.opening
	name = "BreakfastOnTheLawn"
	add_child(puddle)
	puddle.setup()
	table = TABLE.instantiate()
	table.name = "BreakfastForFour"
	table.position = LAWN
	table.rotation.y = PI
	table.hide()
	add_child(table)
	add_child(guest)
	add_child(_solid)
	var rim := CylinderShape3D.new()
	rim.radius = .78
	rim.height = .69
	_shape.shape = rim
	_shape.disabled = true
	_shape.position = LAWN + Vector3.UP*.345
	_solid.add_child(_shape)
	opening.adaptive_actor.player.camera_arm.add_excluded_object(_solid.get_rid())
	company.setup(view,self)
	neighbours.setup(route,table)
	_dishes(PATH.gathering(glen.record.state))

func _book() -> void:
	var service = day.rounds.service
	var state: Dictionary = service.state()
	if state.get("phase","") == "idle":
		_appointment = service._rule.breakfast_window(state.tick)

func _release() -> void:
	if _appointment and is_instance_valid(day.rounds) and day.rounds.service._rule != null:
		day.rounds.service._rule.breakfast_done()
	_appointment = false

func _dishes(value: bool) -> void:
	if table.visible == value:
		return
	table.visible = value
	_shape.set_deferred("disabled",not value)

func seating() -> bool:
	return _serving

func pending() -> bool:
	var d: Dictionary = glen.record.state
	var today := G.day(d)
	return d.outing.meal == today and d.outing.joined != today and d.outing.parted != today and PATH.time_for_food(d)

func active() -> bool:
	return _serving or PATH.gathering(glen.record.state) or _by_room()

func _by_room() -> bool:
	var feet: Vector3 = route.traversal.local_feet
	return PATH.calling(glen.record.state) and feet.x >= 24.0 and feet.x <= 30.75 and feet.z < -36.74

func spot(i: int) -> Vector3:
	var p: Vector3 = table.transform*table.feet(i).origin
	p.y += .204 if i == 1 else .238 if i == 2 else .0
	return p

func focus(i: int) -> Vector3:
	var who := 0
	if _elapsed > 2.6 and _elapsed < 4.9:
		who = 1 if i == 2 else 2
	elif i == 2 and _elapsed > 6.1:
		who = 1
	return spot(who)+Vector3.UP*(.96 if who == 0 else .58)

func _free() -> bool:
	return glen._free() and day._wait == &"" and not day.armed and not day.reply.visible \
			and not day.rounds.active and not day.rounds.armed and not day.rounds.watching \
			and not day.rounds._choices.visible and day.garden.site < 0 and not day.garden.choices.visible \
			and not day.garden.armed and (not day.desk or day.desk.phase == &"")

func _near_lawn(feet: Vector3) -> bool:
	return feet.distance_to(SPRING) > 1.33 and feet.distance_to(OFFER) > 1.17 \
			and feet.distance_to(CHAIR) < 1.38 and feet.z < LAWN.z+.12

func _eligible(feet: Vector3) -> String:
	if not _free() or glen.mode != "":
		return ""
	var d: Dictionary = glen.record.state
	if feet.distance_to(PORCH) < 1.22 and feet.z < -37.02 and PATH.calling(d):
		return "call"
	if _near_lawn(feet) and (PATH.gathering(d) or pending()):
		if not company.pip_ready:
			return "held"
		return "walk" if pending() else "join"
	if PATH.together(d) and feet.distance_to(PORCH) < 1.16 and company.leading_pip:
		return "part"
	return ""

func _say(words: String, duration := 3.4) -> void:
	_notice = words
	_quiet = duration

func _step(delta: float, feet: Vector3, d: Dictionary) -> void:
	puddle.advance(delta,G.hour(d),G.season(d))
	_low = maxf(0,_low-delta)
	if not route.traversal.grounded or not PUDDLE.contains(feet):
		_water = Vector3.INF
		return
	if _low <= 0.0 and (not _water.is_finite() or feet.distance_to(_water) >= .39):
		var entering := not _water.is_finite()
		_water = feet
		_low = .19
		puddle.splash(feet,1.03 if entering else .63)
		if entering:
			day.rounds._bead(feet+Vector3.UP*.08,.79)
		if entering and PATH.together(d) and company.leading_pip and company._p.distance_to(feet) < 3.1:
			company._splash = 1.0
			if "puddle" not in d.outing.stops:
				glen.record.commit("find",-1,"puddle")
				_say("Pip   ·   You got both my stockings!")

func _outing(delta: float, d: Dictionary) -> void:
	if not PATH.together(d):
		_delivery = false
		return
	var rounds: Dictionary = day.rounds._then
	if rounds.get("phase","idle") != "idle":
		if not _delivery:
			_delivery = true
			var web := str(rounds.get("kind","")) == "web"
			_say("Pip   ·   A drink for the web first. Meet you by the roots!" if web else \
				"Pip   ·   Someone’s thirsty. I’ll catch up!",5.1)
		return
	if _delivery and company.leading_pip and not company._flight:
		_delivery = false
		_say("Pip   ·   Found you!",1.6)
	if not company.near_flower or glen.mode != "" or "daisy" in d.outing.stops or d.tickled >= 0:
		return
	var previous := company.lesson
	company.lesson = minf(3.8,company.lesson+delta)
	for at: float in [1.04,2.37]:
		if previous < at and company.lesson >= at:
			var bed: Node3D = glen.beds[6]
			bed.respond("brush")
			glen.sound.cue("rustle","star",3,FLOWER+bed.bloom_point())
			_say("Pip   ·   Morning, sleepyhead." if at < 2.0 else "Pip   ·   You try, Chibi.",1.3 if at < 2.0 else 3.5)

func step(delta: float, feet: Vector3) -> bool:
	prompt = ""
	var d: Dictionary = glen.record.state
	_call += delta
	_quiet = maxf(0.0,_quiet-delta)
	if _appointment and (not PATH.gathering(d) and not _serving or feet.distance_to(LAWN) > 8.6):
		_release()
	# Keep the laid table when she stands. It can be cleared on her way
	# out of the clearing, never under the guest or between camera cuts.
	var invited := _serving or PATH.gathering(d) or pending()
	if invited:
		_laid = true
	elif feet.distance_to(LAWN) > 6.2:
		_laid = false
	_dishes(_laid)
	company.frame(delta)
	_step(delta,feet,d)
	if _serving:
		_meal(delta)
		return true
	if glen.mode != "":
		return false
	_outing(delta,d)
	prompt = _eligible(feet)
	var card = glen.card
	var tag := StringName("morning_"+prompt)
	match prompt:
		"call":
			card.ask(delta,tag,"Breakfast","Not today","Pip   ·   We saved you the one with a berry in it!")
		"held":
			card.ask(delta,tag,"","","The buns are still warm. I’ll wait for Pip.")
		"join":
			card.ask(delta,tag,"Pull up a stool","Skip today","Sorrel   ·   Right here, Chibi.")
		"walk":
			card.ask(delta,tag,"Come along","Stay here","Pip   ·   Will you come on my rounds?")
		"part":
			card.ask(delta,tag,"Say goodbye","","Pip   ·   I can find you here tomorrow.")
		_:
			if not _free():
				return false
			# A call from outside, heard even before she reaches the door.
			if _by_room() and _call > .43 and _call < 6.1 and feet.z < -39.5:
				card.ask(delta,&"outside","","","Pip   ·   Chibi! I can smell the buns from here!")
			elif _quiet > 0 and not glen.contains(feet):
				card.ask(delta,&"friendly","","",_notice)
			elif PATH.gathering(d) and feet.z < -34.0 and feet.x > 24.0 and feet.x < 29.0 and _call < 18:
				card.ask(delta,&"this_way","","","The table is on the grass past the spring.")
			else:
				return false
	return true

func answer(first: bool) -> bool:
	if _serving:
		if not first:
			if _eaten and _chapter == 2:
				if not glen._commit("part"):
					return true
			_finish("")
		elif _chapter == 1:
			_taking = 0.001
			_chapter = 3
		elif _chapter == 2:
			if glen._commit("ramble"):
				_finish(glen._brief)
		return true
	if prompt == "":
		return false
	var feet: Vector3 = route.traversal.local_feet
	if _eligible(feet) != prompt:
		return true
	match prompt:
		"call":
			if glen._commit("invite" if first else "skip"):
				if first:
					_book()
				_say(glen._brief)
				_call = 0
		"join":
			if first:
				_begin()
			elif glen._commit("part"):
				_say(glen._brief)
		"walk":
			if glen._commit("ramble" if first else "part"):
				_say(glen._brief)
		"part":
			if first and glen._commit("part"):
				_say(glen._brief)
	prompt = ""
	return true

func _begin() -> void:
	glen.mode = "meal"
	_serving = true
	_elapsed = 0.0
	_taking = 0.0
	_chapter = 0
	_eaten = false
	_prior = opening.gameplay_camera.global_transform
	_near = opening.sequence_camera.near
	_fov = opening.sequence_camera.fov
	route.moss._lock(true)
	opening._disable_runner()
	if not guest.begin(opening,route,table):
		_finish("I’ll come back in a little while.")

func _finish(note: String) -> void:
	if not _serving:
		return
	_release()
	neighbours.finish()
	guest.finish()
	table.pose([],[])
	_serving = false
	glen.mode = ""
	glen.card.clear()
	opening.sequence_camera.near = _near
	opening.sequence_camera.fov = _fov
	opening._enable_runner()
	route.moss._lock(false)
	if note != "":
		_say(note)
	glen._dirty = true

func _camera() -> void:
	var lens: Camera3D = opening.sequence_camera
	# From the foot of the lawn both friends look into the light. Ease
	# from the full table to a two-shot once Chibi has settled.
	var lean := smoothstep(1.52,3.53,_elapsed)
	var aim := LAWN + Vector3(.0,.74,.0).lerp(Vector3(.33,.80,-.45),lean)
	var eye := aim + Vector3(-2.78,1.41,2.59).lerp(Vector3(-1.75,.87,1.60),lean)
	var t := smoothstep(0.0,.73,_elapsed)
	var close := Transform3D(Basis.looking_at(aim-eye,Vector3.UP),to_global(eye))
	lens.global_transform = _prior.interpolate_with(close,t)
	lens.near = .043
	lens.fov = lerpf(opening.gameplay_camera.fov,40.5,t)
	if not lens.current:
		lens.make_current()

func _meal(delta: float) -> void:
	# An actual job always wins. Her place stays reserved for a return.
	if not company.pip_ready or not PATH.time_for_food(glen.record.state):
		_finish("Pip   ·   Back in a moment. Keep my place!")
		return
	_elapsed += delta
	if _chapter == 3:
		_taking += delta
		if _taking >= .93 and not _eaten:
			_eaten = glen._commit("eat")
			if not _eaten:
				_finish(glen._brief)
				return
		if _taking >= 3.45:
			_chapter = 2
	var talking := _elapsed < .68 or (_elapsed > 2.45 and _elapsed < 2.93) or (_chapter == 3 and _taking > 1.8 and _taking < 2.35)
	var friends := neighbours.prepare(_elapsed,company._table,talking)
	var bites: Array = friends.bites
	var sips: Array = friends.sips
	bites[0] = clampf(_taking/1.71,0,1)
	sips[0] = clampf((_taking-1.84)/1.69,0,1)
	var look := 2 if _elapsed > 2.4 and _elapsed < 4.4 else 1
	guest.play(delta,clampf(_elapsed/1.24,0,1),bites[0],sips[0],to_global(spot(look)+Vector3.UP*.56),.74)
	table.pose(bites,sips)
	guest.refresh_hands()
	neighbours.settle()
	_camera()
	var one := ""
	var two := "Step away"
	var words := "Pip   ·   You’re here!"
	if _chapter == 0 and _elapsed > 2.45:
		_chapter = 1
	match _chapter:
		1:
			one = "Have a bite"
			words = "Sorrel   ·   Watch the middle. The berry’s hot."
		3:
			words = "Pip   ·   I do the rounds every morning." if _taking < 1.8 else "Pip   ·   But today I can show you my favourite bit!"
		2:
			one = "Come along"
			two = "Stay here"
			words = "Pip   ·   Can we go through the puddles?"
	glen.card.ask(delta,StringName("meal"+str(_chapter)),one,two,words)

func thoughts() -> Array:
	var d: Dictionary = glen.record.state
	if _by_room():
		return [glen._note("call","Pip at my door","Was that Pip calling me to breakfast?",PORCH,1.12)]
	if pending():
		return [glen._note("ramble","Pip’s rounds","Pip is waiting by the breakfast table.",CHAIR,1.15)]
	if PATH.gathering(d):
		return [glen._note("breakfast","A seat with Pip","My stool is just past the spring, on the grass.",CHAIR,1.15)]
	if PATH.together(d) and "daisy" not in d.outing.stops and d.tickled < 0:
		if _delivery:
			return [glen._note("ramble","Pip’s rounds","Pip will catch up with me after the watering.",FLOWER if d.seen else glen.GATE)]
		return [glen._note("ramble","Pip’s rounds","Pip wants to show me the morning puddles.",PUDDLE.centre())] if not d.seen else \
				[glen._note("ramble","Pip’s rounds","I’ll follow Pip over to the roots.",FLOWER)]
	return []

func pause() -> void:
	_release()
	_finish("")
	prompt = ""

func sleep() -> void:
	_release()
	_finish("")
	company.clear()
	_delivery = false
	_laid = false
	_call = 0
	_quiet = 0
	prompt = ""
	_dishes(false)

func release() -> void:
	_release()
	_finish("")
	company.release()
	opening.adaptive_actor.player.camera_arm.remove_excluded_object(_solid.get_rid())
