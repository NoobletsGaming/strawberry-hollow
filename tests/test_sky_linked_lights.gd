extends "res://tests/sandboxed_test.gd"

## Lights that follow the shared sky: the mushroom lamp glows only after dusk,
## window bounce fades out at night, and a lamp in a catalogue picture ignores
## the level's sky. Also checks the bedroom and garden use the shared WorldSky.
##
## godot --headless --path . --script res://tests/run_all.gd -- --filter sky_linked

const LAMP_SCENE := "res://features/building/items/mushroom_lamp/mushroom_lamp.tscn"
const INTRO_SCENE := "res://levels/intro_home/intro_home.tscn"
const SKY_SHADER := "res://features/sky/world_sky.gdshader"

var _passed := 0
var _failed := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, description: String) -> void:
	if condition:
		_passed += 1
		print("[PASS] ", description)
	else:
		_failed += 1
		printerr("[FAIL] ", description)


func _run() -> void:
	_test_intro_home_uses_world_sky()
	await _test_lights_follow_the_sky()
	await _test_catalogue_picture_ignores_level_sky()
	print("=== SKY LINKED LIGHTS: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _test_intro_home_uses_world_sky() -> void:
	var home := (load(INTRO_SCENE) as PackedScene).instantiate()
	var sky := home.get_node_or_null(^"WorldSky") as WorldSky
	_check(sky != null and sky.follow_world_clock, "The bedroom and garden place the shared WorldSky")
	_check(sky != null and sky.world_environment == home.get_node(^"WorldEnvironment")
		and sky.sun_light == home.get_node(^"SunLight"), "WorldSky drives the room's environment and sun")
	var environment: Environment = (home.get_node(^"WorldEnvironment") as WorldEnvironment).environment
	var material := environment.sky.sky_material as ShaderMaterial
	_check(material != null and material.shader.resource_path == SKY_SHADER,
		"The room's sky uses the shared world sky shader, not a fixed sky")
	var glow := home.get_node_or_null(^"RoomGlow") as SkyLinkedLight
	_check(glow != null and glow.follows == SkyLinkedLight.Follows.DAY,
		"The room's sourceless window glow is daylight only")
	var lamp := (load(LAMP_SCENE) as PackedScene).instantiate()
	var lamp_glow := lamp.get_node_or_null(^"Glow") as SkyLinkedLight
	_check(lamp_glow != null and lamp_glow.follows == SkyLinkedLight.Follows.NIGHT,
		"The mushroom lamp carries a night light")
	lamp.free()
	home.free()


func _sky_rig() -> Array:
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.sky = Sky.new()
	var material := ShaderMaterial.new()
	material.shader = load(SKY_SHADER)
	world.environment.sky.sky_material = material
	root.add_child(world)
	var sun := DirectionalLight3D.new()
	root.add_child(sun)
	var sky := WorldSky.new()
	sky.world_environment = world
	sky.sun_light = sun
	sky.follow_world_clock = false
	root.add_child(sky)
	return [world, sun, sky]


func _test_lights_follow_the_sky() -> void:
	var rig := _sky_rig()
	var sky: WorldSky = rig[2]
	var lamp := (load(LAMP_SCENE) as PackedScene).instantiate()
	var lamp_glow := lamp.get_node(^"Glow") as SkyLinkedLight
	lamp_glow.ease_seconds = 0.0
	var full_lamp := lamp_glow.light_energy
	root.add_child(lamp)
	var window := OmniLight3D.new()
	window.set_script(load("res://features/sky/sky_linked_light.gd"))
	window.follows = SkyLinkedLight.Follows.DAY
	window.ease_seconds = 0.0
	window.light_energy = 0.5
	root.add_child(window)

	var results := {}
	for hour: float in [12.0, 18.5, 19.5, 20.5, 0.0, 5.5, 8.0]:
		sky.begin_preview(hour, 0.5)
		await process_frame
		await process_frame
		results[hour] = [lamp_glow.level(), window.level(), lamp_glow.light_energy]
	print("lamp/window levels by hour: ", results)
	_check(results[12.0][0] < 0.01,
		"At noon the lamp is off (%.2f)" % results[12.0][0])
	_check(results[0.0][0] > 0.99 and is_equal_approx(results[0.0][2], full_lamp),
		"At midnight the lamp glows at full strength (%.2f)" % results[0.0][0])
	_check(results[18.5][0] < results[19.5][0] and results[19.5][0] <= results[20.5][0],
		"The lamp fades in through dusk: 18:30 %.2f, 19:30 %.2f, 20:30 %.2f" % [results[18.5][0], results[19.5][0], results[20.5][0]])
	_check(results[8.0][0] < 0.01, "By 08:00 the lamp is off again (%.2f)" % results[8.0][0])
	_check(results[12.0][1] > 0.99 and results[0.0][1] < 0.01,
		"Window glow is full at noon and gone at midnight (%.2f, %.2f)" % [results[12.0][1], results[0.0][1]])
	_check(is_equal_approx(results[0.0][0] + results[0.0][1], 1.0) and is_equal_approx(results[19.5][0] + results[19.5][1], 1.0),
		"Night and day lights hand over smoothly")
	sky.end_preview()
	for node: Node in [lamp, window] + rig:
		node.queue_free()
	await process_frame


func _test_catalogue_picture_ignores_level_sky() -> void:
	var rig := _sky_rig()
	var sky: WorldSky = rig[2]
	sky.begin_preview(0.0, 0.5)
	var picture := SubViewport.new()
	picture.own_world_3d = true
	root.add_child(picture)
	var lamp := (load(LAMP_SCENE) as PackedScene).instantiate()
	(lamp.get_node(^"Glow") as SkyLinkedLight).ease_seconds = 0.0
	picture.add_child(lamp)
	await process_frame
	await process_frame
	var glow := lamp.get_node(^"Glow") as SkyLinkedLight
	_check(glow.level() < 0.01 and not glow.visible,
		"A lamp in its own picture viewport stays off even when the level sky shows midnight")
	_check(WorldSky.find_for(root) == sky and WorldSky.find_for(picture) == null,
		"Lights find only the sky drawing into their own viewport")
	picture.queue_free()
	for node: Node in rig:
		node.queue_free()
	await process_frame
