extends "res://tests/sandboxed_test.gd"
## The cabin uses its own clock and native facial controls. Other actors and
## the seated skeleton must remain independent of these small expressions.

const VISUAL := preload("res://features/character/chibi_visual.tscn")
const FACE := preload("res://features/character/hero_face.gd")
const RIDE := preload("res://features/character/finishes/ride_expression.gd")
const EXPRESSION := preload("res://features/character/finishes/chibi_expression.gd")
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
	var face := FACE.new()
	var other := FACE.new()
	face.automatic_blink = false
	other.automatic_blink = false
	face.transition_seconds = 0.0
	other.transition_seconds = 0.0
	root.add_child(first)
	root.add_child(second)
	root.add_child(face)
	root.add_child(other)
	_check(face.bind(first) > 0 and other.bind(second) > 0, "Both native faces bind")
	var eyes := first.find_child("ExpressionEyes", true, false) as MeshInstance3D
	var mouth := first.find_child("ExpressionMouth", true, false) as MeshInstance3D
	var other_eyes := second.find_child("ExpressionEyes", true, false) as MeshInstance3D
	_check(eyes != null and mouth != null and other_eyes != null, "Native eyes and mouth remain available")
	if eyes and mouth and other_eyes:
		RIDE.apply(face, .43)
		other.advance_face(0.0)
		_check(_shape(eyes, "LookRight") > .30 and _shape(eyes, "LookLeft") < .01,
			"The eyes lead the first look towards the window")
		_check(_shape(other_eyes, "LookRight") < .01, "The other actor does not inherit the look")
		RIDE.apply(face, 3.22)
		_check(_shape(eyes, "BlinkL") > .9 or _shape(eyes, "Blink") > .9,
			"The brief cabin blink reaches the native eyelids")
		RIDE.apply(face, 4.60)
		_check(_shape(eyes, "LookLeft") > .15 and _shape(mouth, "Happy") < .01,
			"The uncertain glance returns to the family without a broad smile")
		RIDE.apply(face, 29.35)
		_check(_shape(mouth, "OO") > .18 and _shape(mouth, "Happy") > .20,
			"A small rounded mouth accompanies the boat announcement")
		RIDE.apply(face, 32.25)
		_check(_shape(mouth, "Happy") > .35 and _shape(eyes, "LookLeft") > .10,
			"The reply produces a small smile directed towards Mum")
		EXPRESSION.release(face)
	var bounded := true
	for i in 1001:
		var sample: Dictionary = RIDE.sample(float(i) * .05)
		for value: float in sample.values():
			bounded = bounded and is_finite(value) and value >= 0.0 and value <= 1.0
		bounded = bounded and (float(sample.LookLeft) < .001 or float(sample.LookRight) < .001)
	_check(bounded and RIDE.sample(NAN) == RIDE.sample(0.0), "Samples are finite and never oppose the eyes")
	_check(RIDE.sample(4.6) == RIDE.sample(4.6) and float(RIDE.sample(3.5).BlinkL) < .01,
		"Seeking is deterministic and the blink releases")
	face.free()
	other.free()
	first.free()
	second.free()
	await process_frame
	await process_frame
	print("HOLLOW RIDE EXPRESSION ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)

func _shape(part: MeshInstance3D, shape: String) -> float:
	if part.mesh == null: return 0.0
	for i in part.mesh.get_blend_shape_count():
		if str(part.mesh.get_blend_shape_name(i)) == shape: return part.get_blend_shape_value(i)
	return 0.0
