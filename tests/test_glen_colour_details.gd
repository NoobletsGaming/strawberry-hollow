extends "res://tests/sandboxed_test.gd"
## Check the static colour-corner dressing in the workbank's local frame.

const DETAILS := preload("res://features/hollow/glen/land/colour_details.gd")
const SHAPE := preload("res://features/hollow/glen/land/work_shape.gd")
const BANK := preload("res://features/hollow/glen/land/workbank.gd")
const MAP := preload("res://features/hollow/glen/land/reach_map.gd")

var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL: " + label)

func _triangles(mesh: Mesh) -> int:
	var result := 0
	for i in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(i)
		var indices: Variant = arrays[Mesh.ARRAY_INDEX]
		result += (indices.size() if indices != null and indices.size() > 0 else arrays[Mesh.ARRAY_VERTEX].size()) / 3
	return result

func _run() -> void:
	var details := DETAILS.new()
	root.add_child(details)
	details.setup()
	var count := details.get_child_count()
	details.setup()
	_check(count == 3 and details.get_child_count() == count, "three batched surfaces, mounted once")
	_check(details.find_children("*", "CollisionObject3D", true, false).is_empty(), "no new collision")
	_check(not details.is_processing() and not details.is_physics_processing(), "no frame work")
	var draws := 0
	var triangles := 0
	for node: Node in details.get_children():
		if not node is MeshInstance3D:
			_check(false, "only static mesh children")
			continue
		var instance := node as MeshInstance3D
		var mesh := instance.mesh
		draws += mesh.get_surface_count()
		triangles += _triangles(mesh)
		_check(instance.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "no extra shadow pass")
		for surface in mesh.get_surface_count():
			var vertices: PackedVector3Array = mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
			for j in range(0, vertices.size(), 19):
				var p := vertices[j]
				_check(p.is_finite(), "finite vertex")
				_check(absf(p.x) > 0.90, "bench and press remain unobstructed")
	_check(draws == 3 and triangles < 11000, "small static batches")
	var basket := DETAILS.BASKET
	var route := SHAPE.to_route(basket)
	_check(MAP.contains(MAP.position_on(route), true, false, false), "basket is on the bank")
	_check(absf(SHAPE.gap(route)) > SHAPE.BODY, "basket is outside the walk blockers")
	for seat: Vector2 in SHAPE.SEATS:
		_check(basket.distance_to(seat) > 0.55, "basket clears the shell seat")
	var visitor: Vector3 = BANK.site_frame().affine_inverse() * BANK.visitor_mount().origin
	_check(basket.distance_to(Vector2(visitor.x, visitor.z)) > 1.0, "visitor lane remains clear")
	details.free()
	print("Colour details checks ", checks, " with ", failures, " failures, ", draws, " surfaces and ", triangles, " triangles")
	quit(1 if failures else 0)
