extends "res://tests/sandboxed_test.gd"
## Geometry, access and animation contract for the small mouse shelter.

const HOUSE := preload("res://features/hollow/glen/visitors/mouse/house.gd")
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + detail)


func _run() -> void:
	var house := HOUSE.new()
	root.add_child(house)
	house.configure(HOUSE.Roof.LEAF, "Dawn cup", true, 0.5)
	house.setup()
	house.setup()
	var base := house.get_node("Foundation") as Node3D
	var frame := house.get_node("Frame") as Node3D
	var roof := house.get_node("RoofHinge") as Node3D
	_check(not base.visible and not frame.visible and not roof.visible, "An unbuilt shelter is hidden")
	house.set_build(0.5)
	_check(base.visible and not frame.visible and not roof.visible and absf(base.scale.y - 0.5) < 0.001, "Foundation grows in the first phase")
	house.set_build(1.5)
	_check(frame.visible and not roof.visible and absf(frame.scale.y - 0.5) < 0.001, "Frame grows in the second phase")
	house.set_build(2.5)
	_check(roof.visible and absf(roof.scale.y - 0.5) < 0.001, "Roof grows in the third phase")
	house.set_build(3.0)
	house.peel(1.0)
	_check(absf(roof.rotation.x + 1.06) < 0.001, "The completed roof peels back")
	house.peel(0.0)
	_check(absf(roof.rotation.x) < 0.001, "The roof closes on its hinge")
	var entry: Transform3D = house.anchor("entry")
	var rest: Transform3D = house.anchor("rest")
	var flower: Transform3D = house.anchor("flower")
	_check(entry.origin.z > 0.60 and rest.origin.z < -0.10, "Entry and rest anchors face the correct way")
	_check(absf(flower.origin.x) > 0.50 and flower.origin.distance_to(entry.origin) > 0.50, "Flowers stay clear of the doorway")
	house.configure(HOUSE.Roof.BELL, "Hum bell", false, 1.0)
	_check(not (house.get_node("Frame/OpenWindow") as Node3D).visible and (house.get_node("Frame/ClosedWindow") as Node3D).visible, "The side window can close")
	_check(house.anchor("rest").origin.y > rest.origin.y, "Full bedding raises the rest anchor")
	_check(HOUSE.accent_for("Hum bell") == HOUSE.accent_for("Hum bell"), "Line accents are stable")
	house.configure(HOUSE.Roof.MOSS, "Snow cup", true, 0.0)
	var variants: Array = house.get("_variants")
	_check(not (variants[0] as Node3D).visible and not (variants[1] as Node3D).visible and (variants[2] as Node3D).visible, "Only the chosen roof is visible")
	var bounds := AABB()
	var first := true
	var unique := {}
	var vertices := 0
	for child: Node in house.find_children("*", "MeshInstance3D", true, false):
		var view := child as MeshInstance3D
		var geometry := view.mesh
		if geometry == null:
			continue
		if not unique.has(geometry.get_instance_id()):
			unique[geometry.get_instance_id()] = true
			for surface in range(geometry.get_surface_count()):
				vertices += geometry.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX].size()
		if view.is_visible_in_tree():
			var local_bounds: AABB = (house.global_transform.affine_inverse() * view.global_transform) * view.get_aabb()
			bounds = local_bounds if first else bounds.merge(local_bounds)
			first = false
	_check(not first and bounds.size.x <= 1.40 and bounds.size.z <= 1.40, "The finished footprint fits within 1.4 metres")
	_check(vertices > 1000 and vertices < 65000, "Cached geometry stays within the shelter vertex budget")
	_check(house.find_children("*", "Light3D", true, false).is_empty(), "No per-house light")
	_check(house.find_children("*", "CollisionObject3D", true, false).is_empty() and house.find_children("*", "CollisionShape3D", true, false).is_empty(), "No house collision")
	var second := HOUSE.new()
	root.add_child(second)
	second.setup()
	_check((house.get_node("Foundation/base_wood") as MeshInstance3D).mesh == (second.get_node("Foundation/base_wood") as MeshInstance3D).mesh, "Shelters share their meshes")
	house.free()
	second.free()
	if failures == 0:
		print("PASS: Glen mouse house geometry and construction")
	quit(1 if failures else 0)
