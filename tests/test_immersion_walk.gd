extends "res://tests/test_glen_walk.gd"
## A legacy home at dawn. From the pillow to the willow, a return from the
## village, a page turn, dusk and another morning in one adventure.
const VISIT := preload("res://features/hollow/immersion/visitor.gd")
const BANK := preload("res://features/hollow/immersion/rise.gd")
const TURN := Vector2(26.75,31.16)
const WATCH := Vector2(19.67,31.34)
var calls: Array[StringName] = []
var observed := 0
var glances := 0
var wrong_spot := false


func _hear(kind: StringName, _variant: int, _at: Vector3, _pitch: float, _level: float) -> void:
	calls.append(kind)


func _listen() -> void:
	day.immersion.chorus.cue.connect(_hear)


func _peep(_mark:String) -> void:
	pass


func _pass(seconds: float) -> void:
	for i in ceili(seconds*30.):
		scene.advance(1./30.)
		if day.immersion.visitors.any(func(v):return v.song>.15):
			observed+=1
		var mark:Vector3 = day.immersion.lookout(path.local_feet)
		if mark.is_finite():
			glances+=1
			if not day.immersion.birds.any(func(b):return b.visible and mark.distance_to(b.transform*b.beak())<.31):
				wrong_spot=true
	await _wait(.052)


func _still() -> bool:
	return day.immersion.visitors.all(func(v):return v.phase==VISIT.Phase.REST and v.feet==v.seat)


func _visit() -> bool:
	if not _fixture() or not await _reload():
		return false
	if not _check(is_instance_valid(day.immersion) and _still(),"The new day has a single pair at the perch"):return false
	_listen()
	var first_day := int(clock.day)
	var base: Dictionary = scene.trip.read()
	await _pass(8.)
	if not _check(calls.is_empty() and day.cutaway>.0,"The cottage stayed quiet"):return false
	if not await _walk(OUT+[TURN, WATCH]):return false
	player.orient_camera_to(Transform3D(Basis(Vector3.UP,PI),Vector3.ZERO))
	await _wait(.34)
	await _peep("listen")
	await _pass(6.3)
	if not _check(_still() and &"wren" in calls and &"answer" in calls and observed>0,
			"A call, a visible response, both feet on wood. %s, frames=%d, quiet=%s" % [calls,observed,day.immersion._quiet(path.local_feet)]):
		return false
	if not _check(glances>0 and not wrong_spot and not day.immersion.lookout(Vector3.INF).is_finite() \
			and not day.immersion.lookout(Vector3.ZERO).is_finite(),"Existing walkers can look at the moving face, only nearby"):return false
	var n:=calls.size()
	day.away=true
	await _pass(6.)
	var absent:bool=not day.immersion.lookout(path.local_feet).is_finite()
	day.away=false
	if not _check(absent and calls.size()==n and not day.immersion.sounds._on,"An interruption leaves the meadow quiet"):return false
	if not await _walk([Vector2(20.64,30.05)]):return false
	await _peep("lift")
	await _pass(2.1)
	var visitors: Array = day.immersion.visitors
	if not _check(visitors[1].phase==VISIT.Phase.AWAY and not day.immersion.birds[1].visible and player._controls_enabled,
			"A quick approach leaves the nearby perch free at "+str(path.local_feet)):return false
	if not await _walk([WATCH]):return false
	await _pass(12.6)
	if not _check(_still() and visitors[1].visits>=1,"Stay still and they come back"):return false
	await _peep("again")
	if not _check(not scene.trip.read().has("immersion") and scene.trip.read().stage==base.stage and clock.day==first_day \
			and not glen.record.state.seen and scene.album.slots.manual(1,"By the willow"),
			"One manual bookmark and no new discoveries from watching"):return false
	var original:=FileAccess.get_file_as_string(scene.album.slots.path(1))
	var previous: WeakRef = weakref(day.immersion)
	if not scene.album.slots.activate(1) or not await _reload():return false
	if not _check(previous.get_ref()==null and _still() and path.local_feet.distance_to(Vector3(WATCH.x,2.2,-WATCH.y))<.4 \
			and not scene.trip.read().has("immersion"),"Restored at the same bend without a second flock"):return false
	calls.clear()
	_listen()
	clock.advance_minutes(posmod(1210-int(clock.time_of_day*60.),1440))
	await _pass(3.)
	await _peep("night")
	await _pass(14.4)
	if not _check(day.immersion.visitors.all(func(v):return v.phase==VISIT.Phase.AWAY) \
			and not day.immersion.lookout(path.local_feet).is_finite() and &"wren" not in calls and &"cricket" in calls,"The evening visitors use the shared clock "+str(calls)):return false
	if not await _walk([TURN]+BED):return false
	await _wait(.37)
	if not _check(day.armed,"The pillow still offers sleep"):return false
	_tap(KEY_E)
	for i in 100:
		scene.advance(.16)
		if day.beat==&"morning":break
	await _wait(.48)
	if not _check(int(clock.day)==first_day+1 and _still() and day.immersion.birds.size()==2 and player._controls_enabled,
			"Exactly two awake again after sleep"):return false
	calls.clear()
	if not await _walk(OUT+[TURN,WATCH]):return false
	await _pass(7.1)
	return _check(&"wren" in calls and &"answer" in calls and FileAccess.get_file_as_string(scene.album.slots.path(1))==original,
			"The second morning works and leaves the first page untouched")
