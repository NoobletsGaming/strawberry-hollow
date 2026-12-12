class_name ShFsmDefinition
extends RefCounted

## Immutable, indexed transition rules compiled by ShFsmBuilder.

var _initial: ShFsmStateId
var _event_keys: Dictionary = {}
var _transitions_by_source: Dictionary = {}
var _compiled := false

var initial: ShFsmStateId:
	get:
		return _initial


static func _compile(
		initial: ShFsmStateId,
		events: Array[ShFsmEventId],
		transitions: Array[ShFsmTransition]
) -> ShFsmDefinition:
	if initial == null:
		return null
	var definition := ShFsmDefinition.new()
	definition._initial = ShFsmStateId.new(initial.key)
	for event_id in events:
		if event_id == null or definition._event_keys.has(event_id.key):
			return null
		definition._event_keys[event_id.key] = true
	for transition in transitions:
		if transition == null or transition.source == null or transition.event == null:
			return null
		var source_key := transition.source.key
		var event_key := transition.event.key
		if definition._transitions_by_source.has(source_key):
			var existing: Dictionary = definition._transitions_by_source[source_key]
			if existing.has(event_key):
				return null
		else:
			definition._transitions_by_source[source_key] = {}
		var by_event: Dictionary = definition._transitions_by_source[source_key]
		by_event[event_key] = ShFsmTransition.new(
			transition.key,
			transition.source,
			transition.event,
			transition.target,
			transition.guards,
			transition.tag
		)
	definition._compiled = true
	return definition


## Whether the definition declares this event ID by its stable key.
func has_event(id: ShFsmEventId) -> bool:
	return _compiled and id != null and _event_keys.has(id.key)


## Return the sole edge for this source/event pair, or null if it is absent.
func find_transition(source: ShFsmStateId, event: ShFsmEventId) -> ShFsmTransition:
	if not _compiled or source == null or event == null:
		return null
	if not _transitions_by_source.has(source.key):
		return null
	var by_event: Dictionary = _transitions_by_source[source.key]
	return by_event.get(event.key) as ShFsmTransition
