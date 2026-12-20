extends "res://tests/sandboxed_test.gd"

## Exercise the reusable scarf canopy presentation without a movement controller.

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var player := preload("res://features/character/chibi_player.tscn").instantiate() as ChibiPlayer
	root.add_child(player)
	await process_frame
	var pivot := player.chibi.get_node("VisualPivot") as Node3D
	var model := pivot.get_node("ChibiModel")
	var skeleton := model.get_node("Armature/Skeleton3D") as Skeleton3D
	var mesh := ChibiScarfGlider.find_body_scarf_mesh(model)
	_check(skeleton != null and mesh != null, "The production model exposes the scarf and skeleton")
	if skeleton == null or mesh == null:
		player.queue_free()
		quit(1)
		return
	var scarf := ChibiScarfGlider.new()
	player.add_child(scarf)
	_check(scarf.attach_to(pivot, skeleton, mesh), "The canopy binds to the authored hand and scarf bones")
	if not scarf._layout_valid:
		player.queue_free()
		quit(1)
		return
	scarf.update_pose(&"stowed", 0.0, 0.0, 0.0, 1.0 / 60.0)
	_check(not scarf._canopy_root.visible, "The stowed canopy is hidden")
	scarf.update_pose(&"deploy", 0.5, 0.0, 0.0, 1.0 / 60.0)
	_check(scarf._canopy_root.visible and scarf._deployment > 0.0 and scarf._deployment < 1.0,
		"Deployment exposes a partially open canopy")
	scarf.update_pose(&"glide", 1.0, 1.0, 0.6, 1.0 / 60.0, Vector3(2, -2, -4), 0.8, Vector3.RIGHT * 3)
	scarf.update_hand_pins()
	var targets := scarf.get_corner_targets()
	_check(targets.size() == 4 and targets[0].distance_to(targets[1]) > 0.01
		and targets[0].distance_to(targets[2]) > 0.01, "Four distinct hand-bound canopy corners are available")
	_check(is_equal_approx(float(scarf._canopy_material.get_shader_parameter("wind_load")), 0.8),
		"The flight wind load reaches the canopy shader")
	_check(is_equal_approx(float(scarf._canopy_material.get_shader_parameter("bank")), 0.6),
		"Bank reaches the canopy shader")
	_check(ChibiScarfGlider.touchdown_hand_release(0.5, 1) >
		ChibiScarfGlider.touchdown_hand_release(0.5, 0), "Touchdown releases the right hand first")
	scarf.update_pose(&"stow", 1.0, 1.0, 0.0, 1.0 / 60.0, Vector3.ZERO, 0.8, Vector3.RIGHT, true)
	_check(not scarf._canopy_root.visible and is_zero_approx(scarf._opacity), "Touchdown restores the body scarf")
	scarf.update_pose(&"stowed", 0.0, 0.0, 0.0, 1.0 / 60.0)
	_check(is_zero_approx(scarf._flight_wind_load), "Stowed state clears wind load")
	player.queue_free()
	await process_frame
	quit(1 if failures else 0)


func _check(condition: bool, message: String) -> void:
	print(("PASS: " if condition else "FAIL: ") + message)
	if not condition:
		failures += 1
