extends RefCounted
## Chibi's hands on the moving dye press. The caller owns the runner lock,
## visual pivot placement, press presentation, and progress. Call pose after
## presenting the press, once per frame. No physical node is moved here.

const IK := preload("res://addons/sh_character/pose/sh_two_bone_ik.gd")
const POSE := preload("res://features/character/chibi_pose_preset.gd")
const DIGITS := ["index","middle","ring","pinky"]

var _rig: Skeleton3D
var _adaptive: Node
var _press: Node3D
var _rest: Array[Transform3D] = []
var _palms := {}
var _active := false
var _posed := false
var _time := 0.0
var _gap := Vector2.INF

func setup(glen: Node3D) -> void:
	finish()
	_rig = null
	_adaptive = null
	if not is_instance_valid(glen):
		return
	var opening: Node = glen.get("opening") as Node
	if not is_instance_valid(opening) or not opening.has_method("player_skeleton"):
		return
	_rig = opening.player_skeleton() as Skeleton3D
	_adaptive = opening.get("adaptive_actor") as Node

## Begin only captures the present pose. Previewing the press does not change
## the skeleton or sample an animation.
func begin(press: Node3D) -> bool:
	if _active or not is_instance_valid(_rig) or not is_instance_valid(_adaptive) \
			or not _adaptive.has_method("stage_walk") or not is_instance_valid(press) \
			or not press.has_method("hand_target"):
		return false
	for bone: String in ["spine_01","spine_02","head","upperarm_l","lowerarm_l","hand_l", \
			"upperarm_r","lowerarm_r","hand_r"]:
		if _rig.find_bone(bone)<0:
			return false
	_rest.clear()
	for i in _rig.get_bone_count():
		_rest.append(_rig.get_bone_pose(i))
	_palms.clear()
	for side: String in ["_l","_r"]:
		_palms[side]=POSE.station_palm_offset(_rig,StringName("hand"+side))
	_press=press
	_time=0.0
	_gap=Vector2.INF
	_posed=false
	_active=true
	return true

func _restore() -> void:
	if is_instance_valid(_rig) and _rest.size()==_rig.get_bone_count():
		for i in _rest.size():
			_rig.set_bone_pose(i,_rest[i])
	_posed=false
	_gap=Vector2.INF

## contact eases from 0 to 1 and back to 0 around a press stroke.
## pressure is the same normalized value passed to press.present().
## Re-sampling a clean idle prevents additive rotations from accumulating.
func pose(delta: float, contact: float, pressure: float) -> void:
	if not _active or not is_finite(delta) or not is_finite(contact) or not is_finite(pressure):
		return
	if not is_instance_valid(_rig) or not is_instance_valid(_adaptive) or not is_instance_valid(_press):
		if _posed:
			_restore()
		return
	var reach := clampf(contact,0.0,1.0)
	var force := clampf(pressure,0.0,1.0)
	if reach<=0.0:
		if _posed:
			_restore()
		return
	_time+=maxf(delta,0.0)
	_adaptive.stage_walk(0.0,maxf(delta,0.0))
	# At the first touch, blend from the pose that was actually visible.
	# At full contact the normal idle sample supplies the unposed base.
	var settle := smoothstep(0.0,0.22,reach)
	if settle<1.0 and _rest.size()==_rig.get_bone_count():
		for i in _rest.size():
			_rig.set_bone_pose(i,_rest[i].interpolate_with(_rig.get_bone_pose(i),settle))
	_posed=true
	var left: Vector3 = _press.call("hand_target",true)
	var right: Vector3 = _press.call("hand_target",false)
	var middle := _rig.to_local(_press.to_global((left+right)*0.5))
	var head := _rig.find_bone("head")
	var look := middle-_rig.get_bone_global_pose(head).origin-Vector3.UP*0.13
	var yaw := clampf(atan2(look.x,look.z),-0.26,0.26)
	var pitch := clampf(atan2(-look.y,Vector2(look.x,look.z).length()),0.055,0.228)
	var lean := (0.047+0.091*force)*reach
	_turn("spine_01",Vector3.RIGHT,lean*0.68)
	_turn("spine_02",Vector3.RIGHT,lean*0.32)
	_turn("spine_01",Vector3.UP,yaw*reach*0.08)
	_turn("spine_02",Vector3.UP,yaw*reach*0.07)
	_turn("head",Vector3.UP,yaw*reach*0.64)
	_turn("head",Vector3.RIGHT,(pitch-lean*0.70)*reach)
	_turn("head",Vector3.BACK,0.018*sin(_time*1.8)*reach)
	_hand("_l",left,reach,force)
	_hand("_r",right,reach,force)

