extends "res://tests/sandboxed_test.gd"
## The bunny pose puts a raised, spread hand on its own side of the head.

const OPEN := preload("res://levels/act_i/opening.tscn")
const PALM := preload("res://features/character/chibi_pose_preset.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL: " + label)

func _bone(rig: Skeleton3D, bone: String) -> Transform3D:
	return rig.get_bone_global_pose(rig.find_bone(bone))

func _run() -> void:
	var opening = OPEN.instantiate()
	opening.automatic = false
	root.add_child(opening)
	opening._on_ride_finished()
	opening.advance(7.1)
	opening.set_player_position(Vector3(0.5, -0.45, 3.5))
	opening._on_request_pressed()
	opening.photo_choices._select(1)
	opening.photo_choices._render_preview()
	var rig: Skeleton3D = opening.player_skeleton()
	var head := _bone(rig, "head").origin
	var shoulder := _bone(rig, "upperarm_r").origin
	var palm := (_bone(rig, "hand_r") * PALM.station_palm_offset(rig, &"hand_r")).origin
	var index_base := _bone(rig, "hand_r_index_01").origin
	var index_tip := _bone(rig, "hand_r_index_03").origin
	var middle_base := _bone(rig, "hand_r_middle_01").origin
	var middle_tip := _bone(rig, "hand_r_middle_03").origin
	var ring_a := _bone(rig, "hand_r_ring_01").origin
	var ring_b := _bone(rig, "hand_r_ring_02").origin
	var ring_c := _bone(rig, "hand_r_ring_03").origin
	var curl := (ring_b - ring_a).normalized().dot((ring_c - ring_b).normalized())
	print("PHOTO_BUNNY head=", head, " shoulder=", shoulder, " palm=", palm,
		" index=", index_tip, " middle=", middle_tip, " ring_curl=", curl)
	_check((palm.x - head.x) * (shoulder.x - head.x) > 0.0, "The hand stays on the shoulder's side")
	_check(index_tip.y - palm.y > 0.04, "The index rises beside the head")
	_check(index_tip.distance_to(middle_tip) > index_base.distance_to(middle_base) + 0.012,
		"The index and middle fingers form a V")
	_check(curl < 0.92, "The ring finger folds into the palm")
	opening.queue_free()
	await opening.tree_exited
	await process_frame
	print("MOVING_DAY_PHOTO_GESTURE ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(1 if failures else 0)
