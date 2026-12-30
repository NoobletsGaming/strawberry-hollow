extends "res://tests/sandboxed_test.gd"
## A legacy journey at dawn. From there, walk, sow, look and sleep through
## the real viewport. Move only WorldClock to skip unwatched game hours.
const OPEN := preload("res://levels/act_i/opening.tscn")
const RECORD := preload("res://features/hollow/morning/journey_record.gd")
const PAGES := preload("res://features/hollow/journal/home_journal.gd")
const OUT := [Vector2(27,41.48), Vector2(27,39.54), Vector2(27,36.7)]
const BED := [Vector2(27,36.7), Vector2(27,39.62), Vector2(27,41.0), Vector2(26.61,42.4)]
const PLOTS := [Vector2(28.61,36.06), Vector2(29.19,33.97)]

var scene
var clock
var day
var grove
var player
var path
var owner := ""
var home := ""
var writes := 0
var dt := 1.0 / 60.0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, detail: String) -> bool:
	if ok:
		print("PASS: ", detail)
	else:
		push_error("FAIL: " + detail)
	return ok


func _run() -> void:
	clock = root.get_node("WorldClock")
	var hub := root.get_node("SaveHub")
	var identity := root.get_node("AdventureIdentity")
	var scratch := OS.get_environment(SANDBOX_ENV)
	if not _check(DisplayServer.get_name() == "headless" and sandbox_problem(scratch, OS.get_user_data_dir()).is_empty()
			and is_inside(ProjectSettings.globalize_path(hub.app.dir), scratch)
			and is_inside(ProjectSettings.globalize_path(SaveScope.resolve(hub.worlds_dir)), scratch)
			and root.get_node("GameSettings").settings_path_override == "" and clock.save_path == ""
			and identity.is_selected("chibi"), "Disposable character, world and clock"):
		quit(1)
		return
	dt = 1.0 / Engine.physics_ticks_per_second
	owner = identity.chibi_id()
	home = identity.home_adventure_id()
	var ticking: bool = clock.is_processing()
	clock.set_process(false)
	_open()
	var ok: bool = await _visit()
	if ok:
		ok = await _last_idle()
	if is_instance_valid(scene):
		scene.queue_free()
		await scene.tree_exited
	clock.set_process(ticking)
	for i in 5:
		await process_frame
	print("HOLLOW_JOURNAL ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)


func _open() -> void:
	scene = OPEN.instantiate()
	scene.automatic = false
	root.add_child(scene)
	current_scene = scene


func _fixture() -> bool:
	var record := {
		"stage": "home", "chibi_id": owner, "home_adventure_id": home,
		"took_dipper": false, "returned_with": 0, "beads": [[1.76,0.6552,0.036],[2.21,0.55,0.026]],
		"gestures": {"climbed": true, "balanced": true, "swung": true, "stood_beside": true, "heard_elders": true},
		"deferred": true, "gathered": 2, "spent": 2, "seams": 2, "helped": true, "delegated": true
	}
	var trip = scene.trip
	return _check(trip.enabled and trip.read().is_empty() and trip._check(record) == ""
		and trip._save_world() and trip._store(record) and not trip.remember(RECORD.blank_journal())
		and trip.sleep_to_morning() and not trip.read().has("journal"), "A pre-journal journey can still wake")


func _written(participant: SaveParticipant, _ok: bool) -> void:
	if participant == scene.trip:
		writes += 1


func _reload(expected: Dictionary) -> bool:
	scene.queue_free()
	await scene.tree_exited
	await process_frame
	clock.load_saved()
	_open()
	var facts: Dictionary = scene.trip.read()
	if not _check(scene.phase == &"hollow" and not scene._read_problem and scene.trip.load_result == SaveLoad.Result.SAVE
			and facts.get("stage") == "morning" and facts.chibi_id == owner and facts.home_adventure_id == home
			and not facts.took_dipper and facts.beads.size() == 2 and facts.gestures.swung and facts.gestures.stood_beside
			and facts.delegated and facts.seams == 2 and facts.spent == 2 and facts.has("journal") == (not expected.is_empty())
			and facts.get("journal", {}) == expected, "Reload the same owner, choices, seams and observed facts"):
		return false
	for field in RECORD.JOURNAL_INTS:
		if not expected.is_empty() and not facts.journal[field] is int:
			return _check(false, "Non-integer journal field on reload: " + field)
	day = scene.hollow.route.day
	grove = day.garden
	path = scene.hollow.route.traversal
	player = scene.adaptive_actor.player
	scene.trip.scope().written.connect(_written)
	await _wait(0.4)
	return _check(day.awake and is_instance_valid(grove) and grove.sim.enabled and path.grounded
		and player._controls_enabled and is_instance_valid(day.notebook) and day.notebook._active,
		"A playable morning with bound field notes")


func _wait(seconds: float) -> void:
	for i in ceili(seconds / dt):
		await physics_frame
		scene.advance(dt)


func _tap(key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = true
	root.push_input(event, true)
	event.pressed = false
	root.push_input(event, true)


func _walk(points: Array) -> bool:
	for point: Vector2 in points:
		var goal := Vector3(point.x,2.2,-point.y)
		var arrived := false
		for i in ceili(7.0 / dt):
			await physics_frame
			scene.advance(dt)
			var step: Vector3 = goal - path.local_feet
			if step.length() < 0.14:
				arrived = true
				break
			var move := step.normalized().rotated(Vector3.UP,-player._camera_yaw)
			player.set_touch_move(Vector2(move.x,move.z) * clampf(step.length(),0.26,0.68))
		player.set_touch_move(Vector2.ZERO)
		await _wait(0.42)
		if not arrived or not path.grounded:
			return _check(false, "Walk to %s stopped at %s" % [goal,path.local_feet])
	return true


func _work(point: Vector2, action: StringName, site: int) -> bool:
	if not await _walk([point]):
		return false
	if not _check(grove.site == site and grove.armed and grove._action == action, "Ready to %s at %d" % [action,site]):
		return false
	_tap(KEY_E)
	if not grove.hands.active or grove.hands.mode != action:
		return _check(false, "E must start " + str(action))
	for i in 23:
		if not grove.hands.active:
			break
		scene.advance(0.16)
	await _wait(0.36)
	return _check(not grove.hands.active and player._controls_enabled and not grove.watching,
		"Hands released after " + str(action))


func _focus(site: int) -> bool:
	if not grove.armed or grove.site != site or grove.watching:
		return _check(false, "Look closer unavailable at plot %d" % site)
	_tap(KEY_Q)
	await _wait(0.8)
	return _check(grove.watching and grove.site == site and scene.sequence_camera.current and not path.retry_enabled,
		"Q frames plot %d" % site)


func _leave() -> bool:
	_tap(KEY_Q)
	await _wait(0.4)
	return _check(not grove.watching and player._controls_enabled and path.retry_enabled
		and scene.gameplay_camera.current and day.notebook._line.is_empty(), "Step back and recover control")


func _quiet_look() -> bool:
	for i in 12:
		await _wait(0.4)
		if not grove.watching or grove.choices.message in [PAGES.FIRST,PAGES.LAST]:
			return _check(false, "Unexpected interruption or repeated words at plot %d" % grove.site)
	return true


func _page(thought: int, flower_id: int) -> bool:
	var before: Dictionary = scene.trip.read()
	var count := writes
	var fields: Dictionary = day.notebook.pages._fields
	var sheet: Control = day.notebook.pages.make_field_notes()
	var first := sheet.get_node("ThoughtOpening") as Label
	var last := sheet.get_node("ThoughtEnding") as Label
	var sketch := sheet.get_node("FieldSketch") as Control
	var shown := first.visible == (thought >= 1) and first.text == (PAGES.FIRST if thought >= 1 else "") \
		and last.visible == (thought == 2) and last.text == (PAGES.LAST if thought == 2 else "") \
		and sketch.accessibility_description.contains("two freckles") == (flower_id > 0)
	sheet.free()
	return _check(shown and scene.trip.page_in_meadow() and fields.flower_id == flower_id and fields.flower_pose == (5 if flower_id else -1)
		and not fields.pollen and not fields.knot and fields.seams == 0 and fields.stood_beside
		and scene.trip.read() == before and writes == count, "Read-only field notes for thought %d and root %d" % [thought,flower_id])


# Simulate mismatched backups in memory, without yielding. Keep the observed
# page fixed, restore every field before checking, and never queue an edit.
func _mixed_page(first: int) -> bool:
	var trip = scene.trip
	var facts: Dictionary = trip.read()
	var world: SimWorld = grove.sim._world
	var minute: float = clock.world_minutes
	var tick := world.tick
	var backup := world.to_data()
	var attempts := []
	var watch := func(who: SaveParticipant, _ok: bool): attempts.append(who.key)
	var slots: Array[SaveScope] = [trip.scope(),clock._participant.scope()]
	for slot in slots:
		slot.written.connect(watch)
	# Roll both back a tick. A mere clock versus scheduler check would pass.
	clock.world_minutes = minute - SimWorld.TICK_MINUTES
	world.tick = tick - 1
	var earlier: bool = facts.journal.observed_minute > clock.world_minutes \
		and not trip.page_in_meadow() and trip.read() == facts
	world.tick = tick
	clock.world_minutes = minute
	# The other mature flower is still present. It cannot stand in for this one.
	var live := world._alive
	world._alive = live.duplicate()
	world._alive.erase(first)
	var absent: bool = not trip.page_in_meadow() and trip.read() == facts
	world._alive = live
	# Change the saved columns directly so no SimChanges are generated.
	var rejects_mismatch := true
	for sample in [[PlantRules.IDENTITY,&"def",&"other_flower"],[PlantRules.GROWTH,&"stage",0]]:
		var table: SimTable = world._tables[sample[0]]
		var prior: Variant = table.get_value(first,sample[1])
		table.set_value(first,sample[1],sample[2])
		if trip.page_in_meadow() or trip.read() != facts:
			rejects_mismatch = false
		table.set_value(first,sample[1],prior)
	var restored: bool = trip.page_in_meadow()
	for slot in slots:
		slot.written.disconnect(watch)
	return _check(earlier and absent and rejects_mismatch and restored and attempts.is_empty()
		and trip.read() == facts and world.to_data() == backup and clock.world_minutes == minute,
		"A mixed backup cannot publish, replace or rewrite the original note")


func _chronology(facts: Dictionary, sketch: Dictionary) -> bool:
	var midnight := 3 * RECORD.DAY
	var backwards := sketch.merged({"thought": 1, "began_minute": sketch.observed_minute + 1},true)
	if not _check(not RECORD.check(facts.merged({"journal": backwards},true)).is_empty()
			and not RECORD.can_remember(sketch,backwards,backwards.began_minute),
			"The first line cannot postdate the last observation, even when both minutes have passed"):
		return false
	# Validate both the JSON-loaded checkpoint and the in-memory transition.
	# Day changes and elapsed minutes are independent requirements.
	for sample in [[-360,-359,false],[-360,-60,false],[-1,0,false],[-239,0,false],[-240,0,true],[-30,210,true]]:
		var began := midnight + int(sample[0])
		var seen := midnight + int(sample[1])
		var valid: bool = sample[2]
		var start := sketch.merged({"thought": 1, "began_minute": began, "observed_minute": began},true)
		var end := start.merged({"thought": 2, "observed_minute": seen},true)
		var saved: Dictionary = JSON.parse_string(JSON.stringify(facts.merged({"journal": end},true)))
		if not _check(RECORD.ending_due(began,seen) == valid and RECORD.can_remember(start,end,seen) == valid
				and RECORD.check(saved).is_empty() == valid,
				"Ending from minute %d to %d should be valid=%s" % [began,seen,valid]):
			return false
		if not valid and RECORD.can_remember(end,end.merged({"observed_minute": seen + RECORD.DAY},true),seen + RECORD.DAY):
			return _check(false, "A newer timestamp must not repair an impossible ending")
	var opening := sketch.merged({"thought": 1, "began_minute": sketch.observed_minute},true)
	var newer := opening.merged({"observed_minute": sketch.observed_minute + 5},true)
	return _check(RECORD.can_remember(sketch,opening,opening.began_minute)
		and RECORD.can_remember(opening,newer,newer.observed_minute)
		and not RECORD.can_remember(sketch,newer,newer.observed_minute)
		and RECORD.check(facts.merged({"journal": newer},true)).is_empty(),
		"A later observation may keep a saved opening but cannot backdate a new one")


func _invalid(first: int) -> bool:
	var trip = scene.trip
	var before: Dictionary = trip.read()
	var count := writes
	var minute := floori(clock.world_minutes)
	var draft := RECORD.blank_journal()
	draft.flower_id = first
	draft.flower_pose = 5
	draft.observed_minute = minute
	if not _chronology(before,draft):
		return false
	var malformed := [{"flower_id": -1}, {"flower_pose": 6}, {"flower_pose": 4.5}, {"pollen": 1},
		{"thought": 1}, {"unknown": 0}, {"observed_minute": INF}]
	for bad in malformed:
		var corrupt := before.duplicate(true)
		corrupt.journal = draft.merged(bad,true)
		if trip._check(corrupt).is_empty() or trip.remember(corrupt.journal):
			return _check(false, "Malformed note accepted: " + str(bad))
	for wrong in [{"flower_id": 999999}, {"flower_id": float(first)}, {"flower_pose": 3}, {"pollen": true},
			{"observed_minute": minute+1}, {"observed_minute": minute-1}, {"thought": 2, "began_minute": minute-1}]:
		if trip.remember(draft.merged(wrong,true)):
			return _check(false, "Unwitnessed note accepted: " + str(wrong))
	var slot: SaveScope = trip.scope()
	slot.authority = false
	var isolated: bool = trip.read().is_empty() and not trip.remember(draft)
	slot.authority = true
	if not _check(isolated and not trip._check(before.merged({"chibi_id": home},true)).is_empty()
			and not trip._check(before.merged({"home_adventure_id": owner},true)).is_empty(),
			"Reject another owner, another home and loss of authority"):
		return false
	# Between advancing the clock and the next simulation step, writing
	# a page must fail without manufacturing even one missing tick.
	var world: SimWorld = grove.sim._world
	var tick := world.tick
	clock.advance_minutes(2)
	draft.observed_minute = floori(clock.world_minutes)
	return _check(not trip.remember(draft) and world.tick == tick and floori(clock.world_minutes) == minute + 2
		and trip.read() == before and writes == count and grove.sim.sync(),
		"Reject an unbound moment, invalid pages, stale observations and an unwitnessed sip without writes")


func _first_look(first: int, other: int) -> bool:
	var count := writes
	if not await _focus(0):
		return false
	# Q has settled but the sketch is not due yet. Straddle its first
	# qualifying frame with a one-minute gap before the next physics tick.
	scene.advance(0.30)
	var world: SimWorld = grove.sim._world
	var prior := world.tick
	clock.advance_minutes(1)
	var now := floori(clock.world_minutes)
	scene.advance(0.12)
	if not _check(grove.watching and world.tick == prior and count == writes and not scene.trip.read().has("journal")
			and day.notebook._line.is_empty() and grove.choices.message not in [PAGES.FIRST,PAGES.LAST],
			"No fabricated tick, sketch or words while the clock leads the meadow"):
		return false
	if not _check(grove.sim.sync() and world.tick == prior + 1, "One real simulation tick closes the gap"):
		return false
	var tick := world.tick
	await _wait(0.8)
	var sketch: Dictionary = scene.trip.read().get("journal",{})
	if not _check(grove.watching and writes == count + 1 and sketch.get("flower_id") == first
			and sketch.flower_pose == 5 and sketch.thought == 0
			and sketch.observed_minute == now and sketch.began_minute == -1 and not sketch.pollen,
			"The same held look records the overdue bloom exactly once after sync") or not _page(0,first):
		return false
	if not _mixed_page(first):
		return false
	await _wait(1.3)
	var start: Dictionary = scene.trip.read().journal
	if not _check(start.thought == 1 and start.began_minute == now and grove.choices.message == PAGES.FIRST
			and writes == count + 2 and grove.sim._world.tick == tick and floori(clock.world_minutes) == now,
			"One observation and one opening line at the actual minute, without ticking") or not _page(1,first):
		return false
	await _wait(3.1)
	if not _check(day.notebook._line.is_empty() and scene.trip.read().journal == start,
			"A long first look at an old flower cannot finish both thoughts") or not await _leave():
		return false
	count = writes
	clock.advance_minutes(1)
	var premature := start.merged({"thought": 2, "observed_minute": now + 1},true)
	if not _check(grove.sim.sync() and not scene.trip.remember(premature)
			and scene.trip.read().journal == start and writes == count, "A minute later is still the first visit"):
		return false
	clock.advance_minutes(259)
	if not _check(grove.sim.sync(), "Later the same day"):
		return false
	var repeat := start.duplicate(true)
	repeat.observed_minute = floori(clock.world_minutes)
	if not _check(scene.trip.remember(start) and scene.trip.remember(repeat)
			and not scene.trip.remember(repeat.merged({"thought": 2},true))
			and not scene.trip.remember(repeat.merged({"flower_id": other},true))
			and not scene.trip.remember(sketch) and not scene.trip.remember(start.merged({"flower_pose": 4},true))
			and writes == count and scene.trip.read().journal == start,
			"Same pose is a no-op and another living root cannot take its place") or not await _focus(0):
		return false
	if not await _quiet_look():
		return false
	return _check(day.notebook._line.is_empty() and scene.trip.read().journal == start and count == writes,
		"Four hours alone cannot finish the thought") and await _leave()


func _next_day(start: Dictionary) -> bool:
	if not await _walk(BED) or not _check(day.armed and day._at_pillow(), "Sleep is a choice at home"):
		return false
	var tomorrow := int(clock.day) + 1
	_tap(KEY_E)
	scene.advance(4.65)
	scene.advance(6.3)
	await _wait(0.45)
	if not _check(day.awake and day.beat == &"morning" and clock.day == tomorrow
			and scene.trip.read().journal == start, "Sleep keeps the thought unfinished") or not await _reload(start):
		return false
	if not _page(1,start.flower_id) or not await _walk(OUT + PLOTS) or not await _focus(1):
		return false
	var count := writes
	if not await _quiet_look():
		return false
	if not _check(scene.trip.read().journal == start and day.notebook._line.is_empty() and count == writes,
			"A different bloom on a later morning cannot complete this page") or not await _leave():
		return false
	if not await _walk([PLOTS[0]]) or not await _focus(0):
		return false
	await _wait(2.0)
	if not _check(grove.choices.message == PAGES.FIRST and scene.trip.read().journal == start and count == writes,
			"The first words return before the ending"):
		return false
	await _wait(2.7)
	var done: Dictionary = scene.trip.read().journal
	var expected := start.duplicate(true)
	expected.thought = 2
	expected.observed_minute = floori(clock.world_minutes)
	if not _check(grove.choices.message == PAGES.LAST and done == expected and writes == count + 1,
			"One witnessed ending, same root and original first minute") or not _page(2,start.flower_id):
		return false
	if not await _leave() or not await _reload(done) or not _page(2,start.flower_id):
		return false
	count = writes
	if not await _walk(OUT + [PLOTS[0]]) or not await _focus(0):
		return false
	if not await _quiet_look():
		return false
	return _check(scene.trip.read().journal == done and count == writes and not scene.trip.remember(start),
		"Completed notes persist without replay or regression") and await _leave()


# The sandbox holds automatic clock processing. Exercise one real idle
# update with no intervening physics, first on close and then on Continue.
func _last_idle() -> bool:
	if not await _focus(0) or not _check(auto_accept_quit and clock.is_counting()
			and scene.trip._owns_slot(), "Owned morning at the flower"):
		return false
	var journal: Dictionary = scene.trip.read().journal
	var world: SimWorld = grove.sim._world
	var drawn := ceilf(clock.world_minutes) + 0.8930885
	clock.advance_minutes(drawn - clock.world_minutes)
	if not _check(grove.sim.sync() and clock.world_minutes == drawn
			and world.tick == floori((drawn - world.start_minute) / SimWorld.TICK_MINUTES),
			"Settled draw within one idle update of the next minute"):
		return false
	var tick := world.tick
	auto_accept_quit = false
	day.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	auto_accept_quit = true
	if not _check(clock.is_counting() and grove.watching, "Refusing close leaves inspection running"):
		return false
	var slot: SaveScope = scene.trip.scope()
	slot.authority = false
	day.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	slot.authority = true
	if not _check(clock.is_counting(), "A former owner cannot stop the level"):
		return false
	var other := Node.new()
	root.add_child(other)
	other.add_to_group(&"world_time_level")
	current_scene = other
	day.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	var untouched: bool = clock.is_counting() and scene.is_in_group(&"world_time_level")
	current_scene = scene
	other.free()
	if not _check(untouched and clock.is_counting(), "An inactive morning touches neither level"):
		return false
	root.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	clock._process(0.125)
	if not _check(grove.watching and clock.running and not clock.is_counting()
			and clock.world_minutes == drawn and world.tick == tick and scene.trip.read().journal == journal,
			"Final idle preserves the exact draw and tick") or not await _reload(journal):
		return false
	if not _check(clock.is_counting() and clock.world_minutes == drawn and grove.sim._world.tick == tick,
			"Continue opens on that draw"):
		return false
	clock._process(0.125)
	return _check(clock.world_minutes > drawn and grove.sim.sync() and grove.sim._world.tick == tick + 1,
		"The next ordinary update crosses the minute once")


func _visit() -> bool:
	if not _fixture() or not await _reload({}) or not _page(0,0):
		return false
	if not await _walk(OUT) or not await _work(Vector2(25.87,36.57),&"gather",3):
		return false
	for i in 2:
		if not await _work(PLOTS[i],&"plant",i):
			return false
	if not await _focus(1):
		return false
	day.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	day.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	day.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	await _wait(2.4)
	if not _check(day.away and not grove.watching and day.notebook._held == 0.0
			and day.notebook._knot_time == 0.0 and not scene.trip.read().has("journal")
			and not scene.adaptive_actor.hud.is_world_modal() and writes == 0,
			"An interrupted look never makes discoveries in the background"):
		return false
	day.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	await _wait(0.5)
	if day.away or not await _focus(1):
		return false
	day.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await _wait(0.5)
	if not _check(not grove.watching and player._controls_enabled and path.retry_enabled
			and scene.gameplay_camera.current and writes == 0 and not scene.trip.read().has("journal"),
			"Native Back leaves the close-up and frees movement without making a note"):
		return false
	if not await _focus(1) or not await _leave():
		return false
	var first: int = grove.sim.flower(0).id
	var other: int = grove.sim.flower(1).id
	if not await _walk([Vector2(27,36.7)]):
		return false
	# Neighbours may tend both plants. There is no bee shelter yet.
	clock.advance_minutes(2 * RECORD.DAY)
	if not _check(grove.sim.sync(), "Two unwatched days of normal flower and neighbour simulation"):
		return false
	await _wait(0.5)
	if not _check(first > 0 and first != other and grove.sim.flower(0).id == first and grove.sim.flower(1).id == other
			and grove.sim.flower(0).pose == 5 and grove.sim.flower(1).pose == 5 and not grove.sim.state().resident
			and not scene.trip.read().has("journal") and writes == 0,
			"Walking away, a brief glance and two mature roots earn no knowledge") or not _page(0,0):
		return false
	if not _invalid(first) or not await _walk([PLOTS[0]]) or not await _first_look(first,other):
		return false
	return await _next_day(scene.trip.read().journal)
