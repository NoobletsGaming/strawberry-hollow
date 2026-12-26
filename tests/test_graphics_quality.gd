extends "res://tests/sandboxed_test.gd"

## Graphics quality: phones start on Low, a saved choice wins, the shared sky
## draws its clouds small on the lower qualities, and Low uses simpler lighting
## that leaves no trace when the quality goes back up.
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
	await _test_simple_lighting(settings)
	_test_bedroom_faces()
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
	world.environment.sky.process_mode = Sky.PROCESS_MODE_REALTIME
	var sky := WorldSky.new()
	sky.world_environment = world
	root.add_child(world)
	root.add_child(sky)
	await process_frame
	_check(material.shader.resource_path == FULL, "High keeps the full sky")
	settings.set_setting(&"quality", 0)
	_check(material.shader.resource_path == LIGHT, "Low draws small clouds as soon as it is chosen")
	_check(world.environment.sky.process_mode == Sky.PROCESS_MODE_INCREMENTAL, "Low spreads the sky light refresh")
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
	_check(world.environment.sky.process_mode == Sky.PROCESS_MODE_REALTIME, "Ultra refreshes the sky light every frame again")
	var own := Shader.new()
	own.code = "shader_type sky;\nvoid sky() { COLOR = vec3(0.5); }"
	material.shader = own
	settings.set_setting(&"quality", 0)
	_check(material.shader == own, "A level's own sky shader is left alone")
	settings.set_setting(&"quality", 2)
	sky.queue_free()
	world.queue_free()
	await process_frame


func _box(material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.material = material
	node.mesh = mesh
	root.add_child(node)
	return node


func _test_simple_lighting(settings: Node) -> void:
	const PIXEL := BaseMaterial3D.SHADING_MODE_PER_PIXEL
	const VERTEX := BaseMaterial3D.SHADING_MODE_PER_VERTEX
	const UNSHADED := BaseMaterial3D.SHADING_MODE_UNSHADED
	var plain := StandardMaterial3D.new()
	var flat := StandardMaterial3D.new()
	flat.shading_mode = UNSHADED
	var deck := ShaderMaterial.new()
	deck.shader = load("res://levels/rooftop_gym/shaders/gym_grid.gdshader")
	deck.set_shader_parameter(&"grid_scale", 3.0)
	var water := ShaderMaterial.new()
	water.shader = load("res://features/water/shaders/water_surface.gdshader")
	var deck_shader := deck.shader
	var deck_code := deck_shader.code
	var water_code := water.shader.code
	var nodes: Array[MeshInstance3D] = [_box(plain), _box(flat), _box(deck), _box(water)]
	await process_frame
	_check(plain.shading_mode == PIXEL and deck_shader.code == deck_code, "High keeps the authored lighting")

	settings.set_setting(&"quality", 0)
	_check(plain.shading_mode == VERTEX, "Low lights a plain material at its corners")
	_check(flat.shading_mode == UNSHADED, "Low leaves an unshaded material alone")
	_check(deck.shader == deck_shader and deck_shader.code.contains("vertex_lighting"),
		"Low changes a shader in place, so code that compares shaders still works")
	_check(is_equal_approx(float(deck.get_shader_parameter(&"grid_scale")), 3.0), "The shader keeps its settings")
	_check(water.shader.code == water_code, "Low leaves see-through water alone")
	var late := StandardMaterial3D.new()
	nodes.append(_box(late))
	await process_frame
	_check(late.shading_mode == VERTEX, "Something that appears later is covered")
	var copy := plain.duplicate() as StandardMaterial3D
	nodes[0].set_surface_override_material(0, copy)
	var kept := SimpleLighting._materials.size()
	for i in 20:
		SimpleLighting.cover_material(StandardMaterial3D.new())
	SimpleLighting._forget_freed()
	_check(SimpleLighting._materials.size() <= kept, "Freed materials are forgotten")
	var painted := BuildWorld._paint_of(Color(0.31, 0.62, 0.93))
	_check(painted.shading_mode == VERTEX, "Fresh paint on a wall is covered")

	settings.set_setting(&"quality", 1)
	_check(plain.shading_mode == PIXEL and late.shading_mode == PIXEL and copy.shading_mode == PIXEL \
		and painted.shading_mode == PIXEL and flat.shading_mode == UNSHADED, "Medium restores every material, copies too")
	_check(deck_shader.code == deck_code, "Medium restores the shader exactly")
	_check(not plain.has_meta(SimpleLighting.MARK) and not copy.has_meta(SimpleLighting.MARK), "No mark is left behind")
	settings.set_setting(&"quality", 2)
	for node in nodes:
		node.queue_free()
	await process_frame


## Lamp light only shows on a large face that has corners near the lamp.
func _test_bedroom_faces() -> void:
	var shell := (load("res://levels/intro_home/home_shell.gd") as GDScript).new() as Node3D
	root.add_child(shell)
	var widest := 0.0
	for node in shell.get_node("Ground").find_children("*", "MeshInstance3D", true, false):
		var board := (node as MeshInstance3D).mesh as BoxMesh
		if is_equal_approx(board.size.z, 5.0):
			widest = maxf(widest, board.size.z / (board.subdivide_depth + 1))
	_check(widest > 0.0 and widest < 0.5, "The bedroom floor has corners for lamp light to show on")
	shell.free()
