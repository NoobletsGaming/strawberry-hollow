extends "res://tests/sandboxed_test.gd"
## Exercise the actual posed feet and scuffed bank together. These checks
## work without reading transforms back from a headless graphics driver.
const BANK := preload("res://features/hollow/immersion/rise.gd")
const LIGHTS := preload("res://features/hollow/immersion/lantern/lights.gd")
const PHASE := preload("res://features/hollow/immersion/lantern/fireflight.gd").Phase
const YEAR := preload("res://features/hollow/immersion/year.gd")
const HERE := BANK.MARK+Vector3(.05,.0,-3.21)
var errors:=0
var samples:=0
var lowest:=INF
var toe_error:=.0
var most:=0
var ticks: Array[int]=[]


class Outside:
	extends Node
	var drizzle:=.0
	func weather() -> Dictionary:
		return {"cloud":.34,"mist":.18,"breeze":1.,"drizzle":drizzle,"sky_exposed":true}


func _initialize() -> void:
	call_deferred("_run")


func _check(value:bool,message:String) -> void:
	if not value:
		errors+=1
		if errors<7:printerr(message)


func _gaps(view:LIGHTS) -> void:
	var moving:=0
	for i in view.guests.size():
		var motion:=view.dances[i]
		var bug:=view.guests[i]
		if not bug.visible:continue
		if motion.moving():moving+=1
		var seated:=motion.phase==PHASE.REST
		var frame:=view._stems[i].transform*view.clovers[i].perch(LIGHTS.YAW[i],LIGHTS.SIZE)
		for sole in bug.soles():
			var p:Vector3=bug.transform*sole
			if seated:
				toe_error=maxf(toe_error,p.distance_to(frame*(sole*LIGHTS.SIZE)))
			lowest=minf(lowest,p.y-BANK.sample_surface(p.x,p.z).y)
			samples+=1
	most=maxi(most,moving)


func _run() -> void:
	var calendar:=YEAR.new()
	calendar.read(28)
	var weather:=Outside.new()
	var bed:=LIGHTS.new()
	root.add_child(weather)
	root.add_child(bed)
	bed.setup()
	bed.setup()
	bed.wake(weather,calendar,18.,1.)
	var start:=0
	var dt:=1./60.
	for i in 25*60:
		if i==652:weather.drizzle=.86
		if i==903:weather.drizzle=.0
		var hour:=20. if i<1050 else 23.88
		start=Time.get_ticks_usec()
		bed.advance(dt,weather,hour,1.,HERE,.0,false)
		ticks.append(Time.get_ticks_usec()-start)
		_gaps(bed)
		if i==892:
			_check(bed.beads.all(func(a):return a.centers().size()==3),"Three beads per stem in the rain")
			_check(not bed.lookout(HERE).is_finite(),"Quiet under the shower")
	_check(lowest>.013 and toe_error<.00003 and samples>8500,"Clear of the slope. Six feet follow every blade")
	_check(most==1 and bed.dances.all(func(d):return d.phase==PHASE.HIDDEN),"Leave one by one")
	_check(bed.guests.size()==3 and bed.get_child_count()==6,"Only three stems and three guests")
	ticks.sort()
	print("CONTACT ",samples," soles, min ground gap ",lowest," max sliding ",toe_error," moving ",most,
			" median/p95/max microseconds ",[ticks[ticks.size()>>1],ticks[floori(.95*ticks.size())],ticks[-1]])
	bed.wake(weather,calendar,20.,1.)
	for i in 330:
		bed.advance(dt,weather,20.,.5,BANK.MARK+Vector3(0,0,-1.88),0.,false)
	_check(not bed.lookout(HERE).is_finite() and bed.dances[0].visits==0,"Do not buzz an approaching face")
	for i in 270:bed.advance(dt,weather,20.,.38,HERE,0.,false)
	_check(bed.lookout(HERE).is_finite() and not bed.lookout(Vector3.INF).is_finite(),"A nearby moving face")
	bed.hush()
	_check(not bed.lookout(HERE).is_finite(),"A pause releases the gaze")
	for i in 120:bed.advance(dt,weather,20.,.5,HERE,0.,true)
	_check(not bed.lookout(HERE).is_finite(),"Do not start another response over a quiet scene")
	var legacy:=Node.new()
	root.add_child(legacy)
	calendar.read(68)
	bed.wake(legacy,calendar,6.,.31)
	_check(not bed.dusk.exposed and bed.beads.all(func(a):return a.centers().is_empty()),"No fabricated forecast")
	bed.free()
	weather.free()
	legacy.free()
	print("CLOVER contacts errors ",errors)
	quit(int(errors>0))
