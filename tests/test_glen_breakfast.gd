extends "res://tests/sandboxed_test.gd"
## Geometric contract for the portable breakfast service.

const SERVICE := preload("res://features/hollow/glen/visitors/breakfast/service.tscn")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + detail)

func _run() -> void:
	var service = SERVICE.instantiate()
	root.add_child(service)
	service.setup()
	for i in 4:
		var seat: Transform3D = service.seat(i)
		var setting: Transform3D = service.setting(i)
		var inward := Vector3(-seat.origin.x, 0, -seat.origin.z).normalized()
		_check(seat.basis.z.dot(inward) > 0.999, "Seat %d faces the table" % i)
		_check(seat.origin.y > setting.origin.y - 0.31, "Seat %d has a useful height" % i)
		_check(setting.origin.length() < seat.origin.length(), "Setting %d is within the seat" % i)
		for j in i:
			_check(seat.origin.distance_to(service.seat(j).origin) > 1.4, "Seats %d and %d are distinct" % [i, j])
	var resting_bite: Transform3D = service.bite_frame(0)
	var resting_cup: Transform3D = service.sip_frame(0)
	var lip: Transform3D = service.mouth(0)
	lip.origin += Vector3(0.04, 0.03, 0.02)
	service.set_mouth(0, lip)
	service.pose([0.5, 0, 0, 0], [0.5, 0, 0, 0])
	_check(service.bite_frame(0).origin.distance_to(lip * Vector3(0, -.008, .055)) < 0.01, "The edge of the bite rests against the lips")
	_check(service.sip_frame(0).origin.distance_to(lip.origin) < 0.18, "Cup grip reaches the posed mouth")
	_check(service.bite_frame(0).origin.distance_to(resting_bite.origin) > 0.15, "Bite moves from the plate")
	service.pose([], [])
	_check(service.bite_frame(0).origin.distance_to(resting_bite.origin) < 0.01, "Bite rests on its plate")
	_check(service.sip_frame(0).origin.distance_to(resting_cup.origin) < 0.01, "Cup returns to its saucer")
	service.clear_mouth(0)
	_check(service.mouth(0).origin.distance_to(lip.origin) > 0.01, "Mouth override clears")
	service.queue_free()
	if failures == 0:
		print("PASS: Glen breakfast geometric contract")
	quit(1 if failures else 0)
