extends SkeletonModifier3D
## Chibi's seated ferry pose. The owner supplies a fresh locomotion pose and a
## world feet frame. This inactive modifier applies its pose immediately after
## that sample. It never moves the physics actor or owns input.

const SADDLE := preload("res://features/hollow/glen/blooms/reed_saddle.gd")
const IK := preload("res://addons/sh_character/pose/sh_two_bone_ik.gd")
const POSE := preload("res://features/character/chibi_pose_preset.gd")
const SIDES := ["_l", "_r"]
const DIGITS := ["index", "middle", "ring", "pinky"]

var _rig: Skeleton3D
var _pivot: Node3D
var _pivot_before := Transform3D.IDENTITY
var _pivot_scale := Vector3.ONE
var _pivot_visible := true
var _bones: Array[int] = []
var _before: Array[Transform3D] = []
var _base: Array[Transform3D] = []
var _last_pelvis := Transform3D.IDENTITY
var _pelvis := -1
var _sole := {}
var _palm := {}
var _running := false
var _written := false
var _elapsed := .0
var _hello := .0
var _hip_world := Vector3.INF
var _soles_world: Array[Vector3] = []
var _hands_world: Array[Vector3] = []
var _errors := {}

## Add this node to opening.player_skeleton() before calling begin(). The
## caller has already disabled the runner and owns its visibility and controls.
func begin(glen: Node3D) -> bool:
	if _running or not is_instance_valid(glen):
		return false
	active = false
	var opening := glen.get("opening") as Node
	if not is_instance_valid(opening) or not opening.has_method("player_skeleton"):
		return false
	_rig = get_skeleton()
	if not is_instance_valid(_rig) or opening.call("player_skeleton") != _rig:
		return false
	_pivot = glen.day.garden.hands._pivot
	if not is_instance_valid(_pivot):
		return false
	var names: Array[String] = ["pelvis", "spine_01", "spine_02", "head"]
	for side: String in SIDES:
		for joint: String in ["thigh", "calf", "foot", "upperarm", "lowerarm", "hand"]:
			names.append(joint + side)
		for digit: String in DIGITS:
			for joint in 2:
				names.append("hand%s_%s_%02d" % [side, digit, joint + 1])
	for bone: String in ["pelvis", "spine_01", "spine_02", "head"]:
		if _rig.find_bone(bone) < 0:
			return false
	for side: String in SIDES:
		for joint: String in ["thigh", "calf", "foot", "upperarm", "lowerarm", "hand"]:
			if _rig.find_bone(joint + side) < 0:
				return false
	_bones.clear()
	_before.clear()
	_base.clear()
	for bone in names:
		var id := _rig.find_bone(bone)
		if id >= 0 and not _bones.has(id):
			_bones.append(id)
			_before.append(_rig.get_bone_pose(id))
	_pelvis = _rig.find_bone("pelvis")
	_sole.clear()
	_palm.clear()
	for side: String in SIDES:
		_sole[side] = POSE._sole_offset_for_bone(_rig, StringName("foot" + side))
		_palm[side] = POSE.station_palm_offset(_rig, StringName("hand" + side))
	_pivot_before = _pivot.transform
	_pivot_scale = _pivot.global_basis.get_scale()
	_pivot_visible = _pivot.visible
	_pivot.show()
	_running = true
	_written = false
	_reset_observations()
	return true

func _reset_observations() -> void:
	_hip_world = Vector3.INF
	_soles_world.clear()
	_hands_world.clear()
	_errors.clear()

# Restore just the bones we own. A fresh stage_walk() may already have reset
# them, so compare the pelvis with our last output before restoring the base.
func _prepare_base() -> void:
	if _written and _rig.get_bone_pose(_pelvis).is_equal_approx(_last_pelvis):
		for i in _bones.size():
			_rig.set_bone_pose(_bones[i], _base[i])
	_base.clear()
	for id: int in _bones:
		_base.append(_rig.get_bone_pose(id))
	_written = false

func _turn(bone: String, axis: Vector3, angle: float) -> void:
	var id := _rig.find_bone(bone)
	if id < 0 or absf(angle) < 0.000001:
		return
	var rest := _rig.get_bone_global_rest(id).basis.orthonormalized().get_rotation_quaternion()
	_rig.set_bone_pose_rotation(id, _rig.get_bone_pose_rotation(id) *
		Quaternion((rest.inverse() * axis).normalized(), angle))

func _shift_pelvis(goal: Vector3, weight: float) -> void:
	var current := _rig.get_bone_global_pose(_pelvis).origin
	var shift := (goal - current) * weight
	var parent := _rig.get_bone_parent(_pelvis)
	if parent >= 0:
		shift = _rig.get_bone_global_pose(parent).basis.inverse() * shift
	_rig.set_bone_pose_position(_pelvis, _rig.get_bone_pose_position(_pelvis) + shift)

