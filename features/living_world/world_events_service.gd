class_name WorldEventsService
extends WorldService

## The world's event bus as a session service. `LivingWorld.open()` adds it
## first, so it closes last: every other service can still announce until it
## closes. On close the bus releases every listener.
##
## It also turns the simulation's outcomes into events, once per frame after
## the ticks (`SimService.outcomes_noted`).

var events := WorldEvents.new()

var _sim: SimService


static func of(world_session: WorldSession) -> WorldEventsService:
	return world_session.get_service(WorldEventsService) as WorldEventsService if world_session != null else null


## The session's bus, or null once it has closed or if it has none.
static func events_of(world_session: WorldSession) -> WorldEvents:
	var service := of(world_session)
	return service.events if service != null and not service.events.is_closed() else null


func _start() -> void:
	_sim = SimService.of(session)
	if _sim != null:
		_sim.outcomes_noted.connect(_on_outcomes_noted)


func _close() -> void:
	if _sim != null and _sim.outcomes_noted.is_connected(_on_outcomes_noted):
		_sim.outcomes_noted.disconnect(_on_outcomes_noted)
	_sim = null
	events.close()


func _on_outcomes_noted(outcomes: Array[Dictionary]) -> void:
	for outcome in outcomes:
		match outcome.kind:
			PlantRules.BLOOMED:
				events.announce_plant_bloomed(int(outcome.id), StringName(outcome.detail.get("def", &"")))
