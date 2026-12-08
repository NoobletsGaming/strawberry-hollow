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
	clock.running = false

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
	clock.moon_phase = 0.5
	clock.running = was_running
	await tree.process_frame
