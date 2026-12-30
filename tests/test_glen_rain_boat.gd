extends "res://tests/test_glen_rain_visit.gd"
## Leave during a fold, while racing and in the middle of a greeting. One
## return, one illustration and two different banks, in the original save.
var first_stamp := []

func _fold(preview: bool) -> bool:
	if not await _at_work("fold_skiff"):
		return false
	var game = glen.rain.play
	await _snap("paper")
	await _answer_on(KEY_D)
	await _answer_on(KEY_E)
	if not _check(game.stage==ACT.EMBLEM,"Choose a flower on the paper"):
		return false
	await _answer_on(KEY_D)
	await _snap("stamp")
	await _answer_on(KEY_E)
	if game.stage==ACT.COLOUR:
		await _answer_on(KEY_D)
		await _snap("ink")
		await _answer_on(KEY_E)
	for i in 4:
		if not _check(game.stage==ACT.FOLD and game.paper.folds==i,"Next crease "+str(i)):
			return false
		await _answer_on(KEY_E,.49)
		await _snap("crease"+str(i))
		if not _check(game.hands!=null and game.hands.contact(0)<.011 and game.hands.contact(1)<.011,
			"Both palms on the paper "+str(i)):
			print("Fold gaps ",game.hands.contact(0)," / ",game.hands.contact(1))
			return false
		if i==2 and preview:
			if not await _leave_rain():
				return false
			return _check(game.hands==null and _rain().cast<0 and _rain().mark.is_empty() and MARKS.pages(_garden()).is_empty(),
				"No abandoned boat or duplicate from a cancelled fold")
	await _beat(.14)
	if not _check(game.stage==ACT.READY and game.paper.amount>=1.0,"Four creases, no launch yet"):
		return false
	await _answer_on(KEY_E,.46)
	await _snap("off")
	if not _check(game.stage==ACT.CAST and _rain().cast<0,"Wait until the keel reaches water"):
		return false
	await _beat(.96)
	start = _rain().cast
	await _snap("current")
	return _check(start==_garden().minute and game.stage==ACT.TRACK and game.hands==null and _rain().mark[2]==1 and W.under_way(_garden()),
		"Launch my own pattern on this clock")

func _time_at(t: float,code: String) -> void:
	clock.world_minutes = float(start)+1.0+t*(W.TOW-1)
	await _beat(.14)
	await _snap(code)

func _course() -> bool:
	first_stamp = _rain().mark.duplicate()
	await _time_at(.09,"crest")
	await _answer_on(KEY_E,.28)
	if not _check(glen.rain.race.lap==1,"A little puff, no extra trip"):
		return false
	await _time_at(.171,"root")
	var pos: Vector3 = glen.rain.boat.position
	var t: float = glen.rain.race.phase
	if not _check(absf(t-.171)<.0001 and pos.z< -3.7 and pos.z> -4.68,"On the water under the arch"):
		return false
	if not await _leave_rain() or not glen.flush() or not await _reload():
		return false
	await _spot(HOLLOW.WATCH,-1.62)
	var at: Vector3 = glen.rain.boat.position
	if not _check(at.distance_to(pos)<.011 and absf(t-glen.rain.race.phase)<.0001 and _rain().mark==first_stamp 		and W.under_way(_garden()) and glen.rain.boat.visible,"The same voyage after a reload"):
		print("RESTORE ",pos," / ",at," time ",glen.rain.race.phase," / ",t," ",_rain().mark)
		return false
	if not await _at_work("read_wake"):
		return false
	await _time_at(.27,"arrival")
	await _time_at(.48,"arc")
	await _time_at(.693,"passenger")
	await _time_at(.81,"tow")
	await _time_at(1.0,"home")
	if not _check(glen.rain.beetles.visible and glen.rain.frog.visible and W.waiting(_garden()) and _rain().sketch.is_empty(),
		"After all this time, still waiting for me"):
		return false
	return await _leave_rain()

