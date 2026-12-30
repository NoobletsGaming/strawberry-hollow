extends "res://tests/test_glen_river_visit.gd"
## One squirrel, three physical leaves and a pattern earned only after the
## ribbon, paper and cloth have all opened. Includes a real touch and reload.
const VERGE := preload("res://features/hollow/glen/land/living_verge.gd")
const OAK := preload("res://features/hollow/glen/oak_grove.gd")

func _oak_press(label: String) -> bool:
	for i in 17:
		if glen.oak.play.wait <= 0 and glen.card.armed:
			break
		await _beat(.11)
	if not _check(glen.busy() and glen.oak.play.wait <= 0 and glen.card.armed,"Ready for "+label):
		return false
	_tap(KEY_E)
	await _beat(.12)
	return true

func _first() -> bool:
	await _ready_at(MAP.position_on(VERGE.GREET+Vector2(.75,.38)),PI*.4)
	if not _check(glen._commit("meet_cress") and glen._commit("river_chat",-1,"whistle"),"Cress points out a friend"):
		return false
	await _beat(.68)
	await _snap("maple")
	if not _check(glen.oak._installed and glen.oak.guest.visible and not glen.has_oak_stitch(),"A new visitor and no pattern"):
		return false
	if not await _choose("meet_hazel"):
		return false
	await _beat(.56)
	await _snap("sniff")
	if not await _oak_press("my sleeve"):
		return false
	await _beat(.78)
	await _snap("wave")
	if not await _oak_press("wave back"):
		return false
	await _beat(2.55)
	return _check(not glen.busy() and glen.record.state.hazel.met >= 0 and glen.record.state.hazel.first < 0,"She knows my wave")

func _tap_leaf(i: int) -> void:
	var touch := InputEventScreenTouch.new()
	touch.index = 1
	touch.position = glen.pen.sites[i]
	touch.pressed = true
	root.push_input(touch,true)
	touch.pressed = false
	root.push_input(touch,true)
	await _beat(.92)

func _search() -> bool:
	if not await _choose("find_acorn"):
		return false
	var play = glen.oak.play
	await _beat(.85)
	if not _check(play.can_pick() and glen.pen.sites.size() == 3 and glen.pen._ready_for_touch,"Three open choices"):
		return false
	for p: Vector2 in glen.pen.sites:
		if not _check(root.get_visible_rect().grow(-26).has_point(p),"Reachable leaf at "+str(p)):
			return false
	await _snap("rustle")
	_tap(KEY_D)
	await _beat(.08)
	if not _check(play.cursor == 1,"Cycle with D"):
		return false
	var answer: int = play.answer
	var wrong := (answer+1)%3
	await _tap_leaf(wrong)
	await _snap("surprise")
	if not _check(play.stage == 0 and play.opened.has(wrong) and not play.opened.has(answer),"Touch the wrong leaf. No penalty"):
		return false
	await _tap_leaf(answer)
	await _snap("under")
	if not _check(play.stage == 1 and glen.record.state.hazel.first < 0,"Peek before showing Hazel"):
		return false
	if not await _cancel() or not _check(glen.record.state.hazel.first < 0 and not glen.pen.visible,"Back out, leaves refold and nothing claimed"):
		return false
	await _beat(.61)
	if not await _choose("find_acorn"):
		return false
	await _beat(.66)
	if not _check(play.answer == answer,"The same leaf waits"):
		return false
	_tap(KEY_1+answer)
	await _beat(.88)
	if not _check(play.stage == 1,"Number keys point to the same place") or not await _oak_press("show Hazel"):
		return false
	await _beat(.57)
	var who = glen.oak.guest
	var paws: Array = who.paws()
	for i in 2:
		var point: Vector3 = who.acorn_frame()*Vector3((i*2-1)*who.ACORN_GRIP,0,0)
		if not _check(who._action == "find" and paws[i].distance_to(point) < .002,"Both paws on the acorn %s" % paws[i].distance_to(point)):
			return false
	await _snap("paws")
	await _beat(2.90)
	return _check(not glen.busy() and glen.record.state.hazel.first >= 0 and not OAK.BOOK.parcel(glen.record.state) \
			and glen.entries.all(func(e: Dictionary):return e.verb != "find_acorn"),"One game today, gift tomorrow")

