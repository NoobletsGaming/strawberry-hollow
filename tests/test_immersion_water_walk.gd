extends "res://tests/test_glen_ferry_visit.gd"
## The same crossing on either side of a real journal, conversation,
## resident interaction and slot restore. Time and the rivers belong to Glen.
const WATER := preload("res://features/hollow/glen/land/bank_water.gd")


func _on_bridge(i: int) -> Vector3:
	var z := float(MAP.BRIDGE_Z[i])
	return MAP.position_on(Vector2(MAP.stream_x(z),z))


func _probe(label: String) -> void:
	var flow = day.immersion.stream.flow
	print("WATER ",label," at ",path.local_feet," status ",glen.ambient_status(),
			" occupied ",day.immersion._occupied()," north ",flow.north," south ",flow.south,
			" pool ",flow.pool," creek ",day.route.sounds.river_weight," count ",day.immersion.stream._count)


func _conversation() -> bool:
	var flow = day.immersion.stream.flow
	var talk = day.route.story.talk
	talk.say("Pip","Just a moment.",3.,true)
	await _beat(.67)
	if not _check(flow.quiet and flow.north<.002 and flow.south<.002 and talk.visible,"A conversation hushes the local water"):
		return false
	talk.hush()
	await _beat(1.75)
	var hud = scene.adaptive_actor.hud
	var flowing: bool = flow.north>.4
	hud.set_menu_open(true)
	await process_frame
	await process_frame
	var quiet: bool = hud.menu_open and flow.quiet and flow.north==0. and flow.south==0.
	hud.set_menu_open(false)
	await _beat(1.44)
	return _check(flowing and quiet and not flow.quiet and flow.north>.35,"A real journal pauses the current, closing it brings the water back")


func _shores() -> bool:
	if not await _reach() or not await _go("tend_cups"):
		return false
	var flow = day.immersion.stream.flow
	if not _check(flow.quiet and flow.south<.002 and flow.north<.002,"Glen hands and close camera have priority"):
		return false
	if not await _cancel():return false
	await _ready_at(FIX.near_shore(0).origin,-PI*.5)
	if not await _follow(_on_bridge(0),.24):return false
	await _beat(2.)
	_probe("timber")
	if not _check(flow.north>.51 and flow.south>0. and flow.north>flow.south and not day.immersion.sounds._on,
			"The nearest branch leads while the west pair is quiet"):
		return false
	if not await _conversation():return false
	day.away = true
	await _beat(.4)
	if not _check(flow.north==0. and flow.south==0. and flow.quiet,"Focus loss stops the current"):return false
	day.away = false
	await _beat(1.5)
	if not await _follow(MAP.position_on(MAP.EAST_N[0]),.42):return false
	await _ready_at(_on_bridge(1),PI*.5)
	await _beat(2.75)
	_probe("living")
	return _check(flow.south>.6 and flow.north<.15 and player._controls_enabled,"The second landing has its own direction")


# Let the audio backend finish each one-shot in a rendered run.
func _watch_rings(seconds: float) -> void:
	if DisplayServer.get_name()=="headless":
		await _beat(seconds)
	else:
		await _wait(seconds)


func _high() -> bool:
	await _ready_at(WATER.view(),.0)
	var hearing = day.immersion.stream
	if not _check(glen.has_method("ambient_pool"),"The shared water surface is available"):return false
	await _beat(1.)
	var a: int = glen.ambient_pool().ring_id
	var before: int = hearing._count
	var flags: Dictionary = glen.record._save_data()
	var time: float = clock.world_minutes
	await _watch_rings(9.)
	var b: int = glen.ambient_pool().ring_id
	_probe("rings")
	if not _check(b>a and b-a==hearing._count-before and hearing.flow.pool>.39 and flags==glen.record._save_data() \
			and is_equal_approx(time,clock.world_minutes),"One sound per new visible ripple, no writes or advancement"):return false
	before = hearing._count
	var talk = day.route.story.talk
	talk.say("Pip","Watch the pool.",14.,true)
	await _watch_rings(8.3)
	if not _check(glen.ambient_pool().ring_id>b and hearing._count==before,"Unheard rings are discarded"):return false
	talk.hush()
	await _beat(.36)
	if not _check(hearing._count==before,"Closing the conversation does not replay missed rings"):return false
	var previous: WeakRef = weakref(hearing)
	if not _check(scene.album.slots.manual(2,"By the water"),"The current slot can be saved"):return false
	var original := FileAccess.get_file_as_string(scene.album.slots.path(2))
	if not scene.album.slots.activate(2) or not await _reload():return false
	var loaded = day.immersion.stream
	if not _check(previous.get_ref()==null and loaded._count==0 and path.local_feet.distance_to(WATER.view())<.48,
			"Restored at the pool with a single listener and no invented ripple"):return false
	await _watch_rings(9.)
	var active: bool = loaded._count>0
	await _ready_at(WATER.diverter()+Vector3.UP*.045,.0)
	if not await _choose("divert"):return false
	await _ready_at(WATER.still_view(),.0)
	var prev: int = loaded._count
	await _watch_rings(9.)
	if not _check(glen.ambient_pool().diverted and loaded._count>prev and loaded.flow.pool>.7,
			"The lower pool receives a new sound after the branch actually flows"):return false
	await _ready_at(Vector3(19.67,2.24,-31.34),PI)
	return _check(active and not loaded.active() and loaded.flow.north==0. and loaded.flow.pool==0. \
			and FileAccess.get_file_as_string(scene.album.slots.path(2))==original,"A new visit hears only new water and leaves the page intact")


func _visit() -> bool:
	return await _shores() and await _high()
