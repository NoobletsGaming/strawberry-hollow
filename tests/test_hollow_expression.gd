extends "res://tests/sandboxed_test.gd"
## The story overlays must read on native shapes and leave other actors alone.

const VISUAL := preload("res://features/character/chibi_visual.tscn")
const FACE := preload("res://features/character/hero_face.gd")
const ACTING := preload("res://features/character/finishes/chibi_expression.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if ok:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)

func _run() -> void:
	var first := VISUAL.instantiate() as Node3D
	var second := VISUAL.instantiate() as Node3D
	root.add_child(first)
	root.add_child(second)
	var face := FACE.new()
	var other := FACE.new()
	face.automatic_blink = false
	other.automatic_blink = false
	face.transition_seconds = 0.0
	other.transition_seconds = 0.0
	root.add_child(face)
	root.add_child(other)
	_check(face.bind(first) > 0 and other.bind(second) > 0, "Both actors expose native facial shapes")
	face.set_expression("sad")
	face.set_control("Blink", 0.12)
	ACTING.apply(face, ACTING.bank(5.24))
	face.advance_face(0.0)
	other.advance_face(0.0)
	var eyes := first.find_child("ExpressionEyes", true, false) as MeshInstance3D
	var mouth := first.find_child("ExpressionMouth", true, false) as MeshInstance3D
	var other_eyes := second.find_child("ExpressionEyes", true, false) as MeshInstance3D
	_check(eyes != null and mouth != null and other_eyes != null, "Eye and mouth surfaces are available")
	if eyes and mouth and other_eyes:
		_check(_shape(eyes, "Blink") > 0.90 or _shape(eyes, "BlinkL") > 0.75,
			"The landing closes the eyelids briefly")
		_check(_shape(mouth, "MBP") > 0.25, "The landing presses the lips")
		_check(_shape(other_eyes, "Blink") < 0.01 and _shape(other_eyes, "Worried") < 0.01,
			"The second actor keeps its own expression")
		ACTING.apply(face, ACTING.bank(.845))
		face.advance_face(0.0)
		_check(_shape(eyes, "Blink") > .87 or _shape(eyes, "BlinkR") > .85,
			"The sliding heel gets a brief flinch")
		ACTING.apply(face, ACTING.bank(1.05))
		face.advance_face(0.0)
		_check(_shape(eyes, "LookRight") > .30 and _shape(eyes, "BlinkR") < .01
			and _shape(eyes, "BlinkL") < .01 and is_equal_approx(_shape(eyes, "Blink"), .12),
			"Both lids return to the scene's blink weight as her eyes follow the reaching hand")
		ACTING.apply(face, ACTING.meeting(18.65))
		face.advance_face(0.0)
		_check(_shape(mouth, "Happy") > 0.25 and _shape(mouth, "MBP") < 0.01,
			"The shy smile reaches the native mouth without a held swallow")
		_check(_shape(eyes, "LookLeft") > 0.15 and _shape(eyes, "LookRight") < 0.01,
			"The shared glance is visible on the native eyes")
		ACTING.release(face)
		face.advance_face(0.0)
		_check(_shape(mouth, "Sad") > 0.95 and _shape(mouth, "Happy") < 0.01,
			"Release restores the underlying expression")
		_check(_shape(eyes, "Blink") > 0.10, "Release retains controls owned by the scene")
	var bounded := true
	var opposed := false
	for scene in [ACTING.bank, ACTING.meeting]:
		for i in 701:
			var pose: Dictionary = scene.call(float(i) * 0.05)
			for value: float in pose.values():
				bounded = bounded and is_finite(value) and value >= 0.0 and value <= 1.0
			opposed = opposed or (float(pose.LookLeft) > 0.0 and float(pose.LookRight) > 0.0) \
				or (float(pose.BrowUpL) > 0.0 and float(pose.BrowDownL) > 0.0) \
				or (float(pose.BrowUpR) > 0.0 and float(pose.BrowDownR) > 0.0)
	_check(bounded and not opposed, "All samples stay bounded with no opposing gaze or brows")
	var scared := ACTING.bank(3.67)
	var brave := ACTING.bank(11.28)
	var shy := ACTING.meeting(18.65)
	_check(float(scared.Surprise) > 0.45 and float(scared.Happy) == 0.0 \
		and float(brave.Worried) > 0.15 and float(brave.BrowDownL) > 0.1 \
		and float(shy.Happy) > 0.25, "Fear, courage and the shy smile remain distinct")
	_check(ACTING.bank(9.28) == ACTING.bank(9.28) and float(ACTING.bank(9.28).MBP) > 0.3,
		"The map swallow is deterministic on a seek")
	_check(float(ACTING.bank(10.2).Sad) > .80 and float(ACTING.meeting(8.7).Sad) > .80 \
		and float(ACTING.meeting(8.7).Happy) == 0.0,
		"The lost moment and first meeting lower the mouth corners")
	face.free()
	other.free()
	first.free()
	second.free()
	await process_frame
	await process_frame
	print("HOLLOW EXPRESSION ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)

func _shape(part: MeshInstance3D, shape: String) -> float:
	if part.mesh == null:
		return 0.0
	for i in part.mesh.get_blend_shape_count():
		if str(part.mesh.get_blend_shape_name(i)) == shape:
			return part.get_blend_shape_value(i)
	return 0.0
