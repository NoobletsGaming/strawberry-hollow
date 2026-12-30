extends Node3D
## The grove score, canopy and crossing use their original players. These
## three voices are placed on actual water in the Reach and the upper pools.
const MIX := preload("res://features/hollow/immersion/stream/current.gd")
const WATER := preload("res://features/hollow/immersion/stream/sound/water.gd")
const BUS := &"Foley"
var flow := MIX.new()
var _book := WATER.new()
var _channels: Array[AudioStreamPlayer3D] = []
var _prior := Vector3.INF
var _rush_wait := 13.8
var _count := 0
var _variant := 0


func setup() -> void:
	name = "AlongTheWater"
	if DisplayServer.get_name()=="headless" or AudioServer.get_bus_index(BUS)<0:
		return
	for i in 3:
		var track := AudioStreamPlayer3D.new()
		track.bus = BUS
		track.name = ["Riffle","ReedBed","LittleRings"][i]
		track.unit_size = 5.4 if i<2 else 6.1
		track.max_distance = 14.72 if i<2 else 13.8
		track.panning_strength = .56 if i<2 else .73
		track.volume_db = -80.
		track.max_db = -12.6 if i<2 else -10.5
		track.attenuation_filter_cutoff_hz = 5700.
		if i<2:
			track.position = MIX.source(MIX.ISLE[i])
		add_child(track)
		_channels.append(track)


func active() -> bool:
	return _prior.is_finite()


func hush() -> void:
	flow.hush()
	_prior = Vector3.INF
	_rush_wait = 13.8
	for item in _channels:
		if item.playing or item.stream_paused:
			item.stop()


func _layer(i: int, gain: float) -> void:
	if _channels.is_empty():
		return
	var voice := _channels[i]
	if gain<.002:
		if voice.playing:
			voice.stop()
		return
	if not voice.stream:
		voice.stream = _book.wave(&"current",i)
	if not voice.stream:
		return
	voice.volume_db = (-13.6 if i==0 else -12.) + linear_to_db(gain)
	if not voice.playing:
		voice.play(fposmod(flow.elapsed,voice.stream.get_length()))


func _accent(sound: StringName, at: Vector3, volume: float) -> void:
	if not at.is_finite():
		return
	if not _channels.is_empty():
		var voice := _channels[2]
		if voice.playing:
			return
		voice.stream = _book.wave(sound,_variant)
		if not voice.stream:
			return
		voice.position = at
		voice.volume_db = volume
		voice.pitch_scale = 1.02 if _variant==0 else .93
		voice.play()
	_count += 1
	_variant = 1-_variant


func advance(dt: float, feet: Vector3, held: bool, glen: Node, creek: float = 0.) -> void:
	if not is_instance_valid(glen) or not glen.has_method("ambient_status") or feet.x<48. or not feet.is_finite():
		if active():
			hush()
		return
	if feet.distance_squared_to(_prior)>3.5*3.5:
		hush()
	_prior = feet
	var state: Dictionary = glen.ambient_status()
	var where: StringName = state.get("dominant",&"")
	var pools: Dictionary = {}
	if where in [&"pool",&"fern"] and glen.has_method("ambient_pool"):
		pools = glen.ambient_pool()
	var fresh := flow.step(dt,feet,state,held,pools)
	# Older trail mixes use z alone and can still carry the original creek
	# across the southern crossing. Make room for that recording if present.
	var room := 1.-.88*smoothstep(.015,.49,creek)
	_layer(0,flow.north*room)
	_layer(1,flow.south*room)
	if flow.quiet:
		if not _channels.is_empty() and _channels[2].playing:
			_channels[2].volume_db -= minf(dt,.12)*200.
			if _channels[2].volume_db< -63.:
				_channels[2].stop()
		_rush_wait = maxf(_rush_wait,4.5)
		return
	if fresh:
		var at: Vector3 = pools.get("point",MIX.POOLS.MAIN)
		if at.distance_to(MIX.POOLS.MAIN)<1.34:
			if flow.lower and feet.distance_to(MIX.POOLS.STILL)<feet.distance_to(at):
				at = MIX.POOLS.STILL
			_accent(&"ring",at,-11.8+linear_to_db(maxf(.001,flow.pool)))
	elif where==&"stream":
		_rush_wait -= dt
		if _rush_wait<=0.:
			var at := MIX.source(-34.7 if feet.z< -33.6 else -28.46)
			if at.distance_to(feet)<5.46:
				_accent(&"rush",at,-24.)
			_rush_wait = 16.+5.2*sin(_count*7.3)


func _notification(what: int) -> void:
	if what in [NOTIFICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		hush()
