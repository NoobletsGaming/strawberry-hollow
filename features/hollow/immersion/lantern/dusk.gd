extends RefCounted
## Read-only observations of one evening. Clouds and rain come from the
## host. There is no regional forecast, new clock or saved visit history.
const YEAR := preload("res://features/hollow/immersion/year.gd")
var wet := .0
var sky := 1.
var gust := .0
var rain := .0
var exposed := false
var _wet := .0
var _cloud := .0
var _wind := .0
var _visits: Array[Vector2] = []
var _today := -1
var _season := -1
var _valid := false


func _valid_number(weather: Dictionary, key: String) -> bool:
	var n = weather.get(key)
	return typeof(n) in [TYPE_INT,TYPE_FLOAT] and is_finite(n) and n>=0. and n<=1.


func observe(weather: Dictionary) -> void:
	_valid = typeof(weather.get("sky_exposed"))==TYPE_BOOL \
			and _valid_number(weather,"cloud") and _valid_number(weather,"breeze") \
			and _valid_number(weather,"drizzle") and _valid_number(weather,"mist")
	exposed = _valid and weather.sky_exposed
	rain = float(weather.drizzle) if exposed else .0
	_wind = float(weather.breeze) if exposed else .0
	_cloud = .66*float(weather.cloud)+.34*float(weather.mist) if exposed else .0


func wake(year: YEAR) -> void:
	_today=year.absolute
	_season=year.index
	_visits.clear()
	var count := 0
	match year.index:
		0:
			if year.day>=YEAR.TERM-8:
				count=1+int(year.day>YEAR.TERM-5 and _today%3==0)
		1:
			# A second and sometimes a third light. The first visitor
			# always has a moment alone to be noticed.
			count=2+int(posmod(_today*5,7)<3)
		2:
			if year.day<7:
				count=1+int(year.day<3)
	var first := 18.63+.054*posmod(_today*3,8)
	var last := 21.44+.21*posmod(_today*7,9)
	for i in count:
		_visits.append(Vector2(first+.19*i, last-.28*i))


func expected(hour: float) -> int:
	if not is_finite(hour) or hour<0. or hour>=24.:
		return 0
	var n:=0
	for span in _visits:
		if hour>=span.x and hour<span.y:n+=1
	return n


func sample(delta:float, hour:float, breeze:float, first:bool=false) -> void:
	if not is_finite(hour) or hour<.0 or hour>=24. or not is_finite(delta) or delta<.0 or not is_finite(breeze):
		wet=.0
		sky=.0
		gust=.0
		return
	var sunlight:=smoothstep(5.6,7.5,hour)*(1.-smoothstep(17.72,19.79,hour))
	var light:=sunlight*(1.-.18*_cloud)
	var air:=lerpf(clampf(breeze,.0,1.),_wind,.35 if exposed else .0)
	# Dew at the same hour as the winter garden. A steady drizzle plumps
	# the tip of a heart. The quiet drying that follows is local animation.
	var dawn:=.0
	if _season==3 and exposed:
		dawn=smoothstep(4.7,5.4,hour)*(1.-smoothstep(6.32,6.75,hour))
	_wet=maxf(dawn,smoothstep(.035,.74,rain))
	if first:
		wet=_wet
		sky=light
		gust=air
	else:
		var dt:=minf(delta,.5)
		wet=move_toward(wet,_wet,dt*(.235 if wet<_wet else .071))
		sky=lerpf(sky,light,1.-exp(-2.*dt))
		gust=lerpf(gust,air,1.-exp(-3.7*dt))
