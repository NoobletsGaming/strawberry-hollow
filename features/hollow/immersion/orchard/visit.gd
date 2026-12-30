extends RefCounted
## A return to a pair of printed banks, on a fair morning or afternoon.
## No growth tick, interaction, sound, marker, save, or new clock. Old
## mornings and earlier unplanted hollows simply have no visitor.
const FLY := preload("res://features/hollow/immersion/orchard/hoverfly.gd")
const TRIP := preload("res://features/hollow/immersion/orchard/approach.gd")
const CENTRE := Vector3(108.8,8.2,-40.5)
const START := 8.+20./60.
const END := 15.+25./60.
const WEST := 107.72
const EAST := 109.83

var actor: FLY
var trip := TRIP.new()
var visits := 0
var _flying := false
var _away := false
var _marked := false
var _watch := .0
var _rest := .0
var _colours := 0


func wake() -> void:
	hush()
	_away = false
	_marked = false
	visits = 0
	_rest = .0


func hush() -> void:
	_flying = false
	_watch = .0
	if is_instance_valid(actor) and actor.visible:
		actor.hide()


# A low orbit can pass directly through the returning wings. Change only
# the render rig. The flight, including a landing, carries on out of sight.
func lens(eye: Vector3) -> void:
	if not _flying or not is_instance_valid(actor):
		return
	var radius := .207 if actor.visible else .279
	var show := not eye.is_finite() or eye.distance_squared_to(actor.position)>radius*radius
	if actor.visible!=show:
		actor.visible = show


static func mild(hour: float, season: int, weather: Dictionary) -> bool:
	if not is_finite(hour) or hour<START or hour>=END or season not in [0,1]:
		return false
	if weather.is_empty():
		return true
	if weather.get(&"sky_exposed",false) != true:
		return false
	for key in [&"drizzle",&"mist",&"breeze"]:
		var n: Variant = weather.get(key)
		if typeof(n) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(n) or n<.0 or n>1.:
			return false
	return weather.drizzle<.04 and weather.mist<.83 and weather.breeze<.91


# A small difference in the approach belongs to the first two flowers,
# even after one is replaced. Only their living, open tips are ever used
# for landing. Read the public album once on a return from the west path.
func _pair(field: Object) -> bool:
	if not field.has_method(&"keepsakes"):
		return false
	for memory in field.keepsakes():
		if not memory is Dictionary:
			continue
		var code := str(memory.get(&"code",""))
		if code.begins_with("rain:garden:") and code.length()==21 and code[16]==":":
			_colours = posmod(code.hash(),157)
			return true
	return false


func _tips(rain: Object) -> Array[Vector3]:
	var found: Array[Vector3] = []
	for p: Vector3 in rain.open_petals():
		# Ignore missing, non-finite or out-of-frame points, never seek
		# the origin of a half-loaded prop.
		if not p.is_finite() or absf(p.z-CENTRE.z)>.49 or p.y<8.21 or p.y>8.78:
			continue
		if minf(absf(p.x-WEST),absf(p.x-EAST))<.42:
			found.append(p)
	return found


func _arrive(host: Node3D, open: Array[Vector3], feet: Vector3, today: int) -> void:
	var choice := Vector3.INF
	for tip in open:
		if not choice.is_finite() or feet.distance_squared_to(tip)<feet.distance_squared_to(choice):
			choice = tip
	var left := choice.x<CENTRE.x if choice.is_finite() else feet.x<CENTRE.x
	var cross := Vector3(WEST if left else EAST,8.54,CENTRE.z)
	var natural := .13*float(_colours+3*today+visits)
	trip.begin(choice, cross, feet.x<cross.x, natural)
	if not is_instance_valid(actor):
		actor = FLY.new()
		actor.hide()
		host.add_child(actor)
		actor.setup()
	trip.apply(actor,.0)
	actor.show()
	_flying = true
	_marked = false
	visits += 1
	_rest = 31.
	_watch = .0


func advance(host: Node3D, day: Object, dt: float, feet: Vector3, speed: float,
		held: bool, hour: float, season: int, today: int) -> void:
	if not feet.is_finite() or not is_finite(dt) or dt<=.0:
		hush()
		return
	_rest = maxf(.0,_rest-dt)
	var d := Vector2(feet.x-CENTRE.x,feet.z-CENTRE.z).length_squared()
	if d>=7.5*7.5:
		_away = true
		_marked = false
		hush()
		return
	var flying := _flying and is_instance_valid(actor)
	if not flying and ((not _marked and not _away) or d>5.55*5.55):
		_watch = .0
		return
	var field: Object = day.get(&"glen")
	if not is_instance_valid(field):
		hush()
		return
	if _away:
		_away = false
		_marked = _pair(field)
	if not _marked and not flying:
		return
	var rain: Object = field.get(&"rain")
	if held or not is_instance_valid(rain) or not rain.has_method(&"still_for_visitors") \
			or not rain.has_method(&"open_petals") or not rain.still_for_visitors() \
			or not mild(hour,season,day.weather() if day.has_method(&"weather") else {}):
		hush()
		return
	if flying:
		if trip.age + dt >= trip.length() or not trip.follow(_tips(rain)):
			hush()
			return
		trip.apply(actor,trip.age+dt)
		return
	if _rest>.0 or d<1.05*1.05 or d>5.25*5.25 or absf(feet.y-CENTRE.y)>.61 \
			or not is_finite(speed) or speed>.69:
		_watch = .0
		return
	_watch += dt
	if _watch>=.82:
		_arrive(host,_tips(rain),feet,today)
