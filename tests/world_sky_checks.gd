extends RefCounted

## Shared sky and world clock: every level follows one clock, palettes hold and
## blend, previews leave the clock alone, and moon phase sets night light.


func run(tree: SceneTree, check: Callable) -> void:
	var clock := tree.root.get_node_or_null(^"WorldClock")
	check.call(clock != null, "WorldClock autoload is registered")
	if clock == null:
		return
	var was_running: bool = clock.running
	var was_time: float = clock.time_of_day
	var was_moon: float = clock.moon_phase
	var was_presentation_active: bool = clock._presentation_multiplayer_active
	clock.running = false
	clock.set_presentation_multiplayer_active(false)
	clock.reset_presentation_overrides()

	var sky := WorldSky.new()
	check.call(sky.palette_span(18.0)[0].label == "Golden hour" and is_zero_approx(float(sky.palette_span(18.0)[2])),
		"Golden hour holds for its hold window with the shared palettes")
	var blend: float = sky.palette_span(18.9)[2]
	check.call(blend > 0.0 and blend < 1.0, "Golden hour blends toward dusk after its hold")
	check.call(sky.palette_span(2.0)[0].label == "Night", "Night wraps across midnight")

	var environment := Environment.new()
	environment.sky = Sky.new()
	var material := ShaderMaterial.new()
	material.shader = preload("res://features/sky/world_sky.gdshader")
	environment.sky.sky_material = material
	var world := WorldEnvironment.new()
	world.environment = environment
	var sun := DirectionalLight3D.new()
	var holder := Node3D.new()
	holder.add_child(world)
	holder.add_child(sun)
	sky.world_environment = world
	sky.sun_light = sun
	holder.add_child(sky)
	tree.root.add_child(holder)
	await tree.process_frame

	clock.time_of_day = 12.0
	await tree.process_frame
	check.call(is_equal_approx(sky.displayed_hour(), 12.0), "WorldSky follows the world clock")
	var noon_energy := sun.light_energy
	var presentation_time_set: bool = clock.set_presentation_time(2.0)
	var presentation_phase_set: bool = clock.set_presentation_moon_phase(0.0)
	await tree.process_frame
	var new_moon_brightness := float(material.get_shader_parameter(&"sky_brightness"))
	check.call(presentation_time_set and presentation_phase_set and is_equal_approx(sky.displayed_hour(), 2.0)
		and is_zero_approx(float(material.get_shader_parameter(&"moon_phase")))
		and new_moon_brightness < 0.5,
		"Temporary clock presentation reaches the sky's hour, moon uniform and night brightness")
	clock.set_presentation_moon_phase(0.5)
	await tree.process_frame
	check.call(is_equal_approx(float(material.get_shader_parameter(&"moon_phase")), 0.5)
		and float(material.get_shader_parameter(&"sky_brightness")) > new_moon_brightness,
		"The presentation moon override updates the brightness used by sky reflections")
	var shader_source := FileAccess.get_file_as_string("res://features/sky/world_sky.gdshaderinc")
	check.call(shader_source.contains("if (AT_CUBEMAP_PASS)")
		and shader_source.contains("COLOR = mix(sky_gradient(ray), average_cloud, cover) * sky_brightness;"),
		"Sky radiance and reflection cubemaps consume the presentation moon brightness")
	clock.reset_presentation_overrides()

	sky.begin_preview(23.0, 0.5)
	await tree.process_frame
	check.call(is_equal_approx(clock.time_of_day, 12.0) and is_equal_approx(sky.displayed_hour(), 23.0),
		"The sky preview changes the view without moving the world clock")
	sky.end_preview()

	clock.time_of_day = 23.0
	clock.moon_phase = 0.5
	await tree.process_frame
	var full_moon_ambient := environment.ambient_light_energy
	var full_moon_key := sun.light_energy
	clock.moon_phase = 0.0
	await tree.process_frame
	check.call(environment.ambient_light_energy < full_moon_ambient * 0.6 and sun.light_energy < full_moon_key * 0.2,
		"A new moon darkens the night compared with a full moon")
	check.call(full_moon_key < noon_energy, "Night key light is dimmer than noon")

	holder.queue_free()
	clock.time_of_day = was_time
	clock.moon_phase = was_moon
	clock.reset_presentation_overrides()
	clock.set_presentation_multiplayer_active(was_presentation_active)
	clock.running = was_running
	await tree.process_frame
