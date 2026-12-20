extends "res://tests/sandboxed_test.gd"
## Exercise deterministic sampling, independent patch settings and lifecycle.

var _checks := 0
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var renderer := GrassPatchRenderer.new()
	root.add_child(renderer)
	renderer.set_process(false)
	var settings := GrassPatchSettings.new()
	settings.seed = 17
	settings.density = 8
	var bounds := Rect2(-4, -4, 8, 8)
	renderer.configure_patch(&"surface", bounds, settings, _surface)
	var samples := renderer.get_patch_transforms(&"surface")
	_check(samples.size() > 0 and samples.size() <= 512, "Surface yields a bounded number of clumps")
	for sample in samples:
		_check(sample.origin.x >= 0 and is_equal_approx(sample.origin.y, 3.0)
			and bounds.has_point(Vector2(sample.origin.x, sample.origin.z)),
			"Surface rejection and height are respected")
	renderer.remove_patch(&"surface")
	_check(renderer.get_instance_count() == 0, "Removing a patch removes its instances")
	renderer.configure_patch(&"surface", bounds, settings, _surface)
	_check(renderer.get_patch_transforms(&"surface") == samples, "Same seed and bounds reproduce transforms")
	renderer.remove_patch(&"surface")

	# Each patch has its own response flags even when cells overlap.
	var flags := [[false, false], [false, true], [true, false], [true, true]]
	var snapshots := {}
	for i in flags.size():
		var patch_settings := GrassPatchSettings.new()
		patch_settings.seed = 20 + i
		patch_settings.density = 4
		patch_settings.responds_to_player_presence = flags[i][0]
		patch_settings.responds_to_wind = flags[i][1]
		var id := StringName("patch_%d" % i)
		renderer.configure_patch(id, Rect2(-2 + i, -2, 2, 4), patch_settings)
		snapshots[id] = renderer.get_patch_transforms(id)
		_check(not snapshots[id].is_empty(), "Each response combination has instances")
	# Inputs affect shader motion only; authored roots must stay fixed.
	renderer.set_wind(Vector2(1, 1), 0.8)
	for i in flags.size():
		var id := StringName("patch_%d" % i)
		var first_batch := renderer.get_patch_batches(id)[0]
		var first_root: Vector3 = renderer.get_patch_transforms(id)[0].origin
		renderer.set_player_position(first_root)
		_check(is_equal_approx(float(first_batch.get_instance_shader_parameter(&"grass_presence_enabled")),
			1.0 if flags[i][0] else 0.0), "Nearby player response follows patch setting")
		for batch in renderer.get_patch_batches(id):
			_check(is_equal_approx(float(batch.get_instance_shader_parameter(&"grass_wind_enabled")),
				1.0 if flags[i][1] else 0.0), "Wind response follows patch setting")
	renderer.set_player_position(Vector3(100, 0, 100))
	renderer.advance_response(4.0)
	for id in snapshots:
		for batch in renderer.get_patch_batches(id):
			_check(is_zero_approx(float(batch.get_instance_shader_parameter(&"grass_presence_enabled"))),
				"Far player does not activate a batch")
	renderer.set_player_position(Vector3.ZERO)
	renderer.clear_player_position()
	renderer.advance_response(4.0)
	for id in snapshots:
		_check(renderer.get_patch_transforms(id) == snapshots[id], "Input does not move roots")
		for batch in renderer.get_patch_batches(id):
			_check(is_zero_approx(float(batch.get_instance_shader_parameter(&"grass_presence_enabled"))),
				"Clearing player disables response")
	_check(renderer.get_batch_count() > 1, "Patches are split into multiple batches")
	renderer.remove_patch(&"patch_1")
	_check(renderer.get_patch_transforms(&"patch_1").is_empty(), "Removed patch is absent")
	for id in [&"patch_0", &"patch_2", &"patch_3"]:
		_check(renderer.get_patch_transforms(id) == snapshots[id], "Removing one patch preserves neighbors")
	for id in snapshots:
		renderer.remove_patch(id)
	_test_recovery(renderer)
	_test_sphere(renderer)
	_test_explicit_transforms(renderer)
	_test_pilot_footprint(renderer)
	renderer.queue_free()

	var demo := load("res://addons/sh_grass/examples/response_demo.tscn") as PackedScene
	_check(demo != null, "Standalone demo scene loads")
	if demo != null:
		var instance := demo.instantiate()
		root.add_child(instance)
		await process_frame
		_check(instance.is_inside_tree(), "Standalone demo runs")
		instance.queue_free()
	await _test_mesh_demo()
	await process_frame
	print("=== SH_GRASS RENDERER: %d checks, %d failures ===" % [_checks, _failures])
	quit(1 if _failures else 0)


