extends Node3D
## A plant-fibre scarf with a little pollen caught in its weave. The caller
## owns the craft, attachment and timing. Frames returned for hands are global.

const CLOTH := preload("res://features/hollow/glen/visitors/craft/scarf.gdshader")
const ROWS := 120
const SIDES := 12
const HALF_WIDTH := 0.049
const THICKNESS := 0.010
const KNOT := Vector3(-0.0985, 0.0, 0.0716)

var _cloth := ShaderMaterial.new()
var _body: MeshInstance3D
var _loose: MeshInstance3D
var _fringes: Array[MeshInstance3D] = []
var _knot: Node3D
var _built := false
var _woven := 0.0
var _wear := 0.0
var _tug := 0.0
var _time := 0.0

func _ready() -> void:
	_build()

## The neck frame faces +Z. Fit scales the whole scarf around that frame.
## The same call can place the scarf on a work surface before the try-on.
func bind(anchor: Node3D, neck: Transform3D = Transform3D.IDENTITY, fit := 1.0) -> void:
	if not anchor:
		return
	if get_parent() == null:
		anchor.add_child(self)
	elif get_parent() != anchor:
		reparent(anchor, false)
	transform = Transform3D(neck.basis * Basis.from_scale(Vector3.ONE * maxf(0.01, fit)), neck.origin)

## Woven grows from one end of the scarf to the other. Worn folds the flat
## ribbon around the neck. Tug moves the free ends gently toward the hand.
func pose(woven: float, worn: float, tug: float, time: float) -> void:
	_build()
	_woven = clampf(woven, 0.0, 1.0)
	_wear = smoothstep(0.0, 1.0, clampf(worn, 0.0, 1.0))
	_tug = clampf(tug, 0.0, 1.0)
	_time = time
	_body.visible = _woven > 0.0
	_body.set_blend_shape_value(0, _wear)
	_cloth.set_shader_parameter(&"woven", _woven)
	_cloth.set_shader_parameter(&"wear", _wear)
	_cloth.set_shader_parameter(&"tug", _tug)
	_cloth.set_shader_parameter(&"moment", _time)
	_loose.visible = _woven > 0.015 and _woven < 0.985
	_loose.transform = _frame_at(_woven, _wear)
	for i in 2:
		var t := float(i)
		var f := _frame_at(t, _wear)
		var out := -f.basis.z if i == 0 else f.basis.z
		var width := f.basis.x
		var normal := out.cross(width).normalized()
		_fringes[i].transform = Transform3D(Basis(width, normal, out), f.origin)
		_fringes[i].visible = _woven > (0.015 if i == 0 else 0.995)
	var knot_size := smoothstep(0.75, 1.0, _wear) * smoothstep(0.88, 1.0, _woven)
	_knot.visible = knot_size > 0.001
	_knot.scale = Vector3.ONE * maxf(0.001, knot_size)

## Global frame on the free woven edge, suitable for a hand target.
func pinch_frame() -> Transform3D:
	return global_transform * _frame_at(_woven, _wear)

## Global neck anchor frame. This is the center of the worn collar.
func neck_frame() -> Transform3D:
	return global_transform

func _flat(t: float) -> Vector3:
	return Vector3((t - 0.5) * 1.40, 0.012 + 0.002 * sin(t * TAU * 2.0), 0)

func _wrapped(t: float) -> Vector3:
	if t < 0.26:
		var u := t / 0.26
		return Vector3(-0.065, -0.36, 0.115).bezier_interpolate(Vector3(-0.07, -0.24, 0.13),
			KNOT - Vector3(0.035, 0.0, 0.025), KNOT, u)
	if t <= 0.74:
		var u := (t - 0.26) / 0.48
		var a := -0.82 + TAU * u
		return Vector3(0.135 * sin(a), 0.010 * sin(u * TAU) + 0.013 * u, 0.105 * cos(a))
	var u := (t - 0.74) / 0.26
	return (KNOT + Vector3.UP * 0.013).bezier_interpolate(KNOT + Vector3(0.027, -0.008, 0.023),
		Vector3(-0.19, -0.16, 0.064), Vector3(-0.19, -0.265, 0.05), u)

func _width_at(t: float, wrapped: bool) -> Vector3:
	if not wrapped:
		return Vector3.BACK
	var collar := smoothstep(0.19, 0.28, t) * (1.0 - smoothstep(0.72, 0.81, t))
	return Vector3.RIGHT.lerp(Vector3.UP, collar).normalized()

func _center(t: float, wear: float) -> Vector3:
	var p := _flat(t).lerp(_wrapped(t), wear)
	var tail := maxf(1.0 - smoothstep(0.0, 0.23, t), smoothstep(0.77, 1.0, t))
	p.z += wear * tail * (0.003 * sin(_time * 2.2 + t * 6.0) + 0.018 * _tug)
	return p

func _frame_at(t: float, wear: float) -> Transform3D:
	var lo := maxf(0.0, t - 0.001)
	var hi := minf(1.0, t + 0.001)
	var tangent := (_center(hi, wear) - _center(lo, wear)).normalized()
	var width := _width_at(t, false).lerp(_width_at(t, true), wear).slide(tangent).normalized()
	if width.length_squared() < 0.1:
		width = Vector3.UP.slide(tangent).normalized()
	var normal := tangent.cross(width).normalized()
	return Transform3D(Basis(width, normal, tangent), _center(t, wear))