func _sample_dive(t: float) -> void:
	# Count all physics ticks including the waits required by input. A late
	# sample must never be mistaken for a visit committed before impact.
	for i in 85:
		var needed: float = t-glen.rain.play.age
		if needed<.04:
			break
		scene.advance(minf(.04,needed))
	await _wait(.021)

func _welcome(side: int,preview: bool) -> bool:
	if not await _at_work("welcome_skiff"):
		return false
	await _snap("boat")
	await _answer_on(KEY_E,.4)
	await _snap("step")
	await _beat(.84)
	await _snap("sniff")
	if preview:
		if not await _leave_rain():
			return false
		return _check(W.waiting(_garden()) and _rain().sketch.is_empty() and glen.rain.frog.visible,
			"After stepping away the same greeting can be seen")
	await _sample_dive(1.92)
	await _snap("up")
	await _sample_dive(2.33)
	await _snap("jump")
	if not _check(glen.rain.play.age<2.48 and _rain().cast>=0,"No visitor collected before the splash"):
		return false
	await _sample_dive(2.62)
	await _snap("plash")
	if not _check(_rain().cast<0 and _rain().visits[side]==_garden().minute and _rain().sketch==first_stamp,
		"One little boat in the family book"):
		return false
	await _beat(1.04)
	await _snap("swim")
	await _beat(1.49)
	if not await _leave_rain():
		return false
	var entries := MARKS.pages(_garden())
	return _check(entries.size()==1 and entries[0].code.ends_with(":1") and not glen.rain.boat.visible and R.valid(_garden()),
		"Recognised the acorn cup")

func _bank(side: int) -> bool:
	if not await _at_work("help_shape"):
		return false
	await _snap("site")
	await _answer_on(KEY_E,1.24)
	await _snap("shape")
	if not _check(_rain().bank[side]<0,"Wait until work on the bank is done"):
		return false
	await _beat(1.44)
	await _snap("finished")
	if not _check(_rain().bank[side]>=0 and R.valid(_garden()) and glen.rain.beetles.visible,
		"The helpers leave their mark"):
		return false
	return await _leave_rain()

func _splash() -> bool:
	if not await _at_work("play_splash"):
		return false
	var original := _rain().duplicate(true)
	var guest = glen.rain.frog
	await _snap("beach")
	for turn in 3:
		await _answer_on(KEY_D)
		await _answer_on(KEY_E,.16)
		if not _check(not glen.rain.skipper.quiet() and guest.visible,"A reply to the ripple"):
			return false
		await _beat(.34)
		await _snap("skip"+str(turn))
		await _beat(1.89)
		if not _check(glen.rain.skipper.quiet() and glen.rain.frog==guest,"Only one returning frog"):
			return false
	if not await _leave_rain():
		return false
	return _check(original==_rain() and not glen.rain.skipper.visible and not guest.visible,"A free game, no hidden chore")

func _visit() -> bool:
	if not await _ready_paper() or not await _fold(true) or not await _fold(false) or not await _course():
		return false
	if not await _welcome(0,true) or not await _welcome(0,false) or not await _bank(0) or not await _splash():
		return false
	await _spot(HOLLOW.LOOK,1.42)
	if not await _fold(false):
		return false
	await _time_at(1.0,"quick")
	if not await _leave_rain() or not await _welcome(1,false) or not await _bank(1):
		return false
	var note: String = MARKS.pages(_garden())[0].code
	if not glen.flush() or not await _reload():
		return false
	await _spot(HOLLOW.TURN,PI)
	return _check(_rain().bank[0]>=0 and W.rooted(_garden()) and _rain().sketch==first_stamp and
		MARKS.pages(_garden()).size()==1 and MARKS.pages(_garden())[0].code==note and
		MARKS.notes(glen,_garden(),true).size()==3 and R.valid(_garden()),
		"Both branches, one old drawing and three surveyed places after reloading")
