extends "res://tests/test_relationships_walk.gd"
## Let the ordinary bridge work take Briar all the way to the stream and
## back. Only the workshop can assign the job and move the performer.


func _again() -> bool:
	return await _outside() and await _approach() and await _offer(true)


func _quiet() -> bool:
	return scene.trip.briar_nest().is_empty() and not day.briar_nest.busy() \
		and not day.briar_nest.handles() and day.briar_nest.attention().is_empty() \
		and day.briar_nest._expression().is_empty() and not day.reply.visible


func _visit() -> bool:
	if not _fixture() or not await _reload():
		return false
	var kit = day.maker.workshop
	var hand = day.maker.hand
	var original = hand.actor
	var start: Vector3 = original.position
	var saved: Dictionary = scene.trip.read()
	if not _check(kit.learn() and kit.gather(), "Learn the bridge pattern and gather the first cord"):
		return false
	clock.advance_minutes(6.0)
	if not _check(day.garden.sim.sync() and kit.gather() and kit.state().cord == 2,
			"The original workshop supplies the second cord"):
		return false
	if not await _walk(OUT + [Vector2(26.75, 31.16), GATE]) or not await _approach() or not await _offer(true):
		return false
	player.set_controls_enabled(false)
	_tap(KEY_E)
	var quiet := _quiet()
	player.set_controls_enabled(true)
	if not _check(quiet, "A movement lock vetoes acceptance immediately") or not await _again():
		return false
	# Hold the real ticket across the press, before the next UI update.
	var ticket: int = kit.lift(kit.BLUEPRINT, 0, true)
	if not _check(ticket > 0 and kit.carrying(), "Hands are busy carrying the bridge bundle"):
		return false
	_tap(KEY_Q)
	if not _check(_quiet() and kit.carrying() and kit.deliver(ticket) and kit.state().supplied,
			"Neither an answer nor a second debit can take the delivery"):
		return false
	if not await _again() or not _check(kit.delegate(), "Briar accepts the six remaining pieces"):
		return false
	_tap(KEY_E)
	if not _check(_quiet(), "The new work order wins before Briar takes her first step"):
		return false
	await _wait(1.5)
	if not _check(hand.away and day.route.moss.carry.bank_visit and hand.actor == original \
			and original.position.distance_to(start) > 0.5 and _quiet(),
			"The same builder leaves the nest for the bridge"):
		return false
	if not await _outside() or not await _approach():
		return false
	await _wait(6.5)
	if not _check(hand.away and _quiet() and scene.trip.read() == saved and player._controls_enabled,
			"A visit during the job does not summon a second builder"):
		return false
	if not await _outside():
		return false
	clock.advance_minutes(36.0 * SimWorld.TICK_MINUTES)
	if not _check(day.garden.sim.sync() and kit.state().complete and kit.state().delegated,
			"The real simulation finishes the commissioned bridge"):
		return false
	for tick in ceili(40.0 / dt):
		if not hand.away:
			break
		await physics_frame
		scene.advance(dt)
	await _wait(0.65)
	if not _check(not hand.away and not hand.testing and hand.available() and hand.actor == original \
			and original == day.route.moss.builder and original.position.distance_to(start) < 0.12 \
			and not day.route.moss.carry.bank_visit and _quiet(),
			"Briar returns under the bridge controller and settles at the original bed"):
		return false
	if not await _approach() or not await _line("My knot’s still holding") or not await _offer(true):
		return false
	var paid: Dictionary = kit.state()
	var now: float = clock.world_minutes
	var album: Array = glen.keepsakes()
	_tap(KEY_E)
	if not await _finished():
		return false
	return _check(kit.state() == paid and clock.world_minutes == now and glen.keepsakes() == album \
		and scene.trip.briar_nest() == {"last_day":int(clock.day), "response":"roof"} \
		and hand.actor == original and player._controls_enabled and not day.reply.visible,
		"A later joke changes only the friendship memory and leaves the workshop, clock and pages alone")
