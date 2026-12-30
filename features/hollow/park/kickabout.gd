extends RefCounted
## Two loose footballs. One by the gate for passers-by, the other beside
## the right goal. The same toe contact, grass and front gate apply to both.
signal hit(kind:StringName, point:Vector3, speed:float)
const BALL := preload("res://features/act_opening/ball_motion.gd")
const R := BALL.RADIUS
const PITCH := Rect2(11.,-34.,62.,40.)
const PRACTICE := Vector3(65.84,0.,1.98)
const POST := R+.077
const STOP := 1.59
const LO := -20.
const HI := -14.
const LINE := [16.,68.]
var spare := BALL.new()
var goals := 0
var last_end := -1
var shake := [0.,0.]
var _counted := [-1,-1]

func _init() -> void:
	reset()

func reset() -> void:
	spare.reset(PRACTICE)
	goals=0
	last_end=-1
	shake=[0.,0.]
	_counted=[-1,-1]

func _touch(end:int,speed:float,point:Vector3) -> void:
	if shake[end]<.024:
		hit.emit(&"cord",point,speed)
	shake[end]=maxf(shake[end],clampf(speed*.034,.036,.21))

# Work in metres from the white line, positive towards the back net.
# Substeps are at most 1/60 s. At 7 m/s this is under a ball radius.
func resolve(ball: BALL, before:Vector3, index:=0) -> void:
	if ball.position.z<LO-POST or ball.position.z>HI+POST:return
	for end in 2:
		var way:=1. if end==1 else -1.
		var x:float=LINE[end]
		var depth:float=(ball.position.x-x)*way
		if depth < -POST or depth>STOP+POST:continue
		var old:float=(before.x-x)*way
		var z:=ball.position.z
		for side:float in [LO,HI]:
			var upright:=Vector3(x,0.,side)
			var offset:=ball.position-upright
			if offset.length_squared()<POST*POST:
				var normal:=offset.normalized()
				if normal.is_zero_approx():normal=Vector3(-way,0.,0.)
				ball.position=upright+normal*POST
				var incoming:=ball.velocity.dot(normal)
				if incoming<0.:
					hit.emit(&"post",upright,-incoming)
					ball.velocity-=normal*incoming*1.71
				return
		if depth<=0.:return
		if depth<STOP+R:
			for side:float in [LO,HI]:
				var outward:=1. if before.z>side else -1.
				var toward:float=-ball.velocity.z*outward
				if (z-side)*outward<R and toward>0. and absf(z-side)<R+.13:
					ball.position.z=side+outward*R
					ball.velocity.z=outward*toward*.32
					ball.velocity.x*=.81
					_touch(end,toward,ball.position)
					return
		if z<LO+R or z>HI-R:return
		# The entire ball has to cross from inside the field. A graze
		# against a post, walking into the mesh or loading here earns nothing.
		if old<R and depth>=R and way*ball.velocity.x>0. \
				and ball.kick_count>0 and _counted[index]!=ball.kick_count:
			_counted[index]=ball.kick_count
			goals+=1
			last_end=end
		var face:float=1. if old>=STOP else -1.
		var approach:float=-face*way*ball.velocity.x
		if (depth-STOP)*face<R and approach>0.:
			ball.position.x=x+way*(STOP+face*R)
			ball.velocity.x=way*face*approach*.44
			ball.velocity.z*=.80
			_touch(end,approach,ball.position)

func advance(first:BALL,dt:float,feet:Vector3,move:Vector3,y:float,other_y:float) -> void:
	var left:=dt
	while left>.000001:
		var step:=minf(left,1./60.)
		left-=step
		var a:=first.position
		var b:=spare.position
		var gate_count:=first.kick_count
		var field_count:=spare.kick_count
		first.advance(step,feet,move,PITCH,y)
		spare.advance(step,feet,move,PITCH,other_y)
		if first.kick_count>gate_count:
			hit.emit(&"kick",first.position,first.velocity.length())
		if spare.kick_count>field_count:
			hit.emit(&"kick",spare.position,spare.velocity.length())
		var apart:=spare.position-first.position
		if apart.length_squared()<4.*R*R:
			var normal:=apart.normalized() if not apart.is_zero_approx() else Vector3.RIGHT
			var correction:=normal*(R-.5*apart.length())
			first.position-=correction
			spare.position+=correction
			var meet:float=(first.velocity-spare.velocity).dot(normal)
			if meet>0.:
				first.velocity-=normal*meet*.86
				spare.velocity+=normal*meet*.86
		first.resolve_front_rail(a,42.,3.,1.45)
		spare.resolve_front_rail(b,42.,3.,1.45)
		resolve(first,a)
		resolve(spare,b,1)

# Store the resting spot and the pattern facing the camera. Never apply a
# kick on load, even if an old save was taken while the football was moving.
static func _spot(ball:BALL) -> Array:
	var q:=ball.orientation.get_rotation_quaternion()
	return [ball.position.x,ball.position.z,q.x,q.y,q.z,q.w,ball.kick_count]

func page(first:BALL) -> Dictionary:
	return {"gate":_spot(first),"field":_spot(spare),"goals":goals,"end":last_end}

static func _count(value:Variant) -> bool:
	return (value is float or value is int) and is_finite(value) and value>=0 and value<=1.e7 and int(value)==value

static func valid(data:Variant) -> bool:
	if not data is Dictionary or not _count(data.get("goals")):
		return false
	# JSON numbers arrive as floats, including the untouched -1 sentinel.
	var side:Variant=data.get("end")
	if not (side is int or side is float) or not (side==-1 or side==0 or side==1):
		return false
	if (data.goals==0)!=(data.end==-1):return false
	var total:=0
	for id in ["gate","field"]:
		var row:Variant=data.get(id)
		if not row is Array or row.size()!=7 or not _count(row[6]):return false
		for n in 6:
			if not (row[n] is float or row[n] is int) or not is_finite(row[n]):return false
		if not PITCH.has_point(Vector2(row[0],row[1])):return false
		if absf(Quaternion(row[2],row[3],row[4],row[5]).length_squared()-1.)>.002:return false
		total+=int(row[6])
	return data.goals<=total

func restore(first:BALL,data:Dictionary) -> void:
	if not valid(data):return
	reset()
	goals=int(data.goals)
	last_end=int(data.end)
	for i in 2:
		var ball:BALL=first if i==0 else spare
		var row:Array=data.gate if i==0 else data.field
		ball.reset(Vector3(row[0],0.,row[1]))
		ball.orientation=Basis(Quaternion(row[2],row[3],row[4],row[5]).normalized())
		ball.kick_count=int(row[6])
		_counted[i]=ball.kick_count
