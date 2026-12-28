extends RefCounted
## Per-instance controls for the imported Pip skeleton and its relative face shapes.
## The caller poses the skeleton first and calls aim_arm once per side per pose.

const SIDES := ["_l", "_r"]
const FINGERS := ["index", "middle", "ring", "pinky"]

var skeleton: Skeleton3D
var mesh: MeshInstance3D
var _shapes := PackedStringArray()
var _chains: Dictionary = {}
var _fingers: Dictionary = {}


func _init(visual: Node3D) -> void:
	for node in visual.find_children("*", "Skeleton3D", true, false):
		skeleton = node as Skeleton3D
		break
	for node in visual.find_children("*", "MeshInstance3D", true, false):
		var candidate := node as MeshInstance3D
		if candidate != null and candidate.get_blend_shape_count() > 0:
			mesh = candidate
			for i in mesh.get_blend_shape_count():
				_shapes.append(mesh.mesh.get_blend_shape_name(i))
			break
	if skeleton == null:
		return
	for side: String in SIDES:
		_bind_side(side)


func _bind_side(side: String) -> void:
	var upper := skeleton.find_bone("upperarm" + side)
	var lower := skeleton.find_bone("lowerarm" + side)
	var hand := skeleton.find_bone("hand" + side)
	var middle := skeleton.find_bone("hand" + side + "_middle_01")
	_chains[side] = {"upper": upper, "lower": lower, "hand": hand, "middle": middle}
	var index := skeleton.find_bone("hand" + side + "_index_01")
	var pinky := skeleton.find_bone("hand" + side + "_pinky_01")
	var middle_next := skeleton.find_bone("hand" + side + "_middle_02")
	var thumb := skeleton.find_bone("hand" + side + "_thumb_01")
	if mini(mini(index, pinky), mini(middle, mini(middle_next, thumb))) < 0:
		return
	# Find the palm-facing side of the finger plane in the skeleton's rest space.
	var spread := _rest_position(pinky) - _rest_position(index)
	var finger_direction := _rest_position(middle_next) - _rest_position(middle)
	var palm_normal := spread.cross(finger_direction).normalized()
	if palm_normal.dot(_rest_position(thumb) - _rest_position(middle)) < 0.0:
		palm_normal = -palm_normal
	var joints: Array[Dictionary] = []
	for digit: String in FINGERS:
		for segment in range(1, 4):
			var bone := skeleton.find_bone("hand%s_%s_%02d" % [side, digit, segment])
			var neighbor := skeleton.find_bone("hand%s_%s_%02d" % [side, digit, segment + 1])
			if bone < 0:
				continue
			var direction: Vector3
			if neighbor >= 0:
				direction = _rest_position(neighbor) - _rest_position(bone)
			else:
				var previous := skeleton.find_bone("hand%s_%s_%02d" % [side, digit, segment - 1])
				if previous < 0:
					continue
				direction = _rest_position(bone) - _rest_position(previous)
			_add_flex_joint(joints, bone, direction, palm_normal, [0.50, 0.63, 0.42][segment - 1])
	for segment in range(1, 3):
		var bone := skeleton.find_bone("hand%s_thumb_%02d" % [side, segment])
		var next := skeleton.find_bone("hand%s_thumb_%02d" % [side, segment + 1])
		var first := skeleton.find_bone("hand%s_thumb_01" % side)
		var second := skeleton.find_bone("hand%s_thumb_02" % side)
		if bone < 0 or first < 0 or second < 0:
			continue
		var direction := _rest_position(next) - _rest_position(bone) if next >= 0 else _rest_position(second) - _rest_position(first)
		_add_flex_joint(joints, bone, direction, _rest_position(middle) - _rest_position(bone), 0.37)
	_fingers[side] = joints


func _rest_position(bone: int) -> Vector3:
	return skeleton.get_bone_global_rest(bone).origin


func _add_flex_joint(joints: Array[Dictionary], bone: int, direction: Vector3, inward: Vector3, angle: float) -> void:
	var axis := direction.cross(inward).normalized()
	if axis.is_zero_approx():
		return
	var rest_basis := skeleton.get_bone_global_rest(bone).basis.orthonormalized()
	joints.append({"bone": bone, "axis": rest_basis.inverse() * axis, "angle": angle})


