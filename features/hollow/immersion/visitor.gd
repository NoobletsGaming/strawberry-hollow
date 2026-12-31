extends RefCounted
## A wren can leave the path, fly a wide arc and settle on its original
## foothold. There is never a player lock, animation camera or reward.
const WATCH := preload("res://features/hollow/immersion/watch.gd")
enum Phase { AWAY, DESCEND, REST, BOW, RISE }
const DROP := 1.86
const CLIMB := 1.36
const GATHER := .184
var phase := Phase.AWAY
var feet := Vector3.ZERO
var seat := Vector3.ZERO
var yaw := 0.
var bank := 0.
var lean := 0.
var gaze := Vector2.ZERO
var flight := 0.
var peck := 0.
var blink := 0.
var crouch := 0.
var song := 0.
var flap := 0.
var impulse := 0.
var rustle := false
var index := 0
var age := 0.
var elapsed := 0.
var delay := 0.
var song_age := 30.
var song_kind := 0
var variant := 0
var pitch := 1.
var visits := 0
var carry := false
var _side := 1.
var _toward := 0.
var _peck_wait := 1.5
var _peck_age := 4.
var _blink_wait := 2.
var _head_wait := .0
var _notice := .0
var _nearby := Vector3.ZERO
var _interest := Vector2.ZERO
var _attention := .0
var _still := .0
var _turn := .0
var _rng:=RandomNumberGenerator.new()


func setup(at: Vector3, who: int) -> void:
	index = who
	seat = at
	_side = -1. if who==0 else 1.
	_toward = .67*_side


func wake(day: int, hour: float) -> void:
	_rng.seed = day*463 + index*726 + 43283
	elapsed = _rng.randf_range(0.,3.)
	age = 0.
	gaze = Vector2.ZERO
	interest_reset()
	phase = Phase.REST if WATCH.visiting(day,hour,index) else Phase.AWAY
	feet = seat
	yaw = _toward
	bank = 0.
	lean = 0.
	flight = 0.
	flap = 0.
	impulse = 0.
	crouch = 0.
	song = 0.
	blink = 0.
	song_age = 30.
	rustle = false
	visits = 0
	carry = false
	delay = .35+.86*index


func interest_reset() -> void:
	_peck_age = 3.
	_peck_wait = _rng.randf_range(.76,4.21)
	_blink_wait = _rng.randf_range(.78,3.34)
	_head_wait = 0.
	_notice = .0
	_attention = 0.
	_still = 0.
	_interest = Vector2.ZERO
	peck = 0.


func can_sing() -> bool:
	return not carry and phase == Phase.REST and age > .66 and song_age > 1.6 and _peck_age > .54


func sing(id: int, pattern: int, speed: float) -> void:
	song_kind = id
	variant = pattern
	pitch = speed
	song_age = 0.
	_peck_wait = maxf(_peck_wait,1.65)


func _flight_path(t: float, landing: bool) -> Vector3:
	# Both pass behind the verge, well clear of the path and the camera.
	# A flared landing uses more horizontal distance than the initial lift.
	var s := _side
	var arc := Vector3(2.05*s, 5.3, 6.8) if landing else Vector3(1.25*s, 7.8, 5.55)
	var crown := Vector3(.37*s,.48,.87) if landing else Vector3(.65*s,1.81,.18)
	return seat.bezier_interpolate(seat+crown, seat+arc, seat+Vector3(s*2.66,13.8,12.7),t)


func _fly(landing: bool) -> void:
	var u := clampf(age/(DROP if landing else CLIMB),0.,1.)
	var t := 1.-u if landing else u
	var p := _flight_path(t,landing)
	var along := (_flight_path(t+.002,landing)-p).normalized() * (-1. if landing else 1.)
	feet = p
	var norm := minf(1.,t*4.8)
	flight = smoothstep(.0,.048,t) if landing else .42+.58*smoothstep(0.,.058,t)
	var aim := atan2(-along.x,-along.z)
	yaw = lerp_angle(_toward if landing else _turn,aim,smoothstep(.0,.26,t))
	lean = (asin(clampf(along.y,-1.,1.))*.64 + (.47*(1.-norm) if landing else .13))*norm
	bank = _side*(.26 if landing else -.34)*sin(t*PI)
	gaze = Vector2(0.,-.24*lean)
	if not landing and t<.142:
		gaze = Vector2(-.49*_side,.18).lerp(gaze,smoothstep(.0,.142,t))
	peck = 0.
	crouch = 0.
	if u >= 1.:
		phase = Phase.REST if landing else Phase.AWAY
		age = 0.
		flight = 0.
		lean = 0.
		bank = 0.
		if landing:
			yaw = _toward
			feet = seat
			impulse = 1.
			rustle = true
			interest_reset()
		else:
			delay = _rng.randf_range(4.6,8.2) + index*1.5


