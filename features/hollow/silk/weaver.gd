extends RefCounted
## Pose the meeting's own dew spider. All foot landmarks are in the rest
## space of dew_spider.glb, before its meeting-scale transform is applied.

const TIP := Vector3(0.065, 0.010, 0.175)
const Plush := preload("res://features/hollow/art/button.gd")
const BACK_FEET := [
	Vector3(0.18, 0.008, -0.015),
	Vector3(0.20, 0.008, -0.055),
	Vector3(0.17, 0.008, -0.098),
]

var _actor: Node3D
var _model: Node3D
var _old_scale := Vector3.ONE
var _skin: MeshInstance3D
var _had_skin := true
var plush: Plush
var _rig: Skeleton3D
var _player: AnimationPlayer
var _active := false
var _resting_pose := Transform3D.IDENTITY
var _angles: Array[Quaternion] = []
var _front: Array[int] = []
var _paws: Array[Node3D] = []
var _details: Node3D
var feet := PackedVector3Array()
var body := Vector3.ZERO
var mouth := Vector3.ZERO

func setup(actor: Node3D) -> void:
	_actor = actor
	_resting_pose = _actor.transform
	_model = _actor.get_child(0) as Node3D
	_old_scale = _model.scale
	_model.scale = Vector3.ONE * 0.96
	# Hide only the low-detail skin. Keep the imported rig and solver,
	# including both wrist pivots and the original rear foot landmarks.
	_skin = _model.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	_had_skin = _skin.visible
	_skin.hide()
	_rig = _model.find_child("*Skeleton*", true, false) as Skeleton3D
	_player = _model.find_child("*AnimationPlayer*", true, false) as AnimationPlayer
	if _player:
		_active = _player.active
		_player.active = false
	if _rig:
		for idx in _rig.get_bone_count():
			_angles.append(_rig.get_bone_pose_rotation(idx))
			_rig.set_bone_pose_rotation(idx, _rig.get_bone_rest(idx).basis.get_rotation_quaternion())
		_front.assign([_rig.find_bone("front_leg_l"), _rig.find_bone("front_leg_r")])
	_details = Node3D.new()
	_details.name = "PawsAndCatchlights"
	_model.add_child(_details)
	plush = Plush.new()
	plush.build(_details,BACK_FEET)
	_paws.assign(plush.mitts)
	feet.resize(6)

func pose(center: Vector3, pitch: float, roll: float, grip: float, radius: float) -> void:
	# Rotate each existing foreleg at the shoulder. Solve the root from the
	# resulting pair of tips, so they stay on the water even during the nod.
	var middle := Vector3.ZERO
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var end := TIP * Vector3(side, 1, 1)
		if _rig and _front[i] >= 0:
			var idx := _front[i]
			var joint := _rig.get_bone_global_rest(idx)
			var ray := end - joint.origin
			var desired := ray
			desired.x = side * (radius / _model.scale.x + 0.010) - joint.origin.x
			var closing := smoothstep(0.0, 0.87, grip) if i == 0 else smoothstep(0.13, 1.0, grip)
			# Tuck the forelegs under the chin. The pads hold the water on the
			# silk while the rest of the spider leans forward out of the web.
			var reach := ray.lerp(desired, closing)
			reach = Basis(Vector3.RIGHT, 0.93) * reach
			var motion := Quaternion(ray.normalized(), reach.normalized())
			var basis := joint.basis.orthonormalized().get_rotation_quaternion()
			var rest := _rig.get_bone_rest(idx).basis.orthonormalized().get_rotation_quaternion()
			_rig.set_bone_pose_rotation(idx, (rest * basis.inverse() * motion * basis).normalized())
			end = joint.origin + motion * ray
		plush.reach(i,end)
		middle += end * 0.5
	var facing := Basis(Vector3.BACK, roll) * Basis(Vector3.RIGHT, pitch)
	_actor.transform = Transform3D(facing, center - facing * (_model.transform * middle))
	var local := _actor.transform * _model.transform
	body = local * Vector3(0, 0.10, 0)
	mouth = local * Plush.MOUTH
	for i in 6:
		var foot: Vector3 = BACK_FEET[i % 3]
		if i < 3:
			foot.x = -foot.x
		feet[i] = local * foot

func reset() -> void:
	if is_instance_valid(_skin):
		_skin.visible = _had_skin
	if is_instance_valid(_model):
		_model.scale = _old_scale
	if is_instance_valid(_actor):
		_actor.transform = _resting_pose
	if is_instance_valid(_rig):
		for i in _angles.size():
			_rig.set_bone_pose_rotation(i, _angles[i])
	if is_instance_valid(_player):
		_player.active = _active
	if is_instance_valid(_details):
		_details.free()
