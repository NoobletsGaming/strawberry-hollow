extends "res://features/hollow/council/gestures/standing.gd"
## The satchel follows a path around the body. The hands solve to its actual
## seam after the torso pose, in the same skeleton pass as the other gestures.

const BAG := preload("res://features/hollow/glen/blooms/satchel.gd")
const THREAD := preload("res://features/hollow/glen/blooms/stitch_thread.gd")
const TOTAL := 3.55
const CONTACT := 2.20

var bag: BAG
var thread: THREAD
var origin := Transform3D.IDENTITY
var strap: Node3D
var strap_rest := Transform3D.IDENTITY
var elapsed := 0.0
var palm_error := Vector2.INF


static func lift_at(t: float) -> float:
	return smoothstep(0.0, 0.72, t) * (1.0 - smoothstep(2.76, TOTAL, t))


static func stroke_at(t: float) -> Dictionary:
	var phase := fposmod((t - 0.80) / 0.60, 1.0)
	var step := clampi(floori((t - 0.80) / 0.60), 0, 2)
	var insert := smoothstep(0.02, 0.30, phase) * (1.0 - smoothstep(0.40, 0.65, phase))
	var pull := smoothstep(0.39, 0.66, phase) * (1.0 - smoothstep(0.78, 1.0, phase))
	return {"phase": phase, "step": step, "insert": insert, "pull": pull}


func sew_now() -> void:
	if not is_instance_valid(meeting) or not is_instance_valid(bag) or not is_instance_valid(thread):
		return
	var rig := get_skeleton()
	var left := rig.find_bone("upperarm_l")
	var right := rig.find_bone("upperarm_r")
	if mini(left, right) < 0:
		return
	var lift := lift_at(elapsed)
	var sew := smoothstep(0.61, 0.96, elapsed) * (1.0 - smoothstep(2.63, 2.98, elapsed))
	var stroke := stroke_at(elapsed)
	var insert: float = stroke.insert
	var pull: float = stroke.pull
	meeting._turn(rig, "spine_01", Vector3.RIGHT, 0.055 * lift)
	meeting._turn(rig, "spine_02", Vector3.UP, .31 * lift)
	meeting._turn(rig, "head", Vector3.RIGHT, 0.35 * lift)
	meeting._turn(rig, "head", Vector3.BACK, -0.055 * lift)
	var shoulders := (rig.get_bone_global_pose(left).origin + rig.get_bone_global_pose(right).origin) * 0.5
	var goal := Transform3D(Basis(Vector3.RIGHT,-.34)*Basis(Vector3.UP, PI), shoulders + Vector3(.0,-.176,.247))
	goal.origin.z = maxf(.204,goal.origin.z)
	var frame := origin.interpolate_with(goal, lift)
	# Carry the pouch around the right hip. Its strap folds back into the bag
	# while the pouch is in front, and unfolds on the return.
	frame.origin += Vector3(-0.43, 0.025, 0) * sin(PI * lift)
	var clasp_at := bag.grip().origin
	var support := Vector3(-.183,.063,-.012)
	var seam := clasp_at + Vector3(.050+.015*float(stroke.step),.058,-.006)
	# Each pass reaches the fabric, then draws the thread out along the seam.
	var tip := seam + Vector3(0.007 * sin(TAU * float(stroke.phase)),
		0.006 * cos(TAU * float(stroke.phase))+.043*pull, -.024*(1.0-insert)-.009*pull)
	var axis := (frame.basis * Vector3(.87,.45,.17)).normalized()
	var hold_fingers := Vector3(-.47,.23,.86)
	var hold_normal := Vector3(-0.38, -0.60, -0.82)
	var sew_fingers := Vector3(.68,-.47,.65)
	var sew_normal := Vector3(.2,-.63,-.62)
	# Bring the bag inside both arms' comfortable reach before the solve.
	for i in 2:
		var side := "_l" if i == 0 else "_r"
		var upper := rig.find_bone("upperarm" + side)
		var lower := rig.find_bone("lowerarm" + side)
		var hand := rig.find_bone("hand" + side)
		if mini(upper, mini(lower, hand)) < 0:
			continue
		var palm := _palm(rig, side)
		var fingers: Vector3 = hold_fingers if i == 0 else sew_fingers
		var normal: Vector3 = hold_normal if i == 0 else sew_normal
		var axes := ShTwoBoneIK.basis_from_forward_up(fingers, normal) * palm.basis.inverse()
		var contact: Vector3 = frame * support if i == 0 else frame * tip + axis * .100
		var wrist := contact - axes * palm.origin
		var shoulder := rig.get_bone_global_pose(upper).origin
		var reach := rig.get_bone_rest(lower).origin.length() + rig.get_bone_rest(hand).origin.length() - 0.004
		var gap := wrist - shoulder
		frame.origin += (gap.limit_length(maxf(0.02, reach)) - gap) * smoothstep(0.55, 1.0, lift)
		if lift > .99:
			frame.origin.z = maxf(.162, frame.origin.z)
	bag.global_transform = rig.global_transform * frame
	if is_instance_valid(strap):
		var tuck := 1.0 - smoothstep(0.03, 0.27, lift)
		strap.visible = tuck > 0.001
		strap.transform = Transform3D(strap_rest.basis.scaled_local(Vector3.ONE * maxf(0.001, tuck)), strap_rest.origin)
	var hands := smoothstep(0.10, 0.66, lift)
	clasp = 0.72
	var left_at: Vector3 = frame * support
	var right_at: Vector3 = frame * tip + axis * .100
	_hand(rig, "_l", left_at, hold_fingers, hold_normal, 1.0, hands)
	_hand(rig, "_r", right_at, sew_fingers, sew_normal, -1.0, hands)
	for i in 2:
		var side := "_l" if i == 0 else "_r"
		var hand := rig.find_bone("hand" + side)
		if hand >= 0:
			var palm := _palm(rig, side)
			var actual := rig.get_bone_global_pose(hand) * palm.origin
			palm_error[i] = actual.distance_to(left_at if i == 0 else right_at)
	thread.pose(rig.global_transform, frame * tip, axis, frame * (seam + Vector3(-0.021, -.019, -.008)), sew, pull)


func _palm(rig: Skeleton3D, side: String) -> Transform3D:
	if not _palms.has(side):
		_palms[side] = ChibiPosePreset.station_palm_offset(rig, StringName("hand" + side))
	return _palms[side]
