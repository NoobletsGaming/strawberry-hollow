extends "res://features/hollow/council/gestures/standing.gd"
## Layer the task over the live locomotion pose. Chibi's two soles keep
## their original world contacts even on the deepest scoop.
const FLAX := preload("res://features/hollow/moss/labour/thread.gd")

var left_grip: Node3D
var right_grip: Node3D
var thread: FLAX
var work := Vector3.ZERO
var crouch := 0.0
var lift := 0.0
var pinch := 0.0
var tension := 0.0
var twist := 0.0
var giggle := 0.0
var cup := 0.0
var fold := 0.0
var timed := 0.0


func _squat(rig: Skeleton3D) -> void:
	var hips := rig.find_bone("pelvis")
	if hips < 0:
		return
	var parent := rig.get_bone_parent(hips)
	var offset := Vector3(0.0, -0.174, -0.047) * crouch
	var shift := offset
	if parent >= 0:
		shift = rig.get_bone_global_pose(parent).basis.inverse() * offset
	rig.set_bone_pose_position(hips, rig.get_bone_pose_position(hips) + shift)
	for side in ["_l", "_r"]:
		var thigh := rig.find_bone("thigh" + side)
		var shin := rig.find_bone("calf" + side)
		var foot := rig.find_bone("foot" + side)
		if mini(thigh, mini(shin, foot)) < 0:
			continue
		var boot := rig.get_bone_global_pose(foot)
		var outward := 0.32 if side == "_l" else -0.32
		var solution := ShTwoBoneIK.solve_chain(rig.get_bone_global_pose(thigh),
			rig.get_bone_global_pose(shin), boot, boot.origin - offset, Vector3(outward, 0, 1))
		ShTwoBoneIK.apply_chain_to_skeleton(rig, thigh, shin, foot, solution, boot.basis, true)


func _process_modification_with_delta(_delta: float) -> void:
	if not is_instance_valid(meeting) or not is_instance_valid(thread):
		return
	if tension < 0.01:
		thread.hide()
	if weight < 0.001:
		return
	var rig := get_skeleton()
	var head := rig.find_bone("head")
	if head < 0:
		return
	if absf(step_arc) > 0.03:
		_step(rig, "_l", step_arc > 0.0)
		_step(rig, "_r", step_arc < 0.0)
	if crouch > 0.001:
		_squat(rig)
	var to_eye := rig.to_local(focus) - rig.get_bone_global_pose(head).origin - Vector3.UP * 0.13
	var turn := clampf(atan2(to_eye.x, to_eye.z), -1.14, 1.14) * weight
	var pitch := clampf(atan2(-to_eye.y, Vector2(to_eye.x, to_eye.z).length()), -0.37, 0.55) * weight
	var bow := 0.60 * crouch - 0.105 * lift + breath + 0.09 * giggle + 0.23 * fold
	var reach := 1.0 - lift * 0.83
	meeting._turn(rig, "spine_01", Vector3.RIGHT, bow * 0.72)
	meeting._turn(rig, "spine_02", Vector3.RIGHT, bow * 0.28)
	meeting._turn(rig, "spine_01", Vector3.UP, turn * 0.25 * reach)
	meeting._turn(rig, "spine_02", Vector3.BACK, tip * 0.24)
	meeting._turn(rig, "head", Vector3.UP, turn * 0.67)
	meeting._turn(rig, "head", Vector3.RIGHT, pitch - bow * 0.70 + nod)
	meeting._turn(rig, "head", Vector3.BACK, tip)
	clasp = maxf(pinch, cup)
	for side in ["_l", "_r"]:
		var left: bool = side == "_l"
		var sign_x := 1.0 if left else -1.0
		if lift > 0.001:
			var marker := left_grip if left else right_grip
			if is_instance_valid(marker):
				var held := rig.to_local(marker.global_position)
				_hand(rig, side, held, Vector3(-0.32 * sign_x, 0.11, 1.0),
					Vector3.UP, sign_x, lift)
		if pinch > 0.001:
			var at := rig.to_local(work)
			var aim := Vector3(clampf(at.x * 0.32, -0.072, 0.072) + sign_x * 0.076,
				clampf(at.y, 0.12, 0.59), clampf(at.z, 0.12, 0.36))
			# One palm holds the crossing. The other traces the loop and draws it tight.
			if not left:
				aim += Vector3(0.072 * sin(twist), 0.063 * cos(twist) + 0.04 * tension,
					-0.115 * tension)
			else:
				aim.y += 0.028 * sin(twist + 1.32)
			_hand(rig, side, aim, Vector3(-0.31 * sign_x, -0.21, 1.0),
				Vector3(-sign_x, -0.38, 0.07), sign_x, pinch * (0.88 if left else 1.0))
		if cup > 0.001:
			var chin := rig.get_bone_global_pose(head).origin
			var near_lip := chin + Vector3(-0.067, 0.005 + 0.009 * giggle, 0.171)
			var near_ribs := chin + Vector3(0.065, -0.143, 0.123)
			_hand(rig, side, near_ribs if left else near_lip, Vector3(-0.48 * sign_x, 0.88, 0.16),
				Vector3.FORWARD, sign_x, cup * (0.74 if left else 1.0))
	if tension >= 0.01 and _palms.has("_r"):
		var hand := rig.find_bone("hand_r")
		var palm: Transform3D = _palms["_r"]
		var start := rig.to_global(rig.get_bone_global_pose(hand) * palm.origin)
		var loop := Vector3(0.025 * cos(twist), -0.17, 0.072 * sin(twist)) * (1.0 - tension)
		thread.draw_end(start, work, loop, smoothstep(0.01, 0.34, tension), true)
