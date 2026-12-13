extends "res://tests/sandboxed_test.gd"
## The world's event bus inside a world session: a plant that reaches its last
## stage announces `plant_bloomed` once, after the frame's ticks; catch-up
## announces nothing; a pickup in a level opened with `LivingWorld.open`
## announces `item_picked_up` with the actor's interest key; and after each of
## several visits nothing listens and no bus or session is left alive.
##
## godot --headless --path . --script res://tests/run_all.gd -- --filter world_events

const STRAWBERRY := "res://features/items/strawberry/strawberry_pickup.tscn"
const VISITS := 5


class FakeTime extends WorldTime:
	var minutes := 0.0

	func now_minutes() -> float:
		return minutes


class FakeRunner extends CharacterBody3D:
	func accept_pickup(_definition: Resource, quantity: int) -> int:
		return quantity


## Outlives every level, like a HUD or an autoload would.
class Listener extends Node:
	var blooms: Array = []
	var pickups: Array = []

	func on_plant_bloomed(entity: int, def: StringName) -> void:
		blooms.append([entity, def])

	func on_item_picked_up(actor: StringName, item_id: StringName, count: int, at: Vector3) -> void:
		pickups.append([actor, item_id, count, at])


var _failed := false
var _count := 0
var _listener: Listener


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	_count += 1
	if not condition:
		_failed = true
		printerr("FAIL: " + message)


func _run() -> void:
	_listener = Listener.new()
	root.add_child(_listener)
	await _bloom_announces_once()
	await _catch_up_announces_nothing()
	await _pickups_announce_and_visits_leave_nothing()
	_listener.queue_free()
	print("=== WORLD EVENTS: %d checks, %s ===" % [_count, "FAILED" if _failed else "passed"])
	quit(1 if _failed else 0)


## A flower that blooms after 10 moist minutes.
func _catalog() -> PlantCatalog:
	var def := PlantDef.new()
	def.id = &"test_quick_flower"
	def.stage_names = PackedStringArray(["bud", "bloom"])
	def.stage_minutes = PackedFloat64Array([10.0])
	def.nectar_capacity = 0.0
	var catalog := PlantCatalog.new()
	catalog.add(def)
	return catalog


## A bare session like `LivingWorld.open` makes: the bus first, then the sim.
func _sim_session(time: FakeTime) -> WorldSession:
	var session := WorldSession.new()
	session.time = time
	session.add_service(WorldEventsService.new())
	var sim := SimService.new(7)
	session.add_service(sim)
	PlantRules.install(sim.scheduler, _catalog())
	return session


func _bloom_announces_once() -> void:
	var time := FakeTime.new()
	var session := _sim_session(time)
	root.add_child(session)
	session.start()
	var events := WorldEventsService.events_of(session)
	events.plant_bloomed.connect(_listener.on_plant_bloomed)
	var sim := SimService.of(session)
	var flower := sim.world.spawn(PlantSpawn.components(_catalog().find(&"test_quick_flower")))
	time.minutes = 5.0
	await physics_frame
	await physics_frame
	_check(_listener.blooms.is_empty(), "Nothing blooms before the last stage")
	time.minutes = 12.0
	await physics_frame
	await physics_frame
	_check(_listener.blooms == [[flower, &"test_quick_flower"]], "Reaching the last stage announces plant_bloomed once: %s" % [_listener.blooms])
	_check(sim.world.pending_outcomes() == 0, "Published outcomes are taken")
	time.minutes = 60.0
	await physics_frame
	await physics_frame
	_check(_listener.blooms.size() == 1, "A plant that holds its last stage does not announce again")
	session.queue_free()
	await process_frame
	_check(events.is_closed() and events.listener_count() == 0, "Closing the session releases the bus's listeners")
	_listener.blooms.clear()


func _catch_up_announces_nothing() -> void:
	var time := FakeTime.new()
	var session := _sim_session(time)
	var sim := SimService.of(session)
	sim.world.spawn(PlantSpawn.components(_catalog().find(&"test_quick_flower")))
	var ran := sim.scheduler.catch_up(120.0)
	_check(ran == 120 and sim.world.pending_outcomes() == 0, "Catch-up notes no outcomes (%d ticks)" % ran)
	_check(sim.world.records_outcomes, "Catch-up restores outcome recording")
	time.minutes = 120.0
	root.add_child(session)
	session.start()
	WorldEventsService.events_of(session).plant_bloomed.connect(_listener.on_plant_bloomed)
	sim.world.spawn(PlantSpawn.components(_catalog().find(&"test_quick_flower")))
	time.minutes = 135.0
	await physics_frame
	await physics_frame
	_check(_listener.blooms.size() == 1, "Only the plant that bloomed while running announces: %s" % [_listener.blooms])
	session.queue_free()
	await process_frame


func _pickups_announce_and_visits_leave_nothing() -> void:
	var sessions_before := WorldSession.live_count()
	var buses_before := EventBus.live_count()
	for visit in VISITS:
		var level := Node3D.new()
		level.name = "EventsLevel%d" % visit
		var runner := FakeRunner.new()
		level.add_child(runner)
		var pickup := (load(STRAWBERRY) as PackedScene).instantiate() as Node3D
		pickup.position = Vector3(2.0, 0.0, 0.0)
		level.add_child(pickup)
		root.add_child(level)
		var session := LivingWorld.open(level, &"test_world_events", runner, false)
		var events := WorldEventsService.events_of(session)
		_check(events != null, "Visit %d: every session has a bus" % visit)
		events.item_picked_up.connect(_listener.on_item_picked_up)
		events.plant_bloomed.connect(_listener.on_plant_bloomed)
		var item_id: StringName = pickup.get("item_definition").id
		pickup.call("take", runner, pickup.global_position)
		_check(_listener.pickups.size() == 1, "Visit %d: one pickup announces once" % visit)
		if _listener.pickups.size() == 1:
			var heard: Array = _listener.pickups[0]
			_check(heard[0] == &"runner" and heard[1] == item_id and heard[2] >= 1 and heard[3].is_equal_approx(Vector3(2.0, 0.0, 0.0)),
				"Visit %d: the announcement names the runner, the item, the count and the place: %s" % [visit, heard])
		for connection in events.connections():
			_check(connection.named, "Visit %d: listeners are named methods" % visit)
		_listener.pickups.clear()
		level.queue_free()
		await process_frame
		await process_frame
		_check(events.is_closed() and events.listener_count() == 0, "Visit %d: nothing listens after leaving the level" % visit)
		_check(_listener.get_incoming_connections().is_empty(), "Visit %d: the long-lived listener holds no connections" % visit)
		events = null
	_check(WorldSession.live_count() == sessions_before, "Repeat visits leave no session (%d, was %d)" % [WorldSession.live_count(), sessions_before])
	_check(EventBus.live_count() == buses_before, "Repeat visits leave no bus (%d, was %d)" % [EventBus.live_count(), buses_before])
