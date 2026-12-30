extends "res://tests/sandboxed_test.gd"
## The live rainwater materials follow the shared clock and water levels.
## This checks CPU geometry and material inputs without rendering or readback.

const RILL := preload("res://features/hollow/glen/rain/runnels.gd")
const DAY := preload("res://features/hollow/morning/day.gd")
const AIR := preload("res://features/hollow/morning/canopy_weather.gd")
const CLOCK := preload("res://features/world_time/world_clock.gd")

class WeatherSource extends Node:
	var sample := {}

	func weather() -> Dictionary:
		return sample.duplicate()

var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL: " + label)

func _material(rill: RILL, label: String) -> ShaderMaterial:
	var part := rill.get_node_or_null(label) as MeshInstance3D
	if part == null:
		_check(false, "Missing rain mesh " + label)
		return null
	var material := part.material_override as ShaderMaterial
	_check(material != null, "Rain mesh has a shader material " + label)
	return material

func _parameter(material: ShaderMaterial, key: StringName, expected: float, label: String) -> void:
	if material == null:
		return
	var value: Variant = material.get_shader_parameter(key)
	_check((value is float or value is int) and is_finite(float(value))
		and absf(float(value) - expected) < 0.0001, label)

func _sun_value(rill: RILL) -> Variant:
	var mat := _material(rill, "FrogPool")
	return mat.get_shader_parameter(&"sunshine") if mat != null else null

func _sky_materials(rill: RILL, sun: float, air: float, label: String) -> void:
	_parameter(_material(rill, "HollowBark"), &"sunshine", sun, label + " on the bank")
	for name_here: String in ["RainInlet", "WestRill", "EastRill", "FrogPool", "NurseryPool"]:
		var mat := _material(rill, name_here)
		_parameter(mat, &"sunshine", sun, label + " on " + name_here)
		_parameter(mat, &"air", air, label + " wind on " + name_here)

## Find real, different weather on the same hour of different game days.
func _weather_samples(day: DAY, clock: CLOCK) -> Array:
	var wet_at := 0
	var dry_at := 0
	var wet := -1.0
	var dry := 2.0
	var calm := 2.0
	var gust := -1.0
	for n in range(3, 35):
		var minute := n * 1440 + 720
		clock.world_minutes = float(minute)
		var w: Dictionary = day.weather()
		_check(w.get("sky_exposed") == true, "An outdoor morning exposes the sky")
		_check(w == AIR.read(float(minute), true), "Day weather follows the world clock")
		for key: String in ["cloud", "mist", "breeze", "drizzle"]:
			var value: Variant = w.get(key)
			var valid := (value is float or value is int) and is_finite(float(value))
			_check(valid and float(value) >= 0.0 and float(value) <= 1.0, key + " is normalized")
		if float(w.drizzle) > wet:
			wet = float(w.drizzle)
			wet_at = minute
		if float(w.drizzle) < dry:
			dry = float(w.drizzle)
			dry_at = minute
		calm = minf(calm, float(w.breeze))
		gust = maxf(gust, float(w.breeze))
	_check(wet - dry > 0.35, "The sample includes both rain and dry weather")
	_check(gust - calm > 0.10, "The sample includes different winds")
	return [dry_at, wet_at]

## The pool mesh, shader levels and boat frames must agree independently for
## each side, including when only one side is running or levels are reversed.
func _levels(rill: RILL) -> void:
	for levels: Array in [[0.0, 1.0], [0.33, 0.67], [1.0, 0.0], [0.0, 0.0]]:
		var left := float(levels[0])
		var right := float(levels[1])
		rill.present(0.0, left, right, left, right)
		var bark := _material(rill, "HollowBark")
		var tide: Variant = bark.get_shader_parameter(&"tide") if bark != null else null
		var wanted := Vector2(RILL.water_mark(RILL.LEFT, left).y, RILL.water_mark(RILL.RIGHT, right).y)
		_check(tide is Vector2 and tide.is_equal_approx(wanted), "Both bank wet lines follow the pools")
		for i in 2:
			var side := RILL.LEFT if i == 0 else RILL.RIGHT
			var level := float(levels[i])
			var water := RILL.water_mark(side, level)
			var pool_name := "FrogPool" if i == 0 else "NurseryPool"
			var channel_name := "WestRill" if i == 0 else "EastRill"
			var pool := rill.get_node(pool_name) as MeshInstance3D
			var channel := rill.get_node(channel_name) as MeshInstance3D
			_check(absf(pool.position.y - water.y) < 0.0001, "Pool geometry follows " + pool_name)
			_check(pool.mesh.get_aabb().size.y < 0.0001, "Pool has a level surface " + pool_name)
			_check(channel.visible == (level > 0.001), "Independent flow on " + channel_name)
			_parameter(_material(rill, pool_name), &"level_y", water.y, "Pool shader level " + pool_name)
			var channel_mat := _material(rill, channel_name)
			_parameter(channel_mat, &"level_y", water.y, "Channel shader level " + channel_name)
			if channel_mat != null:
				_check(channel_mat.get_shader_parameter(&"adjust_level") == true, "Channel follows its pool")
			var end := RILL.channel_surface(side, 1.0, level)
			_check(absf(end.y - water.y + 0.012) < 0.0001, "Channel ends just under its pool")
			var frame := RILL.channel_pose(side, 0.91, level)
			_check(frame.origin.distance_to(RILL.channel_surface(side, 0.91, level)) < 0.0001
				and absf(frame.basis.determinant() - 1.0) < 0.001, "Boat frame follows the live channel")
			_check(rill.surface_height(Vector2(water.x, water.z)) < water.y - 0.02,
				"Pool water stays above its bed")

