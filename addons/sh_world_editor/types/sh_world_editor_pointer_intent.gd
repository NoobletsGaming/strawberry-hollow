class_name ShWorldEditorPointerIntent
extends RefCounted
## Normalized pointer event shared by mouse, touch, and injected test tools.

enum Phase {
	PRESS,
	MOVE,
	RELEASE,
	CANCEL,
}

enum Source {
	MOUSE,
	TOUCH,
}

var phase: Phase = Phase.MOVE
var source: Source = Source.MOUSE
var pointer_id: int = 0
var position: Vector2 = Vector2.ZERO
var relative: Vector2 = Vector2.ZERO
var button_index: MouseButton = MOUSE_BUTTON_LEFT


func _init(value_phase: Phase = Phase.MOVE, value_source: Source = Source.MOUSE,
		value_pointer_id: int = 0, value_position: Vector2 = Vector2.ZERO,
		value_relative: Vector2 = Vector2.ZERO,
		value_button_index: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	phase = value_phase
	source = value_source
	pointer_id = value_pointer_id
	position = value_position
	relative = value_relative
	button_index = value_button_index
