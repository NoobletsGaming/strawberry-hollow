extends "res://tests/test_immersion_walk.gd"
## A small response to something directly in front of her. Walk here on the
## existing path rather than turning Chibi or activating a bird in the test.

func _moment(_tag:String) -> void:
	pass


func _visit() -> bool:
	if not _fixture() or not await _reload():return false
	if not _check(not scene.bank._wisp.is_visible_in_tree() and scene.bank.control_restored,
			"The bank effect stays off inside the cottage"):return false
	if not await _walk(OUT+[TURN,Vector2(19.67,31.87),WATCH]):return false
	player.orient_camera_to(Transform3D(Basis(Vector3.UP,PI),Vector3.ZERO))
	await _wait(.51)
	var steps:=int(scene.footfalls.sounds.steps)
	if not _check(steps>7 and scene.footfalls.sounds.last==scene.footfalls.SMALL,"The footsteps change to moss outside"):return false
	if not _check(scene.gameplay_camera.current,"The walking lens returns outside"):return false
	var acting=scene.hollow.attending
	var face:Vector3=-scene.runner.global_basis.z.normalized()
	var at:Vector3=path.local_feet
	var peak:=0.
	var seen:=0
	var found:=false
	var seconds:=0.
	var before:=scene.album.notes.tracked as String
	for n in 1380:
		scene.advance(1./30.)
		seconds+=1./30.
		if acting._watching:
			seen+=1
			peak=maxf(peak,acting._pose.weight)
			var look:Vector3=path.to_local(acting._focus)
			if not look.is_finite() or look.distance_to(at)>7.6 or not acting.active:
				return _check(false,"The gesture followed a live visitor")
			if not found and acting._pose.weight>.42:
				found=true
				await _moment("look-up")
		elif found:
			break
		if n%90==0:await process_frame
	print("WREN attention ",seen," samples, ",seconds," s, peak ",peak," facing ",face)
	if not _check(steps==scene.footfalls.sounds.steps,"No footsteps during a glance towards the wrens"):return false
	if not _check(peak>.42 and seen>=9 and not acting._watching,"A brief turn toward the birds, then back to the path"):return false
	if not _check(face.dot(-scene.runner.global_basis.z.normalized())>.998 and path.local_feet.distance_to(at)<.024 and
			scene.gameplay_camera.current and before==scene.album.notes.tracked,"Looking leaves the walk, camera and current thought alone"):return false
	scene.hollow.talk.say("Pip","I wonder where they'll land.",5.)
	await _pass(2.5)
	if not _check(not acting._watching and not day.immersion.lookout(at).is_finite(),"A conversation takes precedence"):return false
	await _pass(3.0)
	await _moment("looking-back")
	if not await _walk([Vector2(20.7,31.38)]):return false
	return _check(not acting._watching and not acting._focus.is_finite() and not acting.active,"Walking releases the idle pose")
