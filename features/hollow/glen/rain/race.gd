extends RefCounted
## A real little race under the root and a wider turning circle in the
## pool. Path time is the shared clock. Bobbing never changes the course.
const R := preload("res://features/hollow/glen/rain/runnels.gd")
const L := preload("res://features/hollow/glen/rain/landings.gd")
const W := preload("res://features/hollow/glen/rain/book.gd")
const START := .31
const ARCH := .74
const RUN := .32
const SWING := .48
const FACE := .74
const HITCH := .81
const DOCK := .98
const TINT := ["","bilberry","marigold","lilac"]

static func sign_for(side: int) -> int:
	return side*2-1

static func _axis(lane: int, level: float, phase: float) -> Vector3:
	# Turn the bow around the inner half of the pool, well clear of the
	# pegs and the beach. The return is toward the head of the stream.
	var z := R.pool_landing(lane,level)
	var end := L.boat_turn(lane,level)
	if phase <= RUN:
		var t := clampf(phase/RUN,0.0,1.0)
		t *= .64+.36*(2.0-t)
		var p := R.channel_surface(lane,lerpf(START,1.0,t),level)
		p.y += .012*smoothstep(.87,1.0,t)
		return p
	if phase <= SWING:
		var a := R.channel_surface(lane,1.0,level)+Vector3.UP*.012
		var b := Vector3(a.x,z.y,a.z-.56)
		var c := Vector3(end.x-.035*lane,z.y,-6.19)
		return a.bezier_interpolate(b,c,end,(phase-RUN)/(SWING-RUN))
	if phase <= FACE:
		var t := smoothstep(SWING,FACE,phase)
		return end+Vector3(-.111*lane*sin(PI*t),0,.022*(1-cos(PI*t)))
	var t := smoothstep(FACE,DOCK,phase)
	return end.lerp(Vector3(lane*1.096,z.y,-5.89),t)+Vector3(0,0,.044*(1.0-t))

static func frame(side: int, level: float, tick: float, time := .0) -> Transform3D:
	var t := clampf(tick,0.0,1.0)
	var lane := sign_for(side)
	var p := _axis(lane,level,t)
	var axis := _axis(lane,level,minf(t+.002,SWING))-_axis(lane,level,maxf(t-.002,0.0))
	var tide := smoothstep(SWING-.06,SWING,t)
	var face := Vector3(0.0,0.0,-1.0)
	if axis.length_squared()>.00000001 and t<SWING:
		face = axis.normalized().slerp(Vector3.FORWARD,tide)
	var yaw := clampf(atan2(-face.x,-face.z),-.73,.73)
	yaw += lane*PI*smoothstep(SWING,FACE,t)
	yaw += .013*sin(time*2.17+t*5.0)
	var bank := .062*sin(PI*smoothstep(SWING,FACE,t))*lane
	var pitch := asin(clampf(face.y,-.44,.33))+.022*sin(time*3.05)
	var roll := bank+.028*sin(time*3.42+.81)
	var orient := Basis(Vector3.UP,PI+yaw)*Basis(Vector3.RIGHT,-pitch)*Basis(Vector3.BACK,roll)
	p.y += .011+.002*sin(time*4.86)
	return Transform3D(orient,p)

var yard: Node3D
var phase := .0
var lane := -1
var latch := false
var _on_board := false
var _shadow := false
var _return := .0
var gust := 0.0
var lap := 0

func setup(host: Node3D) -> void:
	yard = host

func minute(d: Dictionary) -> float:
	return clampf(yard.glen.day._clock.world_minutes,float(d.minute),d.minute+.999999)

func home() -> void:
	if not _on_board:
		return
	_on_board = false
	var passenger := yard.frog as Node3D
	passenger.transform = Transform3D(Basis(Vector3.UP,-.96),yard.CUP)
	passenger.cup_pose(Transform3D.IDENTITY)
	passenger.ride_pose(Transform3D.IDENTITY,0.0)
	passenger.inspect(Transform3D.IDENTITY,0.0)
	passenger.setup()

func stop() -> void:
	if _shadow:
		yard.rill.boat_shadow()
		_shadow = false
	yard.beetles.finish()
	yard.boat.hide()
	latch = false
	gust = 0.0
	_return = .0
	lap = 0
	home()

func gust_at_bow() -> void:
	if phase<.46 and gust<.12:
		gust = 1.0
		lap += 1

func advance(d: Dictionary,delta: float,eyes: Vector3) -> void:
	var r: Dictionary = d.rain
	if r.cast < 0:
		if latch:
			stop()
		return
	latch = true
	gust = maxf(.0,gust-delta*1.69)
	var stamp: Array = r.mark
	phase = W.phase(d,minute(d))
	lane = sign_for(int(stamp[0]))
	var level := W.level(r,stamp[0])
	# A launch sends a fresh trickle down just that lane. The little
	# boat regains the pool surface as the last of the water passes.
	var flow := 1.0-smoothstep(.35,.45,phase)
	if flow>.0:
		yard.rill.present(-float(r.turn)*.5*R.MAX_ANGLE,flow if lane < 0 else .0,
			flow if lane>0 else .0,W.level(r,0),W.level(r,1))
		yard.rill.travel(.0,true)
		yard.rill.trickle_only()
	_return = smoothstep(.52,.71,phase)
	# When it's abreast of the arch, the bow responds to a puff of air.
	# This rocks the fold, never changes the time needed to finish.
	var boat := yard.boat as Node3D
	boat.show()
	boat.transform = frame(int(stamp[0]),level,phase,yard.elapsed)
	var wind := sin(gust*PI)*gust
	boat.rotate_object_local(Vector3.BACK,float(lane)*.135*wind)
	boat.rotate_object_local(Vector3.RIGHT,-.045*wind)
	boat.fold(1.0,stamp[1],int(stamp[2]),stamp[3],_return)
	yard.rill.boat_shadow(boat.transform)
	_shadow = true
	if phase < .48:
		yard.beetles.hide()
		if phase>.31:
			yard.rill.ripple(int(stamp[0]),R.pool_landing(lane,level),(phase-.31)*6.0)
		return
	_special(level,eyes)

