extends "res://tests/test_glen_rain_reply.gd"
## An earned song opens the flower exactly as before. A print has first
## claim. Only a deliberate return to Look can elicit the three nods.
var _old_impression := {}
var _old_song := {}

func _at_note(_name: String) -> void:
	await process_frame

func _grow_two() -> bool:
	if not await _shape(1):
		return false
	for i in 2:
		var line := "1111" if i==0 else "0000"
		if not _check(glen._commit("sill_sow",i,[0,line]),"Plant "+line):
			return false
	if not glen._commit("rain_bowl") or not glen._commit("rain_moss") \
			or not glen._commit("rain_turn",-2) or not glen._commit("rain_tip",-2):
		return _check(false,"Offer one bowlful to both flowers")
	clock.world_minutes = _rain().pour+BANK.UNFURL+.12
	await _beat(.47)
	if not _check(BANK.ready(_garden(),0) and BANK.ready(_garden(),1),"Both margins are fully grown"):
		return false
	if not await _print(0) or not await _print(1):
		return false
	_old_impression = _garden()[BANK.KEY].duplicate(true)
	_old_song = _garden()[TUNE.KEY].duplicate(true)
	await _bank_place(0)
	if not await _at_work("tend_sill"):
		return false
	var work = glen.rain.play.margin
	if not _check(work._remember(_garden(),KNEEL.LOOK).is_empty(),
			"On the first day the flower keeps its old gesture"):
		return false
	await _answer_on(KEY_E,1.44)
	return _check(work._voiced.is_empty() and _same_prints(),"The first evening keeps the actual impressions") and await _leave_rain()

func _same_prints() -> bool:
	var d := _garden()
	return d.get(BANK.KEY)==_old_impression and d.get(TUNE.KEY)==_old_song \
		and d.brush=="" and R.valid(d)

func _return_day() -> bool:
	if not await _sleep_at_home() or not scene.album.capture(false,true) or not await _reload():
		return false
	if not _check(TUNE.earlier(_garden()) and _same_prints(),"Both prints and the tune return next morning"):
		return false
	await _bank_place(1)
	if not await _at_work("tend_sill"):
		return false
	var dew = glen.rain.play.margin
	if not _check(dew._remember(_garden(),KNEEL.LOOK).is_empty(),"A dew flower keeps its own habit") or not await _leave_rain():
		return false
	await _bank_place(0)
	if not await _at_work("tend_sill"):
		return false
	var p = glen.rain.play
	var hum = p.margin
	for action: String in [KNEEL.SOW,KNEEL.PRESS,KNEEL.DUST]:
		if not _check(hum._remember(_garden(),action).is_empty(),"No extra music for "+action):
			return false
	if not _check(hum._remember(_garden(),KNEEL.LOOK)=="210","Only the earlier song can be offered"):
		return false
	await _at_note("waiting")
	await _answer_on(KEY_E,.29)
	if not _check(hum._voiced=="2" and not p.saved and not glen.rain.still_for_visitors(),
			"First beat before going back"):
		return false
	if not await _leave_rain():
		return false
	if not _check(hum._voiced=="" and hum._drops==null and _same_prints(),"Step back withdraws all notes without changing the flower"):
		return false
	return true

func _silent_song() -> bool:
	if not await _at_work("tend_sill"):
		return false
	var hum = glen.rain.play.margin
	var was_enabled: bool = glen.sound._enabled
	glen.sound.set_enabled(false)
	_tap(KEY_E)
	var prior := ""
	var okay := true
	for i in 37:
		scene.advance(.04)
		if prior==hum._voiced:
			continue
		prior = hum._voiced
		if not _check(prior=="210".left(prior.length()) and not glen.rain.still_for_visitors(),
				"Visible answer follows the tune "+prior):
			okay = false
			break
		for voice: AudioStreamPlayer3D in hum._drops._voices:
			if not _check(not voice.playing,"Sound off leaves the ring silent"):
				okay = false
		await _at_note("nod"+str(prior.length()))
	await _at_note("after")
	glen.sound.set_enabled(was_enabled)
	if not _check(okay and prior=="210" and hum._answered and not glen.rain.play.saved and _same_prints(),
			"The third beat leaves both pages, brush and song unchanged"):
		return false
	return await _leave_rain()

func _peace_after_pause() -> bool:
	if not await _at_work("tend_sill"):
		return false
	var hum = glen.rain.play.margin
	await _answer_on(KEY_E,.28)
	if not _check(hum._voiced=="2" and is_instance_valid(hum._drops),
			"The flower has time for one note before the pause"):
		return false
	var source: Node3D = hum._drops
	paused = true
	await process_frame
	var quiet: bool = hum._drops==null and hum._voiced.is_empty() and hum._phrase.is_empty()
	for voice: AudioStreamPlayer3D in source._voices:
		quiet = quiet and not voice.playing
	paused = false
	await _beat(1.28)
	if not _check(quiet and hum._voiced.is_empty() and not hum._answered
			and _same_prints() and not glen.rain.play.saved, "No notes queue through an interrupted look"):
		return false
	return await _leave_rain()

func _late_song() -> bool:
	if not await _at_work("tend_sill"):
		return false
	var p = glen.rain.play
	var hum = p.margin
	_tap(KEY_E)
	if not _check(p.stage==KNEEL.REACH and hum._phrase=="210","Return after the first look"):
		return false
	# A long hitch may cross the end of the gesture, but the sound and
	# movement have to continue one note at a time.
	p.age = KNEEL.RELEASE+.04
	scene.advance(.042)
	if not _check(p.stage==KNEEL.REACH and hum._voiced=="2","A slow frame still has a first note"):
		return false
	await _beat(.22)
	if not _check(p.stage==KNEEL.REACH and hum._voiced=="21","The second note has its own motion"):
		return false
	await _beat(.65)
	if not _check(p.stage==KNEEL.RESULT and hum._voiced=="210" and _same_prints(),"Finish all three after the hitch"):
		return false
	return await _leave_rain()

func _visit() -> bool:
	if not await _music_visit() or not await _grow_two() or not await _return_day():
		return false
	return await _peace_after_pause() and await _silent_song() and await _late_song()
