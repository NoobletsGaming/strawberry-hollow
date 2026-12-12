class_name ShFsmBuilder
extends RefCounted

## Mutable declaration builder. Every build produces an independent definition.

var _states: Array[ShFsmStateId] = []
var _events: Array[ShFsmEventId] = []
var _transitions: Array[ShFsmTransition] = []


func add_state(id: ShFsmStateId) -> void:
	_states.append(id)


func add_event(id: ShFsmEventId) -> void:
	_events.append(id)


func add_transition(edge: ShFsmTransition) -> void:
	_transitions.append(edge)


## Validate declarations in insertion order and compile independent indexes.
func build(initial: ShFsmStateId) -> ShFsmBuildResult:
	var errors: Array[String] = []
	var state_keys: Dictionary = {}
	var event_keys: Dictionary = {}
	var transition_keys: Dictionary = {}
	var transitions_by_pair: Dictionary = {}

	for index in _states.size():
		var id := _states[index]
		if id == null:
			errors.append("State at index %d has no ID." % index)
			continue
		var key := id.key
		if _is_blank(key):
			errors.append("State at index %d has a blank ID." % index)
			continue
		if state_keys.has(key):
			errors.append("State ID '%s' is declared more than once." % key)
			continue
		state_keys[key] = true

	for index in _events.size():
		var id := _events[index]
		if id == null:
			errors.append("Event at index %d has no ID." % index)
			continue
		var key := id.key
		if _is_blank(key):
			errors.append("Event at index %d has a blank ID." % index)
			continue
		if event_keys.has(key):
			errors.append("Event ID '%s' is declared more than once." % key)
			continue
		event_keys[key] = true

	if initial == null:
		errors.append("Initial state has no ID.")
	elif _is_blank(initial.key):
		errors.append("Initial state ID is blank.")
	elif not state_keys.has(initial.key):
		errors.append("Initial state '%s' is not declared." % initial.key)

	for index in _transitions.size():
		var edge := _transitions[index]
		if edge == null:
			errors.append("Transition at index %d is missing." % index)
			continue

		if _is_blank(edge.key):
			errors.append("Transition at index %d has a blank key." % index)
		elif transition_keys.has(edge.key):
			errors.append("Transition key '%s' is declared more than once." % edge.key)
		else:
			transition_keys[edge.key] = true

		var source_key: StringName = &""
		var target_key: StringName = &""
		var event_key: StringName = &""
		if edge.source == null:
			errors.append("Transition '%s' has no source state." % edge.key)
		else:
			source_key = edge.source.key
			if _is_blank(source_key):
				errors.append("Transition '%s' has a blank source state ID." % edge.key)
			elif not state_keys.has(source_key):
				errors.append("Transition '%s' references undeclared source state '%s'." % [edge.key, source_key])
		if edge.target == null:
			errors.append("Transition '%s' has no target state." % edge.key)
		else:
			target_key = edge.target.key
			if _is_blank(target_key):
				errors.append("Transition '%s' has a blank target state ID." % edge.key)
			elif not state_keys.has(target_key):
				errors.append("Transition '%s' references undeclared target state '%s'." % [edge.key, target_key])
		if edge.event == null:
			errors.append("Transition '%s' has no event ID." % edge.key)
		else:
			event_key = edge.event.key
			if _is_blank(event_key):
				errors.append("Transition '%s' has a blank event ID." % edge.key)
			elif not event_keys.has(event_key):
				errors.append("Transition '%s' references undeclared event '%s'." % [edge.key, event_key])

		if (not _is_blank(source_key) and not _is_blank(target_key)
				and source_key == target_key):
			errors.append("Transition '%s' is a self-edge." % edge.key)

		for guard_key in edge.guards:
			if _is_blank(guard_key):
				errors.append("Transition '%s' has a blank guard key." % edge.key)

		if (edge.source != null and edge.event != null
				and not _is_blank(source_key) and not _is_blank(event_key)):
			if not transitions_by_pair.has(source_key):
				transitions_by_pair[source_key] = {}
			var by_event: Dictionary = transitions_by_pair[source_key]
			if by_event.has(event_key):
				errors.append("More than one transition uses source '%s' and event '%s'." % [source_key, event_key])
			else:
				by_event[event_key] = true

	if not errors.is_empty():
		return ShFsmBuildResult.new(null, errors)

	var definition := ShFsmDefinition._compile(initial, _events, _transitions)
	if definition == null:
		return ShFsmBuildResult.new(null, ["Definition compilation failed after validation."])
	return ShFsmBuildResult.new(definition)


func _is_blank(key: StringName) -> bool:
	return String(key).strip_edges().is_empty()
