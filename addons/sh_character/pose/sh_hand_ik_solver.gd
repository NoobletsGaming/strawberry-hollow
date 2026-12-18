class_name ShHandIKSolver
extends RefCounted

## Analytical 2-bone hand IK and clamped 3D palm orientation solver in skeleton space.
## Free hands remain completely untouched.

const MAX_WRIST_ROTATION_RADIANS := deg_to_rad(75.0)
const SOFT_BRACE_FADE_MARGIN := 0.14


static func solve_hands(
	skeleton: Skeleton3D,
	rig_profile: ShPoseRigProfile,
	receiver: ShPoseReceiver,
	skeleton_world_inv: Transform3D
) -> void:
	if skeleton == null or rig_profile == null or receiver == null:
		return
	_solve_hand_slot(
		skeleton, rig_profile, receiver, skeleton_world_inv,
		ShSupportTarget.SLOT_LEFT_HAND, rig_profile.left_arm_bones, 1.0
	)
	_solve_hand_slot(
		skeleton, rig_profile, receiver, skeleton_world_inv,
		ShSupportTarget.SLOT_RIGHT_HAND, rig_profile.right_arm_bones, -1.0
	)


static func _solve_hand_slot(
	skeleton: Skeleton3D,
	rig_profile: ShPoseRigProfile,
	receiver: ShPoseReceiver,
	skeleton_world_inv: Transform3D,
	slot_name: StringName,
	chain: Array[StringName],
	side_sign: float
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
	var palm_offset := rig_profile.contact_offset_for_slot(slot_name)

	var target_world := receiver.slot_world_transform(slot_name)
	var target_skel := skeleton_world_inv * target_world
	var active_target := receiver.slot_target(slot_name)
	var intent_target := receiver.slot_effective_target(slot_name)

	var desired_hand_basis := desired_basis(tip_pose, target_skel, palm_offset)

	var effective_weight := weight
	var max_protraction := rig_profile.max_arm_protraction
	if intent_target != null and intent_target.intent == ShSupportTarget.Intent.SOFT_BRACE:
		max_protraction = 0.0
		var l1 := upper_pose.origin.distance_to(lower_pose.origin)
		var l2 := lower_pose.origin.distance_to(tip_pose.origin)
		var raw_wrist := target_skel.origin - desired_hand_basis * palm_offset.origin
		var over := upper_pose.origin.distance_to(raw_wrist) - (l1 + l2)
		if over > 0.0:
			effective_weight *= clampf(1.0 - over / SOFT_BRACE_FADE_MARGIN, 0.0, 1.0)
			if effective_weight <= 0.0001:
				return

	var blended_hand_basis := tip_pose.basis.slerp(desired_hand_basis, effective_weight).orthonormalized()
	var anim_palm_pos := tip_pose * palm_offset.origin
	var blended_palm_pos := anim_palm_pos.lerp(target_skel.origin, effective_weight)
	var target_wrist_pos := blended_palm_pos - blended_hand_basis * palm_offset.origin

	# Bias default elbow pole slightly outward by side so elbows clear the ribcage.
	var pole_dir := (rig_profile.elbow_pole_hint + Vector3(side_sign * 0.45, -0.25, 0.0)).normalized()
	if active_target != null and active_target.pole_hint_local.length_squared() > 1e-6:
		var support := active_target.get_support()
		if support != null:
			var pole_world := (support.global_transform.basis * active_target.pole_hint_local).normalized()
			pole_dir = (skeleton_world_inv.basis * pole_world).normalized()

	var solved := ShTwoBoneIK.solve_chain(
		upper_pose,
		lower_pose,
		tip_pose,
		target_wrist_pos,
		pole_dir,
		max_protraction * effective_weight
	)
	ShTwoBoneIK.apply_chain_to_skeleton(
		skeleton,
		upper_idx,
		lower_idx,
		tip_idx,
		solved,
		blended_hand_basis,
		true
	)


## Return the bounded wrist basis used to locate the hand's target position.
static func desired_basis(tip_pose: Transform3D, target_skel: Transform3D, palm_offset: Transform3D) -> Basis:
	var anim_palm_basis := (tip_pose.basis * palm_offset.basis).orthonormalized()
	var target_basis := target_skel.basis.orthonormalized()
	var delta_q := (target_basis * anim_palm_basis.inverse()).orthonormalized().get_rotation_quaternion()
	var clamped_q := _clamp_quaternion_angle(delta_q, MAX_WRIST_ROTATION_RADIANS)
	return (Basis(clamped_q) * tip_pose.basis).orthonormalized()


static func _clamp_quaternion_angle(q: Quaternion, max_angle: float) -> Quaternion:
	var norm_q := q.normalized()
	if norm_q.w < 0.0:
		norm_q = -norm_q
	var angle := norm_q.get_angle()
	if angle <= max_angle or angle < 1e-6:
		return norm_q
	return Quaternion(norm_q.get_axis(), max_angle)
