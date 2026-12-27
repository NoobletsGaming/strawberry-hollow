extends RefCounted
## The scene owns VisualPivot, stage_walk and the camera. Call frame after
## the idle sample and before moving the visitor. All public points and
## axes are in the traversal frame, including the returned skin contact.
const STANDING := preload("res://features/hollow/council/gestures/standing.gd")
const SKIN := 0.018
const CHANNELS := ["Happy", "LookLeft", "BrowUpL"]

var ready := false
var station := Transform3D.IDENTITY
var surface := Transform3D.IDENTITY
var normal := Vector3.UP
var forward := Vector3.BACK

var _space: Node3D
var _rig: Skeleton3D
var _pose: STANDING
var _face: Node
var _prior := {}
var _palm := Transform3D.IDENTITY
var _shoulder := -1
var _wrist := -1
var _head := -1


func setup(route: Node) -> void:
	reset()
	if not is_instance_valid(route) or not is_instance_valid(route.opening) or not is_instance_valid(route.meeting):
		return
	_space = route.traversal as Node3D
	_rig = route.opening.player_skeleton()
	if not is_instance_valid(_space) or not is_instance_valid(_rig):
		return
	_shoulder = _rig.find_bone("upperarm_l")
	_wrist = _rig.find_bone("hand_l")
	_head = _rig.find_bone("head")
	if mini(_shoulder, _wrist) < 0 or _head < 0 or _rig.find_bone("lowerarm_l") < 0:
		return
	_palm = ChibiPosePreset.station_palm_offset(_rig, &"hand_l")
	# As in the nursery, invoke the arm solve explicitly on the scripted
	# skeleton. An active modifier would pose both arms a second time.
	_pose = STANDING.new()
	_pose.name = "CreekPalm"
	_pose.active = false
	_pose.meeting = route.meeting
	_pose.clasp = 0.02
	_rig.add_child(_pose)
	_face = route.meeting._face
	if is_instance_valid(_face):
		var controls: Dictionary = _face.get("_controls")
		for key in CHANNELS:
			if controls.has(key):
				_prior[key] = controls[key]
	ready = true


func frame(foot: Vector3, crown: Vector3, amount: float, smile: float, delta: float) -> Vector3:
	if not ready or not is_instance_valid(_pose) or not is_instance_valid(_space) or not is_instance_valid(_pose.meeting):
		return Vector3.INF
	var reach := clampf(amount, 0.0, 1.0)
	var joy := clampf(smile, 0.0, 1.0)
	var local := _space.global_transform.affine_inverse() * _rig.global_transform
	var up := (local.basis.inverse() * Vector3.UP).normalized()
	# The left arm settles inside its comfortable radius. Following a moving
	# insect with the shoulder would move the very surface it is landing on.
	_pose.meeting._turn(_rig, "spine_01", Vector3.RIGHT, 0.041 * reach)
	var shoulder := _rig.get_bone_global_pose(_shoulder).origin
	var target := shoulder + Vector3(-0.014, -0.056, 0.232)
	var fingers := Vector3(-0.18, 0.0, 1.0).slide(up)
	_pose._hand(_rig, "_l", target, fingers, up, 1.0, reach)
	# Read the real blended wrist, including the first and last partial poses.
	# The station frame is inside the palm. The centre of the runner's palm
	# skin is 18 mm above it in rig space, before any actor scaling.
	station = local * _rig.get_bone_global_pose(_wrist) * _palm
	surface = station.translated_local(Vector3.UP * SKIN)
	surface.basis = surface.basis.orthonormalized()
	normal = surface.basis.y
	forward = -surface.basis.z
	var flower := crown
	flower.y = maxf(flower.y, foot.y + 0.17)
	var attention := smoothstep(0.48, 0.97, reach)
	var gaze := flower.lerp(surface.origin + normal * 0.045, attention)
	_look(local.affine_inverse() * gaze, reach, joy, delta)
	return surface.origin


func _look(point: Vector3, reach: float, joy: float, delta: float) -> void:
	var eye := _rig.get_bone_global_pose(_head).origin + Vector3.UP * 0.14
	var aim := point - eye
	var yaw := clampf(atan2(aim.x, aim.z), -0.71, 0.71)
	var pitch := clampf(atan2(-aim.y, Vector2(aim.x, aim.z).length()), -0.30, 0.41)
	var watch := smoothstep(0.0, 0.78, reach)
	_pose.meeting._turn(_rig, "head", Vector3.UP, 0.67 * yaw * watch)
	_pose.meeting._turn(_rig, "head", Vector3.RIGHT, (pitch - 0.044) * watch)
	_pose.meeting._turn(_rig, "head", Vector3.BACK, -(0.048 + 0.036 * joy) * watch)
	if is_instance_valid(_face):
		_face.set_control("LookLeft", maxf(yaw, 0.0) * 0.32 * watch)
		_face.set_control("BrowUpL", (0.29 - 0.11 * joy) * watch)
		_face.set_control("Happy", (0.10 + 0.59 * joy) * watch)
		_face.advance_face(delta)


func reset() -> void:
	ready = false
	if is_instance_valid(_pose):
		_pose.queue_free()
	if is_instance_valid(_face):
		for key in CHANNELS:
			if _prior.has(key):
				_face.set_control(key, _prior[key])
			else:
				_face.clear_control(key)
		_face.advance_face(0.0)
	_prior.clear()
	_face = null
	_pose = null
	_space = null
	_rig = null
	station = Transform3D.IDENTITY
	surface = Transform3D.IDENTITY
	normal = Vector3.UP
	forward = Vector3.BACK