func _run() -> void:
	# The clock is never mounted or saved. The day reads it like a solo journey.
	var clock := CLOCK.new()
	var day := DAY.new()
	day.add_child(day.window_view)
	day._clock = clock
	day._solo = true
	day.awake = true
	day.beat = &"morning"
	var samples := _weather_samples(day, clock)
	clock.world_minutes = float(samples[0])
	var outside: Dictionary = day.weather()
	day.cutaway = 1.0
	var inside: Dictionary = day.weather()
	_check(not inside.sky_exposed and inside.cloud == outside.cloud
		and inside.drizzle == outside.drizzle, "Shelter changes exposure, not the weather")
	day.cutaway = 0.0
	day.beat = &"dream"
	_check(not day.weather().sky_exposed, "The dream is sheltered")
	day.beat = &"morning"
	var rill := RILL.new()
	root.add_child(rill)
	rill.sky(720, day)
	rill.setup()
	var plain := Node.new()
	var controlled := WeatherSource.new()
	# The old host has no weather API. The same minute can later acquire one,
	# and exposure or weather can change while the clock is held.
	rill.sky(720, plain)
	_sky_materials(rill, 1.0, 0.36, "Legacy midday")
	controlled.sample = {"sky_exposed":true, "cloud":1.0, "drizzle":1.0, "breeze":0.82}
	rill.sky(720, controlled)
	var rain_sun: Variant = _sun_value(rill)
	_check(rain_sun is float and float(rain_sun) >= 0.0 and float(rain_sun) < 0.5,
		"Rain attenuates midday sun even at the same minute")
	if rain_sun is float:
		_sky_materials(rill, float(rain_sun), 0.82, "Rainy midday")
	controlled.sample = {"sky_exposed":true, "cloud":0.0, "drizzle":0.0, "breeze":0.19}
	rill.sky(720, controlled)
	_sky_materials(rill, 1.0, 0.19, "Clear midday")
	controlled.sample.sky_exposed = false
	rill.sky(720, controlled)
	_sky_materials(rill, 1.0, 0.36, "Sheltered fallback")
	_parameter(_material(rill, "WestRill"), &"low_sun", 0.0, "High sun has no dusk reflection")
	rill.sky(1120, plain)
	var low_height := sin((1120.0/60.0-5.80)*PI/12.65)
	var horizon := smoothstep(-.42,-.03,low_height)*(1.0-smoothstep(.04,.54,low_height))
	_parameter(_material(rill, "EastRill"), &"low_sun", horizon, "Warm east channel in the host twilight")
	_parameter(_material(rill, "FrogPool"), &"low_sun", horizon, "Still pool shares the horizon")
	controlled.sample = {"sky_exposed":true,"cloud":1.0,"drizzle":1.0}
	rill.sky(1120, controlled)
	_parameter(_material(rill, "NurseryPool"), &"low_sun", horizon*.47*.23, "Overcast shutters the reflection")
	rill.sky(0, plain)
	_parameter(_material(rill, "WestRill"), &"low_sun", 0.0, "No daytime flash at midnight")
	_sky_materials(rill, 0.0, 0.36, "Night")
	# Real weather at the two sampled noons reaches all live water materials.
	for minute: int in samples:
		clock.world_minutes = float(minute)
		var weather: Dictionary = day.weather()
		rill.sky(minute, day)
		var sun: Variant = _sun_value(rill)
		_check(sun is float and is_finite(float(sun)) and float(sun) >= 0.0
			and float(sun) <= 1.0, "Daylight stays bounded")
		if sun is float:
			_sky_materials(rill, float(sun), float(weather.breeze), "World weather")
	_levels(rill)
	controlled.free()
	plain.free()
	rill.free()
	day.free()
	clock.free()
	print("Rain weather checks ", checks, " failures ", failures)
	quit(1 if failures else 0)
