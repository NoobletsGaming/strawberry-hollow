extends RefCounted
## The colour reaches the hem only after a real press. The scene owns no
## time or inventory. Stepping back before then returns the whole handful.
const G := preload("res://features/hollow/glen/garden.gd")
const BOOK := G.DYES
const HANDS := preload("res://features/hollow/glen/dye_hands.gd")
const BANK := preload("res://features/hollow/glen/land/workbank.gd")
const PRESS := preload("res://features/hollow/glen/blooms/dye_press.gd")
const REST := -10
var corner: Node3D
var glen: Node3D
var hands := HANDS.new()
var mode := ""
var kind := ""
var age := .0
var phase := .0
var stage := 0
var wait := .0
var loaded := .0
var grip := .0
var squeeze := .0
var soak := .0
var done := false
var _saved := false
var _pressed := false
var _short := false
var _finger := REST
var _start := Vector2.ZERO
var _down := Vector2.ZERO
var _axis := Vector2.ZERO
var _body: Node3D
var _prior := Transform3D.IDENTITY
var _from := Transform3D.IDENTITY
var _was_visible := true
var _entry := .0
var _sample: Node3D
var _plant: Node3D
var _viewing := 0
var _rustle := .0
var _entry_pose := Transform3D.IDENTITY

func setup(host: Node3D) -> void:
	corner = host
	glen = host.glen

func begin(verb: String, value: String) -> void:
	mode = verb
	kind = value
	age = .0
	phase = .0
	stage = 0
	wait = .52
	loaded = .0
	grip = .0
	squeeze = .0
	soak = .0
	done = false
	_saved = false
	_pressed = false
	_short = false
	_finger = REST
	_rustle = .0
	_viewing = 0
	_body = glen.day.garden.hands._pivot
	_prior = _body.transform
	_from = _body.global_transform
	_was_visible = _body.visible
	glen.opening._disable_runner()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if mode in ["gather_sprig","smell_sprig"]:
		_body.hide()
		_plant = corner.plants[kind]
		_entry_pose = _plant.transform
		glen.pen.start("sprig")
	elif mode == "see_ribbons":
		_body.hide()
		corner.bank.set_awning_rolled(true)
		glen.pen.start("ribbons")
	else:
		_plant = corner.plants[kind]
		corner.bank.set_awning_rolled(true)
		_sample = _plant.loose()
		corner.press.add_child(_sample)
		_sample.hide()
		hands.setup(glen)
		if not hands.begin(corner.press):
			done = true
			return
		_entry = clampf(_from.origin.distance_to(_stance().origin)/1.4,.45,.96)
		wait = _entry+.03

func finish() -> void:
	hands.finish()
	if is_instance_valid(_body):
		_body.transform = _prior
		_body.visible = _was_visible
	if is_instance_valid(_sample):
		_sample.hide()
		_sample.queue_free()
		_sample = null
	var d: Dictionary = glen.record.state
	if mode in ["gather_sprig","smell_sprig"]:
		_plant.transform = _entry_pose
		corner.restore_plant(d,kind)
	elif mode == "dye_ribbon":
		corner.press.present(BOOK.FIRST,.0,.0,.0)
		corner.bank.footrest(.0)
		corner.bank.samples.show_samples(BOOK.learned(d))
	_finger = REST
	glen.pen.stop()
	glen.opening._enable_runner()
	mode = ""

func _stance() -> Transform3D:
	var site := BANK.site_frame()*BANK.STEP
	var frame: Basis = corner.press.global_basis.orthonormalized()*Basis(Vector3.UP,PI)*Basis.from_scale(_from.basis.get_scale())
	var p: Vector3 = glen.to_global(site)
	p.y += _from.origin.y-glen.to_global(glen.route.traversal.local_feet).y
	return Transform3D(frame,p)

func _move_body(delta: float) -> void:
	corner.bank.footrest(clampf(age/(_entry*.65),0,1))
	var walk := smoothstep(.04,_entry,age)
	var pose := _from.interpolate_with(_stance(),walk)
	pose.origin.y += .068*sin(PI*walk)
	_body.global_transform = pose
	if grip <= .0:
		glen.opening.adaptive_actor.stage_walk(1.12*sin(PI*walk),delta)
	hands.pose(delta,grip,squeeze)

