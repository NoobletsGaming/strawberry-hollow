extends "res://tests/sandboxed_test.gd"
## Local-space dimensions, reversible folds and dye for the doorstep parcel.

const PARCEL = preload("res://features/hollow/glen/visitors/hazel/oak_parcel.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + detail)

func _run() -> void:
	var parcel := PARCEL.new()
	root.add_child(parcel)
	parcel.ribbon(Color("657f9d"),Color("d8af68"))
	parcel.reveal(0.50)
	parcel.setup()
	var sides: Array = parcel.get("_sides")
	var flaps: Array = parcel.get("_flaps")
	var roll: Node3D = parcel.get("_roll")
	var tail: Node3D = parcel.get("_tail")
	var bow: Node3D = parcel.get("_bow")
	var count := parcel.get_child_count()
	parcel.setup()
	_check(parcel.get_child_count()==count, "Setup is idempotent")
	_check(sides.size()==4 and flaps.size()==4, "Four independent folded sides")
	_check(sides[0].rotation.x>0.0 and sides[0].rotation.x<PI*0.5, "Pre-setup reveal is retained")
	var primary: StandardMaterial3D = parcel.get("_primary")
	var secondary: StandardMaterial3D = parcel.get("_secondary")
	_check(primary.albedo_color.is_equal_approx(Color("657f9d")), "Primary ribbon dye survives setup")
	_check(secondary.albedo_color.is_equal_approx(Color("d8af68")), "Secondary ribbon dye survives setup")
	parcel.reveal(0.0)
	_check(is_zero_approx(sides[0].rotation.x), "Closed side remains upright")
	_check(parcel.knot().distance_to(Vector3(0,0.046,0))<0.001, "Knot matches the closed parcel")
	var closed_roll := roll.transform
	parcel.reveal(0.32)
	_check(is_zero_approx(sides[0].rotation.x), "Bow releases before paper opens")
	parcel.reveal(0.58)
	var middle_side: Transform3D = sides[0].transform
	var middle_flap: Transform3D = flaps[0].transform
	var middle_roll := roll.transform
	_check(sides[0].rotation.x>0.0 and sides[0].rotation.x<PI*0.5, "Side is hinged at mid-reveal")
	_check(roll.position.y>closed_roll.origin.y, "Swatch lifts over the folding paper")
	parcel.reveal(1.0)
	for i in range(4):
		_check(absf((sides[i] as Node3D).rotation.x-PI*0.5)<0.001, "Side settles flat")
		_check(absf((flaps[i] as Node3D).rotation.x-PI*0.5)<0.001, "Flap settles flat")
	_check(tail.visible and absf(tail.scale.z-1.0)<0.001, "Woven tail is fully released")
	var tip: Vector3 = parcel.gift_tip()
	_check(tip.is_finite() and tip.y>=PARCEL.FLOOR-0.001, "Gift tip rests above the paper")
	_check(tip.distance_to(roll.transform*(tail.transform*Vector3(0,0,PARCEL.TAIL_LENGTH)))<0.0001,
		"Gift landmark follows the actual cloth")
	_check(bow.position.y>=PARCEL.FLOOR-0.001, "Loose bow rests above the paper")
	parcel.reveal(0.58)
	_check((sides[0] as Node3D).transform.is_equal_approx(middle_side), "Side fold reverses")
	_check((flaps[0] as Node3D).transform.is_equal_approx(middle_flap), "Top fold reverses")
	_check(roll.transform.is_equal_approx(middle_roll), "Swatch motion reverses")
	parcel.reveal(-1.0)
	_check(roll.transform.is_equal_approx(closed_roll), "Progress clamps back to closed")
	parcel.free()
	if failures == 0:
		print("PASS: Oak parcel folds, swatch and dye")
	quit(1 if failures else 0)
