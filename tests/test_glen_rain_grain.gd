extends "res://tests/sandboxed_test.gd"
## The effect is a local, reversible sample of the hand gesture. No renderer
## or clock is needed to check contact, bounds and cleanup.

const GRAIN := preload("res://features/hollow/glen/rain/grain.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + message)

func _run() -> void:
	var grain := GRAIN.new()
	root.add_child(grain)
	var finger := Vector3(0.04, 0.09, -0.02)
	var soil := Vector3(0.02, 0.01, -0.03)
	grain.show_at("sow", "0000", 0.0, finger, soil, 0)
	_check(not grain.visible, "An unbuilt effect stays hidden")
	grain.setup()
	grain.setup()
	_check(grain.get_child_count() == 2 and not grain.visible, "Setup is idempotent")
	grain.show_at("sow", "0124", 0.42, finger, soil, 0)
	_check(grain._seed.visible and grain._seed.position.distance_to(finger + Vector3.DOWN * 0.002) < 0.0001,
		"The seed rests at the actual fingertip before release")
	grain.show_at("sow", "0124", 0.50, finger, soil, 0)
	_check(grain._seed.position.y < finger.y and grain._seed.position.y > soil.y,
		"The seed falls between finger and soil")
	grain.show_at("sow", "0124", GRAIN.CONTACT, finger, soil, 0)
	_check(grain._seed.position.distance_to(soil + Vector3.UP * 0.002) < 0.0001,
		"The seed meets the soil at contact")
	grain.show_at("sow", "0124", 0.68, finger, soil, 0)
	_check(not grain._seed.visible, "The seed disappears after settling")
	var head := Vector3(0.0, 0.12, 0.0)
	var hand := head + Vector3(0.02, 0.04, 0.01)
	grain.show_at("pollen", "2341", GRAIN.CONTACT, hand, head, 1)
	_check(grain._motes.multimesh.visible_instance_count == 0, "Pollen waits for contact")
	grain.show_at("pollen", "2341", 0.78, hand, head, 1)
	var batch: MultiMesh = grain._motes.multimesh
	_check(batch.visible_instance_count > 0 and batch.visible_instance_count <= GRAIN.COUNT,
		"Pollen uses the small shared batch")
	var first: Transform3D = grain.poses[0]
	if DisplayServer.get_name()!="headless":
		_check(first.is_equal_approx(batch.get_instance_transform(0)), "The rendered pollen matches the palm")
	_check(first.origin.distance_to(head) < 0.16, "Pollen stays near the flower and hand")
	grain.show_at("pollen", "2341", 0.78, hand, head, 1)
	_check(first.is_equal_approx(grain.poses[0]), "Equal samples give the same motion")
	grain.show_at("print", "5554", 0.85, hand, head, 3)
	_check(batch.visible_instance_count > 0 and not grain._seed.visible, "Print releases a few petals")
	for i in range(batch.visible_instance_count):
		var at: Transform3D = grain.poses[i]
		if DisplayServer.get_name()!="headless":
			_check(at.is_equal_approx(batch.get_instance_transform(i)), "The actual petal follows the flower")
		_check(at.basis.determinant()>0 and at.origin.distance_to(head) < 0.06,
			"Print stays near its flower")
	grain.show_at("print", "5554", 1.25, hand, head, 3)
	_check(not grain.visible and batch.visible_instance_count == 0, "Release clears the batch")
	grain.show_at("sow", "0000", NAN, finger, soil, 0)
	_check(not grain.visible, "Nonfinite time is rejected")
	grain.show_at("pollen", "0000", 0.8, Vector3.INF, head, 0)
	_check(not grain.visible, "Nonfinite points are rejected")
	grain.show_at("other", "0000", 0.8, finger, soil, 0)
	_check(not grain.visible, "Unknown actions are hidden")
	grain.show_at("sow", "invalid", 0.1, finger, soil, 0)
	_check(grain._seed.visible, "An invalid line safely uses the default hue")
	grain.stop()
	_check(not grain.visible and not grain._seed.visible and batch.visible_instance_count == 0,
		"Stop clears both views")
	grain.free()
	if failures == 0:
		print("PASS: Glen rain grain")
	quit(1 if failures else 0)
