extends Node3D
## The mossy side of the walk. There are no hit targets here. A pause in
## the grass is an invitation. The tip stays warm through the whole visit.
const LEAF := preload("res://features/hollow/immersion/lantern/leafbed.gd")
const DROP := preload("res://features/hollow/immersion/lantern/pearls.gd")
const GUEST := preload("res://features/hollow/immersion/lantern/firefly.gd")
const NIGHT := preload("res://features/hollow/immersion/lantern/dusk.gd")
const MOTION := preload("res://features/hollow/immersion/lantern/fireflight.gd")
const BANK := preload("res://features/hollow/immersion/rise.gd")
const YEAR := preload("res://features/hollow/immersion/year.gd")
# x, z, scale and turn on the sloping front of the verge
const ROOTS := [Vector4(-.84,-1.05,.86,-.12),Vector4(.16,-1.10,.78,.16),Vector4(1.44,-1.16,.82,-.12)]
const YAW := [-1.17,1.24,1.21]
const SIZE := .92
var dusk:=NIGHT.new()
var clovers:Array[LEAF]=[]
var beads:Array[DROP]=[]
var guests:Array[GUEST]=[]
var dances:Array[MOTION]=[]
var _stems:Array[Node3D]=[]
var _glints: Array[Vector3]=[]
var _looks := -1
var _listen := .0
var _rest := .0
var _next := 0
var _now := .0
var _read_in := .0
var _last_hour := .0
var _day := 0
var _prior := 0
var _visible_water:=false
var _beaded:=-1
var _touch:=-10.


func setup() -> void:
	if not clovers.is_empty():return
	name="UnderThreeHearts"
	position=BANK.MARK
	for i in ROOTS.size():
		var spot:Vector4=ROOTS[i]
		var stem:=Node3D.new()
		stem.name="Stem%d"%i
		add_child(stem)
		stem.transform=Transform3D(Basis(Vector3.UP,spot.w).scaled(Vector3.ONE*spot.z),
				BANK.sample_surface(spot.x,spot.y)-.012*Vector3.UP)
		_stems.append(stem)
		var sprig:=LEAF.new()
		stem.add_child(sprig)
		sprig.setup()
		clovers.append(sprig)
		var water:=DROP.new()
		stem.add_child(water)
		water.setup(17+i*7)
		beads.append(water)
		dances.append(MOTION.new())
		_glints.append(Vector3.INF)


func _weather(day:Node) -> void:
	if is_instance_valid(day) and day.has_method(&"weather"):
		var snapshot=day.weather()
		dusk.observe(snapshot if snapshot is Dictionary else {})
	else:
		dusk.observe({})
	_read_in=.30


func wake(day:Node,year:YEAR,hour:float,wind:float) -> void:
	_day=year.absolute
	_beaded=-1
	_listen=.0
	_rest=.0
	_now=.0
	_next=0
	_looks=-1
	_last_hour=hour
	dusk.wake(year)
	_weather(day)
	dusk.sample(.0,hour,wind,true)
	_prior=dusk.expected(hour)
	for i in ROOTS.size():
		dances[i].dawn(i,_day,i<_prior)
		_glints[i]=Vector3.INF
		if i<guests.size():guests[i].hide()
	_pose(.0,Vector3.INF,_prior,false,true)


func _accommodate(count:int) -> void:
	while guests.size()<count:
		var visitor:=GUEST.new()
		visitor.name="Glow%d"%guests.size()
		add_child(visitor)
		visitor.setup(guests.size())
		visitor.hide()
		guests.append(visitor)


func lookout(feet:Vector3) -> Vector3:
	if _looks<0 or _looks>=guests.size() or not feet.is_finite():return Vector3.INF
	var bug:=guests[_looks]
	if not bug.visible or not dances[_looks].moving():return Vector3.INF
	var at:=position+bug.transform*bug.face()
	return at if at.distance_squared_to(feet)<42. else Vector3.INF


func occupied() -> bool:
	return _prior>0 or dances[1].phase!=MOTION.Phase.HIDDEN


func join_water(index:int) -> void:
	if index>=0 and index<beads.size() and _visible_water:
		_touch=_now
		_beaded=index


