extends RefCounted
## The same facial controls are used in the pose preview and the shutter shot.

const FACE := preload("res://features/character/hero_face.gd")
const SOLVER := preload("res://features/act_opening/seated_chibi.gd")
const IK := preload("res://addons/sh_character/pose/sh_two_bone_ik.gd")
const RIG_PROFILE := preload("res://features/character/chibi_pose_preset.gd")
const CHANNELS := ["Happy", "BrowUpL", "Blink", "BlinkL", "BlinkR", "OO", "LookLeft"]
const BLINK_STATE := &"photo_blink_before"

## Preview and shutter share a lens, including the space left for the sheet.
static func frame_camera(camera: Camera3D, area: Vector2) -> void:
	if area.x < area.y * 1.1:
		camera.global_position = Vector3(0, 1.3, 10.5)
		camera.fov = 54.0
		camera.look_at(Vector3(0, 0.35, 3.5))
	else:
		camera.global_position = Vector3(0, 1.10, 7.25)
		camera.fov = 46.0
		camera.look_at(Vector3(0.30, 0.55, 3.5))
	camera.make_current()

static func apply_face(actor: Node, pose: StringName, weight: float = 1.0) -> void:
	if not is_instance_valid(actor):
		return
	var face := actor.get_node_or_null("HeroFace") as FACE
	if face == null:
		return
	# Hold a deliberate expression through the shutter, even if an ordinary
	# blink began just before the pose. Restore the timer when play resumes.
	if not face.has_meta(BLINK_STATE):
		face.set_meta(BLINK_STATE, face.automatic_blink)
	face.automatic_blink = false
	var w := clampf(weight, 0.0, 1.0)
	for channel: String in CHANNELS:
		face.set_control(channel, 0.0)
	if pose == &"silly":
		# One eye closes while the lips round. The other eye stays on the lens.
		face.set_control("Happy", 0.42 * w)
		face.set_control("BrowUpL", 0.62 * w)
		face.set_control("BlinkR", 0.92 * w)
		face.set_control("OO", 0.48 * w)
		face.set_control("LookLeft", 0.12 * w)
	else:
		face.set_control("Happy", 0.88 * w)
	face.advance_face(0.0)

static func clear_face(actor: Node) -> void:
	if not is_instance_valid(actor):
		return
	var face := actor.get_node_or_null("HeroFace") as FACE
	if face == null:
		return
	for channel: String in CHANNELS:
		face.clear_control(channel)
	if face.has_meta(BLINK_STATE):
		face.automatic_blink = bool(face.get_meta(BLINK_STATE))
		face.remove_meta(BLINK_STATE)
	face.advance_face(0.0)

## Leave the index and middle fingers extended beside the head.
static func pose_bunny_hand(rig: Skeleton3D, weight: float) -> void:
	if rig == null or weight <= 0.0:
		return
	var hand := rig.find_bone("hand_r")
	if hand < 0:
		return
	var palm := rig.get_bone_global_pose(hand) * RIG_PROFILE.station_palm_offset(rig, &"hand_r")
	var inward := palm.basis.y.normalized()
	for digit: String in ["ring", "pinky", "thumb"]:
		var joints := 2 if digit == "thumb" else 3
		for joint in joints:
			var name := "hand_r_%s_%02d" % [digit, joint + 1]
			var bone := rig.find_bone(name)
			var neighbor := rig.find_bone("hand_r_%s_%02d" % [digit,
				joint + 2 if joint < joints - 1 else joint])
			if bone < 0 or neighbor < 0:
				continue
			var pose := rig.get_bone_global_pose(bone)
			var direction := (rig.get_bone_global_pose(neighbor).origin - pose.origin).normalized()
			if joint == joints - 1:
				direction = -direction
			var axis := pose.basis.inverse() * direction.cross(inward).normalized()
			if axis.length_squared() < 0.5:
				continue
			var degrees: float = [22.0, 32.0][joint] if digit == "thumb" else [45.0, 52.0, 32.0][joint]
			var bend := Quaternion(axis.normalized(), deg_to_rad(degrees) * clampf(weight, 0.0, 1.0))
			rig.set_bone_pose_rotation(bone, (rig.get_bone_pose_rotation(bone) * bend).normalized())
	# Spread the two extended fingers in the plane of the palm.
	var index := rig.find_bone("hand_r_index_01")
	var middle := rig.find_bone("hand_r_middle_01")
	var tip := rig.find_bone("hand_r_index_03")
	if mini(index, mini(middle, tip)) < 0:
		return
	var base := rig.get_bone_global_pose(index).origin
	var along := rig.get_bone_global_pose(tip).origin - base
	var across := base - rig.get_bone_global_pose(middle).origin
	var normal := along.cross(across).normalized()
	if normal.length_squared() < 0.5:
		return
	for finger: int in [index, middle]:
		var local_axis := rig.get_bone_global_pose(finger).basis.inverse() * normal
		var spread := deg_to_rad(16.0 if finger == index else -16.0) * clampf(weight, 0.0, 1.0)
		var rotation := Quaternion(local_axis.normalized(), spread)
		rig.set_bone_pose_rotation(finger, (rig.get_bone_pose_rotation(finger) * rotation).normalized())

