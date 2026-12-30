extends RefCounted
## A day belongs to WorldClock. This small, read-only calendar only answers
## who might visit the twig at a given minute. The birds own no game time.
const MORNING := Vector2(6.0, 10.25)
const LAST_LIGHT := Vector2(16.16, 18.72)

static func visiting(day: int, hour: float, which: int) -> bool:
	if not is_finite(hour) or hour < 0. or hour >= 24. or which < 0 or which > 1:
		return false
	# First light and the evening chorus are more social than midday.
	var rise := MORNING.x + .08*posmod(day*3 + which, 5)
	var leave := MORNING.y + .21*posmod(day*5 + which*3, 6)
	var late := LAST_LIGHT.x + .22*posmod(day*3 + which*4, 5)
	var dusk := LAST_LIGHT.y - .10*posmod(day*5 + which, 4)
	if (hour >= rise and hour < leave) or (hour >= late and hour < dusk):
		return true
	var noon := 12.1 + .68*posmod(day + 2*which, 4)
	return hour >= noon and hour < noon + .56 + .12*posmod(day+which, 3)


static func insects(hour: float) -> bool:
	return is_finite(hour) and hour>=0. and hour<24. and (hour < 5.64 or hour >= 18.8)


static func breeze(seconds: float, day: int) -> float:
	var t := seconds + 8.71 * posmod(day, 37)
	var puff := .5 + .32*sin(.571*t + .76) + .18*sin(.953*t - .27)
	return .10 + .11*sin(.86*t)*sin(.86*t) + .76*smoothstep(.38, .99, puff)


## Time relative to the beginning of the *same* dry sound as the player
## hears. Gaps in the phrase are visible even with effects turned down.
const NOTES := [
	[[.015,.135,.15,.25,.29,.48,.51,.61,.65,.85], [.012,.202,.22,.37,.39,.49],
		[.018,.138,.16,.29,.32,.47,.51,.62,.65,.75,.78,1.]],
	[[.018,.178,.21,.38], [.012,.182,.22,.36,.39,.5], [.015,.195,.23,.37,.40,.53]]
]

static func throat(voice: int, variant: int, t: float) -> float:
	if t < -.03 or t > 1.1:
		return 0.
	var notes: Array = NOTES[voice][variant]
	for i in range(0, notes.size(), 2):
		var start: float = notes[i]
		var stop: float = notes[i+1]
		if t < stop and t >= start - .025:
			var opening := smoothstep(start-.025, start+.018, t)
			return opening*(1.-smoothstep(stop-.036,stop+.01,t))
	return 0.
