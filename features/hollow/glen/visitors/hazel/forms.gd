extends RefCounted
## Small original meshes in squirrel-local metres. Shared spheres stay instanced.

var _ball := SphereMesh.new()
var _mid := SphereMesh.new()
var _small := SphereMesh.new()
var _forepaw: ArrayMesh
var _materials: Dictionary = {}

func _init() -> void:
	_ball.radius = 1.0
	_ball.height = 2.0
	_ball.radial_segments = 24
	_ball.rings = 14
	_mid.radius = 1.0
	_mid.height = 2.0
	_mid.radial_segments = 18
	_mid.rings = 10
	_small.radius = 1.0
	_small.height = 2.0
	_small.radial_segments = 12
	_small.rings = 7

func material(tint: Color, roughness := 0.72) -> StandardMaterial3D:
	var key := str(tint) + "/" + str(roughness)
	if not _materials.has(key):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = tint
		mat.roughness = roughness
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_materials[key] = mat
	return _materials[key]

func pivot(parent: Node3D, at: Vector3) -> Node3D:
	var node := Node3D.new()
	parent.add_child(node)
	node.position = at
	return node

func oval(parent: Node3D, at: Vector3, radii: Vector3, mat: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var extent := maxf(radii.x, maxf(radii.y, radii.z))
	node.mesh = _small if extent <= 0.012 else _mid if extent <= 0.080 else _ball
	node.material_override = mat
	parent.add_child(node)
	node.position = at
	node.scale = radii
	return node

func _paw_point(phi: float, a: float) -> Vector3:
	var p := Vector3(sin(phi)*cos(a),cos(phi),sin(phi)*sin(a))
	# Four soft toes share one continuous surface. The small scallops emerge
	# only near the fingertips, so the wrist remains a rounded volume.
	var toe := smoothstep(0.27,0.86,p.z)
	var ribs := 0.5+0.5*cos((p.x+0.66)*TAU/0.44)
	p.z += 0.13*toe*ribs
	p.y *= 1.0-0.14*toe
	p.x *= 0.96+0.04*p.z
	return p

func forepaw(parent: Node3D, radii: Vector3, mat: Material) -> MeshInstance3D:
	if _forepaw==null:
		var surf := SurfaceTool.new()
		surf.begin(Mesh.PRIMITIVE_TRIANGLES)
		const ROWS := 24
		const SIDES := 48
		for i in range(ROWS+1):
			var phi := PI*float(i)/ROWS
			for j in range(SIDES+1):
				var a := TAU*float(j)/SIDES
				var da := _paw_point(phi,a+0.001)-_paw_point(phi,a-0.001)
				var dp := _paw_point(minf(PI,phi+0.001),a)-_paw_point(maxf(0.0,phi-0.001),a)
				var n := da.cross(dp).normalized()
				if i==0:
					n=Vector3.UP
				elif i==ROWS:
					n=Vector3.DOWN
				surf.set_normal(n)
				surf.add_vertex(_paw_point(phi,a))
			if i:
				for j in range(SIDES):
					var k := (i-1)*(SIDES+1)+j
					for ix: int in [k,k+SIDES+1,k+1,k+1,k+SIDES+1,k+SIDES+2]:
						surf.add_index(ix)
		_forepaw=surf.commit()
	var node := MeshInstance3D.new()
	node.mesh=_forepaw
	node.material_override=mat
	parent.add_child(node)
	node.scale=radii
	return node

func curve(points: Array, t: float) -> Vector3:
	var at := clampf(t, 0.0, 1.0) * float(points.size() - 1)
	var i := mini(int(at), points.size() - 2)
	var f := at - float(i)
	var a: Vector3 = points[i]
	return a.cubic_interpolate(points[i + 1], points[maxi(0, i - 1)], points[mini(i + 2, points.size() - 1)], f)

func tube(parent: Node3D, points: Array, widths: Array, mat: Material, sides := 8, steps := 4) -> MeshInstance3D:
	var surf := SurfaceTool.new()
	surf.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := (points.size() - 1) * steps
	var last_axis := Vector3.RIGHT
	for i in range(rows + 1):
		var t := float(i) / rows
		var p := curve(points, t)
		var tangent := (curve(points, minf(1.0, t + 0.001)) - curve(points, maxf(0.0, t - 0.001))).normalized()
		var across := last_axis.slide(tangent).normalized()
		if across.length_squared() < 0.1:
			across = Vector3.UP.slide(tangent).normalized()
		var up := tangent.cross(across).normalized()
		last_axis = across
		var s := minf(t * float(widths.size() - 1), float(widths.size() - 1))
		var k := mini(int(s), widths.size() - 2)
		var radius := lerpf(float(widths[k]), float(widths[k + 1]), s - float(k))
		for j in range(sides):
			var a := TAU * float(j) / sides
			var n := across * cos(a) + up * sin(a)
			surf.set_normal(n)
			surf.add_vertex(p + n * radius)
		if i:
			for j in range(sides):
				var a := (i - 1) * sides + j
				var b := (i - 1) * sides + (j + 1) % sides
				for ix: int in [a, a + sides, b, b, a + sides, b + sides]:
					surf.add_index(ix)
	var node := MeshInstance3D.new()
	node.mesh = surf.commit()
	node.material_override = mat
	parent.add_child(node)
	return node

func tail(parent: Node3D, points: Array, widths: Array, depths: Array, mat: Material) -> MeshInstance3D:
	# A single swept surface keeps the whole plume round through its curl.
	var surf := SurfaceTool.new()
	surf.begin(Mesh.PRIMITIVE_TRIANGLES)
	const ROWS := 44
	const SIDES := 20
	for i in range(ROWS + 1):
		var t := float(i) / ROWS
		var p := curve(points, t)
		var tangent := (curve(points, minf(1.0, t + 0.001)) - curve(points, maxf(0.0, t - 0.001))).normalized()
		var x := Vector3.RIGHT.slide(tangent).normalized()
		var y := tangent.cross(x).normalized()
		var at := t * float(widths.size() - 1)
		var k := mini(int(at), widths.size() - 2)
		var f := smoothstep(0.0, 1.0, at - float(k))
		var rx := lerpf(float(widths[k]), float(widths[k + 1]), f)
		var ry := lerpf(float(depths[k]), float(depths[k + 1]), f)
		for j in range(SIDES + 1):
			var u := float(j) / SIDES
			var a := TAU * u
			var ripple := 1.0 + 0.014 * sin(5.0 * a + 4.0 * t)
			var n := (x * cos(a) / maxf(rx, 0.001) + y * sin(a) / maxf(ry, 0.001)).normalized()
			surf.set_normal(n)
			surf.set_uv(Vector2(u, t))
			surf.add_vertex(p + (x * rx * cos(a) + y * ry * sin(a)) * ripple)
		if i:
			for j in range(SIDES):
				var a := (i - 1) * (SIDES + 1) + j
				for ix: int in [a, a + SIDES + 1, a + 1, a + 1, a + SIDES + 1, a + SIDES + 2]:
					surf.add_index(ix)
	var node := MeshInstance3D.new()
	node.mesh = surf.commit()
	node.material_override = mat
	parent.add_child(node)
	return node
