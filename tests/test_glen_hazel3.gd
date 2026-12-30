extends "res://tests/sandboxed_test.gd"
## Shape and contact checks for Hazel's continuous sculpt.

const HAZEL = preload("res://features/hollow/glen/visitors/hazel/hazel.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + detail)

func _run() -> void:
	var hazel := HAZEL.new()
	root.add_child(hazel)
	hazel.setup()
	var phi := acos(-0.37)
	var muzzle: Vector3 = hazel._skull_point(phi,PI*0.5)
	_check(muzzle.z > sin(phi)+0.20, "Muzzle projects from the continuous skull")
	var rear: Vector3 = hazel._skull_point(phi,PI*1.5)
	_check(absf(rear.z+sin(phi)) < 0.002, "Muzzle does not deform the back of the head")
	for i in range(1,32):
		var angle := PI*float(i)/32.0
		for j in range(40):
			var az := TAU*float(j)/40.0
			var p: Vector3 = hazel._skull_point(angle,az)
			var du: Vector3 = hazel._skull_point(angle,az+0.001)-hazel._skull_point(angle,az-0.001)
			var dv: Vector3 = hazel._skull_point(angle+0.001,az)-hazel._skull_point(angle-0.001,az)
			_check(p.is_finite() and du.cross(dv).length_squared() > 0.000000000000001, "Sculpt has a valid surface normal")
	var shadow: MeshInstance3D = hazel.get("_body_shadow")
	var paws: Array = hazel.get("_paw_shadows")
	_check(shadow != null and paws.size() == 4, "Contact shadows are mounted")
	_check(absf(shadow.position.y-0.005) < 0.001, "Body shadow stays at the ground")
	hazel.act("greet",0.5)
	_check(not (paws[1] as MeshInstance3D).visible, "Raised greeting paw leaves its contact shadow")
	hazel.act("idle",0.0)
	_check((paws[1] as MeshInstance3D).visible, "Resting paw restores its contact shadow")
	hazel.free()
	if failures == 0:
		print("PASS: Hazel continuous sculpt and contact")
	quit(1 if failures else 0)