func _foot_pose(side: String, initial: Transform3D, goal: Transform3D, weight: float) -> void:
	var thigh := _rig.find_bone("thigh" + side)
	var calf := _rig.find_bone("calf" + side)
	var foot := _rig.find_bone("foot" + side)
	var offset: Transform3D = _sole[side]
	var sole := initial.interpolate_with(goal, weight)
	# The sole arcs over the edge of the little foot bar on the way in.
	sole.origin += _rig.global_basis.inverse() * Vector3.UP * (0.042 * sin(PI * weight))
	var target := sole * offset.affine_inverse()
	var pole := Vector3(0.30 if side == "_l" else -0.30, 0, 1)
	var solution := IK.solve_chain(_rig.get_bone_global_pose(thigh),
		_rig.get_bone_global_pose(calf), _rig.get_bone_global_pose(foot), target.origin, pole)
	IK.apply_chain_to_skeleton(_rig, thigh, calf, foot, solution, target.basis, true)

func _hand_pose(side: String, point: Vector3, seat_basis: Basis, weight: float, hello: float) -> void:
	var upper := _rig.find_bone("upperarm" + side)
	var lower := _rig.find_bone("lowerarm" + side)
	var hand := _rig.find_bone("hand" + side)
	var offset: Transform3D = _palm[side]
	var current := _rig.get_bone_global_pose(hand) * offset
	current.basis = current.basis.orthonormalized()
	var sign_x := 1.0 if side == "_l" else -1.0
	# The palm faces the rail and fingers lie along it.
	var axes := IK.basis_from_forward_up(seat_basis * Vector3(0.10 * sign_x, -0.10, 1),
		seat_basis * Vector3.UP)
	if hello > .0:
		# Fingers up, palm out. One hand always stays on the safety rail.
		var greeting := IK.basis_from_forward_up(seat_basis*Vector3(.29*sin(_hello*15.0),1,.13),
			seat_basis*Vector3(0,.16,-1))
		axes = axes.slerp(greeting,hello)
	var goal := Transform3D(axes, point)
	var contact := current.interpolate_with(goal, weight)
	contact.origin += seat_basis * Vector3(sign_x * 0.026, 0.022, 0.018) * sin(PI * weight)
	var wrist_axes := (contact.basis * offset.basis.inverse()).orthonormalized()
	var wrist := contact.origin - wrist_axes * offset.origin
	var pole := Vector3(0.62 * sign_x, -0.97, -0.33)
	var solution := IK.solve_chain(_rig.get_bone_global_pose(upper), _rig.get_bone_global_pose(lower),
		_rig.get_bone_global_pose(hand), wrist, pole, 0.014 * weight)
	IK.apply_chain_to_skeleton(_rig, upper, lower, hand, solution, wrist_axes, true)
	for digit: String in DIGITS:
		for joint in 2:
			var id := _rig.find_bone("hand%s_%s_%02d" % [side, digit, joint + 1])
			if id >= 0:
				_rig.set_bone_pose_rotation(id, _rig.get_bone_pose_rotation(id) *
					Quaternion(Vector3.RIGHT, 0.18 * weight * (1.0-hello)))

