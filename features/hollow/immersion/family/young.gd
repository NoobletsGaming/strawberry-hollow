extends Node3D
## A feet-origin young wren, facing -Z. Its coat and folded feathers are
## immutable shared meshes. Growth, gaze, breath and wing strokes live on
## each instance. The caller owns all movement and the calendar.

const SHAPES := preload("res://features/hollow/immersion/wren/mesh.gd")
const SKIN := preload("res://features/hollow/immersion/wren/skin.gdshader")
const WING := preload("res://features/hollow/immersion/wren/wing.gdshader")
const GLOSS := preload("res://features/hollow/immersion/wren/eye.gdshader")
const HEAD_PIVOT := Vector3(0.0, 0.20, -0.24)
const BILL_END := Vector3(0.0, -0.009, -0.275)

## The larger crown, shallow neck and round breast form one continuous coat.
## Its coordinates also match the head pivot used by the shared skin shader.
class Coat:
	const PROFILE := [
		Vector4(-0.430, 0.0005, 0.0005, 0.030), Vector4(-0.402, 0.175, 0.235, 0.030),
		Vector4(-0.330, 0.300, 0.375, 0.028), Vector4(-0.220, 0.377, 0.452, 0.015),
		Vector4(-0.070, 0.415, 0.495, -0.018), Vector4(0.075, 0.408, 0.480, -0.069),
		Vector4(0.190, 0.394, 0.440, -0.135), Vector4(0.285, 0.401, 0.400, -0.193),
		Vector4(0.385, 0.379, 0.355, -0.223), Vector4(0.475, 0.310, 0.295, -0.239),
		Vector4(0.545, 0.211, 0.212, -0.242), Vector4(0.590, 0.103, 0.110, -0.242),
		Vector4(0.615, 0.0005, 0.0005, -0.242),
	]
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	var indices := PackedInt32Array()

	func _section(t: float) -> Vector4:
		var u := clampf(t, 0.0, 1.0) * float(PROFILE.size() - 1)
		var i := mini(floori(u), PROFILE.size() - 2)
		var a: Vector4 = PROFILE[maxi(0, i - 1)]
		var b: Vector4 = PROFILE[i]
		var c: Vector4 = PROFILE[i + 1]
		var d: Vector4 = PROFILE[mini(PROFILE.size() - 1, i + 2)]
		return b.cubic_interpolate(c, a, d, u - float(i))

	func _point(section: Vector4, angle: float) -> Vector3:
		return Vector3(sin(angle) * maxf(0.0005, section.y) * (1.0 - 0.055 * cos(angle)),
			section.x, section.w + cos(angle) * maxf(0.0005, section.z))

	func _normal(t: float, angle: float) -> Vector3:
		var along := _point(_section(minf(1.0, t + 0.0008)), angle) - _point(_section(maxf(0.0, t - 0.0008)), angle)
		var around := _point(_section(t), angle + 0.001) - _point(_section(t), angle - 0.001)
		return around.cross(along).normalized()

	func socket(side: float) -> Transform3D:
		# Place each eye on the actual curved coat, slightly inset. The local
		# X axis follows the surface normal, including its upward tilt.
		var t := 7.7 / float(PROFILE.size() - 1)
		var angle := PI - side * 0.54
		var p := _point(_section(t), angle)
		var n := _normal(t, angle)
		var x := n * side
		var y := Vector3.UP.slide(x).normalized()
		return Transform3D(Basis(x, y, x.cross(y).normalized()), p - n * 0.0215)

	func _colour(p: Vector3) -> Color:
		var warm := Color("bf8050")
		var crown := Color("ad6841")
		var buff := Color("edc68e")
		var cream := Color("f7dba7")
		var c := warm.lerp(crown, 0.54 * smoothstep(0.04, 0.60, p.y))
		var belly := 1.0 - smoothstep(-0.36, -0.04, p.y)
		var breast := (1.0 - smoothstep(-0.26, 0.08, p.z)) * (1.0 - smoothstep(0.18, 0.39, p.y))
		c = c.lerp(buff, maxf(0.90 * belly, 0.94 * breast))
		var throat := (1.0 - smoothstep(-0.49, -0.24, p.z)) * smoothstep(-0.18, 0.10, p.y)
		throat *= 1.0 - smoothstep(0.20, 0.39, p.y)
		c = c.lerp(cream, 0.40 * throat)
		# A soft crown and cheek, with the adult's stripe only faintly suggested.
		var cheek := (1.0 - smoothstep(0.07, 0.17, absf(p.y - 0.26))) * smoothstep(0.14, 0.29, absf(p.x))
		return c.lerp(buff, 0.14 * cheek)

	func _vertex(p: Vector3, n: Vector3, c: Color) -> void:
		vertices.append(p)
		normals.append(n)
		colours.append(c)

	func build() -> ArrayMesh:
		const ROWS := 36
		const SIDES := 32
		for i in ROWS + 1:
			var t := float(i) / ROWS
			var section := _section(t)
			for j in SIDES + 1:
				var angle := TAU * float(j) / SIDES
				var p := _point(section, angle)
				_vertex(p, _normal(t, angle), _colour(p))
		for i in ROWS:
			for j in SIDES:
				var a := i * (SIDES + 1) + j
				var b := a + SIDES + 1
				indices.append_array(PackedInt32Array([a, b, a + 1, a + 1, b, b + 1]))
		# Small swept down tufts grow directly from the coat. The skin shader
		# lifts their tips very slightly on the grazing silhouette.
		var rng := RandomNumberGenerator.new()
		rng.seed = 447182
		for i in 1250:
			var t := rng.randf_range(0.12, 0.91)
			var angle := rng.randf_range(0.0, TAU)
			var p := _point(_section(t), angle)
			if p.y > 0.20 and p.y < 0.44 and p.z < -0.36:
				continue
			var n := _normal(t, angle)
			var sweep := Vector3(rng.randf_range(-0.22, 0.22), -0.78, 0.58).slide(n).normalized()
			var across := n.cross(sweep).normalized() * rng.randf_range(0.003, 0.006)
			var base := _colour(p)
			base.a = 0.0
			var tip := base.lightened(0.045)
			tip.a = rng.randf_range(0.32, 0.67)
			var a := vertices.size()
			_vertex(p - across, n, base)
			_vertex(p + across, n, base)
			_vertex(p + sweep * rng.randf_range(0.012, 0.025) + n * 0.001, n, tip)
			indices.append_array(PackedInt32Array([a, a + 1, a + 2, a + 1, a, a + 2]))
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colours
		arrays[Mesh.ARRAY_INDEX] = indices
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return mesh

