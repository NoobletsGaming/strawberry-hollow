extends Node
## Chibi's seated breakfast performance. The caller disables the runner first.
## The capsule stays grounded while only VisualPivot moves. Call play(), pose
## the table, then refresh_hands() so the palms meet the current props.

const SITTER := preload("res://features/act_opening/seated_chibi.gd")
const IK := preload("res://addons/sh_character/pose/sh_two_bone_ik.gd")
const POSE := preload("res://features/character/chibi_pose_preset.gd")
const IDLE := preload("res://assets/characters/animations/clips/Idle.res")
const WALK := preload("res://assets/characters/animations/clips/Walk_Fwd.res")
const FACE_CHANNELS := ["Happy", "Blink", "BlinkL", "BlinkR", "LookLeft", "LookRight", "OO", "MBP"]
const DIGITS := ["index", "middle", "ring", "pinky"]

var _pivot: Node3D
var _rig: Skeleton3D
var _table
var _sitter := SITTER.new()
var _pivot_local := Transform3D.IDENTITY
var _start := Transform3D.IDENTITY
var _standing := Transform3D.IDENTITY
var _head_mouth := Transform3D.IDENTITY
var _bones: Array[Transform3D] = []
var _face: Array[Dictionary] = []
var _arms: Array[int] = []
var _arm_base: Dictionary = {}
var _head := -1
var _active := false
var _clock := 0.0
var _gaze := Vector3.ZERO
var _sit := 0.0
var _bite := 0.0
var _sip := 0.0

## Begin after opening._disable_runner(). Route is checked for lifetime only.
## Seat zero is Chibi's place. The initial visual position should be near it.
func begin(opening, route: Node3D, table) -> bool:
	finish()
	if not is_instance_valid(opening) or not is_instance_valid(route) or not is_instance_valid(table):
		return false
	var runner: Node3D = opening.runner
	if not is_instance_valid(runner):
		return false
	_pivot = runner.get_node_or_null("VisualPivot") as Node3D
	_rig = opening.player_skeleton()
	if not is_instance_valid(_pivot) or not is_instance_valid(_rig):
		_pivot = null
		_rig = null
		return false
	_head = _rig.find_bone("head")
	if _head < 0:
		_pivot = null
		_rig = null
		return false
	_table = table
	_pivot_local = _pivot.transform
	_start = _pivot.global_transform
	for i in _rig.get_bone_count():
		_bones.append(_rig.get_bone_pose(i))
	_capture_face(runner)
	for side: String in ["l", "r"]:
		for joint: String in ["upperarm", "lowerarm", "hand"]:
			_add_arm_bone(joint + "_" + side)
		for digit: String in DIGITS:
			for joint in 3:
				_add_arm_bone("hand_%s_%s_%02d" % [side, digit, joint + 1])
	_sitter._cache_seated_pose(_rig)
	var foot: Transform3D = _table.feet(0)
	var world_foot: Transform3D = _table.global_transform * foot
	_standing = Transform3D(world_foot.basis.orthonormalized() * Basis.from_scale(_start.basis.get_scale()), world_foot.origin)
	# Calibrate the supplied lip point in head space once in the neutral sit.
	var seated := _standing
	seated.origin = _table.to_global(foot.origin + Vector3.UP * _seat_lift())
	_pivot.global_transform = seated
	_rig.reset_bone_poses()
	_sitter.pose(_rig, 1.0)
	var head_world := _rig.global_transform * _rig.get_bone_global_pose(_head)
	var lips_world: Transform3D = _table.global_transform * _table.mouth(0)
	_head_mouth = head_world.affine_inverse() * lips_world
	_pivot.transform = _pivot_local
	_restore_bones()
	_clock = 0.0
	_gaze = _table.to_global(_table.setting(0).origin)
	_sit = 0.0
	_bite = 0.0
	_sip = 0.0
	_active = true
	return true

