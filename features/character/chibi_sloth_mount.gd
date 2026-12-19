class_name ChibiSlothMount
extends RefCounted
## Local presentation time for the first grip and staggered leg hooks.
## Switching between hang and crawl keeps the same mount.

const TUCK_START := 0.055
const TUCK_PEAK := 0.20
const LEFT_HOOK_START := 0.17
const LEFT_HOOK_END := 0.35
const RIGHT_HOOK_START := 0.25
const RIGHT_HOOK_END := 0.52
const HANG_ENTRY_SECONDS := 0.24

var _active := false
var _elapsed := 0.0


func update(active: bool, delta: float) -> void:
	if not active:
		reset()
		return
	if not _active:
		_active = true
		_elapsed = 0.0
	else:
		_elapsed = minf(_elapsed + maxf(delta, 0.0), RIGHT_HOOK_END)


func reset() -> void:
	_active = false
	_elapsed = 0.0
	_last_angle = NAN
	clear_pose()


## X is the effortful tuck, Y and Z are the left and right hook completion.
func get_sample() -> Vector3:
	if not _active:
		return Vector3.ZERO
	var tuck := smoothstep(TUCK_START, TUCK_PEAK, _elapsed) \
		* (1.0 - smoothstep(TUCK_PEAK, RIGHT_HOOK_END, _elapsed))
	return Vector3(tuck,
		smoothstep(LEFT_HOOK_START, LEFT_HOOK_END, _elapsed),
		smoothstep(RIGHT_HOOK_START, RIGHT_HOOK_END, _elapsed))


func is_active() -> bool:
	return _active


## The body hangs below the hands first, then swings into the authored pose.
func upright_weight() -> float:
	if not _active:
		return 0.0
	return 1.0 - smoothstep(0.035, 0.46, _elapsed)


## Let the entry crossfade finish before changing the underlying clip.
func entering_hang() -> bool:
	return _active and _elapsed < HANG_ENTRY_SECONDS


var _pelvis_offset := Vector3.ZERO
var _upright_weight := 0.0
var _last_angle := NAN


func clear_pose() -> void:
	_pelvis_offset = Vector3.ZERO
	_upright_weight = 0.0


func apply_pose(skeleton: Skeleton3D, pelvis: int, receiver: ShPoseReceiver, rotate_joint: Callable) -> void:
	_apply_body(skeleton, pelvis, receiver, rotate_joint)
	var sample := get_sample()
	if sample.z < 1.0:
		_apply_legs(skeleton, sample, rotate_joint)


func adjust_pelvis_offset(base: Vector3) -> Vector3:
	# Alignment precedes the pivot translation, so avoid double pulling.
	return _pelvis_offset + base * (1.0 - _upright_weight)


func apply_torso(skeleton: Skeleton3D, spine: int, rotate_joint: Callable) -> void:
	rotate_joint.call(skeleton, spine, deg_to_rad(9.0) * get_sample().x, 0.0)


func _apply_body(skeleton: Skeleton3D, pelvis: int, receiver: ShPoseReceiver, rotate_joint: Callable) -> void:
	var weight := upright_weight()
	if weight <= 0.0001 or pelvis < 0 or receiver == null:
		return
	var left := receiver.slot_effective_target(ShSupportTarget.SLOT_LEFT_HAND)
	var right := receiver.slot_effective_target(ShSupportTarget.SLOT_RIGHT_HAND)
	if left == null or right == null:
		return
	var hip := skeleton.get_bone_global_pose(pelvis).origin
	var world_to_skeleton := skeleton.global_transform.affine_inverse()
	var grip := (world_to_skeleton * receiver.slot_world_transform(ShSupportTarget.SLOT_LEFT_HAND).origin
		+ world_to_skeleton * receiver.slot_world_transform(ShSupportTarget.SLOT_RIGHT_HAND).origin) * 0.5
	# Swing around the grip in the rig's sagittal plane.
	var reach := grip - hip
	var raw_angle := -atan2(reach.z, reach.y)
	if is_nan(_last_angle):
		_last_angle = raw_angle
	else:
		_last_angle += wrapf(raw_angle - _last_angle, -PI, PI)
	var angle := _last_angle * weight
	var offset := grip + Basis(Vector3.RIGHT, angle) * (hip - grip) - hip
	var parent := skeleton.get_bone_parent(pelvis)
	_pelvis_offset = skeleton.get_bone_global_pose(parent).basis.inverse() * offset if parent >= 0 else offset
	_upright_weight = weight
	rotate_joint.call(skeleton, pelvis, angle, 0.0)


func _apply_legs(skeleton: Skeleton3D, sample: Vector3, rotate_joint: Callable) -> void:
	# Each leg folds toward the rope and returns to its authored hook in turn.
	for side in [1.0, -1.0]:
		var suffix := "_l" if side > 0.0 else "_r"
		var hook := sample.y if side > 0.0 else sample.z
		var free := 1.0 - hook
		var tuck := sample.x * free
		rotate_joint.call(skeleton, skeleton.find_bone("thigh" + suffix),
			deg_to_rad(30.0 * free - 65.0 * tuck), 0.0)
		rotate_joint.call(skeleton, skeleton.find_bone("calf" + suffix),
			deg_to_rad(-52.0 * free + 95.0 * tuck), 0.0)
		rotate_joint.call(skeleton, skeleton.find_bone("foot" + suffix),
			deg_to_rad(18.0 * free - 30.0 * tuck), 0.0)