static var _meshes: Dictionary = {}
static var _skin: ShaderMaterial
static var _wing: ShaderMaterial
static var _eye: ShaderMaterial
static var _matte: StandardMaterial3D
static var _horn: StandardMaterial3D

var _rig: Node3D
var _body: Node3D
var _head: Node3D
var _upper: Node3D
var _jaw: Node3D
var _tail: Node3D
var _coat: MeshInstance3D
var _wings: Array[Node3D] = []
var _wing_surfaces: Array[MeshInstance3D] = []
var _eyes: Array[Node3D] = []
var _lids: Array[Node3D] = []
var _legs: Array[Node3D] = []
var _feet: Array[Node3D] = []

static func _make_assets() -> void:
	if not _meshes.is_empty():
		return
	_skin = ShaderMaterial.new()
	_skin.shader = SKIN
	_wing = ShaderMaterial.new()
	_wing.shader = WING
	_eye = ShaderMaterial.new()
	_eye.shader = GLOSS
	_matte = StandardMaterial3D.new()
	_matte.vertex_color_use_as_albedo = true
	_matte.vertex_color_is_srgb = true
	_matte.roughness = 0.87
	_horn = StandardMaterial3D.new()
	_horn.vertex_color_use_as_albedo = true
	_horn.vertex_color_is_srgb = true
	_horn.roughness = 0.55
	_meshes["coat"] = Coat.new().build()
	var warm := Color("bf8050")
	var edge := Color("dca86a")
	var dark := Color("975636")
	var shade := Color("78462e")
	var m := SHAPES.new()
	for i in 3:
		var f := float(i) - 1.0
		m.feather(Vector3(f * 0.022, 0.0, 0.0), Vector3(f * 0.066, 0.11 - absf(f) * 0.013, 0.27 - absf(f) * 0.026),
			Vector3(0, 0.018, 0.0), Vector3.RIGHT, 0.057, 0.015, warm, edge, dark, 12, 6)
	_meshes["tail"] = m.finish()
	for side: float in [-1.0, 1.0]:
		var key := "l" if side < 0 else "r"
		m = SHAPES.new()
		m.feather(Vector3(0, 0.01, -0.095), Vector3(-side * 0.008, -0.155, 0.43),
			Vector3(side * 0.025, 0.042, 0), Vector3.UP, 0.175, 0.070, warm, edge, dark, 16, 8)
		for j in 4:
			var f := float(j)
			m.feather(Vector3(side * 0.040, 0.012 - 0.049 * f, 0.10 + 0.013 * f),
				Vector3(side * 0.008, -0.050 - 0.043 * f, 0.50 - 0.029 * f),
				Vector3(side * 0.023, 0.009, 0), Vector3.UP, 0.052, 0.015, dark, edge, shade, 12, 6, 2)
		for row in 2:
			for j in 3:
				var f := float(j)
				m.feather(Vector3(side * (0.060 + 0.004 * row), 0.085 - 0.071 * f, -0.012 + 0.094 * row + 0.023 * f),
					Vector3(side * (0.047 + 0.004 * row), 0.020 - 0.071 * f, 0.188 + 0.088 * row + 0.018 * f),
					Vector3(side * 0.009, 0.007, 0), Vector3.UP, 0.048, 0.010, warm, edge, dark, 8, 6)
		_meshes["wing_" + key] = m.finish()
		m = SHAPES.new()
		m.oval(Vector3.ZERO, Vector3(0.025, 0.069, 0.063), Color("291a12"), Color("473022"), 16, 10)
		_meshes["eye_" + key] = m.finish()
		m = SHAPES.new()
		m.cord(PackedVector3Array([Vector3(side * 0.012, 0.002, -0.045), Vector3(side * 0.017, -0.008, -0.016),
			Vector3(side * 0.017, -0.008, 0.016), Vector3(side * 0.012, 0.002, 0.045)]),
			PackedFloat32Array([0.001, 0.003, 0.003, 0.001]), shade, 6)
		_meshes["lid_" + key] = m.finish()
		m = SHAPES.new()
		m.oval(Vector3(0, -0.002, 0), Vector3(0.027, 0.031, 0.031), Color("a56e49"), Color("cb9464"), 8, 5)
		for j in 4:
			var x := (float(j) - 1.0) * 0.047 if j < 3 else -side * 0.012
			var end := Vector3(x, -0.032, -0.101 + absf(x) * 0.30) if j < 3 else Vector3(x, -0.031, 0.073)
			m.cord(PackedVector3Array([Vector3.ZERO, end * 0.55 + Vector3.UP * 0.005, end]),
				PackedFloat32Array([0.015, 0.011, 0.005]), Color("b77f55"), 5)
			var claw := end + Vector3(x * 0.08, -0.003, -0.015 if j < 3 else 0.012)
			m.cord(PackedVector3Array([end, claw]), PackedFloat32Array([0.005, 0.0008]), Color("d5a772"), 5)
		_meshes["foot_" + key] = m.finish()
	for upper in [true, false]:
		m = SHAPES.new()
		m.bill(upper, Color("a57142") if upper else Color("c48c54"), Color("765037"))
		if upper:
			for side: float in [-1.0, 1.0]:
				m.oval(Vector3(side*.059, .005, -.072), Vector3(.014,.013,.034),
					Color("bc8743"), Color("e5b85e"), 8, 5)
		_meshes["upper" if upper else "lower"] = m.finish()
	m = SHAPES.new()
	m.cord(PackedVector3Array([Vector3.ZERO, Vector3(0, -0.48, 0.05), Vector3.DOWN]),
		PackedFloat32Array([0.029, 0.026, 0.020]), Color("a97650"), 6)
	_meshes["leg"] = m.finish()

