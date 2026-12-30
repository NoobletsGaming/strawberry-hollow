extends Node3D
## Small, static details for the outside of the colour corner. Mount at identity
## under workbank._site. The bench, press, seats, rack and walking lane stay bare.

const SCULPT := preload("res://features/hollow/glen/land/sculpt.gd")
const SHAPE := preload("res://features/hollow/glen/land/work_shape.gd")
const MAP := preload("res://features/hollow/glen/land/reach_map.gd")
const LEAF := preload("res://features/hollow/glen/land/reach_leaf.gdshader")
const CONTACT := preload("res://features/hollow/glen/contact.gdshader")
const BASKET := Vector2(-1.60, -0.48)

var _built := false
var _origin_y := 0.0

func setup() -> void:
	if _built:
		return
	_built = true
	_origin_y = MAP.position_on(SHAPE.to_route(Vector2(0.0, 0.55))).y
	var s := SCULPT.new()
	_basket(s)
	_vine(s)
	# The two outer joints get small crossed ties and exposed wood pegs.
	_tie(s, Vector3(-1.15, 1.10, -0.23), Vector3(0.0, 0.51, 0.86), Vector3(-1, 0, 0))
	_tie(s, Vector3(1.15, 1.46, -1.42), Vector3.UP, Vector3(1, 0, 0))
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	paint.roughness = 0.87
	_mesh(s.herbs.finish(paint), "TiesFlowersAndTow")
	var leaves := ShaderMaterial.new()
	leaves.shader = LEAF
	_mesh(s.foliage.finish(leaves), "ClimbingLeaves")
	var shade := ShaderMaterial.new()
	shade.shader = CONTACT
	shade.set_shader_parameter("resin", Color(0.12, 0.078, 0.035, 0.33))
	_mesh(s.moss.finish(shade), "BasketContact")

func _mesh(mesh: Mesh, label: String) -> void:
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)

func _ground(p: Vector2) -> float:
	return MAP.floor_y(SHAPE.to_route(p)) - _origin_y

func _basket(s: SCULPT) -> void:
	var base := Vector3(BASKET.x, _ground(BASKET) - 0.008, BASKET.y)
	var cane := Color("ad824b").srgb_to_linear()
	var pale := Color("d2a76b").srgb_to_linear()
	var inner := Color("765737").srgb_to_linear()
	# A shallow, irregular woven bowl, with an open mouth and a visible inner lip.
	var last := -1
	for ring in 6:
		var t := float(ring) / 5.0
		var r := lerpf(0.104, 0.145, t) + 0.008 * sin(t * PI)
		var start := s.herbs.count
		for j in 24:
			var a := TAU * float(j) / 24.0
			var w := 1.0 + 0.035 * sin(3.0 * a + 0.5)
			var p := base + Vector3(cos(a) * r * w, 0.137 * t + 0.003 * t * sin(3.0 * a), sin(a) * r * w * 0.90)
			var c := inner.lerp(cane, 0.36 + 0.19 * t + 0.10 * cos(12.0 * a))
			s.herbs.vertex(p, Vector2(float(j) / 24.0, t), c)
		if last >= 0:
			for j in 24:
				var n := (j + 1) % 24
				s.herbs.quad(last + j, start + j, start + n, last + n)
		last = start
	# Raised horizontal weft, alternating over the upright stakes.
	for row in 6:
		var t := float(row + 1) / 6.0
		var r := lerpf(0.104, 0.145, t) + 0.008 * sin(t * PI)
		var coil: Array[Vector3] = []
		var widths: Array[float] = []
		for j in 49:
			var a := TAU * float(j) / 48.0
			var wobble := 1.0 + 0.035 * sin(3.0 * a + 0.5)
			var rr := r * wobble + 0.003 * cos(a * 12.0 + float(row) * PI)
			coil.append(base + Vector3(cos(a) * rr, 0.137 * t + 0.003 * t * sin(3.0 * a), sin(a) * rr * 0.90))
			widths.append(0.0055 if row < 5 else 0.008)
		s.tube(s.herbs, coil, widths, pale.lerp(cane, 0.30 + 0.09 * float(row % 3)), 5, 1)
	for stake in 12:
		var a := TAU * float(stake) / 12.0
		var points: Array[Vector3] = []
		for j in 5:
			var t := float(j) / 4.0
			var r := lerpf(0.104, 0.145, t) + 0.008 * sin(t * PI) + 0.002 * cos(t * TAU * 2.5)
			points.append(base + Vector3(cos(a) * r, 0.137 * t, sin(a) * r * 0.90))
		s.tube(s.herbs, points, [0.005, 0.005, 0.005, 0.005, 0.006], cane, 5, 1)
	# Three little skeins of stained tow, wound around soft uneven bundles.
	var dyes := [Color("78899b"), Color("c8954e"), Color("a76d83")]
	for j in 3:
		var a := TAU * float(j) / 3.0 + 0.4
		var at := base + Vector3(cos(a) * 0.055, 0.133 + 0.008 * float(j % 2), sin(a) * 0.050)
		var tint: Color = dyes[j].srgb_to_linear()
		_oval(s.herbs, at, Vector3(0.064, 0.051, 0.057), tint)
		for k in 3:
			var fibre: Array[Vector3] = []
			for n in 13:
				var turn := TAU * float(n) / 12.0
				fibre.append(at + Vector3(cos(turn) * 0.063, sin(turn) * 0.049, (float(k) - 1.0) * 0.017 + 0.008 * sin(turn)))
			s.tube(s.herbs, fibre, [0.0025, 0.0025, 0.0025, 0.0025, 0.0025, 0.0025, 0.0025, 0.0025, 0.0025, 0.0025, 0.0025, 0.0025, 0.0025], tint.lightened(0.10), 4, 1)
	_contact(s.moss, BASKET, Vector2(0.24, 0.19))

