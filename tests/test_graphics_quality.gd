extends "res://tests/sandboxed_test.gd"

## Graphics quality: phones start on Low, a saved choice wins, and the shared
## sky draws its clouds small on the lower qualities.
##
## godot --headless --path . --script res://tests/run_all.gd -- --only test_graphics_quality

const FULL := "res://features/sky/world_sky.gdshader"
const LIGHT := "res://features/sky/world_sky_light.gdshader"

var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, description: String) -> void:
	if condition:
		print("[PASS] ", description)
	else:
		_failures += 1
		printerr("[FAIL] ", description)


func _run() -> void:
	var settings := root.get_node(^"GameSettings")
	_test_defaults(settings)
	await _test_sky(settings)
	print("GRAPHICS QUALITY: %d failures" % _failures)
	quit(0 if _failures == 0 else 1)


func _test_defaults(settings: Node) -> void:
	_check(settings.default_quality(true) == 0, "A phone starts on Low")
	_check(settings.default_quality(false) == 2 and settings.quality == 2, "A computer starts on High")
	var record: Dictionary = settings._record
	settings._record = {"game": {"quality": 3}}
	settings.quality = settings.default_quality(true)
	settings._load_settings()
	_check(settings.quality == 3, "A saved quality wins over the phone default")
	settings._record = {}
	settings.quality = settings.default_quality(true)
	settings._load_settings()
	_check(settings.quality == 0, "Without a saved quality the default stays")
	settings._record = record
	settings.quality = 2


func _test_sky(settings: Node) -> void:
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.sky = Sky.new()
	var material := ShaderMaterial.new()
	material.shader = load(FULL)
	material.set_shader_parameter(&"cloud_coverage", 0.7)
	world.environment.sky.sky_material = material
	var sky := WorldSky.new()
	sky.world_environment = world
	root.add_child(world)
	root.add_child(sky)
	await process_frame
	_check(material.shader.resource_path == FULL, "High keeps the full sky")
	settings.set_setting(&"quality", 0)
	_check(material.shader.resource_path == LIGHT, "Low draws small clouds as soon as it is chosen")
	_check(is_equal_approx(float(material.get_shader_parameter(&"cloud_coverage")), 0.7),
		"A level's own cloud tuning survives the switch")
	settings.set_setting(&"quality", 1)
	_check(material.shader.resource_path == LIGHT, "Medium draws small clouds")
	var names := func(shader: Shader) -> Array:
		return shader.get_shader_uniform_list().map(func(uniform: Dictionary) -> String: return uniform.name)
	_check(names.call(load(FULL)) == names.call(load(LIGHT)) and names.call(load(FULL)).size() > 20,
		"Both skies take the same settings")
	settings.set_setting(&"quality", 3)
	_check(material.shader.resource_path == FULL, "Ultra returns to the full sky")
	var own := Shader.new()
	own.code = "shader_type sky;\nvoid sky() { COLOR = vec3(0.5); }"
	material.shader = own
	settings.set_setting(&"quality", 0)
	_check(material.shader == own, "A level's own sky shader is left alone")
	settings.set_setting(&"quality", 2)
	sky.queue_free()
	world.queue_free()
	await process_frame