func _post() -> bool:
	clock.advance_minutes(glen.G.DAY)
	await _beat(.35)
	var porch := OAK.GIFT.PORCH
	var spot := OAK.GIFT.APPROACH+Vector3.UP*.03
	await _ready_at(porch,PI)
	await _ready_at(porch+Vector3(0,.015,-.12),PI)
	var d: Dictionary = glen.record.state
	if glen.G.WALK.calling(d):
		if not _check(not glen.oak.gift.visible and not glen.oak.gift.offered(path.local_feet),"Pip has the whole doorstep"):
			return false
		if not glen._commit("skip"):
			return false
	glen.set_wearable_window(false)
	await _beat(.37)
	if not _check(not glen.oak.gift.visible,"A doorway transition hides the parcel"):
		return false
	glen.set_wearable_window(true)
	await _ready_at(Vector3(28.65,2.20,-37.85),PI)
	if day.rounds.armed and not _check(not glen.oak.gift.offered(path.local_feet),"Leave the snail and cups their existing controls"):
		return false
	await _ready_at(Vector3(28.65,2.21,-39.36),PI)
	if not _check(not glen.oak.gift.offered(path.local_feet),"Her door has priority"):
		return false
	for p: Vector3 in [Vector3(.04,0,.0),Vector3(-.72,0,.22),Vector3(-.55,0,.16),Vector3(-.14,0,.55)]:
		await _ready_at(porch+p+Vector3.UP*.03,PI*.32)
		if not _check(glen.oak.gift.offered(path.local_feet),"Room to approach the parcel at %s" % path.local_feet):
			return false
	await _ready_at(spot,-PI*.32)
	await _snap("doorstep")
	if not _check(glen.oak.gift.offered(path.local_feet),"The parcel waits within reach at %s free=%s active=%s" \
			% [path.local_feet,glen.breakfast._free(),glen.breakfast.active()]):
		return false
	if not await _choose("untie_oak"):
		return false
	await _beat(.55)
	await _snap("bow")
	if not await _oak_press("loosen the bow"):
		return false
	await _beat(.56)
	await _snap("ribbon")
	if not await _oak_press("open the paper"):
		return false
	await _beat(.58)
	await _snap("paper")
	if not await _cancel() or not _check(not glen.has_oak_stitch() and OAK.BOOK.parcel(glen.record.state),"Still wrapped when I come back"):
		return false
	await _beat(.37)
	if not await _choose("untie_oak"):
		return false
	for action: String in ["untie","paper","embroidered cloth"]:
		if not await _oak_press(action):
			return false
	await _beat(.72)
	await _snap("pawprints")
	await _beat(1.87)
	return _check(not glen.busy() and glen.has_oak_stitch() and not glen.oak.gift.visible and R.valid(glen.record.state) \
			and glen.keepsakes().any(func(p: Dictionary):return p.id == "glen_kept_oak"),"Briar can now weave the paw prints")

func _lunch() -> bool:
	if not glen.flush() or not await _reload():
		return false
	await _ready_at(MAP.position_on(VERGE.GREET+Vector2(.75,.38)),PI*.4)
	if not _check(glen.has_oak_stitch() and glen.oak.guest.visible,"The pattern and guest survive reload"):
		return false
	if not await _choose("invite_hazel") or not await _oak_press("a sunny patch") or not await _oak_press("lunchtime"):
		return false
	await _beat(2.54)
	clock.advance_minutes(posmod(720-int(glen.record.state.minute),glen.G.DAY))
	await _ready_at(OAK.GARDEN+Vector3(-.84,.015,.42),-PI*.27)
	await _snap("sunspot")
	if not _check(glen.oak.in_garden(glen.record.state) and glen.oak.guest.position.distance_to(OAK.GARDEN)<.01 \
			and glen.oak.guest.visible,"The same squirrel visits the flower beds"):
		return false
	if not await _choose("watch_hazel"):
		return false
	await _beat(.8)
	await _snap("lunch")
	if not await _cancel():
		return false
	clock.advance_minutes(121)
	await _beat(.9)
	return _check(not glen.oak.guest.visible and not glen.oak.in_garden(glen.record.state) and glen.has_oak_stitch() \
			and R.valid(glen.record.state),"Hazel goes home and the pattern stays")

func _visit() -> bool:
	return await _settle() and await _first() and await _search() and await _post() and await _lunch()
