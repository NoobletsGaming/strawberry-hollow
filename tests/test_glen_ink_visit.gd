extends "res://tests/test_glen_river_visit.gd"
## Follow Chibi's samples to the actual lever. A hint, a picked flower
## and even a pool of juice confer no pigment before the hem is soaked.
const CORNER := preload("res://features/hollow/glen/colour_corner.gd")

func _station(kind: String) -> void:
	var point := CORNER.mark(kind)
	var look := point-CORNER.point(kind)
	look.y = 0
	await _ready_at(point,atan2(look.x,look.z))

func _ready_ink(label: String) -> bool:
	for i in 22:
		if glen.busy() and glen.colours.play.ready() and glen.card.armed:
			break
		await _beat(.14)
	return _check(glen.busy() and glen.colours.play.ready() and glen.card.armed,"Wait for "+label+" in "+str(glen.mode))

func _push_ink(label: String) -> bool:
	if not await _ready_ink(label):
		return false
	_tap(KEY_E)
	await _beat(.13)
	return true

func _finger(id: int, at: Vector2, down: bool, canceled := false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = id
	event.position = at
	event.pressed = down
	event.canceled = canceled
	root.push_input(event,true)

func _stroke_press(fraction: float, cancel: bool) -> bool:
	var actor = glen.colours.play
	var at: Vector2 = actor._start
	var axis: Vector2 = actor._axis
	if not _check(root.get_visible_rect().grow(-20).has_point(at) and axis.length()>=10.0,"Touch the live crossbar at %s along %s" % [at,axis]):
		return false
	_finger(3,at,true)
	var drag := InputEventScreenDrag.new()
	drag.index = 3
	drag.position = at+axis*fraction
	root.push_input(drag,true)
	await _beat(.105)
	if not _check(actor._finger == 3 and absf(actor.squeeze-fraction)<.02,"The handle follows "+str(fraction)):
		return false
	if cancel:
		await _snap("half")
	_finger(3,drag.position,false,cancel)
	await _beat(.33)
	if cancel:
		return _check(actor.stage == 1 and actor.squeeze == 0 and actor.ready(),"Releasing a partial stroke resets it")
	return _check(actor.stage == 2,"Drag to the bottom")

func _pick(kind: String, retry := false) -> bool:
	await _station(kind)
	await _snap(kind+"-ground")
	if not await _choose("gather_sprig",kind):
		return false
	await _beat(.43)
	await _snap(kind)
	if not await _ready_ink("pick "+kind):
		return false
	if retry:
		_tap(KEY_E)
		await _beat(.37)
		await _snap("sprig")
		if not await _cancel() or not _check(not glen.record.state.dyes.picked.has(kind),"Let the sprig go"):
			return false
		if not await _choose("gather_sprig",kind) or not await _ready_ink("again"):
			return false
		await _beat(.46)
	var screen: Vector2 = glen.pen.sites[0]
	_finger(2,screen,true)
	_finger(2,screen,false)
	await _beat(3.31)
	return _check(glen.record.state.dyes.picked.has(kind) and kind not in glen.pigments() and not glen.busy() \
			and player._controls_enabled,"The sample is in my pocket "+kind)

func _wet(kind: String, trial := false) -> bool:
	var feet: Vector3 = path.local_feet
	if not await _choose("dye_ribbon",kind):
		return false
	var actor = glen.colours.play
	if not await _ready_ink("tray"):
		return false
	if trial:
		await _snap("ready")
	if not await _push_ink("load"):
		return false
	await _beat(.22)
	if trial:
		await _snap("drop")
	if not await _ready_ink("pressed"):
		return false
	await _snap("grip-"+kind)
	var gap: Vector2 = actor.hands.gap()
	print("LEVER TOP ",gap," pose ",actor._body.global_position," scale ", actor._body.global_basis.get_scale())
	if not _check(gap.is_finite() and maxf(gap.x,gap.y)<.032 and actor.grip >= .99,"Palms on the grip at "+str(gap)):
		return false
	if trial:
		if not await _stroke_press(.49,true) or not await _stroke_press(.87,false):
			return false
	else:
		if not await _push_ink("squeeze"):
			return false
	if not await _ready_ink("cup"):
		return false
	gap = actor.hands.gap()
	print("LEVER DOWN ",gap)
	if not _check(actor.squeeze == 1.0 and maxf(gap.x,gap.y)<.032 and kind not in glen.pigments(),"Palms stay on the bar and juice alone earns nothing"):
		return false
	if trial:
		await _snap("cup")
	if not await _push_ink("dip"):
		return false
	await _beat(.64)
	await _snap("draw-"+kind)
	if not _check(actor.soak > .1 and actor.soak < .86 and kind not in glen.pigments(),"Wait for the last bit of colour"):
		return false
	if trial:
		if not await _cancel():
			return false
		return _check(not actor.hands.active() and not glen.colours.press._pool.visible and \
				not glen.colours.press._mash.visible and path.local_feet.distance_to(feet)<.035 and \
				kind not in glen.pigments() and glen.record.state.dyes.picked.has(kind),"Step back with the sample and no new colour")
	await _beat(1.23)
	await _snap("hem-"+kind)
	await _beat(2.13)
	return _check(kind in glen.pigments() and R.valid(glen.record.state) and player._controls_enabled \
			and not glen.busy() and not actor.hands.active() and path.local_feet.distance_to(feet)<.035,"The cloth carries "+kind)

func _across() -> bool:
	if not await _pick("bilberry",true):
		return false
	if not _check(glen._commit("meet_cress") and glen._commit("grow_crossing",-1,"1111"),"Follow a living crossing"):
		return false
	await _ready_at(MAP.overlook_pose(1).origin,PI*.5)
	if not _check(glen.record.state.river.east >= 0 and not glen.pins().any(func(n: Dictionary):return n.id == "glen_dye_press"),"No pin across the water for an unseen press"):
		return false
	await _station("dye_press")
	if not _check(glen.pins().any(func(n: Dictionary):return n.id == "glen_dye_press"),"See the press and keep its pin"):
		return false
	await _snap("awning")
	if not await _choose("seek_sprig","marigold"):
		return false
	if not _check(glen.record.state.dyes.seek == "marigold" and glen.thoughts().any(func(n: Dictionary):return n.id == "glen_follow_dye") \
			and not glen.pins().any(func(n: Dictionary):return n.id == "glen_marigold"),"A clue is not a sighting"):
		return false
	if not await _pick("marigold") or not await _pick("lilac"):
		return false
	await _station("dye_press")
	return _check(glen.record.state.dyes.seek == "" and glen.pigments().is_empty() \
			and glen.record.state.dyes.picked.size() == 3 and R.valid(glen.record.state),"Three sprigs, no dyes yet")

func _palette() -> bool:
	if not await _wet("bilberry",true):
		return false
	for kind: String in ["lilac","bilberry","marigold"]:
		if not await _wet(kind):
			return false
	if not await _choose("see_ribbons"):
		return false
	await _beat(.43)
	await _snap("rack")
	if not await _cancel() or not _check(glen.pigments() == CORNER.BOOK.KINDS and \
			glen.keepsakes().any(func(n: Dictionary):return n.code == "swatch:bilberry,marigold,lilac"),"The three samples make one illustrated page"):
		return false
	if not glen.flush() or not await _reload():
		return false
	await _station("dye_press")
	return _check(glen.pigments() == CORNER.BOOK.KINDS and glen.entries.size()==1 and glen._current.verb == "see_ribbons" \
			and glen.pins().any(func(n: Dictionary):return n.id == "glen_marigold"),"All three available after reload without duplicates")

func _visit() -> bool:
	return await _settle() and await _across() and await _palette()
