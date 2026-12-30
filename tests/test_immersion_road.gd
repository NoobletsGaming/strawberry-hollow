extends "res://tests/test_immersion_walk.gd"
## Exercise the real opening lifetime in both the headless suite and an
## isolated rendered session. Do not advance or unmute anything outside it.

func _road(should: bool, stamp: String) -> bool:
	var score = scene.score
	if not _check(score._in_woods!=should,stamp+" has a single soundscape"):
		return false
	if DisplayServer.get_name()=="headless":
		return _check(not score._birds and not score._truck and not score._trolley,"No headless players")
	for p in [score._birds,score._truck,score._trolley]:
		if not _check(is_instance_valid(p) and p.playing==should and not p.stream_paused and p.stream!=null,stamp+" "+p.name):
			return false
	return true


func _visit() -> bool:
	await _wait(.28)
	if not _check(scene.phase==&"ride","Opening ride") or not _road(true,"Ride"):return false
	scene._on_ride_finished()
	await _wait(.38)
	if not _check(scene.phase==&"arrival","Unpack at the house") or not _road(true,"Arrival"):return false
	if not _fixture() or not await _reload():return false
	if not _road(false,"Day from a page"):return false
	var old: WeakRef=weakref(scene.score)
	if not await _reload() or not _check(old.get_ref()==null,"Previous ride released") or not _road(false,"Second morning"):return false
	var score=scene.score
	scene.replay()
	await _wait(.28)
	if not _check(scene.phase==&"ride" and score==scene.score,"Same stage is usable again") or not _road(true,"Replay"):return false
	scene._on_ride_finished()
	await _wait(.25)
	if not _road(true,"Second arrival"):return false
	scene._start_bank()
	if not _road(false,"First instant in the woods"):return false
	await _wait(.35)
	return _road(false,"At the bank")
