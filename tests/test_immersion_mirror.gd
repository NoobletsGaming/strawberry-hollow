extends "res://tests/sandboxed_test.gd"
## The cup is open to the sky. Check the real surface, contact bounds and
## one-shot envelope without a world, time source or renderer.

const MIRROR := preload("res://features/hollow/immersion/winter/mirror.gd")
var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _expect(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures < 6:
			push_error(label)


func _surface_checks(water: MIRROR) -> void:
	_expect(water.mesh != null and water.mesh.get_surface_count() == 1, "One water draw")
	var arrays := water.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	_expect(points.size() == 1 + MIRROR.SIDES * MIRROR.RINGS.size() \
		and normals.size() == points.size(), "Shared centre and continuous rings")
	var geometry := true
	var edge := 0
	for i in points.size():
		var p := points[i]
		var planar := Vector2(p.x, p.z)
		var r := planar.length()
		geometry = geometry and p.is_finite() and normals[i].is_finite()
		geometry = geometry and r <= MIRROR.RADIUS + 0.000001
		geometry = geometry and absf(p.y - MIRROR.surface_height(r)) < 0.000001
		geometry = geometry and normals[i].distance_to(MIRROR.surface_normal(planar)) < 0.001
		geometry = geometry and p.y < 0.012
		if absf(r - MIRROR.RADIUS) < 0.000001:
			edge += 1
	_expect(geometry and edge == MIRROR.SIDES, "The meniscus meets the inner wall below the rim")
	var winding := indices.size() % 3 == 0
	var triangles := floori(float(indices.size()) / 3.0)
	for i in range(0, indices.size(), 3):
		var a := indices[i]
		var b := indices[i + 1]
		var c := indices[i + 2]
		if a < 0 or b < 0 or c < 0 or a >= points.size() or b >= points.size() or c >= points.size():
			winding = false
			continue
		var face := (points[b] - points[a]).cross(points[c] - points[a])
		winding = winding and face.length_squared() > 0.0 \
			and face.dot(normals[a] + normals[b] + normals[c]) < 0.0
	_expect(winding, "Clockwise faces with outward normals")
	_expect(triangles <= 900, "The complete surface fits the triangle budget")


func _run() -> void:
	var water := MIRROR.new()
	var other := MIRROR.new()
	root.add_child(water)
	root.add_child(other)
	water.touch(0.32, Vector2(0.006, -0.004), 0.7)
	water.setup()
	var first_mesh := water.mesh
	water.setup()
	other.setup()
	_expect(water.mesh == first_mesh and other.mesh == first_mesh \
		and water.material_override == other.material_override, "Setup shares immutable resources")
	_expect(water._contact.is_equal_approx(Vector4(0.006, -0.004, 0.32, 0.7)) \
		and other._contact == Vector4(0.0, 0.0, -1.0, 0.0), "Contacts remain per instance")
	_surface_checks(water)
	_expect(is_zero_approx(MIRROR.surface_height(MIRROR.EDGE)) \
		and is_equal_approx(MIRROR.surface_height(MIRROR.RADIUS), MIRROR.RISE) \
		and MIRROR.surface_normal(Vector2.ZERO).is_equal_approx(Vector3.UP), "A level centre and raised rim")
	_expect(MIRROR.surface_height(0.126) > MIRROR.surface_height(0.119) \
		and MIRROR.surface_normal(Vector2(MIRROR.RADIUS, 0)).x < 0.0, "The meniscus rises towards the wall")
	_expect(MIRROR.ring_strength(-1.0) == 0.0 and MIRROR.ring_strength(0.0) == 0.0 \
		and MIRROR.ring_strength(0.12) > 0.99 and MIRROR.ring_strength(1.28) == 0.0, "One short contact pulse")
	_expect(MIRROR.ring_radius(0.8) > MIRROR.ring_radius(0.3) \
		and MIRROR.ring_radius(1.28) < MIRROR.RADIUS + 0.001, "The ring moves outward to the edge")
	water.touch(0.45, Vector2(1.0, 1.0), 5.0)
	_expect(Vector2(water._contact.x, water._contact.y).length() <= MIRROR.CONTACT_LIMIT + 0.000001 \
		and water._contact.w == 1.0, "Contact and chill are bounded")
	water.touch(NAN, Vector2(INF, 0.0), NAN)
	_expect(water._contact == Vector4(0.0, 0.0, -1.0, 0.0), "Invalid inputs leave still water")
	water.touch(1.28, Vector2.ZERO, 0.4)
	_expect(water._contact.z < 0.0 and is_equal_approx(water._contact.w, 0.4), "Frost can remain after the ring fades")
	if DisplayServer.get_name() != "headless":
		_expect(water.get_instance_shader_parameter(&"water_touch") == water._contact, "Contact reaches the finish")
	water.free()
	other.free()
	print("ACORN MIRROR ", checks, " checks, ", failures, " failures")
	quit(int(failures > 0))
