class_name WorldClockTime
extends WorldTime

## The session's time, read from the game's `WorldClock` autoload.


func now_minutes() -> float:
	return WorldClock.world_minutes
