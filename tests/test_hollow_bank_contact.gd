extends "res://tests/sandboxed_test.gd"
## The bank contact solver is read-only and respects the authored anchors.

const CONTACT := preload("res://features/character/finishes/bank_contact.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, description: String) -> void:
	if ok: print("PASS: ", description)
	else:
		failures += 1
		printerr("FAIL: ", description)

func _flat(_x: float, _z: float) -> float:
	return 0.

func _run() -> void:
	var rig := Skeleton3D.new()
	root.add_child(rig)
	var pelvis := rig.add_bone("pelvis")
	rig.set_bone_rest(pelvis, Transform3D(Basis.IDENTITY, Vector3(0, .30, 0)))
	rig.reset_bone_poses()
	rig.force_update_all_bone_transforms()
	var contact := CONTACT.new(rig)
	var before := rig.global_transform
	var point: Dictionary = contact.support(Transform3D.IDENTITY, _flat)
	_check(str(point.bone) == "pelvis" and absf(float(point.gap) - .21) < .002,
		"The oriented pelvis proxy finds the flat surface")
	_check(is_zero_approx(contact.correction(Transform3D.IDENTITY, _flat, 0.))
		and is_zero_approx(contact.correction(Transform3D.IDENTITY, _flat, .12) + .10)
		and is_zero_approx(contact.correction(Transform3D.IDENTITY, _flat, .44) + .10)
		and is_zero_approx(contact.correction(Transform3D.IDENTITY, _flat, 1.33) + .10),
		"The slide settles gradually and bounds its correction")
	for t: float in [1.8, 2.49, 3.3, 3.57, 3.62]:
		_check(is_zero_approx(contact.correction(Transform3D.IDENTITY, _flat, t)),
			"The hand and sole anchors stay authoritative at %.2f" % t)
	_check(is_zero_approx(contact.correction(Transform3D.IDENTITY, _flat, 4.44)),
		"An airborne pose is not pulled toward the ground")
	_check(contact.correction(Transform3D.IDENTITY, _flat, 5.2) < 0.
		and contact.correction(Transform3D.IDENTITY, _flat, 6.5) < 0.
		and is_zero_approx(contact.correction(Transform3D.IDENTITY, _flat, 6.85)),
		"Landing settles and the correction fades before sitting up")
	_check(rig.global_transform.is_equal_approx(before), "The helper does not move the actor")
	rig.position.y = -.4
	_check(is_equal_approx(contact.correction(Transform3D.IDENTITY, _flat, 4.44), .10),
		"Flight still prevents bounded penetration")
	rig.free()
	await process_frame
	print("HOLLOW BANK CONTACT ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
