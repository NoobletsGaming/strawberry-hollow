extends RefCounted
## The object under each leaf, the clue and Hazel's paws share one frame.
## Only the last gesture belongs to the save. Before then it is just play.
const BOOK := preload("res://features/hollow/glen/oak_book.gd")
const POCKETS := preload("res://features/hollow/glen/visitors/hazel/leaf_pockets.gd")
const G := preload("res://features/hollow/glen/garden.gd")
const TOUCHES := [.0,.32,.64,1.0]
var bank: Node3D
var glen: Node3D
var mode := ""
var done := false
var stage := 0
var cursor := 0
var answer := -1
var opened := {}
var age := .0
var wait := .0
var _time := .0
var _peek := -1
var _brief := .0
var _turn := .0
var _from := Transform3D.IDENTITY
var _progress := .0
var _was_visible := false
var _held := false

func setup(host: Node3D) -> void:
	bank = host
	glen = host.glen

func begin(verb: String) -> void:
	mode = verb
	done = false
	stage = 0
	cursor = 0
	age = .0
	_time = .0
	_progress = .0
	wait = .46
	_peek = -1
	_held = false
	_brief = .0
	opened = {}
	bank._active_scene = true
	var pivot: Node3D = glen.day.garden.hands._pivot
	_was_visible = pivot.visible
	glen.opening._disable_runner()
	pivot.hide()
	if mode == "untie_oak":
		return
	_from = bank.guest.transform
	bank.guest.watch(Vector3.INF)
	if mode == "find_acorn":
		answer = BOOK.ALLOWED.find(BOOK.hiding(glen.record.state))
		bank.leaves.close()
		bank.guest.show_acorn(false)
		bank.guest.show_cache(false)
		_turn = .76
		wait = .80
		glen.pen.start("search")
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		_turn = .0
		bank.perch(glen.route.traversal.local_feet)

func finish() -> void:
	if mode == "":
		return
	var pivot: Node3D = glen.day.garden.hands._pivot
	pivot.visible = _was_visible
	glen.opening._enable_runner()
	if mode == "untie_oak":
		bank.gift.finish()
	else:
		bank.guest.show_acorn(false)
		bank.guest.show_cache(false)
		bank.guest.watch(Vector3.INF)
		bank.guest.act("idle",0.0)
		bank.leaves.close()
		bank.returning()
	glen.pen.stop()
	mode = ""
	bank._active_scene = false

func can_pick() -> bool:
	return mode == "find_acorn" and stage == 0 and not done and wait <= .0

func choose(i: int) -> void:
	if not can_pick() or i < 0 or i >= 3 or opened.has(i):
		return
	_peek = i
	opened[i] = true
	wait = .65
	_brief = 1.52
	_turn = .46
	_from = bank.guest.transform
	_time = .0
	glen.sound.cue("rustle","cup",i+1,POCKETS.under(i).origin)
	if i == answer:
		stage = 1
		glen.pen.stop()
	else:
		cursor = i
		next(1)

func next(step: int) -> void:
	if mode != "find_acorn" or stage != 0:
		return
	for i in 3:
		cursor = posmod(cursor+step,3)
		if not opened.has(cursor):
			return

func input(event: InputEvent) -> void:
	if not can_pick() or glen.opening._is_paused():
		return
	var step := 0
	if event is InputEventKey and event.pressed and not event.echo:
		var code: int = event.keycode if event.keycode else event.physical_keycode
		if code in [KEY_A,KEY_LEFT]:
			step = -1
		elif code in [KEY_D,KEY_RIGHT]:
			step = 1
		elif code >= KEY_1 and code <= KEY_3:
			choose(code-KEY_1)
			glen.get_viewport().set_input_as_handled()
	elif event is InputEventJoypadButton and event.pressed:
		if event.button_index in [JOY_BUTTON_DPAD_LEFT,JOY_BUTTON_LEFT_SHOULDER]:
			step = -1
		elif event.button_index in [JOY_BUTTON_DPAD_RIGHT,JOY_BUTTON_RIGHT_SHOULDER]:
			step = 1
	if step != 0:
		next(step)
		glen.get_viewport().set_input_as_handled()

func _keep(verb: String, value := "") -> void:
	if _held:
		return
	_held = true
	glen._commit(verb,-1,value)
	wait = 1.55

func press() -> void:
	if done or wait > .0:
		return
	if _held or mode == "watch_hazel":
		done = true
		return
	match mode:
		"find_acorn":
			if stage == 0:
				choose(cursor)
				return
			if stage != 1:
				return
			stage = 2
			_time = .0
			wait = 1.3
		"untie_oak":
			if stage >= 3:
				return
			stage += 1
			wait = .55
			glen.sound.cue("rustle","cup",stage+1,bank.gift.PORCH)
		_:
			if stage == 0:
				stage = 1
				wait = .56
				_time = .0
			else:
				_keep(mode)

