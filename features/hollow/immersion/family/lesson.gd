extends RefCounted
## The youngster balances over the gap between the fork and a single patch
## of bark. All points are in the traversal's space, independent of camera.
const YOUNG := preload("res://features/hollow/immersion/family/sound/young_sound.gd")
const V := preload("res://features/hollow/immersion/visitor.gd")
enum Phase { HIDDEN, NEST, GATHER, FLUTTER, TWIG, AWAY, BACK }
const GATHER := .32
const LONG := 1.56
const TILT := .20
var phase := Phase.HIDDEN
var maturity := -1.
var age := .0
var moment := .0
var position := Vector3.ZERO
var home := Vector3.ZERO
var branch := Vector3.ZERO
var yaw := .0
var lean := .0
var roll := .0
var gaze := Vector2.ZERO
var crouch := .0
var wing := .0
var tucked := .0
var beat := .0
var blink := .0
var voice := .0
var impact := -1
var contact := .0
var answer := -1
var rate := 1.
var jumps := 0
var replies := 0
var _speaker := -1
var _toward := .0
var _from := .0
var _going := true
var _leaving := false
var _reply_in := -1.
var _patience := .0
var _phrase_clock := 99.
var _breath := .0
var _variant := 0
var _still := .0
var _rest := .0
var _blink_in := 1.2
var _watch := .0
var _curious := Vector2.ZERO
var _time := .54
var _day := 0
var _rng := RandomNumberGenerator.new()


func wake(day: int, growth: float, now: bool, cup: Vector3, twig: Vector3) -> void:
	_day = day
	_rng.seed = 3967 + 109*day
	home = cup
	branch = twig
	maturity = growth
	position = home
	phase = Phase.NEST if now and growth>=0. else Phase.HIDDEN
	age = .0
	moment = .0
	_toward = -.24 if posmod(day,2)==0 else .24
	yaw = _toward
	lean = .0
	roll = .0
	contact = .0
	crouch = .52 if growth<.35 else .0
	tucked = .0
	wing = .0
	beat = .0
	blink = .0
	gaze = Vector2.ZERO
	_blink_in = _rng.randf_range(.6,2.6)
	_watch = .0
	_curious = Vector2.ZERO
	_rest = .0
	_leaving = false
	impact = -1
	jumps = 0
	replies = 0
	_breath = .0
	hush()


func hush() -> void:
	_speaker = -1
	_reply_in = -1.
	_still = .0
	answer = -1
	voice = .0
	_phrase_clock = 99.


func heard(which: int) -> void:
	if phase not in [Phase.NEST,Phase.TWIG] or _breath>0.:
		return
	_speaker = which
	# Wait for either adult to finish, including the space before a reply.
	_reply_in = _rng.randf_range(1.31,1.72)
	_patience = 1.12


func interesting() -> bool:
	return phase in [Phase.GATHER,Phase.FLUTTER,Phase.AWAY,Phase.BACK] or \
			(phase==Phase.TWIG and age<.58) or _phrase_clock<.78


## A quiet interval between lessons. The adult can move its inner wing only
## while the branch between the two parents is going to stay unoccupied.
func branch_free(seconds: float) -> bool:
	if phase == Phase.HIDDEN:
		return true
	if phase != Phase.NEST or _reply_in > 0. or _phrase_clock < 1.24:
		return false
	return maturity < .46 or _rest > seconds or _still + seconds < 6.34


func _start(going: bool, leave: bool) -> void:
	age = 0.
	_going = going
	_leaving = leave
	_from = yaw
	var path := branch-home if going else home-branch
	_toward = .23 if leave else atan2(-path.x,-path.z)
	if leave:
		_toward = signf(_from+.0001)*(PI-.093)
	_time = lerpf(.64,.45,maturity) if going else lerpf(.58,.48,maturity)
	phase = Phase.GATHER
	_speaker = -1
	_reply_in = -1.


