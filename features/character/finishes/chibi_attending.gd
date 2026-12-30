extends RefCounted
## Story-only acting layered after the base pose. Time is supplied by the
## conversation, so pauses, replays and seeks do not change the performance.
## Free mode adds an idle only after the actor has actually settled.

const POSE := preload("res://features/character/chibi_pose_preset.gd")
const FACE_CHANNELS := ["Happy", "Worried", "Sad", "Surprise", "BrowUpL", "BrowUpR",
	"BrowDownL", "BrowDownR", "LookLeft", "LookRight"]

## `elapsed` is time in this mode, `cue_age` is time since the last meaningful
## line or event, and `settled` is uninterrupted time standing still. Optional
## gear flags avoid touching a scarf or goggles that are not being worn.
static func sample(mode: StringName, elapsed: float, tone: StringName = &"neutral",
		cue_age: float = -1., settled: float = 0., options: Dictionary = {}) -> Dictionary:
	var result := {"mode": mode, "weight": 0., "yaw": 0., "pitch": 0., "roll": 0.,
		"gaze": 0., "idle": &"none", "idle_weight": 0., "face": {}}
	if not is_finite(elapsed) or not is_finite(cue_age) or not is_finite(settled): return result
	var t := maxf(0., elapsed)
	var variation := float(options.get("variation", 0.))
	if not is_finite(variation): variation = 0.
	if mode in [&"listen", &"speak"]:
		var weight := smoothstep(0., .28, t)
		result.weight = weight
		result.pitch = sin(t * 2.1 + variation) * .008 * weight
		result.roll = sin(t * 1.4 + variation) * .006 * weight
		if mode == &"speak": return result
		# Each response begins on a spoken beat and settles without looping.
		var age := maxf(0., cue_age)
		var pulse := (smoothstep(.04, .24, age) * (1. - smoothstep(.72, 1.38, age))
			* weight) if cue_age >= 0. else 0.
		var nod := sin(PI * smoothstep(.10, .72, age)) * weight if cue_age >= 0. else 0.
		var face: Dictionary = {}
		match tone:
			&"surprised":
				face = {"Surprise": .40 * pulse, "BrowUpL": .27 * pulse, "BrowUpR": .29 * pulse}
				result.pitch -= .085 * pulse
				result.roll += .018 * pulse
			&"warm":
				face = {"Happy": .28 * pulse, "BrowUpL": .06 * pulse, "BrowUpR": .06 * pulse}
				result.pitch += .065 * nod
				result.roll += .018 * pulse
			&"amused":
				face = {"Happy": .42 * pulse, "BrowUpL": .09 * pulse, "BrowUpR": .05 * pulse}
				result.pitch += .045 * nod
				result.roll -= .030 * pulse
			&"excited":
				face = {"Happy": .43 * pulse, "Surprise": .15 * pulse, "BrowUpL": .13 * pulse,
					"BrowUpR": .13 * pulse}
				result.pitch += .085 * nod + .040 * sin(2. * PI * smoothstep(.46, .95, age)) * pulse
			&"concerned":
				face = {"Worried": .27 * pulse, "Sad": .11 * pulse, "BrowUpL": .13 * pulse,
					"BrowUpR": .16 * pulse}
				result.roll += .055 * pulse
				result.pitch += .025 * nod
			&"thoughtful":
				face = {"BrowUpL": .19 * pulse, "BrowDownR": .08 * pulse}
				result.gaze = .18 * pulse
				result.roll += .040 * pulse
				result.pitch += .022 * pulse
			&"disappointed":
				face = {"Sad": .29 * pulse, "Worried": .10 * pulse, "BrowDownL": .10 * pulse,
					"BrowDownR": .10 * pulse}
				result.pitch += .067 * pulse
				result.roll -= .025 * pulse
		result.face = face
	elif mode == &"free" and settled > 2.8:
		var still := settled - 2.8
		var phase := fposmod(still + fposmod(variation, 1.) * 4., 15.4)
		var gesture := smoothstep(.55, 1.35, phase) * (1. - smoothstep(2.65, 3.45, phase))
		var second := smoothstep(6.65, 7.55, phase) * (1. - smoothstep(9.25, 10.2, phase))
		result.weight = smoothstep(2.8, 3.45, settled)
		result.pitch = sin(t * 1.8 + variation) * .010 * result.weight
		result.roll = sin(t * 1.1 + variation) * .009 * result.weight
		if bool(options.get("goggles", false)) and gesture > 0.:
			result.idle = &"goggles"
			result.idle_weight = gesture * result.weight
			result.pitch += .018 * result.idle_weight
		elif bool(options.get("scarf", false)) and second > 0.:
			result.idle = &"scarf"
			result.idle_weight = second * result.weight
			result.pitch += .020 * result.idle_weight
	return result

