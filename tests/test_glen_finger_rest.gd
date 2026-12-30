extends "res://tests/sandboxed_test.gd"
## Fit the landing plane to the actual Chibi hand's skinned vertices.

const MODEL := preload("res://features/character/chibi_visual.tscn")
const PALM := preload("res://features/hollow/glen/guide_palm.gd")
const POSE := preload("res://features/character/chibi_pose_preset.gd")
const GUIDE := preload("res://features/hollow/glen/visitors/reed/river_guide.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + detail)

func _run() -> void:
	var model := MODEL.instantiate() as Node3D
	root.add_child(model)
	var rigs := model.find_children("*", "Skeleton3D", true, false)
	_check(not rigs.is_empty(), "The original Chibi skeleton is present")
	if rigs.is_empty():
		model.free()
		quit(1)
		return
	var rig := rigs[0] as Skeleton3D
	var wrist := rig.find_bone("hand_l")
	_check(wrist >= 0, "The left wrist is present")
	if wrist < 0:
		model.free()
		quit(1)
		return
	rig.reset_bone_poses()
	var palm := PALM.new()
	palm._rig = rig
	palm._wrist = wrist
	palm._palm = POSE.station_palm_offset(rig, &"hand_l")
	palm._bind_skin()
	for turn in range(2):
		if turn == 1:
			rig.set_bone_pose_rotation(wrist, rig.get_bone_pose_rotation(wrist) * Quaternion(Vector3.RIGHT, 0.19))
		var local_frame: Transform3D = palm._landing_frame()
		var frame: Transform3D = rig.global_transform * local_frame
		frame.basis = frame.basis.orthonormalized()
		palm._perch = frame
		var found := 0
		var worst := 0.0
		for toe in range(6):
			var skin: Vector3 = palm.skin_point(toe)
			if not skin.is_finite():
				continue
			found += 1
			var span := float(PALM.FINGER_X[toe >> 1])
			var x := -span if toe % 2 == 0 else span
			var foot := frame * Vector3(x, 0.0008, float(PALM.FINGER_Z[toe >> 1]))
			worst = maxf(worst, foot.distance_to(skin))
		_check(found >= 4, "The landing uses real skinned hand vertices")
		_check(worst < 0.035, "The six toe sites stay close to the actual skin")
		_check(palm.skin_error() < 0.020, "The fitted plane stays close to the skin")
		print("FINGER rest turn=", turn, " probes=", found, " toe_distance=", worst,
			" plane_error=", palm.skin_error())
		var guide := GUIDE.new()
		root.add_child(guide)
		guide.setup()
		for toe in range(6):
			var x := -PALM.FOOT_X if toe % 2 == 0 else PALM.FOOT_X
			var expected := Vector3(x, 0.0008, float(PALM.FOOT_Z[toe >> 1]))
			_check(guide.foot_point(toe).distance_to(expected) < 0.0002, "Guide toe landmarks match the landing frame")
		guide.global_transform = frame
		for toe in 6:
			var skin := palm.skin_point(toe)
			guide.grip(toe,skin,1.0)
			if skin.is_finite():
				_check(guide.to_global(guide.foot_point(toe)).distance_to(skin)<.001,"Each planted foot settles on an actual vertex")
		guide.advance(.1,10.0)
		for toe in 6:
			_check(absf(guide.foot_point(toe).y-.0008)<.0002,"Feet return to the rail without a remaining twist")
		guide.free()
	model.free()
	if failures == 0:
		print("PASS: Glen finger rest uses the skinned hand")
	quit(1 if failures else 0)
