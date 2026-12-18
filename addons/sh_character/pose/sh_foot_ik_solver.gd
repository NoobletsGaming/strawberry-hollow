class_name ShFootIKSolver
extends RefCounted

## Analytical 2-bone foot IK and sole orientation solver in skeleton space.
## Free legs remain completely untouched.

const MAX_ANKLE_TILT_RADIANS := deg_to_rad(42.0)


static func solve_feet(
	skeleton: Skeleton3D,
	rig_profile: ShPoseRigProfile,
	receiver: ShPoseReceiver,
	skeleton_world_inv: Transform3D
) -> void:
	if skeleton == null or rig_profile == null or receiver == null:
		return
	_solve_foot_slot(skeleton, rig_profile, receiver, skeleton_world_inv, ShSupportTarget.SLOT_LEFT_FOOT, rig_profile.left_leg_bones)
	_solve_foot_slot(skeleton, rig_profile, receiver, skeleton_world_inv, ShSupportTarget.SLOT_RIGHT_FOOT, rig_profile.right_leg_bones)


static func _solve_foot_slot(
	skeleton: Skeleton3D,
	rig_profile: ShPoseRigProfile,
	receiver: ShPoseReceiver,
	skeleton_world_inv: Transform3D,
	slot_name: StringName,
	chain: Array[StringName]
) -> void:
	if chain.size() < 3 or not receiver.has_active_or_releasing_pose(slot_name):
		return
	var weight := receiver.slot_weight(slot_name)
	if weight <= 0.0001:
		return

	var upper_idx := skeleton.find_bone(String(chain[0]))
	var lower_idx := skeleton.find_bone(String(chain[1]))
	var tip_idx := skeleton.find_bone(String(chain[2]))
	if upper_idx < 0 or lower_idx < 0 or tip_idx < 0:
		return

	var upper_pose := skeleton.get_bone_global_pose(upper_idx)
	var lower_pose := skeleton.get_bone_global_pose(lower_idx)
	var tip_pose := skeleton.get_bone_global_pose(tip_idx)
	var sole_offset := rig_profile.contact_offset_for_slot(slot_name)

	var target_world := receiver.slot_world_transform(slot_name)
	var target_skel := skeleton_world_inv * target_world
	var active_target := receiver.slot_target(slot_name)
	var intent_target := receiver.slot_effective_target(slot_name)

	# Align sole normal (+Y of tip_pose * sole_offset) to support surface normal (+Y of target_skel).
	var desired_foot_basis := desired_basis(tip_pose, sole_offset, target_skel)

	# Soft-brace targets yield smoothly when beyond reach instead of snapping.
	var effective_weight := weight
	var max_protraction := rig_profile.max_leg_protraction
	if intent_target != null and intent_target.intent == ShSupportTarget.Intent.SOFT_BRACE:
		max_protraction = 0.0
		var l1 := upper_pose.origin.distance_to(lower_pose.origin)
		var l2 := lower_pose.origin.distance_to(tip_pose.origin)
		var raw_ankle := target_skel.origin - desired_foot_basis * sole_offset.origin
		var over := upper_pose.origin.distance_to(raw_ankle) - (l1 + l2)
		if over > 0.0:
			effective_weight *= clampf(1.0 - over / 0.12, 0.0, 1.0)
			if effective_weight <= 0.0001:
				return

	var blended_foot_basis := tip_pose.basis.slerp(desired_foot_basis, effective_weight).orthonormalized()
	var anim_sole_pos := tip_pose * sole_offset.origin
	var blended_sole_pos := anim_sole_pos.lerp(target_skel.origin, effective_weight)
	var target_ankle_pos := blended_sole_pos - blended_foot_basis * sole_offset.origin

	var pole_dir := rig_profile.knee_pole_hint
	if active_target != null and active_target.pole_hint_local.length_squared() > 1e-6:
		var support := active_target.get_support()
		if support != null:
			var pole_world := (support.global_transform.basis * active_target.pole_hint_local).normalized()
			pole_dir = (skeleton_world_inv.basis * pole_world).normalized()

	var solved := ShTwoBoneIK.solve_chain(
		upper_pose,
		lower_pose,
		tip_pose,
		target_ankle_pos,
		pole_dir,
		max_protraction * effective_weight
	)
	ShTwoBoneIK.apply_chain_to_skeleton(
		skeleton,
		upper_idx,
		lower_idx,
		tip_idx,
		solved,
		blended_foot_basis,
		true
	)


static func desired_basis(tip_pose: Transform3D, sole_offset: Transform3D, target_skel: Transform3D) -> Basis:
	var target_normal := target_skel.basis.y.normalized()
	if target_normal.length_squared() < 1e-6:
		target_normal = Vector3.UP
	var current_sole_normal := (tip_pose.basis * sole_offset.basis).orthonormalized().y.normalized()
	var tilt_q := _clamped_quaternion_from_to(current_sole_normal, target_normal, MAX_ANKLE_TILT_RADIANS)
	return (Basis(tilt_q) * tip_pose.basis).orthonormalized()


static func _clamped_quaternion_from_to(from_dir: Vector3, to_dir: Vector3, max_angle: float) -> Quaternion:
	var q := ShTwoBoneIK.quaternion_from_to(from_dir, to_dir)
	var angle := q.get_angle()
	if angle <= max_angle or angle < 1e-6:
		return q
	return Quaternion(q.get_axis(), max_angle)
