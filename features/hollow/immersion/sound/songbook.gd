extends RefCounted
## Dry, mono meadow one-shots. Playback, position, pitch and buses belong to the caller.

const RATE := 24000
const ROOT := "res://features/hollow/immersion/sound/"
const COUNTS := {&"wren": 3, &"answer": 3, &"flutter": 2, &"reed": 2, &"cricket": 2}
var _cache: Dictionary = {}


func wave(id: StringName, variant: int = 0) -> AudioStreamWAV:
	if not COUNTS.has(id):
		return null
	var index := posmod(variant, int(COUNTS[id]))
	var key := "%s:%d" % [id, index]
	if not _cache.has(key):
		_cache[key] = load(ROOT + "%s_%d.wav" % [id, index]) as AudioStreamWAV
	return _cache[key]
