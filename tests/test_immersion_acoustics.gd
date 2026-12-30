extends "res://tests/sandboxed_test.gd"
## Keep the west wind, twilight and conversations on the same world time.
const AIR := preload("res://features/hollow/immersion/canopy/acoustics.gd")
const TRAIL := preload("res://features/hollow/trail/listening.gd")
var failures := 0

class AmbientProbe extends TRAIL:
	var welcomes := 0

	func cue(kind: StringName, _pitch := 1.0, _level := -5.0) -> void:
		if kind==&"murmur":
			welcomes+=1

func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures+=1
		push_error("FAIL: "+label)


func _pace(fps: int) -> void:
	var fresh:=AIR.outside(8.,0,18.,.5)
	var dt:=1./fps
	var mix:=AIR.new()
	var high:=.0
	for i in 4*fps:
		var was:=mix.amount
		mix.shape(dt,fresh,.0,false,false)
		high=maxf(high,absf(was-mix.amount))
	_check(absf(mix.amount-fresh)<.001 and high<=fresh*(1.-exp(-2.14*dt))+.0001,"Smooth return at %d Hz"%fps)
	for i in fps:
		mix.shape(dt,fresh,.0,true,false)
	_check(mix.amount<fresh*.401 and mix.amount>fresh*.38,"Room for dialogue")
	for i in fps:
		mix.shape(dt,fresh,1.,true,false)
	_check(mix.amount<.05 and mix.amount>.018,"Soft through a wall")
	for i in fps:
		mix.shape(dt,.0,0.,true,true)
	_check(mix.amount==0.,"No outdoor sound behind the pause book")
	var initial:=mix.shape(dt,fresh,.0,false,false)
	_check(initial>0. and initial<fresh*.24,"A new listen starts softly")
	for d in [0.,-1.,INF,NAN]:
		_check(mix.shape(d,fresh,.0,false,false)==initial,"Ignore invalid frames")
	for i in fps*2:
		mix.shape(dt,NAN,INF,false,false)
	_check(mix.amount==0.,"Invalid places are quiet")


func _run() -> void:
	for rate in [10,24,30,60,90,120]:
		_pace(rate)
	var dawn:=AIR.outside(8.,0,18.,.5)
	_check(AIR.outside(19.5,0,18.,.5)<dawn,"Supper")
	_check(AIR.outside(8.,0,36.,.5)<.38*dawn and AIR.outside(8.,0,63.,.5)<.25*dawn,"Room for notes and water")
	_check(AIR.outside(8.,3,18.,.5)<dawn and AIR.outside(8.,0,18.,.91)>dawn,"Leaves in winter and in wind")
	_check(AIR.outside(NAN,0,18.,.5)==.0 and AIR.outside(8.,0,INF,.5)==.0 and AIR.outside(8.,0,18.,NAN)==.0,"Unplaced listener")
	var arrival:=AmbientProbe.new()
	var home:=AmbientProbe.new()
	for z in [18.,29.,29.7,30.4,26.,31.]:
		arrival.advance(.2,z,.2)
	home.advance(.2,42.4,26.61)
	home.advance(.2,18.,-.6)
	home.advance(.2,30.6,2.2)
	_check(arrival.welcomes==1 and home.welcomes==0,"A real first crossing, never a restored pillow")
	for i in 35:
		arrival.advance(.08,21.,5.45)
	_check(arrival.river_weight>.84,"Full brook to the real outer bank")
	for i in 35:
		arrival.advance(.08,21.,19.5)
	_check(arrival.river_weight<.001,"No distant water at the hedge")
	arrival.free()
	home.free()
	var full:=TRAIL.new()
	var quiet:=TRAIL.new()
	root.add_child(full)
	root.add_child(quiet)
	quiet.shelter(.0)
	for i in 432:
		var x:=.18*i
		full.advance(1./60.,20.,x)
		quiet.advance(1./60.,20.,x)
		_check(full.woods_weight==quiet.woods_weight and full.river_weight==quiet.river_weight,"No change to route distance")
	_check(quiet.river_weight<.0002 and full.woods_weight>.71,"No old creek at the pool")
	_check(full.CANOPY.get_length()>30. and full.BROOK.get_length()>25.,"Long native loops are mounted")
	full.free()
	quiet.free()
	print("=== IMMERSION ACOUSTICS: %d failures ==="%failures)
	quit(int(failures>0))
