extends "res://tests/sandboxed_test.gd"
## Geometry and contact checks for the shared wren. Visual review uses the
## integrated meadow camera at phone and desktop sizes.

const WREN := preload("res://features/hollow/immersion/wren/wren.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, message: String) -> void:
	if ok:
		print("PASS: ", message)
	else:
		failures += 1
		push_error("FAIL: " + message)


func _meshes(bird: Node3D) -> Array[Node]:
	return bird.find_children("*", "MeshInstance3D", true, false)


func _bounds(bird: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for item in _meshes(bird):
		var piece := item as MeshInstance3D
		var local := bird.global_transform.affine_inverse() * piece.global_transform
		var part := local * piece.get_aabb()
		box = part if first else box.merge(part)
		first = false
	return box


func _run() -> void:
	var bird := WREN.new()
	root.add_child(bird)
	bird.setup(0)
	var parts := _meshes(bird)
	var bounds := _bounds(bird)
	_check(parts.size() >= 12 and parts.size() <= 18, "The rig uses a small number of combined meshes")
	_check(bounds.size.y > 1.10 and bounds.size.y < 1.28, "Crown is at the intended miniature height")
	_check(bounds.size.z > 1.70 and bounds.size.z < 1.88, "Bill and raised tail define the silhouette")
	var valid := true
	for item in parts:
		var piece := item as MeshInstance3D
		if piece.mesh == null or piece.mesh.get_surface_count() != 1:
			valid = false
			continue
		var arrays := piece.mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		valid = valid and vertices.size() > 0 and normals.size() == vertices.size() and indices.size() % 3 == 0
		for vertex in vertices:
			valid = valid and vertex.is_finite()
		for normal in normals:
			valid = valid and normal.is_finite() and normal.length_squared() > 0.8
		for index in indices:
			valid = valid and index >= 0 and index < vertices.size()
	_check(valid, "Every surface has finite vertices, normals and valid triangles")
	var tip := bird.beak()
	var soles := bird.soles()
	_check(tip.z < -0.75 and tip.y > 0.8, "The resting bill points forward")
	_check(soles.size() == 2 and absf(soles[0].y) < 0.002 and absf(soles[1].y) < 0.002,
		"Both feet rest on the local ground plane")
	_check(soles[0].x < 0 and soles[1].x > 0, "The feet straddle the body")
	bird.pose(1.0, 0.42, 0.20, 0, 0, 0, 0, 0, 0)
	_check(bird.beak().x < -0.10 and bird.beak().y > tip.y, "Gaze turns left and raises the bill")
	bird.pose(2.0, 0, 0, 1, 0, 0, 0, 0, 0)
	_check(bird.beak().y >= -0.05 and bird.beak().y < 0.12, "A full peck reaches the ground")
	_check(absf(bird.soles()[0].y) < 0.002, "Pecking keeps the feet planted")
	bird.pose(3.0, 0, 0, 0, 1, PI * 0.5, 0.8, 1, 0)
	_check(bird.soles()[0].y > 0.12, "Flight tucks the feet")
	var eyes: Array = bird.get("_eyes")
	var lids: Array = bird.get("_lids")
	var jaw: Node3D = bird.get("_jaw")
	_check(not eyes[0].visible and lids[0].visible, "A blink reveals the closed lid")
	_check(jaw.rotation.x < -0.1, "Song opens the lower mandible")
	var wings: Array = bird.get("_wing_surfaces")
	var left := wings[0] as MeshInstance3D
	var right := wings[1] as MeshInstance3D
	var folded_mesh := left.mesh
	bird.pose(4.0, 0, 0, 0, 1, PI, 0, 0, 0)
	var down: Vector4 = left.get_instance_shader_parameter(&"wing_pose")
	var opposite: Vector4 = right.get_instance_shader_parameter(&"wing_pose")
	_check(is_equal_approx(down.x, 1.0) and is_equal_approx(down.y, 1.0) and down.w == -1.0 and opposite.w == 1.0,
		"The downstroke opens both feather fans with opposite tip lag")
	bird.pose(4.1, 0, 0, 0, 1, 0, 0, 0, 0)
	var up: Vector4 = left.get_instance_shader_parameter(&"wing_pose")
	_check(is_zero_approx(up.y) and left.mesh == folded_mesh, "The return narrows the same shared wing mesh")
	bird.pose(4.2, 0, 0, 0, 0, PI, 0, 0, 0)
	var folded: Vector4 = left.get_instance_shader_parameter(&"wing_pose")
	_check(is_zero_approx(folded.x) and absf(bird.soles()[0].y) < 0.002,
		"The folded wing restores the resting pose and feet remain planted")
	var another := WREN.new()
	root.add_child(another)
	another.setup(0)
	var first_body: Node3D = bird.get("_body")
	var second_body: Node3D = another.get("_body")
	_check((first_body.get_child(0) as MeshInstance3D).mesh == (second_body.get_child(0) as MeshInstance3D).mesh,
		"Birds with the same plumage share their mesh resources")
	var other_wings: Array = another.get("_wing_surfaces")
	_check((other_wings[0] as MeshInstance3D).mesh == folded_mesh and
			is_zero_approx((other_wings[0] as MeshInstance3D).get_instance_shader_parameter(&"wing_pose").x),
		"Shared wing meshes retain independent flight parameters")
	another.setup(1)
	second_body = another.get("_body")
	_check((first_body.get_child(0) as MeshInstance3D).mesh != (second_body.get_child(0) as MeshInstance3D).mesh,
		"A different plumage has its own shared geometry")
	_check(_meshes(another).size() == parts.size(), "Repeated setup does not duplicate the rig")
	another.free()
	bird.free()
	await process_frame
	quit(1 if failures else 0)
