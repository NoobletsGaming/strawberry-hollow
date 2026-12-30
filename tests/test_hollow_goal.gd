extends "res://tests/sandboxed_test.gd"
## Exercise both directions and distinguish the white line from the poles
## and the sides. Drive the normal rolling model at several step lengths.
const PLAY := preload("res://features/hollow/park/kickabout.gd")
const BALL := preload("res://features/act_opening/ball_motion.gd")
var faults := 0
var checks := 0
var play:=PLAY.new()
var ball:=BALL.new()

func _initialize()->void:
	call_deferred("_run")

func _ok(yes:bool, why:String)->void:
	checks+=1
	if not yes:
		faults+=1
		push_error("GOAL "+why)

func _prepare_kick(p:Vector3,d:Vector3)->void:
	play.reset()
	ball.reset(p)
	ball.kick(d,6.6)

func _wait(dt:float,seconds:float)->void:
	for i in ceili(seconds/dt):
		play.advance(ball,dt,Vector3(42,0,5),Vector3.ZERO,.14,.14)

func _run()->void:
	for dt:float in [1./24.,1./30.,1./60.,1./144.]:
		for end in 2:
			var dir:=Vector3.RIGHT if end==1 else Vector3.LEFT
			var line:=Vector3(PLAY.LINE[end],0,-17.)
			_prepare_kick(line-dir*2.1,dir)
			# Check an exact placement. At 24 Hz an update can carry the
			# whole ball through the line before a timed assertion runs.
			var before:=line-dir*.03
			ball.position=line+dir*(BALL.RADIUS-.003)
			play.resolve(ball,before)
			_ok(play.goals==0,"No point on the chalk")
			_prepare_kick(line-dir*2.1,dir)
			_wait(dt,1.1)
			_ok(play.goals==1 and play.last_end==end,"One clean goal")
			_ok(ball.velocity.dot(dir)<0. and play.shake[end]>.05,"Mesh bows and returns the ball")
			var state:=play.page(ball)
			var doc:Dictionary=JSON.parse_string(JSON.stringify(state))
			_ok(PLAY.valid(doc),"Recover a real page")
			var old:=ball.position
			var spin:=ball.orientation
			play.restore(ball,doc)
			_wait(dt,.5)
			_ok(ball.velocity==Vector3.ZERO and ball.position.distance_to(old)<.001 and
				ball.orientation.is_equal_approx(spin) and play.goals==1,"Pattern stays in place without awarding another goal")
			doc.field[3]=NAN
			_ok(not PLAY.valid(doc),"No invalid rotation")
			_prepare_kick(line-dir*2.2+Vector3.BACK*3.,dir)
			_wait(dt,.72)
			_ok(play.goals==0 and ball.velocity.dot(dir)<0.,"Upright rebounds")
			_prepare_kick(line+dir*.90+Vector3.BACK*4.5,Vector3.FORWARD)
			_wait(dt,.79)
			_ok(play.goals==0 and ball.position.z>PLAY.HI and ball.velocity.z>0.,"Side net holds")
			_prepare_kick(line+dir*3.,-dir)
			_wait(dt,.92)
			_ok(play.goals==0 and ball.velocity.dot(dir)>0.,"A shot at the back stays outside")
	_prepare_kick(Vector3(63.,0.,PLAY.PRACTICE.z),Vector3.RIGHT)
	_wait(.02,.87)
	_ok(play.spare.position.x>PLAY.PRACTICE.x+.3 and play.spare.velocity.x>ball.velocity.x,"A pass can nudge the other ball")
	_prepare_kick(Vector3(30.,0.,2.),Vector3.BACK)
	_wait(.04,.56)
	_ok(ball.position.z<3. and ball.velocity.z<0.,"Blocked by a post and rail")
	_prepare_kick(Vector3(42.,0.,2.),Vector3.BACK)
	_wait(.04,.56)
	_ok(ball.position.z>3. and ball.velocity.z>0.,"Clear through the gate")
	print("HOLLOW GOALS ",checks," faults ",faults)
	quit(1 if faults else 0)
