extends RefCounted
## The feet move with the leaf right up to takeoff. A small oval rises
## towards the walker and returns to the same leaflet. Only one invitation
## is in the air at a time. The other two can watch and answer with light.
enum Phase { HIDDEN, ARRIVE, REST, CIRCLE, LEAVE }
var phase := Phase.HIDDEN
var pose := Transform3D.IDENTITY
var greeting := .0
var light := .0
var wing := .0
var beat := .0
var tucked := .0
var gaze := Vector2.ZERO
var age := .0
var visits := 0
var _day := 0
var _index := 0
var _side := 1.
var _duration := 1.
var _shape := .0
var _sway := .0
var _wave := -1.
var _answer_in := -1.
var _phase_offset := .0
var _bearing := .0
var _height := .0


func dawn(number:int, today:int, already_here:bool) -> void:
	_day=today
	_index=number
	_side=1. if number!=2 else -1.
	visits=0
	age=.0
	_phase_offset=.53*number+.43*posmod(today*7,11)
	beat=_phase_offset
	_sway=_phase_offset
	_wave=-1.
	_answer_in=-1.
	phase=Phase.REST if already_here else Phase.HIDDEN
	light=.42 if already_here else .0
	greeting=.0
	tucked=.0
	wing=.0
	gaze=Vector2.ZERO


func moving() -> bool:
	return phase in [Phase.CIRCLE,Phase.ARRIVE,Phase.LEAVE]


func invite() -> bool:
	if phase!=Phase.REST or age<1.1:return false
	visits+=1
	age=.0
	phase=Phase.CIRCLE
	_shape=.25*posmod(_day+_index+visits,5)
	_duration=3.42+.93*_shape
	_height=.52+.22*_shape
	_answer_in=-1.
	_wave=.0
	return true


func listen(wait:float) -> void:
	if phase==Phase.REST and _wave<.0 and _answer_in<.0 and is_finite(wait):
		_answer_in=maxf(.0,wait)


func _follow(dt:float, at:Vector3, eyes:Vector3, friendly:bool) -> void:
	var goal := Vector2(.18*sin(_sway),.1*sin(_sway*.71))
	if friendly:
		var rel:=pose.basis.inverse()*(eyes-at)
		var span:=maxf(.02,Vector2(rel.x,rel.z).length())
		var turn:=clampf(atan2(-rel.x,-rel.z),-1.,1.)*smoothstep(-.95,-.12,-rel.z/span)
		goal=Vector2(turn,
				clampf(atan2(rel.y,span),-.50,.48))
	gaze=gaze.lerp(goal,1.-exp(-dt*4.8))


func _trip(mark:Transform3D, u:float) -> void:
	# Move the wings before leaving and do not begin to put the feet
	# away until clear of the waxy surface. Hold the claws out to land.
	var t:=smoothstep(.089,.91,u)
	var rise:=sin(PI*t)
	var x:=_side*(.22+.08*_shape)*sin(TAU*t)*rise
	var z:=-(.27+.16*_shape)*rise*rise
	var up:=rise*(_height+.056*sin(TAU*t*2.))
	var forward:=Vector3(x,up,z)
	var toward_path:=atan2(mark.basis.z.x,mark.basis.z.z)
	var yaw:=lerp_angle(toward_path,.09+.87*sin(TAU*t-.4),smoothstep(.0,.16,rise))
	var bank:=.24*rise*cos(TAU*t)
	var lean:=.18*rise*sin(TAU*t)
	var facing:=Basis.from_euler(Vector3(lean,yaw,bank))
	pose=Transform3D(mark.basis.slerp(facing,smoothstep(.0,.36,rise)),mark.origin+forward)
	wing=smoothstep(.0,.117,u)*(1.-smoothstep(.874,1.,u))
	tucked=smoothstep(.13,.225,u)*(1.-smoothstep(.74,.85,u))


func _between(mark:Transform3D, u:float) -> void:
	# Approach over the outer edge, clear of the other two hearts.
	var t:=smoothstep(.065,.95,u)
	var theta:=sin(PI*t)
	var side:=_side*(.06+.17*t)
	var path:=Vector3(side*t,.21*theta-.326*t*t,-.12*t-.33*theta)
	var heading:=Basis(Vector3.UP,_bearing)*Basis(Vector3.RIGHT,.2*theta)
	pose=Transform3D(mark.basis.slerp(heading,smoothstep(.0,.5,t)),mark.origin+path)
	wing=smoothstep(.0,.14,u)*(1.-smoothstep(.77,1.,u))
	tucked=smoothstep(.15,.29,u)*(1.-smoothstep(.64,.762,u))


func _set_trip(out:bool) -> void:
	age=.0
	phase=Phase.LEAVE if out else Phase.ARRIVE
	_bearing=-_side*1.2 if out else 2.48*_side
	_duration=1.68+.08*_index


func advance(dt:float, mark:Transform3D, here:bool, eyes:Vector3,
		friendly:bool, sky:float, shy:bool) -> void:
	if dt<.0 or not is_finite(dt) or not mark.is_finite():
		return
	age+=dt
	_sway+=dt*(1.73+.072*_index)
	beat=fposmod(beat+dt*TAU*(7.27+.62*sin(_sway)),TAU)
	if phase==Phase.HIDDEN and here and not shy:
		_set_trip(false)
	elif phase==Phase.REST and not here:
		_set_trip(true)
	if moving() and age>=_duration:
		phase=Phase.HIDDEN if phase==Phase.LEAVE else Phase.REST
		age=.0
	var u:=clampf(age/_duration,.0,1.)
	wing=.0
	tucked=.0
	pose=mark
	match phase:
		Phase.CIRCLE:_trip(mark,u)
		Phase.LEAVE:_between(mark,u)
		Phase.ARRIVE:_between(mark,1.-u)
		Phase.HIDDEN:
			light=.0
			greeting=.0
			_wave=-1.
			_answer_in=-1.
			return
	_follow(dt,pose.origin,eyes,friendly and not shy and eyes.is_finite())
	if shy or phase==Phase.LEAVE:
		_wave=-1.
		_answer_in=-1.
	if _answer_in>=.0:
		_answer_in-=dt
		if _answer_in<=.0:
			_answer_in=-1.
			_wave=.0
	var salute:=.0
	if _wave>=.0:
		_wave+=dt
		salute=smoothstep(.0,.82,_wave)*(1.-smoothstep(.95,2.43,_wave))
		if _wave>=2.43:_wave=-1.
	greeting=move_toward(greeting,salute,dt*1.53)
	var hum:=.52+.13*sin(_sway*.9)+.07*cos(_sway*.46+.04*_index)
	var goal:=clampf((hum+.26*greeting+.12*wing)*(1.-.53*sky),.11,.99)
	if shy:goal*=.69
	if phase==Phase.ARRIVE:goal*=smoothstep(.0,.66,u)
	if phase==Phase.LEAVE:
		# Leave enough time to dim even at the brightest point in a reply.
		goal=minf(goal*(1.-smoothstep(.16,.85,u)),.53*maxf(.0,_duration-age))
	light=move_toward(light,goal,dt*.54)
