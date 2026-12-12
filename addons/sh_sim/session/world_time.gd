class_name WorldTime
extends RefCounted

## The world's authoritative time, in game minutes, as the session reads it.
## The game supplies a subclass that reads its own clock; tests supply one
## they set by hand. The addon never looks a clock up itself.


## Game minutes since the world began. Never goes backwards on the authority.
func now_minutes() -> float:
	return 0.0
