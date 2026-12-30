extends RefCounted
## Interactions stay in the landscape. Keep the route locked while a pot
## is being handed over. Releasing the view leaves the current running.
const G := preload("res://features/hollow/glen/garden.gd")
const F := G.FERRY
const S := preload("res://features/hollow/glen/ferry_stops.gd")
const B := G.BOOK
const FLAG := preload("res://features/hollow/glen/blooms/river_flag.gd")
const GARDENER := preload("res://features/hollow/glen/ferry_gardener.gd")
const TABS := preload("res://features/hollow/glen/ferry_tabs.gd")
const THREAD := {"":"Petal thread","marigold":"Marigold","bilberry":"Bilberry","lilac":"Lilac"}

var glen: Node3D
var yard: Node3D
var mode := ""
var done := false
var side := 0
var time := .0
var phase := .0
var stage := 0
var saved := false
var notice := ""
var _wait := .0
var _line := ""
var _emblem := 0
var _colour := 0
var _dyes := []
var _body: Node3D
var _prior := Transform3D.IDENTITY
var _from := Transform3D.IDENTITY
var _was_visible := true
var _enter := .0
var _perch := Transform3D.IDENTITY
var _visit := false
var _error := false
var gardener := GARDENER.new()
var tabs := TABS.new()
var ride := preload("res://features/hollow/glen/reed_ride.gd").new()

func setup(host: Node3D) -> void:
	yard = host
	glen = host.glen
	glen.card.add_child(tabs)
	gardener.setup(yard)

func begin(verb: String, index: int, source: String) -> void:
	var d: Dictionary = glen.record.state
	mode = verb
	side = index
	stage = 0
	time = .0
	phase = .0
	_wait = .46
	saved = false
	done = false
	_visit = false
	_error = false
	notice = ""
	_body = glen.day.garden.hands._pivot
	_prior = _body.transform
	_was_visible = _body.visible
	_from = _body.global_transform
	_line = source
	glen.opening._disable_runner()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	yard.yoke.stow()
	if mode == "meet_blue":
		if yard.palm._rig != glen.opening.player_skeleton():
			yard.palm.setup(glen)
		if not S.guide_free(d) or not yard.palm.begin():
			done = true
			return
		_visit = d.ferry.flight >= 0
		_perch = yard.guide.global_transform
		yard.meeting = true
		yard._patrol = .0
		_enter = clampf(_from.origin.distance_to(_stance().origin)/1.45,.48,.94)
		_wait = _enter+.04
		_body.show()
	elif mode == "ride_reed":
		_body.show()
		if not ride.begin(yard,side):
			done = true
	else:
		_body.hide()
	match mode:
		"tend_cups":
			gardener.begin()
		"trim_flag":
			_emblem = d.ferry.emblem
			_dyes = [""]
			_dyes.append_array(G.DYES.learned(d))
			_colour = maxi(0,_dyes.find(d.ferry.pigment))
			_line = d.ferry.aboard[0].code if not d.ferry.aboard.is_empty() else d.selected
			_preview()
		"unfold_seed":
			yard.opening_seed = true
			yard.pod.show()
			yard.pod.present(_line,.0)
			glen.pen.start(mode,true)
		"load_pots","land_pots","untie_boat":
			glen.pen.start(mode,true)

func finish() -> void:
	tabs.close()
	if mode == "ride_reed":
		ride.finish()
	yard.lift.finish()
	if mode == "tend_cups":
		gardener.finish()
	if mode == "trim_flag":
		yard.restore_flag(glen.record.state)
	if mode == "unfold_seed":
		yard.opening_seed = false
	if mode == "meet_blue":
		yard.palm.finish()
		yard.meeting = false
		yard._on_rail(.0,glen.record.state,.0)
	if is_instance_valid(_body):
		_body.transform = _prior
		_body.visible = _was_visible
	glen.pen.stop()
	glen.opening._enable_runner()
	mode = ""

