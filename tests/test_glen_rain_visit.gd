extends "res://tests/test_glen_ferry_visit.gd"
## Every confirmation is real input and each cancellation gives back the
## original avatar, locked camera, clock and unspent materials.
const HOLLOW := MAP.RAIN
const W := SHORE.G.RAIN
const MARKS := preload("res://features/hollow/glen/rain/marks.gd")

const ACT := preload("res://features/hollow/glen/rain/regatta.gd")

func _ready_paper() -> bool:
	if not await _first():
		return false
	for key in ["rain_look","rain_tip","rain_bowl","rain_tip"]:
		if not glen._commit(key,0):
			return _check(false,"Prepare "+key+" "+glen._brief)
	await _spot(HOLLOW.WATCH,-1.6)
	return _check(_rain().lift[0]>=0 and _rain().lift[1]>=0 and MARKS.notes(glen,_garden(),true).size()==2,
		"Both landings afloat, just one discovered")

func _rain() -> Dictionary:
	return glen.record.state.rain

func _spot(at: Vector2,yaw := 0.0) -> void:
	await _ready_at(HOLLOW.point(at),yaw)

func _at_work(verb: String) -> bool:
	if not await _go(verb):
		return false
	await _beat(.19)
	return _check(glen.mode==verb and glen.rain.play.mode==verb and glen.rain.play.cooldown<=.0 and glen.card.armed,
		"Ready for "+verb)

func _leave_rain() -> bool:
	if not await _cancel():
		return false
	return _check(not glen.rain.scene and not glen.rain.play.tabs.visible and not glen.pen.visible and not glen.rain.desk.visible and glen.rain.play.hands==null,
		"No gestures, sheet or arrows left behind")

func _first() -> bool:
	if not await _reach():
		return false
	if not _check(MARKS.notes(glen,_garden(),true).is_empty() and MARKS.pages(_garden()).is_empty(),"No hints or keepsakes for a place we haven’t seen"):
		return false
	await _spot(HOLLOW.LEAF)
	return _check(glen.rain.installed and _rain().found >= 0 and _rain().sight==1 and MARKS.notes(glen,_garden(),true).size()==1,"Only the leaf goes on the map")

func _contact(label: String) -> void:
	var pose = glen.rain.play.hands
	if pose:
		for arm in 2:
			if pose._amounts[arm] > .999:
				_check(pose.contact(arm)<.011,"Palm rests on the "+label+" prop")
		print("HANDS ",label," contact ",pose.contact(0)," / ",pose.contact(1)," gaze ",pose.gazing()," pose ",pose._amounts)
	await _snap(label)

func _first_drop() -> bool:
	if not await _at_work("lean_leaf"):
		return false
	await _contact("hello")
	await _answer_on(KEY_E,.23)
	await _contact("start")
	if not _check(_rain().full and _rain().pour<0 and _rain().wet==[0,0],"No water spent before first contact"):
		return false
	if not await _leave_rain() or not await _at_work("lean_leaf"):
		return false
	await _answer_on(KEY_E,.79)
	await _contact("lean")
	if not _check(not _rain().full and _rain().wet==[3,3] and glen.rain.jet.visible,"The leaf drops exactly six measures"):
		return false
	await _beat(.61)
	await _contact("flow")
	await _beat(.83)
	await _snap("ponds")
	await _beat(1.51)
	await _snap("lift")
	if not _check(_rain().lift==[-1,-1] and glen.rain.play.saved,"Both are still fastened after a gentle split"):
		return false
	var hands := glen.rain.play.hands as Node
	await _answer_on(KEY_E,1.12)
	if not _check(glen.mode=="fill_leaf" and glen.busy() and hands==glen.rain.play.hands and not _rain().full,
			"One step to the bowl without an automatic refill"):
		return false
	return await _leave_rain()

