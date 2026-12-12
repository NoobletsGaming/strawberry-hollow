class_name WorldEvents
extends EventBus

## Chibi's announcements for one loaded world. Owned by `WorldEventsService`
## for exactly as long as the level; get it with
## `WorldEventsService.events_of(session)`. See `EventBus` for the rules: past
## tense, after the owner commits, plain data, nothing depends on hearing it.
##
## Add an event as one typed signal and one `announce_*()` method here, in the
## issue that first needs it. Listeners connect with named methods.

## An actor took items from a world pickup. `actor` is the actor's
## `WorldInterest` key (`&"runner"`), or empty if it is not tracked.
signal item_picked_up(actor: StringName, item_id: StringName, count: int, at: Vector3)
## A plant reached its last stage while the world was running. Never sent for
## time caught up on load.
signal plant_bloomed(entity: int, def: StringName)


func announce_item_picked_up(actor: StringName, item_id: StringName, count: int, at: Vector3) -> bool:
	return _announce(&"item_picked_up", [actor, item_id, count, at])


func announce_plant_bloomed(entity: int, def: StringName) -> bool:
	return _announce(&"plant_bloomed", [entity, def])