func _keep() -> void:
	if _saved:
		return
	_saved = true
	glen._commit(mode,-1,kind)
	wait = 1.85
	if mode == "dye_ribbon":
		corner.bank.samples.show_samples(glen.pigments())

func ready() -> bool:
	return wait <= 0 and not done and not _saved and _finger == REST

func press() -> void:
	if not ready():
		return
	phase = .0
	if mode == "see_ribbons":
		_viewing = (_viewing+1)%3
		wait = .36
		return
	if mode == "smell_sprig":
		_rustle = 1.33
		glen.sound.cue("rustle","cup",1,_plant.position)
		wait = .83
		return
	stage += 1
	if mode == "gather_sprig":
		glen.pen.stop()
		glen.sound.cue("rustle","cup",2,_plant.position)
		wait = 1.06
	elif mode == "dye_ribbon":
		wait = [.0,1.23,.87,1.93][clampi(stage,0,3)]
		if stage == 1:
			glen.sound.cue("rustle","cup",1,BANK.press_mount().origin)

func touch(index: int) -> void:
	if not ready():
		return
	if mode == "see_ribbons" and index in [0,1,2]:
		_viewing = index
		wait = .27
	elif index == 0 and mode in ["gather_sprig","smell_sprig"]:
		press()

## The player can also push the crossbar in the picture. A short tap
## completes the stroke. Lifting part-way lets the bar spring gently back.
func _drag(p: Vector2, id: int, down: bool, up: bool, canceled: bool) -> bool:
	if down:
		if not ready() or p.distance_to(_start)>maxf(35.0,_axis.length()*.66):
			return false
		_down = p
		_finger = id
		_short = true
	if _finger != id:
		return false
	if p.distance_to(_down)>6.0:
		_short = false
	if not _short:
		squeeze = clampf((p-_down).dot(_axis)/maxf(36.0,_axis.length_squared()),0,1)
	if up:
		_finger = REST
		if not canceled and (_short or squeeze >= .72):
			press()
	return true

func input(event: InputEvent) -> void:
	if mode != "dye_ribbon" or stage != 1 or glen.opening._is_paused() or event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	var used := false
	if event is InputEventScreenTouch:
		used = _drag(event.position,event.index,event.pressed,not event.pressed or event.canceled,event.canceled)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		used = _drag(event.position,-1,event.pressed,not event.pressed,event.canceled)
	elif event is InputEventMouseMotion:
		used = _drag(event.position,-1,false,false,false)
	elif event is InputEventScreenDrag:
		used = _drag(event.position,event.index,false,false,false)
	if used:
		glen.get_viewport().set_input_as_handled()

func _shot(frame: Transform3D, eye: Vector3, aim: Vector3, fov: float) -> Dictionary:
	var aspect: float = glen.get_viewport().get_visible_rect().size.aspect()
	if aspect < 1.37:
		eye = aim+(eye-aim)*minf(1.65,1.0+.48*(1.37-aspect))
	return {"eye":frame*eye,"aim":frame*aim,"fov":fov}

func _gather() -> Dictionary:
	var d: Dictionary = glen.record.state
	var pick := smoothstep(.0,.93,phase) if stage > 0 else .0
	if mode == "gather_sprig":
		_plant.present(pick,G.hour(d),G.season(d))
		if pick >= 1 and not _saved:
			_keep()
	else:
		var twist := .11*sin(_rustle*9.0)*sin(PI*_rustle/1.33)
		_plant.transform = _entry_pose*Transform3D(Basis(Vector3.BACK,twist),Vector3.ZERO)
	var aim := Vector3(.0,.271+.032*pick,.065)
	var eye := Vector3(.36-.07*pick,.56,1.39-.12*pick)
	return _shot(_entry_pose,eye,aim,41)

