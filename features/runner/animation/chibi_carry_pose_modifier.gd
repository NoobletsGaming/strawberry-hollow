class_name ChibiCarryPoseModifier
extends SkeletonModifier3D
## Runs after the rig's existing modifiers so carrying remains the final hand pose.

var runner_body: ParkourController
var pose_modifier: ChibiPoseModifier
var target_worlds := PackedVector3Array()
var pose_weight := 0.0
var pose_enabled := false


func _process_modification_with_delta(_delta: float) -> void:
	var skel := get_skeleton()
	if skel == null or pose_modifier == null or runner_body == null \
		or not pose_enabled or pose_weight <= 0.001 or target_worlds.size() != 2:
		return
	if runner_body.current_state != "Locomotion" or not runner_body.is_on_floor() \
		or runner_body.has_balance_footing():
		return
	pose_modifier._apply_carry_pose(skel, target_worlds, pose_weight)