## Aim at the lens, then place the palms beside the head with a bent elbow.
static func pose_hands(rig: Skeleton3D, camera: Camera3D, pose: StringName, weight: float) -> void:
	if rig == null or weight <= 0.0:
		return
	var w := clampf(weight, 0.0, 1.0)
	var solver := SOLVER.new()
	solver.look_at(rig, camera.global_position, 0.65 * w)
	var head := rig.find_bone("head")
	if head < 0 or pose == &"smile":
		return
	var head_pose := rig.get_bone_global_pose(head)
	if pose == &"bunny":
		_photo_palm(rig, head_pose, "r", Vector3(0.22, 0.12, 0.14), w)
		pose_bunny_hand(rig, w)
	elif pose == &"silly":
		_photo_palm(rig, head_pose, "r", Vector3(0.22, -0.035, 0.15), w * 0.90)
		_photo_palm(rig, head_pose, "l", Vector3(-0.22, -0.035, 0.15), w * 0.70)

static func _photo_palm(rig: Skeleton3D, head: Transform3D, side: String,
		palm_in_head: Vector3, weight: float) -> void:
	var upper := rig.find_bone("upperarm_" + side)
	var lower := rig.find_bone("lowerarm_" + side)
	var hand := rig.find_bone("hand_" + side)
	if upper < 0 or lower < 0 or hand < 0:
		return
	var old_upper := rig.get_bone_pose_rotation(upper)
	var old_lower := rig.get_bone_pose_rotation(lower)
	var old_hand := rig.get_bone_pose_rotation(hand)
	var shoulder_at := rig.get_bone_global_pose(upper).origin
	# The imported head frame can differ from the rig's left/right convention.
	# Choose the side from the actual shoulder in that frame.
	var head_side := (head.basis.inverse() * (shoulder_at - head.origin)).x
	if absf(head_side) > 0.001:
		palm_in_head.x = absf(palm_in_head.x) * signf(head_side)
	# Lift the shoulder a little before reaching beside the large hair silhouette.
	var clavicle := rig.find_bone("clavicle_" + side)
	if clavicle >= 0:
		var collar := rig.get_bone_global_pose(clavicle)
		var shoulder := rig.get_bone_global_pose(upper).origin
		var source_axis := (shoulder - collar.origin).normalized()
		var raised_axis := (shoulder - collar.origin + Vector3.UP * 0.045).normalized()
		var turn := Quaternion(source_axis, raised_axis)
		var local := (collar.basis.inverse() * Basis(turn) * collar.basis).orthonormalized().get_rotation_quaternion()
		rig.set_bone_pose_rotation(clavicle, rig.get_bone_pose_rotation(clavicle) *
			Quaternion.IDENTITY.slerp(local, weight))
	var palm := head * palm_in_head
	var sign_x := signf(shoulder_at.x - head.origin.x)
	var fingers := (head.basis * Vector3(sign_x * 0.12, 0.98, 0.10)).normalized()
	var front := (head.basis * Vector3.BACK).normalized()
	var offset := RIG_PROFILE.station_palm_offset(rig, StringName("hand_" + side))
	var palm_basis := IK.basis_from_forward_up(fingers, front)
	var wrist_basis := (palm_basis * offset.basis.inverse()).orthonormalized()
	var wrist := palm - wrist_basis * offset.origin
	var solved := IK.solve_chain(rig.get_bone_global_pose(upper), rig.get_bone_global_pose(lower),
		rig.get_bone_global_pose(hand), wrist, Vector3(sign_x * 0.70, -0.65, -0.35))
	IK.apply_chain_to_skeleton(rig, upper, lower, hand, solved, wrist_basis, true)
	if weight < 1.0:
		rig.set_bone_pose_rotation(upper, old_upper.slerp(rig.get_bone_pose_rotation(upper), weight))
		rig.set_bone_pose_rotation(lower, old_lower.slerp(rig.get_bone_pose_rotation(lower), weight))
		rig.set_bone_pose_rotation(hand, old_hand.slerp(rig.get_bone_pose_rotation(hand), weight))
