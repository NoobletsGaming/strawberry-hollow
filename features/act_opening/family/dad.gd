extends RefCounted
## Dad on moving day. One independent pose per actor, in metres, +Z forward.
## Call place() before posing the head and hands each frame.
## Floor/yaw are local to the host. Gaze, grip targets and sockets are global.
const MODEL := "res://assets/characters/family/Dad.glb"
const SCENE := preload(MODEL)
const STEP := 0.42
const SEATED_HIP := 0.519
const SIDES := ["l", "r"]
const CORE := ["root", "hips", "spine", "chest", "neck", "head"]
const LIMBS := ["thigh", "shin", "foot", "clavicle", "upperarm", "forearm", "hand",
	"index01", "index02", "middle01", "middle02", "ring01", "ring02", "pinky01", "pinky02", "thumb01", "thumb02"]

var actor: Node3D
var skeleton: Skeleton3D
var _bones := {}
var _grips := {}
var _eyes: MeshInstance3D
var _blink := -1
var _lid := 0.0


func mount(host: Node3D) -> Node3D:
	if not is_instance_valid(host) or is_instance_valid(actor):
		return null
	_bones.clear()
	_grips.clear()
	_eyes = null
	_blink = -1
	actor = SCENE.instantiate() as Node3D
	if actor == null:
		push_error("Dad needs a 3D rig.")
		return null
	actor.name = "Dad"
	host.add_child(actor)
	if not _bind():
		actor.free()
		actor = null
		skeleton = null
		push_error("Dad.glb needs the original moving-day skin and Blink.")
		return null
	return actor


# Importers can preserve or replace dots in hand.R and middle.01.R.
func _key(label: String) -> String:
	return label.to_lower().replace("_", "").replace(".", "").replace(" ", "")


func _bind() -> bool:
	var rigs := actor.find_children("*", "Skeleton3D", true, false)
	if rigs.size() != 1:
		return false
	skeleton = rigs[0] as Skeleton3D
	for i in skeleton.get_bone_count():
		_bones[_key(skeleton.get_bone_name(i))] = i
	for label: String in CORE:
		if not _bones.has(label):
			return false
	for side: String in SIDES:
		for label: String in LIMBS:
			if not _bones.has(label + side):
				return false
		_grips[side] = _make_grip(side)
	for child in actor.find_children("*", "MeshInstance3D", true, false):
		var part := child as MeshInstance3D
		if not part.mesh:
			continue
		# Both meshes depend on glTF COLOR_0. Preserve the imported colour
		# space, skin, surface roughness, belt UV repeat and texture.
		for i in part.mesh.get_surface_count():
			var mat := part.get_active_material(i) as BaseMaterial3D
			if mat and not mat.vertex_color_use_as_albedo:
				var copy := mat.duplicate() as BaseMaterial3D
				copy.vertex_color_use_as_albedo = true
				part.set_surface_override_material(i, copy)
		var blink_index := part.find_blend_shape_by_name("Blink")
		if blink_index >= 0:
			_eyes = part
			_blink = blink_index
	for child in actor.find_children("*", "AnimationPlayer", true, false):
		var player := child as AnimationPlayer
		# Only the scene drives the pose. Keep the imported handshake inactive.
		player.active = false
	if _blink < 0:
		return false
	skeleton.reset_bone_poses()
	return true


func _rest(label: String) -> Transform3D:
	return skeleton.get_bone_global_rest(_bones[label])


func _pose(label: String) -> Transform3D:
	return skeleton.get_bone_global_pose(_bones[label])


func _sign_for(side: String) -> float:
	return 1.0 if side == "l" else -1.0


# +Z follows the middle finger, +Y points toward the thumb side.
# Offset inside the knuckles onto the palm, leaving the left watch bare.
func _make_grip(side: String) -> Transform3D:
	var wrist := _rest("hand"+side)
	var middle := _rest("middle01"+side).origin
	var along := (middle - wrist.origin).normalized()
	var across := _rest("index01"+side).origin - _rest("pinky01"+side).origin
	var axes := ShTwoBoneIK.basis_from_forward_up(-along, across)
	var grip := wrist.origin.lerp(middle, 0.61) - axes.x * (0.012 * _sign_for(side))
	return wrist.affine_inverse() * Transform3D(axes, grip)


