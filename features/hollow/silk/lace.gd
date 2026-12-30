extends MultiMeshInstance3D
## Close-view silk and stems share a single batch, including loose ties
## for the feet and each new drop. All points are in clearing space.

# Placement is shared by the portrait, silk camera and the neighbours.
# Local bead marks (and therefore the save format) remain unchanged.
const OFFSET := Vector3(0.674,0,-0.335)
const STOP := Vector3(1.7,0,-0.48) + OFFSET
const HUB := Vector3(1.76, 0.63, -0.48)
const RIM := [
	Vector2(0.99, 0.98), Vector2(1.33, 0.94), Vector2(1.67, 0.92),
	Vector2(2.04, 0.96), Vector2(2.42, 1.02), Vector2(2.38, 0.78),
	Vector2(2.39, 0.49), Vector2(2.44, 0.18), Vector2(2.02, 0.19),
	Vector2(1.69, 0.16), Vector2(1.28, 0.20), Vector2(1.01, 0.17),
	Vector2(1.06, 0.45), Vector2(1.04, 0.71),
]
const PEARL := Color("e0e7d0")
const MIST := Color("a2bfb7")
const SHINE := Color("fff1c9")

var _points := PackedVector3Array()
var _moved := PackedVector3Array()
var _strands: Array[Vector2i] = []
var _thickness := PackedFloat32Array()
var _first := 0
var _next := 0

func weave(limit: int) -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	for i in RIM.size():
		var a := _rim(i)
		var b := _rim((i + 1) % RIM.size())
		_cord(HUB, a, Vector3.ZERO, 6, 0.00186)
		for span: float in [0.31, 0.64, 1.0]:
			var inner := (HUB - a.lerp(b, 0.5)) * 0.065
			inner.y -= 0.016
			_cord(HUB.lerp(a, span), HUB.lerp(b, span), inner * span, 4, 0.00153 + 0.00067 * span)
	_moved = _points.duplicate()

	var filament := CylinderMesh.new()
	filament.radial_segments = 5
	filament.rings = 0
	filament.height = 1.0
	filament.top_radius = 1.0
	filament.bottom_radius = 1.0
	filament.cap_top = false
	filament.cap_bottom = false
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	filament.material = mat
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = filament
	multimesh.instance_count = _strands.size() + 2 * limit + 176
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var foliage := MeshInstance3D.new()
	var leaves := ImmediateMesh.new()
	foliage.mesh = leaves
	foliage.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(foliage)
	leaves.surface_begin(Mesh.PRIMITIVE_TRIANGLES, mat)
	_stem(leaves, Vector3(0.90, -0.12, -0.60), [11, 12, 13, 0], 1.0)
	_stem(leaves, Vector3(2.53, -0.12, -0.59), [7, 6, 5, 4], -1.0)
	leaves.surface_end()
	_first = _next

func _rim(i: int) -> Vector3:
	var rim: Vector2 = RIM[i]
	return Vector3(rim.x, rim.y, HUB.z - 0.035 + sin(i * 1.4) * 0.024)

func _stem(leaves: ImmediateMesh, root: Vector3, knots: Array[int], side: float) -> void:
	# A tapered, bent shoot runs through the actual points of attachment.
	var a := root
	for i in knots.size():
		var b := _rim(knots[i])
		var p := a
		var radius := 0.025
		for j in range(1, 6):
			var f := j / 5.0
			var q := a.lerp(b, f) + Vector3(0.022 * cos(i * 1.6) * side, 0, 0.025) * sin(PI * f)
			radius = lerpf(0.027, 0.006, (i + f) * 0.25)
			var tone := Color("694333").lerp(Color("b57f4f"), (i + f) * 0.25)
			_line(p, q, radius, tone)
			var shine := Vector3(-0.32, 0, 0.87) * radius
			_line(p + shine, q + shine, radius * 0.25, tone.lightened(0.22))
			p = q
		for band in range(-1, 2):
			var center := b + Vector3(0, band * 0.008, radius * 0.95)
			var wrap := Vector3(radius * 1.04, band * side * 0.002, 0)
			_line(center - wrap, center + wrap, 0.0027, PEARL if band != 0 else MIST)
		a = b
	var bud := a + Vector3(0.026 * side, 0.040, 0.012)
	_line(a, bud, 0.006, Color("b99052"))
	_leaf(leaves, bud, Vector3(-0.151 * side, 0.060, -0.02), 0.046)
	_leaf(leaves, bud, Vector3(0.092 * side, 0.111, -0.026), 0.032)
	_leaf(leaves, _rim(knots[1]), Vector3(-0.149 * side, 0.068, 0.045), 0.041)
	_leaf(leaves, _rim(knots[0]), Vector3(-0.190 * side, 0.113, -0.005), 0.061)
	_leaf(leaves, _rim(knots[0]), Vector3(-0.129 * side, 0.019, 0.071), 0.040)

