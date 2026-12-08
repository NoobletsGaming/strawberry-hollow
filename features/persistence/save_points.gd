extends Node

## The one place that says when the game should save (autoload `SavePoints`).
## Anything with durable state connects to `save_point` and writes its own file,
## so every save happens at the same moments and no feature adds its own
## quit or backgrounding hooks.

## reason is one of: scene_changed, interval, close, background, exit.
signal save_point(reason: StringName)

## Real seconds between saves while the game runs, in case of a crash.
const INTERVAL_SEC := 60.0

var _elapsed := 0.0


func _ready() -> void:
	get_tree().scene_changed.connect(request.bind(&"scene_changed"))


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed >= INTERVAL_SEC:
		_elapsed = 0.0
		request(&"interval")


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_CLOSE_REQUEST:
			request(&"close")
		NOTIFICATION_APPLICATION_PAUSED:
			request(&"background")


## get_tree().quit() sends no close request, so also save as the game exits.
func _exit_tree() -> void:
	request(&"exit")


func request(reason: StringName) -> void:
	save_point.emit(reason)
