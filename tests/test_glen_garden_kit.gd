extends "res://tests/sandboxed_test.gd"
## Portable garden tools and the separate strawberry lift.

const KIT := preload("res://features/hollow/glen/blooms/garden_kit.gd")
const STEP := preload("res://features/hollow/glen/blooms/berry_step.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL: " + message)

func _run() -> void:
	var kit := KIT.new()
	var other := KIT.new()
	root.add_child(kit)
	root.add_child(other)
	kit.present(true, false, false)
	kit.setup(2)
	other.setup(5)
	_check(not kit._shade.visible and not kit._reed.visible and not kit._mark.visible,
		"Tools start hidden until they are presented")
	kit.advance(0.18, 8.0)
	_check(kit._shade.visible and not kit._reed.visible and not kit._mark.visible,
		"The leaf rises independently of the reed and twine")
	kit.present(true, true, true)
	kit.advance(1.0, 8.0)
	_check(kit._shade.visible and kit._reed.visible and kit._mark.visible,
		"All three tools may be placed together")
	var ribbon_before: Vector3 = kit._ribbon.rotation
	kit.advance(0.12, 8.12)
	_check(ribbon_before.distance_to(kit._ribbon.rotation) > 0.001,
		"The ribbon responds to the vibrating reed")
	var leaf := kit._shade.get_node("FoldedLeaf") as MeshInstance3D
	var other_leaf := other._shade.get_node("FoldedLeaf") as MeshInstance3D
	_check(leaf.mesh == other_leaf.mesh,
		"Repeated tools share their geometry")
	_check(kit._leaf_material != other._leaf_material, "Leaf fading is independent per bed")
	var centre := KIT.SHADE_FOOT + KIT.CROWN + KIT.LEAF_DIR * 0.45
	kit.view_from(centre)
	kit.advance(1.0, 8.0)
	_check(kit.shade_opacity() < 0.30 and other.shade_opacity() == 1.0,
		"A close camera fades only its own leaf")
	kit.view_from(centre - KIT.LEAF_DIR * 5.0 + Vector3.UP)
	kit.advance(1.0, 8.0)
	_check(kit.shade_opacity() < 0.50, "A view from behind also fades the leaf")
	kit.view_from(Vector3.INF)
	kit.advance(1.0, 8.0)
	_check(is_equal_approx(kit.shade_opacity(), 1.0), "The leaf returns to opaque")
	kit.present(false, false, false)
	kit.advance(1.0, 8.0)
	_check(not kit._shade.visible and not kit._reed.visible and not kit._mark.visible,
		"Placed tools can be removed")
	_check(kit.find_children("*", "CollisionObject3D", true, false).is_empty(),
		"Tools add no collision objects to the reach path")
	var step := STEP.new()
	root.add_child(step)
	step.setup()
	step.setup()
	_check(is_zero_approx(step.lift()) and not step._sleeve.visible, "The tin starts lowered")
	var rail: AABB = step._rail.mesh.get_aabb()
	_check(absf(rail.get_center().x - STEP.RAIL_X) < 0.02 and STEP.RAIL_X < 0.0
		and absf(rail.end.y - STEP.RAIL_TOP) < 0.01, "The rail sits on the bee's negative X approach")
	step.present(true)
	step.advance(0.25, 8.0)
	var partial: float = step.lift()
	_check(partial > 0.0 and partial < STEP.MAX_LIFT and step._sleeve.visible,
		"The tin rises smoothly through a partial lift")
	_check(is_equal_approx(step._lid.position.y, partial), "The lid follows the plant's lift")
	step.advance(1.0, 8.0)
	_check(is_equal_approx(step.lift(), STEP.MAX_LIFT), "The strawberry reaches the full lift")
	step.present(false)
	step.advance(2.0, 8.0)
	_check(is_zero_approx(step.lift()) and not step._sleeve.visible, "The tin lowers into its foot")
	_check(step.find_children("*", "CollisionObject3D", true, false).is_empty(),
		"The rail and tin add no camera collision")
	step.free()
	other.free()
	kit.free()
	if failures == 0:
		print("PASS: Garden tools and strawberry lift")
	quit(1 if failures else 0)
