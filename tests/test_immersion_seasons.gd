extends "res://tests/sandboxed_test.gd"
## The nursery and the western verge agree even across very long absences.
const G := preload("res://features/hollow/glen/garden.gd")
const YEAR := preload("res://features/hollow/immersion/year.gd")
const TRACK := preload("res://features/hollow/immersion/windfall.gd")
const PLANTS := preload("res://features/hollow/immersion/underfoot/understory.gd")
const SPRING := preload("res://features/hollow/immersion/nesting/spring.gd")
const CUP := preload("res://features/hollow/immersion/nesting/lining.gd")
const WREN := preload("res://features/hollow/immersion/wren/wren.gd")
const VISIT := preload("res://features/hollow/immersion/visitor.gd")
const BANK := preload("res://features/hollow/immersion/verge/hedgerow.gd")
var fails := 0


func _initialize() -> void:
	call_deferred("_run")


func check(ok:bool, words:String) -> void:
	if ok:print("PASS ",words)
	else:
		fails+=1
		push_error(words)


func _calendar() -> void:
	var year:=YEAR.new()
	var ok:=true
	for day in 84*16:
		year.read(day)
		var expected:=G.season({"minute":1440*day+1439})
		ok=ok and year.index==expected and year.day==posmod(day,G.TERM)
		for hour in [5.,7.,12.,16.,23.]:
			var breeze:=year.breeze(day*.318,hour)
			var chill:=year.chill(hour)
			ok=ok and breeze>=0. and breeze<=1. and chill>=0. and chill<=1.01
			if expected!=3:ok=ok and chill==0.
	check(ok,"Sixteen years of Glen seasons and local weather share one calendar")


func _earth() -> void:
	var ground:=PLANTS.new()
	var fall:=TRACK.new()
	root.add_child(ground)
	ground.setup()
	root.add_child(fall)
	fall.setup(ground)
	var year:=YEAR.new()
	for season in 4:
		var today:=9+season*21
		year.read(today)
		fall.reset(today,year.index)
		var events:=0
		var ok:=true
		var initial:=Vector3.ZERO
		for tick in 2700:
			var sec:=tick/30.
			var air:=year.breeze(sec,7.)
			var msg:=fall.advance(1./30.,air,year.gust,0.,tick<90)
			if tick<90:ok=ok and not fall._bit.visible
			if fall._bit.visible:
				var pos:=fall._bit.position
				ok=ok and pos.is_finite() and absf(pos.x)<2.07 and pos.z< -.34 and pos.z> -1.52
				if initial==Vector3.ZERO:initial=pos
			if msg!=&"":
				events+=1
				ok=ok and msg==TRACK.SOUNDS[season] and fall._bit.position.distance_to(fall._end)<.18
		check(ok and events>=2 and events<7,"Small windfalls reach the ground, season %d, %d landings"%[season,events])
		fall.reset(today,year.index)
		var again:=Vector3.ZERO
		for tick in 600:
			var air:=year.breeze(tick/30.,7.)
			fall.advance(1./30.,air,year.gust,0.,tick<90)
			if fall._bit.visible:
				again=fall._bit.position
				break
		check(initial!=Vector3.ZERO and initial.is_equal_approx(again),"Repeatable after waking")
	ground.free()
	fall.free()


func _fibre(hz:int,interrupt:bool) -> void:
	var branch:=BANK.new()
	var tray:=CUP.new()
	var bird:=WREN.new()
	root.add_child(tray)
	root.add_child(bird)
	bird.setup(1)
	tray.setup()
	tray.season(0,11)
	var day:=SPRING.new()
	var pair:Array[VISIT]=[]
	for i in 2:
		var v:=VISIT.new()
		v.setup(SPRING.MARK+branch.perch(i),i)
		v.wake(11,7.)
		pair.append(v)
	branch.free()
	var dt:=1./hz
	var safe:=Vector3(19.67,2.2,-31.34)
	day.wake(tray,11,true)
	var delivered:=0
	var frames:=0
	var interrupted:=false
	var valid:=true
	var before:=false
	for tick in hz*62:
		var touch:=interrupt and not interrupted and pair[1].phase==VISIT.Phase.REST and pair[1].carry and pair[1].age>=.29
		var at:=Vector3(20.64,2.2,-30.03) if touch else safe
		var speed:=3.5 if touch else 0.
		interrupted=interrupted or touch
		for member in pair:member.advance(dt,at,speed,true,tick<hz*3)
		day.advance(dt,at,speed,tick<hz*3,7.,pair,tray)
		var v:=pair[1]
		bird.visible=v.phase!=VISIT.Phase.AWAY
		if bird.visible and v.carry:
			day.pose(bird,v)
			valid=valid and not v.can_sing()
			frames+=1
		if day.present(bird,tray):delivered+=1
		if day.phase==SPRING.Phase.RETURN and bird.visible:
			var gap:float=tray._wisp.position.distance_to(bird.transform*bird.beak()-SPRING.MARK)
			valid=valid and gap<=.08 and tray._wisp.position.distance_to((bird.transform*bird.grip()).origin-SPRING.MARK)<.001
		if day.phase==SPRING.Phase.DROPPING and not before:
			print("Release ",day._release," to ",tray.target())
			valid=valid and day._release.y>tray.target().y and day._release.distance_to(tray.target())<.71
			before=true
		if tick<hz*3:valid=valid and day.view_time==0.
	check(valid and interrupted==interrupt and frames>0 and delivered==1 and day.throws==1 and not pair[1].carry and tray._wisp.visible and tray._wisp.position.distance_to(tray.target())<.001,
		"One strand after %s at %d Hz, frames %d, delivered %d"%["interruption" if interrupt else "waiting",hz,frames,delivered])
	day.wake(tray,29,false)
	check(day.phase==SPRING.Phase.OFF and not tray._wisp.visible,"Clear the temporary strand at sleep")
	tray.free()
	bird.free()


func _run() -> void:
	_calendar()
	_earth()
	for hz in [20,60,120]:
		_fibre(hz,false)
		_fibre(hz,true)
	await process_frame
	quit(1 if fails>0 else 0)
