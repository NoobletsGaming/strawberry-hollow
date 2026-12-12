class_name ShFsmStateId
extends RefCounted

## Stable value identity for a state in a finite state machine definition.

var _key: StringName

var key: StringName:
	get:
		return _key


func _init(key: StringName) -> void:
	_key = key
