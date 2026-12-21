extends "res://tests/sandboxed_test.gd"

const STUDY := preload("res://tools/chibi_expression_study.gd")
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var neutral := STUDY.sample(0.0)
	var look := STUDY.sample(1.22)
	var curious := STUDY.sample(1.95)
	var surprise := STUDY.sample(2.30)
	var smile := STUDY.sample(2.95)
	var end := STUDY.sample(59.0 / STUDY.FPS)
	check(neutral.LookLeft == 0.0 and neutral.Happy == 0.0, "Neutral start")
	check(look.LookLeft > 0.0 and look.head_yaw == 0.0, "Gaze leads the head")
	check(curious.head_yaw > 0.28 and curious.BrowUpL > 3.0 * curious.BrowUpR
		and curious.inspect > 0.99 and curious.Happy == 0.0, "Asymmetric curiosity")
	check(surprise.realize > 0.99 and surprise.Happy == 0.0, "Distinct surprise")
	check(smile.Happy > 0.99 and smile.inspect == 0.0, "Distinct delight")
	check(end.LookLeft == 0.0 and end.Happy < 0.02 and end.head_yaw == 0.0, "Return to neutral")
	for frame in STUDY.FRAME_COUNT:
		var pose := STUDY.sample(float(frame) / STUDY.FPS)
		for channel in STUDY.CHANNELS:
			check(pose[channel] >= 0.0 and pose[channel] <= 1.0, "Bounded " + channel)
	var actor = load("res://features/character/chibi.tscn").instantiate()
	root.add_child(actor)
	var face = actor.get_node("HeroFace")
	face.automatic_blink = false
	face.transition_seconds = 0.0
	var details = face.get("_details")
	for mood in ["curious", "surprised", "happy"]:
		check(face.set_expression(mood), "Accept " + mood)
		face.advance_face(0.0)
		check(face.get_expression() == mood, "Select " + mood)
		check(details.curious_mouth.visible == (mood == "curious"), "Curious mouth " + mood)
		check(details.round_mouth.visible == (mood == "surprised"), "Round mouth " + mood)
	face.set_expression("neutral")
	face.set_control("LookLeft", 1.0)
	face.advance_face(0.0)
	check(face.get_expression() == "neutral", "Gaze alone keeps the named pose")
	check(not details.curious_mouth.visible and not details.round_mouth.visible, "Gaze has no aperture")
	check(face.play_visemes([{"time": 0.0, "viseme": "AA"}]), "Start speech")
	face.set_expression("surprised")
	face.advance_face(0.1)
	check(not details.curious_mouth.visible and not details.round_mouth.visible, "Speech owns mouth")
	face.stop_visemes()
	face.set_control("BrowUpL", 1.0)
	face.clear_control()
	face.set_expression("neutral")
	face.advance_face(0.0)
	check(face.get_expression() == "neutral", "Reset expression")
	check(not details.curious_mouth.visible and not details.round_mouth.visible, "Neutral has no aperture")
	for binding in face._bindings:
		for key in binding.indices:
			check(is_zero_approx(binding.mesh.get_blend_shape_value(binding.indices[key])),
				"Reset mesh " + key)
	actor.queue_free()
	print("CHIBI_EXPRESSION_STUDY failures=", failures)
	quit(1 if failures else 0)


func check(ok: bool, description: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL ", description)