func hush() -> void:
	_beaded=-1
	_listen=.0
	_looks=-1
	_rest=maxf(_rest,1.48)


func advance(dt:float,day:Node,hour:float,wind:float,feet:Vector3,speed:float,quiet:bool) -> void:
	_read_in-=dt
	if _read_in<=.0 or absf(hour-_last_hour)>.3:
		_weather(day)
	_last_hour=hour
	dusk.sample(dt,hour,wind)
	_now+=dt
	_rest=maxf(.0,_rest-dt)
	var delta:=feet-position
	var distance:=Vector2(delta.x,delta.z).length()
	var shy:=quiet or dusk.rain>.48 or (speed>1.98 and distance<3.36) or distance<1.92
	var stays:=not shy and distance<5.76 and speed<.26
	_listen=_listen+dt if stays else .0
	var expected:=dusk.expected(hour)
	var in_flight:=false
	for dance in dances:
		if dance.moving():
			in_flight=true
			break
	var present:=expected
	# If time changes by a whole afternoon, let the visitors arrive in
	# order. They do not compete for attention with the last bird song.
	if expected>_prior:
		present=_prior
		if not shy and not in_flight:
			present+=1
	elif expected<_prior:
		# A time skip also lets the companions depart one by one.
		present=_prior if in_flight else _prior-1
	# A change in headcount starts a trip in _pose below. Even on that
	# first frame the air is occupied. Leave a breath after touching down.
	if present!=_prior or in_flight:
		_rest=maxf(_rest,.84)
	_prior=present
	if shy or _looks>=present or (_looks>=0 and not dances[_looks].moving()):
		_looks=-1
	if _listen>2.68 and present>0 and expected==present and _rest<=0. and not in_flight:
		var who:=_next%present
		if dances[who].invite():
			_looks=who
			_next=who+1
			_rest=15.7+.91*posmod(_day+_next*5,13)
			for i in present:
				if i!=who:dances[i].listen(.47+.42*posmod(i-who,3))
	# Only the first arrival requests a glance. The others can settle
	# in their own time without flicking attention between the leaves.
	if _looks<0 and not shy and present>0 and dances[0].phase==MOTION.Phase.ARRIVE and dances[0].age<.36:
		_looks=0
	_pose(dt,delta+Vector3.UP*1.17,present,stays,shy)


func _pose(dt:float,eyes:Vector3,here:int,friendly:bool,shy:bool) -> void:
	_accommodate(here)
	var wet:=dusk.wet if dusk.exposed else .0
	var show_drops:=wet>.0001
	for i in ROOTS.size():
		var motion:=dances[i]
		var leaf:=clovers[i]
		var body:=_stems[i].transform
		leaf.sway(_now+2.39*i,dusk.gust)
		if i<guests.size() and (i<here or motion.phase!=MOTION.Phase.HIDDEN):
			var bug:=guests[i]
			var hold:Transform3D=body*leaf.perch(YAW[i],SIZE)
			hold.basis=hold.basis.orthonormalized()
			motion.advance(dt,hold,i<here,eyes,friendly,dusk.sky,shy)
			var on:=motion.phase!=MOTION.Phase.HIDDEN
			if on!=bug.visible:bug.visible=on
			if on:
				var scale_factor:float=SIZE*ROOTS[i].z
				bug.transform=Transform3D(motion.pose.basis.scaled(Vector3.ONE*scale_factor),motion.pose.origin)
				bug.pose(_now,motion.gaze,motion.wing,motion.beat,motion.light,motion.greeting,motion.tucked)
				_glints[i]=body.affine_inverse()*(bug.transform*bug.emitter())
			else:
				_glints[i]=Vector3.INF
		# Keep the light and the insect in the same animation frame.
		# The western clover is nearest the shade of the twig.
		leaf.light_at(wet,_glints[i],motion.light,dusk.sky,dusk.rime*(1.-.115*i))
		if show_drops or _visible_water:
			var swell:=_now-_touch if i==_beaded else -1.
			beads[i].pose(_now,leaf.drops(),wet,dusk.sky,_glints[i],motion.light,swell)
	_visible_water=show_drops
