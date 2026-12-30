extends "res://tests/sandboxed_test.gd"
## Checks the nursery's route frame, planting marks and independent visual state.

const NURSERY := preload("res://features/hollow/glen/blooms/cutting_nursery.gd")
const MAP := preload("res://features/hollow/glen/land/reach_map.gd")
const SHAPE := preload("res://features/hollow/glen/land/nursery_shape.gd")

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
	var bed := NURSERY.new()
	_check(bed.present(1, true, 0.6), "A saved occupied thumbprint can be supplied before setup")
	bed.setup()
	var count := bed.get_child_count()
	bed.setup()
	_check(count == 9 and bed.get_child_count() == count, "Setup creates exactly one set of pieces and one solid")
	root.add_child(bed)
	bed.transform = NURSERY.route_frame()
	var p := SHAPE.centre(MAP.PLOTS[0])
	_check(Vector2(bed.position.x, bed.position.z).is_equal_approx(p), "Nursery sits east of the original approach")
	_check(absf(bed.position.y - MAP.floor_y(p) - 0.006) < 0.001, "Bark rests just above the ground")
	var center := bed.get_node("Roots1") as MeshInstance3D
	_check(center.get_aabb().end.z + bed.ART.centre(1).z < .345, "Long roots curl back before leaving the low front lip")
	_check(center.visible and center.scale.y > 0.6, "Restored growth displays immediately")
	_check(not (bed.get_node("Roots0") as MeshInstance3D).visible, "Empty thumbprints have no roots")
	var last := Vector3.INF
	for i in 3:
		var mount := bed.plant_mount(i)
		_check(is_equal_approx(mount.basis.get_scale().x, 0.32) and mount.origin.is_finite(),
			"Plant mount %d has the correct scale" % i)
		if i > 0:
			_check(last.distance_to(mount.origin) > 0.5, "Plant mounts do not overlap")
		last = mount.origin
		_check(bed.contact_point(i).is_finite(), "Contact %d is finite" % i)
	var approach := bed.approach_frame()
	var route_approach: Vector3 = bed.transform * approach.origin
	_check(Vector2(route_approach.x, route_approach.z).distance_to(MAP.PLOTS[0]) < 0.001,
		"The old plot mark remains the new approach")
	_check((approach.basis * Vector3.BACK).dot(-approach.origin.normalized()) > 0.95,
		"The approach frame faces the nursery")
	var camera := bed.shot(2)
	_check((camera.eye as Vector3).is_finite() and (camera.aim as Vector3).is_finite(), "Close camera is finite")
	_check(not bed.present(-1, true, 1.0) and not bed.present(0, true, NAN), "Invalid state is rejected")
	_check(bed.ripple(1) and not bed.ripple(3), "Only real thumbprints accept a water touch")
	var water := bed.get_node("Water") as MeshInstance3D
	var material := water.material_override as ShaderMaterial
	_check(is_zero_approx(float(material.get_shader_parameter(&"ripple_age"))), "Touch starts a ripple")
	bed.advance(2.0, 12.0)
	_check(float(material.get_shader_parameter(&"ripple_age")) >= 1.49, "Water ripple fades")
	bed.present(1, false, 0.0)
	_check(not center.visible, "Removing the cutting hides its roots")
	_check((bed.get_node("BarkAndHoops") as MeshInstance3D).mesh.get_surface_count() > 0,
		"Bark and hoops have geometry")
	bed.free()
	quit(1 if failures else 0)