func _bench(delta: float) -> Dictionary:
	if stage == 1:
		loaded = smoothstep(.40,.75,phase)
		grip = smoothstep(.68,1.19,phase)
		if _finger == REST:
			squeeze = move_toward(squeeze,.0,delta*2.20)
		var travel := smoothstep(.0,.61,phase)
		_sample.visible = phase < .75
		var height := Vector3(.10,.235,.17).bezier_interpolate(Vector3(.072,.34,.085),Vector3(-.12,.23,.02),
			corner.press.sprig()-Vector3.UP*.017,travel)
		var scale := lerpf(.63,.24,travel)*maxf(.01,1.0-loaded)
		_sample.transform = Transform3D(Basis(Vector3.FORWARD,1.43*travel).scaled(Vector3.ONE*scale),height)
	elif stage == 2:
		squeeze = move_toward(squeeze,1.0,delta*1.65)
		if squeeze >= .62 and not _pressed:
			_pressed = true
			glen.sound.cue("water","cup",1,BANK.press_mount().origin)
	elif stage == 3:
		soak = smoothstep(.0,1.68,phase)
		# The cloth draws the pool up before the lever rises again.
		squeeze = 1.0-smoothstep(.87,1.51,phase)
		grip = 1.0-smoothstep(1.48,1.93,phase)
		if phase >= 1.79 and not _saved:
			_keep()
	corner.press.present(kind,loaded,squeeze,soak)
	_move_body(delta)
	var meet := smoothstep(.21,1.23,age)
	var dye := smoothstep(.0,.89,phase) if stage == 3 else .0
	var eye := Vector3(1.03,.44,-.55).lerp(Vector3(1.075,.40,-.49),meet)
	var aim := Vector3(-.094,.252,.205).lerp(Vector3(-.09,.199,.136),meet)
	eye = eye.lerp(Vector3(.59,.61,-.275),dye)
	aim = aim.lerp(Vector3(.164,-.016,.016),dye)
	return _shot(BANK.press_mount(),eye,aim,lerpf(53,41,dye))

func shot(delta: float) -> Dictionary:
	age += delta
	phase += delta
	wait = maxf(.0,wait-delta)
	_rustle = maxf(.0,_rustle-delta)
	if _saved and wait <= 0:
		done = true
	if done:
		return {}
	if mode in ["gather_sprig","smell_sprig"]:
		return _gather()
	if mode == "see_ribbons":
		return _shot(BANK.site_frame(),Vector3(.08,.89,.60),Vector3(.0,.53,-.79),38)
	return _bench(delta)

func words(delta: float,lens: Camera3D) -> Dictionary:
	var label := ""
	var text := ""
	if _saved:
		return {"label":"","text":glen._brief}
	match mode:
		"gather_sprig","smell_sprig":
			text = corner.OBSERVE[kind]
			if mode == "smell_sprig" and _rustle > .0:
				text = {"marigold":"It smells like warm toast.","lilac":"Just a breath and it comes all the way with me.",
					"bilberry":"The leaves are tickling my nose."}[kind]
			if stage == 0:
				var here: Vector3 = _plant.to_global(Vector3(.0,.235,.055))
				glen.pen.project(delta,lens,[here],0,{})
				label = "Breathe in" if mode == "smell_sprig" else "Just a little"
		"see_ribbons":
			var points := []
			for i in 3:
				points.append(corner.bank._site.to_global(Vector3((i-1)*.57,.59,-.76)))
			glen.pen.project(delta,lens,points,_viewing,{})
			var key: String = BOOK.KINDS[_viewing]
			label = "Next ribbon"
			text = BOOK.NICK[key]+"   ·   "+("I made this colour. Briar knows it too." if key in glen.pigments() else BOOK.HINT[key])
		"dye_ribbon":
			if stage == 1:
				var head: Vector3 = PRESS.ART.PIVOT+PRESS.ART.GRIP
				var foot: Vector3 = PRESS.ART.PIVOT+Basis(Vector3.RIGHT,.50)*PRESS.ART.GRIP
				_start = lens.unproject_position(corner.press.to_global(head))
				_axis = lens.unproject_position(corner.press.to_global(foot))-_start
			label = ["Fill the tray","Press down","Dip the ribbon",""][stage]
			text = ["The cloth is waiting for a little "+kind+".","I can pull the handle down.","There it is, in the little cup.","It’s running right up the cloth."][stage]
	return {"label":label if ready() else "","text":text}
