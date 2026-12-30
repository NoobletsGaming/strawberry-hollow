extends "res://tests/sandboxed_test.gd"
## The bank nap is a single cached mesh with instance-local seasonal colour.

const NAP := preload("res://features/hollow/immersion/nap/nap.gd")
const BANK := preload("res://features/hollow/immersion/rise.gd")

var _checks := 0
var _failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _expect(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL: ", label)

func _value(mat: ShaderMaterial, key: StringName) -> float:
	var value = mat.get_shader_parameter(key)
	return float(value) if typeof(value) in [TYPE_INT,TYPE_FLOAT] else INF


func _run() -> void:
	var a := NAP.new()
	var b := NAP.new()
	root.add_child(a)
	root.add_child(b)
	a.setup()
	a.setup()
	b.setup()
	_expect(a.position.is_equal_approx(BANK.MARK), "nap uses bank coordinates")
	_expect(a.get_child_count() == 0, "one mesh instance, no helper nodes")
	_expect(a.mesh != null and a.mesh == b.mesh, "immutable geometry is shared")
	_expect(a.material_override != b.material_override, "colour stays local")
	var mesh := a.mesh as ArrayMesh
	if mesh != null:
		_expect(mesh.get_surface_count() == 1, "one surface")
		var data := mesh.surface_get_arrays(0)
		var points: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = data[Mesh.ARRAY_NORMAL]
		var indices: PackedInt32Array = data[Mesh.ARRAY_INDEX]
		_expect(points.size() > 500 and points.size() == normals.size(), "vertices and normals")
		_expect(indices.size() % 48 == 0 and float(indices.size())/3.0 < 12000.0, "triangle budget")
		var in_bounds := true
		var rooted := true
		var winding := true
		for i in points.size():
			var p := points[i]
			in_bounds = in_bounds and p.is_finite() and normals[i].is_finite() \
				and p.x >= NAP.X_RANGE.x and p.x <= NAP.X_RANGE.y \
				and p.z >= NAP.Z_RANGE.x and p.z <= NAP.Z_RANGE.y
			# Each shoot has five rows of three vertices. Its first row is buried.
			if i % 15 < 3:
				var floor_point: Vector3 = BANK.sample_surface(p.x, p.z)
				rooted = rooted and p.y < floor_point.y - 0.005
		for i in range(0, indices.size(), 3):
			var x := indices[i]
			var y := indices[i + 1]
			var z := indices[i + 2]
			var face := (points[y] - points[x]).cross(points[z] - points[x])
			winding = winding and face.dot(normals[x] + normals[y] + normals[z]) <= 0.00000001
		_expect(in_bounds, "finite geometry inside the owned bank")
		_expect(rooted, "shoot bases enter the actual bank surface")
		_expect(winding, "clockwise outward winding")
	var mat := a.material_override as ShaderMaterial
	var other := b.material_override as ShaderMaterial
	if mat != null and other != null:
		a.tone(Color(0.8, 0.7, 0.6), 0.4, 0.7)
		_expect(is_equal_approx(_value(mat,&"rime"), 0.4), "seasonal frost")
		_expect(is_equal_approx(_value(mat,&"wet"), 0.7), "wetness")
		_expect(is_equal_approx(_value(other,&"wet"), 0.0), "other instance stays dry")
		a.tone(Color(NAN, 1.0, 1.0), NAN, INF)
		_expect(is_equal_approx(_value(mat,&"rime"), 0.0) \
			and is_equal_approx(_value(mat,&"wet"), 0.0), "invalid weather is safe")
	a.free()
	b.free()
	print("test_immersion_nap: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
