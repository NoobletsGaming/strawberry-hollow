extends RefCounted
## Hand contact for the rigid map frame returned by the bank's `_page()`.
## The page origin is its centre, +Y is the printed face and +Z is its near edge.

const POSE := preload("res://features/character/chibi_pose_preset.gd")

## Call after the body pose. `search` lifts the right hand onto the page to
## follow the drawing, while the left hand continues to support the edge.
static func apply(rig: Skeleton3D, page: Transform3D, weight: float, search: float = 0., house: float = 0.) -> void:
	if not is_instance_valid(rig) or weight <= 0.: return
	var amount := clampf(weight, 0., 1.)
	var trace := clampf(search, 0., 1.)
	var left_frame := ShTwoBoneIK.basis_from_forward_up(Vector3(.76, -.219, -.65), Vector3.UP)
	var right_frame := ShTwoBoneIK.basis_from_forward_up(Vector3(-.76, -.229, -.65), Vector3.UP)
	var trace_frame := ShTwoBoneIK.basis_from_forward_up(Vector3(-.60, -.12, -.80), Vector3.DOWN)
	var roll := smoothstep(0., .85, trace)
	var turn := Basis(right_frame.get_rotation_quaternion().slerp(trace_frame.get_rotation_quaternion(), roll))
	_hand(rig, page, "_l", Vector3(-.145, -.03, .101), left_frame, amount)
	# Curl three fingers alongside the edge while the index reaches the
	# time beside the house. Keep both drawings readable.
	var right_point := Vector3(.152, -.036, .111).lerp(Vector3(.037 - .052 * clampf(house, 0., 1.), .027, .162), trace)
	# Lift around the page edge during the turn to avoid cutting through it.
	right_point.y += .048 * sin(PI * trace)
	right_point.z += .094 * sin(PI * smoothstep(0.,.78,trace))
	_hand(rig, page, "_r", right_point, turn, amount)
	_fold_fingers(rig, "_r", lerpf(.22, 1., trace) * amount)

static func gather(rig: Skeleton3D, t: float) -> void:
	if not is_instance_valid(rig):
		return
	var hold := smoothstep(9.97, 10.60, t)
	var let_go := smoothstep(11.23, 11.94, t)
	var chest := rig.get_bone_global_pose(rig.find_bone("spine_02"))
	var frame := chest.basis * rig.get_bone_global_rest(rig.find_bone("spine_02")).basis.inverse()
	var space := rig.global_transform * Transform3D(frame.orthonormalized(), chest.origin)
	for side: String in ["_l", "_r"]:
		var s := 1. if side == "_l" else -1.
		var cradle := (1. - let_go) if side == "_l" else 0.
		var wrist := Vector3(.206 * s, -.143, .067).lerp(Vector3(.102, .011, .164), cradle)
		var direction := Vector3(-.13 * s, -.88, .31).lerp(Vector3(-.78, .54, .06), cradle)
		var palm := Vector3(-s, 0., .03).lerp(Vector3(-.13, 0., -.92), cradle)
		var orientation := ShTwoBoneIK.basis_from_forward_up(direction.normalized(), palm.normalized())
		_hand(rig, space, side, wrist, orientation, hold)
		_fold_fingers(rig, side, hold * (.18 + .21 * cradle))


static func _fold_fingers(rig: Skeleton3D, side: String, weight: float) -> void:
	if weight <= 0.: return
	var hand := rig.find_bone("hand" + side)
	if hand < 0: return
	var offset := POSE.station_palm_offset(rig, StringName("hand" + side))
	var palm := -(rig.get_bone_global_rest(hand) * offset).basis.y.normalized()
	# Leave the index extended. The middle finger bends gently while the
	# ring and little fingers curl into the palm.
	for digit in ["middle", "ring", "pinky"]:
		for joint in range(1, 4):
			var bone := rig.find_bone("hand%s_%s_%02d" % [side, digit, joint])
			var next := rig.find_bone("hand%s_%s_%02d" % [side, digit, joint + 1])
			var prev := rig.find_bone("hand%s_%s_%02d" % [side, digit, maxi(1, joint - 1)])
			if bone < 0 or prev < 0: continue
			var rest := rig.get_bone_global_rest(bone)
			var direction := rig.get_bone_global_rest(next).origin - rest.origin if next >= 0 \
				else rest.origin - rig.get_bone_global_rest(prev).origin
			var axis := (rest.basis.orthonormalized().inverse() * direction.cross(palm)).normalized()
			if axis.is_zero_approx(): continue
			var bends: Array = [.58, .93, .57] if digit == "middle" else [.70, .98, .65]
			var angle: float = bends[joint - 1] * weight
			rig.set_bone_pose_rotation(bone, rig.get_bone_pose_rotation(bone) * Quaternion(axis, angle))

static func _hand(rig: Skeleton3D, page: Transform3D, side: String, point: Vector3,
		palm_frame: Basis, weight: float) -> void:
	var upper := rig.find_bone("upperarm" + side)
	var lower := rig.find_bone("lowerarm" + side)
	var hand := rig.find_bone("hand" + side)
	if mini(upper, mini(lower, hand)) < 0: return
	var offset := POSE.station_palm_offset(rig, StringName("hand" + side))
	var inv := rig.global_transform.affine_inverse()
	var palm_in_rig := inv * (page * point)
	var palm_basis := rig.global_basis.orthonormalized().inverse() * page.basis.orthonormalized() * palm_frame
	var hand_basis := (palm_basis * offset.basis.inverse()).orthonormalized()
	var wrist := palm_in_rig - hand_basis * offset.origin
	var a := rig.get_bone_global_pose(upper)
	var b := rig.get_bone_global_pose(lower)
	var c := rig.get_bone_global_pose(hand)
	var reach := a.origin.distance_to(b.origin) + b.origin.distance_to(c.origin)
	if reach < .001: return
	var side_sign := signf(rig.get_bone_global_rest(upper).origin.x)
	var spine := rig.find_bone("spine_02")
	var body := Basis.IDENTITY
	if spine >= 0:
		body = rig.get_bone_global_pose(spine).basis.orthonormalized() \
			* rig.get_bone_global_rest(spine).basis.orthonormalized().inverse()
	var pole := body * Vector3(side_sign * .75, -.75, -.42)
	var old_upper := rig.get_bone_pose_rotation(upper)
	var old_lower := rig.get_bone_pose_rotation(lower)
	var old_hand := rig.get_bone_pose_rotation(hand)
	var old_pos := rig.get_bone_pose_position(upper)
	# The clavicle can reach a little without stretching the forearm.
	var solved := ShTwoBoneIK.solve_chain(a, b, c, wrist, pole, reach * .10)
	ShTwoBoneIK.apply_chain_to_skeleton(rig, upper, lower, hand, solved, hand_basis, true)
	rig.set_bone_pose_rotation(upper, old_upper.slerp(rig.get_bone_pose_rotation(upper), weight))
	rig.set_bone_pose_rotation(lower, old_lower.slerp(rig.get_bone_pose_rotation(lower), weight))
	rig.set_bone_pose_rotation(hand, old_hand.slerp(rig.get_bone_pose_rotation(hand), weight))
	rig.set_bone_pose_position(upper, old_pos.lerp(rig.get_bone_pose_position(upper), weight))