func socket(side: String) -> Transform3D:
	return skeleton.global_transform * _pose("hand"+side) * _grips[side]


# Rotate about a skeleton-space axis, retaining the glTF joint's local roll.
func _turn(label: String, axis: Vector3, angle: float) -> void:
	if absf(angle) < 0.00001:
		return
	var i: int = _bones[label]
	var local := _pose(label).basis.inverse() * axis
	var q := skeleton.get_bone_pose_rotation(i)
	skeleton.set_bone_pose_rotation(i, (q * Quaternion(local.normalized(), angle)).normalized())


func _solve(first: String, second: String, tip: String, end: Vector3, pole: Vector3,
		orientation: Basis, weight: float) -> void:
	if weight <= 0.0:
		return
	var a: int = _bones[first]
	var b: int = _bones[second]
	var c: int = _bones[tip]
	var prior_a := skeleton.get_bone_pose_rotation(a)
	var prior_b := skeleton.get_bone_pose_rotation(b)
	var prior_c := skeleton.get_bone_pose_rotation(c)
	# Zero protraction. Reaching past the working radius keeps bone lengths.
	var solved := ShTwoBoneIK.solve_chain(_pose(first), _pose(second), _pose(tip), end, pole)
	ShTwoBoneIK.apply_chain_to_skeleton(skeleton, a, b, c, solved, orientation, true)
	if weight < 1.0:
		skeleton.set_bone_pose_rotation(a, prior_a.slerp(skeleton.get_bone_pose_rotation(a), weight))
		skeleton.set_bone_pose_rotation(b, prior_b.slerp(skeleton.get_bone_pose_rotation(b), weight))
		skeleton.set_bone_pose_rotation(c, prior_c.slerp(skeleton.get_bone_pose_rotation(c), weight))


func place(at: Vector3, yaw: float, travel: float, motion: float, clock: float,
		seated := 0.0, bend := 0.0) -> void:
	actor.transform = Transform3D(Basis(Vector3.UP, yaw), at)
	skeleton.reset_bone_poses()
	var sit := clampf(seated, 0.0, 1.0)
	var walk := clampf(motion, 0.0, 1.0) * (1.0 - sit)
	var fold := clampf(bend, 0.0, 1.0)
	var phase := fposmod(travel / (2.0 * STEP), 1.0)
	var stride := cos(TAU * phase)
	var side_shift := 0.018 * walk * sin(TAU * phase)
	var drop := (_rest("hips").origin.y - SEATED_HIP) * sit
	drop += (0.006 + 0.037 * stride * stride) * walk * walk + 0.073 * fold
	var shift := Vector3(side_shift, -drop, -0.071 * fold)
	# The root's local Y axis is not the game's up axis.
	var hip: int = _bones.hips
	var parent := skeleton.get_bone_parent(hip)
	var local_shift := skeleton.get_bone_global_pose(parent).basis.inverse() * shift
	skeleton.set_bone_pose_position(hip, skeleton.get_bone_rest(hip).origin + local_shift)
	var inhale := sin(1.97 * clock)
	_turn("spine", Vector3.RIGHT, 0.38 * fold + 0.070 * sit + 0.048 * walk + 0.008 * inhale)
	_turn("chest", Vector3.RIGHT, 0.24 * fold + 0.007 * inhale)
	_turn("chest", Vector3.UP, -0.079 * walk * stride)
	for side: String in SIDES:
		var sign_x := _sign_for(side)
		if sit + walk + fold > 0.0001:
			_leg(side, fposmod(phase + (0.5 if sign_x < 0 else 0.0), 1.0), walk, sit)
		_turn("upperarm"+side, Vector3.RIGHT, sign_x * walk * stride * 0.29 - 0.025 * inhale)
		_turn("forearm"+side, Vector3.RIGHT, -0.145 * walk - 0.055 * fold)
		if sit > 0.0:
			# Fingers rest above his thighs until the wheel or map takes over.
			var lap := Vector3(0.175 * sign_x, 0.653, 0.275)
			var along := Vector3(-sign_x * 0.3, -0.27, 1.0)
			_grasp(side, lap, along, Vector3(-sign_x, 0.35, 0.0), sit)
	# Blink only the supplied hazel-eye morph. The smile and brow are sculpted.
	var beat := fposmod(clock, 5.47)
	_lid = smoothstep(2.02, 2.10, beat) * (1.0 - smoothstep(2.13, 2.28, beat))
	_eyes.set_blend_shape_value(_blink, _lid)


