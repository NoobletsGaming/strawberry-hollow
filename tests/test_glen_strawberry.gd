extends "res://tests/sandboxed_test.gd"
## Presentation contract for the independent strawberry plant.

const PLANT := preload("res://features/hollow/glen/blooms/strawberry.gd")
const SKIN := preload("res://features/hollow/glen/blooms/strawberry_skin.gd")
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
	var plant := PLANT.new()
	root.add_child(plant)
	plant.setup(2)
	plant.present(0.0, 0, 0.0, 0, false)
	var shoot := plant.bloom_point()
	_check(not plant._berry.visible and not plant._bloom.root.visible, "A shoot has no fruit or open blossom")
	plant.present(0.62, 0, 0.0, 0, false)
	var bud := plant.bloom_point()
	plant.present(1.0, 3, 0.0, 1, false)
	var bloom := plant.bloom_point()
	_check(bud.y > shoot.y and bloom.y > bud.y and bloom.is_finite(), "The rooted stem rises through the bud")
	_check(plant._bloom.root.visible and plant._bloom.heart.visible and plant._bloom.dust[2].visible,
		"The open flower has stamens and the requested pollen")
	_check(bloom.distance_to(plant.berry_point()) > 0.3, "The white blossom and fruit have separate sites")
	plant.present(1.0, 1, 0.35, 0, false)
	var young := plant.berry_point()
	_check(plant._berry.visible and not plant._first.root.visible, "A young berry replaces the first blossom")
	plant.present(1.0, 0, 1.0, 2, true)
	plant.advance(2.0, 14.0)
	_check(plant._droop == 1.0 and plant.berry_point().distance_to(young) > 0.08,
		"Thirst bends the plant without removing its berry")
	_check(plant._fruit_material.get_shader_parameter("ripeness") == 1.0,
		"A ripe berry uses the red end of the colour change")
	plant.respond("water")
	plant.present(1.0, 1, 1.0, 3, false)
	plant.advance(2.0, 8.0)
	_check(plant._droop == 0.0 and plant._berry.visible, "Water lifts the same rooted plant")
	for action in ["plant", "pollinate", "pollen", "brush", "gather"]:
		plant.respond(action)
		plant.advance(0.3, 8.0)
		_check(plant.bloom_point().is_finite() and plant.berry_point().is_finite(), action + " keeps both sites finite")
	var other := PLANT.new()
	root.add_child(other)
	other.setup(7)
	other.present(1.0, 2, 0.9, 1, false)
	_check(plant._assets.berry == other._assets.berry and plant._assets.achenes.instance_count == SKIN.SEED_COUNT,
		"Plants share the dimpled fruit and its 96 inset seeds")
	for node in plant.find_children("*", "GeometryInstance3D", true, false):
		var geometry := node as GeometryInstance3D
		if not geometry or not geometry.is_visible_in_tree():
			continue
		var bounds: AABB = plant.global_transform.affine_inverse() * geometry.global_transform * geometry.get_aabb()
		_check(PLANT.BOUNDS.grow(0.05).encloses(bounds), str(geometry.name) + " stays within the plant bounds")
	other.free()
	plant.free()
	quit(1 if failures else 0)
