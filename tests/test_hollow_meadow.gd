extends "res://tests/sandboxed_test.gd"
## Begin at the doorway on a validated fixture from a player who left the
## dipper with Pip. From the bed onward, use only the real walking motor,
## buttons and clock. The full title-screen path is checked separately.
var failures := 0
var scene
var story
var route
var path
var player
var touch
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

func _refs() -> void:
	story = scene.hollow
	player = scene.adaptive_actor.player
	touch = scene.adaptive_actor.hud.chibi_input
	route = story.route
	if is_instance_valid(route):
		path = route.traversal

func _reopen(expected: String) -> bool:
	scene.queue_free()
	await scene.tree_exited
	await process_frame
	var clock := root.get_node("WorldClock")
	clock.load_saved()
	scene = _probe_open_slot()
	_refs()
	if not _check(scene.phase == &"hollow" and is_instance_valid(route) and route.phase == &"tree"
			and scene.trip.read().get("stage") == expected and not scene._read_problem,
			"Reopen %s from disk [%s]" % [expected,scene.trip.problem]):
		return false
	await _ticks(18)
	return _check(path.grounded and path.bend_open and scene.gear.ready_to_leave()
		and scene.map_taken and scene.map_pickup_count == 1 and player._controls_enabled
		and route.moss.completed and route.moss.spent == 2 and route.moss.seams == 2
		and story.returned_with == 0 and route.silk.count == 0 and not story.took_dipper
		and route.silk._drops.size() == 2 and scene.trip.read().gestures.swung, "Wardrobe, map, remembered dew, crossing and one finished home")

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
			return _check(false, "Continuous east path at " + str(feet))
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

const SLOT_LOOK := preload("res://features/runner/appearance/runner_appearance.gd")
const SLOT_LEVEL := preload("res://levels/act_i/opening.tscn")


func _probe_first_character() -> bool:
	# Repeat the Atlas editor's save, identity selection and preview binding.
	var hub := root.get_node("SaveHub")
	var settings := root.get_node("GameSettings")
	var identity := root.get_node("AdventureIdentity")
	var scratch := OS.get_environment(SANDBOX_ENV)
	var safe: bool = DisplayServer.get_name() == "headless" and sandbox_problem(scratch, OS.get_user_data_dir()).is_empty() \
		and is_inside(ProjectSettings.globalize_path(hub.app.dir), scratch) \
		and is_inside(ProjectSettings.globalize_path(SaveScope.resolve(hub.worlds_dir)), scratch) \
		and settings.settings_path_override == "" and root.get_node("WorldClock").save_path == ""
	_check(safe, "Wardrobe and clock use the disposable test folders")
	if not safe:
		return false
	var profile: Dictionary = settings.save_custom_chibi({"name": "Mallow", "base": "jade"}, true)
	var id := String(profile.get("id", ""))
	if id.is_empty() or not identity.select_character(id):
		_check(false, "Create the test Chibi")
		return false
	SLOT_LOOK.session_preset = id
	return true


func _probe_open_slot() -> Node:
	var fresh = SLOT_LEVEL.instantiate()
	fresh.automatic = false
	root.add_child(fresh)
	current_scene = fresh
	return fresh



func _start_morning() -> bool:
	var id := root.get_node("AdventureIdentity")
	var record := {
		"stage": "home", "chibi_id": id.chibi_id(), "home_adventure_id": id.home_adventure_id(),
		"took_dipper": false, "returned_with": 0, "beads": [[1.76,0.6552,0.036],[2.21,0.55,0.026]],
		"gestures": {"climbed": true, "balanced": true, "swung": true, "stood_beside": true, "heard_elders": true},
		"deferred": true, "gathered": 2, "spent": 2, "seams": 2, "helped": true, "delegated": true
	}
	return scene.trip.enabled and scene.trip.read().is_empty() and scene.trip._check(record) == "" \
		and scene.trip._save_world() and scene.trip._store(record)

var grove
var clock