func _surface(point: Vector2) -> Vector3:
	if point.x < 0:
		return Vector3.INF
	return Vector3(point.x, 3, point.y)


func _test_recovery(renderer: GrassPatchRenderer) -> void:
	var settings := GrassPatchSettings.new()
	_check(is_equal_approx(settings.presence_hold_seconds, 1.0), "Default hold is one second")
	_check(is_equal_approx(settings.presence_recovery_seconds, 2.0), "Default recovery is two seconds")
	settings.density = 64
	renderer.configure_patch(&"trail", Rect2(-2, -1, 4, 2), settings)
	var transforms := renderer.get_patch_transforms(&"trail")
	var batches := renderer.get_patch_batches(&"trail")
	if not _check_present(transforms.size() > 0 and batches.size() > 0, "Trail contains clumps"):
		return
	# The first batch may cover only one cell, so read its first clump directly.
	var batch := batches[0]
	# The dummy renderer cannot read MultiMesh transforms. The first cell's
	# transforms are first in the patch inspection result.
	var root_position := transforms[0].origin
	var near := root_position + Vector3(0.3, 0, 0)
	renderer.set_player_position(near)
	var bend := renderer.get_clump_bend(batch, 0)
	_check(bend.length() > 0.1, "Contact bends the clump immediately")
	renderer.advance_response(4.0)
	renderer.clear_player_position()
	renderer.advance_response(0.9)
	_check(renderer.get_clump_bend(batch, 0).is_equal_approx(bend), "Bend holds after departure")
	renderer.advance_response(0.1)
	_check(renderer.get_clump_bend(batch, 0).is_equal_approx(bend), "Bend holds through one second")
	renderer.advance_response(1.0)
	_check(is_equal_approx(renderer.get_clump_bend(batch, 0).length(), bend.length() * 0.5),
		"Recovery reaches half bend at its midpoint")
	# Re-enter during recovery. The full bend returns and the hold restarts.
	renderer.set_player_position(near)
	_check(renderer.get_clump_bend(batch, 0).is_equal_approx(bend), "Re-entry restores the bend")
	renderer.set_player_position(Vector3(100, 0, 100))
	renderer.advance_response(0.9)
	_check(renderer.get_clump_bend(batch, 0).is_equal_approx(bend), "Re-entry renews the hold")
	renderer.advance_response(2.1)
	_check(renderer.get_clump_bend(batch, 0).length() < bend.length(), "Bend eases during recovery")
	renderer.advance_response(1.0)
	_check(renderer.get_clump_bend(batch, 0).is_zero_approx(), "Bend returns upright after recovery")
	renderer.remove_patch(&"trail")

	settings.presence_hold_seconds = 0.25
	settings.presence_recovery_seconds = 0.5
	renderer.configure_patch(&"fast", Rect2(-2, -1, 4, 2), settings)
	batch = renderer.get_patch_batches(&"fast")[0]
	root_position = renderer.get_patch_transforms(&"fast")[0].origin
	renderer.set_player_position(root_position + Vector3(0.3, 0, 0))
	bend = renderer.get_clump_bend(batch, 0)
	renderer.clear_player_position()
	renderer.advance_response(0.5)
	_check(is_equal_approx(renderer.get_clump_bend(batch, 0).length(), bend.length() * 0.5),
		"Hold and recovery can be tuned independently")
	renderer.advance_response(0.3)
	_check(renderer.get_clump_bend(batch, 0).is_zero_approx(), "Custom recovery expires")
	renderer.remove_patch(&"fast")

	settings.presence_hold_seconds = 0
	settings.presence_recovery_seconds = 0
	renderer.configure_patch(&"instant", Rect2(-2, -1, 4, 2), settings)
	batch = renderer.get_patch_batches(&"instant")[0]
	root_position = renderer.get_patch_transforms(&"instant")[0].origin
	renderer.set_player_position(root_position + Vector3(0.3, 0, 0))
	_check(renderer.get_clump_bend(batch, 0).length() > 0.1, "Zero duration still bends on contact")
	renderer.clear_player_position()
	renderer.advance_response(0.01)
	_check(renderer.get_clump_bend(batch, 0).is_zero_approx(), "Zero duration releases immediately")
	renderer.remove_patch(&"instant")

	# Two spots in one batch recover on their own clocks.
	settings.presence_hold_seconds = 1
	settings.presence_recovery_seconds = 2
	renderer.configure_patch(&"spots", Rect2(1, 1, 5, 1), settings)
	batch = renderer.get_patch_batches(&"spots")[0]
	transforms = renderer.get_patch_transforms(&"spots")
	var far_index := 0
	for i in transforms.size():
		if transforms[i].origin.x > transforms[far_index].origin.x:
			far_index = i
	root_position = transforms[0].origin
	renderer.set_player_position(root_position + Vector3(0.1, 0, 0))
	var first_bend := renderer.get_clump_bend(batch, 0)
	renderer.set_player_position(transforms[far_index].origin + Vector3(0.1, 0, 0))
	var second_bend := renderer.get_clump_bend(batch, far_index)
	renderer.advance_response(1.5)
	_check(renderer.get_clump_bend(batch, 0).length() < first_bend.length(),
		"First spot recovers after departure")
	_check(renderer.get_clump_bend(batch, far_index).is_equal_approx(second_bend),
		"Second spot stays bent while occupied")
	renderer.advance_response(1.5)
	_check(renderer.get_clump_bend(batch, 0).is_zero_approx(), "First spot finishes independently")
	_check(renderer.get_clump_bend(batch, far_index).is_equal_approx(second_bend),
		"Occupied spot does not recover")
	root.remove_child(renderer)
	root.add_child(renderer)
	renderer.set_process(false)
	_check(renderer.get_clump_bend(batch, far_index).is_zero_approx(), "Leaving the tree clears the trail")
	renderer.remove_patch(&"spots")

	settings.responds_to_player_presence = false
	settings.responds_to_wind = true
	renderer.configure_patch(&"wind_only", Rect2(1, 1, 2, 1), settings)
	batch = renderer.get_patch_batches(&"wind_only")[0]
	root_position = renderer.get_patch_transforms(&"wind_only")[0].origin
	renderer.set_player_position(root_position)
	renderer.set_wind(Vector2.RIGHT, 0.8)
	renderer.advance_response(1.0)
	_check(renderer.get_clump_bend(batch, 0).is_zero_approx(), "Disabled presence leaves no trail")
	_check(is_equal_approx(float(batch.get_instance_shader_parameter(&"grass_wind_enabled")), 1.0),
		"Wind remains enabled with presence disabled")
	renderer.remove_patch(&"wind_only")