func _special(level: float,eyes: Vector3) -> void:
	var boat := yard.boat as Node3D
	var passenger := yard.frog as Node3D
	var water := R.water_mark(lane,level)
	var up := smoothstep(.595,.733,phase)
	if not _on_board:
		_on_board = true
		passenger.transform = Transform3D.IDENTITY
		passenger.inspect(Transform3D.IDENTITY,.0)
		passenger.setup(dive_point(lane,level),swim_end(lane,level))
	passenger.visible = up>.001
	var chair: Transform3D = boat.transform*boat.seat_pose()
	var far := Vector3(.82*lane,water.y-.29,water.z-.08)
	chair.origin = far.lerp(chair.origin,up)
	chair.origin.y += .28*4.0*up*(1.0-up)
	passenger.ride_pose(chair)
	var bath := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*.25),Vector3(0,.025,-.205))
	bath.origin.y -= .19*(1.0-up)
	passenger.cup_pose(boat.transform*bath,up>.4)
	passenger.pose(yard.elapsed,.0,.0,.0,-1.0,eyes)
	friends(level,eyes,true,0.0)
	if up>.0 and up<1.0:
		yard.rill.ripple(0 if lane<0 else 1,boat.position,up*.51)

func friends(level: float,eyes: Vector3,tow: bool,apart: float) -> void:
	var boat := yard.boat as Node3D
	var crew := yard.beetles as Node3D
	crew.show()
	var cords := []
	for at: Vector3 in boat.bow_moorings():
		# On releasing the tow the pair paddle to the outer side. Leave
		# space for the passenger's kick through the middle of the pool.
		var drift := .205*float(lane)*smoothstep(.12,1.,apart)
		cords.append(boat.to_global(at+Vector3(drift,0.0,-.048*apart)))
	var emerge := smoothstep(.57,.69,phase)
	var water := R.water_mark(lane,level)
	var at_surface := yard.to_global(water).y
	var look := yard.to_global(eyes)
	var push := 1.0-smoothstep(.84,1.0,phase)
	crew.pose(yard.elapsed,boat.global_transform,cords,.27+push*.71,.18+push*.76,
		look,tow and phase>=.686,apart,at_surface-.205*(1.0-emerge))

static func dive_point(sign_lane: int,level: float) -> Vector3:
	# Land ahead of the bow. The earlier mark lay beside the hull, but the
	# trailing hind feet reached back through the folded side on descent.
	return R.water_mark(sign_lane,level)+Vector3(-.27*sign_lane,0,.40)

static func swim_end(sign_lane: int,level: float) -> Vector3:
	return R.water_mark(sign_lane,level)+Vector3(-.12*sign_lane,0,.83)

## A single shared pose before and after the moment of contact. A cancelled
## greeting can always be tried again until the splash is actually heard.
func greeting(stamp: Array,level: float,age: float,look: Vector3) -> float:
	var t := maxf(age,0.0)
	var side: int = stamp[0]
	lane = sign_for(side)
	phase = 1.0
	latch = true
	var boat := yard.boat as Node3D
	var passenger := yard.frog as Node3D
	boat.show()
	boat.transform = frame(side,level,1.0,yard.elapsed)
	boat.fold(1.0,stamp[1],int(stamp[2]),stamp[3],1.0)
	yard.rill.boat_shadow(boat.transform)
	_shadow = true
	_special(level,look)
	var perch: Vector3 = yard.landings.frog_stump(lane)
	var step := smoothstep(.21,.74,t)
	var sniff := smoothstep(.84,1.23,t)*(1.0-smoothstep(1.5,1.8,t))
	var perch_orientation := Basis(Vector3.UP,-1.81*float(lane))*Basis(Vector3.RIGHT,sniff*.29)
	perch += Vector3(-lane*.026,-.022,.016)*sniff
	passenger.inspect(Transform3D(perch_orientation,perch),step)
	var leap := clampf((t-1.89)/.59,0.0,1.0)
	var age_here := t-2.48
	var dive := dive_point(lane,level)
	var swim := smoothstep(.17,1.51,age_here)
	var splash := age_here if age_here>=.0 and age_here<1.0 else -1.0
	passenger.pose(yard.elapsed,smoothstep(1.61,2.025,t),leap,swim,splash,
		look.lerp(dive,sniff))
	friends(level,passenger.head(),t<.20,smoothstep(.13,.82,t))
	yard.rill.ripple(side,dive,age_here if age_here<=1.27 else -1.0)
	return age_here
