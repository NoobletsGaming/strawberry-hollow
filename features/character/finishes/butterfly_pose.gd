extends RefCounted
## Chibi's held breath and pointing gesture. Apply after the base pose, on the
## native skeleton. +Z in the rig's rest frame is the direction Chibi faces.
## The butterfly is supplied in world space. The actor transform is unchanged.

const POSE := preload("res://features/character/chibi_pose_preset.gd")

static func apply(rig: Skeleton3D, time: float, fly_world: Vector3, turn_radians: float = -PI / 2.) -> void:
	if not is_instance_valid(rig) or not is_finite(time) or not fly_world.is_finite() or not is_finite(turn_radians): return
	var weight := smoothstep(.12, .76, time) * (1. - smoothstep(2.94, 3.20, time))
	var head := rig.find_bone("head")
	var chest := rig.find_bone("spine_02")
	if head < 0 or chest < 0: return
	var point := smoothstep(2.13, 2.40, time)
	# Shift the torso over the planted feet before solving the arms. The head
	# follows the visitor while the facial controls remain untouched.
	_shift_weight(rig, point * weight)
	_turn_steps(rig, time, turn_radians)
	if weight <= 0.: return
	_protract_shoulder(rig, "_l", point * weight)
	var fly := rig.global_transform.affine_inverse() * fly_world
	_aim_head(rig, head, fly, point * weight)
	var body := (rig.get_bone_global_pose(chest).basis.orthonormalized()
		* rig.get_bone_global_rest(chest).basis.orthonormalized().inverse())
	var right := body * Vector3.RIGHT
	var up := body * Vector3.UP
	var forward := body * Vector3.BACK
	var head_pos := rig.get_bone_global_pose(head).origin
	for side: String in ["_l", "_r"]:
		var upper := rig.find_bone("upperarm" + side)
		var lower := rig.find_bone("lowerarm" + side)
		var hand := rig.find_bone("hand" + side)
		if mini(upper, mini(lower, hand)) < 0: continue
		var shoulder := rig.get_bone_global_pose(upper).origin
		var elbow := rig.get_bone_global_pose(lower).origin
		var wrist := rig.get_bone_global_pose(hand).origin
		var reach := shoulder.distance_to(elbow) + elbow.distance_to(wrist)
		if reach < .001: continue
		var sign_side := signf(rig.get_bone_global_rest(upper).origin.x)
		if is_zero_approx(sign_side): continue
		# One hand hovers below the cheek while the other settles at the chest.
		# The stagger leaves her face and the butterfly visible during the pause.
		var near_cheek := side == "_l"
		var breath_palm := head_pos + Vector3.RIGHT * (sign_side * (.205 if near_cheek else .175)) \
			+ Vector3.UP * (-.015 if near_cheek else -.125) + Vector3.BACK * (.16 if near_cheek else .145)
		var breath_dir := (Vector3.UP * .85 + Vector3.BACK * .46 - Vector3.RIGHT * sign_side * .12).normalized()
		var breath_normal := (-Vector3.RIGHT * sign_side + Vector3.BACK * .48).normalized()
		var breath_frame := ShTwoBoneIK.basis_from_forward_up(breath_dir, breath_normal)
		var palm := breath_palm
		var frame := breath_frame
		if side == "_l":
			# Extend from the posed shoulder. Positioning the palm directly in
			# front of the shoulder leaves the wrist short and folds the elbow.
			# Use the rig's rest-facing axis here. A tilted animated chest axis
			# otherwise sends the wrist down through the scarf.
			var reach_dir := (Vector3.BACK * .77 + Vector3.RIGHT * sign_side * .10 + Vector3.UP * .63).normalized()
			var pointing_wrist := shoulder + reach_dir * reach * .98
			var aim := (fly - pointing_wrist).normalized()
			if aim.is_zero_approx(): aim = Vector3.BACK
			aim = (aim * .80 + reach_dir * .20).normalized()
			var index_up := (Vector3.UP - Vector3.RIGHT * sign_side * .08).normalized()
			var point_frame := _index_frame(rig, side, aim, index_up)
			var pointing_palm := _palm_at_wrist(rig, side, pointing_wrist, point_frame)
			aim = (fly - pointing_palm).normalized()
			if not aim.is_zero_approx():
				point_frame = _index_frame(rig, side, (aim * .80 + reach_dir * .20).normalized(), index_up)
				pointing_palm = _palm_at_wrist(rig, side, pointing_wrist, point_frame)
			palm = breath_palm.lerp(pointing_palm, point)
			# Travel outside the cheek, below the chin, during the reach.
			palm += (Vector3.RIGHT * (sign_side * .018) - Vector3.UP * .025) * sin(PI * point)
			frame = Basis(breath_frame.get_rotation_quaternion().slerp(
				point_frame.get_rotation_quaternion(), point))
		else:
			# The free arm opens behind her to balance the reach.
			var back_dir := (-Vector3.BACK * .52 + Vector3.RIGHT * sign_side * .24 - Vector3.UP * .82).normalized()
			var back_wrist := shoulder + back_dir * reach * .93
			var back_frame := ShTwoBoneIK.basis_from_forward_up(
				back_dir, -Vector3.RIGHT * sign_side)
			var back_palm := _palm_at_wrist(rig, side, back_wrist, back_frame)
			palm = breath_palm.lerp(back_palm, point)
			frame = Basis(breath_frame.get_rotation_quaternion().slerp(back_frame.get_rotation_quaternion(), point))
		var pole := (right * (sign_side * .92) - up * .68 - forward * .40).normalized()
		_hand(rig, side, palm, frame, pole, weight)
		var relax := 1. - point + (.60 * point if side == "_r" else 0.)
		_digits(rig, side, point if side == "_l" else 0., relax, weight)

