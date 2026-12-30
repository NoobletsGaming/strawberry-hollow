extends RefCounted
## Optional animation offsets for the bank. Apply after the base walk pose and
## before the existing palm and left-sole anchors. All targets are in rig space.

const POSE := preload("res://features/character/chibi_pose_preset.gd")

static func apply(rig: Skeleton3D, t: float, avatar_scale: float) -> void:
	if not is_instance_valid(rig): return
	# The trailing leg folds as the other shoe skates down the bank.
	var slide := smoothstep(.10, .55, t) * (1. - smoothstep(1.33, 1.80, t))
	if slide > 0.:
		_turn(rig, "thigh_r", Vector3.RIGHT, -.28 * slide)
		_turn(rig, "calf_r", Vector3.RIGHT, .82 * slide)
		_turn(rig, "foot_r", Vector3.RIGHT, .19 * slide)
	# The free hand stays above the hip while the other catches the root.
	var guard := smoothstep(.25, .72, t) * (1. - smoothstep(2.60, 3.08, t))
	if guard > 0.:
		_guard_arm(rig, "_l", guard)
	# The left sole remains the caller's anchor. This target is relative to it,
	# so the subsequent body correction preserves the separation of the shoes.
	var step := smoothstep(2.85, 3.32, t) * (1. - smoothstep(3.49, 3.66, t))
	if step > 0.:
		_trailing_step(rig, avatar_scale, step)
	# The hands sweep in opposite directions while the body rotates. Fade the
	# sweeps out before the landing so the base recovery pose takes over.
	var air := smoothstep(3.65, 3.93, t) * (1. - smoothstep(4.92, 5.20, t))
	if air > 0.:
		var phase := (t - 3.74) * TAU * 1.25 + .35
		var frame := _body_frame(rig)
		for side in ["_l", "_r"]:
			var shift: float = phase + (PI if side == "_r" else 0.)
			_sweep_arm(rig, side, frame, shift, air)
		# She tucks the leading knee towards her chest, rounds her back and
		# lets the other foot trail through. Open again just before landing.
		var tuck := smoothstep(3.81, 4.22, t) * (1. - smoothstep(4.59, 5.11, t))
		var kick := sin(phase - .34)
		_turn(rig, "thigh_l", Vector3.RIGHT, -(1.04 + .14 * kick) * tuck)
		_turn(rig, "calf_l", Vector3.RIGHT, (1.29 + .17 * kick) * tuck)
		_turn(rig, "foot_l", Vector3.RIGHT, .20 * tuck)
		_turn(rig, "thigh_r", Vector3.RIGHT, -(.52 - .25 * kick) * tuck)
		_turn(rig, "calf_r", Vector3.RIGHT, (.34 + .19 * sin(phase)) * air + (.62 - .25 * kick) * tuck)
		_turn(rig, "foot_r", Vector3.RIGHT, (.16 - .14 * kick) * tuck)
		_turn(rig, "spine_01", Vector3.RIGHT, .249 * tuck)
		_turn(rig, "spine_02", Vector3.RIGHT, .173 * tuck)
		_turn(rig, "head", Vector3.RIGHT, .215 * tuck)

static func _body_frame(rig: Skeleton3D) -> Basis:
	var spine := rig.find_bone("spine_02")
	if spine < 0: return Basis.IDENTITY
	return rig.get_bone_global_pose(spine).basis.orthonormalized() \
		* rig.get_bone_global_rest(spine).basis.orthonormalized().inverse()

static func _trailing_step(rig: Skeleton3D, avatar_scale: float, weight: float) -> void:
	var left := rig.find_bone("foot_l")
	var thigh := rig.find_bone("thigh_r")
	var calf := rig.find_bone("calf_r")
	var foot := rig.find_bone("foot_r")
	if mini(mini(left, thigh), mini(calf, foot)) < 0: return
	var left_offset := POSE._sole_offset_for_bone(rig, &"foot_l")
	var right_offset := POSE._sole_offset_for_bone(rig, &"foot_r")
	# Align the planted sole to the uphill tangent. The caller places its
	# contact point after this rotation, so the shoe does not slide.
	var forward := Vector3(-1., 1. / 3., 0.).normalized()
	var up := Vector3(1. / 3., 1., 0.).normalized()
	var sole_world := Basis(up.cross(forward).normalized(), up, forward)
	var foot_basis := rig.global_basis.orthonormalized().inverse() * sole_world * left_offset.basis.inverse()
	var parent := rig.get_bone_parent(left)
	var parent_basis := rig.get_bone_global_pose(parent).basis.orthonormalized() if parent >= 0 else Basis.IDENTITY
	var rotation := (parent_basis.inverse() * foot_basis).orthonormalized().get_rotation_quaternion()
	rig.set_bone_pose_rotation(left, rig.get_bone_pose_rotation(left).slerp(rotation, weight))
	var left_sole := rig.get_bone_global_pose(left) * left_offset
	# World direction of the bank is fixed. Scale the displacement with Chibi.
	# The bank is scaled 20× too. These are native character distances, so
	# the trailing sole sits downhill by a real stride rather than a few mm.
	var delta_world := Vector3(.376, .081, -.20) * avatar_scale
	var delta_local := rig.global_basis.inverse() * delta_world
	var right_sole_basis := left_sole.basis.orthonormalized() * Basis(Vector3.RIGHT, .77)
	var right_foot_basis := right_sole_basis * right_offset.basis.inverse()
	var ankle := left_sole.origin + delta_local - right_foot_basis * right_offset.origin
	# A small stretch in the trailing chain keeps the shoes apart even as the
	# left toe reaches forward. It never changes the planted leg.
	var hip := rig.get_bone_global_pose(thigh).origin
	var knee := rig.get_bone_global_pose(calf).origin
	var toe := rig.get_bone_global_pose(foot).origin
	var reach := hip.distance_to(knee) + knee.distance_to(toe)
	if reach > .001:
		var stretch := lerpf(1., clampf(hip.distance_to(ankle) / reach + .015, 1., 1.24), weight)
		rig.set_bone_pose_position(calf, rig.get_bone_pose_position(calf) * stretch)
		rig.set_bone_pose_position(foot, rig.get_bone_pose_position(foot) * stretch)
	_solve(rig, thigh, calf, foot, ankle, _body_frame(rig) * Vector3.BACK, weight, right_foot_basis, true)

