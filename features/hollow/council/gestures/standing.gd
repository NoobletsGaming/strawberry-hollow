extends SkeletonModifier3D
## Keep the ordinary gait while braking, then settle with small turning
## steps. After the turn only the shoulders, face and hands need to act.
var meeting: Node
var focus := Vector3.ZERO
var mitten := Vector3.ZERO
var weight := 0.0
var shy := 0.0
var clasp := 0.0
var release := 0.0
var touch := 0.0
var open := 0.0
var nod := 0.0
var breath := 0.0
var tip := 0.0
var step_arc := 0.0
var step_phase := 0.0
var _palms := {}


func _process_modification_with_delta(_delta: float) -> void:
	if weight < 0.001 or not is_instance_valid(meeting):
		return
	var rig := get_skeleton()
	if absf(step_arc) > 0.035:
		_step(rig, "_l", step_arc > 0.0)
		_step(rig, "_r", step_arc < 0.0)
	var head := rig.find_bone("head")
	if head < 0:
		return
	var point := rig.to_local(focus)
	var delta_eye := point - rig.get_bone_global_pose(head).origin - Vector3.UP * 0.14
	var yaw := clampf(atan2(delta_eye.x, delta_eye.z), -1.36, 1.36)
	var pitch := clampf(atan2(-delta_eye.y, Vector2(delta_eye.x, delta_eye.z).length()), -0.30, 0.47)
	# Keep the shoulder close enough for the mitten while looking down.
	# At this scale even a few centimetres of twist can open a visible gap.
	var twist := yaw * weight * (1.0 - 0.78 * touch)
	meeting._turn(rig, "spine_01", Vector3.UP, twist * 0.21)
	meeting._turn(rig, "spine_02", Vector3.UP, twist * 0.12)
	meeting._turn(rig, "spine_01", Vector3.RIGHT, (0.11 * shy + breath + 0.21 * nod) * weight)
	meeting._turn(rig, "head", Vector3.UP, yaw * (0.64 + 0.12 * touch) * weight)
	meeting._turn(rig, "head", Vector3.RIGHT, (pitch * 0.87 + 0.10 * shy + nod) * weight)
	meeting._turn(rig, "head", Vector3.BACK, tip * weight)
	# Hold the soft ribbing, then undo the near hand first. Follow the real
	# cuffs instead of hard-coding the height of the ledge or the runner.
	var left := rig.find_bone("upperarm_l")
	var right := rig.find_bone("upperarm_r")
	if left < 0 or right < 0:
		return
	var neck := (rig.get_bone_global_pose(left).origin + rig.get_bone_global_pose(right).origin) * 0.5
	for side in ["_l", "_r"]:
		var near_hand: bool = side == "_l"
		var sign_x := 1.0 if near_hand else -1.0
		var target := neck + Vector3(0.059 * sign_x, -0.019 + breath * 0.42, 0.146)
		var fingers := Vector3(-0.37 * sign_x, 0.93, 0.08)
		var normal := Vector3(0.0, 0.0, -1.0)
		var grip := clasp
		if near_hand:
			var meet := rig.to_local(mitten + Vector3(0.009, 0.011, 0.0))
			target = target.lerp(meet, release)
			target += Vector3(0.02, -0.044, 0.037) * sin(release * PI)
			fingers = fingers.lerp(Vector3(0.85, -0.47, 0.35), release)
			normal = normal.lerp(Vector3(-0.44, -0.81, 0.16), release)
			grip = maxf(clasp, touch)
		else:
			target = target.lerp(neck + Vector3(-0.194, -0.073, 0.203), open)
			fingers = fingers.lerp(Vector3(-0.21, 0.28, 0.96), open)
			normal = normal.lerp(Vector3.UP, open)
			grip = maxf(grip, open)
		_hand(rig, side, target, fingers, normal, sign_x, grip * weight)


func _step(rig: Skeleton3D, side: String, first: bool) -> void:
	var hip := rig.find_bone("thigh" + side)
	var knee := rig.find_bone("calf" + side)
	var foot := rig.find_bone("foot" + side)
	if mini(hip, mini(knee, foot)) < 0:
		return
	# Each boot pivots while lifted. Subtract the simultaneous body turn
	# to leave the other boot planted until it takes the second step.
	var phase := clampf(step_phase * 2.0 - (0.0 if first else 1.0), 0.0, 1.0)
	var shift := smoothstep(0.04, 0.96, step_phase)
	var turn := Basis(Vector3.UP, step_arc * (smoothstep(0.0, 1.0, phase) - shift))
	var lift := sin(PI * phase) * 0.032 * smoothstep(0.02, 0.56, absf(step_arc))
	var boot := rig.get_bone_global_pose(foot)
	var target := turn * boot.origin + Vector3.UP * lift
	var solved := ShTwoBoneIK.solve_chain(rig.get_bone_global_pose(hip),
		rig.get_bone_global_pose(knee), boot, target, turn * Vector3.BACK)
	ShTwoBoneIK.apply_chain_to_skeleton(rig, hip, knee, foot, solved, turn * boot.basis, true)


func _hand(rig: Skeleton3D, side: String, target: Vector3, fingers: Vector3, normal: Vector3,
		sign_x: float, amount: float) -> void:
	if amount < 0.001:
		return
	var upper := rig.find_bone("upperarm" + side)
	var lower := rig.find_bone("lowerarm" + side)
	var hand := rig.find_bone("hand" + side)
	if mini(upper, mini(lower, hand)) < 0:
		return
	if not _palms.has(side):
		_palms[side] = ChibiPosePreset.station_palm_offset(rig, StringName("hand" + side))
	var palm: Transform3D = _palms[side]
	var axes := ShTwoBoneIK.basis_from_forward_up(fingers, normal) * palm.basis.inverse()
	var solution := ShTwoBoneIK.solve_chain(rig.get_bone_global_pose(upper),
		rig.get_bone_global_pose(lower), rig.get_bone_global_pose(hand), target - axes * palm.origin,
		Vector3(0.62 * sign_x, -0.97, -0.33), 0.014 * amount)
	var bones := [upper, lower, hand]
	var old := [rig.get_bone_pose_rotation(upper), rig.get_bone_pose_rotation(lower),
		rig.get_bone_pose_rotation(hand)]
	ShTwoBoneIK.apply_chain_to_skeleton(rig, upper, lower, hand, solution, axes, true)
	for i in 3:
		rig.set_bone_pose_rotation(bones[i], old[i].slerp(rig.get_bone_pose_rotation(bones[i]), amount))
	var curl := amount * (0.12 + 0.20 * clasp + 0.08 * touch)
	for digit in ["index", "middle", "ring", "pinky"]:
		for joint in 2:
			var bone := rig.find_bone("hand%s_%s_%02d" % [side, digit, joint + 1])
			if bone >= 0:
				rig.set_bone_pose_rotation(bone, rig.get_bone_pose_rotation(bone) * Quaternion(Vector3.RIGHT, curl))
