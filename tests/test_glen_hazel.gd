extends "res://tests/sandboxed_test.gd"
## Numeric contract for ground contact, reach, independent props and gestures.

const HAZEL = preload("res://features/hollow/glen/visitors/hazel/hazel.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + detail)

func _grips(hazel: HAZEL, frame: Transform3D, width: float, label: String) -> void:
	var paws: Array[Vector3] = hazel.paws()
	_check(paws.size() == 4, label + " has four paws")
	if paws.size() != 4:
		return
	for i in range(2):
		var side := -1.0 if i == 0 else 1.0
		var point := frame * Vector3(side * width, 0.0, 0.0)
		_check(hazel.can_reach(point, side), label + " is within anatomical reach")
		_check(paws[i].distance_to(point) < 0.001, label + " remains in contact")

func _run() -> void:
	var hazel := HAZEL.new()
	root.add_child(hazel)
	hazel.cache(Vector3(0.0, 0.0, 0.31))
	hazel.show_cache(true)
	hazel.show_acorn(true)
	hazel.ribbon(Color("608eab"))
	hazel.setup()
	var count := hazel.find_children("*", "MeshInstance3D", true, false).size()
	hazel.setup()
	_check(count == hazel.find_children("*", "MeshInstance3D", true, false).size(), "Setup is idempotent")
	_check(count > 25 and count < 125, "Mesh count remains modest")
	var parcel: Node3D = hazel.get("_parcel")
	var acorn: Node3D = hazel.get("_acorn")
	var cache: Node3D = hazel.get("_cache")
	_check(not parcel.visible and acorn.visible and cache.visible, "Props can be parked independently")
	hazel.show_acorn(false)
	hazel.show_cache(false)
	hazel.show_parcel(true)
	_check(parcel.visible and not acorn.visible and not cache.visible, "Parcel visibility is independent")
	var items: Object = hazel.get("_items")
	var ribbon: StandardMaterial3D = items.get("_ribbon")
	_check(ribbon.albedo_color.is_equal_approx(Color("608eab")), "Ribbon follows the supplied flower colour")
	for i in range(21):
		hazel.act("idle", 0.0)
		hazel.advance(0.055, 18.0, float(i) / 20.0)
		for foot: Vector3 in hazel.paws():
			_check(foot.is_finite() and foot.y >= 0.0 and foot.y < 0.20, "Gait stays above the ground")
	_check(hazel.head().is_finite() and hazel.nose().is_finite() and hazel.tail_tip().is_finite(), "Face and tail landmarks are finite")
	hazel.advance(0.0, 18.0, 0.0)
	hazel.watch(Vector3(1.0, 0.7, 1.0))
	hazel.act("greet", 0.5)
	_check(hazel.paws()[1].y > 0.14, "Greeting lifts a forepaw")
	hazel.watch(Vector3.INF)
	hazel.act("crouch", 1.0)
	for i in range(5, 21):
		hazel.act("lift", float(i) / 20.0)
		_grips(hazel, hazel.parcel_frame(), HAZEL.PARCEL_GRIP, "Lift")
	for i in range(0, 16):
		hazel.act("set", float(i) / 20.0)
		_grips(hazel, hazel.parcel_frame(), HAZEL.PARCEL_GRIP, "Set")
	hazel.act("recover", 1.0)
	hazel.act("dig", 0.5)
	var flap: Node3D = hazel.get("_flap")
	_check(flap.rotation.x < -0.5, "Digging lifts the hinged leaf")
	for i in range(6, 21):
		hazel.act("find", float(i) / 20.0)
		_grips(hazel, hazel.acorn_frame(), HAZEL.ACORN_GRIP, "Find")
	hazel.act("carry_acorn", 1.0)
	_grips(hazel, hazel.acorn_frame(), HAZEL.ACORN_GRIP, "Carry acorn")
	hazel.free()
	if failures == 0:
		print("PASS: Hazel geometry, gestures and contact")
	quit(1 if failures else 0)
