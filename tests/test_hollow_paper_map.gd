extends "res://tests/sandboxed_test.gd"
## The paper in the child’s hands stays the same after the scene ends.

const START := preload("res://levels/act_i/opening.tscn")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")


func _expect(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL: " + label)
	else:
		print("PASS: ", label)


func _finger(bank: Node) -> Vector3:
	var rig: Skeleton3D = bank._rig
	var end := rig.get_bone_global_pose(rig.find_bone("hand_r_index_03")).origin
	return bank._page().affine_inverse() * rig.to_global(end)


func _framed(camera: Camera3D, sheet: Transform3D) -> bool:
	var view := camera.get_viewport().get_visible_rect().grow(-8.)
	var inverse := camera.global_transform.affine_inverse()
	for x in [-.147, .147]:
		for z in [-.104, .104]:
			var corner: Vector3 = sheet * Vector3(x, 0, z)
			if (inverse * corner).z >= -camera.near or not view.has_point(camera.unproject_position(corner)):
				return false
	return true


func _run() -> void:
	var scene: Node = START.instantiate()
	scene.automatic = false
	root.add_child(scene)
	current_scene = scene
	scene._on_ride_finished()
	scene.gear.pick(&"trainers")
	scene.gear.pick(&"scarf")
	scene.gear.advance(scene.gear.GOGGLES_SECONDS + 1.25, scene.player_position())
	scene.trail._set_dirt()
	scene._start_bank()
	var bank: Node = scene.bank
	var page: Node3D = bank._paper
	scene.advance(8.925)
	var by_clock := _finger(bank)
	scene.advance(.355)
	var at_house := _finger(bank)
	scene.advance(.151)
	var stop := _finger(bank)
	_expect(by_clock.distance_to(Vector3(.032, .006, .099)) < .006 and at_house.distance_to(
		Vector3(-.019, .006, .099)) < .006, "Her index travels from the hour to the house")
	_expect(at_house.distance_to(stop) < .002, "It stops on the drawing")
	scene.advance(3.55)
	_expect(bank.control_restored and scene.phase == &"small" and not page.visible, "She puts the map away")
	for i in 2:
		_expect(scene.request_interaction(&"map") and not scene.request_interaction(&"map"),
			"One opening per request")
		scene.advance(7.25)
		scene._ensure_phase_camera()
		_expect(scene._interaction == &"fold_map" and page == bank._paper and page.visible
			and bank.reading_map() and scene.sequence_camera.current, "The same sheet stays open without a timer")
		_expect(_framed(scene.sequence_camera, bank._page()), "Both corners of all three panels are inside the view")
		if i == 0:
			_expect(scene.request_interaction() and not scene.request_interaction(&"fold_map"), "Pressing again folds it")
		else:
			scene.set_player_position(scene.trail.mini_point(21., 4., .05))
		scene.advance(.05)
		scene._ensure_phase_camera()
		_expect(not page.visible and scene.gameplay_camera.current and scene._interaction == &"map"
			and scene.adaptive_actor.player._controls_enabled, "Folding or walking restores the same controls")
	_expect(bank.map_checks == 2, "Only two readings were recorded")
	scene.queue_free()
	await scene.tree_exited
	for i in 4: await process_frame
	print("HOLLOW PAPER MAP ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
