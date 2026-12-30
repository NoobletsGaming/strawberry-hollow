extends "res://tests/test_glen_rain_visit.gd"
## Fingers, not a timer, commit a change. The banks share the original
## adventure clock and one pour. No extra cuttings or duplicate drawings.
const BANK := W.SILL
const KNEEL := preload("res://features/hollow/glen/rain/sill_play.gd")
var _without_planting: Dictionary = {}
var _worst_gap := .0

func _approach_bank(side: int) -> void:
	if side==0:
		await _spot(HOLLOW.WATCH,-1.58)
	else:
		await _spot(HOLLOW.LOOK,1.51)

func _prepared_bank(side: int) -> bool:
	await _approach_bank(side)
	var stamp: Array = [side,_garden().selected,1,""]
	if not glen._commit("rain_launch",side,stamp):
		return _check(false,"Send a boat. "+glen._brief)
	var cast_at: int = _rain().cast
	clock.world_minutes = cast_at + W.TOW + .10
	await _beat(.23)
	if not glen._commit("rain_greet",side,cast_at) or not glen._commit("rain_bank",side):
		return _check(false,"Welcome it and prepare a bank. "+glen._brief)
	await _beat(.35)
	return _check(glen.rain.margins.visible and _rain().bank[side]>=0 and not _garden().has(BANK.KEY)
		and MARKS.pages(_garden()).size()==1 and R.valid(_garden()) and glen.rain.open_petals().is_empty(),"A shaped bank has no flower or print yet")

func _known_pockets() -> bool:
	if not await _ready_paper() or not await _prepared_bank(1) or not await _prepared_bank(0):
		return false
	_without_planting = _garden().duplicate(true)
	await _spot(HOLLOW.TURN,PI)
	await _beat(2.51)
	if not _check(glen._current.get("verb","")=="tend_sill" and glen._current.site==0 and not glen.busy(),
			"From the back step the seed offer appears before a second boat"):
		return false
	await _snap("a-pocket")
	var which: Dictionary = glen._current.duplicate()
	_tap(KEY_J)
	for i in 4:
		await process_frame
	if not _check(paused and not glen.busy() and not _garden().has(BANK.KEY),"The book leaves a seed unplanted"):
		return false
	_tap(KEY_ESCAPE)
	await _wait(.39)
	if not _check(not paused and glen._current==which and not _garden().has(BANK.KEY),
			"The same pocket is still offered on closing the book"):
		return false
	await _approach_bank(0)
	return true

func _turn_page_to(verb: String,code: String) -> bool:
	var cut = glen.rain.play.margin
	for i in cut.choices.size():
		var view: Dictionary = cut.choices[cut.cursor]
		if view.verb==verb and view.code==code:
			return true
		await _answer_on(KEY_D,.27)
	return _check(false,"Could not choose "+verb+" "+code+" from "+str(cut.choices))

func _inspect_hand(label: String,side: int) -> float:
	var p = glen.rain.play
	var hand: int = 1-side
	var error: float = p.hands.contact(hand)
	if p.age>=KNEEL.CONTACT and p.age<.75:
		_worst_gap = maxf(_worst_gap,error)
	print("FINGER ",label," side=",side," age=",p.age," at=",p.hands._contacts[hand],
		" goal=",p.margin._tip," shoulder=",p.hands._shoulders[hand]," head=",p.hands.gazing()," gap=",error)
	await _snap(label)
	return error

func _plant_one(side: int,line: String,cancel: bool) -> bool:
	if not await _at_work("tend_sill") or not await _turn_page_to(KNEEL.SOW,line):
		return false
	var p = glen.rain.play
	await _snap("choice"+str(side))
	if not _check(p.margin.side==side and glen.rain.open_petals().is_empty() and glen.rain.margins._choice==side and BANK.at(_garden(),side).is_empty(),
		"A preview in the right place without spending a seed"):
		return false
	await _answer_on(KEY_E,.28)
	await _inspect_hand("reach"+str(side),side)
	if not _check(p.stage==KNEEL.REACH and not p.saved and BANK.at(_garden(),side).is_empty(),"No planting before contact"):
		return false
	if cancel:
		return await _leave_rain() and _check(not _garden().has(BANK.KEY) and not glen.rain.margins.flowers[side].visible,
			"Returning to the path discards the preview")
	await _beat(.22)
	await _inspect_hand("seed"+str(side),side)
	if not _check(BANK.at(_garden(),side).get("line","")==line and p.saved and R.valid(_garden()),"One new dry seed in the furrow"):
		return false
	await _beat(.91)
	await _snap("dry"+str(side))
	await _answer_on(KEY_E)
	for item: Dictionary in p.margin.choices:
		if not _check(item.verb!=KNEEL.DUST,"No pollen from a seed"):
			return false
	return await _leave_rain()

