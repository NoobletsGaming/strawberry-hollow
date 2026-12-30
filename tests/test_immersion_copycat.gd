extends "res://tests/sandboxed_test.gd"
## Simulate a range of fingers, frame rates and ordinary song times.
const LIFE := preload("res://features/hollow/immersion/immersion.gd")

class Visit:
	extends RefCounted
	var caption := false
	var talking := false
	func busy() -> bool:
		return talking


class Morning:
	extends RefCounted
	var briar_nest: RefCounted


const MOMENT := preload("res://features/hollow/immersion/verge/copycat.gd")
const VISITOR := preload("res://features/hollow/immersion/visitor.gd")
const VOICES := preload("res://features/hollow/immersion/chorus.gd")
const AT := VOICES.SIDE + Vector3(-.20,-.015,-3.28)
var birds: Array[VISITOR] = []
var moment := MOMENT.new()
var chorus := VOICES.new()
var failures := 0
var checks := 0
var replies := 0
var touches := 0
var hops := 0
var direction := .0
var last := AT
var speed := .0
var interval := 1./30.
var prefer_other := false
var volunteer := -1


func _initialize() -> void:
	call_deferred("_run")


func _expect(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures<6:push_error(what)


func _cue(kind: StringName, variant: int, point: Vector3, pitch: float, _db: float) -> void:
	if kind==&"hop":touches+=1
	if kind==&"answer" and moment.phase==MOMENT.Phase.HOP:
		replies += 1
		_expect(chorus.speaking_bird()==birds[moment.which] and variant in [0,1,2]
				and pitch>.8 and pitch<1.08 and point.is_finite(),"Ordinary voice and owner")


func _reset(day: int, natural: bool=false) -> void:
	hops = 0
	replies = 0
	touches = 0
	last = AT
	speed = .0
	direction = .0
	moment.reset()
	chorus.reset(day)
	if not natural:chorus._song_wait = 27.
	for bird in birds:
		bird.wake(day,7.6)


func _frame(at: Vector3, allowed: bool=true, reserved: bool=false) -> void:
	speed = lerpf(speed,at.distance_to(last)/interval,1.-exp(-interval*14.))
	last = at
	for bird in birds:
		bird.advance(interval,at,speed,true,not allowed)
	chorus.advance(interval,birds,at,allowed,7.6,.1)
	var before := moment.phase
	moment.advance(interval,at,speed,allowed,not reserved,birds,chorus,prefer_other)
	if moment.phase==MOMENT.Phase.HOP and before!=moment.phase:
		hops += 1
		direction = moment.direction
		volunteer = moment.which


func _hold(at: Vector3, length: float, jitter: float=.0) -> void:
	for i in ceili(length/interval):
		_frame(at+Vector3(jitter*sin(i*.143),.0,jitter*.46*cos(.17*i)))


func _step(to: Vector3, seconds: float=.43) -> void:
	var start := last
	var n := ceili(seconds/interval)
	for j in n:_frame(start.lerp(to,float(j+1)/n))


# A real return can take place on the same morning. Keep the birds,
# their idle poses and the two-way clock alive between gestures. Pan the
# view during the hop, including immediately before both contacts.
func _repeat_same_morning() -> void:
	interval = 1./30.
	_reset(8)
	var at := AT
	for attempt in 10:
		var side := 1. if attempt%2==0 else -1.
		prefer_other = attempt%4<2
		var expected := 0 if at.x<VOICES.SIDE.x else 1
		if prefer_other:
			expected = 1-expected
		chorus._song_wait = 12.
		_hold(at,1.42,.011)
		at += Vector3.RIGHT*.53*side
		_step(at,.42)
		for frame in 128:
			_frame(at)
			if moment.phase==MOMENT.Phase.HOP:
				prefer_other=not prefer_other
				_expect(moment.which==expected, "View changes never swap the bird mid-hop")
		_expect(volunteer==expected and replies==attempt+1 and touches==2*replies,
				"One pair of contacts and one answer for return %d"%attempt)
		_hold(at,22.8,.008)
		_expect(hops==attempt+1 and replies==hops,"No automatic repeats while waiting")
	prefer_other = false


func _run() -> void:
	var left:=VOICES.SIDE+Vector3(-1.04,.45,-.049)
	var right:=VOICES.SIDE+Vector3(1.04,.68,.049)
	var at_mark:=Vector3(20.31116,2.201,-31.339)
	var lens:=Vector3(20.49243,3.41742,-33.60229)
	_expect(LIFE.SIGHT.clearer(lens,at_mark,right,left),"Clear of the goggles on the first recorded step")
	var offset:=Vector3.LEFT*1.05591
	_expect(not LIFE.SIGHT.clearer(lens+offset,at_mark+offset,right,left),"Keep the first bird if she is now in the open")
	_expect(not LIFE.SIGHT.clearer(Vector3.INF,at_mark,right,left),"No choice based on a missing camera")
	var host:=Morning.new()
	var visit:=Visit.new()
	_expect(not LIFE.waiting_at_nest(RefCounted.new()) and not LIFE.waiting_at_nest(host),"Earlier morning and empty optional slot")
	host.briar_nest=visit
	visit.talking=true
	_expect(not visit.caption and LIFE.waiting_at_nest(host),"Briar still has priority between captions")
	visit.talking=false
	_expect(not LIFE.waiting_at_nest(host),"Released immediately when conversation ends")
	for i in 2:
		var bird := VISITOR.new()
		bird.setup(VOICES.SIDE + Vector3(-1.04 if i==0 else 1.04,.45+.23*i,.0),i)
		birds.append(bird)
	chorus.cue.connect(_cue)
	for fps in [12,20,30,45,60,90]:
		interval = 1./float(fps)
		for side: float in [-1.,1.]:
			_reset(fps)
			var to := AT + Vector3(side*.45,0.,.085)
			_hold(AT,1.16,.016)
			_step(to)
			_hold(to,4.1,.019 if fps<60 else .011)
			_expect(hops==1 and direction==side and replies==1 and touches==2, "One response, same side, %d fps"%fps)
			_step(AT)
			_hold(AT,2.47)
			_expect(hops==1 and replies==1, "Room to breathe before a repeat")
	interval = 1./30.
	for d in [Vector3(.116,0.,.09),Vector3(.33,0.,.46),Vector3(1.87,0.,.0),Vector3.ZERO]:
		_reset(5)
		_hold(AT,1.26)
		_step(AT+d)
		_hold(AT+d,4.5)
		_expect(hops==0 and replies==0,"No accidental greeting %s"%d)
	for interruption in 5:
		_reset(2)
		_hold(AT,1.1)
		var end := AT+Vector3.RIGHT*.48
		_step(end)
		for frame in 75:
			if hops>0:break
			_frame(end)
		_expect(hops==1,"A gesture is active at interruption")
		match interruption:
			0:_frame(end,false)
			1:_frame(end,true,true)
			2:
				birds[0].depart()
				_frame(end)
			3:_step(end+Vector3.RIGHT*.66)
			4:moment.hush()
		_hold(last,4.)
		_expect(replies==0 and hops==1,"No sound or restart after interruption %d"%interruption)
	_reset(1)
	_step(AT+Vector3.LEFT*.62)
	_hold(last,6.)
	_expect(hops==0,"Walking through without the first pause")
	# At the first permitted instant, both landings and the answer must
	# still fit before the next ordinary phrase at a low frame rate.
	interval = .12
	_reset(9)
	for bird in birds:bird._peck_wait=8.
	_hold(AT,1.44)
	_step(AT+Vector3.LEFT*.45)
	_hold(last,.36)
	chorus._song_wait = MOMENT.STEP.SPAN+1.77
	_hold(last,2.6)
	_expect(replies==1 and touches==2, "Late frame keeps the reply clear of the next duet")
	interval = 1./30.
	var ordinary := 0
	for day in 84:
		_reset(day,true)
		var to := AT+Vector3(.54,0.,-.04)
		_hold(AT,1.35+float(day%8)*.61)
		_step(to)
		_hold(to,8.1)
		if hops==1 and replies==1:ordinary+=1
		_expect(hops<=1 and replies<=1, "One optional answer per step")
	_expect(ordinary>=65,"A normal song leaves room on most days")
	_repeat_same_morning()
	print("WREN STEPS ",checks," checks ",failures," failures. Natural responses ",ordinary," / 84")
	quit(int(failures>0))