func _leaf(delta: float) -> Dictionary:
	var actor = bank.guest
	var pivot := POCKETS.under(1)
	var i := 1 if _peek < 0 else _peek
	var patch := POCKETS.under(i)
	var sit := POCKETS.animal(i)
	# Leave room to see the find before she puts her paws around it.
	var behind := .0
	if stage == 1:
		behind = .118
	elif stage == 2:
		behind = .118*(1.0-smoothstep(.0,.26,_time))
	sit.origin -= sit.basis.z*behind
	var fraction := smoothstep(.0,_turn,_time)
	actor.transform = _from.interpolate_with(sit,fraction)
	var cache: Transform3D = actor.transform.affine_inverse()*patch
	actor.cache_at(cache)
	actor.show_acorn(stage >= 1 and _time > .18)
	bank.leaves.rustle(delta,age,answer,opened)
	var pace := .86*sin(PI*fraction)
	if stage == 2:
		actor.act("find",clampf(_time/1.19,0,1),Vector3(0,.13,.48))
		if _time >= 1.19 and not _held:
			glen.sound.cue("pollen","cup",3,patch.origin)
			_keep("find_acorn",BOOK.ALLOWED[answer])
	elif stage == 1:
		actor.act("crouch",.65*smoothstep(.15,.64,_time),cache.origin)
	elif _peek >= 0 and _time < 1.12:
		actor.act("sniff",smoothstep(.0,1.12,_time),cache.origin)
	else:
		var correct: Vector3 = POCKETS.under(answer).origin
		var here: Vector3 = actor.transform.affine_inverse()*correct
		actor.act("lead",minf(fmod(age,3.1)/1.36,1.0),here)
	actor.advance(delta,G.hour(glen.record.state),pace)
	var detail := smoothstep(.0,.71,_time) if stage == 2 else .0
	var aim := pivot*Vector3(.0,.143,-.053)
	var eye := pivot*Vector3(.087,1.26,1.17)
	aim = aim.lerp(sit*Vector3(.0,.197,.223),detail)
	eye = eye.lerp(sit*Vector3(.525,.447,1.288),detail)
	if glen.get_viewport().get_visible_rect().size.aspect() < 1.35:
		eye = aim+(eye-aim)*1.30
	return {"eye":eye,"aim":aim,"fov":lerpf(41,43,detail)}

func _hello(delta: float) -> Dictionary:
	var actor = bank.guest
	var focus := Vector3(.19,.55,1.33)
	var action := "sniff"
	var beat := fmod(age,3.2)/3.2
	if mode == "watch_hazel":
		beat = fmod(age,5.0)
		if beat < 1.65:
			action = "greet"
			beat /= 1.65
		else:
			action = "sniff"
			beat = (beat-1.65)/3.35
	elif stage == 1:
		action = "greet"
		beat = smoothstep(0,1.61,_time)
	actor.act(action,beat,focus)
	actor.advance(delta,G.hour(glen.record.state))
	var aim: Vector3 = actor.transform*Vector3(.0,.292,.035)
	var eye: Vector3 = actor.transform*Vector3(.715+.073*sin(age*.69),.59,1.42)
	if glen.get_viewport().get_visible_rect().size.aspect() < 1.35:
		eye = aim+(eye-aim)*1.27
	return {"eye":eye,"aim":aim,"fov":40.0}

func shot(delta: float) -> Dictionary:
	age += delta
	_time += delta
	_brief = maxf(.0,_brief-delta)
	wait = maxf(.0,wait-delta)
	if _held and wait <= 0:
		done = true
	match mode:
		"find_acorn":
			return _leaf(delta)
		"untie_oak":
			_progress = move_toward(_progress,TOUCHES[stage],delta*.77)
			if _progress >= 1.0 and not _held:
				_keep("untie_oak")
			return bank.gift.view(_progress)
		_:
			return _hello(delta)

func words(delta: float, lens: Camera3D) -> Dictionary:
	var label := ""
	var text := ""
	if _held:
		return {"label":"","text":glen._brief}
	match mode:
		"find_acorn":
			if stage == 0:
				glen.pen.project(delta,lens,bank.leaves.project(),cursor,opened)
				text = POCKETS.FOUND[_peek] if _peek >= 0 and _brief > 0 else POCKETS.CLUE[answer]
				label = "Lift · "+str(POCKETS.LABELS[cursor])
			elif stage == 1:
				text = "A little brown hat. Hazel, over here!"
				label = "Show her"
		"meet_hazel":
			var first := stage == 0
			text = "She’s taking in every last smell on my sleeve." if first else "She tucked a paw under her chin. I’ll try it too."
			label = "Let her sniff" if first else "Wave back"
		"watch_hazel":
			text = "I can hear her teeth click. I think we’re talking."
			label = "Stand up"
		"invite_hazel":
			text = "There’s a patch of sun between my flower beds." if stage == 0 else "At lunchtime, then. I’ll look out for you."
			label = "Show the way" if stage == 0 else "See you there"
		"untie_oak":
			text = ["This ribbon smells familiar.","How did she tie such a small bow?","There’s a roll of cloth inside.",""][stage]
			label = ["Loosen the knot","Unfold the paper","Unroll it",""][stage]
	return {"label":label if wait <= 0 else "","text":text}
