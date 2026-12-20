extends "res://tests/sandboxed_test.gd"

const ROOFTOP_SCENE := "res://levels/intro_home/intro_home.tscn"

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL ", description)


class LightingReceiver:
	extends Node
	var calls := 0

	func sync_water_ambient_lighting() -> void:
		calls += 1


func _run() -> void:
	var packed := load(ROOFTOP_SCENE) as PackedScene
	check(packed != null, "Rooftop Gym scene loads")
	if packed == null:
		quit(1)
		return
	var rooftop := packed.instantiate() as Node3D
	root.add_child(rooftop)
	current_scene = rooftop
	await process_frame
	await physics_frame

	var runner := rooftop.get_node_or_null("ChibiPlayer") as ChibiPlayer
	var hud := rooftop.get_node_or_null("TouchControlsHUD") as TouchControlsHUD
	var sky := rooftop.get_node_or_null("WorldSky") as WorldSky
	check(runner != null and runner.camera != null and hud != null and hud.chibi_input != null,
		"Home wires its player, camera, input and HUD")
	check(sky != null, "Home provides its shared WorldSky")
	if runner == null or hud == null or sky == null:
		await _quit_with_scene(rooftop)
		return
	var receiver := LightingReceiver.new()
	root.add_child(receiver)
	sky.bind_level(receiver, hud.chibi_input, hud)
	await process_frame
	check(sky.lighting_changed.is_connected(Callable(receiver, "sync_water_ambient_lighting")),
		"WorldSky connects the supplied lighting receiver")
	sky._apply()
	check(receiver.calls > 0, "WorldSky publishes lighting to its receiver")
	receiver.queue_free()
	var preview := WorldSky.add_debug_preview(sky, hud.chibi_input, hud)
	await process_frame
	check(preview != null and preview.name == "SkyPreview"
		and preview.get("_touch_hud") == hud,
		"Sky preview receives the level's HUD directly")
	if preview != null:
		var was_processing := hud.is_processing_input()
		var was_paused := paused
		check(not hud.chibi_input.is_menu_open(), "Sky preview test starts with gameplay input open")
		hud._owners[61] = TouchControlsHUD.Role.JUMP
		preview.call("_toggle")
		check(preview.get("_panel").visible and not hud.is_processing_input()
			and hud._owners.is_empty() and hud.chibi_input.is_menu_open()
			and paused == was_paused,
			"Opening preview clears active touch ownership and suspends HUD input without pausing")
		preview.call("_toggle")
		check(not preview.get("_panel").visible
			and hud.is_processing_input() == was_processing
			and not hud.chibi_input.is_menu_open() and paused == was_paused,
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
