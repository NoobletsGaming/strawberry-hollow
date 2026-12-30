extends RefCounted
## Shared presentation for Chibi in the seated opening scenes.

const Outfit := preload("res://features/act_opening/chibi_outfit.gd")
const Shapes := preload("res://features/act_opening/ride_shapes.gd")
const HeroFaceScript := preload("res://features/character/hero_face.gd")
const PosePreset := preload("res://features/character/chibi_pose_preset.gd")
const TwoBoneIK := preload("res://addons/sh_character/pose/sh_two_bone_ik.gd")

const SEATED_BONES := [
	"thigh_l", "calf_l", "foot_l", "thigh_r", "calf_r", "foot_r",
	"upperarm_l", "lowerarm_l", "hand_l", "upperarm_r", "lowerarm_r", "hand_r",
	"spine_01", "neck_01", "head",
]

var _face: HeroFaceScript
var _face_values := Vector3(-1, -1, -1)
var _sitting: Dictionary[int, Quaternion] = {}

func face() -> HeroFaceScript:
	return _face


func setup(actor: Node3D, model: Node3D, rig: Skeleton3D, tuck_feet := false) -> void:
	Outfit.hide_adventure_gear(model)
	_face = HeroFaceScript.new()
	_face.name = "HeroFace"
	actor.add_child(_face)
	_face.automatic_blink = false
	_face.transition_seconds = 0.0
	_face.set_process(false)
	_face.bind(model)
	_face_values = Vector3(-1, -1, -1)
	if rig == null:
		return
	_cache_seated_pose(rig, tuck_feet)
	# The travelling model has its native knitted socks and rolled cuffs. An
	# extra solid oval would cover their texture and the shape of the toes.
	if tuck_feet:
		return
	for side in ["_l", "_r"]:
		var idx := rig.find_bone("foot" + side)
		if idx < 0:
			continue
		var socket := BoneAttachment3D.new()
		rig.add_child(socket)
		socket.bone_name = "foot" + side
		var sock := Shapes.oval(socket, Vector3.ZERO, Vector3.ONE, Color("#e8dfc9"))
		var rest := rig.get_bone_global_rest(idx)
		sock.transform = rest.affine_inverse() * Transform3D(Basis.IDENTITY, rest.origin + Vector3(0, -0.018, 0.038))
		sock.scale = Vector3(0.105, 0.078, 0.185)


func update_face(happy: float, worried: float, time: float) -> void:
	if _face == null:
		return
	# A short, repeatable blink follows the scene clock, including when seeking.
	var blink := 1.0 - smoothstep(0.0, 0.09, absf(fposmod(time + 0.4, 5.7) - 2.1))
	var values := Vector3(happy, worried, blink)
	if values.is_equal_approx(_face_values):
		return
	_face_values = values
	_face.set_control("Happy", happy)
	_face.set_control("Worried", worried)
	_face.set_control("Blink", blink)
	_face.advance_face(0.0)


## Blend the seated pose over the caller's current pose, including a walk cycle.
func pose(rig: Skeleton3D, seated: float = 1.0, lean: float = 0.0) -> void:
	if rig == null or seated <= 0.0:
		return
	for idx in _sitting:
		var rotation := _sitting[idx]
		if seated < 1.0:
			rotation = rig.get_bone_pose_rotation(idx).slerp(rotation, seated)
		rig.set_bone_pose_rotation(idx, rotation)
	# Follow a reach with the chest while keeping the hips planted.
	if lean > 0.0:
		var spine := rig.find_bone("spine_01")
		var bend := Quaternion(Vector3.RIGHT, deg_to_rad(6.0) * lean * seated)
		rig.set_bone_pose_rotation(spine, _sitting[spine] * bend)