func _vine(s: SCULPT) -> void:
	var green := Color("76914b").srgb_to_linear()
	var foot := Vector3(-1.15, _ground(Vector2(-1.15, -1.39)) - 0.03, -1.39)
	var bend := Vector3(-1.19, 0.72, -0.87)
	var tip := Vector3(-1.15, 1.10, -0.23)
	var stem: Array[Vector3] = []
	var widths: Array[float] = []
	for j in 15:
		var t := float(j) / 14.0
		var p := foot.lerp(bend, t / 0.64) if t < 0.64 else bend.lerp(tip, (t - 0.64) / 0.36)
		# Keep the whole vine on the outside of the post, away from the press.
		p += Vector3(-0.056 - 0.018 * cos(t * TAU * 2.0), 0.0, 0.046 * sin(t * TAU * 2.0))
		stem.append(p)
		widths.append(lerpf(0.013, 0.004, t))
	s.tube(s.herbs, stem, widths, green.darkened(0.26), 6, 2)
	for j in 7:
		var p: Vector3 = stem[2 + j * 2]
		var sign_z := -1.0 if j % 2 == 0 else 1.0
		var q := p + Vector3(-0.050, 0.024, sign_z * 0.037)
		s.tube(s.herbs, [p, p.lerp(q, 0.5) + Vector3.UP * 0.009, q], [0.005, 0.004, 0.003], green, 5, 2)
		var d := Vector3(-0.077 - 0.012 * float(j % 3), 0.015, sign_z * 0.057)
		s.heart(q, d, 0.038, 0.018, green.lightened(0.025 * float(j % 3)), 12)
	# Loose, outward-facing blossom clusters, never across the bench opening.
	for j in 3:
		var p: Vector3 = stem[5 + 4 * j]
		var q := p + Vector3(-0.095, 0.043, (0.025 if j % 2 == 0 else -0.025))
		s.tube(s.herbs, [p, p.lerp(q, 0.6) + Vector3.UP * 0.015, q], [0.005, 0.004, 0.003], green, 5, 2)
		_flower(s.herbs, q, Vector3(-0.72, 0.58, 0.28).normalized(), float(j) * 0.7)

