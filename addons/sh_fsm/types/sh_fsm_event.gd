class_name ShFsmEvent
extends RefCounted

## Typed event base. Subclasses may add validated payload fields.

var _id: ShFsmEventId

var id: ShFsmEventId:
	get:
		return _id


func _init(id: ShFsmEventId) -> void:
	_id = ShFsmEventId.new(id.key) if id != null else null