## Tuck the socks up as Chibi clears the car's high sill. The knees retain
## their current bend plane and each sole keeps its authored orientation.
func lift_feet(rig: Skeleton3D, height: float) -> void:
	if not rig or height <= 0.0:
		return
	var up := rig.global_basis.inverse() * Vector3.UP * height
	for side: String in ["_l", "_r"]:
		var thigh := rig.find_bone("thigh" + side)
		var calf := rig.find_bone("calf" + side)
		var foot := rig.find_bone("foot" + side)
		if mini(thigh, mini(calf, foot)) < 0:
			continue
		var hip := rig.get_bone_global_pose(thigh)
		var knee := rig.get_bone_global_pose(calf)
		var ankle := rig.get_bone_global_pose(foot)
		var pole := (knee.origin - hip.origin).normalized()
		var leg := TwoBoneIK.solve_chain(hip, knee, ankle, ankle.origin + up, pole)
		TwoBoneIK.apply_chain_to_skeleton(rig, thigh, calf, foot, leg, ankle.basis.orthonormalized(), true)


## Solve the lap and leg targets once in skeleton space, where Chibi faces +Z.
func _cache_seated_pose(rig: Skeleton3D, tuck_feet := false) -> void:
	_sitting.clear()
	rig.reset_bone_poses()
	for side in ["_l", "_r"]:
		var sign_x := 1.0 if side == "_l" else -1.0
		var thigh := rig.find_bone("thigh" + side)
		var calf := rig.find_bone("calf" + side)
		var foot := rig.find_bone("foot" + side)
		if thigh >= 0 and calf >= 0 and foot >= 0:
			var hip_pose := rig.get_bone_global_pose(thigh)
			var knee_pose := rig.get_bone_global_pose(calf)
			var foot_pose := rig.get_bone_global_pose(foot)
			var length := hip_pose.origin.distance_to(knee_pose.origin) + knee_pose.origin.distance_to(foot_pose.origin)
			# At lunch the feet hang over the stool. In the car, Chibi tucks
			# her uneven socks onto the cushion and lifts her knees a little.
			var ankle := hip_pose.origin + Vector3(sign_x * 0.045, -0.56, 0.55) * length
			var pole := Vector3(sign_x * 0.07, 0, 1)
			if tuck_feet:
				# Rest one heel a little farther out. The old high fold buried
				# both socks under the sweater and pushed the knees into the cuffs.
				ankle = hip_pose.origin + Vector3(sign_x * 0.16, 0.027,
					0.86 if side == "_l" else 0.78) * length
				pole = Vector3(sign_x * 0.48, 0.90, 1.0)
			var leg := TwoBoneIK.solve_chain(hip_pose, knee_pose, foot_pose, ankle, pole)
			var sole_basis := rig.get_bone_global_rest(foot).basis.orthonormalized()
			TwoBoneIK.apply_chain_to_skeleton(rig, thigh, calf, foot, leg, sole_basis, true)
		var upper := rig.find_bone("upperarm" + side)
		var lower := rig.find_bone("lowerarm" + side)
		var hand := rig.find_bone("hand" + side)
		if upper < 0 or lower < 0 or hand < 0:
			continue
		var shoulder := rig.get_bone_global_pose(upper).origin
		var elbow := rig.get_bone_global_pose(lower).origin
		var wrist := rig.get_bone_global_pose(hand).origin
		var arm_length := shoulder.distance_to(elbow) + elbow.distance_to(wrist)
		var lap_wrist := shoulder + Vector3(-sign_x * 0.16, -0.80, 0.47) * arm_length
		var palm := PosePreset.station_palm_offset(rig, StringName("hand" + side))
		var fingers := Vector3(0, -0.18, 1)
		if tuck_feet:
			lap_wrist = shoulder + Vector3(-sign_x * 0.19, -0.54, 0.63) * arm_length
			fingers = Vector3(0, -0.40, 1)
		_solve_arm(rig, upper, lower, hand, sign_x, lap_wrist, _hand_basis(fingers, palm))
	for bone: String in SEATED_BONES:
		var idx := rig.find_bone(bone)
		if idx >= 0:
			_sitting[idx] = rig.get_bone_pose_rotation(idx)
	rig.reset_bone_poses()


