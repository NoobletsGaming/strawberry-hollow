extends "res://tests/test_relationships_walk.gd"
## The other legacy home. Briar helped with the moss, but Chibi tied the
## last seam. Exercise interruptions against the real controls and save.

const TEACHER := Vector2(17.71, 31.05)


func _again() -> bool:
	return await _outside() and await _approach() and await _offer(true)


func _released() -> bool:
	return not day.armed and not day.briar_nest.handles() \
		and day.briar_nest._expression().is_empty() and day.briar_nest._twitch() == 0.0 \
		and scene.trip.briar_nest().is_empty()


func _visit() -> bool:
	if not _fixture():
		return false
	var prior: Dictionary = scene.trip.read()
	prior.delegated = false
	if not _check(prior.helped and scene.trip._check(prior) == "" and scene.trip._store(prior),
			"An old save with help gathering moss but Chibi’s own last knot") or not await _reload():
		return false
	if not await _walk(OUT + [Vector2(26.75, 31.16), GATE]) or not await _approach():
		return false
	if not await _line("Your knot’s still holding"):
		return false
	await _wait(0.44)
	var builder = day.maker.hand.actor
	var performer = day.route.moss.carry._partner
	var mouse = day.route.moss.mouse
	var attention = day.route.story.attending
	var expression: Dictionary = performer.idle_expression.call()
	if not _check(builder == day.route.moss.builder and builder == performer.actor \
			and expression.get("talk", 0) > 0.9 and expression.get("gaze", 0) > 0.9,
			"The original Briar looks at Chibi during her line"):
		return false
	if not _check(attention._by_nest and attention.active and attention._mode == &"listen" \
			and attention._focus.distance_to(builder.global_position + Vector3.UP * 0.666) < 0.04,
			"Chibi listens to Briar with her existing head and eye controls"):
		return false
	day.route.story.talk.say("Pip", "One moment.", 10.0, true)
	if not _check(performer.idle_expression.call().is_empty() and mouse.sleeping_twitch.call() == 0.0,
			"Another speaker takes precedence even before the next update"):
		return false
	await _wait(0.22)
	if not _check(_released() and day.route.story.talk.visible and not day.reply.visible and not attention._by_nest,
			"The friendship card gives way to ordinary dialogue"):
		return false
	day.route.story.talk.hush()
	if not await _again():
		return false
	var hud = scene.adaptive_actor.hud
	hud.set_menu_open(true)
	await process_frame
	await process_frame
	var folded: bool = hud.menu_open and paused and not day.reply.visible and not day.briar_nest.handles() \
		and not attention._by_nest and not attention._owns_face
	hud.set_menu_open(false)
	# Input immediately after closing the book must not select the old card.
	_tap(KEY_E)
	await _wait(0.32)
	if not _check(folded and not paused and _released() and not day.reply.visible,
			"The book can open, and closing it cannot spend a stale offer"):
		return false
	if not await _again():
		return false
	scene.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_tap(KEY_Q)
	if not _check(_released() and day.away and not day.reply.visible and not attention._by_nest,
			"Leaving the app releases the offer immediately"):
		return false
	scene.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	if not await _no_offer({}, "Returning focus is not another approach"):
		return false
	if not await _again():
		return false
	if not _check(scene.album.slots.manual(2, "By the red flower"), "Save beside an unanswered offer") \
			or not _check(scene.album.slots.activate(2), "Open the unanswered page") or not await _reload():
		return false
	if not _check(path.local_feet.distance_to(Vector3(MARK.x, 2.20, -MARK.y)) < 0.40,
			"Restore inside the original approach area"):
		return false
	_aim()
	if not await _no_offer({}, "Looking at the nest on restore never opens a visit"):
		return false
	if not await _again():
		return false
	# Test cancellation between two updates. A held command at the point
	# of acceptance already belongs to movement.
	player.set_touch_move(Vector2(0.6, 0.0))
	_tap(KEY_E)
	player.set_touch_move(Vector2.ZERO)
	if not _check(_released(), "Movement just before the reply invalidates it"):
		return false
	if not await _again():
		return false
	if not await _walk([TEACHER]):
		return false
	if not _check(_released() and day.maker.card.visible and day.maker.card.armed \
			and day.maker.card.first == "Ask Briar" and day.maker.card.second == "Where’s Pip?",
			"Step closer to reach both regular questions"):
		return false
	if not await _again():
		return false
	var before: int = clock.day
	clock.advance_minutes(1440.0)
	_tap(KEY_Q)
	if not _check(_released() and clock.day == before + 1 and day.garden.sim.sync(),
			"An offer cannot cross into a different day between input frames"):
		return false
	if not await _no_offer({}, "A new day does not start a visit underfoot") or not await _again():
		return false
	# Decline just the journey write in this disposable profile. Leave the
	# clock and simulation attached so the real save attempts its rollback.
	var scope: SaveScope = scene.trip.scope()
	var slot := scope._participants.find(scene.trip)
	if not _check(slot >= 0, "The active journey belongs to this private save scope"):
		return false
	scope._participants.remove_at(slot)
	_key(KEY_E, true)
	scope._participants.insert(slot, scene.trip)
	await _wait(0.38)
	var intact: bool = scene.trip.briar_nest().is_empty() and day.reply.visible and not day.armed \
		and day.reply.message.contains("Couldn’t save") and day.briar_nest.handles()
	_key(KEY_E, false)
	if not _check(intact, "A failed save leaves both choices up and cannot repeat a held press") \
			or not await _offer(true):
		return false
	_pad(JOY_BUTTON_B)
	attention = day.route.story.attending
	var heard := {"last_day": int(clock.day), "response": "listen"}
	if not _check(scene.trip.briar_nest() == heard, "Pad B listens on the new approach"):
		return false
	var seen := false
	var turned := false
	for tick in ceili(1.5 / dt):
		await physics_frame
		scene.advance(dt)
		var flick: float = day.route.moss.mouse.sleeping_twitch.call()
		turned = turned or day.route.moss.mouse._ears[0].rotation.z > 0.55
		if flick > 0.45:
			seen = seen or (day.briar_nest.busy() and day.reply.visible and not day.armed \
				and attention._by_nest and attention._focus.distance_to(day.route.moss.mouse.eyes.global_position) < 0.10)
	if not _check(seen and turned and await _line("I stay for that second snore."),
			"The visible ear flicks while both friends listen, before Briar shares her reason for staying"):
		return false
	if not await _outside():
		return false
	if not _check(scene.trip.briar_nest() == heard and player._controls_enabled and not day.reply.visible \
			and not attention._by_nest and not attention._owns_face,
			"Walking off after choosing keeps the answer"):
		return false
	if not scene.album.slots.activate(2) or not await _reload():
		return false
	return _check(clock.day == before and scene.trip.briar_nest().is_empty() and not scene.trip.read().delegated,
		"Rewinding the page restores Chibi’s knot and the unanswered visit")
