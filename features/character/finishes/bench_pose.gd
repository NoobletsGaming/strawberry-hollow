extends RefCounted
## Native rig contact for Briar's weaving frame. Call after the base pose from a
## SkeletonModifier3D. The bench frame has +Z toward the standing player and
## +Y up. The shuttle point is the centre of its wooden grip in world space.

const POSE := preload("res://features/character/chibi_pose_preset.gd")
const FACE_CHANNELS := ["LookLeft", "LookRight", "BrowUpL", "BrowUpR", "BrowDownL", "BrowDownR",
	"Happy", "Worried", "Sad", "Surprise"]

## The pelvis moves a little toward the work while both soles stay anchored.
## One hand holds the shuttle and the other braces the front rail. Around the
## middle both hands touch different parts of the handle for the handover.
## The returned distances are measured at the actual palms after solving.
static func apply(rig: Skeleton3D, bench: Transform3D, shuttle_world: Vector3,
		amount: float = 1.0) -> Dictionary:
	if not is_instance_valid(rig) or not is_finite(amount) or amount <= 0.0:
		return {}
	var weight := clampf(amount, 0.0, 1.0)
	var inv := rig.global_transform.affine_inverse()
	var up := (inv.basis * bench.basis.y).normalized()
	var forward := (inv.basis * -bench.basis.z).normalized()
	var right := up.cross(forward).normalized()
	if right.is_zero_approx(): return {}
	var feet: Dictionary = {}
	for side in ["_l", "_r"]:
		var foot := rig.find_bone("foot" + side)
		if foot >= 0: feet[side] = rig.get_bone_global_pose(foot)
	var pelvis := rig.find_bone("pelvis")
	if pelvis < 0: return {}
	var pelvis_pose := rig.get_bone_global_pose(pelvis)
	var point := bench.affine_inverse() * shuttle_world
	var hip_on_bench := bench.affine_inverse() * (rig.global_transform * pelvis_pose.origin)
	var lateral := (inv.basis * bench.basis.x).normalized()
	var sway := clampf((point.x - hip_on_bench.x) * .28, -.065, .065)
	var far := 1.0 - smoothstep(.26, .40, point.z)
	var parent := rig.get_bone_parent(pelvis)
	var parent_basis := rig.get_bone_global_pose(parent).basis.orthonormalized() if parent >= 0 else Basis.IDENTITY
	var move := parent_basis.inverse() * (forward * lerpf(.012, .038, far) + lateral * sway \
		- up * lerpf(.008, .018, far)) * weight
	rig.set_bone_pose_position(pelvis, rig.get_bone_pose_position(pelvis) + move)
	var result: Dictionary = {}
	for side in ["_l", "_r"]:
		if not feet.has(side): continue
		var thigh := rig.find_bone("thigh" + side)
		var calf := rig.find_bone("calf" + side)
		var foot := rig.find_bone("foot" + side)
		if mini(thigh, mini(calf, foot)) < 0: continue
		var old_foot: Transform3D = feet[side]
		# The leading foot steps first, then the trailing foot follows. Each
		# foot lifts clear of the floor during its own part of the crossing.
		var bench_side := signf((bench.affine_inverse() * (rig.global_transform * old_foot.origin)).x \
			- hip_on_bench.x)
		var step := smoothstep(-.32, .18, point.x) if bench_side > 0.0 else smoothstep(-.18, .32, point.x)
		var shift := lerpf(-.075, .075, step) * weight
		var lift := maxf(sin(PI * step) * .025 * weight, sin(PI * weight) * .020)
		var foot_target := old_foot.origin + lateral * shift + up * lift
		var solved := ShTwoBoneIK.solve_chain(rig.get_bone_global_pose(thigh),
			rig.get_bone_global_pose(calf), rig.get_bone_global_pose(foot), foot_target, forward)
		ShTwoBoneIK.apply_chain_to_skeleton(rig, thigh, calf, foot, solved, old_foot.basis, true)
		result[side + "_foot_error"] = rig.get_bone_global_pose(foot).origin.distance_to(foot_target)
	var to_work := inv * shuttle_world - pelvis_pose.origin
	var flat := to_work - up * to_work.dot(up)
	var turn := clampf(forward.signed_angle_to(flat, up), -.24, .24) if not flat.is_zero_approx() else 0.0
	_turn(rig, "spine_01", right, lerpf(.045, .085, far) * weight)
	_turn(rig, "spine_02", right, lerpf(.045, .085, far) * weight)
	_turn(rig, "spine_01", up, turn * .46 * weight)
	_turn(rig, "spine_02", up, turn * .54 * weight)
	# Aim the head after the torso has turned. Bounded neck rotation keeps
	# the eyes on the tool while the raised stance leaves the torso upright.
	var head := rig.find_bone("head")
	if head >= 0:
		var head_pose := rig.get_bone_global_pose(head)
		var head_rest := rig.get_bone_global_rest(head)
		var facing := (head_pose.basis.orthonormalized() * head_rest.basis.orthonormalized().inverse() * forward).normalized()
		var target := inv * shuttle_world - head_pose.origin
		var look_flat := facing - up * facing.dot(up)
		var target_flat := target - up * target.dot(up)
		if not look_flat.is_zero_approx() and not target_flat.is_zero_approx():
			var yaw := clampf(look_flat.signed_angle_to(target_flat, up), -.52, .52)
			_turn(rig, "head", up, yaw * weight)
		var head_turned := rig.get_bone_global_pose(head)
		facing = (head_turned.basis.orthonormalized() * head_rest.basis.orthonormalized().inverse() * forward).normalized()
		var face_pitch := atan2(-facing.dot(up), (facing - up * facing.dot(up)).length())
		var target_pitch := atan2(-target.dot(up), target_flat.length())
		_turn(rig, "head", right, clampf(target_pitch - face_pitch, -.10, .36) * weight)
	for side in ["_l", "_r"]:
		var upper := rig.find_bone("upperarm" + side)
		if upper < 0: continue
		# Determine which side of the bench this hand occupies in the rest pose.
		var rest_world := rig.global_transform * rig.get_bone_global_rest(upper).origin
		var hip_world := rig.global_transform * rig.get_bone_global_rest(pelvis).origin
		var side_sign := signf((bench.affine_inverse().basis * (rest_world - hip_world)).x)
		if is_zero_approx(side_sign): continue
		var grip := smoothstep(-.10, -.02, point.x) if side_sign > 0.0 else 1.0 - smoothstep(.02, .10, point.x)
		# The front rail is 0.377 m from the workshop origin. The palm sits
		# just above its crest, at the same point as the workshop's support.
		var brace := Vector3(side_sign * .1505, .598, .3772)
		# The two palms occupy different lengths of the handle during the handover.
		var shared := 1.0 - smoothstep(.02, .10, absf(point.x))
		var hold := point + Vector3(side_sign * .012, .018, side_sign * .030 * shared)
		var palm := brace.lerp(hold, grip)
		palm.y += .060 * sin(PI * grip)
		var fingers := Vector3(-side_sign * .88, -.38, -.16).normalized()
		var brace_forward := Vector3(-side_sign * .09, -.12, -.99).normalized()
		var palm_forward := brace_forward.slerp(fingers, grip).normalized()
		var palm_up := Vector3.UP
		var frame := ShTwoBoneIK.basis_from_forward_up(palm_forward, palm_up)
		var world_frame := bench.basis.orthonormalized() * frame
		var rig_frame := rig.global_basis.orthonormalized().inverse() * world_frame
		var pole := (inv.basis * bench.basis * Vector3(side_sign * .78, -.78, .38)).normalized()
		var error := _hand(rig, side, inv * (bench * palm), rig_frame, pole, weight)
		_curl(rig, side, lerpf(.15, .90, grip) * weight)
		result[side + "_error"] = error
		result[side + "_grip"] = grip
	return result

