@tool
class_name RooftopSkyCycle
extends Node

## Drives the Rooftop sky shader, sun, fill, ambient light, and fog from one
## time of day, and advances the cloud drift. This is a local visual clock; the
## shared world clock can drive `time_of_day` once one exists.

signal lighting_changed

const HOURS_PER_DAY := 24.0
const CLOUD_TIME_WRAP := 86400.0
## Fraction of night ambient, fill and sky light left under a new moon.
const NEW_MOON_LIGHT := 0.45

@export var world_environment: WorldEnvironment
@export var sun_light: DirectionalLight3D
@export var fill_light: DirectionalLight3D

@export_range(0.0, 24.0, 0.01, "suffix:h") var time_of_day := 17.5:
	set(value):
		time_of_day = fposmod(value, HOURS_PER_DAY)
## Advance the time of day while the game runs.
@export var auto_advance := true
## Real minutes for one full 24 hour day.
@export_range(0.5, 240.0, 0.5, "suffix:min") var day_length_minutes := 16.0
@export_range(0.0, 1.0, 0.005) var moon_phase := 0.5
## Time-of-day looks, blended in order of their hour.
@export var palettes: Array[RooftopSkyPalette] = []

@export_group("Editor preview")
## Animate cloud drift and the clock inside the editor viewport.
@export var animate_in_editor := false

var cloud_time := 0.0
var _preview_active := false
var _time_before_preview := 0.0


func _ready() -> void:
	_apply()


func _process(delta: float) -> void:
	if not Engine.is_editor_hint() or animate_in_editor:
		cloud_time = fposmod(cloud_time + delta, CLOUD_TIME_WRAP)
		if auto_advance and not _preview_active and day_length_minutes > 0.0:
			time_of_day += delta * HOURS_PER_DAY / (day_length_minutes * 60.0)
	_apply()


## Shows a chosen time without moving the running clock, as the sky preview does.
func begin_preview(hour: float, phase: float) -> void:
	if not _preview_active:
		_time_before_preview = time_of_day
	_preview_active = true
	time_of_day = hour
	moon_phase = phase
	_apply()


func end_preview() -> void:
	if _preview_active:
		time_of_day = _time_before_preview
	_preview_active = false
	_apply()


static func moon_fraction(phase: float) -> float:
	return clampf(0.5 - 0.5 * cos(TAU * phase), 0.0, 1.0)


static func sky_direction(heading_degrees: float, elevation_degrees: float) -> Vector3:
	var heading := deg_to_rad(heading_degrees)
	var elevation := deg_to_rad(elevation_degrees)
	return Vector3(sin(heading) * cos(elevation), sin(elevation), -cos(heading) * cos(elevation))


## Returns [from, to, weight] for the given hour.
func palette_span(hour: float) -> Array:
	var ordered := palettes.filter(func(p): return p != null)
	if ordered.is_empty():
		return []
	ordered.sort_custom(func(a, b): return a.hour < b.hour)
	hour = fposmod(hour, HOURS_PER_DAY)
	# The last palette before `hour`, wrapping to the previous day if needed.
	var index := ordered.size() - 1
	for i in ordered.size():
		if ordered[i].hour <= hour:
			index = i
	var from: RooftopSkyPalette = ordered[index]
	var to: RooftopSkyPalette = ordered[(index + 1) % ordered.size()]
	var since := fposmod(hour - from.hour, HOURS_PER_DAY)
	var gap := fposmod(to.hour - from.hour, HOURS_PER_DAY)
	if gap <= 0.0:
		gap = HOURS_PER_DAY
	var hold := minf(from.hold_hours, gap)
	var weight := 0.0
	if since > hold and gap > hold:
		weight = smoothstep(0.0, 1.0, (since - hold) / (gap - hold))
	return [from, to, weight]


