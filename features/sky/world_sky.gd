@tool
class_name WorldSky
extends Node

## Shared sky for every level. Drives the world sky shader, sun (or moon) key
## light, fill, ambient light and fog from WorldClock's presentation values, so
## all levels show the same time of day. A level overrides the look by giving
## its own palettes or tuning the cloud uniforms on its own sky material.

signal lighting_changed

## Every WorldSky joins this group so lights can follow the sky in their view.
const GROUP := &"world_sky"

const FULL_SHADER := preload("res://features/sky/world_sky.gdshader")
const LIGHT_SHADER := preload("res://features/sky/world_sky_light.gdshader")
## Graphics qualities from here up draw the clouds at full resolution.
const FULL_CLOUDS_QUALITY := 2
## Marks a sky whose light refresh was slowed down. Levels share their Sky
## between visits, so the mark lives on it.
const SLOW_REFRESH := &"slow_refresh"

const HOURS_PER_DAY := 24.0
## Fraction of night ambient, fill and sky light left under a new moon.
const NEW_MOON_LIGHT := 0.45
const DEFAULT_PALETTES: Array[SkyPalette] = [
	preload("res://features/sky/palettes/night.tres"),
	preload("res://features/sky/palettes/dawn.tres"),
	preload("res://features/sky/palettes/day.tres"),
	preload("res://features/sky/palettes/afternoon.tres"),
	preload("res://features/sky/palettes/golden_hour.tres"),
	preload("res://features/sky/palettes/dusk.tres"),
]

@export var world_environment: WorldEnvironment
@export var sun_light: DirectionalLight3D
@export var fill_light: DirectionalLight3D
## Time-of-day looks, blended in order of their hour. Leave empty for the
## shared palettes in features/sky/palettes.
@export var palettes: Array[SkyPalette] = []
## Follow the shared WorldClock while the game runs. Turn off to hold this
## level at its own fixed time_of_day.
@export var follow_world_clock := true

@export_group("Fixed and editor time")
## Used in the editor, and in game when follow_world_clock is off.
@export_range(0.0, 24.0, 0.01, "suffix:h") var time_of_day := 17.5:
	set(value):
		time_of_day = fposmod(value, HOURS_PER_DAY)
@export_range(0.0, 1.0, 0.005) var moon_phase := 0.5
## Animate cloud drift inside the editor viewport.
@export var animate_in_editor := false

var cloud_time := 0.0
var _daylight := 1.0
var _preview_active := false
var _preview_hour := 0.0
var _preview_phase := 0.5
var _camera_ctrl: Node


func _ready() -> void:
	add_to_group(GROUP)
	_apply()
	var settings := get_node_or_null(^"/root/GameSettings")
	if Engine.is_editor_hint() or settings == null:
		return
	settings.connect(&"setting_changed", _on_setting_changed)
	use_quality(int(settings.get(&"quality")))


## Clouds cost a slow GPU a lot, so lower graphics qualities draw them small and
## stretch them over the full-size sky. They also spread the refresh of the
## light the sky gives over several frames instead of redoing it every frame.
func use_quality(quality: int) -> void:
	var material := _sky_material()
	if material == null:
		return
	var full := quality >= FULL_CLOUDS_QUALITY
	if material.shader in [FULL_SHADER, LIGHT_SHADER]:
		material.shader = FULL_SHADER if full else LIGHT_SHADER
	var sky := world_environment.environment.sky
	if not full and sky.process_mode == Sky.PROCESS_MODE_REALTIME:
		sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
		sky.set_meta(SLOW_REFRESH, true)
	elif full and sky.has_meta(SLOW_REFRESH):
		sky.process_mode = Sky.PROCESS_MODE_REALTIME
		sky.remove_meta(SLOW_REFRESH)


func _on_setting_changed(key: StringName, value: Variant) -> void:
	if key == &"quality":
		use_quality(int(value))


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		if animate_in_editor:
			cloud_time = fposmod(cloud_time + delta, 86400.0)
	elif not follow_world_clock or _clock() == null:
		cloud_time = fposmod(cloud_time + delta, 86400.0)
	_apply()


## Shows a chosen hour and moon phase in this view only. The world clock keeps
## running underneath, as the world-time rules require.
func begin_preview(hour: float, phase: float) -> void:
	_preview_active = true
	_preview_hour = fposmod(hour, HOURS_PER_DAY)
	_preview_phase = phase
	_apply()


func end_preview() -> void:
	_preview_active = false
	_apply()


## The hour this sky is currently showing.
func displayed_hour() -> float:
	return _sample()[0]


## How much daylight this sky shows: 1 with the sun up, 0 once it has set,
## blending through dusk and dawn. Follows previews too. Lamps and window
## light read this instead of hard-coding hours.
func daylight() -> float:
	return _daylight


## The WorldSky drawing into `viewport`, or null. Lights use it so a lamp in
## another viewport, such as a catalogue picture, ignores the level's sky.
static func find_for(viewport: Viewport) -> WorldSky:
	if viewport == null or not viewport.is_inside_tree():
		return null
	for node in viewport.get_tree().get_nodes_in_group(GROUP):
		var sky := node as WorldSky
		if sky != null and sky.get_viewport() == viewport:
			return sky
	return null