## The visual pivot turns with the approach. Each foot takes its own step,
## and the other stays at its world heading. The rear heel then rolls over the
## planted toe as she reaches. All targets are in the native skeleton frame.
static func _turn_steps(rig: Skeleton3D, time: float, turn: float) -> void:
	if time <= .04 or time >= 3.19: return
	var pelvis := rig.find_bone("pelvis")
	if pelvis < 0: return
	var root_turn := smoothstep(.04, .81, time) - smoothstep(2.68, 3.19, time)
	var first := smoothstep(.08, .39, time) - smoothstep(2.94, 3.17, time)
	var second := smoothstep(.39, .74, time) - smoothstep(2.71, 2.95, time)
	var first_air := _step_air(time, .08, .39) + _step_air(time, 2.94, 3.17)
	var second_air := _step_air(time, .39, .74) + _step_air(time, 2.71, 2.95)
	var heel := smoothstep(2.13, 2.40, time) * (1. - smoothstep(2.72, 3.06, time))
	var first_side := "_r" if turn <= 0. else "_l"
	var second_side := "_l" if turn <= 0. else "_r"
	var bend := clampf(maxf(absf(first - root_turn), absf(second - root_turn)) * absf(turn) / 1.1, 0., 1.)
	if bend < .00001 and first_air + second_air + heel < .00001: return
	var targets: Dictionary = {}
	for side: String in ["_l", "_r"]:
		var foot := rig.find_bone("foot" + side)
		var thigh := rig.find_bone("thigh" + side)
		var calf := rig.find_bone("calf" + side)
		if mini(foot, mini(thigh, calf)) < 0: continue
		var target := rig.get_bone_global_pose(foot)
		var phase := first if side == first_side else second
		var air := first_air if side == first_side else second_air
		var swivel := Basis(Vector3.UP, turn * (phase - root_turn))
		target = Transform3D(swivel * target.basis, swivel * target.origin + Vector3.UP * (.042 * air))
		if heel > 0.:
			var rest := rig.get_bone_global_rest(foot)
			var toe_local := rest.affine_inverse() * Vector3(rest.origin.x, 0., POSE.SOLE_TOE_Z)
			var toe := target * toe_local
			if side == "_r":
				# Her free leg draws back as she leans toward the butterfly.
				# The toe points down without rolling the sole inward.
				toe += (-Vector3.BACK * .135 + Vector3.UP * .024) * heel
				target.basis = Basis(swivel * Vector3.RIGHT, .72 * heel) * target.basis
			else:
				# Level the supporting sole while keeping its heading and toe in place.
				var forward := (target * rest.affine_inverse()).basis * Vector3.BACK
				forward.y = 0.
				if forward.length_squared() > .00001:
					var level := Basis(Vector3.UP, atan2(forward.x, forward.z)) * rest.basis.orthonormalized()
					target.basis = target.basis.orthonormalized().slerp(level, heel)
					# Level the supporting sole without erasing a turning step's lift.
					var step_lift := .042 * air
					toe.y = lerpf(toe.y - step_lift, 0., heel) + step_lift
			target.origin = toe - target.basis * toe_local
		targets[side] = target
	var support_sign := -1. if first_side == "_r" else 1.
	var shift := Vector3(support_sign * (.012 * (first_air - second_air) + .006 * heel),
		-.021 * bend - .004 * heel, 0.)
	var parent := rig.get_bone_parent(pelvis)
	var basis := rig.get_bone_global_pose(parent).basis.orthonormalized() if parent >= 0 else Basis.IDENTITY
	rig.set_bone_pose_position(pelvis, rig.get_bone_pose_position(pelvis) + basis.inverse() * shift)
	for side: String in ["_l", "_r"]:
		if not targets.has(side): continue
		var thigh := rig.find_bone("thigh" + side)
		var calf := rig.find_bone("calf" + side)
		var foot := rig.find_bone("foot" + side)
		var target: Transform3D = targets[side]
		var solved := ShTwoBoneIK.solve_chain(rig.get_bone_global_pose(thigh), rig.get_bone_global_pose(calf),
			rig.get_bone_global_pose(foot), target.origin, Vector3.BACK)
		ShTwoBoneIK.apply_chain_to_skeleton(rig, thigh, calf, foot, solved, target.basis, true)

