extends Node3D
## The door and the child's brief gestures. Movement and camera stay with the player.

class DeparturePose extends SkeletonModifier3D:
	var owner_departure: Node

	func _process_modification_with_delta(_delta: float) -> void:
		if is_instance_valid(owner_departure):
			owner_departure.apply_pose(get_skeleton())

const DOOR := Vector3(3, 0, -1)
const LOOK_MARK := Vector3(0, -0.45, 3.5)
var opening: Node
var door_opened := false
var departed_once := false
var _closing := false
var look_back_seen := false
var look_weight := 0.0
var feedback: StringName = &""
var feedback_time := 0.0
var door_amount := 1.0
var _outside_time := 0.0
var _look_time := 0.0
var _look_consumed := false

func setup(owner: Node) -> void:
	opening = owner
	var rig: Skeleton3D = owner.player_skeleton()
	if rig:
		var modifier := DeparturePose.new()
		modifier.owner_departure = self
		rig.add_child(modifier)
	reset()

func reset() -> void:
	door_opened = false
	departed_once = false
	_closing = false
	look_back_seen = false
	look_weight = 0
	feedback = &""
	feedback_time = 0
	door_amount = 1
	_outside_time = 0
	_look_time = 0
	_look_consumed = false
	if is_instance_valid(opening):
		opening.stage.close_door(1)

func door_feedback(state: StringName) -> void:
	feedback = state
	feedback_time = 0.0

func begin() -> void:
	door_opened = true
	departed_once = true
	_closing = false
	_outside_time = 0
	feedback = &""
	feedback_time = 0

func cancel_look() -> void:
	if look_weight > 0:
		_look_consumed = true
	_look_time = 0
	look_weight = 0

func advance(delta: float, pos: Vector3, moving: bool) -> void:
	if feedback != &"":
		feedback_time += delta
		if feedback_time >= 2.4 or moving:
			feedback = &""
	if door_opened:
		# Close once the player clears the leaf. Only an explicit request opens it.
		if pos.z > 2.1 or pos.z < -2.0 or (pos.z < -1.65 and absf(pos.x - 3) > 1.2):
			_outside_time += delta
		else:
			_outside_time = 0
		if _outside_time > 1.0:
			_closing = true
		var target := 1.0 if _closing else 0.0
		door_amount = move_toward(door_amount, target, delta * 1.6)
		opening.stage.close_door(door_amount)
		if _closing and door_amount >= 1.0:
			door_opened = false
	if not departed_once:
		return
	# The path edge and the original photograph mark share the house sightline.
	var near_mark := (
		absf(pos.y) < 0.65 and pos.z >= 2.4 and pos.z <= 4.5
		and pos.x >= -1.0 and pos.x <= 3.8
	)
	if not near_mark:
		_look_time = 0
		_look_consumed = false
	elif moving:
		if look_weight > 0:
			_look_consumed = true
		_look_time = 0
	elif not _look_consumed:
		_look_time += delta
		if _look_time >= 4.7:
			_look_consumed = true
	var target_look := smoothstep(0.3, 1.5, _look_time) if near_mark and not _look_consumed else 0.0
	if moving:
		look_weight = 0
	else:
		look_weight = move_toward(look_weight, target_look, delta * 1.8)
	if look_weight > 0.8:
		look_back_seen = true

## Apply after the ordinary animation. No camera rotation is requested.
func apply_pose(rig: Skeleton3D) -> void:
	if rig == null:
		return
	if feedback != &"":
		var weight := smoothstep(0.0, 0.3, feedback_time) * (1.0 - smoothstep(1.8, 2.4, feedback_time))
		var feet := weight if feedback == &"scarf" else 0.0
		var neck := weight if feedback == &"trainers" else 0.0
		if feedback == &"neither":
			feet = weight * (1.0 - smoothstep(0.9, 1.2, feedback_time))
			neck = weight * smoothstep(1.0, 1.35, feedback_time)
		if feet > 0:
			_turn(rig, "head", Vector3.RIGHT, 0.55 * feet)
			_turn(rig, "spine_01", Vector3.RIGHT, 0.13 * feet)
		if neck > 0:
			_turn(rig, "head", Vector3.UP, 0.25 * neck)
			_turn(rig, "upperarm_r", Vector3.RIGHT, -0.65 * neck)
	if look_weight > 0:
		# Turn toward the house from the path, with a small shoulder follow.
		var local_dir: Vector3 = opening.runner.global_basis.inverse() * (Vector3(3, 1.5, 0) - opening.runner.global_position)
		var yaw := clampf(atan2(-local_dir.x, -local_dir.z), -1.0, 1.0)
		_turn(rig, "spine_01", Vector3.UP, yaw * 0.22 * look_weight)
		_turn(rig, "head", Vector3.UP, yaw * 0.68 * look_weight)

func _turn(rig: Skeleton3D, bone: String, axis: Vector3, angle: float) -> void:
	var idx := rig.find_bone(bone)
	if idx < 0:
		return
	var rest := rig.get_bone_global_rest(idx).basis.get_rotation_quaternion()
	rig.set_bone_pose_rotation(idx, rig.get_bone_pose_rotation(idx) * Quaternion((rest.inverse() * axis).normalized(), angle))