func _check_present(condition: bool, message: String) -> bool:
	_check(condition, message)
	return condition


func _test_sphere(renderer: GrassPatchRenderer) -> void:
	renderer.clear_player_position()
	renderer.advance_response(4.0)
	var settings := GrassPatchSettings.new()
	settings.density = 64
	renderer.configure_patch(&"sphere", Rect2(1, 1, 1, 1), settings)
	var batch := renderer.get_patch_batches(&"sphere")[0]
	var root_position := renderer.get_patch_transforms(&"sphere")[0].origin
	# Contact is measured against the canopy from the root to its top.
	renderer.set_impact_sphere(root_position + Vector3(0, 2, 0), 0.37)
	_check(renderer.get_clump_bend(batch, 0).is_zero_approx(), "Sphere above canopy does not bend grass")
	renderer.clear_player_position()
	renderer.set_impact_sphere(root_position + Vector3(0, -1, 0), 0.37)
	_check(renderer.get_clump_bend(batch, 0).is_zero_approx(), "Sphere below roots does not bend grass")
	renderer.clear_player_position()
	renderer.set_impact_sphere(root_position + Vector3(0.2, 0.15, 0), 0.37, 0.5)
	var half := renderer.get_clump_bend(batch, 0)
	_check(half.x < -0.1, "Sphere bends grass away from its side")
	renderer.clear_player_position()
	renderer.advance_response(4.0)
	renderer.set_impact_sphere(root_position + Vector3(0.2, 0.15, 0), 0.37, 1.0)
	var full := renderer.get_clump_bend(batch, 0)
	_check(is_equal_approx(full.length() * 0.5, half.length()), "Sphere strength scales the bend")
	renderer.set_impact_sphere(root_position + Vector3(-0.2, 0.15, 0), 0.37)
	_check(renderer.get_clump_bend(batch, 0).x > 0.1, "A live reversal changes the bend direction")
	renderer.set_impact_sphere(root_position + Vector3(0, 0.15, 0.2), 0.37)
	_check(renderer.get_clump_bend(batch, 0).y < -0.1, "Sideways contact bends away along Z")
	renderer.set_impact_sphere(root_position + Vector3(0, 0.15, 0), 0.37, 0.0)
	renderer.advance_response(4.0)
	_check(renderer.get_clump_bend(batch, 0).is_zero_approx(), "Zero strength ends contact and allows recovery")
	renderer.clear_player_position()
	renderer.advance_response(4.0)
	renderer.set_impact_sphere(root_position + Vector3(-0.2, 0.15, 0), 0.37)
	_check(renderer.get_clump_bend(batch, 0).x > 0.1, "Opposite contact bends in the opposite direction")
	renderer.clear_player_position()
	renderer.advance_response(4.0)
	renderer.set_impact_sphere(root_position + Vector3(-0.55, 0.15, 0.1), 0.37)
	_check(renderer.get_clump_bend(batch, 0).is_zero_approx(), "Outside sphere has no contact")
	renderer.set_impact_sphere(root_position + Vector3(0.55, 0.15, 0.1), 0.37)
	_check(renderer.get_clump_bend(batch, 0).length() > 0.1, "Nearby sweep catches a clump between samples")
	renderer.clear_player_position()
	renderer.advance_response(4.0)
	renderer.set_impact_sphere(root_position + Vector3(0.55, 0.15, 0.1), 0.37)
	renderer.set_impact_sphere(root_position + Vector3(-0.55, 0.15, 0.1), 0.37)
	_check(renderer.get_clump_bend(batch, 0).length() > 0.1, "Reverse sweep catches the same clump")
	renderer.clear_player_position()
	renderer.advance_response(4.0)
	renderer.set_impact_sphere(root_position + Vector3(-10, 0.15, 0), 0.37)
	renderer.set_impact_sphere(root_position + Vector3(10, 0.15, 0), 0.37)
	_check(renderer.get_clump_bend(batch, 0).is_zero_approx(), "Teleport does not sweep across the patch")
	renderer.clear_player_position()
	renderer.set_impact_sphere(root_position + Vector3(0, 0.15, 0), 0.37, 0.0)
	_check(renderer.get_clump_bend(batch, 0).is_zero_approx(), "Zero strength has no contact")
	renderer.remove_patch(&"sphere")


