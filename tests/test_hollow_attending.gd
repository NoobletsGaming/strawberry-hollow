extends "res://tests/sandboxed_test.gd"
## Story acting never changes the motor. Listening follows a speaker, emotional
## accents settle, and idle gestures require a genuinely stationary actor.

const ACT := preload("res://features/character/finishes/chibi_attending.gd")
const CHIBI := preload("res://features/character/chibi_visual.tscn")

class FaceSpy extends Node:
	var values: Dictionary = {}
	func set_control(channel: String, value: float) -> void: values[channel] = value
	func clear_control(channel: String) -> void: values.erase(channel)

var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if ok: print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)

func _run() -> void:
	var options := {"goggles": true, "scarf": true, "variation": 0.}
	var moving := ACT.sample(&"free", 20., &"neutral", -1., 0., options)
	var speaking := ACT.sample(&"speak", 1., &"excited", .35, 20., options)
	var idle := ACT.sample(&"free", 5., &"neutral", -1., 4.5, options)
	var scarf := ACT.sample(&"free", 11., &"neutral", -1., 10.5, options)
	var no_gear := ACT.sample(&"free", 5., &"neutral", -1., 4.5, {})
	_check(moving.weight == 0. and moving.idle == &"none", "Walking never triggers a stationary idle")
	_check(speaking.idle == &"none" and ACT.face_weights(speaking).has("LookLeft"),
		"Speaking keeps gaze without replacing speech visemes")
	_check(idle.idle == &"goggles" and idle.idle_weight > .9 and scarf.idle == &"scarf" \
		and no_gear.idle == &"none", "Settled gestures respect the actual gear")
	var surprised := ACT.sample(&"listen", 2., &"surprised", .32)
	var warm := ACT.sample(&"listen", 2., &"warm", .32)
	var thoughtful := ACT.sample(&"listen", 2., &"thoughtful", .32)
	var late := ACT.sample(&"listen", 5., &"surprised", 3.)
	_check(float(surprised.face.Surprise) > .35 and float(warm.face.Happy) > .24 \
		and thoughtful.gaze > 0., "Different spoken beats produce distinct reactions")
	_check(is_zero_approx(float(late.face.Surprise)) and ACT.sample(&"listen", 2., &"warm", .32) == warm,
		"Reactions settle and replay deterministically")
	var chibi := CHIBI.instantiate() as Node3D
	root.add_child(chibi)
	var rigs := chibi.find_children("*", "Skeleton3D", true, false)
	if rigs.is_empty():
		_check(false, "Chibi skeleton exists")
		chibi.free()
		quit(1)
		return
	var rig := rigs[0] as Skeleton3D
	rig.reset_bone_poses()
	var head := rig.find_bone("head")
	var spine := rig.find_bone("spine_02")
	var foot := rig.find_bone("foot_l")
	var old_head := rig.get_bone_pose(head)
	var old_spine := rig.get_bone_pose(spine)
	var old_foot := rig.get_bone_pose(foot)
	var target := rig.global_transform * (rig.get_bone_global_pose(head).origin + Vector3(.30, .09, .65))
	var gaze := ACT.apply_pose(rig, surprised, target)
	_check(not rig.get_bone_pose(head).is_equal_approx(old_head) and gaze > 0.,
		"The head and eyes turn toward the speaker")
	_check(rig.get_bone_pose(spine).is_equal_approx(old_spine) and rig.get_bone_pose(foot).is_equal_approx(old_foot),
		"Listening leaves the torso and feet of the base pose intact")
	rig.reset_bone_poses()
	var hand := rig.find_bone("hand_r")
	var old_hand := rig.get_bone_pose(hand)
	ACT.apply_pose(rig, moving)
	_check(rig.get_bone_pose(hand).is_equal_approx(old_hand), "Moving never touches the equipment")
	ACT.apply_pose(rig, idle)
	_check(not rig.get_bone_pose(hand).is_equal_approx(old_hand), "A settled idle can reach the goggles")
	var face := FaceSpy.new()
	root.add_child(face)
	face.values["AA"] = .6
	ACT.apply_face(face, ACT.face_weights(surprised, gaze))
	_check(face.values.has("Surprise") and face.values["AA"] == .6, "Reactions preserve speech controls")
	ACT.release_face(face)
	_check(face.values.size() == 1 and face.values.has("AA"), "Releasing restores only the acting channels")
	face.free()
	chibi.free()
	await process_frame
	print("HOLLOW ATTENDING ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
