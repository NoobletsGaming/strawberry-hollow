extends RefCounted
## Watch long enough on a quiet spring morning and a neighbour may go
## about its own business. Leave, talk, save or move at any point.
const WREN := preload("res://features/hollow/immersion/wren/wren.gd")
const V := preload("res://features/hollow/immersion/visitor.gd")
const CUP := preload("res://features/hollow/immersion/nesting/lining.gd")
const MARK := preload("res://features/hollow/immersion/rise.gd").MARK
enum Phase { OFF, WAITING, RETURN, DROPPING, LINED }
var phase := Phase.OFF
var view_time := 0.
var throws := 0
var _after := 0.
var _release := Vector3.ZERO
var _axis := Vector3.RIGHT
var _let_go := false
var _aim := 0.
var _wait := 0.
var _bow := 0.
var _turn := 0.
var _lift := 0.
var _ready := false


func wake(cup:CUP, day:int, active:bool) -> void:
	phase=Phase.WAITING if active else Phase.OFF
	_wait=11.36+posmod(day*37,7)*1.03
	_let_go=false
	_after=0.
	_bow=0.
	_turn=0.
	_lift=0.
	view_time=0.
	throws=0
	_ready=false
	cup.carry(Vector3.ZERO,Vector3.RIGHT,0.)


func advance(dt:float, at:Vector3, speed:float, quiet:bool, hour:float, pair:Array[V], cup:CUP) -> void:
	if phase==Phase.OFF:return
	var bird:=pair[1]
	var calm := not quiet and at.distance_to(MARK)<6.2 and hour>=6.4 and hour<10.16
	_ready=calm and speed<.43
	if phase==Phase.WAITING:
		# Either a routine visit or a bird returning after being startled.
		# Repeated approaches never make the cup fill any faster.
		if bird.phase==V.Phase.DESCEND and _ready and bird.age<.27:
			phase=Phase.RETURN
			bird.carry=true
			var to_cup:=cup.target()-(bird.seat-MARK)
			_aim=atan2(-to_cup.x,-to_cup.z)
		elif bird.phase==V.Phase.REST:
			if not _ready:view_time=maxf(0.,view_time-2.6*dt)
			if _ready and bird.can_sing() and pair[0].song_age>1.6:
				view_time+=dt
				if view_time>_wait and bird.age>5.:
					view_time=0.
					bird.depart()
		return
	if phase==Phase.RETURN:
		if bird.phase==V.Phase.REST and (not calm or speed>1.2):
			bird.depart()
		if bird.phase in [V.Phase.BOW,V.Phase.RISE,V.Phase.AWAY]:
			if bird.phase==V.Phase.AWAY:
				bird.carry=false
				cup.carry(Vector3.ZERO,Vector3.RIGHT,0.)
				phase=Phase.WAITING
				view_time=0.
			_turn=move_toward(_turn,0.,dt*3.8)
			_bow=move_toward(_bow,0.,dt*4.6)
			_lift=0.
		elif bird.phase==V.Phase.DESCEND:
			# Land facing the cup. The spring back onto the same feet is
			# the only time the bird shifts its weight on the branch.
			_turn=smoothstep(V.DROP-.46,V.DROP,bird.age)
		elif bird.phase==V.Phase.REST:
			_turn=1.
			_bow=smoothstep(.21,.63,bird.age)
			_let_go=bird.age>=.63
	elif phase==Phase.DROPPING or (phase==Phase.LINED and bird.carry):
		_after+=dt
		_bow=1.-smoothstep(.084,.48,_after)
		var step:=smoothstep(.53,.84,_after)
		_turn=1.-step
		_lift=.052*sin(step*PI)
		if _after>=.86:
			bird.carry=false
			bird._peck_wait=1.24
			bird.song_age=1.28


func pose(bird:WREN, visit:V) -> void:
	if not visit.carry:return
	var angle:=lerp_angle(visit.yaw,_aim,_turn)
	bird.rotation=Vector3(visit.lean,angle,visit.bank)
	bird.position=visit.feet+Vector3.UP*_lift
	var hold:=.08 if phase==Phase.RETURN else 0.
	bird.pose(visit.elapsed,0.,-.07,_bow*.85,maxf(visit.flight,3.5*_lift),visit.flap,hold,visit.blink,visit.crouch)


func present(bird:WREN, cup:CUP) -> bool:
	if phase==Phase.RETURN and bird.visible:
		var contact:=bird.transform*bird.grip()
		_axis=contact.basis.x
		_release=contact.origin-MARK
		cup.carry(_release,_axis,1.)
		if _let_go:
			phase=Phase.DROPPING
			_let_go=false
			_after=0.
		return false
	if phase!=Phase.DROPPING:return false
	# The bill reaches over the rim. The loose ends lag as the middle drops.
	var t:=clampf(_after/.241,0.,1.)
	var point:=_release.lerp(cup.target(),t)
	point.y+=.067*sin(PI*t)
	cup.carry(point,_axis.rotated(Vector3.UP,.58*t),1.)
	if t<1.:return false
	throws+=1
	phase=Phase.LINED
	return true
