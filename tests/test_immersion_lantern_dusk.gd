extends "res://tests/sandboxed_test.gd"
const WATCH := preload("res://features/hollow/immersion/lantern/dusk.gd")
const YEAR := preload("res://features/hollow/immersion/year.gd")
const DAY := {"sky_exposed":true,"cloud":.4,"drizzle":.0,"breeze":.33,"mist":.12}
var errors:=0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok:bool, why:String) -> void:
	if not ok:
		errors+=1
		if errors<9:push_error(why)


func _run() -> void:
	var clock:=YEAR.new()
	var sky:=WATCH.new()
	var ordinary:=DAY.duplicate()
	var wet:=DAY.duplicate()
	wet.drizzle=.82
	var rooms:=wet.duplicate()
	rooms.sky_exposed=false
	var handovers:=0
	for day in 336:
		clock.read(day)
		sky.wake(clock)
		var middle:=sky.expected(20.)
		if clock.index==3:_check(middle==0,"Winter is quiet")
		if clock.index==1:_check(middle>=2 and middle<=3,"Summer company")
		var prior:=0
		var returned:=false
		for minute in range(0,1440,3):
			var hour:=minute/60.
			var here:=sky.expected(hour)
			if hour<18.6 or hour>=23.2:_check(here==0,"No borrowed daytime")
			if prior!=here:
				_check(absi(prior-here)==1,"Each keeps its own time")
				if here<prior:returned=true
				elif returned:_check(false,"One visit per evening")
				handovers+=1
			prior=here
	_check(handovers>310,"Repeated through several years")
	for broken in [{},{"cloud":.1}, {"sky_exposed":true,"cloud":.1,"drizzle":INF,"breeze":.5,"mist":.1},rooms]:
		sky.observe(broken)
		sky.sample(.1,6.,.5,true)
		_check(sky.wet==.0 and sky.rain==.0,"No guessed drizzle")
	clock.read(67)
	sky.wake(clock)
	sky.observe(ordinary)
	sky.sample(.1,6.1,.42,true)
	_check(sky.wet>.9,"Early frost pearls")
	sky.sample(.1,6.75,.42,true)
	_check(sky.wet==.0,"Same hour as the garden")
	sky.observe(wet)
	sky.sample(.1,14.,.4,true)
	_check(sky.sky>.7 and sky.wet>=.98 and sky.rain==.82,"Use the common forecast")
	sky.observe(ordinary)
	sky.sample(.1,14.,.4)
	_check(sky.wet>.9 and sky.rain==.0,"No abrupt drying")
	for i in 150:sky.sample(.1,21.,.4)
	_check(sky.wet<.001 and sky.sky<.001,"Dry and dark")
	print("EVENINGS ",handovers," handovers and ",errors," errors")
	quit(int(errors>0))