func _test_explicit_transforms(renderer: GrassPatchRenderer) -> void:
	var settings := GrassPatchSettings.new()
	settings.responds_to_player_presence = true
	settings.responds_to_wind = false
	var transforms: Array[Transform3D] = [
		Transform3D(Basis(Vector3.UP, 0.7).scaled(Vector3.ONE * 1.2), Vector3(-0.1, 3, 2)),
		Transform3D(Basis.IDENTITY, Vector3(0.1, 2, 2)),
	]
	renderer.configure_transforms(&"authored", transforms, settings)
	_check(renderer.get_patch_transforms(&"authored") == transforms,
		"Explicit roots, rotation and scale survive cell grouping")
	var batches := renderer.get_patch_batches(&"authored")
	_check(batches.size() == 2, "Explicit transforms split across the signed boundary")
	for batch in batches:
		_check(is_zero_approx(float(batch.get_instance_shader_parameter(&"grass_wind_enabled"))),
			"Explicit transforms respect wind settings")
	renderer.configure_transforms(&"authored", [], settings)
	_check(renderer.get_patch_transforms(&"authored").is_empty(), "Empty transforms clear the patch")
	renderer.remove_patch(&"authored")


func _test_pilot_footprint(renderer: GrassPatchRenderer) -> void:
	renderer.clear_player_position()
	renderer.advance_response(4.0)
	var settings := GrassPatchSettings.new()
	settings.density = 64
	settings.blade_scale = 0.9
	renderer.configure_patch(&"footprint", Rect2(1, 1, 1, 1), settings)
	var batch := renderer.get_patch_batches(&"footprint")[0]
	var root_position := renderer.get_patch_transforms(&"footprint")[0].origin
	var waist := root_position + Vector3.UP * 0.55
	# Each sample starts with a fresh trail so the hold cannot mask the pressure.
	for offset in [Vector3.ZERO, Vector3(0.12, 0, 0), Vector3(0, 0, -0.25)]:
		renderer.clear_player_position()
		renderer.advance_response(4.0)
		renderer.set_impact_sphere(waist + offset, 0.37)
		_check(is_equal_approx(renderer.get_clump_bend(batch, 0).length(), 1.0),
			"Pilot footprint applies full pressure across its inner area")
	renderer.clear_player_position()
	renderer.advance_response(4.0)
	renderer.set_impact_sphere(waist + Vector3(0.34, 0, 0), 0.37)
	var edge := renderer.get_clump_bend(batch, 0).length()
	_check(edge > 0 and edge < 1, "Pressure eases at the footprint edge")
	renderer.clear_player_position()
	renderer.advance_response(4.0)
	renderer.set_impact_sphere(waist + Vector3(0.40, 0, 0), 0.37)
	_check(renderer.get_clump_bend(batch, 0).is_zero_approx(), "Outside the footprint stays upright")
	renderer.clear_player_position()
	renderer.advance_response(4.0)
	renderer.set_impact_sphere(waist + Vector3(-0.6, 0, 0.12), 0.37)
	renderer.set_impact_sphere(waist + Vector3(0.6, 0, 0.12), 0.37)
	_check(is_equal_approx(renderer.get_clump_bend(batch, 0).length(), 1.0),
		"Fast crossing retains full pressure along the swept trail")
	renderer.advance_response(0.9)
	_check(is_equal_approx(renderer.get_clump_bend(batch, 0).length(), 1.0), "Swept trail holds")
	renderer.advance_response(1.1)
	_check(is_equal_approx(renderer.get_clump_bend(batch, 0).length(), 0.5), "Swept trail eases upright")
	renderer.clear_player_position()
	renderer.advance_response(4.0)
	renderer.set_impact_sphere(root_position + Vector3.UP * 1.2, 0.37)
	renderer.set_impact_sphere(root_position + Vector3(0.2, 1.2, 0), 0.37)
	_check(renderer.get_clump_bend(batch, 0).is_zero_approx(), "Jumping above the canopy leaves grass upright")
	renderer.clear_player_position()
	renderer.remove_patch(&"footprint")


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL " + message)