## Call after the base skeleton pose. `target_world` is the speaker's face.
## Returns the small remaining horizontal eye turn for face_weights().
static func apply_pose(rig: Skeleton3D, pose: Dictionary, target_world: Vector3 = Vector3.INF) -> float:
	if not is_instance_valid(rig): return 0.
	var weight := clampf(float(pose.get("weight", 0.)), 0., 1.)
	if weight <= 0.: return 0.
	var head := rig.find_bone("head")
	if head < 0: return 0.
	var mode: StringName = pose.get("mode", &"off")
	var yaw := 0.
	var pitch := 0.
	if mode in [&"listen", &"speak"] and target_world.is_finite():
		var target := rig.global_transform.affine_inverse() * target_world
		var head_pose := rig.get_bone_global_pose(head)
		var facing := _facing(rig, head)
		var toward := (target - head_pose.origin).normalized()
		var flat := Vector3(facing.x, 0., facing.z)
		var target_flat := Vector3(toward.x, 0., toward.z)
		if not flat.is_zero_approx() and not target_flat.is_zero_approx():
			yaw = clampf(flat.signed_angle_to(target_flat, Vector3.UP), -.72, .72) * .72 * weight
			pitch = clampf(atan2(-toward.y, target_flat.length()) - atan2(-facing.y, flat.length()),
				-.30, .26) * .68 * weight
	var q_yaw := Quaternion(Vector3.UP, yaw)
	var right := q_yaw * Vector3.RIGHT
	var q_pitch := Quaternion(right, pitch + float(pose.get("pitch", 0.)))
	var face_axis := q_pitch * q_yaw * _facing(rig, head)
	var q_roll := Quaternion(face_axis.normalized(), float(pose.get("roll", 0.)))
	_rotate_bone(rig, head, q_roll * q_pitch * q_yaw)
	var idle: StringName = pose.get("idle", &"none")
	var idle_weight := clampf(float(pose.get("idle_weight", 0.)), 0., 1.)
	if idle != &"none" and idle_weight > 0.: _idle_touch(rig, head, idle, idle_weight)
	if mode in [&"listen", &"speak"] and target_world.is_finite():
		var target := rig.global_transform.affine_inverse() * target_world - rig.get_bone_global_pose(head).origin
		var facing := _facing(rig, head)
		var flat := Vector3(facing.x, 0., facing.z)
		var target_flat := Vector3(target.x, 0., target.z)
		if not flat.is_zero_approx() and not target_flat.is_zero_approx():
			return clampf(flat.signed_angle_to(target_flat, Vector3.UP) * .65, -.32, .32) * weight
	return 0.

## Merge these controls with any other face layer before applying if the scene
## also owns facial acting. Speech visemes and automatic blinks are untouched.
static func face_weights(pose: Dictionary, gaze: float = 0.) -> Dictionary:
	var weights: Dictionary = pose.get("face", {}).duplicate()
	var mode: StringName = pose.get("mode", &"off")
	if mode not in [&"listen", &"speak"]: return weights
	if mode == &"listen":
		for channel: String in FACE_CHANNELS:
			if channel not in ["LookLeft", "LookRight"] and not weights.has(channel): weights[channel] = 0.
	var eye := clampf(gaze + float(pose.get("gaze", 0.)), -.38, .38)
	weights["LookLeft"] = maxf(eye, 0.)
	weights["LookRight"] = maxf(-eye, 0.)
	return weights

