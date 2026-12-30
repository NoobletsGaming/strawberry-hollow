extends RefCounted
## Dry one-shots for the young wren. The caller owns timing, position and gain.

const ROOT := "res://features/hollow/immersion/family/sound/"
const COUNTS := {&"peep": 3, &"hop": 2}
## Start, length and relative strength, matching make_clips.py.
const NOTES := [
	[[.012, .16, .78], [.225, .19, 1.0]],
	[[.018, .23, 1.0]],
	[[.012, .14, .82], [.205, .16, 1.0], [.415, .14, .68]],
]
var _cache: Dictionary = {}


func wave(kind: StringName, variant: int = 0) -> AudioStreamWAV:
	if not COUNTS.has(kind):
		return null
	var index := posmod(variant, int(COUNTS[kind]))
	var key := "%s:%d" % [kind, index]
	if not _cache.has(key):
		_cache[key] = load(ROOT + "%s_%d.wav" % [kind, index]) as AudioStreamWAV
	return _cache[key]


## The same voiced envelope as the rendered phrase, in seconds since play().
## Silent gaps stay still, even when the caller changes the playback rate.
static func throat(variant: int, seconds: float) -> float:
	if not is_finite(seconds) or seconds < 0.0:
		return 0.0
	var notes: Array = NOTES[posmod(variant, NOTES.size())]
	for i in notes.size():
		var note: Array = notes[i]
		var u := (seconds - float(note[0])) / float(note[1])
		if u <= 0.0 or u >= 1.0:
			continue
		var envelope := smoothstep(0.0, .16, u) * (1.0 - smoothstep(.58, 1.0, u))
		envelope *= .84 + .16 * sin(TAU * (u * (2.2 + .23 * i) + .08))
		return envelope * float(note[2])
	return 0.0
