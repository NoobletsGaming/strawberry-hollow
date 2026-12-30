extends "res://tests/test_glen_rain_visit.gd"
## Reach the worn bend using the live runner. Order matters. Walking past
## the leaves cannot grant a discovery. A sniff needs the real paper.
const PEEK := preload("res://features/hollow/glen/copselane/peek.gd")
const LEAVES := PEEK.WAY
const NOSE_BOOK := PEEK.S
const CLEAR_BEND := Vector2(97.10,-41.4)
const NOOK_PIN := "glen_maple_nook"
var prior_lines: Dictionary
var prior_stock: Array
var prior_brush: String
var before_skiff: Dictionary
var before_home: Dictionary
var first_peek := -1
var hand_error := .0
var page_error := .0

func _pins() -> int:
	var known: Array = glen.pins()
	var count := 0
	for mark: Dictionary in known:
		if mark.id==NOOK_PIN and mark.point.distance_to(LEAVES.point())<.001:
			count += 1
	return count

func _intact() -> bool:
	return _garden().lines==prior_lines and _garden().house.stock==prior_stock and _garden().brush==prior_brush \
		and _rain()==before_skiff and _garden().house==before_home and R.valid(_garden())

func _bend() -> bool:
	if not await _reach():
		return false
	await _ready_at(MAP.position_on(CLEAR_BEND),PI-.34)
	if not _check(_garden().river.east>=0 and _rain().found<0 and glen.rain.installed and \
			_pins()==0 and not _garden().has(NOSE_BOOK.KEY),"The maple path is available before finding a rain leaf"):
		return false
	prior_lines = _garden().lines.duplicate(true)
	prior_stock = _garden().house.stock.duplicate()
	prior_brush = _garden().brush
	before_skiff = _rain().duplicate(true)
	before_home = _garden().house.duplicate(true)
	await _snap("bend")
	if not await _follow(LEAVES.point(),.22):
		return false
	await _beat(.69)
	await _snap("tracks")
	print("TRACKS feet ",path.local_feet," mark ",glen._current," focus ",glen.busy())
	return _check(glen._current.get("verb","")==LEAVES.PEEK and _pins()==0 and not _garden().has(NOSE_BOOK.KEY)
		and _intact() and not glen.busy() and not glen.rain.nook.waking,"Following the track only offers a look")

func _look() -> bool:
	if not await _at_work(LEAVES.PEEK):
		return false
	await _snap("two")
	if not _check(not scene.album.slots.manual(4,"Before looking") and _pins()==0,"A preview cannot save a sighting"):
		return false
	await _answer_on(KEY_E,.48)
	if not _check(_pins()==0 and not _garden().has(NOSE_BOOK.KEY),"No sighting under a closed leaf") or not await _leave_rain():
		return false
	if not await _at_work(LEAVES.PEEK):
		return false
	await _answer_on(KEY_D,.25)
	await _answer_on(KEY_E,1.64)
	var p = glen.rain.play
	await _snap("prints")
	if not _check(p.stage==PEEK.PRINTS and p.saved and NOSE_BOOK.seen(_garden()) and _pins()==1
			and NOSE_BOOK.first(_garden()).is_empty() and _intact(),"The lifted leaf gives one pin and no animal memory"):
		return false
	first_peek = _garden().maple_walk.look
	return await _leave_rain()

func _dusk() -> bool:
	if clock.time_of_day<18.67:
		clock.advance_to_hour(18.67)
	await _beat(1.05)
	var d := _garden()
	return _check(NOSE_BOOK.awake(d) and glen.rain.nook.waking and not glen.busy(),
		"The clock wakes the leaf. The player can keep walking")

func _select_edge(which: int) -> bool:
	var p = glen.rain.play
	if p.peek.side!=which:
		await _answer_on(KEY_D,.31)
	return _check(p.stage==PEEK.LISTEN and p.peek.side==which and not p.saved, "Pick the near edge "+str(which))

func _wrong_edge() -> bool:
	if not await _at_work(LEAVES.PEEK):
		return false
	var p = glen.rain.play
	var correct := LEAVES.side(_garden())
	if not await _select_edge(1-correct):
		return false
	var before: Dictionary = _garden().get(NOSE_BOOK.KEY,{}).duplicate(true)
	await _answer_on(KEY_E,.89)
	await _snap("bare")
	await _beat(1.18)
	await _snap("rustle")
	return _check(p.stage==PEEK.LISTEN and p.peek.side==correct and p.peek._wrong and not p.saved
		and _garden().get(NOSE_BOOK.KEY,{})==before and _intact(),"Only moss, then a twitch and another try")

