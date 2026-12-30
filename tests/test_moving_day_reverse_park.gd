extends "res://tests/sandboxed_test.gd"
## The car comes to rest, changes gear and backs up the drive.

const ROUTE := preload("res://levels/act_i/ride_route.gd")
const PATH := preload("res://features/act_opening/ride_path.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL: " + label)

func _run() -> void:
	var curve := ROUTE.make_curve()
	var length := curve.get_baked_length()
	var turn := ROUTE.reverse_distance(curve)
	_check(turn > length * 0.72 and turn < length, "The turning point follows the street")
	var last := -1.0
	for tick in 1001:
		var t := float(tick) * 0.05
		var d := PATH.distance_at(t, length, turn)
		_check(d >= last - 0.0001 and d <= length + 0.0001, "Travel follows the route without overshoot")
		last = d
	var before := PATH.frame_at(curve, PATH.distance_at(44.95, length, turn), turn)
	var stop := PATH.frame_at(curve, PATH.distance_at(45.0, length, turn), turn)
	var after := PATH.frame_at(curve, PATH.distance_at(45.05, length, turn), turn)
	_check(before.origin.distance_to(stop.origin) < 0.02 and after.origin.distance_to(stop.origin) < 0.02,
		"The car stops before changing gear")
	_check((-before.basis.z).dot(-after.basis.z) > 0.95, "The chassis does not spin when reversing")
	var parked := PATH.frame_at(curve, length, turn)
	_check(parked.origin.distance_to(Vector3(-8, 0, 5)) < 0.02, "The car parks at the drive")
	_check((-parked.basis.z).dot(Vector3.BACK) > 0.99, "The bonnet faces the street")
	_check(ROUTE.PARK_EYE.y < 1.5, "The street lens is at child eye height")
	# Arrival 017B keeps a complete car in the left third and a clear porch
	# on the right. Check the conservative body envelope at 16:9.
	var lens := Basis.looking_at(ROUTE.PARK_FOCUS - ROUTE.PARK_EYE, Vector3.UP).inverse()
	var span := 2.0 * tan(deg_to_rad(ROUTE.PARK_FOV * 0.5)) * 16.0 / 9.0
	for x: float in [-1.10, 1.10]:
		for z: float in [-2.25, 2.25]:
			for y: float in [0.0, 2.15]:
				var corner := lens * ((parked * Vector3(x,y,z)) - ROUTE.PARK_EYE)
				var u := 0.5 + corner.x / (-corner.z * span)
				_check(corner.z < 0.0 and u >= 0.015 and u < 0.34, "Parked car stays fully in the left third")
	var porch := lens * (Vector3(3.0, 1.2, 2.7) - ROUTE.PARK_EYE)
	var entry := 0.5 + porch.x / (-porch.z * span)
	_check(entry > 0.60 and entry < 0.75, "There is a view of the path past the front door")
	print("MOVING_DAY_REVERSE_PARK ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(1 if failures else 0)
