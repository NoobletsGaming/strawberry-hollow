extends "res://tests/sandboxed_test.gd"
## Exercise the same clock convention and animation model at different
## frame rates, long absences, rapid approaches, and moments of stillness.
const WATCH := preload("res://features/hollow/immersion/watch.gd")
const BIRD := preload("res://features/hollow/immersion/visitor.gd")
const CHORUS := preload("res://features/hollow/immersion/chorus.gd")
var failures := 0
var calls: Array[StringName] = []


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, detail: String) -> void:
	if ok:
		print("PASS: ",detail)
	else:
		failures+=1
		push_error("FAIL: "+detail)


func _phrases(id: StringName, choice: int, at: Vector3, pitch: float, db: float) -> void:
	calls.append(id)
	if not at.is_finite() or choice < 0 or choice>=3 or pitch>1.09 or db> -14.:
		_check(false,"A bad sound request")


func _calendar() -> void:
	var alone := false
	var morning := true
	var quiet := true
	var clipped := false
	for year_day in range(0,365*8,13):
		for who in 2:
			morning = morning and WATCH.visiting(year_day,7.,who)
		for minute in range(0,1440,7):
			var hour := float(minute)/60.
			var left := WATCH.visiting(year_day,hour,0)
			var right := WATCH.visiting(year_day,hour,1)
			alone = alone or left!=right
			if WATCH.insects(hour) and (left or right):
				quiet = false
			var breeze := WATCH.breeze(minute, year_day)
			if not is_finite(breeze) or breeze<0. or breeze>1.:
				clipped = true
	_check(morning and alone and quiet and not clipped,"Eight years of mornings, solo visits and quiet nights")
	_check(not WATCH.visiting(1,NAN,1) and not WATCH.insects(INF) and not WATCH.visiting(2,7.,5),"Ignore invalid observations")


func _motions(hz: int) -> void:
	var dt:=1./float(hz)
	var bird := BIRD.new()
	bird.setup(Vector3(19.,2.74,-28.),0)
	bird.wake(6,7.)
	var ok := true
	var arrivals := 0
	var startles := 0
	for cycle in 10:
		# Rest casually before coming up to the fence. A slow walk is welcome.
		for tick in hz*2:
			bird.advance(dt, bird.seat+Vector3(.05,-.54,-2.27),.61,true,false)
			ok = ok and bird.phase==BIRD.Phase.REST and bird.feet==bird.seat
		for tick in hz*3:
			var last := bird.feet
			var facing := bird.yaw
			bird.advance(dt,bird.seat+Vector3(.04,-.54,-2.27),3.8,true,false)
			if bird.phase==BIRD.Phase.BOW:
				ok = ok and absf(angle_difference(facing,bird.yaw))<3.4*dt
			if bird.rustle:
				startles+=1
			ok = ok and bird.feet.y>=bird.seat.y and bird.feet.is_finite() and last.distance_to(bird.feet)<dt*42.
		ok = ok and bird.phase==BIRD.Phase.AWAY
		# There is time to hear the wing beats fade. A long pause is safe.
		for tick in hz*12:
			bird.advance(dt,bird.seat+Vector3(.1,-.54,-2.38),0.,true,true)
			ok = ok and bird.phase==BIRD.Phase.AWAY
		for tick in hz*4:
			bird.advance(dt,bird.seat+Vector3(.1,-.54,-2.38),0.,true,false)
			if bird.rustle:
				arrivals+=1
			ok = ok and bird.feet.y>=bird.seat.y and bird.feet.is_finite()
		ok = ok and bird.phase==BIRD.Phase.REST and bird.feet==bird.seat
	_check(ok and arrivals==10 and startles==10, "Ten approaches, flights and returns at %d Hz"%hz)


func _duet() -> void:
	var duo: Array[BIRD] = []
	for i in 2:
		var bird := BIRD.new()
		bird.setup(CHORUS.SIDE+Vector3(2*i-1,.53,0),i)
		bird.wake(1,7.)
		duo.append(bird)
	var duet := CHORUS.new()
	duet.reset(1)
	duet.cue.connect(_phrases)
	var hear := CHORUS.SIDE + Vector3(0,0,-3.)
	for tick in 60*80:
		for bird in duo:
			bird.advance(1./60.,hear,0.,true,false)
		duet.advance(1./60.,duo,hear,true,7.,WATCH.breeze(tick/60.,1))
	var n := calls.count(&"wren")
	var answers := calls.count(&"answer")
	_check(n>=2 and n<=5 and answers>0 and answers<=n and &"cricket" not in calls,"Leave a breath between short exchanges %s"%[calls])
	calls.clear()
	for tick in 45*60:
		duet.advance(1./60.,duo,hear,false,7.,1.)
	_check(calls.is_empty(),"No deferred sound when the player wants quiet")
	for tick in 60*30:
		for bird in duo:
			bird.advance(1./60.,hear,0.,false,false)
		duet.advance(1./60.,duo,hear,true,21.,.31)
	_check(calls.count(&"cricket")>=2 and &"wren" not in calls and &"answer" not in calls,"Insects after dark")
	calls.clear()
	for tick in 1800:
		duet.advance(1./60.,duo,Vector3(35,2.2,-35.4),true,21.,.96)
	_check(calls.is_empty(),"No leaks into the Glen")


func _run() -> void:
	_calendar()
	for rate in [20,30,60,120]:
		_motions(rate)
	_duet()
	print("IMMERSION WATCH ",failures," failures")
	quit(1 if failures else 0)
