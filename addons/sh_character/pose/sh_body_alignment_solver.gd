class_name ShBodyAlignmentSolver
extends RefCounted

## Computes bounded pelvis translation in skeleton space for active LOCKED targets.
## SOFT_BRACE targets never pull the pelvis.

## Recovery is independent of a target's release duration. Limit the speed as
## well as easing the response so a new contact cannot jump across the body.
const PELVIS_RESPONSE_SECONDS := 0.045
const PELVIS_MAX_SPEED := 1.2
const PELVIS_ACQUIRE_SECONDS := 0.028
const PELVIS_ACQUIRE_MAX_SPEED := 1.45
const PELVIS_SETTLE_DISTANCE := 0.0001


static func advance_pelvis_offset(current: Vector3, desired: Vector3, delta: float) -> Vector3:
	if not current.is_finite() or not desired.is_finite():
		return Vector3.ZERO
	if not is_finite(delta) or delta <= 0.0:
		return current
	# Reach corrections need to respond quickly while a foot loads. Recovery
	# and changes of direction remain slower, even after the target disappears.
	var loading := desired.length_squared() > current.length_squared() and current.dot(desired) >= 0.0
	var seconds := PELVIS_ACQUIRE_SECONDS if loading else PELVIS_RESPONSE_SECONDS
	var speed := PELVIS_ACQUIRE_MAX_SPEED if loading else PELVIS_MAX_SPEED
	var eased := current.lerp(desired, 1.0 - exp(-delta / seconds))
	var result := current.move_toward(eased, speed * delta)
	return desired if result.distance_to(desired) <= PELVIS_SETTLE_DISTANCE else result


static func compute_pelvis_offset(
	skeleton: Skeleton3D,
	rig_profile: ShPoseRigProfile,
	receiver: ShPoseReceiver,
	skeleton_world_inv: Transform3D,
	foot_pull_cache: Dictionary = {},
	include_ground: bool = true
) -> Vector3:
	if skeleton == null or rig_profile == null or receiver == null:
		return Vector3.ZERO

	var drop_needed := 0.0
	var lift_needed := 0.0
	var horizontal_pull := Vector2.ZERO
	var horizontal_count := 0

	for slot_name in [ShSupportTarget.SLOT_LEFT_FOOT, ShSupportTarget.SLOT_RIGHT_FOOT]:
		if not receiver.has_active_or_releasing_pose(slot_name):
			foot_pull_cache.erase(slot_name)
			continue
		var weight := receiver.slot_weight(slot_name)
		if weight <= 0.0001:
			continue
		var active_target := receiver.slot_effective_target(slot_name)
		if not include_ground and active_target != null and active_target.source == ShSupportTarget.Source.GROUND:
			foot_pull_cache.erase(slot_name)
			continue
		if active_target != null and active_target.intent == ShSupportTarget.Intent.SOFT_BRACE:
			foot_pull_cache.erase(slot_name)
			continue
		# A released ground anchor is fixed in world space. Fade its last
		# correction instead of chasing it as the actor moves away.
		if receiver.slot_target(slot_name) == null and active_target != null \
				and active_target.source == ShSupportTarget.Source.GROUND:
			var cached: Dictionary = foot_pull_cache.get(slot_name, {})
			if int(cached.get("receiver_id", 0)) != receiver.get_instance_id() \
					or int(cached.get("token", 0)) != active_target.token:
				foot_pull_cache.erase(slot_name)
				continue
			var pull: Vector3 = cached.get("pull", Vector3.ZERO)
			var previous_weight := float(cached.get("weight", 1.0))
			pull *= clampf(weight / maxf(previous_weight, 0.0001), 0.0, 1.0)
			drop_needed = minf(drop_needed, pull.y)
			lift_needed = maxf(lift_needed, pull.y)
			if not pull.is_zero_approx():
				horizontal_pull += Vector2(pull.x, pull.z)
				horizontal_count += 1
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
		# Move the pelvis only when the leg cannot reach the tilted ankle.
		# Sole height alone can be absorbed by the knee's existing bend.
		var l1 := upper_pose.origin.distance_to(lower_pose.origin)
		var l2 := lower_pose.origin.distance_to(tip_pose.origin)
		var max_reach := (l1 + l2) * 0.985
		var foot_basis := ShFootIKSolver.desired_basis(tip_pose, sole_offset, target_skel)
		var blended_basis := tip_pose.basis.slerp(foot_basis, weight).orthonormalized()
		var blended_sole := (tip_pose * sole_offset.origin).lerp(target_skel.origin, weight)
		var desired_ankle := blended_sole - blended_basis * sole_offset.origin
		var to_ankle := desired_ankle - upper_pose.origin
		var distance := to_ankle.length()
		var foot_pull := Vector3.ZERO
		if distance > max_reach and distance > 1e-5:
			var pull := to_ankle / distance * (distance - max_reach)
			foot_pull = pull
			drop_needed = minf(drop_needed, pull.y)
			lift_needed = maxf(lift_needed, pull.y)
			horizontal_pull += Vector2(pull.x, pull.z)
			horizontal_count += 1
		if active_target != null and receiver.slot_target(slot_name) != null \
				and active_target.source == ShSupportTarget.Source.GROUND:
			foot_pull_cache[slot_name] = {
				"pull": foot_pull, "weight": weight,
				"receiver_id": receiver.get_instance_id(), "token": active_target.token,
			}
		else:
			foot_pull_cache.erase(slot_name)

	if drop_needed < 0.0 and lift_needed > 0.0:
		var compromise := (drop_needed + lift_needed) * 0.5
		drop_needed = minf(compromise, 0.0)
		lift_needed = maxf(compromise, 0.0)

	# LOCKED hands contribute bounded upward lift and horizontal reach; SOFT_BRACE never pulls pelvis.
	for hand_slot in [ShSupportTarget.SLOT_LEFT_HAND, ShSupportTarget.SLOT_RIGHT_HAND]:
		if not receiver.has_active_or_releasing_pose(hand_slot):
			continue
		var weight := receiver.slot_weight(hand_slot)
		if weight <= 0.0001:
			continue
		var active_target := receiver.slot_effective_target(hand_slot)
		if not include_ground and active_target != null and active_target.source == ShSupportTarget.Source.GROUND:
			continue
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
	# Opposing unreachable feet share the correction when their vertical
	# requirements conflict. A lone downward foot retains priority over hands.
	var offset_y := drop_needed if drop_needed < 0.0 else lift_needed
	offset_y = clampf(offset_y, -rig_profile.max_pelvis_drop, rig_profile.max_pelvis_lift)

	var horiz := horizontal_pull / float(max(horizontal_count, 1))
	if horiz.length() > rig_profile.max_pelvis_horizontal_shift:
		horiz = horiz.normalized() * rig_profile.max_pelvis_horizontal_shift

	return Vector3(horiz.x, offset_y, horiz.y)