func _launch() -> void:
	var u := clampf(age/GATHER,0.,1.)
	yaw = lerp_angle(_from,_toward,smoothstep(.03,.89,u))
	gaze = gaze.lerp(Vector2.ZERO,smoothstep(.0,.69,u))
	crouch = smoothstep(.0,.63,u)*(1.-smoothstep(.68,1.,u))
	wing = .42*smoothstep(.66,1.,u)
	if u>=1.:
		age = .0
		beat = PI*.50
		phase = Phase.AWAY if _leaving else Phase.FLUTTER


func _short() -> void:
	var u := clampf(age/_time,0.,1.)
	var p := home if _going else branch
	var q := branch if _going else home
	# A ballistic launch carries the toes over the moss lip in each
	# direction. The wings cushion the end and fold against the back.
	var arc := 4.*u*(1.-u)
	var path := smoothstep(.0,1.,u)
	position = p.lerp(q,.38*u+.62*path)+Vector3.UP*arc*lerpf(.465,.33,maturity)
	lean = .28*(1.-2.*u)*sin(PI*u)
	contact = (1.-smoothstep(.0,.09,1.-u)) if _going else (1.-smoothstep(.0,.09,u))
	roll = TILT*contact + .094*sin(u*TAU)*(-1. if _going else 1.)
	wing = (.42+.58*smoothstep(.0,.12,u))*(1.-smoothstep(.83,1.,u))
	tucked = smoothstep(.0,.22,u)*(1.-smoothstep(.58,.86,u))
	var aim := .17 if _going else -.47
	yaw = lerp_angle(_toward,aim,smoothstep(.44,.99,u))
	if u>=1.:
		position = q
		age = .0
		phase = Phase.TWIG if _going else Phase.NEST
		_rest = _rng.randf_range(5.6,9.3) if _going else _rng.randf_range(16.,30.)
		_still = 0.
		impact = 1 if _going else 0
		if _going:
			jumps += 1


func _long() -> void:
	var arrives := phase==Phase.BACK
	var u := clampf(age/LONG,0.,1.)
	var t := 1.-u if arrives else u
	var start := home if _going else branch
	position = start.bezier_interpolate(start+Vector3(.0,1.87,.38),
			home+Vector3(-.78,5.7,5.8),home+Vector3(-2.5,12.4,12.9),t)
	contact = 0. if _going else 1.-smoothstep(.0,.041,t)
	tucked = smoothstep(.0,.11,t)
	roll = TILT*contact+.19*sin(PI*t)
	lean = (.42 if not arrives else -.23)*smoothstep(.0,.14,t)
	wing = smoothstep(.0,.07,t) if arrives else .42+.58*smoothstep(.0,.074,t)
	yaw = lerp_angle(.13,-.18,smoothstep(.0,.37,t)) if arrives else _toward
	if u>=1.:
		phase = Phase.NEST if arrives else Phase.HIDDEN
		age = .0
		_still = .0
		_rest = 1.6
		if arrives:
			impact = 0


func _reply(dt: float, room: bool, near: bool) -> void:
	if _reply_in<=0.:
		return
	_reply_in -= dt
	if _reply_in>0.:
		return
	# An adult can start a peck in the gap between two phrases. Leave a
	# little time to hear whether it replies, then take the open turn.
	if not room and near and _patience>0.:
		_patience -= dt
		_reply_in = .012
		return
	if room and near and _still>.77 and _breath<=0.:
		_variant = 1 if maturity<.25 else (2 if maturity>.61 and posmod(_day+replies,2)==0 else 0)
		rate = _rng.randf_range(.96,1.034) - .06*maturity
		_phrase_clock = .0
		_breath = _rng.randf_range(20.5,29.3)
		answer = _variant
		replies += 1


