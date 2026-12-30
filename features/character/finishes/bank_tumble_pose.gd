extends RefCounted
## Optional animation offsets for the bank. Apply after the base walk pose and
## before the existing palm and left-sole anchors. All targets are in rig space.

const POSE := preload("res://features/character/chibi_pose_preset.gd")

# Directions in the unposed body frame. Each hand follows its own arc from
# the failed step, past the face, and out to catch the landing. The points
# specify direction and fraction of arm reach, not joint rotations.
# Her right sleeve flares out as the heel slips. The wrist dips toward
# the dirt, then leads the hand upwards just before the root takes her weight.
const SLIDE_REACH := [
	[.10, Vector3(-.56, -.79, .20), .82],
	[.39, Vector3(-.88, -.18, .52), .88],
	[.59, Vector3(-.90, -.32, .22), .94],
	[.86, Vector3(-.72, -.65, -.22), .95],
	[1.07, Vector3(-.69, -.64, -.14), .92],
	[1.29, Vector3(-.54, -.79, .28), .94],
	[1.55, Vector3(-.58, -.42, -.25), .93],
]
const LEFT_REACH := [
	[3.62, Vector3(.90, .18, -.25), .91],
	[3.92, Vector3(.66, .76, .28), .94],
	[4.22, Vector3(.35, .50, .83), .64],
	[4.64, Vector3(.31, .32, .94), .58],
	[4.94, Vector3(.78, .12, .62), .85],
	[5.24, Vector3(.94, .15, .21), .93],
	[5.56, Vector3(.76, .25, .43), .80],
	[6.15, Vector3(.57, -.13, .80), .77],
	[6.78, Vector3(.80, -.49, .26), .92],
	[7.32, Vector3(.43, -.24, .60), .67],
]
const RIGHT_REACH := [
	[3.62, Vector3(-.73, -.11, -.62), .90],
	[3.98, Vector3(-.89, .27, -.13), .94],
	[4.35, Vector3(-.32, .40, .85), .61],
	[4.69, Vector3(-.39, .31, .89), .62],
	[5.03, Vector3(-.80, .21, .60), .85],
	[5.32, Vector3(-.91, .11, .24), .93],
	[5.78, Vector3(-.76, .04, .52), .82],
	[6.41, Vector3(-.72, -.26, .46), .86],
	[6.94, Vector3(-.79, -.54, .12), .92],
	[7.43, Vector3(-.42, -.23, .58), .66],
]