func notice(point: Vector3, seconds: float) -> void:
	if phase==Phase.REST and not carry and song_age>1.06:
		_notice = seconds
		_nearby = point - seat - Vector3.UP*.88
		_peck_wait = maxf(seconds+.14,_peck_wait)


func _watch(delta: float, relative: Vector3, d: float, speed: float, dart: bool) -> void:
	_head_wait -= delta
	_peck_wait -= delta
	_peck_age += delta
	_attention = move_toward(_attention,1.-smoothstep(2.95,5.35,d),delta*2.51)
	if _head_wait <= 0.:
		_head_wait = _rng.randf_range(.53,1.83)
		_interest = Vector2(_rng.randf_range(-.56,.58),_rng.randf_range(-.25,.13))
	var child := Vector2(clampf(wrapf(atan2(-relative.x,-relative.z)-yaw,-PI,PI),-.95,.95),
		clampf(atan2(relative.y-.14,d),-.39,.32))
	var regard := _interest.lerp(child,_attention*.91)
	if _notice>.0:
		_notice = maxf(.0,_notice-delta)
		var dx := wrapf(atan2(-_nearby.x,-_nearby.z)-yaw,-PI,PI)
		var dy := atan2(_nearby.y,Vector2(_nearby.x,_nearby.z).length())
		regard = regard.lerp(Vector2(clampf(dx,-.96,.96),clampf(dy,-.46,.28)),smoothstep(.0,.24,_notice))
	regard.y += .19*song
	gaze = gaze.lerp(regard,1.-exp(-delta*12.3))
	if not carry and _peck_wait <= 0. and song_age > 1.22 and (speed < .66 or d > 3.14) and not dart:
		_peck_wait = _rng.randf_range(2.77,6.6)
		_peck_age = 0.
	peck = smoothstep(.0,.158,_peck_age)*(1.-smoothstep(.204,.409,_peck_age))
	crouch = .72*impulse*(1.-smoothstep(.008,.23,age))


func depart() -> void:
	phase = Phase.BOW
	age = 0.
	song_age = 30.
	song = 0.
	_turn = _toward - .21*_side


func advance(delta: float, visitor: Vector3, speed: float, wanted: bool, quiet: bool) -> void:
	elapsed += delta
	age += delta
	rustle = false
	song_age += delta*pitch
	song = WATCH.throat(song_kind,variant,song_age)
	flap = fposmod(flap+delta*TAU*(6.1+.64*index+.31*sin(elapsed*4.3)), TAU)
	impulse = maxf(0.,impulse - delta*1.85)
	_blink_wait -= delta
	if _blink_wait < -.14:
		_blink_wait = _rng.randf_range(1.38,4.16)
	blink = smoothstep(-.133,-.067,_blink_wait)*(1.-smoothstep(-.037,.021,_blink_wait))
	var relative := visitor-seat
	var distance := Vector2(relative.x,relative.z).length()
	var rush := speed > 2.05 and distance < 2.59+.17*index
	var near := distance < 1.98 + .09*index
	_still = _still + delta if speed < .25 else 0.
	match phase:
		Phase.AWAY:
			delay = maxf(0.,delay-delta)
			if wanted and not quiet and delay<=0. and (distance>3.88 or (_still>2.6 and distance>2.17)):
				phase = Phase.DESCEND
				age = 0.
				visits += 1
				_fly(true)
		Phase.DESCEND:
			_fly(true)
		Phase.REST:
			# Let a visit end on time during other scenes, but only
			# the free walk can send a resting bird up into the trees.
			var startled := not quiet and (near or rush)
			_watch(delta,relative,distance,speed,startled)
			if not wanted or (startled and age > .21):
				depart()
		Phase.BOW:
			var u := clampf(age/GATHER,0.,1.)
			var spring := smoothstep(.34,.88,u)
			yaw = lerp_angle(_toward,_turn,spring)
			peck = move_toward(peck,0.,delta*11.0)
			gaze = gaze.lerp(Vector2(-.49*_side,.18),spring)
			crouch = smoothstep(.0,.52,u)*(1.-smoothstep(.62,1.,u))
			flight = .42*smoothstep(.62,1.,u)
			if u>=1.:
				phase = Phase.RISE
				age=0.
				rustle = true
				impulse = .62
				_fly(false)
		Phase.RISE:
			_fly(false)
