extends RefCounted
## A child who stops by the bells and takes a little step along the path
## sometimes finds the nearer wren doing the same. No action or time input.
const BANK := preload("res://features/hollow/immersion/rise.gd")
const VOICES := preload("res://features/hollow/immersion/chorus.gd")
const V := preload("res://features/hollow/immersion/visitor.gd")
const W := preload("res://features/hollow/immersion/wren/wren.gd")
const STEP := preload("res://features/hollow/immersion/verge/sidestep.gd")

enum Phase { LISTEN, WATCH, FOLLOW, HOP }
const REST := 0.67
const NOISE := 0.103
const MINIMUM := 0.249
const MAXIMUM := 1.65
const EYE := Vector3(0,.95,0)
var phase := Phase.LISTEN
var which := -1
var direction := .0
var contact := 1.0
var shift := Vector2.ZERO
var age := .0
var _origin := Vector3.INF
var _sample := Vector3.INF
var _still := .0
var _rest := .0
var _answer := false
var _eyes := Vector3.INF


func reset() -> void:
	hush()
	_rest = .0


func hush() -> void:
	phase = Phase.LISTEN
	which = -1
	_origin = Vector3.INF
	_sample = Vector3.INF
	_still = .0
	_eyes = Vector3.INF
	age = .0
	direction = .0
	_answer = false
	contact = 1.
	shift = Vector2.ZERO


# Reserve just the time left to land. A young wren should never be
# asked to delay a visit for an adult’s response.
func needs_room() -> float:
	return maxf(.0, STEP.SPAN-age) if phase==Phase.HOP else STEP.SPAN+.27


func lookout(feet: Vector3) -> Vector3:
	return _eyes if _eyes.is_finite() and feet.distance_squared_to(_eyes)<36. else Vector3.INF


func _in_reach(feet: Vector3) -> bool:
	var d := feet-BANK.MARK
	return absf(d.x)<2.14 and d.z< -2.72 and d.z> -5.04 and absf(d.y)<.6


func _watch_step(dt: float, feet: Vector3, speed: float) -> void:
	# Reach a gentle stop within a patch, not at an exact coordinate. A
	# brief thumb correction is harmless, but slow continuous travel is not.
	if not _sample.is_finite() or _sample.distance_squared_to(feet)>NOISE*NOISE or speed>.93:
		_sample = feet
		_still = .0
	elif speed < .49:
		_still += dt


func advance(dt: float, feet: Vector3, speed: float, allowed: bool, room: bool,
		pair: Array[V], chorus: VOICES, prefer_other := false) -> void:
	_rest = maxf(.0, _rest-dt)
	if not allowed or not _in_reach(feet) or (phase==Phase.LISTEN and _rest>.0):
		if phase!=Phase.LISTEN or _sample.is_finite():
			hush()
		return
	for bird in pair:
		if bird.phase != V.Phase.REST or bird.carry:
			hush()
			return
	var previous := age
	age += dt
	_watch_step(dt,feet,speed)
	if phase==Phase.HOP:
		var w := pair[which]
		_answer = _answer and speed<.92 and feet.distance_squared_to(_origin)<.19*.19
		if not room or not w.can_sing() or w.peck>.001:
			hush()
			return
		w.notice(feet+EYE,.32)
		# Two feather-light contacts on the bark, each only once even
		# after a long frame. The ordinary effects slot drops busy taps.
		var land := STEP.OUT*STEP.LAND
		var home := STEP.TURN+STEP.BACK*STEP.LAND
		if _answer and age>=land and previous<land:
			chorus.small(&"hop",0,w.seat+Vector3.RIGHT*STEP.TRAVEL*direction,.84)
		if _answer and age>=home and previous<home:
			chorus.small(&"hop",1,w.seat,.91)
		if age >= STEP.SPAN:
			if _answer and _still>=.74:
				chorus.respond(w)
			hush()
		return
	if phase==Phase.LISTEN:
		if _still >= REST:
			_origin = feet
			which = 0 if feet.x < BANK.MARK.x else 1
			phase = Phase.WATCH
			age = 0.
		return
	var offset := feet-_origin
	var distance := absf(offset.x)
	if distance>MAXIMUM or absf(offset.z)>.57 or age>6.8:
		hush()
		return
	if phase==Phase.WATCH and distance>=MINIMUM:
		phase = Phase.FOLLOW
		direction = signf(offset.x)
		age = .0
		_still = .0
		_sample = feet
	if phase==Phase.FOLLOW:
		if offset.x*direction<MINIMUM-.09 or age>5.4:
			hush()
			return
		# Wait through a normal song or peck as long as the child is
		# paying attention. An interrupted encounter never schedules audio.
		if _still<.43 or distance<MINIMUM-.03 or distance<absf(offset.z)*1.32:
			return
		# Leave the full 1.24-second listening margin after landing,
		# including one long frame. between_phrases already allows .48.
		if not room or not chorus.between_phrases(STEP.SPAN+.92):
			return
		# The child may now be between the viewer and the listening bird.
		# The other wren can volunteer before takeoff. Once airborne the
		# same bird must finish the gesture and give the answer.
		var next := 1-which if prefer_other else which
		if not pair[next].can_sing() or pair[1-next].song_age<1.6:
			return
		which = next
		phase = Phase.HOP
		age = .0
		_rest = 26.0
		_origin = feet
		_answer = true
		pair[which].notice(feet+EYE,.32)


## The ordinary pose has already reset all joints when this runs.
func present(birds: Array[W], pair: Array[V]) -> void:
	contact = 1.
	shift = Vector2.ZERO
	_eyes = Vector3.INF
	if which<0:
		return
	var w := birds[which]
	var v := pair[which]
	if not w.visible or v.phase!=V.Phase.REST or v.carry or v.peck>.001 or v.song_age<1.06:
		return
	if phase==Phase.HOP:
		contact = STEP.pose(w, v, age/STEP.SPAN, direction)
		shift[which] = w.position.x - v.feet.x
	elif phase==Phase.WATCH and age<1.18:
		var tilt := smoothstep(.0,.36,age)*(1.-smoothstep(.65,1.18,age))
		w._head.rotation.z += (.17 if which==0 else -.17)*tilt
		w._skin.set_instance_shader_parameter(&"head_turn",w._head.rotation)
	else:
		return
	_eyes = w.transform*(w.grip()*Vector3(.0,.09,.20))
