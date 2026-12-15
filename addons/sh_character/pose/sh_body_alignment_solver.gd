class_name ShBodyAlignmentSolver
extends RefCounted

## Computes bounded pelvis translation in skeleton space for active LOCKED targets.
## SOFT_BRACE targets never pull the pelvis.


static func compute_pelvis_offset(
	skeleton: Skeleton3D,
	rig_profile: ShPoseRigProfile,
	receiver: ShPoseReceiver,
	skeleton_world_inv: Transform3D
) -> Vector3:
	if skeleton == null or rig_profile == null or receiver == null:
		return Vector3.ZERO

	var drop_needed := 0.0
	var lift_needed := 0.0
	var horizontal_pull := Vector2.ZERO
	var horizontal_count := 0

	for slot_name in [ShSupportTarget.SLOT_LEFT_FOOT, ShSupportTarget.SLOT_RIGHT_FOOT]:
		if not receiver.has_active_or_releasing_pose(slot_name):
			continue
		var weight := receiver.slot_weight(slot_name)
		if weight <= 0.0001:
			continue
		var active_target := receiver.slot_target(slot_name)
		if active_target != null and active_target.intent == ShSupportTarget.Intent.SOFT_BRACE:
			continue

		var chain := rig_profile.left_leg_bones if slot_name == ShSupportTarget.SLOT_LEFT_FOOT else rig_profile.right_leg_bones
		if chain.size() < 3:
			continue
		var upper_idx := skeleton.find_bone(String(chain[0]))
		var lower_idx := skeleton.find_bone(String(chain[1]))
		var tip_idx := skeleton.find_bone(String(chain[2]))
		if upper_idx < 0 or lower_idx < 0 or tip_idx < 0:
			continue

		var upper_pose := skeleton.get_bone_global_pose(upper_idx)
		var lower_pose := skeleton.get_bone_global_pose(lower_idx)
		var tip_pose := skeleton.get_bone_global_pose(tip_idx)
		var sole_offset := rig_profile.contact_offset_for_slot(slot_name)

		var target_world := receiver.slot_world_transform(slot_name)
		var target_skel := skeleton_world_inv * target_world
		var anim_sole_origin := tip_pose * sole_offset.origin
		var delta_y := (target_skel.origin.y - anim_sole_origin.y) * weight
		if delta_y < 0.0:
			drop_needed = minf(drop_needed, delta_y)
		elif delta_y > 0.0:
			lift_needed = maxf(lift_needed, delta_y)

		# Check total reach from hip to desired ankle position.
		var l1 := upper_pose.origin.distance_to(lower_pose.origin)
		var l2 := lower_pose.origin.distance_to(tip_pose.origin)
		var max_reach := (l1 + l2) * 0.985
		var desired_ankle := target_skel.origin - tip_pose.basis * sole_offset.origin
		var to_ankle := desired_ankle - upper_pose.origin
		var dist := to_ankle.length()
		if dist > max_reach and dist > 1e-5:
			var pull := (to_ankle / dist) * (dist - max_reach) * weight
			if pull.y < 0.0:
				drop_needed = minf(drop_needed, pull.y)
			horizontal_pull += Vector2(pull.x, pull.z)
			horizontal_count += 1

	# LOCKED hands contribute bounded upward lift and horizontal reach; SOFT_BRACE never pulls pelvis.
	for hand_slot in [ShSupportTarget.SLOT_LEFT_HAND, ShSupportTarget.SLOT_RIGHT_HAND]:
		if not receiver.has_active_or_releasing_pose(hand_slot):
			continue
		var weight := receiver.slot_weight(hand_slot)
		if weight <= 0.0001:
			continue
		var active_target := receiver.slot_target(hand_slot)
		if active_target != null and active_target.intent == ShSupportTarget.Intent.SOFT_BRACE:
			continue

		var chain := rig_profile.left_arm_bones if hand_slot == ShSupportTarget.SLOT_LEFT_HAND else rig_profile.right_arm_bones
		if chain.size() < 3:
			continue
		var upper_idx := skeleton.find_bone(String(chain[0]))
		var lower_idx := skeleton.find_bone(String(chain[1]))
		var tip_idx := skeleton.find_bone(String(chain[2]))
		if upper_idx < 0 or lower_idx < 0 or tip_idx < 0:
			continue

		var upper_pose := skeleton.get_bone_global_pose(upper_idx)
		var lower_pose := skeleton.get_bone_global_pose(lower_idx)
		var tip_pose := skeleton.get_bone_global_pose(tip_idx)
		var palm_offset := rig_profile.contact_offset_for_slot(hand_slot)

		var target_world := receiver.slot_world_transform(hand_slot)
		var target_skel := skeleton_world_inv * target_world
		var l1 := upper_pose.origin.distance_to(lower_pose.origin)
		var l2 := lower_pose.origin.distance_to(tip_pose.origin)
		var max_reach := (l1 + l2) * 0.985
		var desired_wrist := target_skel.origin - tip_pose.basis * palm_offset.origin
		var to_wrist := desired_wrist - upper_pose.origin
		var dist := to_wrist.length()
		if dist > max_reach and dist > 1e-5:
			var pull := (to_wrist / dist) * (dist - max_reach) * weight
			if pull.y > 0.0:
				lift_needed = maxf(lift_needed, pull.y)
			horizontal_pull += Vector2(pull.x, pull.z)
			horizontal_count += 1

	# When both feet and hands are LOCKED, feet govern downward drop and hands govern upward/horizontal reach.
	var offset_y := drop_needed if drop_needed < 0.0 else lift_needed
	offset_y = clampf(offset_y, -rig_profile.max_pelvis_drop, rig_profile.max_pelvis_lift)

	var horiz := horizontal_pull / float(max(horizontal_count, 1))
	if horiz.length() > rig_profile.max_pelvis_horizontal_shift:
		horiz = horiz.normalized() * rig_profile.max_pelvis_horizontal_shift

	return Vector3(horiz.x, offset_y, horiz.y)
