class_name SavePointsBridge
extends WorldService

## Passes the game's `SavePoints` moments to the session: window close, quit,
## Android backgrounding and the interval save. `scene_changed` is not passed
## on: it arrives after the old level, and its session, are gone, so the
## session saves on its own exit instead. `LivingWorld` passes the autoload in.
## Replaced by the sh_save world scope in #102.

const SavePointsScript := preload("res://features/persistence/save_points.gd")
const FORWARDED: Array[StringName] = [&"close", &"exit", &"background", &"interval"]

var _save_points: SavePointsScript


func _init(save_points: SavePointsScript) -> void:
	_save_points = save_points


func _start() -> void:
	if is_instance_valid(_save_points) and not _save_points.save_point.is_connected(_on_save_point):
		_save_points.save_point.connect(_on_save_point)


func _close() -> void:
	if is_instance_valid(_save_points) and _save_points.save_point.is_connected(_on_save_point):
		_save_points.save_point.disconnect(_on_save_point)
	_save_points = null


func _on_save_point(reason: StringName) -> void:
	if session != null and FORWARDED.has(reason):
		session.save(reason)
