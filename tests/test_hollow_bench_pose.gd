extends "res://tests/sandboxed_test.gd"
## Exercise the native rig across every row, including the two-hand handover.
## No character movement, workshop input or save state is involved.

const VISUAL := preload("res://features/character/chibi_visual.tscn")
const BENCH := preload("res://features/character/finishes/bench_pose.gd")
const WORK := preload("res://features/hollow/workshop/workshop.gd")
const IDLE := preload("res://assets/characters/animations/clips/Idle.res")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if ok:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)

func _run() -> void:
	var visual := VISUAL.instantiate() as Node3D
	var bench := Transform3D(Basis(Vector3.UP, .61), Vector3(4, 2, -3))
	var work := WORK.new()
	root.add_child(work)
	work.setup()
	work.transform = bench
	visual.transform = bench * Transform3D(Basis(Vector3.UP, PI), WORK.STAND - WORK.SITE)
	root.add_child(visual)
	var rig := visual.get_node("Armature/Skeleton3D") as Skeleton3D
	_check(rig != null, "The authored skeleton is available")
	if rig == null:
		visual.free()
		work.free()
		quit(1)
		return
	rig.reset_bone_poses()
	var pelvis := rig.find_bone("pelvis")
	var initial := rig.get_bone_global_pose(pelvis)
	_check(BENCH.apply(rig, bench, bench * Vector3.ZERO, 0.0).is_empty()
		and rig.get_bone_global_pose(pelvis).is_equal_approx(initial), "Zero weight leaves the pose intact")
	var max_hand := 0.0
	var max_foot := 0.0
	var max_length_change := 0.0
	var handover := false
	var finite := true
	var samples := sample_points(work)
	_check(samples.size() == 36, "All four real passes and the final tuck are sampled")
	for sample: Dictionary in samples:
		_stage_idle(rig)
		var point: Vector3 = sample.point
		if int(sample.row) == 0 and int(sample.step) == 0:
			_pose_info("IDLE", rig, bench, point)
		var lengths: Dictionary = {}
		for side in ["_l", "_r"]:
			lengths[side] = _arm_length(rig, side)
		var result := BENCH.apply(rig, bench, point)
		if int(sample.row) == 0 and int(sample.step) == 0:
			_pose_info("SOLVED", rig, bench, point)
		if result.is_empty():
			finite = false
			continue
		handover = handover or (float(result._l_grip) > .99 and float(result._r_grip) > .99)
		for side in ["_l", "_r"]:
			var err := float(result[side + "_error"])
			finite = finite and is_finite(err)
			max_hand = maxf(max_hand, err)
			max_foot = maxf(max_foot, float(result[side + "_foot_error"]))
			max_length_change = maxf(max_length_change, absf(_arm_length(rig, side) - float(lengths[side])))
		print("BENCH row=", sample.row, " travel=", sample.step, " palms=", result._l_error, "/", result._r_error,
			" grip=", result._l_grip, "/", result._r_grip)
	_check(finite and handover, "Both hands share the handle during the handover")
	_check(max_hand < .055, "Palms reach the handle or the rail throughout the stroke, maximum %.3f" % max_hand)
	_check(max_foot < .025, "Both feet follow their planted or lifted targets, maximum error %.3f" % max_foot)
	_check(max_length_change < .0005, "Arm segments retain their lengths, maximum change %.5f" % max_length_change)
	visual.free()
	work.free()
	await process_frame
	await process_frame
	print("HOLLOW BENCH POSE ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)

func _arm_length(rig: Skeleton3D, side: String) -> float:
	var a := rig.get_bone_global_pose(rig.find_bone("upperarm" + side)).origin
	var b := rig.get_bone_global_pose(rig.find_bone("lowerarm" + side)).origin
	var c := rig.get_bone_global_pose(rig.find_bone("hand" + side)).origin
	return a.distance_to(b) + b.distance_to(c)

## Match the scripted actor's idle sample before testing the work pose.
static func _stage_idle(rig: Skeleton3D) -> void:
	rig.reset_bone_poses()
	for track in IDLE.get_track_count():
		if IDLE.track_get_type(track) != Animation.TYPE_ROTATION_3D: continue
		var bone := rig.find_bone(str(IDLE.track_get_path(track)).get_slice(":", 1))
		if bone >= 0:
			rig.set_bone_pose_rotation(bone, IDLE.rotation_track_interpolate(track, 0.0))

static func _pose_info(label: String, rig: Skeleton3D, bench: Transform3D, point: Vector3) -> void:
	var to_bench := bench.affine_inverse() * rig.global_transform
	var head := rig.find_bone("head")
	var pose := rig.get_bone_global_pose(head)
	var rest := rig.get_bone_global_rest(head)
	var facing := (to_bench.basis * pose.basis * rest.basis.inverse() * Vector3.BACK).normalized()
	var pitch := rad_to_deg(asin(clampf(-facing.y, -1.0, 1.0)))
	print("BENCH POSTURE ", label, " head=", to_bench * pose.origin, " facing=", facing,
		" pitch_down=", pitch, " target=", bench.affine_inverse() * point)
	for name in ["pelvis", "spine_01", "spine_02", "upperarm_l", "upperarm_r"]:
		var bone := rig.find_bone(name)
		if bone >= 0: print("BENCH BONE ", name, " = ", to_bench * rig.get_bone_global_pose(bone).origin)

## Use the actual shuttle, including its turn beneath the rail on the last pass.
static func sample_points(work: WORK) -> Array[Dictionary]:
	var points: Array[Dictionary] = []
	if not work.begin(): return points
	for row in WORK.PASSES:
		if not work.pull(): return []
		for step in 9:
			if step > 0: work.advance(WORK.PULL_TIME / 8.0)
			points.append({"row": row, "step": step, "point": work.work_point()})
		work.advance(.0001)
	return points
