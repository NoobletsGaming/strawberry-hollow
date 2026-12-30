extends RefCounted
## A piece of the household's weaving holds a little rain cup on the bare
## twig. The evening visitor is the same bird who spent spring here.
const WOVEN := preload("res://features/hollow/workshop/woven.gd")
const YEAR := preload("res://features/hollow/immersion/year.gd")
const MARK := preload("res://features/hollow/immersion/rise.gd").MARK
const V := preload("res://features/hollow/immersion/visitor.gd")
const WREN := preload("res://features/hollow/immersion/wren/wren.gd")
const VOICES := preload("res://features/hollow/immersion/chorus.gd")
const SIGHT := preload("res://features/hollow/immersion/wren/sight.gd")
const DROP := preload("res://features/hollow/immersion/shelter/drop.gd")
const LIGHTS := preload("res://features/hollow/immersion/lantern/lights.gd")
const CUP := preload("res://features/hollow/immersion/winter/cup.gd")
const MIRROR := preload("res://features/hollow/immersion/winter/mirror.gd")
const SIP := preload("res://features/hollow/immersion/winter/sip.gd")
const POOL := MARK + Vector3(.55896,.754,-.03418)
var cap: CUP
var surface: MIRROR
var pearl: DROP
var cloth := -1
var visits := 0
var age := -1.
var touched := -1.
var _wait := .0
var _rest := .0
var _chill := -.1
var _quiet := false
var _hidden := false
var _place := Vector2.ZERO
var glance := Vector3.INF
var tip := Vector3.INF


static func yarn(weaving: Variant) -> int:
	if not weaving is Dictionary:
		return -1
	for slot in [&"rack",&"stool"]:
		var code: Variant = weaving.get(slot)
		if typeof(code) in [TYPE_INT,TYPE_FLOAT] and is_finite(float(code)) \
				and code>=0 and code<WOVEN.CODE_COUNT and code==int(code) \
				and WOVEN.pattern_of(int(code))==3:
			return int(code)
	return -1


static func bare(year: YEAR) -> bool:
	return year.index==3 or (year.index==2 and year.day>=16)


func dress(host: Node3D, code: int) -> void:
	stop()
	visits = 0
	_wait = .0
	_rest = 1.68
	_hidden = false
	_quiet = false
	cloth = code
	if code<0:
		if is_instance_valid(cap):
			cap.hide()
		return
	if not is_instance_valid(cap):
		cap = CUP.new()
		cap.name = "OakThread"
		host.add_child(cap)
		cap.position = POOL
		surface = MIRROR.new()
		surface.name = "CollectedRain"
		cap.add_child(surface)
		surface.setup()
		pearl = DROP.new()
		pearl.name = "OneSip"
		cap.add_child(pearl)
		pearl.stop()
	cap.setup(cloth)
	cap.show()


func wake(host: Node3D, wrapping: Node, year: YEAR, hour: float) -> void:
	# A packed cloth leaves no loose thread on the next morning. Only read
	# displayed pieces, never the work in progress or the unlocked patterns.
	var code := -1
	if bare(year):
		var page: Dictionary = wrapping.trip.read()
		code = yarn(page.get("weaving"))
	dress(host,code)
	if code>=0:
		_chill = year.chill(hour)
		surface.touch(-1.,Vector2.ZERO,_chill)


func stop() -> void:
	# A page turn before contact leaves a quiet chance to come back.
	if age>=.0 and touched<.0:
		_rest = maxf(_rest,1.25)
	_wait = .0
	age = -1.
	glance = Vector3.INF
	tip = Vector3.INF
	if touched>=.0 and is_instance_valid(surface):
		surface.touch(-1.,Vector2.ZERO,maxf(.0,_chill))
	if is_instance_valid(pearl):
		pearl.stop()
	touched = -1.


func lens(eye: Vector3, focus: Vector3, bird_hidden := false) -> void:
	if cloth<0 or not is_instance_valid(cap):
		return
	var conceal := eye.is_finite() and focus.is_finite() and eye.distance_squared_to(POOL)<22. \
			and SIGHT._crosses(POOL+Vector3.DOWN*.055,eye,eye.lerp(focus,.86),.37 if _hidden else .28)
	# The spring arm can turn into the fork after the pose was computed.
	# Keep the first actual *visible* contact. A later interruption simply
	# clears the bead, which follows the bill but is parented to the cup.
	if (bird_hidden or conceal) and age>=.0:
		if touched==age:
			visits -= 1
			_quiet = false
			_rest = 1.25
		stop()
	if conceal!=_hidden:
		_hidden = conceal
		cap.visible = not conceal


func _ready(now: float, v: V, weather: LIGHTS) -> bool:
	return ((now>=11.9 and now<14.93) or (now>=16.6 and now<18.16)) \
			and weather.dusk.exposed and weather.dusk.rain<.052 and not weather.occupied() \
			and v.phase==V.Phase.REST and v.age>2.48 and not v.carry and v.song_age>1.68


func advance(dt: float, hour: float, chill: float, lights: LIGHTS, feet: Vector3, speed: float,
		busy: bool, visitor: V, wren: WREN, chorus: VOICES) -> void:
	if cloth<0:
		return
	if absf(_chill-chill)>.01:
		_chill = chill
		if age<.0:
			surface.touch(-1.,Vector2.ZERO,chill)
	var dist := feet.distance_squared_to(MARK)
	_rest = maxf(.0,_rest-dt)
	if dist>68.:
		_quiet = false
	var permitted := dist<33. and dist>5.8 and not busy and not _hidden and wren.visible and wren._rig.visible \
			and _ready(hour,visitor,lights)
	if not permitted:
		if age>=.0:
			stop()
		_wait = .0
		return
	if age<.0:
		if _quiet or _rest>.0 or speed>.53:
			_wait = .0
			return
		_wait += dt
		if _wait<1.64 or not visitor.can_sing() or visitor.peck>.001 \
				or not chorus.between_phrases(SIP.LENGTH+.88):
			return
		age = .0
		touched = -1.
		_place = Vector2.ZERO
	age += dt
	if age>=SIP.LENGTH:
		stop()
		return
	visitor.notice(POOL,.27)
	tip = SIP.apply(wren,visitor,age)
	var height := tip-POOL
	if age>.61 and age<2.88:
		glance = wren.transform*(wren.grip()*Vector3(.0,.08,.17))
	else:
		glance = Vector3.INF
	# The first real crossing starts one ripple. A slow frame can miss the
	# exact surface, in which case use the tip's observed point of contact.
	if touched<.0 and height.y<=.0 and Vector2(height.x,height.z).length_squared()<.0009:
		touched = age
		visits += 1
		_quiet = true
		_rest = 38.
		_place = Vector2(height.x,height.z)
	surface.touch(age-touched if touched>=.0 else -1.,_place,chill)
	if touched>=.0:
		var amount := smoothstep(.0,.065,height.y)*(1.-smoothstep(2.17,2.71,age))
		pearl.on_tip(height-Vector3.UP*.026*amount,.47*amount,lights.dusk.sky)