## Native horizontal eye shapes finish the small amount of gaze left after the
## head turn. The head supplies the downward look. Call after any named face
## expression, and release these channels when leaving the bench.
static func apply_face(face: Node, rig: Skeleton3D, bench: Transform3D, shuttle_world: Vector3,
		amount: float = 1.0) -> void:
	if not is_instance_valid(face) or not face.has_method("set_control") or not is_instance_valid(rig): return
	var head := rig.find_bone("head")
	if head < 0: return
	var inv := rig.global_transform.affine_inverse()
	var up := (inv.basis * bench.basis.y).normalized()
	var forward := (inv.basis * -bench.basis.z).normalized()
	var posed := rig.get_bone_global_pose(head).basis.orthonormalized()
	var rest := rig.get_bone_global_rest(head).basis.orthonormalized()
	var facing := (posed * rest.inverse() * forward).normalized()
	var target := inv * shuttle_world - rig.get_bone_global_pose(head).origin
	facing -= up * facing.dot(up)
	target -= up * target.dot(up)
	var angle := facing.signed_angle_to(target, up) if not facing.is_zero_approx() and not target.is_zero_approx() else 0.0
	var weight := clampf(amount, 0.0, 1.0)
	var gaze := clampf(angle * .58, -.25, .25) * weight
	var values := {"LookLeft": maxf(gaze, 0.0), "LookRight": maxf(-gaze, 0.0),
		"BrowUpL": .045 * weight, "BrowUpR": .045 * weight,
		"BrowDownL": .07 * weight, "BrowDownR": .07 * weight,
		"Happy": .06 * weight, "Worried": .04 * weight, "Sad": 0.0, "Surprise": 0.0}
	for channel in FACE_CHANNELS:
		face.call("set_control", channel, float(values[channel]))