func _keep(verb: String, value: Variant = "") -> bool:
	if saved or _error:
		return false
	saved = glen._commit(verb,side,value)
	notice = glen._brief
	if not saved:
		_error = true
		glen.pen.stop()
		tabs.close()
		return false
	var sound := "water"
	if verb in ["mark_bow","put_aboard","take_ashore"]:
		sound = "rustle"
	elif verb in ["river_seed","touch_guide"]:
		sound = "open"
	glen.sound.cue(sound,"bell",side+4,yard.boat.position)
	if verb != "touch_guide":
		yard.boat.respond("touch")
	return true

func touch(index: int) -> void:
	if mode == "tend_cups":
		gardener.touch(index)
	elif index == 0 and (stage == 0 or mode == "ride_reed"):
		press()

func _start(step: int) -> void:
	stage = step
	phase = .0
	_wait = .25
	glen.pen.stop()

func press() -> void:
	if done or _wait > .0 or _error or glen.day.away or glen.opening._is_paused():
		return
	var d: Dictionary = glen.record.state
	match mode:
		"ride_reed":
			ride.press()
		"tend_cups":
			gardener.press()
		"trim_flag":
			if stage == 2:
				done = true
				return
			if stage == 0 and _dyes.size() > 1:
				_start(1)
				return
			if not saved:
				if d.ferry.thread != _line or d.ferry.emblem != _emblem or d.ferry.pigment != _dyes[_colour]:
					_keep("mark_bow",{"emblem":_emblem,"pigment":_dyes[_colour]})
				else:
					notice = "I like the one I have."
				tabs.close()
				_start(2)
			else:
				done = true
		"load_pots","land_pots":
			if stage == 0:
				yard.lift.begin_boat(d,mode == "load_pots",side)
				_start(1)
			elif saved:
				done = true
		"untie_boat":
			if stage == 0:
				if _keep("cast_off"):
					_start(1)
			elif saved:
				done = true
		"unfold_seed":
			if stage == 0:
				_start(1)
				_wait = .87
			elif stage == 1 and F.waiting(d) == _line:
				if _keep("river_seed",_line):
					_start(2)
			else:
				done = true
		"meet_blue":
			if stage == 0:
				_start(1)
				_wait = 1.83
			elif stage == 1 and (saved or _visit):
				_start(2)
		"follow_boat":
			done = true

func _preview() -> void:
	yard.previewing = true
	yard.flag.present(_line,_emblem,_dyes[_colour])

func turn(direction: int) -> void:
	if _wait > .0 or mode != "trim_flag" or stage > 1 or _error:
		return
	if stage == 0:
		_emblem = posmod(_emblem+direction,F.EMBLEMS.size())
	else:
		_colour = posmod(_colour+direction,_dyes.size())
	_preview()

func _stance() -> Transform3D:
	var at := S.LANE.shore_pose(side)
	var basis: Basis = glen.global_basis.orthonormalized()*at.basis*Basis(Vector3.UP,PI)
	var p: Vector3 = glen.to_global(at.origin)
	p.y += _from.origin.y-glen.to_global(glen.route.traversal.local_feet).y
	return Transform3D(basis*Basis.from_scale(_from.basis.get_scale()),p)