static func _step_air(time: float, start: float, end: float) -> float:
	if time <= start or time >= end: return 0.
	return sin(PI * smoothstep(start, end, time))

static func _index_frame(rig: Skeleton3D, side: String, aim: Vector3, up_hint: Vector3) -> Basis:
	var frame := ShTwoBoneIK.basis_from_forward_up(aim, up_hint)
	var hand := rig.find_bone("hand" + side)
	var base := rig.find_bone("hand" + side + "_index_01")
	var index := rig.find_bone("hand" + side + "_index_03")
	var prev := rig.find_bone("hand" + side + "_index_02")
	var pinky := rig.find_bone("hand" + side + "_pinky_01")
	if mini(mini(hand, base), mini(mini(index, prev), pinky)) < 0: return frame
	# Roll the hand so the index is on its upper edge. Aligning only the wrist
	# direction leaves a foreshortened fist when viewed from her side.
	var direction := (rig.get_bone_global_rest(index).origin - rig.get_bone_global_rest(prev).origin).normalized()
	var across := (rig.get_bone_global_rest(base).origin - rig.get_bone_global_rest(pinky).origin).normalized()
	var source := ShTwoBoneIK.basis_from_forward_up(direction, across)
	var hand_basis := frame * source.inverse() * rig.get_bone_global_rest(hand).basis.orthonormalized()
	var offset := POSE.station_palm_offset(rig, StringName("hand" + side))
	return (hand_basis * offset.basis).orthonormalized()

static func _protract_shoulder(rig: Skeleton3D, side: String, amount: float) -> void:
	if amount <= 0.: return
	var clavicle := rig.find_bone("clavicle" + side)
	var upper := rig.find_bone("upperarm" + side)
	if clavicle < 0 or upper < 0: return
	var pose := rig.get_bone_global_pose(clavicle)
	var direction := (rig.get_bone_global_pose(upper).origin - pose.origin).normalized()
	if direction.is_zero_approx(): return
	var desired := (direction + Vector3.BACK * .55 + Vector3.UP * .40).normalized()
	var angle := direction.angle_to(desired)
	if angle < .0001: return
	var turn := Quaternion.IDENTITY.slerp(ShTwoBoneIK.quaternion_from_to(direction, desired),
		minf(1., .50 / angle) * amount)
	var parent := rig.get_bone_parent(clavicle)
	var basis := rig.get_bone_global_pose(parent).basis.orthonormalized() if parent >= 0 else Basis.IDENTITY
	var local := (basis.inverse() * Basis(turn) * pose.basis.orthonormalized()).orthonormalized()
	rig.set_bone_pose_rotation(clavicle, local.get_rotation_quaternion())

