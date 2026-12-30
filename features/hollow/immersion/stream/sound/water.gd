extends RefCounted
## Dry mono water beds and water-side details. The caller owns all playback.

const ROOT := "res://features/hollow/immersion/stream/sound/"
const COUNTS := {&"current": 2, &"ring": 2, &"rush": 2}
var _cache: Dictionary = {}


func wave(kind: StringName, variant: int = 0) -> AudioStreamWAV:
	if not COUNTS.has(kind):
		return null
	var index := posmod(variant, int(COUNTS[kind]))
	var key := "%s:%d" % [kind, index]
	if not _cache.has(key):
		_cache[key] = load(ROOT + "%s_%d.wav" % [kind, index]) as AudioStreamWAV
	return _cache[key]