func _meeting(delta: float) -> Dictionary:
	var d: Dictionary = glen.record.state
	var step := smoothstep(.02,_enter,time)
	_body.global_transform = _from.interpolate_with(_stance(),step)
	var lift := .0
	var flight := .0
	if stage == 1:
		lift = smoothstep(.0,.76,phase)
		flight = smoothstep(.56,1.65,phase)
	elif stage == 2:
		lift = 1.0-smoothstep(.75,1.15,phase)
		flight = 1.0-smoothstep(.0,.82,phase)
		if phase > 1.15:
			done = true
	if lift == 0.0:
		glen.opening.adaptive_actor.stage_walk(1.3*sin(PI*step),delta)
	yard.palm.pose(delta,lift)
	var rail: Transform3D = yard.boat.global_transform*yard.boat.rider_perch()
	var palm: Transform3D = yard.palm.perch()
	var air := sin(PI*flight)
	var perch := _perch.interpolate_with(rail,smoothstep(.0,.48,time))
	if flight > .0 and palm.origin.is_finite():
		perch = rail.interpolate_with(palm,flight)
		perch.origin.y += .42*air
		perch.origin += palm.basis.x*.18*air
	yard.guide.global_transform = perch
	var eyes: Vector3 = yard.palm.eye_point()
	# Let all six toes uncurl at the end of the approach. In settle mode the
	# track is reversed, with 1.0 meaning a fully supported landing.
	var look: Vector3 = yard.guide.to_local(eyes)
	if air > .12:
		yard.guide.act("fly",smoothstep(.04,.59,air),look)
	elif lift > .0:
		yard.guide.act("settle",1.0-smoothstep(.04,.59,air),look)
	else:
		yard.guide.act("greet",.65,look)
	yard.guide.advance(delta,G.hour(d))
	if flight == 1.0:
		for toe in 6:
			yard.guide.grip(toe,yard.palm.skin_point(toe),smoothstep(1.65,1.78,phase))
	if stage == 1 and phase >= 1.82 and not _visit and not saved and not _error:
		if palm.origin.is_finite() and flight == 1.0 and yard.palm.gap() < .035:
			_keep("touch_guide")
		else:
			_error = true
			notice = "She wants another turn round the boat."
	var back: Basis = _body.global_basis.orthonormalized()
	var visit := smoothstep(.0,1.0,flight)
	var far := (eyes+rail.origin)*.5-Vector3.UP*.16
	var middle := eyes.lerp(perch.origin,.43)+Vector3.UP*.016
	var eye := far+back*Vector3(-3.1,.63,.96)
	var near := middle+back*Vector3(-1.05,.018,1.29)
	return {"eye":glen.to_local(eye.lerp(near,visit)),"aim":glen.to_local(far.lerp(middle,visit)),"fov":lerpf(48,40,visit)}

func _picture(frame: Transform3D, shot: Dictionary) -> Dictionary:
	return {"eye":frame*shot.eye,"aim":frame*shot.aim,"fov":shot.fov}

func _close() -> Dictionary:
	var boat: Transform3D = yard.boat.transform
	if mode == "trim_flag":
		var flag: Transform3D = boat*yard.flag.transform
		var view: Dictionary = yard.flag.shot()
		view.aim.y -= .033
		view.eye.z *= 1.21
		return _picture(flag,view)
	if mode == "unfold_seed":
		var frame: Transform3D = boat*yard.pod.transform
		var opened := smoothstep(.0,.82,phase) if stage == 1 else float(stage == 2)
		yard.pod.present(_line,opened)
		var view: Dictionary = yard.pod.shot()
		return _picture(frame,view)
	var view: Dictionary = S.LANE.camera_mark(yard.t)
	view.aim.y -= .235
	view.eye.y += .53
	return view

func shot(delta: float) -> Dictionary:
	yard.lift.relax(delta)
	time += delta
	phase += delta
	_wait = maxf(.0,_wait-delta)
	var picture := {}
	if mode == "ride_reed":
		picture = ride.shot(delta)
	elif mode == "meet_blue":
		picture = _meeting(delta)
	elif mode == "tend_cups":
		picture = gardener.advance(delta)
	else:
		if stage == 1 and mode in ["load_pots","land_pots"] and not _error and not saved:
			if yard.lift.aboard(delta,phase,glen.record.state):
				var stored := _keep("put_aboard" if mode == "load_pots" else "take_ashore")
				yard.lift.finish(stored)
				yard._refresh(glen.record.state)
				yard._sail(.0,glen.record.state)
		if stage == 2 and mode in ["trim_flag","unfold_seed"] and phase > 1.52:
			done = true
		picture = _close()
	var aspect := glen.get_viewport().get_visible_rect().size.aspect()
	if aspect < 1.50:
		picture.eye = picture.aim+(picture.eye-picture.aim)*clampf(1.50/aspect,1.0,1.96)
	return picture

