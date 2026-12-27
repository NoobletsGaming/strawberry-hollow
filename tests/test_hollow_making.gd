extends "res://tests/sandboxed_test.gd"
## Only the ordinary local meadow and its real save participants. The
## actor grants delivery at contact. Unloading mid-carry grants nothing.
const ROUNDS := preload("res://features/hollow/rounds/rounds.gd")
const GARDEN := preload("res://features/hollow/meadow/meadow_sim.gd")
const ORDER := preload("res://features/hollow/making/receipt.gd")
const MAKING := preload("res://features/hollow/making/workshop.gd")
const SPAN := preload("res://features/hollow/making/woven_bridge.gd")
const CUSTOM := [1,0,1,1]
const WARDROBE := preload("res://features/runner/appearance/runner_appearance.gd")

class Visit extends Node3D:
	var continue_story := true
	var trip := preload("res://features/hollow/morning/checkpoint.gd").new()

var clock: Node
var level: Visit
var garden: GARDEN
var rounds: ROUNDS
var kit: MAKING


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, why: String) -> bool:
	if ok:
		print("PASS: ",why)
	else:
		push_error("FAIL: " + why)
	return ok


func _run() -> void:
	clock = root.get_node("WorldClock")
	var hub := root.get_node("SaveHub")
	var scratch := OS.get_environment(SANDBOX_ENV)
	if not _check(DisplayServer.get_name() == "headless" and sandbox_problem(scratch,OS.get_user_data_dir()).is_empty()
			and is_inside(ProjectSettings.globalize_path(hub.app.dir),scratch)
			and is_inside(ProjectSettings.globalize_path(SaveScope.resolve(hub.worlds_dir)),scratch)
			and clock.save_path == "" and root.get_node("AdventureIdentity").is_selected("chibi"), "Disposable home"):
		quit(1)
		return
	var ticking := clock.is_processing()
	clock.set_process(false)
	var prior := WARDROBE.session_preset
	var ok: bool = await _check_build()
	if ok and _stock() and _windfall():
		ok = await _makers("jade",false)
		if ok:
			ok = await _makers("shaun",true)
	else:
		ok = false
	await _close()
	WARDROBE.session_preset = prior
	var identity := root.get_node("AdventureIdentity")
	if not identity.select_character("chibi"):
		ok = false
	clock.bind_adventure(identity.adventure_id())
	clock.set_process(ticking)
	print("HOLLOW_MAKING ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)


func _open(fresh := false) -> bool:
	level = Visit.new()
	root.add_child(level)
	var id := root.get_node("AdventureIdentity")
	if not level.trip.can_open(level):
		return _check(false,level.trip.problem)
	clock.bind_adventure(id.adventure_id())
	rounds = ROUNDS.new()
	var session := LivingWorld.open(level,&"act_i",null,true,[rounds])
	if not level.trip.mount(session):
		return _check(false,level.trip.problem)
	if fresh:
		var data := {"stage":"home", "chibi_id":id.chibi_id(), "home_adventure_id":id.home_adventure_id(),
			"took_dipper":false, "returned_with":0, "beads":[[1.76,0.6552,0.036],[2.21,0.55,0.026]],
			"gestures":{"climbed":true,"balanced":true,"swung":true,"stood_beside":true,"heard_elders":true},
			"deferred":true, "gathered":2, "spent":2, "seams":2, "helped":true, "delegated":true}
		if not _check(level.trip.read().is_empty() and level.trip._check(data).is_empty()
				and level.trip._store(data) and level.trip.sleep_to_morning(), "First morning"):
			return false
	elif not _check(level.trip.load_result == SaveLoad.Result.SAVE and level.trip.read().get("stage") == "morning",
			"Restore the saved morning"):
		return false
	garden = GARDEN.new()
	level.add_child(garden)
	if not _check(garden.bind_world_session(session) and rounds.begin(garden,level.trip), "Bind the real care rule"):
		return false
	kit = garden.making
	return true


func _close() -> void:
	if is_instance_valid(level):
		level.queue_free()
		await level.tree_exited
		await process_frame


func _reload() -> bool:
	if not _check(garden.flush(), "Settle the current state through SimRecord"):
		return false
	await _close()
	clock.load_saved()
	return _open()


class PaperBank extends Node3D:
	var _sound := AudioStreamPlayer3D.new()
	var seen: Array = []

	func _play(cue: String, at: Vector3) -> void:
		seen.append([cue,at,_sound.bus])


func _paper_bus() -> bool:
	var field := preload("res://features/hollow/trail/listening.gd").new()
	var bank := PaperBank.new()
	bank.add_child(bank._sound)
	root.add_child(bank)
	root.add_child(field)
	bank._sound.bus = &"Master"
	field.rustle(bank,Vector3.UP)
	field.rustle(bank,Vector3.RIGHT)
	field.stop()
	var ok := bank._sound.bus == &"Master" and not bank._sound.playing
	bank._sound.bus = &"Foley"
	field.rustle(bank,Vector3.LEFT)
	field.free()
	ok = ok and bank._sound.bus == &"Foley" and bank.seen == [
		["rustle",Vector3.UP,&"SFX"],["rustle",Vector3.RIGHT,&"SFX"],["rustle",Vector3.LEFT,&"SFX"]]
	bank.free()
	return _check(ok,"Both map turns and lesson route through SFX and release the original player")


func _receipts() -> bool:
	if not _paper_bus():
		return false
	var hand := ORDER.EMPTY.merged({"learned":0,"supplied":0,"collected":2,"cord_paid":2,
		"blueprint":true,"worked":6,"shared":13,"last":9,"due":9},true)
	var parsed: Dictionary = JSON.parse_string(JSON.stringify(hand))
	var normalized := ORDER.decode(parsed,10)
	if not _check(normalized == hand and ORDER.view(normalized,10,0.0,0).complete,
			"Six manual contacts finish a plain blueprint without reeds"):
		return false
	for forged in [{"schema":2},{"mask":16},{"collected":1.5},{"last":11},{"worked":7},{"shared":64},
			{"cord_paid":0},{"reeds_paid":1},{"mask":1},{"asked":8},{"due":10},{"flight":true}]:
		if not ORDER.decode(hand.merged(forged,true),10).is_empty():
			return _check(false,"Bad receipt accepted " + str(forged))
	var isolated := GARDEN.new()
	var world := SimWorld.new()
	isolated._world = world
	world.once(MAKING.CARE)
	world.once(ORDER.KEY)
	var id := world.spawn({MAKING.CARE:{}})
	var ok := not isolated.making.bind(isolated)
	world.add_component(id,ORDER.KEY,{"schema":2})
	ok = ok and not isolated.making.bind(isolated) and world.get_component(id,ORDER.KEY) == {"schema":2}
	isolated.free()
	return _check(ok,"Refuse missing or unreadable records without replacing them")


func _wait_minutes(minutes: int) -> bool:
	clock.advance_minutes(minutes)
	return garden.sync()


func _supply() -> bool:
	var home: int = garden.nursery.state().home_id
	var ticket := garden.nursery.begin(&"reeds",home,1)
	if not _check(ticket > 0 and not kit.can_carry(kit.BLUEPRINT,0,true) and garden.nursery.cancel(ticket),
			"Only one pair of hands"):
		return false
	ticket = kit.lift(kit.BLUEPRINT,0,true)
	if not _check(ticket > 0 and kit.carrying() and not kit.cancel(ticket+1)
			and not garden.nursery.begin(&"reeds",home,1) and not garden.plant(0)
			and kit.cancel(ticket) and not kit.deliver(ticket) and kit.state().cord == 2,
			"Putting the load down spends nothing"):
		return false
	return _check(not kit.can_carry(CUSTOM,0,false) and not kit.can_carry([0,0,2,0],0,false)
			and not kit.can_carry([0,0,0],0,false) and not kit.can_carry(kit.BLUEPRINT,1,false)
			and not kit.can_carry(kit.BLUEPRINT,2,false) and not kit.delegate() and not kit.place(0,true),
			"Keep the nest, satchel limit and correct order")


# The fixture holds time still. SaveScope suppresses identical writes
# and their signal. Invalidate only its in-memory encoding so the real
# write occurs without moving the simulation across a knot boundary.
func _interrupt_after_clock(timer: SaveParticipant, scope: SaveScope) -> Callable:
	timer._last_text = ""
	var revoke := func(p: SaveParticipant, ok: bool) -> void:
		if p == timer and ok:
			scope.authority = false
	timer.scope().written.connect(revoke,CONNECT_ONE_SHOT)
	return revoke


func _delivery() -> bool:
	if not _check(kit.upgrade() and not kit.upgrade() and kit.state().capacity == 4 and kit.state().cord == 1
			and kit.gather() and _wait_minutes(5) and not kit.state().ready and not kit.gather()
			and _wait_minutes(1) and kit.state().ready and kit.gather() and kit.state().cord == 3,
			"One cord widens the bag and a heap renews in six game minutes"):
		return false
	if not _check(not kit.can_carry(CUSTOM,1,false) and _wait_minutes(720) and garden.gather()
			and kit.state().cord == 4 and kit.state().reeds == 1 and not kit.gather()
			and not kit.can_carry(CUSTOM,0,true), "Only loose regrown reeds count"):
		return false
	var planned := CUSTOM.duplicate()
	var ticket := kit.lift(planned,1,false)
	planned[0] = 0
	if not _check(ticket > 0 and kit.carrying(),"Take one real bundle"):
		return false
	# Revoke authority between the clock and SimRecord writes. The same
	# in-memory transaction must survive retry without charging a second time.
	var scope: SaveScope = level.trip.scope()
	var timer: SaveParticipant = clock.get("_participant")
	var revoke := _interrupt_after_clock(timer,scope)
	var saved := kit.deliver(ticket)
	if timer.scope().written.is_connected(revoke):
		timer.scope().written.disconnect(revoke)
	var stopped := not scope.authority and kit.state().is_empty()
	scope.authority = true
	if not _check(stopped and not saved and garden.pending and not kit.state().supplied
			and not kit.deliver(ticket) and garden.flush(), "A failed delivery retries only the pending save"):
		return false
	var paid := kit.state()
	return _check(paid.supplied and paid.hazel_paid == 1 and paid.deck == CUSTOM and paid.lacing == 1 and not paid.blueprint
		and paid.cord == 1 and paid.cord_paid == 3 and paid.reeds == 0 and paid.reeds_paid == 1
		and garden.state().built and not kit.lift(kit.BLUEPRINT,0,true) and paid.next_piece == 0,
		"Frozen design, one debit, undisturbed nest")


# One fresh sandbox adventure per choice. Neither starts with a meadow.
# The only stock is two cords taken from the same regenerating heap.
func _makers(owner: String, entrust: bool) -> bool:
	await _close()
	var identity := root.get_node("AdventureIdentity")
	var prior := String(identity.home_adventure_id())
	if not identity.select_character(owner) or identity.home_adventure_id() == prior:
		return false
	WARDROBE.session_preset = owner
	if not _open(true) or not kit.learn() or not kit.gather() or not _wait_minutes(6) or not kit.gather():
		return false
	var ticket := kit.lift(kit.BLUEPRINT,0,true)
	if not ticket or not kit.deliver(ticket) or not await _reload() or garden._meadow or kit.state().next_piece != 0:
		return false
	var at := garden._world.tick
	if entrust:
		# A clock save succeeds, but the promise cannot be written yet.
		var scope: SaveScope = level.trip.scope()
		var timer: SaveParticipant = clock.get("_participant")
		var revoke := _interrupt_after_clock(timer,scope)
		var saved := kit.delegate()
		if timer.scope().written.is_connected(revoke):
			timer.scope().written.disconnect(revoke)
		var stopped := not scope.authority and kit.state().is_empty()
		scope.authority = true
		if not _check(stopped and not saved and garden.pending and not kit.state().delegated
				and not kit.place(0,false) and not kit.delegate() and garden.flush() and kit.state().delegated,
				"Only retry can publish the interrupted commission"):
			return false
		if not await _reload() or not _wait_minutes(35) or not await _reload():
			return false
		var pending := kit.state()
		if not _check(not pending.complete and pending.delegated and pending.next_piece == 5
				and pending.worked == 0 and pending.shared == 0 and pending.finished_at == -1
				and is_equal_approx(pending.progress,5.0/6.0) and not kit.place(5,true)
				and not kit.delegate() and _wait_minutes(1), "Last knot still belongs to Briar"):
			return false
	else:
		for i in 5:
			if not kit.place(i,false) or kit.place(i,true):
				return false
		if not await _reload() or not _wait_minutes(36) or kit.state().complete or kit.state().next_piece != 5 \
				or not kit.place(5,false):
			return false
	if not kit.state().complete or not await _reload():
		return false
	var done := kit.state()
	var paid := kit._read()
	return _check(done.complete and done.finished_at == at+36 and done.delegated == entrust and done.shared == 0
		and done.worked == (0 if entrust else 6) and paid.asked == (at if entrust else -1)
		and paid.last == (-1 if entrust else at+36) and done.placed == 4 and done.knots == 2
		and done.blueprint and done.capacity == 2 and done.cord == 0 and done.cord_paid == 2
		and done.reeds_paid == 0 and not kit.place(5,true) and not kit.delegate() and kit._read() == paid,
		"Only the chosen maker finishes, once, on the recorded tick")


# A damaged snapshot must be refused, never repaired in place.
func _stock() -> bool:
	var isolated := GARDEN.new()
	var world := SimWorld.new()
	isolated._world = world
	world.once(MAKING.CARE)
	world.once(ORDER.KEY)
	var receipt := ORDER.EMPTY.merged({"learned":0,"supplied":0,"collected":2,"cord_paid":2},true)
	var id := world.spawn({MAKING.CARE:{},ORDER.KEY:receipt})
	var ok := not isolated.making.bind(isolated) # Two cords, no heap and no meadow.
	world.tick = 720
	world.once(GARDEN.MEADOW)
	world.once(GARDEN.SITES[0])
	isolated._meadow = world.spawn({GARDEN.MEADOW:{"built":0,"material":0,"seeds":5}})
	world.set_field(id,ORDER.KEY,&"supplied",720)
	world.set_field(id,ORDER.KEY,&"mask",1)
	world.set_field(id,ORDER.KEY,&"reeds_paid",1)
	ok = ok and isolated.making.bind(isolated) # Two gatherings, one sowing, nest and woven deck.
	world.set_field(isolated._meadow,GARDEN.MEADOW,&"material",1)
	var snapshot := world.to_data()
	ok = ok and not isolated.making.bind(isolated) and snapshot == world.to_data()
	isolated.free()
	return _check(ok,"Refuse an unearned cord or a second claim on a spent bundle")


func _check_build() -> bool:
	if not _receipts() or not _open(true) or not await _reload():
		return false
	if not _check(not garden._world.has_happened(ORDER.KEY) and not kit.state().learned and kit.state().cord == 0
			and garden.gather() and kit.state().cord == 1 and kit.gather() and not kit.gather()
			and not kit.can_carry(kit.BLUEPRINT,0,true) and kit.learn() and not kit.learn() and garden.build(),
			"Legacy morning, normal seeds and reeds, one taught pattern") or not _supply():
		return false
	var old := kit
	var ticket := kit.lift(kit.BLUEPRINT,0,true)
	if not _check(ticket > 0 and _wait_minutes(31) and kit.carrying(),"A deliberate pause keeps the load") or not await _reload():
		return false
	if not _check(not old.deliver(ticket) and not kit.deliver(ticket) and not kit.carrying()
			and not kit.state().supplied and kit.state().cord == 2,"Loading never delivers an abandoned bundle") \
			or not _delivery():
		return false
	if not _check(not kit.place(1,false) and kit.place(0,false) and not kit.place(0,true) and kit.place(1,true)
			and _wait_minutes(24) and kit.state().next_piece == 2 and kit.state().shared == 2,
			"Time alone never grants permission") or not await _reload():
		return false
	if not _check(kit.state().next_piece == 2 and kit.state().cord == 1 and kit.delegate()
			and not kit.delegate() and not kit.place(2,false), "Resume and explicitly entrust the remaining work"):
		return false
	var started := garden._world.tick
	if not _check(_wait_minutes(5) and kit.state().next_piece == 2 and is_equal_approx(kit.state().progress,5.0/6.0)
			and _wait_minutes(1) and kit.state().next_piece == 3 and _wait_minutes(17)
			and kit.state().knots == 1 and not kit.state().complete, "Each promised piece needs all six ticks") \
			or not await _reload():
		return false
	if not _check(kit.state().knots == 1 and level.trip.sleep_to_morning(true) and garden.sync()
			and kit.state().complete and kit.state().finished_at == started+24,"Briar ties the last knot during sleep") \
			or not await _reload():
		return false
	var built := kit.state()
	if not _check(built.complete and built.delegated and built.knots == 2 and built.placed == 4 and built.deck == CUSTOM
			and built.next_piece == -1 and built.shared == 2 and built.cord == 1 and built.reeds == 0
			and not kit.delegate() and not kit.place(5,false), "Keep the whole crossing and both makers"):
		return false
	level.trip.disable()
	return _check(kit.state().is_empty() and not kit.gather(), "Replay has no authority")


# Feed known grounded physics samples separately from draw cadence. The
# private walking rehearsal checks actual controls and support on every bay.
func _steps_on(span: SPAN, start: int, end: int, interrupt := -999) -> void:
	var way := 1 if end >= start else -1
	for i in range(start,end+way,way):
		var feet := SPAN.LIP+Vector3(0.12,0.0,i*0.10)
		span.windfall.foot(feet,i != interrupt)
		if i%4 == 0:
			span.advance(0.10,feet,i != interrupt)


func _round_trip(span: SPAN) -> bool:
	var plan := {"supplied":true,"deck":CUSTOM,"lacing":1,"placed":4,"knots":1}
	span.setup()
	if not span.sync(plan) or span.walkable or is_instance_valid(span.windfall):
		return false
	plan.knots = 2
	if not span.sync(plan) or not span.walkable:
		return false
	var leaf := span.windfall
	var surface := leaf.mesh
	for i in 4:
		span.step(SPAN.anchor(i))
		span.advance(0.125,SPAN.anchor(i),true)
	_steps_on(span,33,84)
	_steps_on(span,83,-6)
	if leaf.phase != &"still" or leaf.position != leaf.resting:
		return false # Briar, a partial walk, or coming from the vine.
	_steps_on(span,-5,84,28)
	if leaf.phase != &"still":
		return false
	_steps_on(span,-5,84)
	if leaf.phase != &"stir":
		return false
	_steps_on(span,83,39)
	if leaf.phase != &"riding" or leaf.position.y <= SPAN.LIP.y+0.10:
		return false
	_steps_on(span,38,-6,25)
	for i in 40:
		span.advance(0.125,SPAN.HOME,true)
	if leaf.phase != &"still" or not leaf.position.is_equal_approx(leaf.resting):
		return false
	_steps_on(span,-5,35)
	_steps_on(span,61,84)
	if leaf.phase != &"still":
		return false # A discontinuity must not connect two partial walks.
	_steps_on(span,-5,84)
	_steps_on(span,83,1)
	if leaf.phase != &"riding" or not span.sync(plan) or span.windfall != leaf:
		return false
	_steps_on(span,0,-6)
	_steps_on(span,-5,84)
	if leaf.phase != &"caught" or not leaf.position.is_equal_approx(leaf.tucked) \
			or leaf.mesh != surface or surface.get_surface_count() != 1:
		return false
	span.reset()
	if is_instance_valid(leaf):
		return false
	span.setup()
	return span.sync(plan) and span.windfall.phase == &"still" and span.windfall.position == span.windfall.resting


# Exercise only the visible walk on the remounted span. No story or save writes.
func _test_walk(span: SPAN, hz: int, passing: bool) -> bool:
	var hand := preload("res://features/hollow/making/bank_hand.gd").new()
	hand.actor = preload("res://features/hollow/council/craft/resident.gd").new()
	hand.actor.position = SPAN.BRIAR
	hand._bridge = span
	hand.testing = true
	var hits: Array[Vector3] = []
	var listen := func(at: Vector3, _strength: float): hits.append(at)
	span.creak.connect(listen)
	var dt := 1.0/hz
	var feet := SPAN.HOME
	var entered := false
	for i in hz*(3 if passing else 8):
		# Walk up to the lip after Briar enters. Stop just short of a player creak.
		if passing and i >= hz:
			feet = feet.move_toward(SPAN.LIP+Vector3.FORWARD*0.06,dt*2.5)
		span.advance(dt,feet,true)
		hand._test_step(dt,feet)
		entered = entered or SPAN._over(hand.actor.position)
		if not hand.testing:
			break
	span.creak.disconnect(listen)
	var ok := entered and not hand.testing and hand.actor.position.distance_to(SPAN.BRIAR) < 0.04 \
		and span.walkable and span.surface.collision_layer == 1 and span.bars.collision_layer == 0
	if passing:
		ok = ok and hits.is_empty() and not hand._second and feet.z > SPAN.LIP.z-0.1
	else:
		ok = ok and hand._second and hits.size() == 2
		for hit in hits:
			ok = ok and SPAN._over(hit) and absf(hit.z-SPAN.LIP.z-SPAN.BAY) < 0.24
	hand.actor.free()
	return _check(ok,"Briar's first seam at %d Hz, passing=%s" % [hz,passing])


func _windfall() -> bool:
	var span := SPAN.new()
	root.add_child(span)
	var ok := _round_trip(span)
	for hz: int in [8,60]:
		ok = ok and _test_walk(span,hz,false) and _test_walk(span,hz,true)
	span.free()
	return _check(ok,"Two connected walks tuck one leaf, interrupted trips and remounts do not")
