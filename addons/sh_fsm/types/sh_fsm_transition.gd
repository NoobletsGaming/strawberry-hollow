class_name ShFsmTransition
extends RefCounted

## Immutable declaration of one source/event/target edge.

var _key: StringName
var _source: ShFsmStateId
var _event: ShFsmEventId
var _target: ShFsmStateId
var _guards: Array[StringName] = []
var _tag: StringName

var key: StringName:
	get:
		return _key
var source: ShFsmStateId:
	get:
		return _source
var event: ShFsmEventId:
	get:
		return _event
var target: ShFsmStateId:
	get:
		return _target
var guards: Array[StringName]:
	get:
		return _guards
var tag: StringName:
	get:
		return _tag


func _init(
		key: StringName,
		source: ShFsmStateId,
		event: ShFsmEventId,
		target: ShFsmStateId,
		guards: Array[StringName] = [],
		tag: StringName = &""
) -> void:
	_key = key
	_source = ShFsmStateId.new(source.key) if source != null else null
	_event = ShFsmEventId.new(event.key) if event != null else null
	_target = ShFsmStateId.new(target.key) if target != null else null
	_guards.assign(guards)
	_guards.make_read_only()
	_tag = tag