func _stitch(d: Dictionary) -> Dictionary:
	if stage > 1:
		return {"text":notice,"label":""}
	var tint: Color = FLAG.PIGMENTS.get(_dyes[_colour],Color("d59a59"))
	if stage == 0:
		var tip: String = ["When it opens","How it smells","How its petals are marked"][_emblem]
		var name: String = F.EMBLEMS[_emblem].capitalize()+"  ·  "+B.TRAITS[_emblem+1].capitalize()
		tabs.update_slip(name,_emblem,3,tint,glen.card._mode,turn)
		if d.ferry.aboard.size() == 2:
			var a: String = d.ferry.aboard[0].code
			var b: String = d.ferry.aboard[1].code
			if F.inherited([a,b],_emblem) == "" or d.lines.has(F.inherited([a,b],_emblem)):
				tip = S.advice(d,_emblem)
			else:
				tip = "From the second flower… "+B.detail(b,_emblem+1)+"."
		elif d.ferry.aboard.size() < 2:
			tip += ". I’ll need two flowers to share it."
		return {"text":tip,"label":"Pick a colour" if _dyes.size() > 1 else "Tie the flag"}
	tabs.update_slip(THREAD[_dyes[_colour]],_colour,_dyes.size(),tint,glen.card._mode,turn)
	return {"text":"I can see the stitching on both sides.","label":"Tie the flag"}

func words(delta: float, lens: Camera3D) -> Dictionary:
	var d: Dictionary = glen.record.state
	if _error:
		return {"label":"","text":notice}
	if mode == "ride_reed":
		return ride.words()
	if mode == "tend_cups":
		return gardener.words(delta,lens,tabs)
	if mode == "trim_flag":
		return _stitch(d)
	var ask := ""
	var note := notice
	if stage == 0 and mode in ["unfold_seed","load_pots","land_pots","untie_boat"]:
		var p: Vector3 = yard.boat.to_global(yard.boat.finger_point())
		if mode == "unfold_seed":
			p = yard.pod.to_global(yard.pod.grain_point())
		elif mode != "untie_boat":
			p = yard.boat.to_global(yard.boat.plant_mount(0).origin)
		glen.pen.project(delta,lens,[p],0,{})
	match mode:
		"load_pots","land_pots":
			if stage == 0:
				ask = "Tie them in" if mode == "load_pots" else "Bring ashore"
				note = "The line loops over the rim." if mode == "load_pots" else "I’ll take them gently."
			elif saved:
				ask = "All snug"
		"untie_boat","follow_boat":
			if mode == "untie_boat" and stage == 0:
				var call: bool = d.ferry.side != side
				ask = "Pull the line" if call else "Slip the loop"
				note = "A little tug to call it back." if call else S.advice(d,d.ferry.emblem)
			elif F.moving(d):
				note = "I can see the wake all the way from here."
			else:
				note = "There it is by the reed."
				if F.waiting(d) != "":
					note = "Something’s shining in the fold of the leaf."
				elif d.ferry.side != side and not d.ferry.aboard.is_empty():
					note = "I’ll find my pots over on the other bank."
				ask = "Back to shore"
		"unfold_seed":
			if stage == 0:
				ask = "Uncurl it"
				note = "It’s folded up like a little letter."
			elif stage == 1:
				if _wait <= .0:
					ask = "Keep the seed"
					note = G.title(d,_line)+"   ·   "+B.detail(_line,int(d.ferry.pair[2])+1)
		"meet_blue":
			if stage == 0:
				ask = "Hold out a hand"
				note = "She’s waiting for me." if _visit else "Her wings are the colour of the sky."
			elif stage == 1 and phase >= 1.82:
				ask = "Let her fly"
				if _visit:
					note = "She went straight for the same finger."
	return {"label":ask,"text":note}
