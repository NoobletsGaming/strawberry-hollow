extends "res://features/hollow/moss/labour/hands.gd"
## Pose over stage_walk. Both props take their coordinates from the
## solved palms, after the character's own rest rotations and scale.
var left := Vector3.ZERO
var right := Vector3.ZERO


func _contact(rig: Skeleton3D, side: String) -> Vector3:
	var bone := rig.find_bone("hand"+side)
	if not _palms.has(side):
		_palms[side] = ChibiPosePreset.station_palm_offset(rig,StringName("hand"+side))
	var palm: Transform3D = _palms[side]
	return rig.to_global(rig.get_bone_global_pose(bone)*palm.origin)


func offer(look: Vector3, amount: float, comb: float, pull: float, t: float) -> void:
	var rig := get_skeleton()
	if absf(step_arc) > 0.035:
		_step(rig,"_l",step_arc > 0.0)
		_step(rig,"_r",step_arc < 0.0)
	var eye := rig.get_bone_global_pose(rig.find_bone("head")).origin + Vector3.UP*0.14
	var direction := rig.to_local(look)-eye
	var pitch := clampf(atan2(-direction.y,Vector2(direction.x,direction.z).length()),-0.30,0.59)
	var turn := clampf(atan2(direction.x,direction.z),-0.71,0.71)
	# Keep the open palm still while the head and brush move.
	meeting._turn(rig,"spine_01",Vector3.RIGHT,0.054*amount)
	meeting._turn(rig,"head",Vector3.UP,0.83*amount*turn)
	meeting._turn(rig,"head",Vector3.RIGHT,(pitch-0.055+0.027*sin(4.1*t))*amount)
	meeting._turn(rig,"head",Vector3.BACK,-0.084*amount)
	var shoulder := rig.get_bone_global_pose(rig.find_bone("upperarm_l")).origin
	clasp = 0.02
	_hand(rig,"_l",shoulder+Vector3(-0.041,-0.058,0.181),Vector3(-0.2,0.1,1),Vector3.UP,1.0,amount)
	shoulder = rig.get_bone_global_pose(rig.find_bone("upperarm_r")).origin
	var aim := shoulder+Vector3(0.016,-0.108,0.147)
	aim += Vector3(0.054,0.117,0.036)*comb + Vector3(-0.021,0.076,0.021)*pull
	clasp = 0.89
	_hand(rig,"_r",aim,Vector3(0.49,0.25,0.86),Vector3(0.74,0.38,-0.5),-1.0,amount)
	left = _contact(rig,"_l")
	right = _contact(rig,"_r")
