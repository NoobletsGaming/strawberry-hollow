extends "res://tests/test_glen_bank_walk.gd"
## Exercise a whole evening with the normal choices, including a safe
## cancellation and a refusal while busy. The optional clock shortcut
## is supplied by the journey and does not exist in the first release.
const E := preload("res://features/hollow/glen/evening.gd")

func _snap(_name: String) -> void:
	pass

func _mark(key: String) -> bool:
	var mark: Vector3 = glen.TWILIGHT.mark(key)
	path.at_mark(mark+Vector3.UP*.045,0)
	await _wait(.55)
	return _check(glen.zone.begins_with(key+"-") and path.grounded,"Reach "+key+" at "+str(path.local_feet)+" in "+glen.zone)

func _push(first := true) -> void:
	var tap := InputEventScreenTouch.new()
	tap.index = 6
	tap.position = (glen.card._take if first else glen.card._back).get_global_rect().get_center()
	tap.pressed = true
	root.push_input(tap,true)
	tap.pressed = false
	root.push_input(tap,true)

func _visit() -> bool:
	if not await _settle():
		return false
	if not await _mark("sluice") or not await _choose("divert") or not await _choose("slip","1111"):
		return false
	await _snap("stream")
	if not await _mark("lantern") or not await _choose("hood"):
		return false
	await _snap("hood")
	if not await _mark("pond") or not await _choose("pond"):
		return false
	for i in 44:
		scene.advance(.067)
	await _wait(.25)
	await _snap("frog")
	_push(false)
	await _wait(.4)
	if not _check(glen.record.state.evening.plunge >= 0 and not glen.busy(),"Remember a splash I watched"):
		return false
	var minute: float = clock.world_minutes
	var today: int = clock.day
	if scene.trip.has_method("rest_today"):
		if not glen._can_wait():
			print("REST BLOCK ", day.beat," ",day.rounds.service.state()," ",path.grounded," ",glen.breakfast_active()," ",day.garden.sim.pending)
		if not await _choose("dusk"):
			return false
		await _snap("wait")
		if not _check(glen.busy() and not scene.trip.rest_today(day,E.DUSK),"Clock refuses a direct request during a close-up"):
			return false
		_push(false)
		await _wait(.46)
		if not _check(clock.world_minutes == minute and not glen.busy(),"Leave the morning unchanged"):
			return false
		if not await _choose("dusk"):
			return false
		_push()
		await _wait(.5)
		var world: SimWorld = day.garden.sim._world
		if not _check(not glen.busy() and clock.day == today and floori(clock.world_minutes) == today*1440+1120 \
			and not glen._can_wait() and glen.record.state.minute == today*1440+1120 \
			and world.tick == floori((clock.world_minutes-world.start_minute)/SimWorld.TICK_MINUTES), "Touch confirms one same-day wait on the adventure clock"):
			return false
	else:
		if not _check(not glen._can_wait(),"A journey without a wait action stays on its natural clock"):
			return false
		clock.advance_minutes(today*1440 + 1120 - clock.world_minutes)
		await _wait(.5)
	await _snap("dusk")
	if not _check(glen.record.state.evening.pair == -1 and not glen.record.state.lines.has("3333"),"Skipping never claims the view"):
		return false
	if not await _mark("lantern") or not await _choose("lamp"):
		return false
	await _snap("lamp")
	_tap(KEY_Q)
	await _wait(.38)
	if not await _mark("still") or not await _choose("quiet"):
		return false
	for i in 240:
		scene.advance(.045)
		if glen.record.state.evening.pair >= 0:
			break
	await _wait(.51)
	await _snap("two")
	_tap(KEY_Q)
	await _wait(.39)
	if not _check(glen.record.state.evening.pair >= 0 and glen.record.state.lines.has("3333"),"I watched the wings together"):
		return false
	if not await _mark("fern") or not await _choose("spore"):
		return false
	await _snap("plant")
	if not _check(glen.flush() and not E.roost(glen.record.state),"A real spore was placed, with time to grow"):
		return false
	if not await _reload():
		return false
	var remembered: Dictionary = glen.record.state.evening
	if not _check(remembered.pair >= 0 and remembered.roost >= 0 and remembered.shaded and remembered.diverted and remembered.line == "1111","One book, two evenings, no lost actions"):
		return false
	clock.advance_minutes(13*60)
	if not await _mark("fern") or not await _choose("roost"):
		return false
	for i in 50:
		scene.advance(.06)
	await _wait(.4)
	await _snap("home")
	_tap(KEY_Q)
	await _wait(.37)
	return _check(E.roost(glen.record.state) and glen.twilight.wings.visible_count() == 2 and not glen.busy(), "Daylight keeps both silver visitors under the fern")
