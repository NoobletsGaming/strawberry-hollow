extends "res://tests/sandboxed_test.gd"

const ROOFTOP_SCENE := "res://levels/rooftop_gym/rooftop_parkour_gym.tscn"

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL ", description)


func _run() -> void:
	var packed := load(ROOFTOP_SCENE) as PackedScene
	check(packed != null, "Rooftop Gym scene loads")
	if packed == null:
		quit(1)
		return
	var rooftop := packed.instantiate() as Node3D
	rooftop.set("legacy_gym", true)
	root.add_child(rooftop)
	current_scene = rooftop
	await process_frame
	await physics_frame

	var runner := rooftop.get_node_or_null("ChibiRunner") as ParkourController
	var sky := rooftop.get_node_or_null("WorldSky") as WorldSky
	check(runner != null and runner.camera_ctrl != null and runner.chibi_input != null
		and runner.touch_hud != null, "Rooftop wires its runner, camera, input and HUD")
	check(sky != null, "Rooftop provides its shared WorldSky")
	if runner == null or runner.camera_ctrl == null or runner.chibi_input == null \
			or runner.touch_hud == null or sky == null:
		await _quit_with_scene(rooftop)
		return

	var sync_lighting := Callable(runner.camera_ctrl, &"sync_water_ambient_lighting")
	check(sky.lighting_changed.is_connected(sync_lighting),
		"The level binds its camera to WorldSky lighting changes")
	var old_dry: Variant = runner.camera_ctrl.get("_dry_environment")
	var old_water: Variant = runner.camera_ctrl.get("_water_environment")
	var dry := Environment.new()
	dry.ambient_light_color = Color(0.21, 0.42, 0.63)
	dry.ambient_light_energy = 0.37
	var water := Environment.new()
	water.ambient_light_color = Color(0.9, 0.1, 0.3)
	water.ambient_light_energy = 1.8
	runner.camera_ctrl.set("_dry_environment", dry)
	runner.camera_ctrl.set("_water_environment", water)
	sky._apply()
	check(water.ambient_light_color.is_equal_approx(dry.ambient_light_color)
		and is_equal_approx(water.ambient_light_energy, dry.ambient_light_energy),
		"WorldSky updates underwater ambient through the bound camera signal")
	runner.camera_ctrl.set("_dry_environment", old_dry)
	runner.camera_ctrl.set("_water_environment", old_water)

	var hud := runner.touch_hud
	var preview := WorldSky.add_debug_preview(sky, runner.chibi_input, hud)
	await process_frame
	check(preview != null and preview.name == "SkyPreview"
		and preview.get("_touch_hud") == hud,
		"Sky preview receives the level's HUD directly")
	if preview != null:
		var was_processing := hud.is_processing_input()
		var was_paused := paused
		check(not runner.chibi_input.is_menu_open(), "Sky preview test starts with gameplay input open")
		hud._owners[61] = TouchControlsHUD.Role.JUMP
		preview.call("_toggle")
		check(preview.get("_panel").visible and not hud.is_processing_input()
			and hud._owners.is_empty() and runner.chibi_input.is_menu_open()
			and paused == was_paused,
			"Opening preview clears active touch ownership and suspends HUD input without pausing")
		preview.call("_toggle")
		check(not preview.get("_panel").visible
			and hud.is_processing_input() == was_processing
			and not runner.chibi_input.is_menu_open() and paused == was_paused,
			"Closing preview restores the prior HUD processing and gameplay input")

		hud.set_process_input(false)
		preview.call("_toggle")
		preview.call("_toggle")
		check(not hud.is_processing_input(),
			"Closing preview preserves a HUD that was already not processing input")
		hud.set_process_input(was_processing)

	var picker := hud.find_child("EmojiPicker", true, false)
	check(picker != null and picker.get("_touch_hud") == hud,
		"The expression picker receives its owning HUD directly")
	await _quit_with_scene(rooftop)


func _quit_with_scene(scene: Node) -> void:
	if is_instance_valid(scene):
		root.remove_child(scene)
		scene.free()
	await process_frame
	print("World sky wiring: ", failures, " failures")
	quit(1 if failures else 0)