## standing_world is an unscaled, +Z-forward world feet frame. The owner calls
## stage_walk() first whenever walking. When sitting, this method keeps its own
## previous base so repeated calls cannot accumulate rotations.
func pose(standing_world: Transform3D, saddle: Node3D, weight: float, delta: float, wave: float = 0.0) -> void:
	if not _running or not is_instance_valid(_rig) or not is_instance_valid(_pivot) \
			or not is_instance_valid(saddle) or not standing_world.is_finite() \
			or not is_finite(weight) or not is_finite(delta) or not is_finite(wave):
		return
	if not saddle.has_method("seat_pose") or not saddle.has_method("soles") or not saddle.has_method("handhold"):
		return
	var seat_local: Transform3D = saddle.call("seat_pose")
	var sole_local: Array[Vector3] = saddle.call("soles")
	var hold_local: Vector3 = saddle.call("handhold")
	if sole_local.size() != 2 or not seat_local.is_finite() or not hold_local.is_finite():
		return
	var w := clampf(weight, 0.0, 1.0)
	var swell := clampf(wave, .0, 1.0)
	_elapsed += delta
	_hello = _hello+delta if swell>.0 else .0
	_prepare_base()
	_pivot.global_transform = Transform3D(standing_world.basis.orthonormalized() *
		Basis.from_scale(_pivot_scale), standing_world.origin)
	var seat_world: Transform3D = saddle.global_transform * seat_local
	var rig_basis := _rig.global_basis.orthonormalized().inverse()
	var seat_basis := rig_basis * seat_world.basis.orthonormalized()
	var incline := Basis(Vector3.RIGHT, SADDLE.toe_pitch())
	var soles_goal: Array[Transform3D] = []
	var soles_start: Array[Transform3D] = []
	# Saddle marks are in seat-frame X order. The left boot is +X.
	for i in 2:
		var side: String = SIDES[i]
		var foot := _rig.find_bone("foot" + side)
		var start: Transform3D = _rig.get_bone_global_pose(foot) * _sole[side]
		start.basis = start.basis.orthonormalized()
		soles_start.append(start)
		var point := _rig.to_local(saddle.to_global(sole_local[1 - i]))
		soles_goal.append(Transform3D(seat_basis*incline, point))
	var held := seat_local.affine_inverse() * hold_local
	var hands_goal: Array[Vector3] = []
	for i in 2:
		var p := held
		p.x = absf(held.x) * (1.0 if i == 0 else -1.0)
		if i==0 and swell>.0:
			var greeting := Vector3(.263+.028*sin(_hello*15.0),.281+.009*cos(_hello*9.0),.137)
			p = p.lerp(greeting,swell)
			p.z += .087*sin(PI*swell)
		hands_goal.append(_rig.to_local(saddle.to_global(seat_local * p)))
	if w > 0.0001:
		_shift_pelvis(_rig.to_local(seat_world.origin), w)
		var front := seat_basis * Vector3.BACK
		var yaw := clampf(atan2(front.x, front.z), -1.0, 1.0)
		_turn("pelvis", Vector3.UP, yaw * w)
		_turn("spine_01", Vector3.RIGHT, (0.105 + 0.018 * swell) * w)
		_turn("spine_02", Vector3.RIGHT, 0.040 * w)
		_turn("spine_02", Vector3.BACK, 0.025 * swell * w)
		_turn("head", Vector3.UP, (.114*sin(_elapsed*1.31)+.14*swell) * w)
		_turn("head", Vector3.RIGHT, (-.184+.039*sin(_elapsed*1.16)-.193*swell)*w)
		_turn("head", Vector3.BACK, -0.020 * swell * w)
		for i in 2:
			_foot_pose(SIDES[i], soles_start[i], soles_goal[i], w)
			_hand_pose(SIDES[i], hands_goal[i], seat_basis, w, swell if i==0 else .0)
		_last_pelvis = _rig.get_bone_pose(_pelvis)
		_written = true
	_observe(soles_goal, hands_goal, seat_world.origin)

func _observe(soles_goal: Array[Transform3D], hands_goal: Array[Vector3], hip_goal: Vector3) -> void:
	_hip_world = _rig.to_global(_rig.get_bone_global_pose(_pelvis).origin)
	_soles_world.clear()
	_hands_world.clear()
	var sole_error := Vector2.ZERO
	var hand_error := Vector2.ZERO
	for i in 2:
		var side: String = SIDES[i]
		var foot := _rig.find_bone("foot" + side)
		var hand := _rig.find_bone("hand" + side)
		var sole_offset: Transform3D = _sole[side]
		var palm_offset: Transform3D = _palm[side]
		var sole_at := (_rig.get_bone_global_pose(foot) * sole_offset).origin
		var hand_at := (_rig.get_bone_global_pose(hand) * palm_offset).origin
		_soles_world.append(_rig.to_global(sole_at))
		_hands_world.append(_rig.to_global(hand_at))
		sole_error[i] = _rig.to_global(sole_at).distance_to(_rig.to_global(soles_goal[i].origin))
		hand_error[i] = _rig.to_global(hand_at).distance_to(_rig.to_global(hands_goal[i]))
	_errors = {"hip": _hip_world.distance_to(hip_goal), "soles": sole_error, "hands": hand_error}

## Observed points are world-space, ordered left then right.
func hip_world() -> Vector3:
	return _hip_world

func soles_world() -> Array[Vector3]:
	return _soles_world.duplicate()

func hands_world() -> Array[Vector3]:
	return _hands_world.duplicate()

## Distances to the full seated marks, in world metres. Empty before posing.
func contact_errors() -> Dictionary:
	return _errors.duplicate()

## Restore the original local pivot and affected bone poses before removal.
## This does not unlock the runner or free the modifier.
func finish() -> void:
	active = false
	if _running:
		if is_instance_valid(_rig) and _before.size() == _bones.size():
			for i in _bones.size():
				_rig.set_bone_pose(_bones[i], _before[i])
		if is_instance_valid(_pivot):
			_pivot.transform = _pivot_before
			_pivot.visible = _pivot_visible
	_running = false
	_written = false
	_bones.clear()
	_before.clear()
	_base.clear()
	_reset_observations()
	_rig = null
	_pivot = null
