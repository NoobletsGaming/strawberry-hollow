extends Node3D

## Opt-in comparison for the raised meadow. The legacy patch remains available
## when the pilot is not requested.
const RendererScript := preload("res://addons/sh_grass/grass_patch_renderer.gd")
const SettingsScript := preload("res://addons/sh_grass/grass_patch_settings.gd")
const ImpactScript := preload("res://features/vegetation/grass_impact/runner_grass_impact.gd")
const PATCH_ID := &"raised_meadow"

var _breeze: WoodlandAmbientBreeze
var _renderer: RendererScript
var _settings: SettingsScript
var _impact: ImpactScript
var _bounds: Rect2


func configure(runner: ParkourController, breeze: WoodlandAmbientBreeze, size: Vector2, seed_value: int) -> void:
	_breeze = breeze
	_bounds = Rect2(-size * 0.5, size)
	_settings = SettingsScript.new()
	_settings.seed = seed_value
	# More compact clumps fill the gaps between individual blades.
	_settings.density = 56.0
	_settings.blade_scale = 0.90
	_settings.responds_to_player_presence = not OS.get_cmdline_user_args().has("--sh-grass-player=off")
	_settings.responds_to_wind = not OS.get_cmdline_user_args().has("--sh-grass-wind=off")
	_renderer = RendererScript.new()
	_renderer.name = "Renderer"
	add_child(_renderer)
	_renderer.configure_patch(PATCH_ID, _bounds, _settings)
	_impact = ImpactScript.new()
	_impact.name = "GrassImpact"
	add_child(_impact)
	_impact.bind_runner(runner)
	set_process(true)


## Change either response independently for a live comparison.
func set_responses(player_presence: bool, wind: bool) -> void:
	if _settings == null or not is_instance_valid(_renderer):
		return
	_settings.responds_to_player_presence = player_presence
	_settings.responds_to_wind = wind
	_renderer.configure_patch(PATCH_ID, _bounds, _settings)


func get_responses() -> Dictionary:
	if _settings == null:
		return {}
	return {
		"player_presence": _settings.responds_to_player_presence,
		"wind": _settings.responds_to_wind,
	}


func _process(_delta: float) -> void:
	if not is_instance_valid(_renderer):
		return
	var impact := _impact.sample_impact() if is_instance_valid(_impact) else {}
	if impact.is_empty():
		_renderer.clear_player_position()
	else:
		_renderer.set_impact_sphere(impact.center, impact.radius, impact.strength)
	if is_instance_valid(_breeze):
		var direction := _breeze.get_breeze_vector_world()
		_renderer.set_wind(Vector2(direction.x, direction.z), _breeze.get_effective_strength())
	else:
		_renderer.set_wind(Vector2.ZERO, 0.0)
