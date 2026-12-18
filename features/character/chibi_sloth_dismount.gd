class_name ChibiSlothDismount
extends RefCounted
## Blends a fixed departing pose into the live takeoff without changing
## quaternion paths as the takeoff animation advances.

const SECONDS := 0.28

var _age := -1.0
var _rotations: Array[Quaternion] = []
var _positions: Array[Vector3] = []
var _scales: Array[Vector3] = []
var _previous_targets: Array[Quaternion] = []
var _pelvis := -1
var _head := -1
var _departure_direction := Vector3.ZERO
var _target_angle := NAN
var _right_in_pelvis := Vector3.RIGHT
var _departure_twist := 0.0
var _target_twist := NAN


func update(skeleton: Skeleton3D, launched: bool, interrupted: bool, delta: float) -> void:
	if interrupted:
		reset()
	elif launched and skeleton != null:
		reset()
		_age = 0.0
		_pelvis = skeleton.find_bone("pelvis")
		_head = skeleton.find_bone("head")
		_departure_direction = _body_direction(skeleton)
		if _pelvis >= 0:
			_right_in_pelvis = skeleton.get_bone_global_rest(_pelvis).basis.inverse() * Vector3.RIGHT
		_departure_twist = _body_twist(skeleton, _departure_direction)
		for bone in skeleton.get_bone_count():
			_rotations.append(skeleton.get_bone_pose_rotation(bone))
			_positions.append(skeleton.get_bone_pose_position(bone))
			_scales.append(skeleton.get_bone_pose_scale(bone))
	elif _age >= 0.0:
		_age += delta
		if _age >= SECONDS:
			reset()


func reset() -> void:
	if _age < 0.0:
		return
	_age = -1.0
	_rotations.clear()
	_positions.clear()
	_scales.clear()
	_previous_targets.clear()
	_departure_direction = Vector3.ZERO
	_target_angle = NAN
	_target_twist = NAN


func progress() -> float:
	return _age / SECONDS if _age >= 0.0 else -1.0


## Call after advancing the animation tree, before the pose modifier runs.
func blend(skeleton: Skeleton3D) -> void:
	if _age < 0.0 or skeleton == null or _rotations.size() != skeleton.get_bone_count():
		return
	var weight := smoothstep(0.0, 1.0, progress())
	# Read the live takeoff direction before modifying any bones.
	var target_direction := _body_direction(skeleton)
	if not target_direction.is_zero_approx():
		var angle := atan2(target_direction.z, target_direction.y)
		var reference_angle := atan2(_departure_direction.z, _departure_direction.y) \
			if is_nan(_target_angle) else _target_angle
		_target_angle = reference_angle + wrapf(angle - reference_angle, -PI, PI)
		var twist := _body_twist(skeleton, target_direction)
		var reference_twist := _departure_twist if is_nan(_target_twist) else _target_twist
		_target_twist = reference_twist + wrapf(twist - reference_twist, -PI, PI)
	for bone in skeleton.get_bone_count():
		var target := skeleton.get_bone_pose_rotation(bone)
		var reference := _previous_targets[bone] if _previous_targets.size() > bone else _rotations[bone]
		if reference.dot(target) < 0.0:
			target = Quaternion(-target.x, -target.y, -target.z, -target.w)
		if _previous_targets.size() <= bone:
			_previous_targets.append(target)
		else:
			_previous_targets[bone] = target
		skeleton.set_bone_pose_rotation(bone, _rotations[bone].slerpni(target, weight))
		skeleton.set_bone_pose_position(bone, _positions[bone].lerp(skeleton.get_bone_pose_position(bone), weight))
		skeleton.set_bone_pose_scale(bone, _scales[bone].lerp(skeleton.get_bone_pose_scale(bone), weight))
	_align_body(skeleton, target_direction, weight)


func _body_direction(skeleton: Skeleton3D) -> Vector3:
	if _pelvis < 0 or _head < 0:
		return Vector3.ZERO
	return (skeleton.get_bone_global_pose(_head).origin - skeleton.get_bone_global_pose(_pelvis).origin).normalized()


func _align_body(skeleton: Skeleton3D, target_direction: Vector3, weight: float) -> void:
	if _departure_direction.is_zero_approx() or target_direction.is_zero_approx() or is_nan(_target_angle):
		return
	var start_angle := atan2(_departure_direction.z, _departure_direction.y)
	var angle := lerpf(start_angle, _target_angle, weight)
	var lateral := lerpf(_departure_direction.x, target_direction.x, weight)
	var sagittal := sqrt(maxf(0.0, 1.0 - lateral * lateral))
	var desired := Vector3(lateral, cos(angle) * sagittal, sin(angle) * sagittal)
	var actual := _body_direction(skeleton)
	if actual.is_zero_approx():
		return
	var correction := Quaternion(actual, desired)
	var parent := skeleton.get_bone_parent(_pelvis)
	var parent_rotation := skeleton.get_bone_global_pose(parent).basis.orthonormalized().get_rotation_quaternion() \
		if parent >= 0 else Quaternion.IDENTITY
	var local_correction := parent_rotation.inverse() * correction * parent_rotation
	skeleton.set_bone_pose_rotation(_pelvis, (local_correction * skeleton.get_bone_pose_rotation(_pelvis)).normalized())
	# Align the pelvis across the body as well, so the turn stays in the
	# sagittal plane and the shoulders do not barrel-roll around the spine.
	if not is_nan(_target_twist):
		var twist := lerpf(_departure_twist, _target_twist, weight)
		var twist_delta := wrapf(twist - _body_twist(skeleton, desired), -PI, PI)
		var twist_correction := Quaternion(desired, twist_delta)
		local_correction = parent_rotation.inverse() * twist_correction * parent_rotation
		skeleton.set_bone_pose_rotation(_pelvis, (local_correction * skeleton.get_bone_pose_rotation(_pelvis)).normalized())


func _body_twist(skeleton: Skeleton3D, direction: Vector3) -> float:
	if _pelvis < 0 or direction.is_zero_approx():
		return 0.0
	var reference := Vector3.RIGHT.slide(direction).normalized()
	var right := (skeleton.get_bone_global_pose(_pelvis).basis * _right_in_pelvis).slide(direction).normalized()
	if reference.is_zero_approx() or right.is_zero_approx():
		return 0.0
	return reference.signed_angle_to(right, direction)
