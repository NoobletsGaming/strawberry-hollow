extends "res://tests/test_immersion_lantern_walk.gd"
## A rainy morning from the same village approach. A wing and a leaf
## exchange a bead. The pair can still fly and the player can still walk.
var _raised:=false
var _crossed:=false
var _landed:=false
var _aimed:=false
var _attachment:=.0
var _miss:=.0
var _first:=-1
var _held:=false


func _rain(seconds:float) -> void:
	var view=day.immersion
	var scenelet=view.shelter
	var bead=scenelet.drop
	for frame in ceili(seconds*45.):
		scene.advance(1./45.)
		_held=_held or not player._controls_enabled
		if scenelet.which<0:continue
		if _first<0:_first=scenelet.which
		var wren=view.birds[scenelet.which]
		if scenelet.cover>.54:
			var point:Vector3=view.lookout(path.local_feet)
			if point.is_finite() and point.distance_to(wren.transform*(wren.grip()*Vector3(0,.09,.20)))<.02:_aimed=true
		if not bead.visible:continue
		if bead.flight<0.:
			var joint=wren._wings[1-scenelet.which]
			var tip:=Vector3(.004 if scenelet.which==0 else -.004,-.105,.79)
			var here:Vector3=wren.transform*(wren._rig.transform*(wren._body.transform*(joint.transform*tip)))
			_attachment=maxf(_attachment,bead.point.distance_to(here-BANK.MARK+Vector3.UP*bead.radius*.68))
			_raised=true
		elif bead.flight<bead.SPAN:
			_crossed=true
		else:
			var u:float=(bead.flight-bead.SPAN)/bead.ROLL
			var slide:Vector3=bead.point-bead.surface(view.lights,u)
			_miss=maxf(_miss,Vector2(slide.x,slide.z).length())
			_landed=true
	await _wait(.04)


func _visit() -> bool:
	if not _fixture() or not await _reload() or not await _walk(OUT+[TURN,WATCH]):return false
	var bank=day.immersion
	var scenelet=bank.shelter
	await _rain(5.2)
	if not _check(scenelet.trips==0 and not scenelet.drop.visible,"The first dry morning has no borrowed rain"):return false
	if not await _when(26,484):return false
	var when:float=clock.world_minutes
	var before:Dictionary=scene.trip.read().duplicate(true)
	var talk=day.route.story.talk
	talk.say("Pip","Stay here a moment?",12.,true)
	await _rain(6.3)
	if not _check(scenelet.trips==0 and not scenelet.drop.visible,"Quiet under an active conversation"):return false
	talk.hush()
	_held=false
	await _rain(22.)
	print("WEATHER ",scenelet.trips," raised ",_raised," air ",_crossed," contact ",_landed," gaze ",_aimed,
			" wing error ",_attachment," leaf error ",_miss)
	if not _check(scenelet.trips==1 and _raised and _crossed and _landed and _aimed and not _held \
			and _attachment<.0001 and _miss<.0001 and scenelet.which<0 and not scenelet.drop.visible,
			"The wing sheds one bead and it finishes on the swaying heart"):return false
	if not _check(before==scene.trip.read() and when==clock.world_minutes and not glen.record.state.seen \
			and scene.album.slots.manual(1,"Rain by the willows"),"Just a moment without a saved requirement"):return false
	var old:WeakRef=weakref(scenelet.drop)
	if not scene.album.slots.activate(1) or not await _reload():return false
	bank=day.immersion
	scenelet=bank.shelter
	if not _check(old.get_ref()==null and scenelet.trips==0 and not scenelet.drop.visible and day.weather().drizzle>.88,
			"Reconstruct the shower without an airborne bead"):return false
	for i in 380:
		scene.advance(.05)
		if scenelet.drop.visible:break
	if not _check(scenelet.drop.visible and scenelet.which==_first,"Another patient visit under the same rain"):return false
	if not await _book():return false
	if not _check(not scenelet.drop.visible and scenelet.which<0,"No action continues under or after the journal"):return false
	if not await _walk([Vector2(20.64,30.05),WATCH]):return false
	if not await _when(28,484):return false
	await _rain(12.3)
	return _check(not scenelet.drop.visible and scenelet.trips==0 and player._controls_enabled,"Dry on the next clear day")
