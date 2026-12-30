extends "res://tests/sandboxed_test.gd"
## The press is previewed without moving the actor. Both palms follow its
## moving handle, and interruption restores the exact original pose.

const HANDS := preload("res://features/hollow/glen/dye_hands.gd")
const PRESS := preload("res://features/hollow/glen/blooms/dye_press.gd")
const POSE := preload("res://features/character/chibi_pose_preset.gd")

class TestAdaptive extends Node:
	var rig: Skeleton3D
	var samples := 0
	func stage_walk(_speed: float, _delta: float) -> void:
		samples+=1
		rig.reset_bone_poses()

class TestOpening extends Node:
	var rig := Skeleton3D.new()
	var adaptive_actor := TestAdaptive.new()
	func _bone(label: String, parent: String, offset: Vector3) -> void:
		var id := rig.add_bone(label)
		if not parent.is_empty():
			rig.set_bone_parent(id,rig.find_bone(parent))
		rig.set_bone_rest(id,Transform3D(Basis.IDENTITY,offset))
	func _init() -> void:
		add_child(rig)
		add_child(adaptive_actor)
		adaptive_actor.rig=rig
		_bone("pelvis","",Vector3(0,0.30,0))
		_bone("spine_01","pelvis",Vector3(0,0.08,0))
		_bone("spine_02","spine_01",Vector3(0,0.08,0))
		_bone("head","spine_02",Vector3(0,0.23,0))
		for side: String in ["_l","_r"]:
			var s := 1.0 if side=="_l" else -1.0
			_bone("upperarm"+side,"spine_02",Vector3(s*0.13,0.09,0.027))
			_bone("lowerarm"+side,"upperarm"+side,Vector3(s*0.15,-0.03,0))
			_bone("hand"+side,"lowerarm"+side,Vector3(s*0.13,-0.02,0))
		rig.reset_bone_poses()
	func player_skeleton() -> Skeleton3D:
		return rig

class TestGlen extends Node3D:
	var opening := TestOpening.new()
	func _init() -> void:
		add_child(opening)

var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> void:
	if not ok:
		failures+=1
		printerr("FAIL: "+detail)

func _same_pose(rig: Skeleton3D, before: Array[Transform3D]) -> bool:
	for i in before.size():
		if not rig.get_bone_pose(i).is_equal_approx(before[i]):
			return false
	return true

func _palm(rig: Skeleton3D, side: String) -> Vector3:
	var id := rig.find_bone("hand"+side)
	var offset := POSE.station_palm_offset(rig,StringName("hand"+side))
	return (rig.get_bone_global_pose(id)*offset).origin

func _run() -> void:
	var glen := TestGlen.new()
	root.add_child(glen)
	var press := PRESS.new()
	glen.add_child(press)
	# The worker faces the press from its +Z side.
	press.transform=Transform3D(Basis(Vector3.UP,PI),Vector3(-0.135,0.297,0.416))
	var hands := HANDS.new()
	_check(not hands.begin(press),"Setup is required")
	hands.setup(glen)
	var rig := glen.opening.rig
	var before: Array[Transform3D]=[]
	for i in rig.get_bone_count():
		before.append(rig.get_bone_pose(i))
	var rig_frame := rig.global_transform
	var press_frame := press.global_transform
	_check(hands.begin(press) and not hands.begin(press),"Only one performance may own the hands")
	hands.pose(0.2,0.0,0.0)
	_check(glen.opening.adaptive_actor.samples==0 and _same_pose(rig,before),
		"Preview leaves the rig untouched")
	_check(not hands.gap().is_finite(),"Preview does not report a false contact")
	press.present("bilberry",1.0,0.0,0.0)
	hands.pose(0.016,1.0,0.0)
	var first := _palm(rig,"_l")
	_check(hands.gap().is_finite() and hands.gap().length()<0.06,
		"Both palms reach the unpressed live grip")
	press.present("bilberry",1.0,1.0,0.0)
	hands.pose(0.016,1.0,1.0)
	_check(first.distance_to(_palm(rig,"_l"))>0.025,"The palm follows the moving lever")
	_check(hands.gap().is_finite() and hands.gap().length()<0.06,
		"Both palms stay on the pressed handle")
	_check(rig.global_transform.is_equal_approx(rig_frame) and press.global_transform.is_equal_approx(press_frame),
		"The driver leaves the actor and press transforms to the caller")
	hands.pose(0.016,0.0,0.0)
	_check(_same_pose(rig,before),"Release returns the original skeleton pose")
	hands.pose(0.016,0.8,0.5)
	hands.finish()
	hands.finish()
	_check(not hands.active() and _same_pose(rig,before),"Cancellation and repeated finish are safe")
	glen.free()
	if failures==0:
		print("PASS: Dye press contact, preview and restoration")
	quit(1 if failures else 0)
