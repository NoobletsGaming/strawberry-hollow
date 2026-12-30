extends "res://tests/sandboxed_test.gd"
## Geometry, attachment, rendering budget and continuous motion checks for the
## hoverfly's paired flight membranes. No world, clock or sound is started.
const WINGS := preload("res://features/hollow/immersion/orchard/wings.gd")

var faults := 0
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

func _expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		faults += 1
		if faults < 5:
			push_error(message)

func _surface_ok(mesh: ArrayMesh, side: float) -> void:
	_expect(mesh.get_surface_count() == 1, "One draw per wing")
	var arrays := mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var tags: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	_expect(points.size() == normals.size() and points.size() == colors.size() and points.size() == tags.size(), "Complete vertex attributes")
	var valid := true
	var fan := 0
	var veins := 0
	for i in points.size():
		valid = valid and points[i].is_finite() and normals[i].is_finite()
		valid = valid and absf(normals[i].length() - 1.0) < 0.001
		valid = valid and colors[i].a >= 0.0 and colors[i].a <= 1.0
		if tags[i].x > 0.5:
			fan += 1
		if tags[i].y > 0.5:
			veins += 1
	_expect(valid and fan > 0 and veins > 0, "Finite curved membrane, separate fan and vein tags")
	var winding := true
	# The first 20 x 8 cells are the main membrane. Both sides must face up.
	for k in 320:
		var a := indices[k * 3]
		var b := indices[k * 3 + 1]
		var c := indices[k * 3 + 2]
		var face := (points[b] - points[a]).cross(points[c] - points[a])
		winding = winding and face.dot(normals[a] + normals[b] + normals[c]) <= 0.00000000001
	_expect(winding and WINGS.normal_at(0.5, 0.0, side).y > 0.9, "Clockwise faces and upward normals on both sides")
	_expect(indices.size() % 3 == 0, "Complete indexed triangles")

func _span(rig: WINGS) -> float:
	var left := rig._wings[0].transform * WINGS.wing_point(1.0, 0.0, -1.0)
	var right := rig._wings[1].transform * WINGS.wing_point(1.0, 0.0, 1.0)
	return right.x - left.x

func _run() -> void:
	var rig := WINGS.new()
	get_root().add_child(rig)
	rig.setup()
	var left: MeshInstance3D = rig._wings[0]
	var right: MeshInstance3D = rig._wings[1]
	var first_mesh := left.mesh
	rig.setup()
	_expect(rig.get_child_count() == 2 and rig._wings.size() == 2 and left.mesh == first_mesh, "Setup is idempotent")
	_expect(left.position.is_equal_approx(Vector3(-0.03, 0.033, 0.003)) and right.position.is_equal_approx(Vector3(0.03, 0.033, 0.003)), "Both hinges attach to the thorax")
	_expect(rig.find_children("*", "Light3D", true, false).is_empty(), "Wings add no lights")
	_surface_ok(left.mesh as ArrayMesh, -1.0)
	_surface_ok(right.mesh as ArrayMesh, 1.0)
	var triangles := 0
	for wing: MeshInstance3D in rig._wings:
		var arrays := wing.mesh.surface_get_arrays(0)
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		triangles += floori(float(indices.size()) / 3.0)
	_expect(triangles <= 1350, "Wing pair stays below 1350 triangles")
	var base_point := WINGS.wing_point(0.0, 0.0, 1.0)
	var tip := WINGS.wing_point(1.0, 0.0, 1.0)
	var chord := WINGS.wing_point(0.5, -1.0, 1.0).distance_to(WINGS.wing_point(0.5, 1.0, 1.0))
	_expect(base_point.distance_to(tip) > 0.187 and base_point.distance_to(tip) < 0.21, "Blade length")
	_expect(chord > 0.066 and chord < 0.085, "Leaf-like chord")
	_expect(WINGS.wing_point(0.5, 0.0, 1.0).y > 0.008, "Cambered membrane")
	var resting := right.transform * tip
	_expect(resting.x > 0.08 and resting.z > 0.12 and _span(rig) > 0.20, "Separate tips sweep back over the abdomen")
	var old := right.basis
	rig.pose(0.0, 0.001, 0.0)
	_expect(old.is_equal_approx(right.basis) or (old * Vector3.RIGHT).distance_to(right.basis * Vector3.RIGHT) < 0.00001, "Takeoff begins smoothly")
	var span_ok := true
	for j in 16:
		rig.pose(TAU * float(j) / 16.0, 1.0, 0.0)
		span_ok = span_ok and _span(rig) >= 0.413 and _span(rig) <= 0.46
	_expect(span_ok, "Flight span over the complete stroke")
	rig.pose(1.2, 0.0, 1.0)
	var drinking := right.transform * tip
	_expect(drinking.x < resting.x and drinking.z > resting.z, "Sipping draws the resting tips in gently")
	rig.pose(3.0, -5.0, 4.0)
	_expect(is_zero_approx(rig._last_flight), "Air clamps to settled")
	rig.pose(3.0, 9.0, -4.0)
	_expect(is_equal_approx(rig._last_flight, 1.0), "Air clamps to flying")
	if DisplayServer.get_name() != "headless":
		_expect(is_equal_approx(float(right.get_instance_shader_parameter(&"flight")), 1.0), "Flight reaches the membrane shader")
	var other := WINGS.new()
	get_root().add_child(other)
	other.setup()
	_expect(other._wings[0].mesh == first_mesh and is_zero_approx(other._last_flight), "Pairs share geometry and keep independent poses")
	other.free()
	_expect(rig.get_child_count() == 2 and left.mesh == first_mesh, "Posing never rebuilds geometry")
	rig.free()
	print("HOVERFLY WINGS ", checks, " checks, ", faults, " failures, ", triangles, " triangles")
	quit(int(faults > 0))
