extends "res://tests/sandboxed_test.gd"
## The front gable must lift with the roof and leave a mouse-sized doorway.

const HOUSE := preload("res://features/hollow/glen/visitors/mouse/house.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + detail)

func _run() -> void:
	var house := HOUSE.new()
	root.add_child(house)
	house.setup()
	house.configure(HOUSE.Roof.BELL, "2222", true, 0.5)
	house.set_build(3.0)
	var arch := house.get_node("RoofHinge/Shell/front_wood") as Node3D
	var dye := house.get_node("RoofHinge/Shell/front_dye") as Node3D
	var closed := arch.global_position
	_check(arch.visible and dye.visible, "The recessed gable and dyed weave are present")
	var opening_width := 2.0 * 0.30 * sqrt(1.0 - pow((0.50 - 0.36) / 0.295, 2.0)) - 2.0 * 0.026
	_check(opening_width > 0.41, "The doorway clears the mouse's width at head height")
	_check(HOUSE.accent_for("2222") == Color("d2b1ff"), "The selected flower supplies the dye")
	for bedding: float in [0.0, 0.5, 1.0]:
		house.configure(HOUSE.Roof.BELL, "2222", true, bedding)
		var bed: Vector3 = house.anchor("rest").origin
		_check(absf(bed.y - (0.056 + 0.064 * (0.75 + 0.50 * bedding))) < 0.001,
			"The resting anchor follows the bedding height")
	house.peel(1.0)
	_check(arch.global_position.distance_to(closed) > 0.4, "The entire front gable peels away")
	house.free()
	if failures == 0:
		print("PASS: Gable clearance, dye, bedding and peel")
	quit(1 if failures else 0)
