extends Node

## Temporary: swallows every press while the profiler measures.


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _input(_event: InputEvent) -> void:
	get_viewport().set_input_as_handled()