func _turn(bone: String, axis: Vector3, angle: float) -> void:
	var id := _rig.find_bone(bone)
	if id<0:
		return
	var rest := _rig.get_bone_global_rest(id).basis.orthonormalized().get_rotation_quaternion()
	_rig.set_bone_pose_rotation(id,_rig.get_bone_pose_rotation(id)*Quaternion((rest.inverse()*axis).normalized(),angle))

func _hand(side: String, grip: Vector3, reach: float, force: float) -> void:
	var upper := _rig.find_bone("upperarm"+side)
	var lower := _rig.find_bone("lowerarm"+side)
	var hand := _rig.find_bone("hand"+side)
	if mini(upper,mini(lower,hand))<0:
		return
	var palm: Transform3D = _palms[side]
	# The handle rotates around its X axis. The palm turns with the handle
	# while fingers wrap toward its far side, clear of the scarf.
	var frame := _rig.global_basis.inverse()*_press.global_basis*Basis(Vector3.RIGHT,force*0.50)
	var sign_x := 1.0 if side=="_l" else -1.0
	var fingers := frame*Vector3(-0.12*sign_x,-0.32,-0.95)
	var normal := frame*Vector3(0,-0.95,0.32)
	var grip_axes := IK.basis_from_forward_up(fingers,normal)
	var target := _rig.to_local(_press.to_global(grip))
	# Move the palm around the front of the scarf, then down to the grip.
	# Interpolate its contact frame rather than sweeping the wrist through the face.
	var current := _rig.get_bone_global_pose(hand)*palm
	var travel := smoothstep(0.0,1.0,reach)
	var contact := current.interpolate_with(Transform3D(grip_axes,target),travel)
	contact.origin += Vector3(0.028*sign_x,0.0,0.035)*sin(PI*travel)
	var axes := (contact.basis*palm.basis.inverse()).orthonormalized()
	var wrist := contact.origin-axes*palm.origin
	var solved := IK.solve_chain(_rig.get_bone_global_pose(upper),_rig.get_bone_global_pose(lower), \
		_rig.get_bone_global_pose(hand),wrist,Vector3(0.62*sign_x,-0.97,-0.33),0.014*travel)
	var bones := [upper,lower,hand]
	var before := [_rig.get_bone_pose_rotation(upper),_rig.get_bone_pose_rotation(lower),_rig.get_bone_pose_rotation(hand)]
	var before_pos := _rig.get_bone_pose_position(upper)
	IK.apply_chain_to_skeleton(_rig,upper,lower,hand,solved,axes,true)
	var engage := smoothstep(0.0,0.13,reach)
	for i in 3:
		_rig.set_bone_pose_rotation(bones[i],before[i].slerp(_rig.get_bone_pose_rotation(bones[i]),engage))
	_rig.set_bone_pose_position(upper,before_pos.lerp(_rig.get_bone_pose_position(upper),engage))
	for digit: String in DIGITS:
		for joint in 2:
			var id := _rig.find_bone("hand%s_%s_%02d" % [side,digit,joint+1])
			if id>=0:
				_rig.set_bone_pose_rotation(id,_rig.get_bone_pose_rotation(id)*Quaternion(Vector3.RIGHT,reach*(0.18+0.13*force)))
	var actual := _rig.get_bone_global_pose(hand)*palm.origin
	_gap[0 if side=="_l" else 1]=actual.distance_to(target)

## Distances in rig-local metres from each real palm to its live grip.
## INF means no contact has been sampled, including during preview or release.
func gap() -> Vector2:
	return _gap

func active() -> bool:
	return _active

## Safe on cancellation and on repeated calls. Does not enable the runner.
func finish() -> void:
	if _posed:
		_restore()
	_rest.clear()
	_palms.clear()
	_press=null
	_active=false
	_time=0.0
	_gap=Vector2.INF
