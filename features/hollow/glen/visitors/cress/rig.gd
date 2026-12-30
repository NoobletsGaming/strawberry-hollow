extends "res://features/fairies/grove/grove_cast_actor.gd"
## Cress uses a Grove body and its native clips. All clothing, face and hat
## are fitted to the animated bones in the model's rest coordinate system.

const ATELIER = preload("res://features/hollow/glen/visitors/cress/atelier.gd")
const MODEL := "res://features/fairies/grove/carrier_b.glb"
const PALMS := {"l": Vector3(-0.155, 0.323, 0.023), "r": Vector3(0.149, 0.323, 0.023)}

var _art := ATELIER.new()
var _bones: Dictionary = {}
var _anchors: Dictionary = {}
var _palm_rest: Dictionary = {}
var _brows: Array[Node3D] = []
var _lips: Array[Node3D] = []
var _age := 0.0
var _gaze_yaw := 0.0
var _gaze_pitch := 0.0
var _gaze_ready := false

func dress() -> bool:
	if not setup("cress", MODEL):
		return false
	if _animation_player == null or _skeleton == null:
		return false
	var meshes := _visual.find_children("*", "MeshInstance3D", true, false)
	if meshes.is_empty():
		return false
	_animation_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for mesh: MeshInstance3D in meshes:
		mesh.visible = false
	for bone: String in ["head", "spine", "pelvis", "arm_l", "arm_r", "leg_l", "leg_r", "wing_l", "wing_r"]:
		_bones[bone] = _skeleton.find_bone(bone)
		if _bones[bone] < 0:
			return false
	for bone: String in _bones:
		var anchor := Node3D.new()
		_skeleton.add_child(anchor)
		_anchors[bone] = anchor
	for side: String in ["l", "r"]:
		var arm: int = _bones["arm_" + side]
		_palm_rest[side] = _skeleton.get_bone_global_rest(arm).affine_inverse() * PALMS[side]
	var face: Dictionary = _art.build(_anchors)
	_brows.assign(face.brows)
	_lips.assign(face.lips)
	_sync()
	return true

func pose_cress(delta: float, clip: StringName, look_world: Vector3, smile: float,
		head_tilt: float, flight: float, targets: Dictionary, reach: float) -> void:
	if _skeleton == null:
		return
	_age += maxf(delta, 0.0)
	if get_current_clip() != clip:
		play_clip(clip, true)
	_skeleton.reset_bone_poses()
	_animation_player.advance(maxf(delta, 0.0))
	var head: int = _bones.head
	var direction := _skeleton.to_local(look_world) - _skeleton.get_bone_global_pose(head).origin - Vector3.UP * 0.10
	var raw_yaw := atan2(direction.x, direction.z)
	# A target directly behind the actor must not flip between left and right.
	if direction.z < 0.0 and absf(direction.x) < 0.025 and _gaze_ready:
		raw_yaw = 0.56 if _gaze_yaw >= 0.0 else -0.56
	var yaw := clampf(raw_yaw, -0.56, 0.56)
	var pitch := clampf(atan2(-direction.y, Vector2(direction.x, direction.z).length()), -0.32, 0.43)
	if not _gaze_ready:
		_gaze_yaw = yaw
		_gaze_pitch = pitch
		_gaze_ready = true
	else:
		var follow := 1.0 - exp(-maxf(delta, 0.0) * 9.0)
		_gaze_yaw = lerpf(_gaze_yaw, yaw, follow)
		_gaze_pitch = lerpf(_gaze_pitch, pitch, follow)
	_turn("head", Vector3.UP, _gaze_yaw)
	_turn("head", Vector3.RIGHT, _gaze_pitch)
	_turn("head", Vector3.BACK, head_tilt + 0.035 * sin(_age * 1.5))
	_turn("spine", Vector3.RIGHT, 0.023 * sin(_age * 2.7))
	var openness := maxf(0.045,smoothstep(0.02,0.12,absf(fposmod(_age+0.7,4.15)-1.8)))
	_art.face_pose(openness,Vector2(clampf(_gaze_yaw*0.12,-0.10,0.10),
		clampf(-_gaze_pitch*0.10,-0.07,0.07)),smile)
	for i in range(2):
		var side := -1.0 if i == 0 else 1.0
		_turn("wing_l" if i == 0 else "wing_r", Vector3.UP,
			side * (0.10 + (0.11 + 0.42 * flight) * sin(_age * (5.1 + 15.0 * flight) + i * 0.14)))
		_brows[i].rotation.z = -side * (0.04 + 0.10 * smile)
		_lips[i].rotation.z = side * 0.27 * clampf(smile, 0.0, 1.0)
	for side: String in ["l", "r"]:
		if targets.has(side):
			_aim(side, targets[side], reach)
	_sync()

func _turn(bone: String, axis: Vector3, angle: float) -> void:
	var index: int = _bones[bone]
	var rest := _skeleton.get_bone_global_rest(index).basis.orthonormalized()
	var rotation := _skeleton.get_bone_pose_rotation(index)
	_skeleton.set_bone_pose_rotation(index, rotation * Quaternion(rest.inverse() * axis, angle))

func _aim(side: String, world: Vector3, weight: float) -> void:
	var index: int = _bones["arm_" + side]
	var pose := _skeleton.get_bone_global_pose(index)
	var palm: Vector3 = _palm_rest[side]
	var target := _skeleton.to_local(world) - pose.origin
	if target.length_squared() < 0.00001:
		return
	var local := pose.basis.inverse() * target.normalized()
	var axial := sqrt(maxf(0.0, target.length_squared() - palm.x * palm.x - palm.z * palm.z)) / maxf(absf(palm.y), 0.001)
	axial = clampf(axial, 0.72, 1.08)
	var adjusted := Vector3(palm.x, palm.y * axial, palm.z)
	var correction := Quaternion(adjusted.normalized(), local.normalized())
	var turn := Quaternion.IDENTITY.slerp(correction, clampf(weight, 0.0, 1.0))
	_skeleton.set_bone_pose_rotation(index, _skeleton.get_bone_pose_rotation(index) * turn)
	var scale := _skeleton.get_bone_pose_scale(index)
	scale.y *= lerpf(1.0, axial, clampf(weight, 0.0, 1.0))
	_skeleton.set_bone_pose_scale(index, scale)

func palm_world(side: String) -> Vector3:
	if _skeleton == null or not _palm_rest.has(side):
		return Vector3.INF
	var index: int = _bones["arm_" + side]
	var local: Vector3 = _palm_rest[side]
	return _skeleton.to_global(_skeleton.get_bone_global_pose(index) * local)

func shoulder_world(side: String) -> Vector3:
	if _skeleton == null or side not in ["l", "r"]:
		return Vector3.INF
	var index: int = _bones["arm_" + side]
	return _skeleton.to_global(_skeleton.get_bone_global_pose(index).origin)

func face_world() -> Vector3:
	if not _anchors.has("head"):
		return Vector3.INF
	var head: Node3D = _anchors.head
	return head.to_global(Vector3(0.0, 0.666, 0.108))

func _sync() -> void:
	for bone: String in _anchors:
		var index: int = _bones[bone]
		var anchor: Node3D = _anchors[bone]
		anchor.transform = _skeleton.get_bone_global_pose(index) * _skeleton.get_bone_global_rest(index).affine_inverse()
