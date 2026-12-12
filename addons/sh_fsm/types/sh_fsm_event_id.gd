class_name ShFsmEventId
extends RefCounted

## Stable value identity for an event in a finite state machine definition.

var _key: StringName

var key: StringName:
	get:
		return _key


func _init(key: StringName) -> void:
	_key = key
