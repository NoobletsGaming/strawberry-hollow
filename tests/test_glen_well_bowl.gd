extends "res://tests/sandboxed_test.gd"
## The Wellspring bowl follows its caller while its water stays level.

const BOWL := preload("res://features/hollow/glen/rain/well_bowl.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if ok:
		print("PASS: ", message)
	else:
		failures += 1
		push_error("FAIL: " + message)

func _run() -> void:
	var bowl := BOWL.new()
	var other := BOWL.new()
	root.add_child(bowl)
	root.add_child(other)
	bowl.present(0.8, -0.4, 2)
	bowl.setup()
	other.setup()
	bowl.setup()
	_check(bowl.get_child_count() == 2 and bowl._bowl.mesh == other._bowl.mesh
		and bowl._water.mesh == other._water.mesh, "Setup shares the clay and water meshes")
	_check(bowl._water_mat != other._water_mat and bowl._water.visible and not other._water.visible,
		"Each bowl has its own water level")
	var grip: Transform3D = bowl.grip_pose()
	var spout: Vector3 = bowl.spout()
	var box: AABB = bowl.bounds()
	_check(grip.origin.is_finite() and absf(grip.basis.determinant() - 1.0) < 0.001
		and grip.origin.z > 0.20 and spout.z < -0.21 and box.has_point(spout),
		"The handle and spout are on opposite sides")
	var flat: Vector2 = BOWL._water_limits(0.0)
	var tipped: Vector2 = BOWL._water_limits(-0.6)
	_check(flat.y > flat.x and tipped.y < flat.y and tipped.y > tipped.x,
		"The low lip limits the water as the spout tips down")
	var tilt := -0.4
	var level := lerpf(BOWL._water_limits(tilt).x, BOWL._water_limits(tilt).y, 0.8)
	var z := -0.08
	var on_plane := Vector3(0.02, (level + sin(tilt) * z) / cos(tilt), z)
	_check(absf(BOWL._level(on_plane, tilt) - level) < 0.00001
		and absf(float(bowl._water_mat.get_shader_parameter(&"water_level")) - level) < 0.00001,
		"Water plane and caller rotation agree")
	var transform_before: Transform3D = bowl.transform
	bowl.present(0.2, -0.9, 3)
	bowl.advance(0.3, 9.0)
	var phase: float = bowl._phase
	bowl.advance(INF, NAN)
	_check(bowl.transform == transform_before and phase == bowl._phase,
		"Presentation never moves the vessel or accepts non-finite time")
	bowl.present(0.0, 0.0, 0)
	_check(not bowl._water.visible, "An empty bowl has no water surface")
	bowl.present(NAN, INF, 99)
	_check(bowl._fill == 0.0 and bowl._tilt == 0.0 and bowl._season == 3,
		"Invalid values leave a safe empty vessel")
	var all_inside := true
	for s in 32:
		for j in 12:
			var p: Vector3 = BOWL._body_point(float(s), TAU * float(j) / 12.0)
			all_inside = all_inside and p.is_finite() and box.has_point(p)
	_check(all_inside, "The rounded body stays within its local bounds")
	bowl.free()
	other.free()
	quit(1 if failures else 0)