static func release_face(face: Node) -> void:
	if not is_instance_valid(face) or not face.has_method("clear_control"): return
	for channel in FACE_CHANNELS:
		face.call("clear_control", channel)

static func _turn(rig: Skeleton3D, name: String, axis: Vector3, angle: float) -> void:
	var bone := rig.find_bone(name)
	if bone < 0 or axis.is_zero_approx(): return
	var rest := rig.get_bone_global_rest(bone).basis.orthonormalized().get_rotation_quaternion()
	rig.set_bone_pose_rotation(bone, rig.get_bone_pose_rotation(bone) * Quaternion((rest.inverse() * axis).normalized(), angle))

static func _hand(rig: Skeleton3D, side: String, palm: Vector3, frame: Basis, pole: Vector3, amount: float) -> float:
	var upper := rig.find_bone("upperarm" + side)
	var lower := rig.find_bone("lowerarm" + side)
	var hand := rig.find_bone("hand" + side)
	if mini(upper, mini(lower, hand)) < 0: return INF
	var offset := POSE.station_palm_offset(rig, StringName("hand" + side))
	var hand_basis := (frame * offset.basis.inverse()).orthonormalized()
	var wrist := palm - hand_basis * offset.origin
	var a := rig.get_bone_global_pose(upper)
	var b := rig.get_bone_global_pose(lower)
	var c := rig.get_bone_global_pose(hand)
	var reach := a.origin.distance_to(b.origin) + b.origin.distance_to(c.origin)
	if reach < .001: return INF
	var old_upper := rig.get_bone_pose_rotation(upper)
	var old_lower := rig.get_bone_pose_rotation(lower)
	var old_hand := rig.get_bone_pose_rotation(hand)
	var old_pos := rig.get_bone_pose_position(upper)
	var solved := ShTwoBoneIK.solve_chain(a, b, c, wrist, pole, reach * .10)
	ShTwoBoneIK.apply_chain_to_skeleton(rig, upper, lower, hand, solved, hand_basis, true)
	rig.set_bone_pose_rotation(upper, old_upper.slerp(rig.get_bone_pose_rotation(upper), amount))
	rig.set_bone_pose_rotation(lower, old_lower.slerp(rig.get_bone_pose_rotation(lower), amount))
	rig.set_bone_pose_rotation(hand, old_hand.slerp(rig.get_bone_pose_rotation(hand), amount))
	rig.set_bone_pose_position(upper, old_pos.lerp(rig.get_bone_pose_position(upper), amount))
	return (rig.get_bone_global_pose(hand) * offset).origin.distance_to(palm)

static func _curl(rig: Skeleton3D, side: String, amount: float) -> void:
	var hand := rig.find_bone("hand" + side)
	if hand < 0: return
	var palm := -(rig.get_bone_global_rest(hand) * POSE.station_palm_offset(rig, StringName("hand" + side))).basis.y.normalized()
	for digit in ["index", "middle", "ring", "pinky"]:
		for joint in range(1, 4):
			var bone := rig.find_bone("hand%s_%s_%02d" % [side, digit, joint])
			var prev := rig.find_bone("hand%s_%s_%02d" % [side, digit, maxi(1, joint - 1)])
			var next := rig.find_bone("hand%s_%s_%02d" % [side, digit, joint + 1])
			if bone < 0 or prev < 0: continue
			var dir := rig.get_bone_global_rest(next).origin - rig.get_bone_global_rest(bone).origin if next >= 0 \
				else rig.get_bone_global_rest(bone).origin - rig.get_bone_global_rest(prev).origin
			var axis := dir.cross(palm).normalized()
			if axis.is_zero_approx(): continue
			var basis := rig.get_bone_global_rest(bone).basis.orthonormalized()
			var local_axis := (basis.inverse() * axis).normalized()
			var bend: float = [.65, .83, .48][joint - 1] * amount
			rig.set_bone_pose_rotation(bone, rig.get_bone_pose_rotation(bone) * Quaternion(local_axis, bend))