static func _guard_arm(rig: Skeleton3D, side: String, weight: float) -> void:
	var upper := rig.find_bone("upperarm" + side)
	var lower := rig.find_bone("lowerarm" + side)
	var hand := rig.find_bone("hand" + side)
	var pelvis := rig.find_bone("pelvis")
	if mini(mini(upper, lower), mini(hand, pelvis)) < 0: return
	var shoulder := rig.get_bone_global_pose(upper).origin
	var elbow := rig.get_bone_global_pose(lower).origin
	var wrist := rig.get_bone_global_pose(hand).origin
	var length := shoulder.distance_to(elbow) + elbow.distance_to(wrist)
	var side_sign := signf(rig.get_bone_global_rest(upper).origin.x - rig.get_bone_global_rest(pelvis).origin.x)
	if length < .001 or is_zero_approx(side_sign): return
	var frame := _body_frame(rig)
	var target := shoulder + frame * Vector3(-side_sign * .27, .24, .85) * length
	_solve(rig, upper, lower, hand, target, frame * Vector3(side_sign * .85, -.65, -.45), weight)

static func _sweep_arm(rig: Skeleton3D, side: String, frame: Basis, phase: float, weight: float) -> void:
	var upper := rig.find_bone("upperarm" + side)
	var lower := rig.find_bone("lowerarm" + side)
	var hand := rig.find_bone("hand" + side)
	var pelvis := rig.find_bone("pelvis")
	if mini(mini(upper, lower), mini(hand, pelvis)) < 0: return
	var shoulder := rig.get_bone_global_pose(upper).origin
	var elbow := rig.get_bone_global_pose(lower).origin
	var wrist := rig.get_bone_global_pose(hand).origin
	var length := shoulder.distance_to(elbow) + elbow.distance_to(wrist)
	var sign_side := signf(rig.get_bone_global_rest(upper).origin.x - rig.get_bone_global_rest(pelvis).origin.x)
	if is_zero_approx(sign_side) or length < .001: return
	var direction := Vector3(sign_side * .68, .12 + .70 * sin(phase), .78 * cos(phase)).normalized()
	var reach := length * (.86 + .07 * cos(phase))
	var target := shoulder + frame * direction * reach
	var pole := frame * Vector3(sign_side * .55, -.75, -.55)
	_solve(rig, upper, lower, hand, target, pole, weight)

static func _solve(rig: Skeleton3D, upper: int, lower: int, tip: int, target: Vector3,
		pole: Vector3, weight: float, tip_basis: Basis = Basis.IDENTITY, override_tip: bool = false) -> void:
	var a := rig.get_bone_pose_rotation(upper)
	var b := rig.get_bone_pose_rotation(lower)
	var c := rig.get_bone_pose_rotation(tip)
	var solved := ShTwoBoneIK.solve_chain(rig.get_bone_global_pose(upper), rig.get_bone_global_pose(lower),
		rig.get_bone_global_pose(tip), target, pole)
	ShTwoBoneIK.apply_chain_to_skeleton(rig, upper, lower, tip, solved, tip_basis, override_tip)
	rig.set_bone_pose_rotation(upper, a.slerp(rig.get_bone_pose_rotation(upper), weight))
	rig.set_bone_pose_rotation(lower, b.slerp(rig.get_bone_pose_rotation(lower), weight))
	rig.set_bone_pose_rotation(tip, c.slerp(rig.get_bone_pose_rotation(tip), weight))

static func _turn(rig: Skeleton3D, name: String, axis: Vector3, angle: float) -> void:
	var bone := rig.find_bone(name)
	if bone < 0: return
	var rest := rig.get_bone_global_rest(bone).basis.orthonormalized().get_rotation_quaternion()
	rig.set_bone_pose_rotation(bone, rig.get_bone_pose_rotation(bone)
		* Quaternion((rest.inverse() * axis).normalized(), angle))