func _leaf(mesh: ImmediateMesh, root: Vector3, axis: Vector3, width: float) -> void:
	var normal := Vector3(-axis.y, axis.x, 0.0).normalized()
	for side: float in [-1.0, 1.0]:
		var edge := root
		var mid := root
		for i in range(1, 7):
			var t := i / 6.0
			var swell := sin(PI * t)
			var ridge := root + axis * t + Vector3(0, 0.023, 0.018) * swell
			var lip := ridge + (normal * side + Vector3.FORWARD * 0.39) * width * swell
			var green := Color("4c6e36") if side * axis.x > 0 else Color("315537")
			mesh.surface_set_color(green.lerp(Color("c4cb4e"), t * 0.76).srgb_to_linear())
			for vertex: Vector3 in [mid, edge, lip, mid, lip, ridge]:
				mesh.surface_add_vertex(vertex)
			if side > 0:
				_line(mid, ridge, 0.0019, Color("dbd673"))
			mid = ridge
			edge = lip

func _cord(a: Vector3, b: Vector3, bend: Vector3, steps: int, width: float) -> void:
	_points.append(a)
	for j in range(1, steps + 1):
		var u := float(j) / float(steps)
		var end := a.lerp(b, u) + bend * (4.0 * u * (1.0 - u))
		var idx := _points.size()
		_points.append(end)
		_strands.append(Vector2i(idx - 1, idx))
		_thickness.append(width)

func _line(a: Vector3, b: Vector3, r: float, tone: Color) -> void:
	var axis := b - a
	if axis.length_squared() < 0.0000001:
		return
	var across := Vector3(axis.y, -axis.x, 0.0).normalized()
	if across == Vector3.ZERO:
		across = Vector3.RIGHT
	var normal := across.cross(axis).normalized()
	var frame := Basis(across * r, axis + axis.normalized() * r, normal * r)
	multimesh.set_instance_transform(_next, Transform3D(frame, a.lerp(b, 0.5)))
	multimesh.set_instance_color(_next, tone.srgb_to_linear())
	_next += 1

## Opposite catches let the player choose any point, even inside an eye of silk.
func catches(at: Vector3) -> Vector2i:
	var ties := Vector2i.ZERO
	var left := INF
	var right := INF
	for i in _points.size():
		var offset := _points[i] - at
		var d := offset.length_squared() + 0.60 * offset.y * offset.y
		if offset.x < -0.033 and d < left:
			ties.x = i
			left = d
		if offset.x > 0.033 and d < right:
			ties.y = i
			right = d
	return ties

func flex(at: Vector3, elapsed: float, body: Vector3) -> void:
	_next = _first
	var ringing := elapsed > 0.0 and elapsed < 1.18
	for i in _points.size():
		var p := _points[i]
		# The occupied part of the net bows away under the spider's belly.
		var radial := Vector2(p.x - body.x, p.y - body.y).length()
		p.z -= 0.16 * (1.0 - smoothstep(0.07, 0.23, radial))
		if ringing:
			var d := p.distance_to(at)
			var t := maxf(0.0, elapsed - d * 0.56)
			var pulse := sin(t * 21.0) * exp(-6.1 * t - 4.4 * d)
			p += Vector3(0, -0.043, -0.019) * pulse
		_moved[i] = p
	for i in _strands.size():
		var ends := _strands[i]
		var a := _moved[ends.x]
		var tone := MIST.lerp(PEARL, 0.48 + 0.36 * sin(a.x * 17.0 + a.y * 8.0))
		if ringing:
			var wave := absf(a.distance_to(at) - elapsed * 1.8)
			tone = tone.lerp(SHINE, (1.0 - smoothstep(0.0, 0.09, wave)) * exp(-3.0 * elapsed))
		_line(a, _moved[ends.y], _thickness[i], tone)

func tie(pair: Vector2i, point: Vector3) -> void:
	_line(_moved[pair.x], point, 0.0019, PEARL)
	_line(_moved[pair.y], point, 0.0019, MIST)

# From across the clearing the spider is animated by its own clip.
# Use the very same thread layout, sag and bead contact as the close view.
func at_work(body: Vector3, drop: Vector3, elapsed: float) -> void:
	flex(drop, elapsed, body)
	tie(catches(drop), drop)
	multimesh.visible_instance_count = _next

func brace(feet: PackedVector3Array) -> void:
	# Each fan of three back feet bears on one continuous thread.
	for start in [0, 3]:
		var i := int(start)
		var pair := catches(feet[i + 1])
		_line(_moved[pair.x], feet[i], 0.0016, MIST)
		_line(feet[i], feet[i + 1], 0.0016, PEARL)
		_line(feet[i + 1], feet[i + 2], 0.0016, PEARL)
		_line(feet[i + 2], _moved[pair.y], 0.0016, MIST)
	multimesh.visible_instance_count = _next