static func apply(rig: Skeleton3D, t: float, avatar_scale: float) -> void:
	if not is_instance_valid(rig): return
	# The trailing leg folds as the other shoe skates down the bank.
	var slide := smoothstep(.10, .55, t) * (1. - smoothstep(1.33, 1.80, t))
	if slide > 0.:
		# A single startled kick. The heel trails the knee and the toe
		# follows it down, just as the free arm starts to reach.
		var knee := smoothstep(.41, .73, t) - smoothstep(.73, 1.18, t)
		var flick := smoothstep(.57, .89, t) - smoothstep(.89, 1.32, t)
		_turn(rig, "thigh_r", Vector3.RIGHT, -.28 * slide - .31 * knee)
		_turn(rig, "calf_r", Vector3.RIGHT, .82 * slide - .24 * flick)
		_turn(rig, "foot_r", Vector3.RIGHT, .19 * slide + .19 * flick)
		_turn(rig, "head", Vector3.UP, -.113 * (smoothstep(.71, 1.17, t) - smoothstep(1.17, 1.72, t)))
		# The eyes find the root first. The chin follows as the palm swings
		# forward, then lifts again just before she takes her weight.
		var follow := smoothstep(.94, 1.19, t) * (1. - smoothstep(1.31, 1.71, t))
		_turn(rig, "head", Vector3.RIGHT, .15 * follow)
	# The free hand stays above the hip while the other catches the root.
	var guard := smoothstep(.25, .72, t) * (1. - smoothstep(2.60, 3.08, t))
	if guard > 0.:
		_guard_arm(rig, "_l", guard, smoothstep(.58, 1.06, t) - smoothstep(1.06, 1.64, t))
	var sweep := smoothstep(.08, .38, t) * (1. - smoothstep(1.46, 1.80, t))
	if sweep > 0.:
		_gesture(rig, "_r", _body_frame(rig), SLIDE_REACH, t, sweep)
	# The left sole remains the caller's anchor. This target is relative to it,
	# so the subsequent body correction preserves the separation of the shoes.
	var step := smoothstep(2.85, 3.32, t) * (1. - smoothstep(3.49, 3.66, t))
	if step > 0.:
		_trailing_step(rig, avatar_scale, step)
	# Tuck the leading knee first, then the trailing knee. Unfold at different
	# times so the shoes clear the head and the body can arrest its rotation.
	var left_tuck := smoothstep(3.79, 4.23, t) * (1. - smoothstep(4.64, 5.12, t))
	var right_tuck := smoothstep(3.94, 4.40, t) * (1. - smoothstep(4.73, 5.18, t))
	_turn(rig, "thigh_l", Vector3.RIGHT, -1.06 * left_tuck)
	_turn(rig, "calf_l", Vector3.RIGHT, 1.30 * left_tuck)
	_turn(rig, "foot_l", Vector3.RIGHT, .22 * left_tuck)
	_turn(rig, "thigh_r", Vector3.RIGHT, -.70 * right_tuck)
	_turn(rig, "calf_r", Vector3.RIGHT, .91 * right_tuck)
	_turn(rig, "foot_r", Vector3.RIGHT, .18 * right_tuck)
	var tuck := maxf(left_tuck, right_tuck)
	_turn(rig, "spine_01", Vector3.RIGHT, .25 * tuck)
	_turn(rig, "spine_02", Vector3.RIGHT, .17 * tuck)
	_turn(rig, "head", Vector3.RIGHT, .20 * tuck)
	# Shoulder, spine and knees absorb the landing in sequence. This pose
	# continues through the first recoil before she rolls into a seated pose.
	var impact := smoothstep(4.98, 5.32, t) * (1. - smoothstep(5.49, 5.99, t))
	_turn(rig, "thigh_l", Vector3.RIGHT, -.20 * impact)
	_turn(rig, "thigh_r", Vector3.RIGHT, -.13 * impact)
	_turn(rig, "calf_l", Vector3.RIGHT, .25 * impact)
	_turn(rig, "calf_r", Vector3.RIGHT, .17 * impact)
	_turn(rig, "spine_01", Vector3.RIGHT, .17 * impact)
	_turn(rig, "spine_02", Vector3.RIGHT, .12 * impact)
	_turn(rig, "head", Vector3.RIGHT, -.15 * impact)
	# Solve the hands after the torso. The same arcs continue into recovery.
	var gesture := smoothstep(3.61, 3.83, t) * (1. - smoothstep(7.04, 7.55, t))
	if gesture > 0.:
		var frame := _body_frame(rig)
		_gesture(rig, "_l", frame, LEFT_REACH, t, gesture)
		_gesture(rig, "_r", frame, RIGHT_REACH, t, gesture)
	# The wrists extend as the palms turn out to absorb the impact. Apply
	# this after IK so the fingers move without shifting the wrist joints.
	var brace := smoothstep(4.86, 5.24, t) * (1. - smoothstep(5.58, 6.20, t))
	if brace > 0.:
		_turn(rig, "hand_l", Vector3.RIGHT, .25 * brace)
		_turn(rig, "hand_r", Vector3.RIGHT, .32 * brace)
		_turn(rig, "hand_l", Vector3.FORWARD, -.09 * brace)
		_turn(rig, "hand_r", Vector3.FORWARD, .09 * brace)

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
	solve_limb(rig, thigh, calf, foot, ankle, _body_frame(rig) * Vector3.BACK, weight, right_foot_basis, true)

static func _guard_arm(rig: Skeleton3D, side: String, weight: float, recoil: float) -> void:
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
	var target := shoulder + frame * Vector3(side_sign * (-.27 + .18 * recoil),
		.24 + .19 * recoil, .85 - .17 * recoil) * length
	solve_limb(rig, upper, lower, hand, target, frame * Vector3(side_sign * .85, -.65, -.45), weight)

static func _gesture(rig: Skeleton3D, side: String, frame: Basis, keys: Array, t: float, weight: float) -> void:
	var direction: Vector3 = keys[0][1]
	var reach: float = keys[0][2]
	for i in range(1, keys.size()):
		var a: Array = keys[i - 1]
		var b: Array = keys[i]
		if t > float(b[0]):
			direction = b[1]
			reach = b[2]
			continue
		var span := float(b[0]) - float(a[0])
		var u := clampf((t - float(a[0])) / span, 0., 1.)
		var before: Array = keys[maxi(0, i - 2)]
		var after: Array = keys[mini(keys.size() - 1, i + 1)]
		var va: Vector3 = a[1]
		var vb: Vector3 = b[1]
		var ma: Vector3 = (vb - (before[1] as Vector3)) / (float(b[0]) - float(before[0]))
		var mb: Vector3 = ((after[1] as Vector3) - va) / (float(after[0]) - float(a[0]))
		# Hermite tangents carry the hand through each beat without stopping.
		var u2 := u * u
		var u3 := u2 * u
		direction = (va * (2.*u3 - 3.*u2 + 1.) + ma * span * (u3 - 2.*u2 + u) \
			+ vb * (-2.*u3 + 3.*u2) + mb * span * (u3 - u2)).normalized()
		reach = lerpf(float(a[2]), float(b[2]), smoothstep(0., 1., u))
		break
	_reach_arm(rig, side, frame, direction, reach, weight)

static func _reach_arm(rig: Skeleton3D, side: String, frame: Basis, direction: Vector3, reach: float, weight: float) -> void:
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
	var target := shoulder + frame * direction * length * reach
	var pole := frame * Vector3(sign_side * .55, -.75, -.55)
	solve_limb(rig, upper, lower, hand, target, pole, weight)

static func solve_limb(rig: Skeleton3D, upper: int, lower: int, tip: int, target: Vector3,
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
