extends "res://tests/sandboxed_test.gd"
## Seasonal bank geometry, roots and clock input contract.

const UNDER := preload("res://features/hollow/immersion/underfoot/understory.gd")
const BANK := preload("res://features/hollow/immersion/rise.gd")
var _checks := 0
var _failures := 0


func _initialize() -> void:
	var layer := UNDER.new()
	root.add_child(layer)
	layer.season(2, 10)
	layer.setup()
	layer.setup()
	_expect(layer.get_child_count() == 4, "one mesh per season, setup is idempotent")
	for i in range(4):
		layer.season(i, i * 7)
		var visible_count := 0
		for j in range(4):
			var instance := layer.get_child(j) as MeshInstance3D
			if instance.visible:
				visible_count += 1
				_expect(j == i, "correct seasonal mesh")
			var mesh: Mesh = instance.mesh
			_expect(mesh.get_surface_count() == 1, "one draw surface")
			var data := mesh.surface_get_arrays(0)
			var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = data[Mesh.ARRAY_NORMAL]
			var indices: PackedInt32Array = data[Mesh.ARRAY_INDEX]
			var uv: PackedVector2Array = data[Mesh.ARRAY_TEX_UV]
			var uv2: PackedVector2Array = data[Mesh.ARRAY_TEX_UV2]
			_expect(indices.size() / 3 < 6000, "season stays within triangle budget")
			_expect(vertices.size() == normals.size() and vertices.size() == uv.size() and vertices.size() == uv2.size(), "complete attributes")
			var valid := true
			for k in range(vertices.size()):
				if not vertices[k].is_finite() or not normals[k].is_finite() or normals[k].length_squared() < 0.5:
					valid = false
					break
			_expect(valid, "finite seasonal geometry")
		_expect(visible_count == 1, "only one season draws")
	for col in [10, 17, 24, 31]:
		var x := lerpf(-BANK.WIDTH, BANK.WIDTH, float(col) / BANK.SLICES)
		for row in [2, 3, 4]:
			var expected: Vector3 = BANK._point(x, row) - BANK.MARK
			var sampled: Vector3 = layer._surface(expected.x, expected.z)
			_expect(sampled.distance_to(expected) < 0.002, "roots follow bank vertices")
	layer.season(-1, 100)
	_expect(layer.get_child(3).visible, "season wraps")
	var mat := (layer.get_child(3) as MeshInstance3D).material_override as ShaderMaterial
	_expect(is_equal_approx(float(mat.get_shader_parameter("progress")), 1.0), "day clamps")
	layer.advance(13.0, 2.0, 18.0)
	_expect(is_equal_approx(float(mat.get_shader_parameter("seconds")), 13.0), "external time")
	_expect(is_equal_approx(float(mat.get_shader_parameter("wind")), 1.0), "wind clamps")
	_expect(is_equal_approx(float(mat.get_shader_parameter("hour")), 18.0), "external hour")
	layer.free()
	print("test_immersion_underfoot: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _expect(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + message)
