extends RefCounted
## Visual body placement for Chibi's fixed hand anchors.

const REACH_MARGIN := 0.004
const HANDS := [ShSupportTarget.SLOT_LEFT_HAND, ShSupportTarget.SLOT_RIGHT_HAND]


static func correct_pelvis(
	skeleton: Skeleton3D, receiver: ShPoseReceiver, rig: ShPoseRigProfile, base: Vector3,
	kind: StringName, progress: float, from_hang: bool
) -> Vector3:
	if skeleton == null or receiver == null or rig == null:
		return base
	var constraints: Array[Dictionary] = []
	var world_to_skeleton := skeleton.global_transform.affine_inverse()
	for hand: StringName in HANDS:
		var target := receiver.slot_effective_target(hand)
		var weight := receiver.slot_weight(hand)
		# Ledge hangs and climb-outs come from general traversal or a climb-wall station.
		var ledge := kind == &"ledge_hang" or kind == &"mantle"
		var source := ShSupportTarget.Source.STATION if kind == &"sloth" else ShSupportTarget.Source.TRAVERSAL
		if target == null or weight <= 0.0001 or (target.source != source \
				and not (ledge and target.source == ShSupportTarget.Source.STATION)):
			continue
		var chain := rig.left_arm_bones if hand == ShSupportTarget.SLOT_LEFT_HAND else rig.right_arm_bones
		if chain.size() < 3:
			continue
		var upper_idx := skeleton.find_bone(String(chain[0]))
		var lower_idx := skeleton.find_bone(String(chain[1]))
		var tip_idx := skeleton.find_bone(String(chain[2]))
		if upper_idx < 0 or lower_idx < 0 or tip_idx < 0:
			continue
		var upper := skeleton.get_bone_global_pose(upper_idx)
		var lower := skeleton.get_bone_global_pose(lower_idx)
		var tip := skeleton.get_bone_global_pose(tip_idx)
		var reach := upper.origin.distance_to(lower.origin) + lower.origin.distance_to(tip.origin)
		if reach < 0.001:
			continue
		var palm := rig.contact_offset_for_slot(hand)
		var contact := world_to_skeleton * receiver.slot_world_transform(hand)
		var hand_basis := ShHandIKSolver.desired_basis(tip, contact, palm)
		var wrist := contact.origin - hand_basis * palm.origin
		constraints.append({"shoulder": upper.origin, "wrist": wrist,
			"reach": maxf(0.0, reach - REACH_MARGIN), "weight": weight})
	if constraints.is_empty():
		return base

	# During a climb, retain the hanging body's placement through the initial pull.
	var hang_weight := 1.0 if kind == &"ledge_hang" else 0.0
	if kind == &"mantle" and from_hang:
		hang_weight = 1.0 - smoothstep(0.0, 0.18, progress)
	var max_up := lerpf(0.14, 0.52, hang_weight)
	var max_horizontal := lerpf(0.18 if kind == &"mantle" else 0.10, 0.025, hang_weight)
	var max_down := 0.085 if kind == &"vault_kong" else 0.015
	if kind == &"sloth":
		# During the catch, move the visual hips toward the real rope rather
		# than carrying the grip away from its support with the actor.
		max_up = 0.22
		max_down = 0.22
		max_horizontal = 0.22
	# Project toward the fixed wrists while keeping each candidate clear of the
	# obstacle. Reapply the bounds during iteration to favor upward motion on a hang.
	var correction := Vector3.ZERO
	for _iteration in 8:
		for constraint in constraints:
			var shoulder: Vector3 = constraint.shoulder
			var wrist: Vector3 = constraint.wrist
			var to_wrist := wrist - (shoulder + base + correction)
			var distance := to_wrist.length()
			var reach: float = constraint.reach
			if distance > reach and distance > 0.0001:
				correction += to_wrist * ((distance - reach) / distance)
			var horizontal := Vector2(correction.x, correction.z).limit_length(max_horizontal)
			correction = Vector3(horizontal.x, clampf(correction.y, -max_down * (1.0 - hang_weight), max_up), horizontal.y)
			if kind == &"sloth":
				correction = correction.limit_length(0.22)
	if kind == &"mantle" and from_hang:
		# Keep the hips behind the wall while the knees clear its face.
		var away := smoothstep(0.02, 0.07, progress) * (1.0 - smoothstep(0.10, 0.18, progress))
		correction.z -= 0.025 * away
		for constraint in constraints:
			var shoulder: Vector3 = constraint.shoulder
			var wrist: Vector3 = constraint.wrist
			var relative := wrist - (shoulder + base + correction)
			var horizontal_squared := relative.x * relative.x + relative.z * relative.z
			var reach: float = constraint.reach
			if relative.y > 0.0 and horizontal_squared < reach * reach:
				correction.y += maxf(0.0, relative.y - sqrt(reach * reach - horizontal_squared))
	var weight := 0.0
	for constraint in constraints:
		weight = maxf(weight, float(constraint.weight))
	return base + correction * weight
