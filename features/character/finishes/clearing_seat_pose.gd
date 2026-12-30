extends RefCounted
## Optional clearing poses layered over the authored seated clips. Targets are
## in skeleton space. The seated thigh offset can be adjusted for the close-up.

## Call after the GroundSit clip and its pelvis placement. The feet tuck near
## the hips while the knee pole points up and forward toward the chest.
static func chibi_legs(rig: Skeleton3D, floor_y: float, weight: float, thigh_scale := 1.38) -> void:
	if rig == null or weight <= 0.0:
		return
	var pelvis := rig.find_bone("pelvis")
	if pelvis < 0:
		return
	# Seat the weight on the back of the shorts while leaving room for the
	# knees to fold in front of the hoodie.
	var lift := rig.global_basis.inverse() * (Vector3.UP * 0.018 * weight)
	var parent := rig.get_bone_parent(pelvis)
	if parent >= 0:
		lift = rig.get_bone_global_pose(parent).basis.inverse() * lift
	rig.set_bone_pose_position(pelvis, rig.get_bone_pose_position(pelvis) + lift)
	var hip_center := rig.get_bone_global_pose(pelvis).origin
	var floor_local := rig.global_transform.affine_inverse() * Vector3(rig.global_position.x, floor_y, rig.global_position.z)
	for side in ["_l", "_r"]:
		var thigh := rig.find_bone("thigh" + side)
		var calf := rig.find_bone("calf" + side)
		var foot := rig.find_bone("foot" + side)
		if mini(thigh, mini(calf, foot)) < 0:
			continue
		# A modest seated thigh extension makes the knees readable above the
		# hoodie in the close shot. The rig and wardrobe remain unchanged.
		var rest_calf := rig.get_bone_rest(calf).origin
		var calf_pos := rig.get_bone_pose_position(calf)
		var target_calf := rest_calf * clampf(thigh_scale, 1.0, 1.42)
		rig.set_bone_pose_position(calf, calf_pos.lerp(target_calf, clampf(weight, 0.0, 1.0)))
		var rest_foot := rig.get_bone_rest(foot).origin
		var foot_pos := rig.get_bone_pose_position(foot)
		var target_foot := rest_foot * lerpf(1.0, clampf(thigh_scale, 1.0, 1.42), .28)
		rig.set_bone_pose_position(foot, foot_pos.lerp(target_foot, clampf(weight, 0.0, 1.0)))
		var upper := rig.get_bone_global_pose(thigh)
		var lower := rig.get_bone_global_pose(calf)
		var tip := rig.get_bone_global_pose(foot)
		var length := upper.origin.distance_to(lower.origin) + lower.origin.distance_to(tip.origin)
		var target := upper.origin + Vector3(0.0, 0.0, length * 0.40)
		# Keep the knees just outside the torso silhouette in the two-shot.
		var side_sign := signf(upper.origin.x - hip_center.x)
		target.x = lerpf(target.x, hip_center.x, 0.08)
		# In the rest pose the ankle sits this far above the flat sole.
		target.y = floor_local.y + rig.get_bone_global_rest(foot).origin.y - 0.006 * weight
		var sole_basis := Basis(Vector3.UP, side_sign * 0.035) * rig.get_bone_global_rest(foot).basis.orthonormalized()
		_chain(rig, thigh, calf, foot, target, Vector3(side_sign * 0.10, 1.0, 0.48), weight,
			sole_basis)
	# A slight forward bend brings the shoulders within reach of the knees.
	_turn(rig, "spine_01", Vector3.RIGHT, 0.25 * weight)
	_turn(rig, "spine_02", Vector3.RIGHT, 0.09 * weight)

## Call after the leg pose. Keep the acting hand free while it is at the cheek.
static func chibi_hands(rig: Skeleton3D, left_weight: float, right_weight: float) -> void:
	if rig == null:
		return
	var pelvis := rig.find_bone("pelvis")
	if pelvis < 0:
		return
	var hip := rig.get_bone_global_pose(pelvis).origin
	for side in ["_l", "_r"]:
		var weight := left_weight if side == "_l" else right_weight
		if weight <= 0.0:
			continue
		var upper := rig.find_bone("upperarm" + side)
		var lower := rig.find_bone("lowerarm" + side)
		var hand := rig.find_bone("hand" + side)
		var knee := rig.find_bone("calf" + side)
		if mini(mini(upper, lower), mini(hand, knee)) < 0:
			continue
		var knee_pos := rig.get_bone_global_pose(knee).origin
		var shoulder := rig.get_bone_global_pose(upper).origin
		var outward := signf(shoulder.x - hip.x)
		var target := knee_pos + Vector3(outward * 0.045, 0.014, 0.018)
		_chain(rig, upper, lower, hand, target, Vector3(outward * 0.6, -1.0, -0.5), weight)
		_point_fingers(rig, hand, side, Vector3(-outward, -0.28, 0.15), weight)
		_curl_fingers(rig, side, 0.65 * weight)

