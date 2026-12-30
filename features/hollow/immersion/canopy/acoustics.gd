extends RefCounted
## The older trail and the later gardens share two original player nodes.
## Shape only those layers. Neither the music nor the bus gains change.
var amount := .0


static func outside(hour: float, season: int, east: float, breeze: float) -> float:
	if not is_finite(hour) or hour<0. or hour>=24. or not is_finite(east) or not is_finite(breeze):
		return 0.
	# Let the air wake a little before the birds and fall away at twilight.
	var day := smoothstep(5.2,7.2,hour)*(1.-smoothstep(17.5,19.9,hour))
	var coat := 1.-.24*float(season==3)
	var wind := .94+.12*clampf(breeze,.0,1.)
	# A garden note, the two pools and the river each have a softer sound
	# of their own. Do not carry the full forest into those clearings.
	var near_garden := smoothstep(29.75,35.5,east)
	var near_water := smoothstep(48.,57.,east)
	return (.35+.29*day)*coat*wind*(1.-.64*near_garden-.13*near_water)


func shape(dt: float, open_air: float, inside: float, quiet: bool, stopped: bool) -> float:
	if not is_finite(dt) or dt<=.0:
		return amount
	if not is_finite(open_air) or not is_finite(inside):
		open_air=.0
		inside=1.
	var target := clampf(open_air,0.,1.)*lerpf(1.,.18,smoothstep(.0,.88,inside))
	if quiet:
		target*=.39
	if stopped:
		target=.0
	# A quick soft exit, followed by a longer breath on returning.
	var rate := 21. if stopped else (8.2 if target<amount else 2.14)
	amount = lerpf(amount,target,1.-exp(-rate*minf(dt,.16)))
	if amount<.00015 and target==.0:
		amount=.0
	return amount
