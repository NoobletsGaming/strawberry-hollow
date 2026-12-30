extends "res://tests/sandboxed_test.gd"
## Geometry, timing and interaction contract for the standalone Glade beds.
## Run through the project test runner.

const BED := preload("res://features/hollow/glen/blooms/bed.gd")
const FORM := preload("res://features/hollow/glen/blooms/flower_form.gd")
const KINDS := ["bell", "star", "cup", "lantern", "plume", "moon"]
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		push_error("FAIL: " + message)


func _run() -> void:
	var bed := BED.new()
	root.add_child(bed)
	bed.setup(2)
	bed.present({}, 0.0, false, 0, false)
	_check(not bed._flower.visible, "An empty bed has no flower")
	_check(bed.tickle_sites().is_empty(), "An empty bed has no touch sites")
	_check(not bed._roots.visible and bed._roots.mesh != null, "Empty beds hide the root collar")
	var other := BED.new()
	root.add_child(other)
	other.setup(3)
	other.present({"species": "bell", "seed": 3}, 1.0, false, 0, false)
	_check(other._roots.visible and other._roots.mesh == bed._roots.mesh,
		"Every bed has its own collar using the shared root mesh")
	other.free()
	_check(FORM.spine(0, 5, 0.96).y > FORM.spine(0, 5, 1.0).y,
		"The mature bell stem arches over its hanging flower")
	# The clock and scent can change before the first seed is planted.
	bed.open_amount(0.0)
	bed.advance(2.0, 9.0)
	_check(bed._flower.mesh == null and bed._opening == 0.0, "An empty bed can close without a mesh")
	bed.open_amount(1.0)
	bed.advance(2.0, 9.0)
	_check(bed._flower.mesh == null and bed._opening == 1.0 and bed._dew_age == BED.RESPONSE,
		"An empty bed can open without producing dew")
	for species in KINDS.size():
		for form in 3:
			var plant := {
				"species": KINDS[species], "form": form,
				"color": (species + form) % 8, "pattern": (species + form) % 4,
				"seed": 370 + species * 37 + form, "lean": 0.25, "fruit": true
			}
			bed.present(plant, 0.0, false, 0, true)
			var shoot: Vector3 = bed.bloom_point()
			bed.present(plant, 1.0, false, 2, true)
			bed.advance(0.2, 9.0)
			var crown: Vector3 = bed.bloom_point()
			_check(bed._flower.mesh.get_blend_shape_count() == 5
				and crown.is_finite() and crown.y > shoot.y + 0.40,
				"%s form %d has six rooted poses" % [KINDS[species], form])
			var touch := bed.tickle_sites()
			_check(touch.size() == 3 and touch[0].is_finite() and touch[1].is_finite()
				and touch[2].is_finite() and touch[1].distance_to(touch[2]) > 0.002,
				"%s form %d has petal and both leaf faces" % [KINDS[species], form])
			_check(bed._fruit.visible, "%s form %d carries ripe pods" % [KINDS[species], form])
			bed.present(plant, 0.60 - 0.0001, false, 0, false)
			var before: Vector3 = bed.bloom_point()
			bed.present(plant, 0.60 + 0.0001, false, 0, false)
			_check(before.distance_to(bed.bloom_point()) < 0.01, "Pose boundary is continuous")
	var plant := {"species": "bell", "color": 0, "form": 0, "seed": 9}
	bed.present(plant, 0.7, true, 0, true)
	bed.advance(2.0, 10.0)
	_check(bed._droop > 0.99, "Thirst bows the flower")
	bed.respond("water")
	bed.present(plant, 0.7, false, 0, true)
	bed.advance(2.0, 10.0)
	_check(bed._droop < 0.01 and bed._wet < 0.01, "Water recovers the same plant")
	var still_touch := bed.tickle_sites()
	bed.respond("tickle")
	bed.advance(0.13, 10.0)
	var moving_touch := bed.tickle_sites()
	_check(still_touch[0].distance_to(moving_touch[0]) > 0.001,
		"Touch sites follow the flower's flutter")
	bed.aim_petal(bed.bloom_point() + Vector3(0.5, -0.4, 0.0), 1.0)
	bed.advance(2.0, 10.0)
	_check(bed._nod.y < -0.12 and bed._nod.y >= -0.181
		and Vector2(bed._nod.x, bed._nod.z).length() <= 0.081,
		"The rooted nod reaches down and toward the hand within its limits")
	bed.aim_petal(Vector3.INF, 0.0)
	bed.advance(2.0, 10.0)
	_check(bed._nod.length() < 0.001, "The flower releases the nod")
	bed.present(plant, 1.0, false, 0, true)
	var open_head: Vector3 = bed.bloom_point()
	bed.open_amount(0.0)
	bed.advance(2.0, 10.0)
	_check(bed._opening == 0.0 and bed._growth == 1.0, "A mature flower can close without losing growth")
	bed.open_amount(1.0)
	bed.advance(1.0, 10.0)
	_check(bed._dew_age < 1.0 and bed._wet > 0.0, "Opening releases a little dew")
	bed.advance(1.0, 10.0)
	_check(bed.bloom_point().distance_to(open_head) < 0.06, "Opening returns to the mature crown")
	for action in ["plant", "water", "tickle", "pollen", "cross", "gather", "brush"]:
		bed.respond(action)
		bed.advance(0.3, 10.0)
		_check(bed.bloom_point().is_finite(), action + " has a finite response")
	bed.present({}, 0.0, false, 0, false)
	_check(not bed._flower.visible and not bed._fruit.visible, "Clearing a bed hides the plant and pods")
	bed.open_amount(0.0)
	bed.advance(2.0, 10.0)
	bed.open_amount(1.0)
	bed.advance(2.0, 10.0)
	_check(not bed._flower.visible and bed._growth == 0.0 and bed._dew_age == BED.RESPONSE,
		"A cleared bed stays empty while opening changes")
	bed.present(plant, 1.0, false, 0, false)
	_check(bed._flower.visible and bed.bloom_point().is_finite(), "A cleared bed can be replanted")
	bed.free()
	quit(1 if failures else 0)
