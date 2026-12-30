extends "res://tests/sandboxed_test.gd"
## The opening refusal is a validated fixture. After that, act through the
## viewport, real physics and WorldClock. Only the game's services write care.
const OPEN := preload("res://levels/act_i/opening.tscn")
const SPRING := Vector2(26.42,34.45)
const PLOTS := [Vector2(28.61,36.06),Vector2(29.19,33.97),Vector2(27.84,32.08)]

var failures := 0
var scene
var route
var path
var player
var clock
var grove
var rounds
var crew
var owner := ""
var home := ""
var first_reach := 0.0
var dt := 1.0 / 60.0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> bool:
	if ok:
		print("PASS: ", detail)
	else:
		failures += 1
		push_error("FAIL: " + detail)
	return ok

func _tap(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = true
	root.push_input(event, true)
	event.pressed = false
	root.push_input(event, true)

func _ticks(count: int) -> void:
	for tick in count:
		await physics_frame
		scene.advance(dt)

func _run() -> void:
	clock = root.get_node("WorldClock")
	var scratch := OS.get_environment(SANDBOX_ENV)
	var hub := root.get_node("SaveHub")
	var identity := root.get_node("AdventureIdentity")
	if not _check(DisplayServer.get_name() == "headless" and sandbox_problem(scratch, OS.get_user_data_dir()).is_empty()
			and is_inside(ProjectSettings.globalize_path(hub.app.dir), scratch)
			and is_inside(ProjectSettings.globalize_path(SaveScope.resolve(hub.worlds_dir)), scratch)
			and root.get_node("GameSettings").settings_path_override == "" and clock.save_path == ""
			and identity.is_selected("chibi"), "Local test owner and disposable save scopes"):
		quit(1)
		return
	owner = identity.chibi_id()
	home = identity.home_adventure_id()
	dt = 1.0 / Engine.physics_ticks_per_second
	# Freeze only automatic minute accumulation, including across reloads.
	var ticking: bool = clock.is_processing()
	clock.set_process(false)
	_open()
	var ok: bool = await _visit()
	if is_instance_valid(scene):
		scene.queue_free()
		await scene.tree_exited
	clock.set_process(ticking)
	for i in 5:
		await process_frame
	print("HOLLOW_ROUNDS ", "PASS" if ok and failures == 0 else "FAIL", " failures=",failures)
	quit(0 if ok and failures == 0 else 1)

func _open() -> void:
	scene = OPEN.instantiate()
	scene.automatic = false
	root.add_child(scene)
	current_scene = scene

func _home_fixture() -> bool:
	var id := root.get_node("AdventureIdentity")
	var record := {
		"stage": "home", "chibi_id": id.chibi_id(), "home_adventure_id": id.home_adventure_id(),
		"took_dipper": false, "returned_with": 0, "beads": [[1.76,0.6552,0.036],[2.21,0.55,0.026]],
		"gestures": {"climbed": true, "balanced": true, "swung": true, "stood_beside": true, "heard_elders": true},
		"deferred": true, "gathered": 2, "spent": 2, "seams": 2, "helped": true, "delegated": true
	}
	return scene.trip.enabled and scene.trip.read().is_empty() and scene.trip._check(record) == "" \
		and scene.trip._save_world() and scene.trip._store(record)

func _reopen(stage: String) -> bool:
	scene.queue_free()
	await scene.tree_exited
	await process_frame
	clock.load_saved()
	_open()
	route = scene.hollow.route
	var record: Dictionary = scene.trip.read()
	if not _check(scene.phase == &"hollow" and not scene._read_problem and is_instance_valid(route)
			and scene.trip.load_result == SaveLoad.Result.SAVE and record.get("stage") == stage
			and record.chibi_id == owner and record.home_adventure_id == home
			and record.gestures.heard_elders and route.council.heard_elders
			and not record.took_dipper and record.returned_with == 0
			and record.beads.size() == 2 and not scene.hollow.took_dipper, "Same owner, meeting and refusal"):
		return false
	var original := [[1.76,0.6552,0.036],[2.21,0.55,0.026]]
	for i in 2:
		for j in 3:
			if not is_equal_approx(record.beads[i][j],original[i][j]):
				return _check(false, "Live drinking changed the first meeting")
	path = route.traversal
	player = scene.adaptive_actor.player
	await _ticks(20)
	return _check(path.grounded and player._controls_enabled and scene.map_taken
		and route.moss.completed and route.moss.spent == 2, "Playable return to " + stage)

func _bind() -> bool:
	grove = route.day.garden
	rounds = route.day.rounds
	if not _check(route.day.awake and clock.is_counting() and is_instance_valid(grove)
			and grove.sim.enabled and is_instance_valid(rounds) and rounds.service == scene.rounds
			and scene.rounds.enabled, "The restored garden and both helpers share one world"):
		return false
	crew = rounds.neighbours
	return _check(is_instance_valid(crew) and crew.pip == route.guide.pip
		and crew.sorrel == route.council.company.wonder, "The same two neighbours")

func _restore() -> bool:
	if not _check(grove.sim.flush(), "Save the current trip through the meadow"):
		return false
	var before: Dictionary = scene.rounds.state()
	var minute: float = clock.world_minutes
	var roots := []
	for i in 3:
		roots.append(grove.sim.flower(i))
	if not await _reopen("morning") or not _bind():
		return false
	var now: Dictionary = scene.rounds.state()
	for key in ["tick","phase","request","actor","source","kind","site","target","started","due",
			"sips","portions","water","refills","web_refills","pours","delivered","gifts","shares",
			"shared","spring_shared","last_actor","last_source"]:
		if not before.has(key) or now.get(key) != before[key]:
			return _check(false, "Changed on reload: " + key)
	for i in 3:
		var plant: Dictionary = grove.sim.flower(i)
		if plant.is_empty() or plant.id != roots[i].id or plant.watered_by != roots[i].watered_by \
				or not is_equal_approx(plant.moisture,roots[i].moisture):
			return _check(false, "Changed root or carer at " + str(i))
	return _check(is_equal_approx(clock.world_minutes,minute) and not grove.hands.active,
		"No elapsed time, replacement roots or repeated action while closed")

func _approach_bed() -> bool:
	for point in [Vector2(27.0,39.62),Vector2(27.0,41.63),Vector2(26.61,42.4)]:
		if not await _to(point.x,point.y):
			return false
	if not route.day.awake:
		for i in 200:
			if route.day.armed:
				break
			scene.advance(0.05)
		_check(route.council.acting.goodnight_done, "Pip stays until goodnight before offering sleep")
	return _check(route.day.armed and route.day.cutaway >= 0.98 and scene.sequence_camera.current,
			"A bedside choice in the open room")

func _step_out() -> bool:
	for point in [Vector2(27.0,41.48), Vector2(27,39.54), Vector2(27,36.7)]:
		if not await _to(point.x,point.y):
			return false
	return _check(scene.gameplay_camera.current and route.day.cutaway < 0.01 and not route.day.armed,
			"Walk out through the doorway and recover the follow camera")

func _to(x: float, d: float) -> bool:
	var start: Vector3 = path.local_feet
	var destination := Vector3(x, 2.2, -d)
	for i in ceili(8.0 / dt):
		await _ticks(1)
		var feet: Vector3 = path.local_feet
		if feet.distance_to(start) > 0.45 or absf(feet.y - 2.20) > 0.12:
			return _check(false, "Lost continuous motion at " + str(feet))
		start = feet
		var motion := destination - feet
		motion.y = 0.0
		if motion.length() < 0.14:
			player.set_touch_move(Vector2.ZERO)
			await _ticks(26)
			return _check(path.grounded and (scene.gameplay_camera.current or (route.day.cutaway > 0.05 and scene.sequence_camera.current)), "Walked to " + str(path.local_feet))
		var direction := motion.normalized().rotated(Vector3.UP, -player._camera_yaw)
		player.set_touch_move(Vector2(direction.x, direction.z) * clampf(motion.length(), 0.26, 0.68))
	player.set_touch_move(Vector2.ZERO)
	return _check(false, "Stalled " + str(path.local_feet) + " on the way to " + str(destination))

func _step(minutes: int) -> bool:
	if minutes < 0:
		return _check(false,"Only advance the game clock")
	if minutes > 0:
		clock.advance_minutes(minutes)
	if not grove.sim.sync():
		return _check(false,grove.sim.problem)
	await _ticks(3)
	return true

func _until(phase: String, offset := 0) -> bool:
	for i in 48:
		if scene.rounds.state().phase == phase:
			if not await _step(offset):
				return false
			return _check(scene.rounds.state().phase == phase, "Observe " + phase)
		if not await _step(1):
			return false
	return _check(false, "Expected " + phase + ", saw " + str(scene.rounds.state()))

func _visit() -> bool:
	if not _check(_home_fixture(), "A saved home after declining the dipper") or not await _reopen("home"):
		return false
	if not await _approach_bed():
		return false
	_tap(KEY_E)
	scene.advance(4.65)
	scene.advance(6.3)
	await _ticks(24)
	if not _bind() or not await _step_out() or not await _to(SPRING.x,SPRING.y):
		return false
	if not await _watch() or not await _sow() or not await _join():
		return false
	return await _flowers()

func _visible() -> bool:
	for prop in [crew.pip,crew.sorrel,crew.dipper,crew.ewer]:
		if not is_instance_valid(prop) or not prop.is_visible_in_tree() or not prop.global_transform.is_finite():
			return false
	return true

func _watch() -> bool:
	_tap(KEY_E)
	var initial: Dictionary = scene.rounds.state()
	if not _check(initial.portions == 2 and initial.gifts == 0 and initial.pours == 0
			and not initial.shared and not rounds.active, "Original two beads, no free refill"):
		return false
	if not await _step(17) or not _check(scene.rounds.state().sips == 0, "No early sip") or not await _step(1):
		return false
	var sip: Dictionary = scene.rounds.state()
	if not _check(sip.kind == "web" and sip.actor == "pip" and sip.portions == 1
			and sip.sips == 1 and not sip.familiar, "Pip notices a real sip"):
		return false
	if not await _until("share",1):
		return false
	# Match the same point of the later gesture before Chibi joins in.
	first_reach = crew._raise
	if not await _step(3) or not _check(_visible() and crew.sharing and crew.pouring
			and not rounds.active and player._controls_enabled, "Sorrel shares with Pip unprompted"):
		return false
	if not await _until("offer",3) or not _check(crew.pouring and not crew.sharing, "At the silk"):
		return false
	if not await _step(2):
		return false
	var done: Dictionary = scene.rounds.state()
	return _check(done.portions == 3 and done.shared and done.shares == 1 and done.gifts == 0
		and done.pours == 1 and done.delivered == 1 and done.water == 0
		and done.last_actor == "pip" and done.last_kind == "web" and done.last_source == "sorrel",
		"One shared flask, one delivery")

func _work(verb: StringName, site: int) -> bool:
	if not _check(grove.site == site and grove.armed and grove._action == verb
			and not rounds.armed and not rounds.active, "Only the meadow owns " + str(verb)):
		return false
	_tap(KEY_E)
	_tap(KEY_E)
	if not _check(grove.hands.active and grove.hands.mode == verb and not rounds.active, "One gesture"):
		return false
	if verb == &"water":
		# The next instant is the fairy's usual pour. Chibi is still lifting
		# her can, so the other stream should already have stopped.
		if not await _step(1) or not _check(scene.rounds.state().cancelled and not crew.pouring
				and grove.hands.active, "One pair of hands owns the water"):
			return false
	for i in 23:
		if not grove.hands.active:
			break
		scene.advance(0.16)
	await _ticks(18)
	return _check(not grove.hands.active and player._controls_enabled and path.retry_enabled
		and scene.gameplay_camera.current, "Free to leave")

func _sow() -> bool:
	if not await _to(25.87,36.57) or not await _work(&"gather",3):
		return false
	for i in 3:
		if not await _to(PLOTS[i].x,PLOTS[i].y) or not await _work(&"plant",i):
			return false
	if not await _step(280):
		return false
	_tap(KEY_Q)
	await _ticks(34)
	if not _check(grove.watching and grove.flowers[2].thirsty and scene.sequence_camera.current
			and grove.sim.state().seeds == 0, "Inspect a dry stem before help arrives"):
		return false
	_tap(KEY_Q)
	await _ticks(20)
	return _check(not grove.watching and scene.gameplay_camera.current and path.retry_enabled,
		"Step back without watering")

func _join() -> bool:
	if not await _to(SPRING.x,SPRING.y):
		return false
	var previous: Dictionary = scene.rounds.state()
	if not await _step(previous.next_sip - previous.tick) or not await _until("share",1):
		return false
	await _ticks(18)
	var next: Dictionary = scene.rounds.state()
	if not _check(next.sips == 2 and next.familiar and next.kind == "web" and next.actor == "pip"
			and crew._raise > first_reach and rounds.verb == &"spring" and rounds.armed and not grove.armed,
			"Pip now holds her dipper out earlier"):
		return false
	_tap(KEY_E)
	_tap(KEY_E)
	if not _check(rounds.active and not grove.hands.active and scene.rounds.state().phase == "gift",
			"One spring handoff, no second interaction"):
		return false
	if not await _step(4) or not _check(_visible() and crew.sharing and crew.pouring
			and crew.flask.is_visible_in_tree(), "Chibi pours from her own flask"):
		return false
	if not await _step(3):
		return false
	await _ticks(18)
	var away: Dictionary = scene.rounds.state()
	if not _check(away.phase == "travel" and away.water == 1 and away.gifts == 1 and away.source == "chibi"
			and away.refills == away.delivered + away.water and _visible()
			and away.spring_shared and away.shares == 1 and not rounds.active and player._controls_enabled,
			"Her help is remembered as Pip flies on"):
		return false
	if not await _restore() or not await _step(25):
		return false
	var done: Dictionary = scene.rounds.state()
	return _check(done.last_actor == "pip" and done.last_source == "chibi" and done.last_kind == "web"
		and done.portions == 3 and done.sips == 2 and done.delivered == 2 and done.pours == 2
		and done.gifts == 1 and done.shares == 1 and done.water == 0 and not rounds.active,
		"The same helper finishes Chibi's one gift after reopening")

func _flowers() -> bool:
	# First dry trip should start around 450 minutes from planting. Stay
	# short of it even if the clock aligns to a different tick after reload.
	if not await _step_out() or not await _step(80) or not await _until("offer",2):
		return false
	var trip: Dictionary = scene.rounds.state()
	if not _check(trip.kind == "flower" and trip.actor == "sorrel" and trip.site in [0,1,2],
			"Sorrel is on her way to the oldest thirsty plant"):
		return false
	var site: int = trip.site
	if not await _to(PLOTS[site].x,PLOTS[site].y) or not await _work(&"water",site):
		return false
	if not _check_first_tick(site):
		return false
	if not await _step(2):
		return false
	var first: Dictionary = scene.rounds.state()
	if not _check(first.pours == trip.pours + 1 and first.delivered == trip.delivered and first.water == 1
			and first.last_actor == "chibi" and first.last_site == site and first.refills == first.delivered + first.water
			and grove.sim.flower(site).watered_by == "chibi" and not grove.sim.flower(site).thirsty,
			"Intervening spent no other helper's water"):
		return false
	if not await _to(26.75,31.16) or not await _to(17.63,30.86) or not await _step(50):
		return false
	var relief: Dictionary = scene.rounds.state()
	if not _check(relief.last_backup and relief.last_actor == "pip" and relief.refills == first.refills
			and relief.delivered == first.delivered + 1, "Pip uses the spare flask while Sorrel rests"):
		return false
	if not await _step(90):
		return false
	var done: Dictionary = scene.rounds.state()
	if not _check(done.pours == first.pours + 2 and done.delivered == first.delivered + 2
			and done.web_refills == 2 and done.refills == done.delivered
			and done.gifts == 1 and done.sips == 2, "Only the two untouched plants received help on the walk"):
		return false
	if not await _to(26.75,31.16) or not await _to(28.61,36.06):
		return false
	var carers := []
	for i in 3:
		var plant: Dictionary = grove.sim.flower(i)
		carers.append(plant.watered_by)
		if not _check(not plant.thirsty and not plant.watering and not grove.flowers[i].thirsty,
				"The recovered stem is alive at " + str(i)):
			return false
	if not _check(carers[site] == "chibi" and "pip" in carers and "sorrel" in carers
			and path.misses == 0, "One specialist, one backup, one player"):
		return false
	return await _restore()

const POUR_GARDEN := preload("res://features/hollow/meadow/meadow_sim.gd")
const POUR_CARE := preload("res://features/hollow/rounds/care.gd")
const POUR_RECOVERY := preload("res://features/hollow/rounds/recover_pour.gd")


func _pour_copy(snapshot: String, recovery: bool) -> SimScheduler:
	var copy := SimScheduler.new(SimWorld.new())
	var catalog := PlantCatalog.default()
	if not PlantRules.install(copy, catalog):
		return null
	var carers := POUR_CARE.new()
	var checks: Array[Callable] = [PlantRules.keep_check(catalog), carers.keep]
	copy.add_system(carers)
	if recovery:
		var restore := POUR_RECOVERY.new()
		copy.add_system(restore)
		checks.append(restore.keep)
	var rejected := []
	var aside := func(_entry: Variant, why: String) -> void: rejected.append(why)
	if not SimSave.decode(copy.world, JSON.parse_string(snapshot), [], aside, checks) \
			or not rejected.is_empty() or not carers.active or copy.world.pending_commands() != 0:
		return null
	return copy


func _check_first_tick(site: int) -> bool:
	var live: SimWorld = grove.sim._world
	var service: SimService = grove.sim._record.sim
	var installed := 0
	for rule in service.scheduler.systems():
		if rule is POUR_RECOVERY and service.keep_checks.has(Callable(rule, &"keep")):
			installed += 1
	if not _check(installed == 1, "The active session restores pending pours exactly once"):
		return false
	var flower_id: int = grove.sim.flower(site).id
	var before: Dictionary = scene.rounds.state()
	if not _check(before.chibi_root == flower_id and live.pending_commands() == 1
			and live.get_field(flower_id, POUR_GARDEN.SITE, &"watering") == "chibi",
			"Chibi owns the pending command before the first simulation tick"):
		return false
	var snapshot := JSON.stringify(SimSave.encode(live), "", true, true)
	var definition := PlantCatalog.default().find(POUR_GARDEN.SPECIES)
	for ticks in [1, 60]:
		# Normal command alone, catch-up before garden binding, and a
		# same-minute rebind that has already submitted the lost command.
		var reference := ""
		for mode in 3:
			var copy := _pour_copy(snapshot, mode != 0)
			if copy == null:
				return _check(false, "Could not restore the in-memory meadow")
			var world := copy.world
			var care_id := world.query([POUR_CARE.KEY])[0]
			var due := world.minute_of(world.tick + ticks)
			if world.tick != live.tick or world.get_field(flower_id, POUR_GARDEN.SITE, &"watering") != "chibi":
				return _check(false, "Loading alone must not advance a minute or water a plant")
			if mode != 1:
				var pour := POUR_GARDEN.prepare_pour(world, definition, flower_id, "chibi")
				if not world.submit(pour).is_empty():
					return _check(false, "Failed to queue the reference pour")
			if mode == 0:
				copy.advance_to(due)
			else:
				copy.catch_up(due)
			var row := world.get_component(care_id, POUR_CARE.KEY)
			if world.tick != live.tick + ticks or row.chibi_root != 0 or world.pending_commands() != 0 \
					or world.get_field(flower_id, POUR_GARDEN.SITE, &"watering") != "" \
					or world.get_field(flower_id, POUR_GARDEN.SITE, &"watered_by") != "chibi":
				return _check(false, "First-tick transfer was lost, delayed or left pending")
			if ticks == 1 and (row.last_tick != world.tick or row.last_actor != "chibi"
					or row.pours != before.pours + 1 or row.delivered != before.delivered
					or row.refills != before.refills or row.water != 1):
				return _check(false, "A second helper spent water or missed Chibi's handoff")
			var outcome := JSON.stringify(SimSave.encode(world), "", true, true)
			if mode == 0:
				reference = outcome
			elif outcome != reference:
				return _check(false, "Different moisture, forecast or crew state at +%d, mode %d" % [ticks, mode])
	return _check(snapshot == JSON.stringify(SimSave.encode(live), "", true, true)
		and live.pending_commands() == 1, "First tick and one hour match, with the live command untouched")
