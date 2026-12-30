extends "res://tests/sandboxed_test.gd"
const TRIP:=preload("res://features/hollow/immersion/lantern/fireflight.gd")
var errors:=0
var checks:=0
var top:=.0
var turn:=.0
var flash:=.0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok:bool,label:String) -> void:
	checks+=1
	if ok:return
	errors+=1
	if errors<8:printerr(label)


func _cycle(year_day:int,side:int,fps:int,perch:Transform3D) -> void:
	var dance:=TRIP.new()
	var dt:=1./fps
	var observer:=Vector3(0.,1.2,-3.8)
	var answered:=false
	var flying:=false
	var previous:=Transform3D.IDENTITY
	var before:=.0
	var retracted:=false
	var touched:=false
	var maximum:=.0
	var peak:=.0
	dance.dawn(side,year_day,false)
	for i in 14*fps:
		var t:=i*dt
		var mark:=perch
		mark.origin.y+=.012*sin(2.*t)
		var here:=t<10.
		var shy:=t<1. or (t>5.7 and t<6.)
		if not flying and t>4.6:
			flying=dance.invite()
			_check(not dance.invite(),"No repeat invitation in flight")
		if not answered and t>3.2:
			dance.listen(.44)
			answered=true
		var shown:=dance.phase!=TRIP.Phase.HIDDEN
		dance.advance(dt,mark,here,observer,true,.0,shy)
		var light_step:=absf(dance.light-before)/dt
		flash=maxf(flash,light_step)
		_check(light_step<.541 and dance.light>=0. and dance.light<=1.,"Slow glow through arrival and departure")
		_check(dance.pose.is_finite() and absf(dance.pose.basis.determinant()-1.)<.0001,"Rigid flight frame")
		_check(dance.gaze.is_finite() and absf(dance.gaze.y)<=.51 and absf(dance.gaze.x)<=1.01,"A bounded glance")
		_check(dance.wing>=.0 and dance.wing<=1. and dance.tucked>=.0 and dance.tucked<=1. and \
				(dance.tucked<=.001 or dance.wing>.99),"Wings open before drawing in feet")
		if t<1.:_check(dance.phase==TRIP.Phase.HIDDEN,"Don't interrupt")
		if shown and dance.phase!=TRIP.Phase.HIDDEN:
			var speed:=dance.pose.origin.distance_to(previous.origin)/dt
			var angle:=dance.pose.basis.get_rotation_quaternion().angle_to(previous.basis.get_rotation_quaternion())/dt
			top=maxf(top,speed)
			turn=maxf(turn,angle)
			_check(speed<2.3 and angle<12.,"Unbroken return to the leaflet")
		if dance.phase==TRIP.Phase.REST:
			_check(mark.is_equal_approx(dance.pose) and dance.wing<.001,"Landed on the actual moving surface")
			touched=touched or flying
		if dance.phase==TRIP.Phase.CIRCLE:
			peak=maxf(peak,dance.pose.origin.y-mark.origin.y)
			retracted=retracted or dance.tucked>.99
		elif t<4.6:
			maximum=maxf(maximum,dance.greeting)
		before=dance.light
		previous=dance.pose
	_check(retracted and peak>.48 and peak<.83 and touched and maximum>.89,"Invitation, response, landing")
	_check(dance.visits==1 and dance.phase==TRIP.Phase.HIDDEN and dance.light==0.,"Leave before morning")
	var age:=dance.age
	dance.advance(NAN,perch,true,Vector3.INF,true,0.,false)
	_check(dance.age==age and dance.phase==TRIP.Phase.HIDDEN,"No bad tick")
	dance.dawn(side,year_day,true)
	dance.advance(.0,perch,true,Vector3.INF,false,.0,true)
	_check(dance.pose.is_equal_approx(perch) and dance.visits==0 and dance.phase==TRIP.Phase.REST,"Reopen at rest")


func _run() -> void:
	for i in 3:
		var turn_y:float=[-1.29,1.40,1.09][i]
		var perched:=Transform3D(Basis.from_euler(Vector3(.074,turn_y,-.023)),Vector3(.2,.52,-1.23))
		for fps:int in [16,30,60,120]:
			for day:int in [28,29,30,31,32]:
				_cycle(day,i,fps,perched)
	print("FIREFLY ",checks," checks. Peak speed ",top," radians/s ",turn," brightness/s ",flash," errors ",errors)
	quit(int(errors>0))