## Point the head toward a world-space target, sharing the turn with the neck.
func look_at(rig: Skeleton3D, target: Vector3, weight: float = 1.0) -> void:
	if rig == null or weight <= 0.0:
		return
	var head := rig.find_bone("head")
	if head < 0:
		return
	var head_pose := rig.get_bone_global_pose(head)
	var head_basis := head_pose.basis.orthonormalized()
	var direction := head_basis.inverse() * (rig.to_local(target) - head_pose.origin)
	if direction.length_squared() < 0.000001:
		return
	var yaw := clampf(atan2(direction.x, direction.z), deg_to_rad(-72), deg_to_rad(72))
	var pitch := clampf(-atan2(direction.y, Vector2(direction.x, direction.z).length()), deg_to_rad(-28), deg_to_rad(32))
	var turn := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
	var delta := (head_basis * turn * head_basis.inverse()).get_rotation_quaternion()
	var goal_basis := Basis(Quaternion.IDENTITY.slerp(delta, clampf(weight, 0.0, 1.0))) * head_basis
	var neck := rig.find_bone("neck_01")
	if neck >= 0:
		var neck_basis := rig.get_bone_global_pose(neck).basis.orthonormalized()
		var neck_turn := Basis(Quaternion.IDENTITY.slerp(delta, clampf(weight, 0.0, 1.0) * 0.35))
		_set_global_basis(rig, neck, neck_turn * neck_basis)
	_set_global_basis(rig, head, goal_basis)


## Reach a world-space palm target while keeping the elbow outside the body.
func reach(rig: Skeleton3D, hand: String, target: Vector3, weight: float = 1.0) -> void:
	if rig == null or weight <= 0.0 or hand not in ["hand_l", "hand_r"]:
		return
	var side := "_l" if hand == "hand_l" else "_r"
	var upper := rig.find_bone("upperarm" + side)
	var lower := rig.find_bone("lowerarm" + side)
	var tip := rig.find_bone(hand)
	if upper < 0 or lower < 0 or tip < 0:
		return
	var previous_upper := rig.get_bone_pose_rotation(upper)
	var previous_lower := rig.get_bone_pose_rotation(lower)
	var previous_tip := rig.get_bone_pose_rotation(tip)
	var shoulder := rig.get_bone_global_pose(upper).origin
	var palm := rig.to_local(target)
	# Keep an unreachable target in the forward half of the shoulder's space.
	palm.z = maxf(palm.z, shoulder.z + 0.015)
	var direction := (palm - shoulder).normalized()
	var forward := Vector3(direction.x, clampf(direction.y * 0.35, -0.55, 0.2), maxf(direction.z, 0.15)).normalized()
	var offset := PosePreset.station_palm_offset(rig, StringName(hand))
	var hand_basis := _hand_basis(forward, offset)
	var wrist := palm - hand_basis * offset.origin
	_solve_arm(rig, upper, lower, tip, 1.0 if side == "_l" else -1.0, wrist, hand_basis)
	var amount := clampf(weight, 0.0, 1.0)
	if amount < 1.0:
		rig.set_bone_pose_rotation(upper, previous_upper.slerp(rig.get_bone_pose_rotation(upper), amount))
		rig.set_bone_pose_rotation(lower, previous_lower.slerp(rig.get_bone_pose_rotation(lower), amount))
		rig.set_bone_pose_rotation(tip, previous_tip.slerp(rig.get_bone_pose_rotation(tip), amount))