## Optional folded hands for a quiet beat with both hands free of props.
static func chibi_clasp(rig: Skeleton3D, weight: float) -> void:
	if rig == null or weight <= 0.0:
		return
	var left_knee := rig.find_bone("calf_l")
	var right_knee := rig.find_bone("calf_r")
	if left_knee < 0 or right_knee < 0:
		return
	var center := (rig.get_bone_global_pose(left_knee).origin + rig.get_bone_global_pose(right_knee).origin) * 0.5
	for side in ["_l", "_r"]:
		var upper := rig.find_bone("upperarm" + side)
		var lower := rig.find_bone("lowerarm" + side)
		var hand := rig.find_bone("hand" + side)
		if mini(upper, mini(lower, hand)) < 0:
			continue
		var sign_side := signf(rig.get_bone_global_pose(upper).origin.x - center.x)
		var target := center + Vector3(sign_side * 0.035, -0.035, 0.055)
		_chain(rig, upper, lower, hand, target, Vector3(sign_side * 0.7, -1.0, -0.3), weight)
		_point_fingers(rig, hand, side, Vector3(-sign_side, -0.3, 0.1), weight)

## A brief touch to the outside edge of a goggle frame. Use only when this
## hand is free, and blend the knee contact out for the same side.
static func chibi_goggle_touch(rig: Skeleton3D, side: String, weight: float) -> void:
	if rig == null or weight <= 0.0 or side not in ["_l", "_r"]:
		return
	var head := rig.find_bone("head")
	var upper := rig.find_bone("upperarm" + side)
	var lower := rig.find_bone("lowerarm" + side)
	var hand := rig.find_bone("hand" + side)
	if mini(mini(head, upper), mini(lower, hand)) < 0:
		return
	var head_pos := rig.get_bone_global_pose(head).origin
	var sign_side := signf(rig.get_bone_global_pose(upper).origin.x - head_pos.x)
	var target := head_pos + Vector3(sign_side * 0.075, 0.10, 0.115)
	_chain(rig, upper, lower, hand, target, Vector3(sign_side * 0.9, -0.45, -0.35), weight)
	_point_fingers(rig, hand, side, Vector3(-sign_side * 0.55, 0.40, 0.15), weight)

## Pip's hands can meet over her lap once the dipper is out of the way.
static func pip_clasp(rig: Skeleton3D, weight: float) -> void:
	if rig == null or weight <= 0.0:
		return
	var pelvis := rig.find_bone("pelvis")
	if pelvis < 0:
		return
	var center := rig.get_bone_global_pose(pelvis).origin
	for side in ["_l", "_r"]:
		var upper := rig.find_bone("upperarm" + side)
		var lower := rig.find_bone("lowerarm" + side)
		var hand := rig.find_bone("hand" + side)
		if mini(upper, mini(lower, hand)) < 0:
			continue
		var shoulder := rig.get_bone_global_pose(upper).origin
		var elbow := rig.get_bone_global_pose(lower).origin
		var wrist := rig.get_bone_global_pose(hand).origin
		var length := shoulder.distance_to(elbow) + elbow.distance_to(wrist)
		var sign_side := signf(shoulder.x - center.x)
		var near_hand: bool = side == "_r"
		# The front petal tier projects about three fifths of an arm length
		# beyond the pelvis. Place the wrists above it, with the fingers
		# falling toward one another across the lap.
		var target := center + Vector3(sign_side * length * 0.07,
			length * (0.54 if near_hand else 0.46), length * 0.64)
		_chain(rig, upper, lower, hand, target, Vector3(sign_side * 0.8, -0.8, -0.4), weight)
		_point_fingers(rig, hand, side, Vector3(-sign_side * .78, -.68, .10), weight)
		_curl_fingers(rig, side, 0.74 * weight)

static func _point_fingers(rig: Skeleton3D, hand: int, side: String, direction: Vector3, weight: float) -> void:
	var middle := rig.find_bone("hand" + side + "_middle_01")
	if middle < 0 or direction.is_zero_approx():
		return
	var pose := rig.get_bone_global_pose(hand)
	var current := rig.get_bone_global_pose(middle).origin - pose.origin
	var turn := ShTwoBoneIK.quaternion_from_to(current, direction)
	var parent := rig.get_bone_parent(hand)
	var parent_pose := rig.get_bone_global_pose(parent) if parent >= 0 else Transform3D.IDENTITY
	var local_basis := parent_pose.basis.orthonormalized().inverse() * Basis(turn) * pose.basis.orthonormalized()
	var old := rig.get_bone_pose_rotation(hand)
	rig.set_bone_pose_rotation(hand, old.slerp(local_basis.get_rotation_quaternion(), clampf(weight, 0.0, 1.0)))