func _arrays(wrapped: bool) -> Array:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uv := PackedVector2Array()
	var indices := PackedInt32Array()
	for row in ROWS + 1:
		var t := float(row) / ROWS
		# Build the two shapes without the animated wind displacement.
		var center := _wrapped(t) if wrapped else _flat(t)
		var lo := maxf(0.0, t - 0.001)
		var hi := minf(1.0, t + 0.001)
		var tangent := ((_wrapped(hi) - _wrapped(lo)) if wrapped else (_flat(hi) - _flat(lo))).normalized()
		var width := _width_at(t, wrapped).slide(tangent).normalized()
		var normal := tangent.cross(width).normalized()
		var end := 0.75 + 0.25 * smoothstep(0.0, 0.025, minf(t, 1.0 - t))
		for col in SIDES:
			var a := TAU * float(col) / SIDES
			var x := cos(a)
			var y := sin(a)
			vertices.append(center + width * HALF_WIDTH * end * x + normal * THICKNESS * y)
			normals.append((width * x * THICKNESS + normal * y * HALF_WIDTH).normalized())
			uv.append(Vector2(t, 0.5 + 0.5 * x))
		if row > 0:
			for col in SIDES:
				var a := (row - 1) * SIDES + col
				var b := (row - 1) * SIDES + (col + 1) % SIDES
				for index: int in [a, a + SIDES, b, b, a + SIDES, b + SIDES]:
					indices.append(index)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays

func _build() -> void:
	if _built:
		return
	_built = true
	_cloth.shader = CLOTH
	_cloth.set_shader_parameter(&"fibre", Color("699574"))
	_cloth.set_shader_parameter(&"gold", Color("efb94f"))
	var flat := _arrays(false)
	var wrapped := _arrays(true)
	var target: Array = []
	target.resize(Mesh.ARRAY_MAX)
	target[Mesh.ARRAY_VERTEX] = wrapped[Mesh.ARRAY_VERTEX]
	target[Mesh.ARRAY_NORMAL] = wrapped[Mesh.ARRAY_NORMAL]
	var shapes: Array[Array] = [target]
	var mesh := ArrayMesh.new()
	mesh.add_blend_shape(&"Wear")
	mesh.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, flat, shapes)
	mesh.surface_set_material(0, _cloth)
	_body = MeshInstance3D.new()
	_body.name = "WovenScarf"
	_body.mesh = mesh
	_body.extra_cull_margin = 1.6
	add_child(_body)
	var fringe := _threads(0.033, 0.0028, Color("a1ad6e"))
	for i in 2:
		var node := MeshInstance3D.new()
		node.mesh = fringe
		add_child(node)
		_fringes.append(node)
	_loose = MeshInstance3D.new()
	_loose.name = "LooseThread"
	_loose.mesh = _threads(0.090, 0.0018, Color("e1b763"))
	add_child(_loose)
	_knot = _make_knot()
	pose(0.0, 0.0, 0.0, 0.0)

func _threads(length: float, radius: float, tint: Color) -> ArrayMesh:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.roughness = 0.95
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(mat)
	const RINGS := 7
	const AROUND := 6
	for strand in 7:
		var x := lerpf(-0.037, 0.037, float(strand) / 6.0)
		var run := length * (0.79 + 0.21 * sin(float(strand) * 2.3))
		var offset := strand * RINGS * AROUND
		for row in RINGS:
			var t := float(row) / (RINGS - 1)
			var center := Vector3(x + 0.004 * sin(t * PI + strand) * t, 0.004 * sin(PI * t), run * t)
			for col in AROUND:
				var a := TAU * float(col) / AROUND
				var n := Vector3(cos(a), sin(a), 0)
				surface.set_normal(n)
				surface.add_vertex(center + n * radius * (1.0 - 0.55 * t))
			if row > 0:
				for col in AROUND:
					var a := offset + (row - 1) * AROUND + col
					var b := offset + (row - 1) * AROUND + (col + 1) % AROUND
					for index: int in [a, b, a + AROUND, b, b + AROUND, a + AROUND]:
						surface.add_index(index)
	return surface.commit()

func _make_knot() -> Node3D:
	var node := Node3D.new()
	add_child(node)
	node.position = KNOT + Vector3(-0.006, 0.003, 0.004)
	var bead := SphereMesh.new()
	bead.radius = 1.0
	bead.height = 2.0
	bead.radial_segments = 20
	bead.rings = 10
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("789d78")
	mat.roughness = 0.94
	for i in 3:
		var fold := MeshInstance3D.new()
		node.add_child(fold)
		fold.mesh = bead
		fold.material_override = mat
		fold.position = Vector3((i - 1) * 0.019, 0, 0.006 * sin(float(i) * PI * 0.5))
		fold.scale = Vector3(0.025, 0.042, 0.025)
		fold.rotation.z = -0.48 + 0.47 * i
	return node