func _flower(out: SCULPT.Surface, at: Vector3, normal: Vector3, phase: float) -> void:
	var side := normal.cross(Vector3.UP).normalized()
	var up := normal.cross(side).normalized()
	var blush := Color("ca8377").srgb_to_linear()
	var cream := Color("f4cb9e").srgb_to_linear()
	for petal in 5:
		var a := phase + TAU * float(petal) / 5.0
		var d := side * cos(a) + up * sin(a)
		var w := normal.cross(d).normalized()
		var last := -1
		for row in 5:
			var t := float(row) / 4.0
			var width := 0.013 * maxf(0.025, sin(t * PI))
			var start := out.count
			for k in 3:
				var u := float(k - 1)
				var p := at + d * (0.005 + t * 0.035) + w * u * width
				p += normal * (0.004 + 0.010 * sin(t * PI) - absf(u) * width * 0.28)
				out.vertex(p, Vector2(t, u * 0.5 + 0.5), blush.lerp(cream, 0.36 + 0.58 * t))
			if last >= 0:
				for k in 2:
					out.quad(last + k, start + k, start + k + 1, last + k + 1)
			last = start
	_oval(out, at + normal * 0.008, Vector3(0.009, 0.009, 0.009), Color("d4a453").srgb_to_linear())

func _tie(s: SCULPT, at: Vector3, axis: Vector3, outward: Vector3) -> void:
	axis = axis.normalized()
	var u := (outward - axis * outward.dot(axis)).normalized()
	var v := axis.cross(u).normalized()
	var flax := Color("c49a60").srgb_to_linear()
	var wrap: Array[Vector3] = []
	var widths: Array[float] = []
	for j in 29:
		var t := float(j) / 28.0
		var a := TAU * 2.2 * t
		wrap.append(at + axis * lerpf(-0.038, 0.038, t) + (u * cos(a) + v * sin(a)) * 0.048)
		widths.append(0.0055)
	s.tube(s.herbs, wrap, widths, flax, 5, 1)
	var knot := at + u * 0.054
	for sign_value: float in [-1.0, 1.0]:
		var loop: Array[Vector3] = [knot, knot + v * sign_value * 0.017 + axis * 0.019,
			knot + v * sign_value * 0.030 + u * 0.009, knot + v * sign_value * 0.018 - axis * 0.013, knot]
		s.tube(s.herbs, loop, [0.0055, 0.0055, 0.0055, 0.0055, 0.0055], flax.lightened(0.06), 5, 2)
		var tail: Array[Vector3] = [knot, knot + v * sign_value * 0.017 - Vector3.UP * 0.035,
			knot + v * sign_value * 0.026 - Vector3.UP * (0.078 + 0.014 * sign_value)]
		s.tube(s.herbs, tail, [0.0055, 0.0045, 0.0025], flax, 5, 3)
	# A small cross pin shows through the outer face of the joint.
	var pin := at - axis * 0.046
	s.tube(s.herbs, [pin - u * 0.045, pin, pin + u * 0.052], [0.009, 0.010, 0.009],
		Color("a47743").srgb_to_linear(), 7, 2)

func _oval(out: SCULPT.Surface, at: Vector3, size: Vector3, tint: Color) -> void:
	var last := -1
	for row in 7:
		var t := float(row) / 6.0
		var phi := 0.005 + (PI - 0.01) * t
		var start := out.count
		for j in 10:
			var a := TAU * float(j) / 10.0
			var p := at + Vector3(cos(a) * sin(phi) * size.x, cos(phi) * size.y, sin(a) * sin(phi) * size.z)
			out.vertex(p, Vector2(float(j) / 10.0, t), tint.darkened(0.20 * t))
		if last >= 0:
			for j in 10:
				var n := (j + 1) % 10
				out.quad(last + j, last + n, start + n, start + j)
		last = start

func _contact(out: SCULPT.Surface, centre: Vector2, radius: Vector2) -> void:
	var last := -1
	for row in 5:
		var t := maxf(0.001, float(row) / 4.0)
		var start := out.count
		for j in 20:
			var a := TAU * float(j) / 20.0
			var d := Vector2(cos(a), sin(a)) * t
			var p := centre + d * radius
			out.vertex(Vector3(p.x, _ground(p) + 0.008, p.y), d * 0.5 + Vector2(0.5, 0.5))
		if last >= 0:
			for j in 20:
				var n := (j + 1) % 20
				out.quad(last + j, start + j, start + n, last + n)
		last = start
