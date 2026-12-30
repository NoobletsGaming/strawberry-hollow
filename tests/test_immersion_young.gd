extends "res://tests/sandboxed_test.gd"
## The young wren is a view only. The caller supplies its age and pose.
const YOUNG := preload("res://features/hollow/immersion/family/young.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if ok:
		print("PASS: ", message)
	else:
		failures += 1
		push_error("FAIL: " + message)

func _parts(bird: Node3D) -> Array[Node]:
	return bird.find_children("*", "MeshInstance3D", true, false)

func _bounds(bird: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for item in _parts(bird):
		var piece := item as MeshInstance3D
		var local := bird.global_transform.affine_inverse() * piece.global_transform
		var part := local * piece.get_aabb()
		box = part if first else box.merge(part)
		first = false
	return box

func _run() -> void:
	var bird := YOUNG.new()
	root.add_child(bird)
	bird.setup()
	var parts := _parts(bird)
	_check(parts.size() == 14, "The chick uses fourteen combined mesh instances")
	var triangles := 0
	var valid := true
	for item in parts:
		var mesh := (item as MeshInstance3D).mesh
		if not mesh or mesh.get_surface_count() != 1:
			valid = false
			continue
		var arrays := mesh.surface_get_arrays(0)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		triangles += floori(float(indices.size()) / 3.0)
		valid = valid and points.size() > 0 and points.size() == normals.size() and indices.size() % 3 == 0
		for p in points:
			valid = valid and p.is_finite()
		for n in normals:
			valid = valid and n.is_finite() and n.length_squared() > 0.8
		for index in indices:
			valid = valid and index >= 0 and index < points.size()
	_check(valid and triangles <= 12000, "All surfaces are valid and stay below twelve thousand triangles")

	bird.pose(0.0, 0.0, Vector2.ZERO, 0.0, 0.0, 0.0, 0.0, 0.0)
	var small := _bounds(bird)
	var small_beak := bird.beak()
	_check(small.size.y > 0.35 and small.size.y < 0.42, "The young chick is low enough to fit the cradle")
	var soles: PackedVector3Array = bird.soles()
	_check(soles.size() == 2 and soles[0].x < 0 and soles[1].x > 0 and
			absf(soles[0].y) < 0.002 and absf(soles[1].y) < 0.002, "Both soles rest on the ground")
	_check(small_beak.z < 0.0 and bird.face().z < 0.0, "Face and bill point forward")
	bird.pose(1.0, 1.0, Vector2.ZERO, 0.0, 0.0, 0.0, 0.0, 0.0)
	var ready := _bounds(bird)
	_check(ready.size.y > 0.68 and ready.size.y < 0.77 and ready.size.y > 1.7 * small.size.y,
		"Growth reaches the larger ready silhouette")
	_check(bird.beak().length() > small_beak.length(), "Bill and head grow with the coat")
	bird.pose(2.0, 0.5, Vector2(0.7, 0.3), 0.9, 1.0, PI, 0.8, 1.0)
	soles = bird.soles()
	_check(absf(soles[0].y) < 0.002 and absf(soles[1].y) < 0.002, "Crouch and wing practice preserve the soles")
	_check(bird.beak().is_finite() and bird.face().is_finite(), "The turned face and bill remain finite")
	var wings: Array = bird.get("_wing_surfaces")
	var left := wings[0] as MeshInstance3D
	var pose: Vector4 = left.get_instance_shader_parameter(&"wing_pose")
	_check(is_equal_approx(pose.x, 1.0) and is_equal_approx(pose.y, 1.0), "Wing practice opens the downstroke")
	var eyes: Array = bird.get("_eyes")
	var lids: Array = bird.get("_lids")
	_check(not (eyes[0] as Node3D).visible and (lids[0] as Node3D).visible, "A blink closes the eyes")

	bird.pose(2.1,.83,Vector2.ZERO,.0,1.,.1,.0,.0,1.)
	var flight: PackedVector3Array = bird.soles()
	_check(flight[0].y>.063 and flight[1].y>.063 and flight[0].z>.08,
			"The claws fold back after takeoff")
	bird.pose(2.4,.83,Vector2.ZERO,.5,.0,.0,.0,.0)
	_check(absf(bird.soles()[1].y)<.002,"Both feet reach the wood again")
	bird.pose(2.5,.5,Vector2.ZERO,.0,1.,PI,.6,.0)
	var other := YOUNG.new()
	root.add_child(other)
	other.setup()
	var other_parts := _parts(other)
	_check(other_parts.size() == parts.size(), "Each chick has the same small rig")
	var coat: MeshInstance3D = bird.get("_coat")
	var other_coat: MeshInstance3D = other.get("_coat")
	_check(coat.mesh == other_coat.mesh, "Chicks share immutable coat geometry")
	var other_wings: Array = other.get("_wing_surfaces")
	var other_pose: Vector4 = (other_wings[0] as MeshInstance3D).get_instance_shader_parameter(&"wing_pose")
	_check(is_zero_approx(other_pose.x), "One chick's pose cannot alter another's wings")
	other.setup()
	_check(_parts(other).size() == 14, "Repeated setup does not duplicate the rig")
	other.free()
	bird.free()
	await process_frame
	quit(1 if failures else 0)
