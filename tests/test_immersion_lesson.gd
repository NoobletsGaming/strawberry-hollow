extends "res://tests/sandboxed_test.gd"
const L := preload("res://features/hollow/immersion/family/lesson.gd")
const V := preload("res://features/hollow/immersion/visitor.gd")
const RISE := preload("res://features/hollow/immersion/rise.gd")
const CUP := preload("res://features/hollow/immersion/nesting/lining.gd")
const TWIG := preload("res://features/hollow/immersion/verge/hedgerow.gd")
const BIRD := preload("res://features/hollow/immersion/family/young.gd")
var pair: Array[V] = []
var errors := 0
var cases := 0
var twig : TWIG
var nest := Vector3.ZERO
var twig_mark := Vector3.ZERO
var watching := RISE.MARK + Vector3.FORWARD*3.2


func _expect(ok: bool, detail: String) -> void:
	cases += 1
	if not ok:
		errors += 1
		if errors<8:
			push_error(detail)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var cradle := CUP.new()
	cradle.season(1,8)
	nest = RISE.MARK+cradle.target()
	cradle.free()
	twig = TWIG.new()
	twig_mark = RISE.MARK+twig.foothold()
	for i in 2:
		var adult := V.new()
		adult.setup(twig.perch(i)+RISE.MARK,i)
		adult.wake(29,7.)
		pair.append(adult)
	var young := BIRD.new()
	root.add_child(young)
	young.setup()
	for fps in [10,24,30,60,120]:
		for growth in [.0,.24,.48,.66,.91,1.]:
			_exercise(1./fps,growth,young)
	young.free()
	twig.free()
	_departures()
	print("Lesson ",cases," checks, ",errors," failures.")
	quit(int(errors>0))


func _exercise(dt: float, growth: float, young: BIRD) -> void:
	var lesson := L.new()
	lesson.wake(29,growth,true,nest,twig_mark)
	var short := 0
	var missed := 0
	var answers := 0
	var wood := 0
	var moss := 0
	var low := false
	var called := false
	var reply := false
	var sent := false
	var shadow := .0
	for i in ceili(16./dt):
		var time := dt*i
		if not called and time>1.:
			lesson.heard(0)
			called = true
		if not reply and time>2.42:
			lesson.heard(1)
			reply = true
		var old := lesson.position
		lesson.advance(dt,watching,.0,7.4,true,false,pair,reply)
		_expect(lesson.position.is_finite() and lesson.position.distance_to(old)<dt*5.7,
				"Finite continuous flight")
		_expect(lesson.wing>=0. and lesson.wing<=1. and lesson.contact>=0. and lesson.contact<=1.
				and lesson.gaze.is_finite() and lesson.blink<=1.,"Finite pose weights")
		if lesson.answer>=0:
			answers+=1
			_expect(time>3.52 and lesson.interesting() and not sent,"Only a fresh answer")
			sent=true
		if lesson.impact==1:
			wood+=1
			_expect(lesson.position==twig_mark,"Exact foothold")
		if lesson.impact==0:
			moss+=1
			_expect(lesson.position==nest,"Back in the cup")
		if lesson.phase==L.Phase.FLUTTER:
			short+=1
			var z := lesson.position.z - RISE.MARK.z
			if z>.27 and z<.42 and lesson.position.y-RISE.MARK.y<.717:
				missed+=1
		if lesson.phase==L.Phase.TWIG and lesson.age<=dt:
			young.position=lesson.position-RISE.MARK
			young.basis=Basis(Vector3.BACK,lesson.roll)*Basis(Vector3.UP,lesson.yaw)
			young.pose(lesson.moment,lesson.maturity,lesson.gaze,lesson.crouch,lesson.wing,
					lesson.beat,lesson.voice,lesson.blink)
			for foot in young.soles():
				var p: Vector3 = young.transform*foot
				_expect(absf(p.y-twig._height(p.x))<.003,"Soles meet the sloping bark")
			shadow=lesson.contact
			low=true
	_expect(answers==1 and missed==0,"The phrase ends before the reply. The rim stays clear.")
	if growth>=.46:
		_expect(low and shadow>.99 and wood==1 and moss==1 and short>=6,
				"A flight each way at %s s, stage %s, %d and %d"%[dt,growth,wood,moss])
	else:
		_expect(not low and short==0 and wood==0,"Early mornings stay in the nest")
	# Interrupt a coming reply. It cannot be banked for a later visit.
	lesson.wake(29,growth,true,nest,twig_mark)
	lesson.heard(0)
	for i in ceili(8./dt):
		lesson.advance(dt,watching,.0,8.,true,i*dt<2.2,pair,true)
	_expect(lesson.jumps==0 and lesson.replies==0,"Privacy and a new approach")
	for i in ceili(8./dt):
		lesson.advance(dt,twig_mark,3.9,9.,true,false,pair,true)
	_expect(lesson.phase==L.Phase.NEST and lesson.crouch>.86,"A quick approach gives the youngster cover")
	for i in ceili(3./dt):
		lesson.advance(dt,watching,.0,23.,true,false,pair,true)
	_expect(lesson.blink>.99 and lesson.voice==0.,"Asleep at night")


func _departures() -> void:
	var lesson := L.new()
	lesson.wake(39,1.,true,nest,twig_mark)
	for i in 200:
		lesson.advance(.05,watching,.0,7.,true,false,pair,true)
	_expect(lesson.phase==L.Phase.TWIG,"Beginning of the late-summer morning")
	for i in 72:
		lesson.advance(.05,watching,.0,10.,false,false,pair,true)
	_expect(lesson.phase==L.Phase.HIDDEN and not lesson.interesting(),"Leaves on her own")
	for i in 50:
		lesson.advance(.05,watching,.0,17.,true,true,pair,true)
	_expect(lesson.phase==L.Phase.HIDDEN,"The evening flight allows time for company to finish")
	for i in 70:
		lesson.advance(.05,watching,.0,17.,true,false,pair,true)
	_expect(lesson.phase==L.Phase.NEST and lesson.position==nest,"The late visit returns to the fork")