func _pivot(parent: Node3D, at: Vector3) -> Node3D:
	var node := Node3D.new()
	parent.add_child(node)
	node.position = at
	return node

func _piece(parent: Node3D, key: String, material: Material) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.mesh = _meshes[key]
	piece.material_override = material
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(piece)
	return piece

## Call once after parenting. Repeated calls are harmless.
func setup() -> void:
	if _rig:
		return
	_make_assets()
	_rig = _pivot(self, Vector3.ZERO)
	_body = _pivot(_rig, Vector3(0, 0.54, 0))
	_coat = _piece(_body, "coat", _skin)
	_coat.extra_cull_margin = 0.3
	_head = _pivot(_body, HEAD_PIVOT)
	_upper = _pivot(_head, Vector3(0, .107, -.362))
	_upper.scale = Vector3(1.34,1.04,.58)
	_piece(_upper, "upper", _horn)
	_jaw = _pivot(_head, Vector3(0, .095, -.362))
	_jaw.scale = Vector3(1.26,.94,.58)
	_piece(_jaw, "lower", _horn)
	_tail = _pivot(_body, Vector3(0, -0.06, 0.39))
	_piece(_tail, "tail", _matte)
	var coat := Coat.new()
	for side: float in [-1.0, 1.0]:
		var key := "l" if side < 0 else "r"
		# The round flank is wider than the adult's. Bring the shoulder out
		# onto its surface so the coverts remain visible even at rest.
		var wing := _pivot(_body, Vector3(side * .353, .089, -.087))
		var vane := _piece(wing, "wing_" + key, _wing)
		vane.extra_cull_margin = 0.30
		_wings.append(wing)
		_wing_surfaces.append(vane)
		var socket := coat.socket(side)
		var eye := _pivot(_head, socket.origin - HEAD_PIVOT)
		eye.basis = socket.basis
		_piece(eye, "eye_" + key, _eye)
		_eyes.append(eye)
		var lid := _pivot(_head, eye.position)
		lid.basis = socket.basis
		_piece(lid, "lid_" + key, _matte)
		_lids.append(lid)
		var leg := _pivot(_rig, Vector3.ZERO)
		_piece(leg, "leg", _horn)
		_legs.append(leg)
		var foot := _pivot(_rig, Vector3.ZERO)
		_piece(foot, "foot_" + key, _horn)
		_feet.append(foot)
	pose(0.0, 0.0, Vector2.ZERO, 0.0, 0.0, 0.0, 0.0, 0.0)