func _run() -> void:
	dt = 1.0 / Engine.physics_ticks_per_second
	clock = root.get_node("WorldClock")
	if not _probe_first_character():
		quit(1)
		return
	scene = _probe_open_slot()
	if _check(_start_morning(),"A validated local journey at dusk") and await _reopen("home"):
		if _check(route.day.garden == null,"The garden waits for her first morning") and await _approach_bed():
			var dawn := int(clock.day)+1
			_tap(KEY_E)
			scene.advance(4.65)
			scene.advance(6.3)
			await _ticks(24)
			grove = route.day.garden
			if _check(is_instance_valid(grove) and grove.sim.enabled and route.day.awake and clock.day == dawn
					and scene.trip.read().stage == "morning", "The first voluntary sleep opens a living world"):
				await _patch()
	if is_instance_valid(scene):
		scene.queue_free()
		await scene.tree_exited
	for i in 5:
		await process_frame
	print("HOLLOW_MEADOW ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)

func _at(x: float, d: float, site: int) -> bool:
	if not await _to(x,d):
		return false
	return _check(grove.site == site and grove.armed and not grove.hands.active,
		"Free hands at %d, found %d at %s" % [site,grove.site,path.local_feet])

func _do(action: StringName) -> bool:
	var hands = grove.hands
	var here: Vector3 = path.local_feet
	_tap(KEY_E)
	_tap(KEY_E)
	if not _check(hands.active and hands.mode == action and not path.retry_enabled and not player._controls_enabled,
			"One %s gesture, got %s" % [action,hands.mode]):
		return false
	if action == &"water":
		var pours := 0
		var observed := false
		for i in ceili(4.0 / dt):
			if not hands.active:
				break
			await _ticks(1)
			if hands._told and not observed:
				observed = true
				pours += 1
			if observed and not hands._told:
				return _check(false,"Contact may not rewind")
			if not _check_pose(hands):
				return false
		if not _check(pours == 1, "Exactly one watering contact during the real gesture"):
			return false
	else:
		for i in 22:
			if not hands.active:
				break
			scene.advance(0.17)
	await _ticks(23)
	return _check(not hands.active and not grove.watching and path.retry_enabled and player._controls_enabled
		and scene.gameplay_camera.current and path.grounded and path.local_feet.distance_to(here) < 0.14,
		"One uninterrupted %s returned control" % action)

func _check_pose(hands: Node) -> bool:
	if hands.active and (player._controls_enabled or path.retry_enabled or not scene.sequence_camera.current):
		return _check(false,"Watering interrupted at " + str(hands.progress))
	return true

func _look() -> bool:
	var feet: Vector3 = path.local_feet
	_tap(KEY_Q)
	await _ticks(33)
	var framed: bool = grove.watching and scene.sequence_camera.current and not path.retry_enabled
	# This rig's nose points along local +Z (the gameplay camera uses -Z).
	var actual: Vector3 = grove.to_global(grove._position(grove.site)) - grove.hands._pivot.global_position
	actual.y = 0.0
	var attentive: bool = grove.hands._pivot.global_basis.z.normalized().dot(actual.normalized()) > 0.995
	if grove.site == 4 and grove.sim.state().built:
		var gable := Vector3.BACK.rotated(Vector3.UP,-0.56)
		framed = framed and grove._heading.dot(gable) > 0.86
		framed = framed and scene.sequence_camera.global_basis.z.dot(gable) > 0.84
	_tap(KEY_Q)
	await _ticks(24)
	return _check(framed and attentive and feet.distance_to(path.local_feet) < 0.04
			and not grove.watching and scene.gameplay_camera.current and path.retry_enabled,
		"Take time to look and step back")

func _hours(hours: float) -> bool:
	clock.advance_minutes(hours * 60.0)
	if not _check(grove.sim.sync(), "Advance %.2f game hours without using wall time" % hours):
		return false
	await _ticks(30)
	return failures == 0

func _patch() -> void:
	if not await _step_out():
		return
	if not _check(grove.site == -1 and not grove.armed and not grove.sim.can_plant(-1)
			and not grove.sim.can_plant(3) and grove._nearest(Vector3(0,2.2,-33.5)) == -1,
			"Outside the planted ground, the Tree and porch stay untouched"):
		return
	if not await _at(25.87,36.57,3) or not await _do(&"gather"):
		return
	var before: Dictionary = grove.sim.state()
	if not _check(not before.ready and before.seeds == 3 and before.material == 1 and not grove.sim.gather(),
			"One sheaf and three seeds, even after repeated input"):
		return
	if not await _at(28.61,36.06,0) or not await _do(&"plant"):
		return
	var flower: Dictionary = grove.sim.flower(0)
	if not _check(flower.stage == 0 and flower.moisture > 0.25 and flower.moisture < 0.5
			and grove.sim.state().seeds == 2 and not grove.sim.can_plant(0)
			and grove.flowers[0].flower.mesh.get_blend_shape_count() == 5,
			"Dry sunlit patch, one root and five changes of shape"):
		return
	var base: Vector3 = grove.flowers[0].global_position
	if not await _look() or not await _hours(5.0):
		return
	var folded: float = grove.flowers[0].maturity
	if not _check(grove.flowers[0].thirsty and folded > 1.9 and folded < 2.1 and grove.flowers[0].droop > 0.2,
			"A thirsty stem bows before it can bud"):
		return
	if not await _hours(1.0) or not _check(is_equal_approx(folded,grove.flowers[0].maturity)
			and grove.sim.flower(0).nectar == 0, "Time alone cannot push a dry flower to bloom"):
		return
	if not await _do(&"water"):
		return
	await _ticks(78)
	if not _check(not grove.sim.pending and not grove.flowers[0].thirsty and grove.flowers[0].droop < 0.15
			and grove.sim.flower(0).watered_by == "chibi" and grove.terrain.dark[0].visible,
			"One real pour lifts the head and darkens the soil"):
		return
	if not await _at(29.46,37.93,4):
		return
	if not _check(is_equal_approx(grove.terrain._post.height,0.4)
			and grove._nearest(Vector3(30.22,2.60,-38.22)) == -1, "Stand beside the stump to work"):
		return
	if not await _do(&"build"):
		return
	if not _check(grove.sim.state().built and grove.sim.state().material == 0 and not grove.sim.build()
			and is_equal_approx(grove.terrain._post.height,1.02) and grove.terrain.roof.visible
			and not grove.terrain.flour.visible and not grove.guest.visible,
			"A roof made with one bundle, no instant guest"):
		return
	if not await _hours(8.0):
		return
	if not _check(grove.sim.flush(), "Save while the bud is opening"):
		return
	var snapshot: Dictionary = grove.sim.flower(0)
	if not _check(snapshot.stage == 1 and absf(snapshot.pose - 4.0) < 0.15 and snapshot.nectar == 0.0
			and grove.sim.state().ready and grove.terrain.tufts.scale.y > 0.92,
			"The meadow regrew while the same flower opened"):
		return
	if not await _reopen("morning"):
		return
	grove = route.day.garden
	var now: Dictionary = grove.sim.flower(0)
	if not _check(now.id == snapshot.id and absf(now.pose - snapshot.pose) < 0.015
			and absf(grove.flowers[0].maturity - now.pose) < 0.001
			and base.distance_to(grove.flowers[0].global_position) < 0.0005 and grove.terrain.roof.visible,
			"Same root, same half-open bud on disk, no time away"):
		return
	# The player leaves for the Tree. The next 3 days are real game clock
	# advances on the live world, the following return uses ordinary input.
	if not await _step_out():
		return
	for point in [Vector2(26.75,31.16),Vector2(17.63,30.86),Vector2(13.92,31.77),
			Vector2(10.49,32.5),Vector2(4.8,32.53),Vector2(1.46,32.63)]:
		if not await _to(point.x,point.y):
			return
	_tap(KEY_E)
	_tap(KEY_Q)
	if not _check(not grove.armed and grove.site == -1 and grove.sim.state().seeds == 2,
			"No harvesting or planting at the Tree"):
		return
	if not await _hours(13.0):
		return
	var open: Dictionary = grove.sim.flower(0)
	if not _check(open.stage == 2 and open.pose == 5.0 and open.nectar > 0.0 and grove.sim.state().tracks
			and grove.terrain.flour.visible and not grove.guest.visible,
			"First a bloom with nectar, then specks of gold"):
		return
	for i in 2:
		if not await _hours(24.0):
			return
	if not _check(grove.guest.visible and grove.sim.state().resident and grove.sim.state().resident_id > 0,
			"Someone moved in on the third day"):
		return
	var neighbour: int = grove.sim.state().resident_id
	for point in [Vector2(5.1,32.57),Vector2(10.52,32.5),Vector2(13.91,31.27),
			Vector2(17.67,30.84),Vector2(26.77,31.21),Vector2(27.11,36.93)]:
		if not await _to(point.x,point.y):
			return
	if not await _at(29.48,37.96,4) or not await _look():
		return
	if not _check(path.misses == 0 and grove.sim.flush() and grove.sim.state().resident_id == neighbour,
			"Walked back without a retry or a second arrival"):
		return
	if not await _reopen("morning"):
		return
	grove = route.day.garden
	_check(grove.sim.state().resident_id == neighbour and grove.guest.visible and grove.sim.flower(0).id == flower.id
		and grove.flowers[0].maturity == 5.0 and grove.sim.state().seeds == 2 and grove.sim.state().material == 0,
		"One neighbour, a mature flower, a roof and two seeds survive the next launch")
