extends "res://tests/sandboxed_test.gd"

const MOODS := ["neutral","happy","excited","sad","surprised","scared","curious","confused","determined","sleepy","embarrassed","worried"]
const STEP := 1.0 / 60
var failures := 0

class DialogueClock extends Node:
	var stream_paused := false
	var playing := true
	var seconds := 0.0
	func get_playback_position():
		return seconds
	func is_playing():
		return playing

func _initialize():
	call_deferred("_run")

func check(ok, message):
	if not ok:
		printerr("FAIL ",message)
		failures += 1

func values(face):
	var result := {}
	for binding in face._bindings:
		for key in binding.indices:
			var weight = binding.mesh.get_blend_shape_value(binding.indices[key])
			check(is_finite(weight) and weight >= -0.001 and weight <= 1.001, key)
			result[key] = maxf(result.get(key,0.0),weight)
	for binding in face._bindings:
		if binding.mesh.name == "ExpressionEyes":
			var eyes := {}
			for key in binding.indices:
				eyes[key] = binding.mesh.get_blend_shape_value(binding.indices[key])
			result["_eyes"] = eyes
	return result

func _run():
	var scene = load("res://levels/rooftop_gym/rooftop_parkour_gym.tscn").instantiate()
	root.add_child(scene)
	await physics_frame
	await physics_frame
	var actor = scene.get_node("Player/Chibi")
	var presenter = actor.get_node("AnimationPresenter")
	var face = actor.get_node("HeroFace")
	var motion = presenter._accessory_motion
	check(face._bindings.size()==6 and values(face).size()==19,"face binding")
	check(motion._sprout_bone >= 0,"tuft")
	face.automatic_blink = false
	var idle = ShCharacterSnapshot.new(true)
	var fall = ShCharacterSnapshot.new(false,2,-10)
	var angles := {}
	for mood in MOODS:
		check(face.set_expression(mood),mood)
		for frame in 40:
			presenter._on_motion_updated(idle)
			face.advance_face(STEP)
		var angle = motion.get_tuft_acting_angle()
		angles[mood] = angle
		check(angle.is_finite(),mood)
		print("PORTRAIT ",JSON.stringify([mood,values(face),motion._angles.z + motion.get_tuft_acting_angle().x,motion._angles.w + motion.get_tuft_acting_angle().y]))
	check(angles.happy.distance_to(angles.sad) > 0.05,"happy & sad tuft distinction")
	face.set_expression("happy")
	face.set_control("BlinkL",1.0)
	face.set_control("BrowUpR",0.85)
	for frame in 45:
		presenter._on_motion_updated(fall)
		face.advance_face(STEP)
	var w = values(face)
	check(face.get_expression()=="happy","manual override")
	check(w.BlinkL > 0.95 and w.BlinkR < 0.05 and w.BrowUpR > 0.78,"independent wink & brow")
	print("PORTRAIT ",JSON.stringify(["wink",w,motion._angles.z + motion.get_tuft_acting_angle().x,motion._angles.w + motion.get_tuft_acting_angle().y]))
	face.clear_control("BlinkL")
	face.clear_control("BrowUpR")
	face.set_expression("neutral")
	for frame in 35:
		face.advance_face(STEP)
	for shape in ["AA","EE","OO","FV","MBP"]:
		face.play_visemes([{"time":0.0,"viseme":shape},{"time":0.5,"viseme":"MBP"}])
		for frame in 10:
			face.advance_face(STEP)
		var speech = values(face)
		check(speech[shape]>0.5,shape)
		print("PORTRAIT ",JSON.stringify([shape,speech,0,0]))
		face.stop_visemes()
	var clock := DialogueClock.new()
	face.add_child(clock)
	face.set_expression("happy")
	face.play_visemes([{"time":0.0,"viseme":"AA"},{"time":0.25,"viseme":"FV"},{"time":0.6,"viseme":"MBP"}],clock)
	clock.seconds = 0.35
	face.advance_face(STEP)
	check(values(face).FV > 0.95, "speech follows playback time")
	clock.stream_paused = true
	clock.seconds = 0.62
	face.advance_face(0.35)
	check(values(face).FV > 0.95, "speech holds on pause")
	clock.stream_paused = false
	face.advance_face(STEP)
	check(values(face).MBP > 0.95, "speech resumes")
	clock.playing = false
	face.advance_face(STEP)
	check(values(face).MBP == 0.0, "stop clears speech")
	face.clear_expression_override()
	var takeoff = ShCharacterSnapshot.new(false,2,4,Vector3.FORWARD,false,false,false,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,0,0,true)
	presenter._on_motion_updated(takeoff)
	check(face.get_expression()=="excited","takeoff")
	for frame in 45:
		presenter._on_motion_updated(fall)
		face.advance_face(STEP)
	check(face.get_expression()=="scared","automatic fall")
	presenter._on_motion_updated(idle)
	check(face.get_expression()=="happy","landing")
	face.react("embarrassed",0.25)
	check(face.get_expression()=="embarrassed","timed reaction")
	for frame in 75:
		presenter._on_motion_updated(idle)
		face.advance_face(STEP)
	check(face.get_expression()=="neutral","return to idle")
	actor.global_position = Vector3(0,-12,0)
	scene.get_node("AdaptiveSession").call("_physics_process", STEP)
	await process_frame
	await physics_frame
	check(face.get_expression()=="embarrassed","gym recovery")
	scene.free()
	print("PERSONALITY ", "PASS" if failures==0 else "FAIL")
	quit(0 if failures==0 else 1)