func _leg(side: String, phase: float, walk: float, sit: float) -> void:
	var foot := _rest("foot"+side)
	# The stance ankle travels backwards at the rate the host moves forward.
	# The other foot clears the ground and comes down sole first.
	var swing := clampf(phase * 2.0 - 1.0, 0.0, 1.0)
	var lift := pow(sin(PI * swing), 2.0)
	var offset := 0.5 - 2.0 * phase if phase <= 0.5 else smoothstep(0.0, 1.0, swing) - 0.5
	var ankle := foot.origin + Vector3(0.0, 0.076 * lift, STEP * offset) * walk
	ankle += Vector3(_sign_for(side) * 0.018, 0.0, 0.405) * sit
	var level := Basis(Vector3.RIGHT, -0.12 * lift * walk) * foot.basis
	_solve("thigh"+side, "shin"+side, "foot"+side, ankle,
		Vector3(0.078 * _sign_for(side), 0, 1), level, 1.0)


func eyes() -> Vector3:
	var head := _pose("head")
	var facing := head.basis * _rest("head").basis.inverse()
	return skeleton.to_global(head.origin + facing * Vector3(0.0, 0.168, 0.108))


func look(point: Vector3, warmth: float, tilt := 0.0, nod := 0.0) -> void:
	var head := _pose("head")
	var face := head.basis * _rest("head").basis.inverse()
	var eye_center := head.origin + face * Vector3(0.0, 0.168, 0.108)
	var gaze := face.inverse() * (skeleton.to_local(point) - eye_center)
	var across := Vector2(gaze.x, gaze.z).length()
	var yaw := clampf(atan2(gaze.x, gaze.z), -1.01, 1.01)
	var pitch := clampf(atan2(-gaze.y, across) + nod, -0.48, 0.76)
	var roll := clampf(tilt, -0.24, 0.24)
	var axis := Basis(Vector3.UP, yaw) * Vector3.RIGHT
	for label: String in ["neck", "head"]:
		var part := 0.34 if label == "neck" else 0.66
		_turn(label, Vector3.UP, yaw * part)
		_turn(label, axis, pitch * part)
	_turn("head", _pose("head").basis * _rest("head").basis.inverse() * Vector3.BACK, roll)
	_eyes.set_blend_shape_value(_blink, lerpf(_lid, 1.0, 0.048 * clampf(warmth, 0.0, 1.0)))


func _palm(side: String, target: Vector3, wrist: Basis, amount: float) -> void:
	var grip: Transform3D = _grips[side]
	var end := target - wrist * grip.origin
	var pole := Vector3(_sign_for(side) * 0.56, -1.0, -0.51)
	_solve("upperarm"+side, "forearm"+side, "hand"+side, end, pole, wrist, clampf(amount, 0.0, 1.0))


func _grasp(side: String, target: Vector3, fingers: Vector3, thumb: Vector3, amount: float) -> void:
	var grip: Transform3D = _grips[side]
	var axes := ShTwoBoneIK.basis_from_forward_up(-fingers, thumb)
	_palm(side, target, axes * grip.basis.inverse(), amount)


func reach(side: String, point: Vector3, amount: float) -> void:
	if amount <= 0.0:
		return
	var target := skeleton.to_local(point)
	var toward := target - _pose("upperarm"+side).origin
	var fingers := toward.normalized().lerp(Vector3.BACK, 0.25)
	_grasp(side, target, fingers, Vector3.UP, amount)


func drive(left_global: Vector3, right_global: Vector3, amount := 1.0) -> void:
	var weight := clampf(amount, 0.0, 1.0)
	for side: String in SIDES:
		var target := skeleton.to_local(left_global if side == "l" else right_global)
		var s := _sign_for(side)
		_grasp(side, target, Vector3(-0.28 * s, 0.13, 1.0), Vector3(-0.38 * s, 1, 0), weight)
		var grip: Transform3D = _grips[side]
		var thumb_axis := _pose("hand"+side).basis * grip.basis.y
		for finger: String in ["index", "middle", "ring", "pinky"]:
			_turn(finger + "01"+side, thumb_axis, -s * 0.62 * weight)
			_turn(finger + "02"+side, thumb_axis, -s * 0.86 * weight)