static func apply_face(face: Node, weights: Dictionary) -> void:
	if not is_instance_valid(face) or not face.has_method("set_control"): return
	for channel: String in FACE_CHANNELS:
		if weights.has(channel): face.call("set_control", channel, float(weights[channel]))

static func release_face(face: Node) -> void:
	if not is_instance_valid(face) or not face.has_method("clear_control"): return
	for channel: String in FACE_CHANNELS: face.call("clear_control", channel)

static func _facing(rig: Skeleton3D, bone: int) -> Vector3:
	return (rig.get_bone_global_pose(bone).basis.orthonormalized()
		* rig.get_bone_global_rest(bone).basis.orthonormalized().inverse() * Vector3.BACK).normalized()

static func _rotate_bone(rig: Skeleton3D, bone: int, turn: Quaternion) -> void:
	var pose := rig.get_bone_global_pose(bone)
	var parent := rig.get_bone_parent(bone)
	var basis := rig.get_bone_global_pose(parent).basis.orthonormalized() if parent >= 0 else Basis.IDENTITY
	var local := (basis.inverse() * Basis(turn) * pose.basis.orthonormalized()).orthonormalized()
	rig.set_bone_pose_rotation(bone, local.get_rotation_quaternion())

static func _idle_touch(rig: Skeleton3D, head: int, idle: StringName, weight: float) -> void:
	var side := "_r" if idle == &"goggles" else "_l"
	var upper := rig.find_bone("upperarm" + side)
	var lower := rig.find_bone("lowerarm" + side)
	var hand := rig.find_bone("hand" + side)
	if mini(upper, mini(lower, hand)) < 0: return
	var sign_side := signf(rig.get_bone_global_rest(upper).origin.x)
	var head_pos := rig.get_bone_global_pose(head).origin
	# The lower edge of the goggle strap and the scarf sit within the short
	# native arm's reach. The hand never crosses the centre of the face.
	var palm := head_pos + (Vector3(sign_side * .27, .075, .075) if idle == &"goggles"
		else Vector3(sign_side * .13, -.075, .16))
	var direction := (Vector3(-sign_side * .28, .90, .20) if idle == &"goggles"
		else Vector3(-sign_side * .72, .12, .62)).normalized()
	var frame := ShTwoBoneIK.basis_from_forward_up(direction, Vector3(-sign_side, .15, .30))
	var offset := POSE.station_palm_offset(rig, StringName("hand" + side))
	var hand_basis := (frame * offset.basis.inverse()).orthonormalized()
	var wrist := palm - hand_basis * offset.origin
	var a := rig.get_bone_global_pose(upper)
	var b := rig.get_bone_global_pose(lower)
	var c := rig.get_bone_global_pose(hand)
	var old_a := rig.get_bone_pose_rotation(upper)
	var old_b := rig.get_bone_pose_rotation(lower)
	var old_c := rig.get_bone_pose_rotation(hand)
	var solved := ShTwoBoneIK.solve_chain(a, b, c, wrist, Vector3(sign_side, -.65, -.35), .006)
	var old_pos := rig.get_bone_pose_position(upper)
	ShTwoBoneIK.apply_chain_to_skeleton(rig, upper, lower, hand, solved, hand_basis, true)
	rig.set_bone_pose_rotation(upper, old_a.slerp(rig.get_bone_pose_rotation(upper), weight))
	rig.set_bone_pose_rotation(lower, old_b.slerp(rig.get_bone_pose_rotation(lower), weight))
	rig.set_bone_pose_rotation(hand, old_c.slerp(rig.get_bone_pose_rotation(hand), weight))
	rig.set_bone_pose_position(upper, old_pos.lerp(rig.get_bone_pose_position(upper), weight))
