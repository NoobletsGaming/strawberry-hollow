class_name WorldClockTime
extends WorldTime

## The session's time, read from the game's `WorldClock` autoload, which
## `LivingWorld` passes in. Without a clock the time stays at 0.

const WorldClockScript := preload("res://features/world_time/world_clock.gd")

var _clock: WorldClockScript


func _init(clock: WorldClockScript) -> void:
	_clock = clock


func now_minutes() -> float:
	return _clock.world_minutes if is_instance_valid(_clock) else 0.0