## All phases are 0..1. A gesture starts and ends with the hands at rest.
func play(delta: float, seat_progress: float, bite_phase: float, sip_phase: float,
		focus_world: Vector3, smile: float) -> void:
	if not _active or not is_instance_valid(_pivot) or not is_instance_valid(_rig) or not is_instance_valid(_table):
		return
	var dt := maxf(delta, 0.0)
	_clock += dt
	var p := clampf(seat_progress, 0.0, 1.0)
	var approach := smoothstep(0.0, 0.45, p)
	_sit = smoothstep(0.32, 1.0, p)
	_bite = clampf(bite_phase, 0.0, 1.0)
	_sip = clampf(sip_phase, 0.0, 1.0)
	var pivot_pose := _start.interpolate_with(_standing, approach)
	var rise := _seat_lift() * _sit + 0.075 * sin(PI * _sit)
	pivot_pose.origin += (_table.global_basis * Vector3.UP) * rise
	# A small shift on the cushion brings the bread within the seated reach.
	var lean_in := _gesture(_bite) * _sit * smoothstep(0.12, 0.40, _bite)
	pivot_pose.origin += _standing.basis.z.normalized() * (0.040 * lean_in)
	_pivot.global_transform = pivot_pose
	_rig.reset_bone_poses()
	_sample(IDLE, fposmod(_clock, maxf(IDLE.length, 0.001)), 1.0)
	var distance := _start.origin.distance_to(_standing.origin)
	var walking := sin(PI * approach) * smoothstep(0.07, 0.35, distance)
	if walking > 0.001:
		_sample(WALK, fposmod(approach * distance / 1.8, maxf(WALK.length, 0.001)), walking)
	var hand_activity := maxf(_gesture(_bite), _gesture(_sip)) * _sit
	_sitter.pose(_rig, _sit, 0.12 + 1.5 * hand_activity)
	var glance := maxf(_anticipate(_bite), _anticipate(_sip))
	var target: Vector3 = focus_world if focus_world.is_finite() else _table.global_position
	target = target.lerp(_table.to_global(_table.setting(0).origin), 0.82 * glance)
	_gaze = _gaze.lerp(target, 1.0 - exp(-dt * 6.0))
	# The shoulders follow a little of the turn before the head finds a friend.
	var aim := _rig.to_local(_gaze) - _rig.get_bone_global_pose(_head).origin
	var turn := clampf(atan2(aim.x, aim.z), -0.50, 0.50) * _sit
	_turn("spine_01", Vector3.UP, turn * 0.21)
	_turn("spine_02", Vector3.UP, turn * 0.12)
	_sitter.look_at(_rig, _gaze, smoothstep(0.03, 0.48, p))
	# Ease the very first frame from the actual gameplay pose.
	var settle := smoothstep(0.0, 0.18, p)
	if settle < 1.0:
		for i in _bones.size():
			_rig.set_bone_pose(i, _bones[i].interpolate_with(_rig.get_bone_pose(i), settle))
	var head_world := _rig.global_transform * _rig.get_bone_global_pose(_head)
	var lips: Transform3D = _table.global_transform.affine_inverse() * head_world * _head_mouth
	_table.set_mouth(0, lips)
	_update_face(clampf(smile, 0.0, 1.0), p)
	_arm_base.clear()
	for i in _arms:
		_arm_base[i] = _rig.get_bone_pose(i)

## Call after table.pose() each frame. Repeated calls are safe.
func refresh_hands() -> void:
	if not _active or not is_instance_valid(_rig) or not is_instance_valid(_table):
		return
	for i in _arm_base:
		_rig.set_bone_pose(i, _arm_base[i])
	var bun := _gesture(_bite) * _sit
	var cup := _gesture(_sip) * _sit
	_grip("r", bun)
	_grip("l", cup)
	# The bread remains fitted to the bun until the grip closes. While lifted,
	# bring it the last few centimetres to the actual, length-limited palm.
	var lock: float = smoothstep(0.91, 1.0, bun) * smoothstep(0.02, 0.30, _table.bite_lift(_bite))
	if lock > 0.0:
		var correction := (hand_contact("r") - hand_target("r")).limit_length(0.065)
		_table.shift_bite(0, correction * lock)
	_curl("r", bun)
	_curl("l", cup)

