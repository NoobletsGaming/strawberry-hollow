extends Node3D
## Rain on the bank belongs to the same day as the garden. Only an idle,
## already present pair can perform this. Ordinary flight always wins.
const RUFFLE := preload("res://features/hollow/immersion/shelter/ruffle.gd")
const DROP := preload("res://features/hollow/immersion/shelter/drop.gd")
const WREN := preload("res://features/hollow/immersion/wren/wren.gd")
const V := preload("res://features/hollow/immersion/visitor.gd")
const LIGHTS := preload("res://features/hollow/immersion/lantern/lights.gd")
const MARK := preload("res://features/hollow/immersion/rise.gd").MARK
const RELEASE := 2.29
const LENGTH := RELEASE + DROP.SPAN + DROP.ROLL + .12
var drop:=DROP.new()
var wing:=RUFFLE.new()
var which:=-1
var age:=.0
var trips:=0
var cover:=.0
var _rest:=.0
var _watch:=.0
var _first:=0
var _eyes:=Vector3.INF
var _launched:=false


func setup() -> void:
	name="UnderOneWing"
	position=MARK
	drop.name="OneBead"
	drop.stop()
	if not drop.get_parent():add_child(drop)


func rest() -> void:
	which=-1
	age=.0
	_watch=.0
	cover=.0
	_launched=false
	_eyes=Vector3.INF
	drop.stop()
	wing.release()
	_rest=maxf(_rest,2.25)


# The journal pauses the tree before it can forward another day frame.
# Hand the shoulder back here so a page turn cannot resume a stale cast.
func _notification(what:int) -> void:
	if what in [NOTIFICATION_PAUSED, NOTIFICATION_APPLICATION_PAUSED,
			NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		if which>=0 and is_instance_valid(drop):
			rest()


func wake(today:int) -> void:
	rest()
	trips=0
	_rest=1.32
	_first=posmod(today,2)


func glance(feet:Vector3) -> Vector3:
	if not _eyes.is_finite() or not feet.is_finite() or _eyes.distance_squared_to(feet)>32.:
		return Vector3.INF
	return _eyes


func _can(pair:Array[V],number:int) -> bool:
	var bird:=pair[number]
	return bird.phase==V.Phase.REST and not bird.carry and bird.age>.83 \
			and bird._peck_age>.44 and bird.peck<.001 and bird.song_age>1.06


func _try_start(pair:Array[V],room:bool,today:int) -> void:
	if _watch<1.3 or _rest>.0 or not room or not _can(pair,0) or not _can(pair,1):return
	which=posmod(trips+_first,2)
	trips+=1
	age=.0
	_launched=false
	_rest=29.17+1.16*posmod(today+trips*5,9)


func _attention(pair:Array[V]) -> void:
	# A short glance, renewed only while the moment lasts, lets both birds
	# turn back promptly if the child moves on or opens the book.
	if age<RELEASE+.45:
		var eye:=pair[which].seat.y+.76
		pair[which].notice(Vector3(MARK.x,eye,MARK.z-.7),.32)
	else:
		pair[which].notice(MARK+drop.point,.32)
	var other:=MARK+drop.point if _launched else pair[which].seat+Vector3.UP*.88
	pair[1-which].notice(other,.32)


func advance(dt:float,lights:LIGHTS,feet:Vector3,speed:float,quiet:bool,
		birds:Array[WREN],pair:Array[V],room:bool) -> void:
	_rest=maxf(.0,_rest-dt)
	var near:=feet.distance_squared_to(MARK)<32. and feet.distance_squared_to(MARK)>5.1
	if quiet or not near or not lights.dusk.exposed or speed>1.9 or lights.occupied():
		if which>=0:rest()
		_watch=.0
		return
	_watch=_watch+dt if speed<.42 and lights.dusk.rain>.36 and lights.dusk.wet>.43 else .0
	if which<0:
		_try_start(pair,room,lights._day)
		if which<0:return
	var parent:=birds[which]
	if not parent.visible or not _can(pair,which) or not _can(pair,1-which):
		rest()
		return
	_attention(pair)
	age+=dt
	cover=smoothstep(.0,1.1,age)*(1.-smoothstep(RELEASE+.17,RELEASE+.86,age))
	var twitch:=smoothstep(1.90,2.16,age)*(1.-smoothstep(2.37,2.65,age))
	var shake:=twitch*sin((age-RELEASE)*15.+.43)
	var local:=wing.pose(parent,1 if which==0 else -1,cover,shake)
	if not local.is_finite():
		rest()
		return
	var point:=parent.transform*local-MARK
	_eyes=parent.transform*(parent.grip()*Vector3(0,.09,.2)) if cover>.5 else Vector3.INF
	if not _launched:
		drop.on_tip(point,smoothstep(.74,1.84,age),lights.dusk.sky)
		if age>=RELEASE:
			_launched=true
			drop.cast_off()
	elif not drop.advance(dt,lights):
		rest()
