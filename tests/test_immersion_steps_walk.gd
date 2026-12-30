extends "res://tests/test_immersion_lantern_walk.gd"
## No synthetic signal can start the gesture. Take small steps with the real
## movement adapter on either side of an old manual album page.
const MATCH := preload("res://features/hollow/immersion/verge/copycat.gd")
var answers := 0
var voices: Array[int] = []


func _answer(kind: StringName, _tone: int, _point: Vector3, _pitch: float, _db: float) -> void:
	var moment = day.immersion.echo
	if kind==&"answer" and moment.phase==MATCH.Phase.HOP:
		voices.append(moment.which)
		answers += 1


func _photo(_label: String) -> void:
	pass


func _still_here(seconds: float) -> void:
	for i in ceili(seconds*30.):
		scene.advance(1./30.)
	await _wait(.052)


func _face_branch() -> bool:
	day.immersion.chorus.cue.connect(_answer)
	player.orient_camera_to(Transform3D(Basis(Vector3.UP,PI-.08),Vector3.ZERO))
	player._camera_pitch=-.16
	await _wait(.43)
	for i in 150:
		if day.immersion.echo.phase==MATCH.Phase.WATCH:break
		scene.advance(1./30.)
	await _still_here(.38)
	var watching:bool = day.immersion.echo.phase==MATCH.Phase.WATCH
	if watching:await _photo("hello")
	return _check(watching and _still(),"Pause at the bells, quiet=%s, feet=%s, hour=%.3f"%[
		day.immersion._occupied(),path.local_feet,day._hour()])


func _shift(sign_x: float) -> bool:
	var before:Vector3=path.local_feet
	var to := Vector2(before.x+sign_x*.65,-before.z)
	if not await _walk([to]):return false
	var x:float=path.local_feet.x-before.x
	var moment=day.immersion.echo
	print("STEP ",x," at ",path.local_feet," hour ",day._hour()," phase ",moment.phase)
	return _check(x*sign_x>.29 and player._controls_enabled,"A short sideways step")


func _reply(sign_x: float, pause: bool) -> bool:
	if not await _shift(sign_x):return false
	var moment=day.immersion.echo
	var listener:Vector3=path.local_feet
	var was:=answers
	var k := -1
	var heights: Array[float]=[0.,0.]
	var beyond:=.0
	var can_walk:=true
	var contact_ok:=true
	var watching:=false
	var seen_frame := 0
	for frame in 255:
		scene.advance(1./30.)
		can_walk = can_walk and player._controls_enabled and path.local_feet.distance_squared_to(listener)<.001
		if moment.phase!=MATCH.Phase.HOP:
			if k>=0:break
			continue
		k = moment.which
		var bird=day.immersion.birds[k]
		var visit=day.immersion.visitors[k]
		var delta:Vector3=bird.position-visit.seat
		var part:=0 if moment.age<MATCH.STEP.TURN else 1
		heights[part]=maxf(heights[part],delta.y)
		beyond=maxf(beyond,delta.x*sign_x)
		watching = watching or day.immersion.lookout(listener).is_finite()
		contact_ok = contact_ok and absf(delta.x-moment.shift[k])<.0001
		if delta.y>.04:contact_ok=contact_ok and moment.contact<.001
		if pause and delta.y>.085:
			await _photo("paused")
			# No manual advance while the journal owns the SceneTree.
			_tap(KEY_J)
			for j in 4:await process_frame
			var stopped_here:bool = paused and scene.book.journal.visible and moment.which<0 \
					and not moment._answer and bird.position.is_equal_approx(visit.feet) \
					and not day.immersion.lookout(listener).is_finite()
			_tap(KEY_ESCAPE)
			for j in 2:await process_frame
			if not _check(stopped_here and not paused,"Pausing in air returns both feet before the page closes"):
				return false
			await _still_here(2.2)
			return _check(answers==was and moment.which==-1 and bird.position.is_equal_approx(visit.feet)
					and _still() and player._controls_enabled,"No reply escapes the journal")
		if seen_frame==0 and moment.age>.19:
			seen_frame+=1
			await _photo("ready")
		elif seen_frame==1 and delta.y>.126:
			seen_frame+=1
			await _photo("out")
		elif seen_frame==2 and part==0 and beyond>.108 and delta.y<.001:
			seen_frame+=1
			await _photo("step")
		elif seen_frame==3 and part==1 and delta.y>.08:
			seen_frame+=1
			await _photo("home")
	print("WREN ",k," arcs ",heights," distance ",beyond," phase ",moment.phase," reply ",answers-was)
	if not _check(k>=0 and heights[0]>.124 and heights[1]>.078 and beyond>.105 and can_walk
			and contact_ok and watching and _still(),"Two clear hops and an unbroken view"):return false
	await _still_here(.17)
	await _photo("song")
	return _check(answers==was+1 and voices.back()==k and moment.which<0,"One answering phrase, same visitor")


func _visit() -> bool:
	if not _fixture() or not await _reload():return false
	if not await _walk(OUT+[TURN,WATCH]):return false
	if not await _face_branch():return false
	if not _check(scene.album.slots.manual(1,"A little step"),"The optional moment accepts a manual page"):return false
	var original:=FileAccess.get_file_as_string(scene.album.slots.path(1))
	var at:Vector3=path.local_feet
	var stamp:float=clock.world_minutes
	if not await _reply(1.,false):return false
	if not _check(clock.world_minutes==stamp and not scene.trip.read().has("immersion"),"Looking never spends time or adds a record"):return false
	var old: WeakRef=weakref(day.immersion)
	if not scene.album.slots.activate(1) or not await _reload():return false
	if not _check(old.get_ref()==null and path.local_feet.distance_to(at)<.15 and not day.immersion.echo.phase==MATCH.Phase.HOP,
			"No old pose or response after a reload"):return false
	if not await _face_branch() or not await _reply(-1.,false):return false
	if not scene.album.slots.activate(1) or not await _reload():return false
	if not await _face_branch() or not await _reply(1.,true):return false
	return _check(FileAccess.get_file_as_string(scene.album.slots.path(1))==original and answers==2
			and clock.world_minutes==stamp,"Same old page and clock across two directions and an interruption")