## Sets every shape on this mesh, including zero for omitted names.
func face(weights: Dictionary) -> void:
	if mesh == null:
		return
	for i in _shapes.size():
		var value := clampf(float(weights.get(_shapes[i], 0.0)), 0.0, 1.0)
		if not is_equal_approx(mesh.get_blend_shape_value(i), value):
			mesh.set_blend_shape_value(i, value)


## Save the active pose across scene ownership changes.
func face_weights() -> Dictionary:
	var weights := {}
	for i in _shapes.size():
		var value := mesh.get_blend_shape_value(i)
		if value > 0.0:
			weights[_shapes[i]] = value
	return weights


## A short blink every few seconds. Time is measured in seconds.
func blink(time: float) -> float:
	return 1.0 - smoothstep(0.022, 0.096, absf(fposmod(time, 3.44) - 2.33))


func _bone_world(bone: int) -> Vector3:
	return (skeleton.global_transform * skeleton.get_bone_global_pose(bone)).origin


## The wrist and middle finger base provide a landmark on the live palm.
func palm_world(side: String) -> Vector3:
	if skeleton == null or not _chains.has(side):
		return Vector3.ZERO
	var chain: Dictionary = _chains[side]
	var hand := int(chain["hand"])
	var middle := int(chain["middle"])
	if hand < 0 or middle < 0:
		return Vector3.ZERO
	return _bone_world(hand).lerp(_bone_world(middle), 0.72)


## Applies a little elbow flex, then aims the shoulder-to-palm direction in world space.
## Grip is independent of the aim weight. Reset and pose the skeleton before each call.
func aim_arm(side: String, world_direction: Vector3, weight: float = 1.0, grip: float = 0.0) -> Vector3:
	if skeleton == null or not _chains.has(side):
		return Vector3.ZERO
	var chain: Dictionary = _chains[side]
	var upper := int(chain["upper"])
	var lower := int(chain["lower"])
	var hand := int(chain["hand"])
	if upper < 0 or lower < 0 or hand < 0:
		return palm_world(side)
	var amount := clampf(weight, 0.0, 1.0)
	if amount > 0.0 and not world_direction.is_zero_approx():
		var upper_direction := (_bone_world(lower) - _bone_world(upper)).normalized()
		var lower_direction := (_bone_world(hand) - _bone_world(lower)).normalized()
		var bend_axis := upper_direction.cross(lower_direction).normalized()
		if not bend_axis.is_zero_approx():
			_rotate_world(lower, Quaternion(bend_axis, 0.26 * amount))
		var current := (palm_world(side) - _bone_world(upper)).normalized()
		if not current.is_zero_approx():
			var turn := Quaternion(current, world_direction.normalized())
			_rotate_world(upper, Quaternion.IDENTITY.slerp(turn, amount))
	var curl := clampf(grip, 0.0, 1.0)
	if curl > 0.0:
		var joints: Array = _fingers.get(side, [])
		for joint: Dictionary in joints:
			var bone := int(joint["bone"])
			var axis: Vector3 = joint["axis"]
			var angle := float(joint["angle"])
			var rotation := skeleton.get_bone_pose_rotation(bone) * Quaternion(axis, angle * curl)
			skeleton.set_bone_pose_rotation(bone, rotation.normalized())
	return palm_world(side)


## Converts a world-space rotation into the bone's parent space.
func _rotate_world(bone: int, turn: Quaternion) -> void:
	var parent := skeleton.get_bone_parent(bone)
	var parent_basis := skeleton.global_transform.basis
	if parent >= 0:
		parent_basis = parent_basis * skeleton.get_bone_global_pose(parent).basis
	var parent_rotation := parent_basis.orthonormalized().get_rotation_quaternion()
	var local_turn := parent_rotation.inverse() * turn * parent_rotation
	var rotation := local_turn * skeleton.get_bone_pose_rotation(bone)
	skeleton.set_bone_pose_rotation(bone, rotation.normalized())