static func _curl_fingers(rig: Skeleton3D, side: String, weight: float) -> void:
	var index := rig.find_bone("hand" + side + "_index_01")
	var pinky := rig.find_bone("hand" + side + "_pinky_01")
	var middle := rig.find_bone("hand" + side + "_middle_01")
	var middle_next := rig.find_bone("hand" + side + "_middle_02")
	var thumb := rig.find_bone("hand" + side + "_thumb_01")
	if mini(mini(index, pinky), mini(middle, mini(middle_next, thumb))) < 0:
		return
	var spread := rig.get_bone_global_rest(pinky).origin - rig.get_bone_global_rest(index).origin
	var forward := rig.get_bone_global_rest(middle_next).origin - rig.get_bone_global_rest(middle).origin
	var palm := spread.cross(forward).normalized()
	if palm.dot(rig.get_bone_global_rest(thumb).origin - rig.get_bone_global_rest(middle).origin) < 0.0:
		palm = -palm
	for digit in ["index", "middle", "ring", "pinky"]:
		for segment in range(1, 4):
			var name := "hand%s_%s_%02d" % [side, digit, segment]
			var bone := rig.find_bone(name)
			var prev := rig.find_bone("hand%s_%s_%02d" % [side, digit, maxi(1, segment - 1)])
			var next := rig.find_bone("hand%s_%s_%02d" % [side, digit, segment + 1])
			if bone < 0 or prev < 0:
				continue
			var direction := rig.get_bone_global_rest(next).origin - rig.get_bone_global_rest(bone).origin if next >= 0 \
				else rig.get_bone_global_rest(bone).origin - rig.get_bone_global_rest(prev).origin
			var axis := direction.cross(palm).normalized()
			if axis.is_zero_approx():
				continue
			var rest := rig.get_bone_global_rest(bone).basis.orthonormalized()
			var local_axis := (rest.inverse() * axis).normalized()
			var angle: float = [0.30, 0.38, 0.22][segment - 1] * weight
			rig.set_bone_pose_rotation(bone, rig.get_bone_pose_rotation(bone) * Quaternion(local_axis, angle))

## Pip's legs fold under the petal skirt. Call after resetting her skeleton,
## replacing the existing seated leg turns. Keep her petal and wing acting.
static func pip_kneel(rig: Skeleton3D, weight: float) -> void:
	if rig == null or weight <= 0.0:
		return
	for side in ["_l", "_r"]:
		# Pip's face is at local +Z. Knees go forward and shins fold back.
		_turn(rig, "leg" + side, Vector3.RIGHT, -1.02 * weight)
		_turn(rig, "calf" + side, Vector3.RIGHT, 2.18 * weight)
		_turn(rig, "foot" + side, Vector3.RIGHT, 0.22 * weight)

## Approximate the bottom of the knee or toe in world space. The caller can
## shift the fairy root to bring this point to the ground after posing.
static func pip_floor_y(rig: Skeleton3D) -> float:
	if rig == null:
		return 0.0
	var lowest := INF
	for side in ["_l", "_r"]:
		var knee := rig.find_bone("calf" + side)
		var ankle := rig.find_bone("foot" + side)
		var toe := rig.find_bone("ball" + side)
		if mini(knee, mini(ankle, toe)) < 0:
			continue
		var knee_pos := rig.global_transform * rig.get_bone_global_pose(knee).origin
		var ankle_pos := rig.global_transform * rig.get_bone_global_pose(ankle).origin
		var toe_pos := rig.global_transform * rig.get_bone_global_pose(toe).origin
		var knee_radius := knee_pos.distance_to(ankle_pos) * 0.16
		lowest = minf(lowest, minf(knee_pos.y - knee_radius, toe_pos.y - knee_radius * 0.4))
	return lowest if is_finite(lowest) else rig.global_position.y

static func _turn(rig: Skeleton3D, name: String, axis: Vector3, angle: float) -> void:
	var bone := rig.find_bone(name)
	if bone < 0:
		return
	var rest := rig.get_bone_global_rest(bone).basis.orthonormalized().get_rotation_quaternion()
	rig.set_bone_pose_rotation(bone, rig.get_bone_pose_rotation(bone) * Quaternion((rest.inverse() * axis).normalized(), angle))

static func _chain(rig: Skeleton3D, upper: int, lower: int, tip: int, target: Vector3,
		pole: Vector3, weight: float, tip_basis: Basis = Basis.IDENTITY) -> void:
	var old_upper := rig.get_bone_pose_rotation(upper)
	var old_lower := rig.get_bone_pose_rotation(lower)
	var old_tip := rig.get_bone_pose_rotation(tip)
	var solved := ShTwoBoneIK.solve_chain(rig.get_bone_global_pose(upper), rig.get_bone_global_pose(lower),
		rig.get_bone_global_pose(tip), target, pole)
	ShTwoBoneIK.apply_chain_to_skeleton(rig, upper, lower, tip, solved, tip_basis, tip_basis != Basis.IDENTITY)
	var amount := clampf(weight, 0.0, 1.0)
	rig.set_bone_pose_rotation(upper, old_upper.slerp(rig.get_bone_pose_rotation(upper), amount))
	rig.set_bone_pose_rotation(lower, old_lower.slerp(rig.get_bone_pose_rotation(lower), amount))
	rig.set_bone_pose_rotation(tip, old_tip.slerp(rig.get_bone_pose_rotation(tip), amount))
