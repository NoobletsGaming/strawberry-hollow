extends RefCounted
## Chibi's forearm pronation and finger curl for station grips and, when asked,
## ledge-hang grips, whose fingers hook further over the lip.

const MAX_FOREARM_ROLL := deg_to_rad(75.0)
const HANDS := [ShSupportTarget.SLOT_LEFT_HAND, ShSupportTarget.SLOT_RIGHT_HAND]
const DIGITS := ["index", "middle", "ring", "pinky"]
## Per-joint curl (knuckle, middle, tip) for a held station bar or rope.
const STATION_CURL_DEGREES := [15.0, 20.0, 15.0]
## Fingers hooked over a ledge lip, with the thumb tucked alongside.
const LEDGE_CURL_DEGREES := [28.0, 42.0, 30.0]
const LEDGE_THUMB_DEGREES := [12.0, 18.0]


static func _grips(target: ShSupportTarget, ledge: bool) -> bool:
	if target == null:
		return false
	return target.source == ShSupportTarget.Source.STATION \
		or (ledge and target.source == ShSupportTarget.Source.TRAVERSAL)


static func prepare(skeleton: Skeleton3D, receiver: ShPoseReceiver, rig: ShPoseRigProfile, ledge := false) -> void:
	if receiver == null or rig == null:
		return
	var world_to_skeleton := skeleton.global_transform.affine_inverse()
	for slot: StringName in HANDS:
		var target := receiver.slot_effective_target(slot)
		var weight := receiver.slot_weight(slot)
		if not _grips(target, ledge) or weight <= 0.0001:
			continue
		var chain := rig.left_arm_bones if slot == ShSupportTarget.SLOT_LEFT_HAND else rig.right_arm_bones
		if chain.size() < 3:
			continue
		var lower := skeleton.find_bone(String(chain[1]))
		var tip := skeleton.find_bone(String(chain[2]))
		if lower < 0 or tip < 0:
			continue
		var lower_pose := skeleton.get_bone_global_pose(lower)
		var tip_pose := skeleton.get_bone_global_pose(tip)
		var axis := (tip_pose.origin - lower_pose.origin).normalized()
		if axis.is_zero_approx():
			continue
		var palm := tip_pose * rig.contact_offset_for_slot(slot)
		var desired := world_to_skeleton * receiver.slot_world_transform(slot)
		var from := palm.basis.y.slide(axis).normalized()
		var to := desired.basis.y.slide(axis).normalized()
		if from.is_zero_approx() or to.is_zero_approx():
			continue
		var roll := clampf(from.signed_angle_to(to, axis), -MAX_FOREARM_ROLL, MAX_FOREARM_ROLL) * weight
		# Roll around the forearm without moving the wrist joint.
		var parent := skeleton.get_bone_parent(lower)
		var parent_basis := skeleton.get_bone_global_pose(parent).basis if parent >= 0 else Basis.IDENTITY
		var local_roll := parent_basis.inverse() * Basis(axis, roll) * parent_basis
		skeleton.set_bone_pose_rotation(lower,
			(local_roll.get_rotation_quaternion() * skeleton.get_bone_pose_rotation(lower)).normalized())


static func curl(skeleton: Skeleton3D, receiver: ShPoseReceiver, light_guide: bool, ledge := false) -> void:
	if receiver == null:
		return
	for slot: StringName in HANDS:
		var target := receiver.slot_effective_target(slot)
		var weight := receiver.slot_weight(slot)
		if not _grips(target, ledge) or weight <= 0.0001:
			continue
		var on_ledge := ledge or target.source == ShSupportTarget.Source.TRAVERSAL
		var side := "l" if slot == ShSupportTarget.SLOT_LEFT_HAND else "r"
		var grip_strength := 0.25 if light_guide else 1.0
		for digit: String in DIGITS:
			for joint in 3:
				var bone := skeleton.find_bone("hand_%s_%s_%02d" % [side, digit, joint + 1])
				if bone < 0:
					continue
				var degrees: float = (LEDGE_CURL_DEGREES if on_ledge else STATION_CURL_DEGREES)[joint]
				var angle := deg_to_rad(degrees) * weight * grip_strength
				var rotation := skeleton.get_bone_pose_rotation(bone) * Quaternion(Vector3.RIGHT, angle)
				skeleton.set_bone_pose_rotation(bone, rotation.normalized())
		if on_ledge:
			for joint in 2:
				var thumb := skeleton.find_bone("hand_%s_thumb_%02d" % [side, joint + 1])
				if thumb >= 0:
					var bend := Quaternion(Vector3.RIGHT, deg_to_rad(LEDGE_THUMB_DEGREES[joint]) * weight)
					skeleton.set_bone_pose_rotation(thumb, (skeleton.get_bone_pose_rotation(thumb) * bend).normalized())