func _resting(dt: float, feet: Vector3, pair: Array[V], low: bool, sleeping: bool,
		near: bool) -> void:
	tucked = .0
	var on_wood := phase==Phase.TWIG
	_watch -= dt
	if _watch<=0.:
		_watch = _rng.randf_range(.39,1.85)
		_curious = Vector2(_rng.randf_range(-.45,.45),_rng.randf_range(-.13,.17))
	var interest := _curious
	var focus := feet+Vector3.UP*.87 if near and _still>.48 else Vector3.INF
	if _speaker>=0 and (_reply_in>0. or _phrase_clock<.62) and pair[_speaker].phase==V.Phase.REST:
		focus = pair[_speaker].feet+Vector3.UP*.84
	if focus.is_finite():
		var rel := focus-position
		var dx := wrapf(atan2(-rel.x,-rel.z)-yaw,-PI,PI)
		var dy := atan2(rel.y-.25-.23*maturity,Vector2(rel.x,rel.z).length())
		interest = Vector2(clampf(dx,-.94,.94),clampf(dy,-.36,.49)) + .14*_curious
	if sleeping or low:
		interest = Vector2(.32 if sleeping else .0,-.46 if sleeping else -.23)
	gaze = gaze.lerp(interest,1.-exp(-dt*9.1))
	var tuck := 1. if sleeping or low else .54*(1.-smoothstep(.0,.43,maturity))
	crouch = move_toward(crouch,tuck,dt*5.7)
	if age<.37 and moment>age+.01:
		crouch = maxf(crouch,smoothstep(.0,.084,age)*(1.-smoothstep(.084,.37,age)))
	contact = 1. if on_wood else 0.
	lean = 0.
	roll = contact*TILT
	wing = .0
	# Before its first flight a youngster tries its wings in place.
	if not on_wood and maturity>=.21 and maturity<.46 and not sleeping and not low \
			and _still>1. and _phrase_clock<1.24:
		wing = .41*smoothstep(.42,.53,_phrase_clock)*(1.-smoothstep(.9,1.24,_phrase_clock))


func advance(dt: float, feet: Vector3, speed: float, hour: float, here: bool, quiet: bool,
		pair: Array[V], room: bool) -> void:
	impact = -1
	answer = -1
	if maturity<0.:
		return
	var d := Vector2(feet.x-branch.x,feet.z-branch.z).length()
	var low := d<2.17 or (speed>2.05 and d<2.88)
	var near := not quiet and d<6.2 and not low
	var sleeping := hour<6.2 or hour>18.66
	if quiet or sleeping or low:
		hush()
	age += dt
	moment += dt
	_still = _still+dt if near and speed<.33 else .0
	_rest = maxf(.0,_rest-dt)
	_breath = maxf(.0,_breath-dt)
	_phrase_clock += dt*rate
	voice = YOUNG.throat(_variant,_phrase_clock)
	beat = fposmod(beat+dt*TAU*(6.62+.74*cos(moment*5.3)),TAU)
	_blink_in -= dt
	if _blink_in < -.14:
		_blink_in = _rng.randf_range(1.25,3.88)
	var lid := smoothstep(-.14,-.065,_blink_in)*(1.-smoothstep(-.032,.0,_blink_in))
	blink = move_toward(blink,1.,dt*2.9) if sleeping else lid
	match phase:
		Phase.HIDDEN:
			if here and not quiet and not low:
				_going = true
				age = .0
				phase = Phase.BACK
				_long()
		Phase.GATHER: _launch()
		Phase.FLUTTER: _short()
		Phase.AWAY, Phase.BACK: _long()
		Phase.TWIG, Phase.NEST:
			_reply(dt,room,near)
			_resting(dt,feet,pair,low,sleeping,near)
			if not here:
				_start(phase==Phase.NEST,true)
			elif phase==Phase.TWIG:
				if low or sleeping or (_rest<=0. and _phrase_clock>1. and _reply_in<=0.):
					_start(false,false)
			elif near and _rest<=0. and _still>6.34 and maturity>=.46 and not sleeping \
					and _phrase_clock>1.2 and _reply_in<=0. and age>1.:
				_start(true,false)
