extends "res://tests/sandboxed_test.gd"
## The one preparation action moves each prop and poses the hands in order.

const OPEN := preload("res://levels/act_i/opening.tscn")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL: " + label)

func _sample(gear, rig: Skeleton3D, time: float) -> Dictionary:
	gear.advance_prepare(time - gear.prepare_time)
	rig.reset_bone_poses()
	gear.apply_pose(rig)
	var right := rig.find_bone("hand_r")
	var left := rig.find_bone("hand_l")
	return {"right":rig.global_transform * rig.get_bone_global_pose(right).origin,
		"left":rig.global_transform * rig.get_bone_global_pose(left).origin}

func _partial(item: StringName) -> void:
	var opening = OPEN.instantiate()
	opening.automatic = false
	root.add_child(opening)
	opening._on_ride_finished()
	opening.home.restore_discovered()
	opening._change_phase(&"home_complete")
	opening.set_player_position(Vector3(1.65, 3.10, -1.68))
	var gear = opening.gear
	_check(gear.pick(item), "One item can be collected separately")
	_check(gear.begin_prepare(opening.player_position()), "Preparation resumes with one item packed")
	gear.advance_prepare(1.1)
	if item == &"trainers":
		_check(not gear._moving_trainers[0].visible and not gear._moving_trainers[1].visible,
			"Already packed trainers are not taken out again")
	else:
		_check(not gear._moving_scarf.visible, "The packed scarf is not taken out again")
	gear.advance_prepare(10.0)
	_check(gear.ready_to_leave() and not gear.preparing, "The remaining kit is completed")
	opening.queue_free()
	await opening.tree_exited
	await process_frame

func _run() -> void:
	var opening = OPEN.instantiate()
	opening.automatic = false
	root.add_child(opening)
	opening._on_ride_finished()
	opening.home.restore_discovered()
	opening._change_phase(&"home_complete")
	opening.set_player_position(Vector3(1.65, 3.10, -1.68))
	var gear = opening.gear
	var rig: Skeleton3D = opening.player_skeleton()
	for i in 2:
		var flap: Node3D = opening.home.flaps[i]
		var tip := flap.to_global(Vector3(0.215 if i == 0 else -0.215, 0, 0))
		_check(tip.y < flap.global_position.y, "The open flap hangs outside the box")
	_check(gear.begin_prepare(opening.player_position()), "Preparation starts at the open box")
	var first := _sample(gear, rig, 0.95)
	_check(gear._moving_trainers[0].visible and gear._moving_trainers[1].visible,
		"Both trainers remain visible while the first moves")
	var second := _sample(gear, rig, 1.90)
	_check((first.right as Vector3).distance_to(second.right) > 0.025,
		"The hand follows the second trainer")
	var scarf := _sample(gear, rig, 3.20)
	_check(gear._moving_scarf.visible and not opening.home.box_scarf.visible,
		"The scarf moves from the box to the cheek")
	_check((scarf.right as Vector3).distance_to(second.right) > 0.08,
		"The hand rises from the trainer to the scarf")
	var goggles := _sample(gear, rig, 4.55)
	_check((goggles.left as Vector3).distance_to(scarf.left) > 0.08
		and (goggles.right as Vector3).distance_to(scarf.right) > 0.08,
		"Both hands lift the goggles")
	gear.advance_prepare(1.1)
	_check(not gear.preparing and gear.ready_to_leave() and gear.don_count == 1,
		"One action completes all three pieces of equipment")
	opening.queue_free()
	await opening.tree_exited
	await process_frame
	await _partial(&"trainers")
	await _partial(&"scarf")
	print("MOVING_DAY_PREPARE_POSE ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(1 if failures else 0)