func _apply() -> void:
	var span := palette_span(time_of_day)
	if span.is_empty():
		return
	var a: RooftopSkyPalette = span[0]
	var b: RooftopSkyPalette = span[1]
	var w: float = span[2]

	var sun_dir := sky_direction(
		lerpf(a.sun_heading, b.sun_heading, w), lerpf(a.sun_elevation, b.sun_elevation, w)
	)
	var moon_dir := -sun_dir
	moon_dir.y = absf(moon_dir.y)
	moon_dir = moon_dir.normalized()
	var sun_visibility := smoothstep(-0.04, 0.06, sun_dir.y)
	var moon_visibility := smoothstep(0.04, 0.14, -sun_dir.y)
	# Moon phase: a full moon lights the night, a new moon leaves it dark and starry.
	var moon_lit := moon_fraction(moon_phase)
	var night := smoothstep(0.0, 0.12, -sun_dir.y)
	var night_light := lerpf(1.0, lerpf(NEW_MOON_LIGHT, 1.0, moon_lit), night)

	var material := _sky_material()
	if material != null:
		material.set_shader_parameter(&"zenith_color", a.zenith.lerp(b.zenith, w))
		material.set_shader_parameter(&"mid_color", a.mid.lerp(b.mid, w))
		material.set_shader_parameter(&"horizon_color", a.horizon.lerp(b.horizon, w))
		material.set_shader_parameter(&"ground_haze_color", a.ground_haze.lerp(b.ground_haze, w))
		material.set_shader_parameter(&"sun_glow_color", a.sun_glow.lerp(b.sun_glow, w))
		material.set_shader_parameter(&"horizon_glow", lerpf(a.horizon_glow, b.horizon_glow, w))
		var stars := lerpf(a.star_visibility, b.star_visibility, w) * lerpf(1.0, lerpf(1.25, 0.6, moon_lit), night)
		material.set_shader_parameter(&"star_visibility", minf(stars, 1.0))
		material.set_shader_parameter(&"sky_brightness", night_light)
		material.set_shader_parameter(&"cloud_lit_color", a.cloud_lit.lerp(b.cloud_lit, w))
		material.set_shader_parameter(&"cloud_shadow_color", a.cloud_shadow.lerp(b.cloud_shadow, w))
		material.set_shader_parameter(&"cloud_rim_color", a.cloud_rim.lerp(b.cloud_rim, w))
		material.set_shader_parameter(&"wisp_color", a.wisp.lerp(b.wisp, w))
		material.set_shader_parameter(&"sun_direction", sun_dir)
		material.set_shader_parameter(&"sun_visibility", sun_visibility)
		material.set_shader_parameter(&"moon_direction", moon_dir)
		material.set_shader_parameter(&"moon_visibility", moon_visibility)
		material.set_shader_parameter(&"moon_phase", moon_phase)
		material.set_shader_parameter(&"cloud_time", cloud_time)

	var energy := lerpf(a.light_energy, b.light_energy, w)
	if is_instance_valid(sun_light):
		# The key light hands over to the moon once the sun has fully set.
		var use_moon := sun_dir.y < -0.04
		var key_dir := moon_dir if use_moon else sun_dir
		sun_light.basis = Basis.looking_at(-key_dir, Vector3.UP if absf(key_dir.y) < 0.99 else Vector3.FORWARD)
		sun_light.light_color = a.light_color.lerp(b.light_color, w)
		var moon_energy := energy * moon_visibility * lerpf(0.06, 1.0, pow(moon_lit, 1.25))
		sun_light.light_energy = moon_energy if use_moon else energy * sun_visibility
	if is_instance_valid(fill_light):
		fill_light.light_energy = lerpf(a.fill_energy, b.fill_energy, w) * night_light
	var environment := world_environment.environment if is_instance_valid(world_environment) else null
	if environment != null:
		environment.ambient_light_color = a.ambient_color.lerp(b.ambient_color, w)
		environment.ambient_light_energy = lerpf(a.ambient_energy, b.ambient_energy, w) * night_light
		environment.fog_light_color = a.fog_color.lerp(b.fog_color, w) * Color(night_light, night_light, night_light)
	lighting_changed.emit()


func _sky_material() -> ShaderMaterial:
	if not is_instance_valid(world_environment) or world_environment.environment == null:
		return null
	var sky := world_environment.environment.sky
	return sky.sky_material as ShaderMaterial if sky != null else null