static func _aim_head(rig: Skeleton3D, head: int, fly: Vector3, amount: float) -> void:
	if amount <= 0.: return
	var pose := rig.get_bone_global_pose(head)
	var rest := rig.get_bone_global_rest(head)
	var facing := (pose.basis.orthonormalized() * rest.basis.orthonormalized().inverse() * Vector3.BACK).normalized()
	var target := (fly - pose.origin).normalized()
	if target.is_zero_approx(): return
	var angle := facing.angle_to(target)
	if angle < .0001: return
	var turn := Quaternion.IDENTITY.slerp(ShTwoBoneIK.quaternion_from_to(facing, target),
		minf(1., .40 / angle) * amount)
	var parent := rig.get_bone_parent(head)
	var basis := rig.get_bone_global_pose(parent).basis.orthonormalized() if parent >= 0 else Basis.IDENTITY
	var local := (basis.inverse() * Basis(turn) * pose.basis.orthonormalized()).orthonormalized()
	rig.set_bone_pose_rotation(head, local.get_rotation_quaternion())

static func _palm_at_wrist(rig: Skeleton3D, side: String, wrist: Vector3, frame: Basis) -> Vector3:
	var offset := POSE.station_palm_offset(rig, StringName("hand" + side))
	return wrist + frame * offset.basis.inverse() * offset.origin

static func _shift_weight(rig: Skeleton3D, amount: float) -> void:
	if amount <= 0.: return
	var pelvis := rig.find_bone("pelvis")
	if pelvis < 0: return
	var feet: Dictionary = {}
	for side: String in ["_l", "_r"]:
		var foot := rig.find_bone("foot" + side)
		if foot >= 0: feet[side] = rig.get_bone_global_pose(foot)
	var parent := rig.get_bone_parent(pelvis)
	var basis := rig.get_bone_global_pose(parent).basis.orthonormalized() if parent >= 0 else Basis.IDENTITY
	var shift := Vector3(.010, -.024, .037) * amount
	rig.set_bone_pose_position(pelvis, rig.get_bone_pose_position(pelvis) + basis.inverse() * shift)
	_turn(rig, "spine_01", Vector3.RIGHT, .090 * amount)
	_turn(rig, "spine_02", Vector3.RIGHT, .055 * amount)
	_turn(rig, "spine_01", Vector3.UP, .055 * amount)
	for side: String in ["_l", "_r"]:
		if not feet.has(side): continue
		var thigh := rig.find_bone("thigh" + side)
		var calf := rig.find_bone("calf" + side)
		var foot := rig.find_bone("foot" + side)
		if mini(thigh, mini(calf, foot)) < 0: continue
		var target: Transform3D = feet[side]
		var solved := ShTwoBoneIK.solve_chain(rig.get_bone_global_pose(thigh),
			rig.get_bone_global_pose(calf), rig.get_bone_global_pose(foot), target.origin, Vector3.BACK)
		ShTwoBoneIK.apply_chain_to_skeleton(rig, thigh, calf, foot, solved, target.basis, true)

static func _turn(rig: Skeleton3D, label: String, axis: Vector3, angle: float) -> void:
	var bone := rig.find_bone(label)
	if bone < 0: return
	var rest := rig.get_bone_global_rest(bone).basis.orthonormalized().get_rotation_quaternion()
	rig.set_bone_pose_rotation(bone, rig.get_bone_pose_rotation(bone) * Quaternion((rest.inverse() * axis).normalized(), angle))