# The level owns the runner components and passes only the references this
# shared feature needs. No runner search is used here, so multiple worlds can
# bind their own camera and input surfaces deterministically.
func bind_level(camera_ctrl: Node, chibi_input: ChibiInput,
		touch_hud: TouchControlsHUD) -> void:
	if is_instance_valid(_camera_ctrl) and _camera_ctrl != camera_ctrl and _camera_ctrl.has_method("sync_water_ambient_lighting"):
		var previous_sync := Callable(_camera_ctrl, &"sync_water_ambient_lighting")
		if lighting_changed.is_connected(previous_sync):
			lighting_changed.disconnect(previous_sync)
	_camera_ctrl = camera_ctrl
	if is_instance_valid(_camera_ctrl) and _camera_ctrl.has_method("sync_water_ambient_lighting"):
		call_deferred("_connect_camera_lighting", _camera_ctrl)
	if OS.get_cmdline_user_args().has("--debug-menu"):
		call_deferred("_add_debug_preview", chibi_input, touch_hud)


func _connect_camera_lighting(camera_ctrl: Node) -> void:
	if not is_instance_valid(camera_ctrl) or camera_ctrl != _camera_ctrl:
		return
	var sync := Callable(camera_ctrl, &"sync_water_ambient_lighting")
	if not lighting_changed.is_connected(sync):
		lighting_changed.connect(sync)


func _add_debug_preview(chibi_input: ChibiInput, touch_hud: TouchControlsHUD) -> void:
	if is_inside_tree():
		add_debug_preview(self, chibi_input, touch_hud)


## Adds the debug sky preview panel (key L) for this sky.
static func add_debug_preview(sky: WorldSky, chibi_input: ChibiInput,
		touch_hud: TouchControlsHUD) -> CanvasLayer:
	if not is_instance_valid(sky):
		return null
	var existing := sky.get_node_or_null(^"SkyPreview") as CanvasLayer
	if existing != null:
		existing.call("setup", sky, chibi_input, touch_hud)
		return existing
	var preview := preload("res://features/sky/debug/sky_preview.gd").new()
	preview.name = "SkyPreview"
	preview.setup(sky, chibi_input, touch_hud)
	sky.add_child(preview)
	return preview


static func moon_fraction(phase: float) -> float:
	return clampf(0.5 - 0.5 * cos(TAU * phase), 0.0, 1.0)


static func sky_direction(heading_degrees: float, elevation_degrees: float) -> Vector3:
	var heading := deg_to_rad(heading_degrees)
	var elevation := deg_to_rad(elevation_degrees)
	return Vector3(sin(heading) * cos(elevation), sin(elevation), -cos(heading) * cos(elevation))


## Returns [from, to, weight] for the given hour.
func palette_span(hour: float) -> Array:
	var source: Array = palettes if not palettes.is_empty() else DEFAULT_PALETTES
	var ordered := source.filter(func(p): return p != null)
	if ordered.is_empty():
		return []
	ordered.sort_custom(func(a, b): return a.hour < b.hour)
	hour = fposmod(hour, HOURS_PER_DAY)
	# The last palette before `hour`, wrapping to the previous day if needed.
	var index := ordered.size() - 1
	for i in ordered.size():
		if ordered[i].hour <= hour:
			index = i
	var from: SkyPalette = ordered[index]
	var to: SkyPalette = ordered[(index + 1) % ordered.size()]
	var since := fposmod(hour - from.hour, HOURS_PER_DAY)
	var gap := fposmod(to.hour - from.hour, HOURS_PER_DAY)
	if gap <= 0.0:
		gap = HOURS_PER_DAY
	var hold := minf(from.hold_hours, gap)
	var weight := 0.0
	if since > hold and gap > hold:
		weight = smoothstep(0.0, 1.0, (since - hold) / (gap - hold))
	return [from, to, weight]


## Returns [hour, moon_phase, cloud_time] from a local preview, the shared
## presentation clock, or this node's fixed editor time.
func _sample() -> Array:
	if _preview_active:
		return [_preview_hour, _preview_phase, _clock_cloud_time()]
	var clock: Variant = _clock()
	if clock != null and follow_world_clock and not Engine.is_editor_hint():
		return [clock.presentation_time_of_day, clock.presentation_moon_phase, clock.cloud_time]
	return [time_of_day, moon_phase, cloud_time]


func _clock_cloud_time() -> float:
	var clock: Variant = _clock()
	return clock.cloud_time if clock != null and follow_world_clock else cloud_time


func _clock() -> Node:
	if Engine.is_editor_hint() or not is_inside_tree():
		return null
	return get_node_or_null(^"/root/WorldClock")


func _apply() -> void:
	var sample := _sample()
	var hour: float = sample[0]
	var phase: float = sample[1]
	var drift: float = sample[2]
	var span := palette_span(hour)
	if span.is_empty():
		return
	var a: SkyPalette = span[0]
	var b: SkyPalette = span[1]
	var w: float = span[2]

	var sun_dir := sky_direction(
		lerpf(a.sun_heading, b.sun_heading, w), lerpf(a.sun_elevation, b.sun_elevation, w)
	)
	var moon_dir := -sun_dir
	moon_dir.y = absf(moon_dir.y)
	moon_dir = moon_dir.normalized()
	var sun_visibility := smoothstep(-0.04, 0.06, sun_dir.y)
	_daylight = smoothstep(-0.06, 0.16, sun_dir.y)
	var moon_visibility := smoothstep(0.04, 0.14, -sun_dir.y)
	# Moon phase: a full moon lights the night, a new moon leaves it dark and starry.
	var moon_lit := moon_fraction(phase)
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
		material.set_shader_parameter(&"moon_phase", phase)
		material.set_shader_parameter(&"cloud_time", drift)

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
