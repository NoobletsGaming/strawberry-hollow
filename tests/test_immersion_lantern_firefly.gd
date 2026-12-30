extends "res://tests/sandboxed_test.gd"
## The firefly is a compact view. Movement, light on the ground, and time
## belong to the caller.
const FIREFLY := preload("res://features/hollow/immersion/lantern/firefly.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if ok:
		print("PASS: ", message)
	else:
		failures += 1
		push_error("FAIL: " + message)

func _parts(bug: Node3D) -> Array[Node]:
	return bug.find_children("*", "MeshInstance3D", true, false)

func _bounds(bug: Node3D) -> AABB:
	var bounds := AABB()
	var first := true
	for item in _parts(bug):
		var piece := item as MeshInstance3D
		if not piece.visible:
			continue
		var local := bug.global_transform.affine_inverse() * piece.global_transform
		var part := local * piece.get_aabb()
		bounds = part if first else bounds.merge(part)
		first = false
	return bounds

## Measure the wing against the curved underside of its own hard case. Work
## in the case's rest coordinates so the test follows both moving hinges.
func _case_clearance(case_joint: Node3D, wing_joint: Node3D, wing: MeshInstance3D, side: float) -> Vector2:
	var into_case := case_joint.transform.affine_inverse() * wing_joint.transform
	var arrays := wing.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var highest := -1.0
	var samples := 0
	for point in vertices:
		var p := into_case * point + case_joint.position
		var t := (p.z + 0.047) / 0.153
		var u := 0.0
		var inside := true
		for iteration in 4:
			if t <= 0.0 or t >= 1.0:
				inside = false
				break
			var full := pow(maxf(0.00001, sin(PI * t)), 0.56)
			var width := 0.039 * pow(1.0 - t, 3.0) + 0.055 * full
			u = (side * p.x - 0.0012) / width
			if absf(u) > 3.0:
				inside = false
				break
			t = (p.z + 0.047 + 0.007 * u * u * sin(PI * t)) / 0.153
		if not inside or t <= 0.0 or t >= 1.0 or u < 0.0 or u > 1.0:
			continue
		var full := pow(maxf(0.00001, sin(PI * t)), 0.56)
		var top := 0.108 + 0.015 * sin(PI * t) - 0.041 * t * t - 0.042 * pow(u, 1.7) * full
		highest = maxf(highest, p.y - top)
		samples += 1
	return Vector2(highest, float(samples))

func _run() -> void:
	var bug := FIREFLY.new()
	root.add_child(bug)
	bug.setup(0)
	var parts := _parts(bug)
	_check(parts.size() == 12, "The beetle has twelve compact mesh parts")
	var count := 0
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
		count += floori(float(indices.size()) / 3.0)
		valid = valid and points.size() > 0 and normals.size() == points.size() and indices.size() % 3 == 0
		for p in points:
			valid = valid and p.is_finite()
		for n in normals:
			valid = valid and n.is_finite() and n.length_squared() > 0.8
		for index in indices:
			valid = valid and index >= 0 and index < points.size()
	_check(valid and count <= 7000, "All surfaces are finite and fit the seven-thousand triangle budget")
	var box := _bounds(bug)
	_check(box.size.y > 0.12 and box.size.y < 0.16 and box.size.z > 0.26 and box.size.z < 0.31,
		"The resting beetle is dewdrop-sized")
	var soles: PackedVector3Array = bug.soles()
	var planted := soles.size() == 6
	for sole in soles:
		planted = planted and sole.is_finite() and absf(sole.y) < 0.0001
	_check(planted, "Six feet rest on the local plane")
	_check(bug.face().z < -0.08 and bug.emitter().z > 0.09 and bug.emitter().y < 0.07,
		"The face points forward and the light rests below the case tips")
	var wings: Array = bug.get("_wings")
	var cases: Array = bug.get("_cases")
	var joints: Array = bug.get("_wing_joints")
	var left := wings[0] as MeshInstance3D
	var right := wings[1] as MeshInstance3D
	_check(not left.visible and not right.visible, "Hindwings stay folded under the cases at rest")
	var hinge: Vector3 = (cases[0] as Node3D).position
	bug.pose(1.0, Vector2.ZERO, 0.10, 0.0, 0.7, 0.0)
	_check(not left.visible and not right.visible and (cases[0] as Node3D).position == hinge and
			(cases[0] as Node3D).basis != Basis.IDENTITY, "Cases lift on fixed hinges before the wings unfold")
	bug.pose(2.0, Vector2(0.7, 0.2), 0.8, PI, 0.6, 1.0)
	var gpu := DisplayServer.get_name()!="headless"
	_check(left.visible and right.visible and is_equal_approx(bug._last_air, 0.8),"Flight unfolds both wings")
	if gpu:
		var flutter: Vector2 = left.get_instance_shader_parameter(&"flutter")
		_check(is_equal_approx(flutter.x, smoothstep(0.16, 0.85, 0.8)) and is_equal_approx(flutter.y, PI),
				"Both hinges and the membrane use the supplied phase")
	var tucked: PackedVector3Array = bug.soles()
	var draws_in := tucked.size() == soles.size()
	for i in soles.size():
		draws_in = draws_in and tucked[i].y > 0.015 and absf(tucked[i].x) < absf(soles[i].x) * 0.61
	_check(draws_in and bug.face().is_finite() and bug.emitter().is_finite(), "Flight lifts and draws the six feet inward")
	bug.pose(2.0, Vector2.ZERO, 0.8, PI, 0.6, 0.0, 0.0)
	_check(bug.soles() == soles, "The landing override extends all six soles to the ground plane")
	var clearance := -1.0
	var overlap := 0.0
	for air: float in [0.25, 0.40, 0.60, 0.80, 1.0]:
		for beat in 16:
			bug.pose(3.0, Vector2.ZERO, air, TAU * float(beat) / 16.0, 0.6, 0.0)
			for side_index in 2:
				var wing := wings[side_index] as MeshInstance3D
				var result := _case_clearance(cases[side_index] as Node3D, joints[side_index] as Node3D,
					wing, -1.0 if side_index == 0 else 1.0)
				clearance = maxf(clearance, result.x)
				overlap += result.y
	# Allow for the membrane shader's 0.0018 m flex and case thickness.
	_check(overlap > 0.0 and clearance < -0.0045, "Both wings pass beneath the open cases throughout the beat")
	var lantern: MeshInstance3D = bug.get("_lantern")
	_check(is_equal_approx(bug._last_warmth, 0.6), "The lantern follows the supplied warmth")
	if gpu:
		_check(is_equal_approx(float(lantern.get_instance_shader_parameter(&"warmth")), 0.6),
			"The lantern uploads the supplied warmth")
	var other := FIREFLY.new()
	root.add_child(other)
	other.setup(2)
	var other_wings: Array = other.get("_wings")
	var other_left := other_wings[0] as MeshInstance3D
	var other_lantern: MeshInstance3D = other.get("_lantern")
	_check(other_left.mesh == left.mesh, "The two beetles share immutable wing geometry")
	_check(not other_left.visible and is_equal_approx(other._last_warmth, 0.7),
		"One beetle's flight and warmth do not alter another")
	if gpu:
		_check(is_equal_approx(float(other_lantern.get_instance_shader_parameter(&"warmth")), 0.7),
			"Another beetle's uploaded light is independent")
	other.setup(1)
	_check(_parts(other).size() == 12, "Repeated setup does not duplicate parts")
	other.free()
	bug.free()
	await process_frame
	quit(1 if failures else 0)
