class_name ChibiPosePreset
extends RefCounted

## Revision 21 Chibi rig mapping, contact offsets, bend hints and solver limits.

enum GroundFootMode {
	OFF,
	IDLE_AND_SLOPES,
	FULL,
}

const SOLE_HEEL_Z := -0.085
const SOLE_TOE_Z := 0.155
const SOLE_MID_Z := 0.035


static func default_ground_foot_mode() -> GroundFootMode:
	return GroundFootMode.IDLE_AND_SLOPES


static func build_rig_profile(skeleton: Skeleton3D = null) -> ShPoseRigProfile:
	var profile := ShPoseRigProfile.new()
	profile.pelvis_bone = &"pelvis"
	profile.spine_bones = [&"spine_01", &"spine_02"]
	profile.head_bone = &"head"
	profile.left_leg_bones = [&"thigh_l", &"calf_l", &"foot_l"]
	profile.right_leg_bones = [&"thigh_r", &"calf_r", &"foot_r"]
	profile.left_arm_bones = [&"upperarm_l", &"lowerarm_l", &"hand_l"]
	profile.right_arm_bones = [&"upperarm_r", &"lowerarm_r", &"hand_r"]
	profile.left_clavicle_bone = &"clavicle_l"
	profile.right_clavicle_bone = &"clavicle_r"

	profile.knee_pole_hint = Vector3(0.0, 0.0, 1.0)
	profile.elbow_pole_hint = Vector3(0.0, 0.0, -1.0)
	profile.max_pelvis_drop = 0.18
	profile.max_pelvis_lift = 0.05
	profile.max_pelvis_horizontal_shift = 0.08
	profile.max_leg_protraction = 0.02
	profile.max_arm_protraction = 0.05
	profile.acquire_blend_seconds = 0.06
	profile.release_blend_seconds = 0.10

	if skeleton != null:
		profile.left_sole_offset = _sole_offset_for_bone(skeleton, &"foot_l")
		profile.right_sole_offset = _sole_offset_for_bone(skeleton, &"foot_r")
		profile.left_palm_offset = _palm_offset_for_bone(skeleton, &"hand_l")
		profile.right_palm_offset = _palm_offset_for_bone(skeleton, &"hand_r")
	return profile


static func _sole_offset_for_bone(skeleton: Skeleton3D, foot_bone: StringName) -> Transform3D:
	var idx := skeleton.find_bone(String(foot_bone))
	if idx < 0:
		return Transform3D.IDENTITY
	var rest := skeleton.get_bone_global_rest(idx)
	# Sole contact rests on y = 0.0 beneath the foot bone in skeleton rest pose.
	# Basis = rest.basis.inverse() aligns +Y of (bone_global * sole_offset) with the sole normal.
	var sole_rest := Vector3(rest.origin.x, 0.0, rest.origin.z + SOLE_MID_Z)
	var local_origin := rest.affine_inverse() * sole_rest
	return Transform3D(rest.basis.inverse().orthonormalized(), local_origin)


static func _palm_offset_for_bone(skeleton: Skeleton3D, hand_bone: StringName) -> Transform3D:
	var idx := skeleton.find_bone(String(hand_bone))
	if idx < 0:
		return Transform3D.IDENTITY
	var rest := skeleton.get_bone_global_rest(idx)
	var palm_rest := rest.origin + Vector3(0.0, -0.035, 0.0)
	return Transform3D(rest.basis.inverse().orthonormalized(), rest.affine_inverse() * palm_rest)


## Surface frame for station grips. Traversal retains its accepted rig offsets.
static func station_palm_offset(skeleton: Skeleton3D, hand_bone: StringName) -> Transform3D:
	var idx := skeleton.find_bone(String(hand_bone))
	if idx < 0:
		return Transform3D.IDENTITY
	var rest := skeleton.get_bone_global_rest(idx)
	var suffix := String(hand_bone).trim_prefix("hand_")
	var middle := skeleton.find_bone("hand_" + suffix + "_middle_01")
	var index := skeleton.find_bone("hand_" + suffix + "_index_01")
	var pinky := skeleton.find_bone("hand_" + suffix + "_pinky_01")
	if middle < 0 or index < 0 or pinky < 0:
		return _palm_offset_for_bone(skeleton, hand_bone)
	# The imported hand bones have asymmetric axes. Build the contact frame
	# from the knuckles so +Y points out of the palm and -Z along the fingers.
	var knuckle := skeleton.get_bone_global_rest(middle).origin
	var forward := (knuckle - rest.origin).normalized()
	var across := (skeleton.get_bone_global_rest(index).origin \
		- skeleton.get_bone_global_rest(pinky).origin).normalized()
	var inward := forward.cross(across).normalized() * (1.0 if suffix == "l" else -1.0)
	var palm_basis := ShTwoBoneIK.basis_from_forward_up(forward, -inward)
	var palm_rest := rest.origin.lerp(knuckle, 0.55) + inward * 0.012
	var local_origin := rest.affine_inverse() * palm_rest
	return Transform3D((rest.basis.inverse() * palm_basis).orthonormalized(), local_origin)
