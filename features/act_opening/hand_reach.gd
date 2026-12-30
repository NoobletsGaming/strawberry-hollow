extends RefCounted
## Place the palm on a prop while preserving the underlying animated pose.

const IK := preload("res://addons/sh_character/pose/sh_two_bone_ik.gd")
const PALM := preload("res://features/character/chibi_pose_preset.gd")

static func solve(rig: Skeleton3D, side: String, target: Vector3, weight: float) -> void:
	var upper := rig.find_bone("upperarm" + side)
	var lower := rig.find_bone("lowerarm" + side)
	var hand := rig.find_bone("hand" + side)
	if upper < 0 or lower < 0 or hand < 0 or weight <= 0.0:
		return
	var before: Array[Quaternion] = [rig.get_bone_pose_rotation(upper), rig.get_bone_pose_rotation(lower), rig.get_bone_pose_rotation(hand)]
	var shoulder := rig.get_bone_global_pose(upper)
	var elbow := rig.get_bone_global_pose(lower)
	var wrist := rig.get_bone_global_pose(hand)
	var local := rig.to_local(target)
	var direction := (local - shoulder.origin).normalized()
	if direction.length_squared() < 0.001:
		return
	var offset := PALM.station_palm_offset(rig, StringName("hand" + side))
	var palm := IK.basis_from_forward_up(direction, Vector3.UP)
	var basis := (palm * offset.basis.inverse()).orthonormalized()
	var goal := local - basis * offset.origin
	var pole := Vector3(0.7 if side == "_l" else -0.7, -0.65, -0.35)
	var result := IK.solve_chain(shoulder, elbow, wrist, goal, pole)
	IK.apply_chain_to_skeleton(rig, upper, lower, hand, result, basis, true)
	for i in 3:
		var bone: int = [upper, lower, hand][i]
		rig.set_bone_pose_rotation(bone, before[i].slerp(rig.get_bone_pose_rotation(bone), weight))
