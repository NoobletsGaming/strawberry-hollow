extends "res://tests/sandboxed_test.gd"
## The original hatchback opens at the rear and the two hands meet on the hop.

const OPEN := preload("res://levels/act_i/opening.tscn")
const EXIT := preload("res://features/act_opening/ride_exit.gd")
const DOOR := preload("res://features/act_opening/story_car_door.gd")
const PALM := preload("res://features/character/chibi_pose_preset.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL: " + message)

func _run() -> void:
	var opening = OPEN.instantiate()
	opening.automatic = false
	root.add_child(opening)
	opening._on_ride_finished()
	var stage = opening.stage
	var exit = stage.ride_exit
	var car: Node3D = stage.car
	var hinge: Node3D = exit.door.hinge
	_check(is_instance_valid(hinge), "The rear door is installed")
	if not is_instance_valid(hinge):
		opening.queue_free()
		await opening.tree_exited
		quit(1)
		return
	var leaf := hinge.find_child("DoorSkin", true, false) as MeshInstance3D
	var body := car.get_node("FamilyHatchback") as MeshInstance3D
	_check(leaf != null and leaf.mesh.get_surface_count() >= 5 and body.mesh.get_surface_count() == 17,
		"The door includes the original paint, trim and glass")
	var closed: Vector3 = exit.door.handle(car)
	_check(hinge.rotation.is_zero_approx(), "The door starts closed")
	var time := 0.0
	for mark: float in [0.65, 1.20, 1.66, 1.84, 2.02, 2.20, 2.35, 2.80, 3.08, 6.95]:
		opening.advance(mark - time)
		time = mark
		var sample: Dictionary = exit.sample(car, mark)
		var actual: Vector3 = opening.runner.global_position
		_check(actual.distance_to(sample.position) < 0.025, "The child follows the door path at %.2f" % mark)
		_check(is_equal_approx(hinge.rotation.y, DOOR.OPEN_ANGLE * EXIT.door_open(mark)),
			"The door follows its clock at %.2f" % mark)
		if mark == 1.20:
			_check(exit.door.handle(car).distance_to(closed) > 0.6, "The door swings on its front hinge")
		if mark >= 1.66 and mark <= 2.20:
			var rig: Skeleton3D = opening.player_skeleton()
			var hand := rig.find_bone("hand_l")
			var palm := rig.global_transform * rig.get_bone_global_pose(hand) * PALM.station_palm_offset(rig, &"hand_l").origin
			var dad_palm: Vector3 = stage.father_rig.socket("r").origin
			var target: Vector3 = sample.grip
			print("MOVING_DAY_EXIT_CONTACT t=", mark, " child=", palm.distance_to(target),
				" dad=", dad_palm.distance_to(target), " target=", target)
			_check(palm.distance_to(target) < 0.075 and dad_palm.distance_to(target) < 0.075,
				"Both hands meet during the hop at %.2f" % mark)
		if mark == 2.35:
			_check(absf(actual.y - 0.18) < 0.03, "The hop lands on the driveway")
	_check(hinge.rotation.is_zero_approx(), "The door is closed before free play")
	opening.advance(0.15)
	_check(opening.phase == &"wait" and is_instance_valid(exit.door.hinge), "Arrival ends in free play")
	opening.queue_free()
	await opening.tree_exited
	await process_frame
	print("MOVING_DAY_EXIT ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(1 if failures else 0)
