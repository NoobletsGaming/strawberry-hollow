class_name SavePointsBridge
extends WorldService

## Passes the game's `SavePoints` moments to the session: window close, quit,
## Android backgrounding and the interval save. `scene_changed` is not passed
## on: it arrives after the old level, and its session, are gone, so the
## session saves on its own exit instead. Replaced by the sh_save world scope
## in #102.

const FORWARDED: Array[StringName] = [&"close", &"exit", &"background", &"interval"]


func _start() -> void:
	if not SavePoints.save_point.is_connected(_on_save_point):
		SavePoints.save_point.connect(_on_save_point)


func _close() -> void:
	if SavePoints.save_point.is_connected(_on_save_point):
		SavePoints.save_point.disconnect(_on_save_point)


func _on_save_point(reason: StringName) -> void:
	if session != null and FORWARDED.has(reason):
		session.save(reason)
