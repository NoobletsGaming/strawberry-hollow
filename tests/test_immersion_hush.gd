extends "res://tests/sandboxed_test.gd"
## A conversation may move the player. Neither that movement nor a quiet
## pause is an instruction for an animal to leave the branch.
const VISIT := preload("res://features/hollow/immersion/visitor.gd")
const MIX := preload("res://features/hollow/immersion/soundscape.gd")
var checks := 0
var failures := 0


class Meter extends MIX:
	var resets := 0

	func hush() -> void:
		resets += 1
		super.hush()


func _initialize() -> void:
	call_deferred("_run")


func _check(ok:bool, why:String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ",why)


func _turn(hz:int, side:int, near:bool) -> void:
	var dt := 1./float(hz)
	var bird := VISIT.new()
	bird.setup(Vector3(19.,2.74,-28.),side)
	var mark := bird.seat+Vector3(.046,-.54,-1.87 if near else -2.27)
	var speed := .58 if near else 3.8
	for evening in [false,true]:
		bird.wake(6,7.)
		var still := true
		for frame in hz:
			bird.advance(dt,mark,speed,true,true)
			still = still and bird.phase==VISIT.Phase.REST and bird.feet==bird.seat and not bird.rustle
		_check(still, "Quiet movement leaves the wren on the branch")
		if not near:
			bird.advance(dt,mark,0.,true,false)
			_check(bird.phase==VISIT.Phase.REST, "Still on return from the conversation")
		bird.advance(dt,mark,speed,not evening,evening)
		_check(bird.phase==VISIT.Phase.BOW, "A real approach or end of shift can still start the flight")
		for frame in hz*4:
			bird.advance(dt,mark,0.,not evening,true)
		_check(bird.phase==VISIT.Phase.AWAY, "The flight finishes normally even if the book opens")


func _fade(hz:int) -> void:
	var dt := 1./float(hz)
	var bus := Meter.new()
	var gain := .0
	var timeline := true
	for turn in 3:
		for allow in [true,false]:
			for frame in (hz if allow else 30*hz):
				bus.enabled(dt,allow)
				gain = move_toward(gain,float(allow),dt*(1.54 if allow else 7.6))
				if gain<=.0001:
					gain=.0
				timeline = timeline and bus._on==allow and absf(gain-bus._gain)<1e-7
		_check(bus.resets==turn+1,"Only one stop for the whole quiet stretch")
	_check(timeline,"All fade values on approach and departure stay the same")
	bus.enabled(dt,true)
	bus.hush()
	bus.hush()
	_check(bus.resets==5 and bus._gain==.0 and not bus._on,"Immediate hush still handles pause and reset")
	bus.free()


func _run() -> void:
	for hz in [12,20,30,60,120]:
		_fade(hz)
		for side in 2:
			for near in [false,true]:
				_turn(hz,side,near)
	print("QUIET MOVEMENT ",checks," checks ",failures," failures")
	quit(int(failures>0))
