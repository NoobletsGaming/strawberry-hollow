class_name ShPoseActingAdapter
extends RefCounted

## Game-side hook for pre-IK acting, additive pelvis offset, pre-IK torso lean
## and post-IK independent secondary bones inside a single ShPoseModifier3D pass.


func bind_skeleton(_skeleton: Skeleton3D) -> void:
	pass


func apply_pre_ik_acting(_skeleton: Skeleton3D) -> void:
	pass


func compute_pelvis_offset_y(_skeleton: Skeleton3D) -> float:
	return 0.0


## Override to adjust the full pelvis offset in skeleton space. The default
## retains the vertical hook and adds it to the body-alignment correction.
func compute_pelvis_offset(skeleton: Skeleton3D, alignment: Vector3) -> Vector3:
	return alignment + Vector3.UP * compute_pelvis_offset_y(skeleton)


func apply_pre_ik_torso(_skeleton: Skeleton3D) -> void:
	pass


func apply_post_ik_secondary(_skeleton: Skeleton3D) -> void:
	pass
