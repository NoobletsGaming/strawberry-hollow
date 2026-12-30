extends "res://tests/sandboxed_test.gd"
## Checks for the fitted Cress face and independent blink controls.

const ATELIER = preload("res://features/hollow/glen/visitors/cress/atelier.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + detail)

func _run() -> void:
	var art := ATELIER.new()
	var phi := acos(-0.16)
	var tip: Vector3 = art._face_point(phi,PI*0.5)
	var back: Vector3 = art._face_point(phi,PI*1.5)
	_check(tip.z > sin(phi)+0.18, "The nose grows from the face")
	_check(absf(back.z+sin(phi)) < 0.001, "The back of the head stays unchanged")
	for i in range(1,24):
		for j in range(32):
			var p := PI*float(i)/24.0
			var a := TAU*float(j)/32.0
			var da: Vector3 = art._face_point(p,a+0.001)-art._face_point(p,a-0.001)
			var dp: Vector3 = art._face_point(p+0.001,a)-art._face_point(p-0.001,a)
			_check(da.cross(dp).length_squared() > 0.000000000000001, "Face surface has valid normals")
	var host := Node3D.new()
	root.add_child(host)
	var anchors := {}
	for bone: String in ["head","spine","pelvis","arm_l","arm_r","leg_l","leg_r","wing_l","wing_r"]:
		var anchor := Node3D.new()
		host.add_child(anchor)
		anchors[bone]=anchor
	var controls: Dictionary = art.build(anchors)
	_check(controls.brows.size()==2 and controls.lips.size()==2, "Expression controls remain paired")
	art.face_pose(0.05,Vector2(0.04,-0.02))
	var material: ShaderMaterial = art.get("_face_mat")
	_check(is_equal_approx(float(material.get_shader_parameter("eye_open")),0.05), "Blink controls the fitted eyes")
	_check(Vector2(material.get_shader_parameter("eye_look")).is_equal_approx(Vector2(0.04,-0.02)), "Gaze reaches the face material")
	host.free()
	if failures == 0:
		print("PASS: Cress face sculpt and expression controls")
	quit(1 if failures else 0)
