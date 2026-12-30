extends Node3D
## The view out the car window, through the bedroom curtains and across
## the pitch shares the same light, distant roofs and lake. Survey geometry
## and the moving cast still own ground contact, collision and timing.

const LANE := preload("res://features/hollow/art/lane.scn")
const HILLSIDE := preload("res://features/hollow/art/hillside.gd")
const ATMOSPHERE := preload("res://features/hollow/art/summer_air.gdshader")
const LIGHT := preload("res://features/hollow/art/cumulus.res")
var _env: Environment
var _old: Environment
var _scene: WorldEnvironment
var _sun: DirectionalLight3D
var _warm := {"light_color":Color("#ffe1ad"),"light_energy":1.43,"shadow_blur":1.7,"shadow_opacity":.84,"shadow_normal_bias":.47}
var _original := {}

static func sky() -> Sky:
	var summer := Sky.new()
	var light := ShaderMaterial.new()
	light.shader = ATMOSPHERE
	light.set_shader_parameter(&"banks",LIGHT)
	summer.sky_material = light
	summer.radiance_size = Sky.RADIANCE_SIZE_128
	return summer

func build(opening: Node) -> void:
	opening.get_node("Survey/City").hide()
	opening.get_node("Survey/Neighbourhood").hide()
	add_child(LANE.instantiate())
	var orchard := HILLSIDE.new()
	orchard.name = "OrchardRise"
	add_child(orchard)
	orchard.build(opening.get_node_or_null("Terrain"))
	preload("res://features/hollow/art/coppice.gd").new().install(opening.get_node("NaturalBoundaries"))
	_scene = opening.get_node("Environment")
	_old = _scene.environment
	_env = _old.duplicate()
	_env.sky = sky()
	_env.background_mode = Environment.BG_SKY
	_env.ambient_light_color = Color("#e5e0fa")
	_env.ambient_light_energy = .56
	_env.ambient_light_sky_contribution = .16
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	_env.fog_density = .00295
	_env.fog_light_color = Color("#b0c7e4")
	_env.tonemap_exposure = .9
	_env.adjustment_enabled = true
	_env.adjustment_contrast = 1.026
	_env.adjustment_saturation = .934
	_scene.environment = _env
	_sun = opening.get_node("Sun")
	for key in _warm:
		_original[key] = _sun.get(key)
		_sun.set(key,_warm[key])

	var lens:=preload("res://features/hollow/art/summer_lens.gd").new()
	add_child(lens)
	lens.setup(opening)

func miniature(is_small: bool) -> void:
	if not is_instance_valid(_scene):
		return
	if is_small and _scene.environment == _env:
		_scene.environment = _old
		for key in _original:
			_sun.set(key,_original[key])
	elif not is_small and _scene.environment == _old:
		_scene.environment = _env
		for key in _warm:
			_sun.set(key,_warm[key])