func _threads() -> bool:
	var handles = glen.rain.handle
	for i in 2:
		var prev: Vector3 = handles._toggles[i].transform*Vector3(0,.085,0)
		for j in handles.PIECES:
			var link: Transform3D = handles._links[i*handles.PIECES+j]
			if prev.distance_to(link.origin-link.basis.y*.5)>.0002:
				return false
			prev = link.origin+link.basis.y*.5
		if prev.distance_to(glen.rain.rill.stone_grip(2*i-1))>.0002:
			return false
	return true

func _turn_stone() -> bool:
	await _spot(HOLLOW.STONE,-1.52)
	if not await _at_work("turn_pebble"):
		return false
	await _contact("stone")
	await _answer_on(KEY_D)
	await _contact("right")
	if not _check(_threads() and _rain().turn==0 and glen.rain.play.water.dial==1,"Only preview changes during a turn"):
		return false
	if not await _leave_rain() or not await _at_work("turn_pebble"):
		return false
	await _answer_on(KEY_A)
	await _answer_on(KEY_A)
	await _contact("left")
	await _answer_on(KEY_E,.88)
	if not _check(_threads() and _rain().turn==-2 and _rain().wet==[3,3],"Turning does not move yesterday’s water"):
		return false
	if not await _leave_rain() or not await _at_work("lay_wick"):
		return false
	await _contact("roll")
	await _answer_on(KEY_E,.62)
	await _contact("fingers")
	await _beat(.62)
	await _snap("unroll")
	await _beat(1.1)
	await _snap("across")
	if not _check(_rain().moss>=0 and W.split(_rain().turn,true)==[5,1],"A path for the smaller stream"):
		return false
	return await _leave_rain()

func _again() -> bool:
	await _spot(HOLLOW.LEAF)
	if not await _at_work("fill_leaf"):
		return false
	await _contact("bowl")
	await _answer_on(KEY_E,.41)
	await _contact("scoop")
	if not _check(not _rain().full,"Lifting the bowl spends nothing") or not await _leave_rain():
		return false
	if not await _at_work("fill_leaf"):
		return false
	await _answer_on(KEY_E,1.14)
	await _contact("high")
	await _beat(.71)
	await _contact("refill")
	if not _check(_rain().full and glen.rain.jet.visible,"The lip meets the leaf"):
		return false
	await _beat(1.50)
	await _contact("lower")
	await _beat(1.1)
	if not _check(glen.rain.bowl.transform.is_equal_approx(glen.rain.BOWL_HOME),"Bowl back on its own cushion"):
		return false
	await _answer_on(KEY_E,1.08)
	if not _check(glen.mode=="lean_leaf" and _rain().full and _rain().wet==[3,3] and glen.card.armed,
			"Carry on at the stalk without spending the water"):
		return false
	await _answer_on(KEY_E,1.81)
	await _snap("more")
	await _beat(1.95)
	await _snap("floating")
	if not _check(_rain().wet==[6,4] and _rain().lift[0]>=0 and _rain().lift[1]>=0 and R.valid(_garden()),"A different split fills both sides"):
		return false
	return await _leave_rain()

func _bath() -> bool:
	await _spot(HOLLOW.LAUNCH,-1.51)
	if not await _at_work("small_bath"):
		return false
	await _snap("toe")
	await _answer_on(KEY_E,.32)
	await _snap("wiggle")
	await _beat(.57)
	await _snap("bath")
	if not _check(_rain().look>=0 and MARKS.pages(_garden()).is_empty(),"The cup is remembered but the crossing has not happened"):
		return false
	return await _leave_rain()

func _visit() -> bool:
	if not await _first() or not await _first_drop() or not await _turn_stone() or not await _again() or not await _bath():
		return false
	var prior := _rain().duplicate(true)
	if not glen.flush() or not await _reload():
		return false
	await _spot(HOLLOW.LOOK,1.51)
	return _check(_rain().wet==prior.wet and _rain().look==prior.look and _rain().turn==prior.turn and
		_rain().lift==prior.lift and MARKS.notes(glen,_garden(),true).size()>=2 and glen.rain.wick.visible,
		"The same two landings and wick on the next visit")
