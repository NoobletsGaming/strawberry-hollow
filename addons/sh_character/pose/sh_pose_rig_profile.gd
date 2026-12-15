class_name ShPoseRigProfile
extends RefCounted

## Rig-specific bone mapping, contact frame offsets, bend hints and solver limits.
## Generic pose modules read this profile instead of hardcoding rig names or offsets.

var pelvis_bone: StringName = &""
var spine_bones: Array[StringName] = []
var head_bone: StringName = &""

var left_leg_bones: Array[StringName] = []
var right_leg_bones: Array[StringName] = []
var left_arm_bones: Array[StringName] = []
var right_arm_bones: Array[StringName] = []
var left_clavicle_bone: StringName = &""
var right_clavicle_bone: StringName = &""

## Contact frame relative to the tip bone (foot or hand) in bone-local space.
var left_sole_offset: Transform3D = Transform3D.IDENTITY
var right_sole_offset: Transform3D = Transform3D.IDENTITY
var left_palm_offset: Transform3D = Transform3D.IDENTITY
var right_palm_offset: Transform3D = Transform3D.IDENTITY

## Default bend pole hints in skeleton space.
var knee_pole_hint: Vector3 = Vector3(0.0, 0.0, 1.0)
var elbow_pole_hint: Vector3 = Vector3(0.0, 0.0, -1.0)

## Bounded correction limits in metres.
var max_pelvis_drop: float = 0.18
var max_pelvis_lift: float = 0.05
var max_pelvis_horizontal_shift: float = 0.08
var max_leg_protraction: float = 0.02
var max_arm_protraction: float = 0.05

## Blend timing in seconds.
var acquire_blend_seconds: float = 0.06
var release_blend_seconds: float = 0.10


func tip_bone_for_slot(slot: StringName) -> StringName:
	match slot:
		ShSupportTarget.SLOT_LEFT_FOOT:
			return left_leg_bones[2] if left_leg_bones.size() >= 3 else &""
		ShSupportTarget.SLOT_RIGHT_FOOT:
			return right_leg_bones[2] if right_leg_bones.size() >= 3 else &""
		ShSupportTarget.SLOT_LEFT_HAND:
			return left_arm_bones[2] if left_arm_bones.size() >= 3 else &""
		ShSupportTarget.SLOT_RIGHT_HAND:
			return right_arm_bones[2] if right_arm_bones.size() >= 3 else &""
		ShSupportTarget.SLOT_PELVIS:
			return pelvis_bone
		_:
			return &""


func contact_offset_for_slot(slot: StringName) -> Transform3D:
	match slot:
		ShSupportTarget.SLOT_LEFT_FOOT:
			return left_sole_offset
		ShSupportTarget.SLOT_RIGHT_FOOT:
			return right_sole_offset
		ShSupportTarget.SLOT_LEFT_HAND:
			return left_palm_offset
		ShSupportTarget.SLOT_RIGHT_HAND:
			return right_palm_offset
		_:
			return Transform3D.IDENTITY


func is_valid() -> bool:
	return pelvis_bone != &""
