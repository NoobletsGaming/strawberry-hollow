extends "res://tests/sandboxed_test.gd"
## Resume real scenes with each meaningful packing state and a door map.

const RECORD := preload("res://features/act_opening/arrival_record.gd")
const OPENING := preload("res://levels/act_i/opening.tscn")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	if ok:
		print("PASS: ", label)
	else:
		failures += 1
		push_error("FAIL: " + label)

func _run() -> void:
	var opening: Node = OPENING.instantiate()
	opening.set("automatic", false)
	root.add_child(opening)
	opening._on_ride_finished()
	var record := {"version": 2, "checkpoint": "quiet", "window_seen": true,
		"photo_pose": "bunny", "map_taken": false, "invited": false,
		"trainers": true, "scarf": false, "goggles": false}
	var home_record := record.duplicate()
	home_record.checkpoint = "home"
	home_record.trainers = false
	_check(RECORD.restore(opening, home_record), "Restore before the box discovery")
	opening.set_player_position(Vector3(1.65, 3.10, -1.68))
	opening.home.advance(1.5, &"inside")
	_check(opening.home.room_view, "A pause by the box opens the room view")
	var rig: Skeleton3D = opening.player_skeleton()
	var thigh := rig.find_bone("thigh_l")
	var before := rig.get_bone_pose_rotation(thigh)
	opening.home.apply_room_pose(rig)
	_check(not before.is_equal_approx(rig.get_bone_pose_rotation(thigh)),
		"The room pose uses the seated leg animation")
	rig.reset_bone_poses()
	opening.runner.velocity = Vector3.RIGHT
	opening.home.advance(0.05, &"inside")
	_check(not opening.home.room_view, "Movement releases the room view")
	opening.runner.velocity = Vector3.ZERO
	_check(RECORD.restore(opening, record), "Restore trainers only")
	_check(opening.phase == &"home_complete" and opening.gear.has_item(&"trainers")
		and not opening.gear.has_item(&"scarf") and not opening.gear.goggles_worn,
		"The scarf and goggles remain to be packed")
	_check(is_instance_valid(opening._brochure) and opening._brochure.visible,
		"The unclaimed map is attached to the door")
	_check(RECORD.capture(opening) == record, "Partial packing round trips")
	record.trainers = false
	record.scarf = true
	_check(RECORD.restore(opening, record) and opening.gear.has_item(&"scarf")
		and not opening.gear.has_item(&"trainers"), "Restore scarf only")
	record.trainers = true
	_check(RECORD.restore(opening, record), "Restore while the goggles are being worn")
	opening.gear.advance(2.0, opening.player_position())
	_check(opening.gear.ready_to_leave(), "The goggles gesture completes after resuming")
	record.checkpoint = "porch"
	record.goggles = true
	record.map_taken = true
	_check(RECORD.restore(opening, record), "Restore a packed porch exit")
	_check(opening.phase == &"porch" and opening.departure.door_opened
		and opening.gear.ready_to_leave() and not opening._brochure.visible,
		"The open door and carried map survive the exit")
	record.checkpoint = "park"
	record.invited = true
	_check(RECORD.restore(opening, record), "Restore the park checkpoint")
	_check(opening.phase == &"departed" and opening.trail.invited
		and opening.gear.ready_to_leave(), "The butterfly route and kit survive the return")
	var invalid := record.duplicate()
	invalid.goggles = false
	_check(not RECORD.restore(opening, invalid) and opening.phase == &"departed",
		"Invalid data leaves the live scene unchanged")
	print("MOVING_DAY_RESUME ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(1 if failures else 0)
