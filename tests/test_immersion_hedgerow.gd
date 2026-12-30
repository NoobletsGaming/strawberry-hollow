extends "res://tests/sandboxed_test.gd"
## Geometry and motion contract for the two-wren perch.

const VERGE := preload("res://features/hollow/immersion/verge/hedgerow.gd")

var _checks := 0
var _failures := 0


func _initialize() -> void:
	var perch := VERGE.new()
	root.add_child(perch)
	perch.setup()
	var wood := perch.get_node("HazelTwig") as MeshInstance3D
	var plants := perch.get_node("LeafPocket") as MeshInstance3D
	_expect(wood != null and plants != null, "both batched meshes exist")
	_expect(perch.get_child_count() == 2, "no collision bodies or extra actors")
	perch.setup()
	_expect(perch.get_child_count() == 2, "setup is idempotent")

	for i in range(2):
		var foot: Vector3 = perch.perch(i)
		_expect(absf(foot.x - (-1.04 if i == 0 else 1.04)) < 0.001, "foot x %d" % i)
		_expect(absf(foot.y - (0.45 if i == 0 else 0.68)) < 0.001, "foot height %d" % i)
		_expect(absf(foot.z) < 0.16, "foot stays on the wood %d" % i)
		for offset in [-0.17, 0.0, 0.17]:
			for angle_offset in [-0.30, 0.0, 0.30]:
				var crown: Vector3 = perch._twig_point(foot.x + offset, PI * 0.5 + angle_offset)
				_expect(absf(crown.y - foot.y) < 0.022, "broad, level toe contact %d" % i)
	_expect(perch.perch(-1) == Vector3.ZERO and perch.perch(2) == Vector3.ZERO, "invalid marks are empty")

	var triangles := 0
	for instance in [wood, plants]:
		var mesh: Mesh = instance.mesh
		_expect(mesh.get_surface_count() == 1, "one surface per batch")
		var data := mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = data[Mesh.ARRAY_NORMAL]
		var colors: PackedColorArray = data[Mesh.ARRAY_COLOR]
		var indices: PackedInt32Array = data[Mesh.ARRAY_INDEX]
		_expect(vertices.size() > 100 and vertices.size() == normals.size() and vertices.size() == colors.size(), "complete vertex attributes")
		_expect(indices.size() % 3 == 0, "triangular index buffer")
		triangles += indices.size() / 3
		var valid := true
		for j in range(vertices.size()):
			if not vertices[j].is_finite() or not normals[j].is_finite() or normals[j].length_squared() < 0.5:
				valid = false
				break
		_expect(valid, "finite positions and unit-facing normals")
		var winding_good := 0
		var winding_total := 0
		for j in range(0, indices.size(), 3):
			var a := indices[j]
			var b := indices[j + 1]
			var c := indices[j + 2]
			if a < 0 or b < 0 or c < 0 or a >= vertices.size() or b >= vertices.size() or c >= vertices.size():
				valid = false
				break
			var cross := (vertices[b] - vertices[a]).cross(vertices[c] - vertices[a])
			if cross.length_squared() < 0.0000000001:
				continue
			winding_total += 1
			if cross.dot(normals[a] + normals[b] + normals[c]) < 0.0:
				winding_good += 1
		_expect(valid and winding_good > winding_total * 0.93, "clockwise fronts agree with normals")
	_expect(triangles < 35000, "geometry stays within the perch budget")

	var marks := [perch.perch(0), perch.perch(1)]
	var material := plants.material_override as ShaderMaterial
	perch.advance(12.5, 0.6, 0.8, 0.3)
	_expect(is_equal_approx(float(material.get_shader_parameter("seconds")), 12.5), "absolute time")
	_expect(is_equal_approx(float(material.get_shader_parameter("touch_left")), 0.8), "left recoil")
	_expect(is_equal_approx(float(material.get_shader_parameter("touch_right")), 0.3), "right recoil")
	perch.advance(20.0, 4.0, -2.0, 2.0)
	_expect(is_equal_approx(float(material.get_shader_parameter("breeze")), 1.0), "wind clamps")
	_expect(is_equal_approx(float(material.get_shader_parameter("touch_left")), 0.0), "left clamps")
	_expect(is_equal_approx(float(material.get_shader_parameter("touch_right")), 1.0), "right clamps")
	_expect(perch.perch(0) == marks[0] and perch.perch(1) == marks[1], "wood marks never move")
	var bark := wood.material_override as ShaderMaterial
	perch.set_contacts(0.75, 2.0, -0.4, 0.6)
	_expect(is_equal_approx(float(bark.get_shader_parameter("contact_left")), 0.75), "left contact shade")
	_expect(is_equal_approx(float(bark.get_shader_parameter("contact_right")), 1.0), "right contact clamps")
	_expect(is_equal_approx(float(bark.get_shader_parameter("yaw_left")), -0.4), "contact follows yaw")
	perch.set_contacts(0.0, 0.0)
	_expect(is_equal_approx(float(bark.get_shader_parameter("contact_left")), 0.0), "contact clears")
	perch.free()
	print("test_immersion_hedgerow: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + label)
