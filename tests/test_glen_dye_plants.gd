extends "res://tests/sandboxed_test.gd"
## Checks rooted silhouettes, cut frames and detachable sprig ownership.

const PLANTS := preload("res://features/hollow/glen/blooms/dye_plants.gd")
const ART := preload("res://features/hollow/glen/blooms/dye_botany.gd")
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
	var previous: Mesh
	for kind: String in ART.KINDS:
		var plant := PLANTS.new()
		plant.present(0.0, 12.0, 0)
		root.add_child(plant)
		plant.setup(kind)
		var rooted := plant.get_node("RootedGrowth") as MeshInstance3D
		var sprig := plant.get_node("PickableSprig") as MeshInstance3D
		var bounds := rooted.get_aabb().merge(plant.sprig() * sprig.get_aabb())
		_check(rooted.mesh != previous and rooted.mesh.get_surface_count() == 1,
			"%s has its own batched silhouette" % kind)
		_check(bounds.position.y < -0.01 and bounds.end.y > 0.42 and bounds.end.y < 0.83
			and bounds.size.x < 0.80 and bounds.size.z < 0.80, "%s fits its rooted footprint" % kind)
		_check(plant.sprig().origin.is_equal_approx(ART.CUT) and sprig.visible,
			"%s begins at the cut" % kind)
		plant.present(0.5, 18.0, 2)
		var middle: Transform3D = plant.sprig()
		_check(sprig.visible and middle.origin.y > ART.CUT.y, "%s lifts during picking" % kind)
		plant.present(1.0, 18.0, 2)
		var handoff: Transform3D = plant.sprig()
		var loose := plant.loose() as MeshInstance3D
		_check(not sprig.visible and rooted.visible and handoff.origin.y > middle.origin.y,
			"%s leaves the remaining flowers in place" % kind)
		_check(loose != null and loose.get_parent() == null and loose.mesh == sprig.mesh,
			"%s hands over an unparented, shared sprig" % kind)
		loose.free()
		plant.present(0.0, 12.0, 0)
		_check(sprig.visible and plant.sprig().origin.is_equal_approx(ART.CUT),
			"%s can be scrubbed back to the original pose" % kind)
		previous = rooted.mesh
		plant.free()
	var empty := PLANTS.new()
	empty.setup("unknown")
	_check(empty.get_child_count() == 0 and empty.loose() == null, "Invalid kinds do not create geometry")
	empty.free()
	quit(1 if failures else 0)