static func _hand(rig: Skeleton3D, side: String, palm: Vector3, frame: Basis, pole: Vector3, weight: float) -> void:
	var upper := rig.find_bone("upperarm" + side)
	var lower := rig.find_bone("lowerarm" + side)
	var hand := rig.find_bone("hand" + side)
	var offset := POSE.station_palm_offset(rig, StringName("hand" + side))
	var hand_basis := (frame * offset.basis.inverse()).orthonormalized()
	var target := palm - hand_basis * offset.origin
	var a := rig.get_bone_global_pose(upper)
	var b := rig.get_bone_global_pose(lower)
	var c := rig.get_bone_global_pose(hand)
	var old_upper := rig.get_bone_pose_rotation(upper)
	var old_lower := rig.get_bone_pose_rotation(lower)
	var old_hand := rig.get_bone_pose_rotation(hand)
	# Small clavicle reach only. Unreachable points remain at the arm's limit.
	var solved := ShTwoBoneIK.solve_chain(a, b, c, target, pole, .008)
	var old_pos := rig.get_bone_pose_position(upper)
	ShTwoBoneIK.apply_chain_to_skeleton(rig, upper, lower, hand, solved, hand_basis, true)
	rig.set_bone_pose_rotation(upper, old_upper.slerp(rig.get_bone_pose_rotation(upper), weight))
	rig.set_bone_pose_rotation(lower, old_lower.slerp(rig.get_bone_pose_rotation(lower), weight))
	rig.set_bone_pose_rotation(hand, old_hand.slerp(rig.get_bone_pose_rotation(hand), weight))
	rig.set_bone_pose_position(upper, old_pos.lerp(rig.get_bone_pose_position(upper), weight))

static func _digits(rig: Skeleton3D, side: String, point: float, hold: float, weight: float) -> void:
	var hand := rig.find_bone("hand" + side)
	if hand < 0: return
	var palm := -(rig.get_bone_global_rest(hand)
		* POSE.station_palm_offset(rig, StringName("hand" + side))).basis.y.normalized()
	for digit: String in ["index", "middle", "ring", "pinky"]:
		for joint in range(1, 4):
			var bone := rig.find_bone("hand%s_%s_%02d" % [side, digit, joint])
			var prev := rig.find_bone("hand%s_%s_%02d" % [side, digit, maxi(1, joint - 1)])
			var next := rig.find_bone("hand%s_%s_%02d" % [side, digit, joint + 1])
			if bone < 0 or prev < 0: continue
			var rest := rig.get_bone_global_rest(bone)
			if digit == "index" and point > 0.:
				var neutral := rig.get_bone_rest(bone).basis.orthonormalized().get_rotation_quaternion()
				rig.set_bone_pose_rotation(bone, rig.get_bone_pose_rotation(bone).slerp(neutral, point * weight))
				continue
			var dir := rig.get_bone_global_rest(next).origin - rest.origin if next >= 0 \
				else rest.origin - rig.get_bone_global_rest(prev).origin
			var axis := (rest.basis.orthonormalized().inverse() * dir.cross(palm)).normalized()
			if axis.is_zero_approx(): continue
			var bend: float = lerpf(lerpf(.12, .22, hold), .78, point) * [.66, .90, .52][joint - 1] * weight
			if digit == "index": bend *= 1. - point
			rig.set_bone_pose_rotation(bone, rig.get_bone_pose_rotation(bone) * Quaternion(axis, bend))
	# The thumb rests against the folded fingers during the point. Its bend
	# crosses the palm, unlike the four fingers' mostly parallel curls.
	var pinky := rig.find_bone("hand" + side + "_pinky_01")
	var thumb := rig.find_bone("hand" + side + "_thumb_01")
	if pinky < 0 or thumb < 0: return
	var thumb_in := (rig.get_bone_global_rest(pinky).origin - rig.get_bone_global_rest(thumb).origin).normalized()
	for joint in range(1, 4):
		var bone := rig.find_bone("hand" + side + "_thumb_%02d" % joint)
		var prev := rig.find_bone("hand" + side + "_thumb_%02d" % maxi(1, joint - 1))
		var next := rig.find_bone("hand" + side + "_thumb_%02d" % (joint + 1))
		if bone < 0 or prev < 0: continue
		var rest := rig.get_bone_global_rest(bone)
		var dir := rig.get_bone_global_rest(next).origin - rest.origin if next >= 0 \
			else rest.origin - rig.get_bone_global_rest(prev).origin
		var axis := (rest.basis.orthonormalized().inverse() * dir.cross(thumb_in)).normalized()
		if axis.is_zero_approx(): continue
		var bend: float = [.32, .38, .20][joint - 1] * (point + .40 * hold) * weight
		rig.set_bone_pose_rotation(bone, rig.get_bone_pose_rotation(bone) * Quaternion(axis, bend))