func _test_mesh_demo() -> void:
	var scene := load("res://addons/sh_grass/examples/mesh_demo.tscn") as PackedScene
	if not _check_present(scene != null, "Replacement mesh demo loads"):
		return
	var demo := scene.instantiate()
	root.add_child(demo)
	var renderer: GrassPatchRenderer = demo.get("_renderer")
	var grass := renderer.get_patch_batches(&"grass")
	var leaves := renderer.get_patch_batches(&"broadleaf")
	if not _check_present(not grass.is_empty() and not leaves.is_empty(), "Both mesh patches render"):
		demo.queue_free()
		return
	_check(grass[0].multimesh.mesh != leaves[0].multimesh.mesh, "Patches use different meshes")
	_check(leaves[0].multimesh.mesh.get_surface_count() > 0, "Replacement has geometry")
	for key in [KEY_1, KEY_2]:
		var event := InputEventKey.new()
		event.keycode = key
		event.pressed = true
		demo.call("_unhandled_key_input", event)
		for id in [&"grass", &"broadleaf"]:
			var batch := renderer.get_patch_batches(id)[0]
			var expected_wind := 1.0 if key == KEY_1 else 0.0
			_check(is_equal_approx(float(batch.get_instance_shader_parameter(&"grass_wind_enabled")),
				expected_wind), "Both meshes inherit wind setting")
			var settings: Resource = demo.get("_settings") if id == &"grass" else demo.get("_leaf_settings")
			_check(not bool(settings.get("responds_to_player_presence")), "Both meshes inherit player setting")
			var position := renderer.get_patch_transforms(id)[0].origin
			renderer.set_player_position(position + Vector3(0.2, 0, 0))
			_check(is_zero_approx(renderer.get_clump_bend(batch, 0).length()),
				"Disabled player response leaves replacement and grass upright")
	demo.queue_free()
	await process_frame