func _drink() -> bool:
	await _spot(HOLLOW.LEAF)
	if not glen._commit("rain_bowl"):
		return false
	await _beat(.41)
	if not await _at_work("lean_leaf"):
		return false
	await _snap("full")
	await _answer_on(KEY_E,.23)
	if not _check(BANK.at(_garden(),0).wet==-1 and BANK.at(_garden(),1).wet==-1 and _rain().full,"Before leaning the two seeds stay dry"):
		return false
	await _beat(1.68)
	await _snap("spill")
	await _beat(1.08)
	await _snap("soak")
	await _beat(1.0)
	if not _check(BANK.at(_garden(),0).wet==_rain().pour and BANK.at(_garden(),1).wet==_rain().pour
		and _rain().wet==[6,6] and not _rain().full and glen.rain.play.water._watered==3,"One shared leafful runs to both plants"):
		return false
	if not await _leave_rain():
		return false
	var then: int = _rain().pour
	clock.world_minutes = then+4.25
	await _approach_bank(0)
	await _snap("shoots")
	if not _check(not BANK.ready(_garden(),0) and not BANK.ready(_garden(),1),"Half-grown stems are closed"):
		return false
	clock.world_minutes = then+BANK.UNFURL+.12
	await _beat(.41)
	await _snap("buds")
	return _check(BANK.ready(_garden(),0) and BANK.ready(_garden(),1),"Both flowers are ready")

func _first_print(side: int,just_look: bool) -> bool:
	if not await _at_work("tend_sill"):
		return false
	var p = glen.rain.play
	await _snap("petals"+str(side))
	await _answer_on(KEY_E,.21)
	if just_look:
		return await _leave_rain() and _check(BANK.print_at(_garden(),side).is_empty(),"An unfinished hum leaves the page blank")
	await _beat(.30)
	await _inspect_hand("touch"+str(side),side)
	await _beat(.89)
	await _snap("picked"+str(side))
	if not _check(p.saved and BANK.print_at(_garden(),side).line==BANK.at(_garden(),side).line and p.stage==KNEEL.RESULT,
		"An actual touch makes the first print"):
		return false
	return await _leave_rain()

func _carry_pollen() -> bool:
	if not await _at_work("tend_sill") or not await _turn_page_to(KNEEL.DUST,"1111"):
		return false
	await _snap("brush")
	await _answer_on(KEY_E,.55)
	if glen.rain.play.stage==KNEEL.CHECK:
		await _answer_on(KEY_E,.55)
	await _inspect_hand("dust",0)
	await _beat(.98)
	if not _check(_garden().brush=="1111" and glen.rain.play.saved,"Pollen on the real brush"):
		return false
	return await _leave_rain()

func _replace_cancel() -> bool:
	if not await _at_work("tend_sill") or not await _turn_page_to(KNEEL.SOW,"1111"):
		return false
	var prior: Dictionary = _garden().rain_garden.duplicate(true)
	await _answer_on(KEY_E)
	await _snap("decide")
	if not _check(glen.rain.play.stage==KNEEL.CHECK and _garden().rain_garden==prior,"Replanting asks first"):
		return false
	return await _leave_rain() and _check(_garden().rain_garden==prior and glen.rain.margins._choice<0,"After declining, keep the old flower")

func _pair() -> bool:
	if not await _known_pockets() or not await _plant_one(0,"1111",true) or not await _plant_one(0,"1111",false):
		return false
	await _approach_bank(1)
	if not await _plant_one(1,"0000",false) or not await _drink():
		return false
	if not await _first_print(0,true) or not await _first_print(0,false) or MARKS.pages(_garden()).size()!=1:
		return false
	if not await _carry_pollen():
		return false
	await _approach_bank(1)
	if not await _first_print(1,false) or not await _replace_cancel():
		return false
	var blooms: Array[Vector3] = glen.rain.open_petals()
	if not _check(blooms.size()==1 and blooms[0].is_equal_approx(HOLLOW.ORIGIN+glen.rain.margins.tip(1)),
		"The sunny flower is visible while the bell with no hum has closed"):
		print("HEARD ",blooms," ambient ",glen.ambient_status())
		return false
	var pages := MARKS.pages(_garden())
	# Eight world minutes also pass in the existing garden. Compare it
	# with the unplanted household at the same minute, not a frozen bed.
	if not _check(SHORE.G.advance(_without_planting,_garden().minute),"The control household ages normally"):
		return false
	for key in ["last_tag","ferry","beds","lines","house"]:
		if not _check(_without_planting[key]==_garden()[key],"Same "+key+" with and without the planting"):
			return false
	return _check(pages.size()==2 and pages[1].id=="glen_kept_rain_garden" and pages[1].code=="rain:garden:1111:0000"
		and R.valid(_garden()),"The paired drawing keeps both first flowers")

func _visit() -> bool:
	if not await _pair():
		return false
	if not _check(_worst_gap<.011,"Both hands reached the seed or flower with max. gap "+str(_worst_gap)):
		return false
	var prior: Dictionary = _garden().rain_garden.duplicate(true)
	if not glen.flush() or not await _reload():
		return false
	await _approach_bank(1)
	await _snap("back")
	return _check(_garden().rain_garden==prior and _garden().brush=="1111" and BANK.both(_garden()) and
		glen.rain.margins.flowers[1].visible and R.valid(_garden()),"Both prints and the living bank on the return walk")
