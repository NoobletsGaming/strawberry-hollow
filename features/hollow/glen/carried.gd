extends "res://features/hollow/council/gestures/standing.gd"
## Keep the live gait. Fold the elbows around the actual binding, then seat
## the bundle in both palms so the weight moves with the shoulders.
var bundle: Node3D
var strength := 0.0
var time := 0.0
var grip_distance := INF
var last_grip := Vector3.ZERO

func _process_modification_with_delta(delta: float) -> void:
	if not is_instance_valid(meeting) or not is_instance_valid(bundle) or not bundle.visible or strength <= .001:
		return
	var rig := get_skeleton()
	time = fmod(time+maxf(0.0,delta),TAU*100.0)
	var hold := strength
	meeting._turn(rig,"spine_01",Vector3.RIGHT,-.081*hold)
	meeting._turn(rig,"spine_02",Vector3.RIGHT,-.049*hold)
	meeting._turn(rig,"head",Vector3.RIGHT,.14*hold)
	meeting._turn(rig,"head",Vector3.BACK,.063*sin(2.0*time)*hold)
	var left := rig.find_bone("upperarm_l")
	var right := rig.find_bone("upperarm_r")
	var shoulders := (rig.get_bone_global_pose(left).origin+rig.get_bone_global_pose(right).origin)*.5
	var at := shoulders+Vector3(0,-.158+.013*sin(time*4.85),.243)
	var grip: Array[Vector3] = bundle.palm_points()
	var centre := grip[0].lerp(grip[1],.5)
	var hands := PackedVector3Array()
	clasp = 1.0
	for i in 2:
		var side := "_r" if i == 0 else "_l"
		var x := -1.0 if i == 0 else 1.0
		_hand(rig,side,at+grip[i]-centre,Vector3(-x*.36,.13,1),Vector3.UP,x,hold)
		var palm: Transform3D = _palms[side]
		hands.append(rig.get_bone_global_pose(rig.find_bone("hand"+side))*palm.origin)
	var across := (hands[1]-hands[0]).normalized()
	var up := Vector3.BACK.cross(across)
	var pitch := Basis.IDENTITY
	if up.length_squared() > .01:
		up = up.normalized()
		pitch = Basis(across,up,across.cross(up)).orthonormalized()
	pitch = Basis.IDENTITY.slerp(pitch,hold)
	last_grip = hands[0].lerp(hands[1],.5)
	var at_hand := Transform3D(pitch,last_grip-pitch*centre)
	grip_distance = maxf((at_hand*grip[0]).distance_to(hands[0]),(at_hand*grip[1]).distance_to(hands[1]))
	bundle.global_transform = rig.global_transform*at_hand


## During a crouch, use the actual hands after the gardener has applied
## the feet and spine pose. The change of possession is at the knot.
func transfer(task: Node, picking_up: bool, placed: Transform3D) -> void:
	var rig := get_skeleton()
	if not bundle or not rig or not is_instance_valid(task):
		return
	var p: float = task.progress
	var clasped := smoothstep(.495,.652,p) if picking_up else 1.0-smoothstep(.435,.577,p)
	var grip: Array[Vector3] = bundle.palm_points()
	var held := grip[0].lerp(grip[1],.5)
	var left := rig.find_bone("upperarm_l")
	var right := rig.find_bone("upperarm_r")
	var shoulder := (rig.get_bone_global_pose(left).origin+rig.get_bone_global_pose(right).origin)*.5
	var down := smoothstep(.11,.40,p)*(1.0-smoothstep(.55,.82,p))
	var at := shoulder + Vector3(0,lerpf(-.155,-.262,down),.235+.027*down)
	var hands := PackedVector3Array()
	clasp = 1.0
	var take := smoothstep(.16,.40,p) if picking_up else 1.0-smoothstep(.50,.74,p)
	for i in 2:
		var side := "_r" if i == 0 else "_l"
		var x := -1.0 if i == 0 else 1.0
		_hand(rig,side,at+grip[i]-held,Vector3(-x*.36,-.27*down+.1,1),Vector3.UP,x,take)
		if not _palms.has(side):
			return
		var palm: Transform3D = _palms[side]
		hands.append(rig.get_bone_global_pose(rig.find_bone("hand"+side))*palm.origin)
	var centre := hands[0].lerp(hands[1],.5)
	var grasp := Transform3D(Basis(Vector3.RIGHT,.46*down),centre-Basis(Vector3.RIGHT,.46*down)*held)
	var shape := rig.global_transform*grasp
	bundle.global_transform = placed.interpolate_with(shape,clasped)
	bundle.visible = clasped > .001