## Palm centers and their targets are global, for contact checks in a capture.
## Right holds the bread, left holds the cup handle.
func hand_contact(side: String) -> Vector3:
	if not _active or not is_instance_valid(_rig) or side not in ["l", "r"]:
		return Vector3.INF
	var bone := _rig.find_bone("hand_" + side)
	if bone < 0:
		return Vector3.INF
	var palm := POSE.station_palm_offset(_rig, StringName("hand_" + side))
	return _rig.global_transform * _rig.get_bone_global_pose(bone) * palm.origin

func hand_target(side: String) -> Vector3:
	if not _active or not is_instance_valid(_table) or side not in ["l", "r"]:
		return Vector3.INF
	return _grip_frame(side) * _grip_offset(side)

## Restore the exact visual pose before the caller enables the runner.
func finish() -> void:
	if not _active:
		return
	if is_instance_valid(_pivot):
		_pivot.transform = _pivot_local
	if is_instance_valid(_rig):
		_restore_bones()
	for entry in _face:
		var mesh: MeshInstance3D = entry["mesh"]
		if is_instance_valid(mesh):
			mesh.set_blend_shape_value(entry["index"], entry["value"])
	if is_instance_valid(_table):
		_table.clear_mouth(0)
	_active = false
	_pivot = null
	_rig = null
	_table = null
	_bones.clear()
	_face.clear()
	_arms.clear()
	_arm_base.clear()
	_head = -1

func _seat_lift() -> float:
	# The shared seated pose places the shorts 0.25 m above the visual root.
	var seat: Transform3D = _table.seat(0)
	var foot: Transform3D = _table.feet(0)
	return seat.origin.y - foot.origin.y - 0.25

func _restore_bones() -> void:
	for i in _bones.size():
		_rig.set_bone_pose(i, _bones[i])

func _add_arm_bone(bone: String) -> void:
	var i := _rig.find_bone(bone)
	if i >= 0:
		_arms.append(i)

func _sample(clip: Animation, at: float, amount: float) -> void:
	for track in clip.get_track_count():
		if clip.track_get_type(track) != Animation.TYPE_ROTATION_3D:
			continue
		var bone := _rig.find_bone(str(clip.track_get_path(track)).get_slice(":", 1))
		if bone >= 0:
			var rotation := _rig.get_bone_pose_rotation(bone).slerp(clip.rotation_track_interpolate(track, at), amount)
			_rig.set_bone_pose_rotation(bone, rotation)

func _turn(name: String, axis: Vector3, angle: float) -> void:
	var bone := _rig.find_bone(name)
	if bone < 0 or absf(angle) < 0.0001:
		return
	var rest := _rig.get_bone_global_rest(bone).basis.orthonormalized().get_rotation_quaternion()
	var turn := Quaternion((rest.inverse() * axis).normalized(), angle)
	_rig.set_bone_pose_rotation(bone, _rig.get_bone_pose_rotation(bone) * turn)

func _gesture(phase: float) -> float:
	return smoothstep(0.0, 0.22, phase) * (1.0 - smoothstep(0.82, 1.0, phase))

func _anticipate(phase: float) -> float:
	return smoothstep(0.0, 0.14, phase) * (1.0 - smoothstep(0.26, 0.48, phase))

func _grip_frame(side: String) -> Transform3D:
	var local: Transform3D = _table.bite_frame(0) if side == "r" else _table.sip_frame(0)
	return _table.global_transform * local

func _grip_offset(side: String) -> Vector3:
	if side == "l":
		return Vector3(0.027, -0.025, 0.0)
	var lift: float = _table.bite_lift(_bite)
	return Vector3(-0.035, -0.019 - 0.031 * lift, 0.010)

