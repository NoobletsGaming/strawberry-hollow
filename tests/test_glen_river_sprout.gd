extends "res://tests/sandboxed_test.gd"
## Checks the visual cutting contract at nursery and raft mount scales.

const SPROUT := preload("res://features/hollow/glen/blooms/river_sprout.gd")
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
	var a := SPROUT.new()
	var b := SPROUT.new()
	root.add_child(a)
	root.add_child(b)
	var coral := {"species": "cup", "color": 0, "pattern": 3, "form": 1, "seed": 73, "lean": 0.2}
	var blue := {"species": "bell", "color": 6, "pattern": 1, "form": 0, "seed": 39, "lean": -0.4}
	# Presentation before setup is safe, including an empty cutting.
	a.present(coral, 0.0, false, 0)
	a.setup(0)
	b.setup(1)
	b.present(coral, 1.0, false, 1)
	var shoot: Vector3 = a.bloom_contact()
	a.present(coral, 1.0, false, 1)
	a.advance(0.25, 9.0)
	var flower: Vector3 = a.bloom_contact()
	_check(shoot.is_finite() and flower.is_finite() and flower.y > shoot.y + 0.35,
		"Growth raises the inherited bud from the cutting")
	_check(a._flower.mesh == b._flower.mesh and a._fork.mesh == b._fork.mesh,
		"Identical forms and wet shoots share geometry")
	_check(a._flower.mesh.get_blend_shape_count() == 5 and a._fork.mesh.get_surface_count() == 1,
		"The flower has six poses and the split shoot has one surface")
	for scale_value: float in [0.32, 0.50]:
		var mount := Transform3D(Basis.from_scale(Vector3.ONE * scale_value), Vector3.ZERO)
		var p: Vector3 = mount * flower
		_check(p.is_finite() and p.y > 0.14 * scale_value and p.y < 1.35 * scale_value
			and Vector2(p.x, p.z).length() < 0.65 * scale_value, "The cutting fits the %.2f mount" % scale_value)
	a.present(blue, 1.0, true, 3, true)
	a.advance(2.0, 20.0)
	_check(a._flower.mesh != b._flower.mesh and a._surface != b._surface,
		"A different inherited form and colour have independent presentation")
	_check(a._surface.get_shader_parameter(&"pattern") == 1 and a._droop > 0.99,
		"The inherited marking and thirst remain visible")
	_check(a.bloom_contact().is_finite(), "The drooping bud has a finite contact")
	a.present({}, 0.0, false, 0)
	_check(not a._flower.visible and not a._fork.visible and a.bloom_contact() == Vector3.ZERO,
		"An empty mount has no plant or contact")
	a.setup(2)
	_check(a.get_child_count() == 2, "Repeated setup does not add geometry")
	a.free()
	b.free()
	quit(1 if failures else 0)
