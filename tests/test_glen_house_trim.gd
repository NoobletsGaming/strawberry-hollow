extends "res://tests/sandboxed_test.gd"

const HOUSE := preload("res://features/hollow/glen/visitors/mouse/house.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var house := HOUSE.new()
	root.add_child(house)
	house.setup()
	house.set_build(3.0)
	var good := true
	good = good and HOUSE.accent_for("0000") == Color("ffb09c")
	good = good and HOUSE.accent_for("2222") == Color("d2b1ff")
	for roof in range(3):
		house.configure(roof, "0000", true, 0.5)
		good = good and house.anchor("rest").origin.distance_to(Vector3(0, 0.12, -0.22)) < 0.001
		good = good and house.get_child_count() > 0
	house.free()
	if good:
		print("PASS: House trim and anchors")
	quit(0 if good else 1)