## Trace a point on the table with the index finger while the other fingers curl.
func trace_index(rig: Skeleton3D, target: Vector3, weight: float) -> void:
	if rig == null or weight <= 0.0:
		return
	var upper := rig.find_bone("upperarm_l")
	var lower := rig.find_bone("lowerarm_l")
	var hand := rig.find_bone("hand_l")
	if mini(upper, mini(lower, hand)) < 0:
		return
	var before: Array[Quaternion] = [rig.get_bone_pose_rotation(upper),
		rig.get_bone_pose_rotation(lower), rig.get_bone_pose_rotation(hand)]
	var hand_pose := rig.get_bone_global_pose(hand)
	var tip_offset := hand_pose.affine_inverse() * finger_tip_local(rig, "l", "index")
	var shoulder := rig.get_bone_global_pose(upper).origin
	var goal := rig.to_local(target)
	var forward := goal - shoulder
	forward.y = 0.0
	if forward.length_squared() < 0.0001:
		forward = Vector3.BACK
	var palm := PosePreset.station_palm_offset(rig, &"hand_l")
	var basis := (TwoBoneIK.basis_from_forward_up(forward, Vector3.DOWN) * palm.basis.inverse()).orthonormalized()
	var wrist := goal - basis * tip_offset
	_solve_arm(rig, upper, lower, hand, 1.0, wrist, basis)
	var w := clampf(weight, 0.0, 1.0)
	for i in 3:
		var bone: int = [upper, lower, hand][i]
		rig.set_bone_pose_rotation(bone, before[i].slerp(rig.get_bone_pose_rotation(bone), w))
	var inward := (rig.get_bone_global_pose(hand) * palm).basis.y.normalized()
	for digit: String in ["middle", "ring", "pinky", "thumb"]:
		var joints := 2 if digit == "thumb" else 3
		for joint in joints:
			var joint_bone := rig.find_bone("hand_l_%s_%02d" % [digit, joint + 1])
			var neighbor := rig.find_bone("hand_l_%s_%02d" % [digit,
				joint + 2 if joint < joints - 1 else joint])
			if mini(joint_bone, neighbor) < 0:
				continue
			var pose := rig.get_bone_global_pose(joint_bone)
			var direction := (rig.get_bone_global_pose(neighbor).origin - pose.origin).normalized()
			if joint == joints - 1:
				direction = -direction
			var axis := pose.basis.inverse() * direction.cross(inward).normalized()
			if axis.length_squared() < 0.5:
				continue
			var angle: float = deg_to_rad(26.0 if digit == "thumb" else [42.0, 50.0, 30.0][joint]) * w
			rig.set_bone_pose_rotation(joint_bone, (rig.get_bone_pose_rotation(joint_bone) * Quaternion(axis.normalized(), angle)).normalized())

## The distal joint ends just inside the fingertip mesh.
static func finger_tip_local(rig: Skeleton3D, side: String, digit: String) -> Vector3:
	var last := rig.find_bone("hand_%s_%s_03" % [side, digit])
	var previous := rig.find_bone("hand_%s_%s_02" % [side, digit])
	if mini(last, previous) < 0:
		return Vector3.ZERO
	var tip := rig.get_bone_global_pose(last).origin
	var before := rig.get_bone_global_pose(previous).origin
	return tip + (tip - before).normalized() * 0.014


func _solve_arm(rig: Skeleton3D, upper: int, lower: int, hand: int, sign_x: float,
		wrist: Vector3, hand_basis: Basis) -> void:
	var solved := TwoBoneIK.solve_chain(
		rig.get_bone_global_pose(upper), rig.get_bone_global_pose(lower), rig.get_bone_global_pose(hand),
		wrist, Vector3(sign_x * 0.70, -0.65, -0.35)
	)
	TwoBoneIK.apply_chain_to_skeleton(rig, upper, lower, hand, solved, hand_basis, true)


func _hand_basis(forward: Vector3, palm_offset: Transform3D) -> Basis:
	var palm_basis := TwoBoneIK.basis_from_forward_up(forward, Vector3.UP)
	return (palm_basis * palm_offset.basis.inverse()).orthonormalized()


func _set_global_basis(rig: Skeleton3D, bone: int, basis: Basis) -> void:
	var parent := rig.get_bone_parent(bone)
	var parent_basis := rig.get_bone_global_pose(parent).basis.orthonormalized() if parent >= 0 else Basis.IDENTITY
	rig.set_bone_pose_rotation(bone, (parent_basis.inverse() * basis).orthonormalized().get_rotation_quaternion())
