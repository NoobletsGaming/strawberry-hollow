extends "res://tests/sandboxed_test.gd"
## A tiny read-only version of the two public interfaces. The full visit
## test uses the real hollow and reads the real journal.
const VISIT := preload("res://features/hollow/immersion/orchard/visit.gd")
const EAST := Vector3(109.85,8.43,-40.51)
const WEST := Vector3(107.71,8.46,-40.43)
const WATCH := Vector3(105.46,8.2,-39.75)
const OUT := Vector3(100.5,8.2,-39.75)
const FAIR := {"sky_exposed":true,"cloud":.28,"mist":.04,"breeze":.39,"drizzle":.0}


class Margin:
	extends RefCounted
	var calm := true
	var calls := 0
	var petals: Array[Vector3] = []
	func still_for_visitors() -> bool:
		return calm
	func open_petals() -> Array[Vector3]:
		calls += 1
		return petals.duplicate()


class Field:
	extends RefCounted
	var rain: Object
	var shown := 0
	var entries: Array = []
	func keepsakes() -> Array:
		shown += 1
		return entries.duplicate(true)


class Today:
	extends RefCounted
	var glen: Object
	var sky: Dictionary = {}
	func weather() -> Dictionary:
		return sky.duplicate()


var visit := VISIT.new()
var host := Node3D.new()
var meadow := Today.new()
var margins := Margin.new()
var field := Field.new()
var tests := 0
var failures := 0


func _expect(ok: bool, words: String) -> void:
	tests += 1
	if not ok:
		failures += 1
		if failures < 8:
			push_error(words)


func _advance(n: int, at: Vector3, held := false, hour := 10.24, speed := .0) -> void:
	for frame in n:
		visit.advance(host,meadow,1./30.,at,speed,held,hour,1,26)


func _return() -> void:
	_advance(26,OUT)
	_advance(53,WATCH)


func _visible() -> bool:
	return is_instance_valid(visit.actor) and visit.actor.is_visible_in_tree()


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.add_child(host)
	meadow.sky = FAIR.duplicate()
	_return()
	meadow.glen = RefCounted.new()
	_return()
	meadow.glen = field
	_return()
	field.rain = RefCounted.new()
	field.entries = [{"code":"rain:garden:0103:0001"}]
	_return()
	_expect(not _visible() and host.get_child_count()==0,"Earlier fields do not allocate an insect")
	field.rain = margins
	field.entries = [{"code":"rain:boat:1234"},{"code":"rain:garden:0000"}]
	visit.wake()
	_return()
	var queries := field.shown
	field.entries.append({"id":"glen_kept_rain_garden","code":"rain:garden:1111:0000"})
	margins.petals.assign([EAST])
	_advance(610,WATCH)
	_expect(queries==field.shown and margins.calls==0 and not _visible(),"A second print on this visit stays quiet")
	_advance(160, VISIT.CENTRE+Vector3.LEFT*7.46)
	_advance(120,WATCH)
	_expect(field.shown==queries and not _visible(), "Moving away a little is not a new visit")
	_advance(130,OUT)
	_expect(field.shown==queries, "No album queries on the west path")
	_advance(95,WATCH,false,6.2)
	_advance(80,WATCH,true)
	_advance(120,WATCH,false,10.1,1.64)
	_advance(64,VISIT.CENTRE)
	_expect(field.shown==queries+1 and visit.visits==0 and margins.calls==0,
			"Outside the hours, an activity, walking or standing on the margin")
	margins.calm = false
	_advance(50,WATCH)
	_expect(not _visible(),"A paper boat travelling alone still has priority")
	margins.calm = true
	meadow.sky.drizzle=.19
	_advance(94,WATCH)
	_expect(not _visible(),"Give showers the bank")
	meadow.sky = FAIR.duplicate()
	_advance(12,WATCH)
	_advance(6,WATCH+Vector3.LEFT*2.6)
	_advance(18,WATCH)
	_expect(not _visible(),"Begin again when the child turns back")
	_advance(10,WATCH)
	_expect(_visible() and visit.visits==1 and visit.trip.target==EAST, "Choose the only open flower")
	if not is_instance_valid(visit.actor):
		quit(1)
		return
	var first_id := visit.actor.get_instance_id()
	margins.petals.assign([WEST,EAST+Vector3.RIGHT*.005])
	var before := visit.trip.age
	visit.lens(visit.actor.position)
	_expect(not _visible(),"Clear the whole insect when the lens is inside the rig")
	_advance(1,WATCH)
	visit.lens(visit.actor.position + Vector3.RIGHT*.235)
	_expect(not _visible() and visit.trip.age>before,"The hidden flight keeps time through the near margin")
	visit.lens(visit.actor.position + Vector3.UP*.31)
	_expect(_visible() and visit.visits==1,"Orbit away without resetting the visit")
	visit.lens(visit.actor.position + Vector3.RIGHT*.235)
	_expect(_visible(),"No repeated cuts while grazing the same edge")
	_advance(138,WATCH)
	_expect(_visible() and visit.trip.sip>.92 and
			(visit.actor.transform*visit.actor.mouth()).distance_to(margins.petals[1])<.001,
			"Lands on the same live flower through reordering and sway")
	margins.petals.assign([WEST])
	_advance(2,WATCH)
	_expect(not _visible(),"A closed or replaced bloom never moves the fly across the river")
	_advance(1150,WATCH)
	_expect(visit.visits==1 and not _visible() and field.shown==queries+1, "No looping or album polling")
	_return()
	_expect(visit.visits==2 and _visible() and visit.actor.get_instance_id()==first_id and
			visit.trip.target==WEST,"Walk west and return after a rest, reusing the same rig")
	visit.lens(visit.actor.position)
	_advance(1,WATCH,true)
	visit.lens(Vector3.INF)
	_expect(not _visible(),"Opening an activity has priority in the same frame")
	for veto in 5:
		visit.wake()
		_return()
		_expect(_visible(), "Morning rehearsal %d"%veto)
		match veto:
			0: margins.calm = false
			1: meadow.sky.sky_exposed = false
			2: meadow.sky.drizzle = .21
			3: meadow.glen = null
			4: field.rain = null
		_advance(1,WATCH)
		_expect(not _visible(), "Live veto %d"%veto)
		margins.calm = true
		meadow.sky = FAIR.duplicate()
		meadow.glen = field
		field.rain = margins
	visit.wake()
	margins.petals.assign([Vector3.ZERO,Vector3.INF,Vector3(109.83,9.01,-40.51)])
	_return()
	_expect(_visible() and not visit.trip.can_land,"Pass above both banks if no flower is open")
	_advance(230,WATCH)
	_expect(not _visible() and host.get_child_count()==1,"Passing flight ends")
	for season in 4:
		for minute in 1440:
			_expect(VISIT.mild(minute/60.,season,FAIR)==(season in [0,1] and minute>=500 and minute<925),
					"Morning, afternoon and both warmer seasons only")
	for key: String in ["drizzle","mist","breeze"]:
		for malformed: Variant in [NAN,INF,null,-1.,1.04,".15"]:
			var changed := FAIR.duplicate()
			changed[key] = malformed
			_expect(not VISIT.mild(11.,1,changed), "Invalid weather")
	visit.hush()
	host.free()
	print("GOLDEN RETURN ",tests," checks ",failures," failures")
	quit(int(failures>0))