## Point the fingers into the food or handle while keeping the palm below it.
## Solving the wrist at the prop center would put the hand through the chin.
func _grip(side: String, weight: float) -> void:
	if weight <= 0.0:
		return
	var upper := _rig.find_bone("upperarm_" + side)
	var lower := _rig.find_bone("lowerarm_" + side)
	var hand := _rig.find_bone("hand_" + side)
	if mini(upper, mini(lower, hand)) < 0:
		return
	var frame := _grip_frame(side)
	var palm_world := frame * _grip_offset(side)
	var palm_local := _rig.to_local(palm_world)
	var fingers := (_rig.to_local(frame.origin) - palm_local).normalized()
	var up := (_rig.global_basis.inverse() * frame.basis.y).normalized()
	var offset := POSE.station_palm_offset(_rig, StringName("hand_" + side))
	var basis := (IK.basis_from_forward_up(fingers, up) * offset.basis.inverse()).orthonormalized()
	var wrist := palm_local - basis * offset.origin
	var before_upper := _rig.get_bone_pose(upper)
	var before_lower := _rig.get_bone_pose(lower)
	var before_hand := _rig.get_bone_pose(hand)
	var pole := Vector3(0.70 if side == "l" else -0.70, -0.65, -0.35)
	var solved := IK.solve_chain(_rig.get_bone_global_pose(upper), _rig.get_bone_global_pose(lower),
		_rig.get_bone_global_pose(hand), wrist, pole, 0.02 * weight)
	IK.apply_chain_to_skeleton(_rig, upper, lower, hand, solved, basis, true)
	if weight < 1.0:
		_rig.set_bone_pose(upper, before_upper.interpolate_with(_rig.get_bone_pose(upper), weight))
		_rig.set_bone_pose(lower, before_lower.interpolate_with(_rig.get_bone_pose(lower), weight))
		_rig.set_bone_pose(hand, before_hand.interpolate_with(_rig.get_bone_pose(hand), weight))

func _curl(side: String, amount: float) -> void:
	for digit: String in DIGITS:
		for joint in 3:
			var bone := _rig.find_bone("hand_%s_%s_%02d" % [side, digit, joint + 1])
			if bone >= 0:
				var bend := Quaternion(Vector3.RIGHT, amount * (0.39 if joint == 1 else 0.27))
				_rig.set_bone_pose_rotation(bone, _rig.get_bone_pose_rotation(bone) * bend)

func _capture_face(runner: Node3D) -> void:
	for child in runner.find_children("*", "MeshInstance3D", true, false):
		var mesh := child as MeshInstance3D
		if mesh == null or mesh.mesh == null:
			continue
		for channel: String in FACE_CHANNELS:
			var index := mesh.find_blend_shape_by_name(channel)
			if index >= 0:
				_face.append({"mesh": mesh, "index": index, "channel": channel,
					"value": mesh.get_blend_shape_value(index)})

func _update_face(smile: float, progress: float) -> void:
	var weight := smoothstep(0.05, 0.50, progress)
	var blink := 1.0 - smoothstep(0.0, 0.10, absf(fposmod(_clock + 1.2, 5.1) - 2.6))
	var sip := smoothstep(0.27, 0.46, _sip) * (1.0 - smoothstep(0.61, 0.77, _sip))
	var chew := 0.0
	if _bite > 0.62 and _bite < 0.97:
		chew = absf(sin((_bite - 0.62) / 0.35 * PI * 3.0)) * 0.55
	var aim := _rig.to_local(_gaze) - _rig.get_bone_global_pose(_head).origin
	var yaw := clampf(atan2(aim.x, aim.z), -0.7, 0.7)
	for entry in _face:
		var mesh: MeshInstance3D = entry["mesh"]
		if not is_instance_valid(mesh):
			continue
		var value := 0.0
		match String(entry["channel"]):
			"Happy":
				value = (0.09 + 0.78 * smile) * (1.0 - maxf(sip, chew) if str(mesh.name) == "ExpressionMouth" else 1.0)
			"Blink":
				value = blink
			"BlinkL", "BlinkR":
				value = 0.0 if mesh.find_blend_shape_by_name("Blink") >= 0 else blink
			"LookLeft":
				value = maxf(yaw, 0.0) * 0.28
			"LookRight":
				value = maxf(-yaw, 0.0) * 0.28
			"OO":
				value = sip * 0.75
			"MBP":
				value = chew
		mesh.set_blend_shape_value(entry["index"], lerpf(entry["value"], value, weight))
