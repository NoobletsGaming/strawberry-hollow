extends "res://tests/sandboxed_test.gd"
## The rendered leaf, visitor landing and dew contacts share a single sway.

const LEAF := preload("res://features/hollow/immersion/lantern/leafbed.gd")

var _checks := 0
var _failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _expect(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL: ", label)

## Probe the actual upper face of the front heart. The parameterisation
## of the blade can change without a second copy of its outline in tests.
var _surface: Array
var _offset: int


func _height(p: Vector3) -> float:
	var points: PackedVector3Array = _surface[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = _surface[Mesh.ARRAY_INDEX]
	for j in range(_offset, _offset + LEAF.ROWS*LEAF.COLS*6, 3):
		var a := points[indices[j]]
		var b := points[indices[j+1]]
		var c := points[indices[j+2]]
		if p.x < minf(a.x,minf(b.x,c.x)) or p.x > maxf(a.x,maxf(b.x,c.x)):
			continue
		if p.z < minf(a.z,minf(b.z,c.z)) or p.z > maxf(a.z,maxf(b.z,c.z)):
			continue
		var at: Variant = Geometry3D.ray_intersects_triangle(p+Vector3.UP, Vector3.DOWN, a,b,c)
		if at != null:
			return at.y
	return INF


func _check_perches(leaf: LEAF) -> void:
	_surface = leaf._leaves.mesh.surface_get_arrays(0)
	_offset = 0
	var uv: PackedVector2Array = _surface[Mesh.ARRAY_TEX_UV]
	var faces: PackedInt32Array = _surface[Mesh.ARRAY_INDEX]
	while _offset < faces.size() and uv[faces[_offset]].x < 0.0:
		_offset += 3
	_expect(_offset > 0 and _offset + LEAF.ROWS*LEAF.COLS*6 <= faces.size(), "stem before the visible leaf")
	var worst_gap := 0.0
	var lowest := 1.0
	var on_leaf := true
	# The rig's six sole tips and both tiny claw tips. Its local feet lie on Y=0.
	for step in 59:
		var yaw := lerpf(-1.45, 1.45, float(step)/58.0)
		for size: float in [0.92, 1.0]:
			var frame: Transform3D = leaf.perch(yaw, size)
			for side: float in [-1.0, 1.0]:
				for pair in 3:
					var d := float(pair - 1)
					var tip := Vector3(side*(0.100 + 0.006*(1.0 - absf(d))), 0.0,
							-0.050 + float(pair)*0.063 + d*0.012)
					for claw: float in [-1.0, 0.0, 1.0]:
						var sole := tip if claw == 0.0 else tip + Vector3(side*0.003, 0.0, claw*0.0025)
						var p: Vector3 = frame * (sole*size)
						var surface := _height(p)
						var gap := p.y - surface
						worst_gap = maxf(worst_gap, gap)
						lowest = minf(lowest, gap)
						on_leaf = on_leaf and is_finite(surface)
	print("Sole gaps on rendered clover ", [lowest,worst_gap])
	_expect(on_leaf, "all rotated soles remain on the front heart")
	_expect(lowest > -0.001 and worst_gap < 0.005, "soles meet the visible surface through every turn")
	_expect(leaf.perch(NAN, NAN).is_finite(), "invalid perch inputs are finite")

func _run() -> void:
	var a := LEAF.new()
	var b := LEAF.new()
	root.add_child(a)
	root.add_child(b)
	a.setup()
	a.setup()
	b.setup()
	_expect(a.get_child_count() == 1 and b.get_child_count() == 1, "setup uses one mesh instance")
	var leaf_a := a.get_node("Clover") as MeshInstance3D
	var leaf_b := b.get_node("Clover") as MeshInstance3D
	_expect(leaf_a.mesh == leaf_b.mesh, "immutable geometry is shared")
	_expect(leaf_a.material_override != leaf_b.material_override, "light and wetness are local")
	var mesh := leaf_a.mesh as ArrayMesh
	_expect(mesh != null and mesh.get_surface_count() == 1, "single mesh surface")
	if mesh != null and mesh.get_surface_count() == 1:
		var arrays := mesh.surface_get_arrays(0)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		_expect(indices.size() % 3 == 0 and float(indices.size())/3.0 < 5000.0, "triangle budget")
		var finite := true
		var winding := true
		for i in points.size():
			finite = finite and points[i].is_finite() and normals[i].is_finite()
		for i in range(0, indices.size(), 3):
			var x := indices[i]
			var y := indices[i + 1]
			var z := indices[i + 2]
			var cross := (points[y] - points[x]).cross(points[z] - points[x])
			winding = winding and cross.dot(normals[x] + normals[y] + normals[z]) <= 0.00000001
		_expect(finite and normals.size() == points.size(), "finite vertices and normals")
		_expect(winding, "clockwise outward winding")
		var bounds := mesh.get_aabb()
		_expect(bounds.size.x > 0.82 and bounds.size.x < 0.98, "width")
		_expect(bounds.end.y > 0.63 and bounds.end.y < 0.71, "height")
	print("Clover bounds ",mesh.get_aabb()," triangles ",mesh.surface_get_array_index_len(0)/3.0)
	var foot: Transform3D = a.footmark()
	var drops: PackedVector3Array = a.drops()
	_check_perches(a)
	var perch: Transform3D = a.perch(1.2, 0.92)
	_expect(drops.size() == 3, "three underside contacts")
	_expect(foot.basis.is_equal_approx(foot.basis.orthonormalized()), "orthonormal landing frame")
	_expect((-foot.basis.z).dot(Vector3.FORWARD) > 0.95, "visitor faces forward")
	_expect(foot.origin.distance_to(a._top(0, 0.49, 0.0)) < 0.005, "landing sits on the low heart")
	for p in drops:
		_expect(p.is_finite() and p.z < 0.35, "dew site on an outer tip")
	a.pose(2.5, 0.8, 0.7, Vector3(0.03, 0.56, -0.12), 0.6)
	var sway: Transform3D = leaf_a.transform
	var moved_foot: Transform3D = a.footmark()
	var moved_drops: PackedVector3Array = a.drops()
	_expect(moved_foot.is_equal_approx(sway*foot), "landing follows plant sway")
	_expect(a.perch(1.2, 0.92).is_equal_approx(sway*perch), "turned perch follows plant sway")
	for i in drops.size():
		_expect(moved_drops[i].is_equal_approx(sway*drops[i]), "dew follows plant sway")
	var mat := leaf_a.material_override as ShaderMaterial
	_expect(is_equal_approx(float(mat.get_shader_parameter(&"wet")), 0.7), "wetness is local")
	_expect(is_equal_approx(float(mat.get_shader_parameter(&"glow")), 0.6), "visitor spill is active")
	_expect(leaf_b.transform.is_equal_approx(Transform3D.IDENTITY), "second plant stays still")
	a.pose(NAN, INF, NAN, Vector3.INF, 1.0)
	_expect(leaf_a.transform.is_equal_approx(Transform3D.IDENTITY), "invalid motion rests")
	_expect(is_equal_approx(float(mat.get_shader_parameter(&"glow")), 0.0), "invalid visitor has no spill")
	a.free()
	b.free()
	print("test_immersion_leafbed: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