func _arm(which: int,label: String) -> float:
	var h = glen.rain.play.hands
	var error: float = h.contact(which)
	print("MAPLE ARM ",label," hand=",which," gap=",error," hand=",h._contacts[which],
		" reach=",h._shoulders[which]," target=",glen.rain.to_local(h._grips[which])," face=",h.gazing())
	return error

func _snout() -> bool:
	var p = glen.rain.play
	if p.mode=="" and not await _at_work(LEAVES.PEEK):
		return false
	var which := LEAVES.side(_garden())
	if not await _select_edge(which):
		return false
	await _answer_on(KEY_E,.53)
	await _snap("edge")
	hand_error = maxf(hand_error,_arm(1-which,"lift"))
	await _beat(.58)
	await _snap("hello")
	hand_error = maxf(hand_error,_arm(1-which,"hello"))
	await _beat(1.11)
	await _snap("open")
	return _check(p.stage==PEEK.BROWSE and glen.rain.nook.pages.visible and not p.saved
			and p.peek.packets.size()==prior_lines.size() and glen.rain.nook.hedgehog.visible,
			"An open flower book with one spread per family and no reward")

func _offer(code: String) -> bool:
	var p = glen.rain.play
	for attempt in p.peek.packets.size():
		if p.peek.packets[p.peek.packet]==code:
			break
		await _answer_on(KEY_A,.31)
	await _snap("book")
	return _check(p.peek.packets[p.peek.packet]==code and glen.rain.nook.pages.printed==code
		and not p.saved,"Offer the flower actually shown on the page")

func _touch_nose(code: String,hitch := false) -> bool:
	var p = glen.rain.play
	if not await _offer(code):
		return false
	await _answer_on(KEY_E,.36)
	if not _check(p.stage==PEEK.SHARE and not p.saved and not NOSE_BOOK.today(_garden()),"The book is moving. Still no contact"):
		return false
	await _snap("near")
	if hitch:
		scene.advance(1.51)
	else:
		await _beat(.38)
	await _wait(.05)
	var little = glen.rain.nook
	await _snap("touch")
	page_error = maxf(page_error,maxf(_arm(0,"flower"),_arm(1,"flower")))
	print("MEET ",p.peek.touch_gap," now ",p.peek._distance," elapsed ",p.peek._age," muzzle ",little.nose()," paper ",little.pages.transform*PEEK.PRESS.flower())
	if not _check(p.saved and not p.failed and p.peek._locked and p.peek.touch_gap<=.004
			and NOSE_BOOK.current(_garden()).get("code","")==code and NOSE_BOOK.today(_garden()) and _intact(),
			"The nose meets the petal and keeps its scent"):
		return false
	if not _check(not scene.album.slots.manual(4,"Still sniffing"),"No save in mid-gesture"):
		return false
	await _beat(.207)
	await _snap("scent")
	await _beat(.57)
	await _snap("listen")
	await _beat(1.36)
	await _snap("answer")
	return _check(p.stage==PEEK.ANSWER and _pins()==1 and not p.peek.answer.is_empty(),"One pin and a recognisable reply")

func _day_end() -> bool:
	if not await _leave_rain():
		return false
	await _beat(.58)
	var before: Dictionary = _garden().maple_walk.duplicate(true)
	if not await _at_work(LEAVES.PEEK) or not await _select_edge(LEAVES.side(_garden())):
		return false
	await _answer_on(KEY_E,2.01)
	await _snap("recognise")
	if not _check(glen.rain.play.stage==PEEK.FAMILIAR and not glen.rain.play.saved
			and _garden().maple_walk==before and _intact() and _pins()==1,"Another goodnight recalls the same flower"):
		return false
	if not await _leave_rain() or not await _follow(MAP.position_on(CLEAR_BEND),.34):
		return false
	await _snap("away")
	print("MAPLE HANDS ",hand_error," / ",page_error)
	return _check(_garden().maple_walk==before and not glen.busy() and not glen.rain.nook.pages.visible
			and _garden().maple_walk.look==first_peek and _intact() and hand_error<.019 and page_error<.019,
			"Back on the old path with no missing flowers, pages or materials")

func _visit() -> bool:
	if not await _bend() or not await _look() or not await _dusk():
		return false
	await _snap("stir")
	if not await _wrong_edge() or not await _snout():
		return false
	await _answer_on(KEY_E,.34)
	if not await _leave_rain() or not _check(NOSE_BOOK.first(_garden()).is_empty(), "Leaving before contact keeps only the tracks"):
		return false
	if not await _snout() or not await _touch_nose("1111"):
		return false
	return await _day_end()
