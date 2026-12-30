extends RefCounted
## Route-local mix. No animation, clock or save is advanced by this listener.
const MAP := preload("res://features/hollow/glen/land/reach_map.gd")
const POOLS := preload("res://features/hollow/glen/land/bank_water.gd")
const ISLE := Vector2(-39.3,-30.8)
const EDGE := 95.
var north := 0.
var south := 0.
var pool := 0.
var quiet := true
var elapsed := 0.
var lower := false
var _fed := 0.
var _last_ring := -1
var _resume := 0.


static func source(z: float) -> Vector3:
	return Vector3(MAP.stream_x(z), MAP.water_y(z)+.02, z)


func hush() -> void:
	north = 0.
	south = 0.
	pool = 0.
	_resume = 0.
	_fed = 0.
	lower = false
	_last_ring = -1
	quiet = true


func _smooth(gain: float, target: float, dt: float) -> float:
	var rate := .82 if target>gain else (13. if quiet else 3.9)
	return lerpf(gain, target, 1.-exp(-rate*dt))


func step(delta: float, feet: Vector3, status: Dictionary, held: bool, rings: Dictionary) -> bool:
	if not feet.is_finite() or not is_finite(delta) or delta<=0.:
		hush()
		return false
	var dt := minf(.12,delta)
	elapsed += dt
	var where: StringName = status.get("dominant",&"")
	var near_river := where in [&"stream",&"woodland"] and feet.x<EDGE
	var near_pool := where in [&"fern",&"pool"]
	quiet = held or status.get("quiet",true) or not status.get("outdoor",false) or not (near_river or near_pool)
	_resume = 0. if quiet else _resume+dt
	var mix_a := 0.
	var mix_b := 0.
	var weight := 0.
	var ring := int(rings.get("ring_id",-1)) if near_pool else -1
	# The water takes a moment to reach the lower pool after turning the
	# leaf. Newer surfaces may report the second splash explicitly.
	_fed = _fed+dt if near_pool and rings.get("diverted",false) else 0.
	lower = _fed>=.95
	var splash := false
	if not quiet and near_river:
		var at := clampf(feet.z,MAP.Z_MIN,MAP.Z_MAX)
		var d := feet.distance_to(source(at))
		var level := (1.-smoothstep(2.,8.3,d))*.96
		var ratio := smoothstep(ISLE.x-1.,ISLE.y+1.,at)
		mix_a = level*sqrt(1.-ratio)*(.92+.07*sin(.49*elapsed))
		mix_b = level*sqrt(ratio)*(.92+.06*cos(.33*elapsed))
	elif not quiet and near_pool:
		var d := feet.distance_to(POOLS.MAIN)
		if _fed>=.95:
			d = minf(d,feet.distance_to(POOLS.STILL))
		weight = 1.-smoothstep(3.,6.41,d)
		splash = _resume>.64 and weight>.17 and _last_ring>=0 and ring>_last_ring
		if splash:
			lower = rings.get("second",lower)
	# Consume even the rings we didn't hear. Reading a page can never
	# queue up a cluster of old splashes for the moment the page closes.
	_last_ring = ring
	north = _smooth(north,mix_a,dt)
	south = _smooth(south,mix_b,dt)
	pool = _smooth(pool,weight,dt)
	return splash