## Maturity, crouch, wing, voice and blink are fractions. Gaze is yaw and
## pitch in radians, and phase is the wingbeat angle in radians.
func pose(seconds: float, maturity: float, gaze: Vector2, crouch: float, wing: float,
		phase: float, voice: float, blink: float, fold_feet := .0) -> void:
	if not _rig:
		return
	var age := clampf(maturity, 0.0, 1.0)
	var low := clampf(crouch, 0.0, 1.0)
	var lift := clampf(wing, 0.0, 1.0)
	var call := clampf(voice, 0.0, 1.0)
	var shut := clampf(blink, 0.0, 1.0)
	var size := lerpf(0.33, 0.625, age)
	var breadth := lerpf(1.20, 1.13, age)
	_body.scale = Vector3(size * breadth, size, size * 0.96)
	_body.position = Vector3(0, size * (0.54 - 0.057 * low + 0.014 * call + 0.003 * sin(seconds * 3.1)), 0)
	_body.rotation.x = -0.10 * low + 0.045 * lift + 0.012 * sin(seconds * 2.4)
	_head.rotation = Vector3(clampf(gaze.y, -0.55, 0.55) * 0.68 + 0.124 * call,
		clampf(gaze.x, -1.0, 1.0) * 0.72, 0.060 * sin(seconds * 1.9) * (1.0 - lift))
	_coat.set_instance_shader_parameter(&"head_turn", _head.rotation)
	_jaw.rotation.x = -0.34 * call
	_tail.rotation.x = 0.07 * sin(seconds * 2.3) - 0.16 * lift + 0.12 * low
	_tail.rotation.y = 0.035 * sin(seconds * 1.5)
	_tail.scale = Vector3(1.0, lerpf(0.72, 1.0, age), lerpf(0.65, 1.0, age))
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var sweep := Basis(Vector3.BACK, side * lift * (0.10 + 0.64 * sin(phase)))
		var rest_splay := (0.07 + 0.035 * (1.0 - age)) * (1.0 - lift)
		var spread := Basis(Vector3.UP, side * (rest_splay + 1.18 * lift))
		# A partly raised leading edge shows the rounded vane during a
		# tentative flap. A fully edge-on wing reads as a thin stick.
		var turn := Basis(Vector3.BACK, side * lift * (0.73 + 0.10 * sin(phase)))
		_wings[i].basis = sweep * spread * turn
		_wings[i].scale = Vector3(1, 1.0 + 0.25 * lift, lerpf(0.88, 1.0, age) * (1.0 + 0.24 * lift))
		_wing_surfaces[i].set_instance_shader_parameter(&"wing_pose",
			Vector4(lift, 0.5 - 0.5 * cos(phase), 0.0, side))
		_eyes[i].visible = shut < 0.64
		var eye_size := lerpf(1.48, 1.32, age)
		_eyes[i].scale = Vector3(eye_size * 1.15, eye_size * maxf(0.16, 1.0 - 1.35 * shut), eye_size)
		_lids[i].visible = shut >= 0.64
		_lids[i].scale = Vector3(eye_size * 1.60, eye_size, eye_size)
		var hip: Vector3 = _body.transform * Vector3(side * 0.105, -0.30, 0.035)
		# In flight the toes trail the breast. They come forwards again
		# before the claws touch the curved bark.
		var tucked := clampf(fold_feet,.0,1.)
		_feet[i].position = Vector3(side*(.135-.02*tucked),.036+.188*tucked,-.015+.18*tucked)*size
		_feet[i].rotation.x = -1.73*tucked
		_feet[i].scale = Vector3.ONE * size
		var span: Vector3 = _feet[i].position - hip
		_legs[i].position = hip
		_legs[i].basis = Basis(Quaternion(Vector3.DOWN, span.normalized())) * Basis.from_scale(Vector3(size, span.length(), size))

## Points are local to this node, including the current pose.
func soles() -> PackedVector3Array:
	var points := PackedVector3Array()
	for foot in _feet:
		points.append(foot.transform * Vector3(0, -0.036, -0.018))
	return points

func beak() -> Vector3:
	return _body.transform * (_head.transform * (_upper.transform * BILL_END)) if _rig else Vector3.ZERO

func face() -> Vector3:
	return _body.transform * (_head.transform * Vector3(0, 0.20, -0.315)) if _rig else Vector3.ZERO
