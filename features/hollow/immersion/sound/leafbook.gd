extends RefCounted
## Short, dry seasonal gestures. The caller owns playback and spatial mixing.

const ROOT := "res://features/hollow/immersion/sound/seasonal/"
const COUNTS := {&"nest": 2, &"leaf": 2, &"seed": 2, &"stem": 2}
var _cache: Dictionary = {}


func wave(kind: StringName, variant: int = 0) -> AudioStreamWAV:
	if not COUNTS.has(kind):
		return null
	var index := posmod(variant, int(COUNTS[kind]))
	var key := "%s:%d" % [kind, index]
	if not _cache.has(key):
		_cache[key] = load(ROOT + "%s_%d.wav" % [kind, index]) as AudioStreamWAV
	return _cache[key]
