extends Node3D
## An open hazel working shelter. All fixed joinery is batched by finish.
const FORM := preload("res://features/hollow/art/forms.gd")
const WOOD := preload("res://features/hollow/workshop/wood.gdshader")
const SIGHT := preload("res://features/hollow/workshop/loom_sight.gdshader")
const POST := Color("895535")
const CUT := Color("c48c52")
const EDGE := Color("694129")
const CORD := Color("d6a25a")
const ROOF := [Color("768044"), Color("899052"), Color("6e8049"), Color("969350")]
const FRAME_SCALE := 0.70
const FRAME_CENTRE := Vector3(0, 0, 0.17)

static func frame_point(x: float, y: float, z: float) -> Vector3:
	return FRAME_CENTRE + Vector3(x * FRAME_SCALE, y, z * FRAME_SCALE)

var _wood := FORM.new()
var _uprights := FORM.new()
var _sight := ShaderMaterial.new()
var _leaves := FORM.new()
var _bindings := FORM.new()
var _tray_wood := FORM.new()
var _step_tray: Node3D
var _slide_links: Node3D

func build() -> void:
	# Crooked posts sit on pieces of bark; the longer forks carry the ridge.
	for x: float in [-0.90, 0.90]:
		for z: float in [-0.54, 0.54]:
			var foot := Vector3(x, 0.04, z)
			var head := Vector3(x * 0.98, 1.36, z * 0.96)
			_uprights.oval(foot - Vector3.UP * 0.018, Vector3(0.102, 0.043, 0.094), EDGE)
			_uprights.path(foot, foot.lerp(head, 0.52) + Vector3(0.027 * signf(x), 0, 0.016),
				head, 0.048, 0.037, POST, 10, 9, 0.05)
			_wrap(head - Vector3.UP * 0.068, 0.052, 3)
			var brace := Vector3(x - signf(x) * 0.28, 1.31, z * 0.97)
			_uprights.path(head - Vector3.UP * 0.32, head.lerp(brace, 0.5), brace,
				0.028, 0.022, CUT, 6, 7)
		for z: float in [-0.54, 0.54]:
			_wood.path(Vector3(x, 1.33, z), Vector3(x * 0.98, 1.54, z * 0.43),
				Vector3(x * 0.98, 1.70, 0), 0.033, 0.029, POST, 9, 8)
	for z: float in [-0.53, 0.53]:
		_wood.path(Vector3(-1.02, 1.33, z), Vector3(0, 1.37, z * 0.99),
			Vector3(1.02, 1.33, z), 0.035, 0.029, POST, 12, 8)
		_cut_end(Vector3(-1.0205, 1.33, z), -1.0, 0.035, 0.035, CUT)
		_cut_end(Vector3(1.0205, 1.33, z), 1.0, 0.029, 0.029, CUT)
	_wood.path(Vector3(-1.08, 1.70, 0), Vector3(0, 1.73, -0.013),
		Vector3(1.08, 1.70, 0), 0.035, 0.031, CUT, 12, 9)
	_cut_end(Vector3(-1.0805, 1.70, 0), -1.0, 0.035, 0.035, CUT)
	_cut_end(Vector3(1.0805, 1.70, 0), 1.0, 0.031, 0.031, CUT)
	_roof()
	_table()
	_rack()
	_tools()
	_steps()
	var wood_mat := ShaderMaterial.new()
	wood_mat.shader = WOOD
	_sight.shader = SIGHT
	_sight.set_shader_parameter(&"sight_enabled", false)
	var upright := _uprights.finish(self, "HazelUprights", _sight, false)
	# Keep the full posts in the shadow pass while the view opens locally.
	var shadow := MeshInstance3D.new()
	shadow.name = "UprightShadows"
	shadow.mesh = upright.mesh
	shadow.material_override = wood_mat
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	add_child(shadow)
	_wood.finish(self, "SplitHazel", _sight)
	_leaves.finish(self, "OverlappingLeafRoof", _sight)
	_bindings.finish(self, "CordAndShavings", _sight)
	_tray_wood.finish(_step_tray, "TwoTreads", wood_mat)
	var links := FORM.new()
	for x: float in [-0.250, 0.250]:
		links.path(Vector3(x, 0.043, -0.35), Vector3(x, 0.043, -0.13), Vector3(x, 0.043, 0.08),
			0.015, 0.015, CUT, 6, 8)
	links.finish(_slide_links, "SlidingGuides", wood_mat)
	step_slide(0.0)

## Supply the live walking lens only. The weaving camera sees the intact frame.
func sight(eye: Vector3, feet: Vector3, enabled: bool) -> void:
	pass_view(_sight, eye, feet, enabled)

static func pass_view(surface: ShaderMaterial, eye: Vector3, feet: Vector3, enabled: bool) -> void:
	surface.set_shader_parameter(&"sight_enabled", enabled)
	if enabled:
		surface.set_shader_parameter(&"eye_world", eye)
		surface.set_shader_parameter(&"feet_world", feet)

## Project the whole upright silhouette, from soles to bun. Using horizontal
## depth keeps the top of the head clear even when the lens looks down.
static func sight_coverage(eye: Vector3, feet: Vector3, point: Vector3) -> float:
	var ray := Vector2(feet.x - eye.x, feet.z - eye.z)
	var position := Vector2(point.x - eye.x, point.z - eye.z)
	var length2 := ray.length_squared()
	if length2 <= 0.001:
		return 0.0
	var t := position.dot(ray) / length2
	if t <= 0.0 or t >= 1.0:
		return 0.0
	var offset := point.y - lerpf(eye.y, feet.y, t)
	# Carry the opening down to the real foot of the pole, even where
	# perspective projects its bark support below the player's soles.
	var dy := maxf(0.0, offset - 1.08 * t)
	var edge := Vector2((position - ray * t).length(), dy).length() / (0.36 * t + 0.015)
	return 1.0 - smoothstep(0.82, 1.19, edge)

func _wrap(at: Vector3, radius: float, turns: int) -> void:
	var pts := PackedVector3Array()
	var radii := PackedFloat32Array()
	for i in turns * 12 + 1:
		var t := float(i) / (turns * 12)
		var a := t * TAU * turns
		pts.append(at + Vector3(radius * cos(a), (t - 0.5) * turns * 0.016, radius * sin(a)))
		radii.append(0.009)
	_uprights.twig(pts, radii, CORD, 6, 0.04, 0.10)

func _roof() -> void:
	# Each folded leaf overlaps the next row. The tips project past the eave.
	for side: float in [-1.0, 1.0]:
		for row in 4:
			for column in 10:
				var x := -1.02 + (column + 0.5 + (0.23 if row % 2 else -0.04)) * 0.205
				var z0 := side * (row * 0.158 - 0.025)
				var base := Vector3(x, 1.718 - 0.32 * absf(z0) / 0.75 + (3 - row) * 0.006, z0)
				_leaf(base, side, row, column)

func _leaf(base: Vector3, side: float, row: int, column: int) -> void:
	var first: int = _leaves.vertices.size()
	var tone: Color = ROOF[(column * 3 + row * 7 + (1 if side < 0 else 0)) % ROOF.size()]
	var rib := PackedVector3Array()
	var widths := PackedFloat32Array()
	for i in 11:
		var t := float(i) / 10.0
		var width := 0.123 * pow(maxf(0.001, sin(PI * t)), 0.65) * (1.12 - 0.20 * t)
		var middle := base + Vector3(0.012 * sin(PI * t + column), -0.145 * t, side * 0.33 * t)
		var normal := Vector3(0, 1, side * 0.47).normalized()
		rib.append(middle + normal * 0.007)
		widths.append(0.0038 * (1.0 - 0.78 * t))
		for j in 5:
			var v: float = [-1.0, -0.52, 0.0, 0.52, 1.0][j]
			var p := middle + Vector3.RIGHT * width * v - Vector3.UP * (0.016 * absf(v))
			var n := (normal + Vector3.RIGHT * v * 0.19).normalized()
			_leaves.put(p, n, tone.darkened(0.17 * absf(v)).srgb_to_linear(), Vector2((v + 1.0) * 0.5, t))
			if i and j:
				var d: int = first + i * 5 + j
				for index: int in [d - 6, d - 1, d - 5, d - 5, d - 1, d]:
					_leaves.triangles.append(index)
	_bindings.twig(rib, widths, Color("a4a15a"), 5)

func _table() -> void:
	for x: float in [-0.63, 0.63]:
		var front := Vector3(x, 0.05, 0.28)
		var back := Vector3(x, 0.05, -0.30)
		_wood.path(front, front.lerp(Vector3(x, 0.46, 0.03), 0.55), Vector3(x, 0.46, 0.03),
			0.038, 0.031, POST, 7, 8)
		_wood.path(back, back.lerp(Vector3(x, 0.46, -0.03), 0.55), Vector3(x, 0.46, -0.03),
			0.038, 0.031, POST, 7, 8)
		_wood.path(front.lerp(Vector3(x, 0.46, 0.03), 0.44), Vector3(x, 0.24, 0),
			back.lerp(Vector3(x, 0.46, -0.03), 0.44), 0.024, 0.021, CUT, 6, 7)
	_wood.path(Vector3(-0.63, 0.23, 0), Vector3(0, 0.25, 0.01), Vector3(0.63, 0.23, 0),
		0.028, 0.024, POST, 9, 8)
	for i in 5:
		var z := -0.31 + i * 0.145
		var hue: Color = CUT.lerp(POST, 0.16 + 0.11 * (i % 3))
		_plank(z, i, hue)
		for x: float in [-0.63, 0.63]:
			_wood.oval(Vector3(x, 0.543, z), Vector3(0.014, 0.009, 0.014), EDGE, Basis.IDENTITY, 8, 5)
	# The rectangular frame holds the warp just above the split planks.
	for x: float in [-0.315, 0.315]:
		_wood.path(frame_point(x, 0.562, -0.31), frame_point(x * 1.02, 0.568, 0), frame_point(x, 0.562, 0.31),
			0.015, 0.015, EDGE, 8, 8)
	for z: float in [-0.296, 0.296]:
		_wood.path(frame_point(-0.33, 0.564, z), frame_point(0, 0.572, z), frame_point(0.33, 0.564, z),
			0.015, 0.015, CUT, 8, 8)

func _cut_end(at: Vector3, side: float, rz: float, ry: float, tone: Color) -> void:
	# End-grain UVs occupy a separate range from the lengthwise wood fibres.
	var first: int = _wood.vertices.size()
	var n := Vector3.RIGHT * side
	var ink := tone.srgb_to_linear()
	_wood.put(at, n, ink, Vector2(0.5, -1.5))
	for i in 17:
		var a := TAU * i / 16.0
		var c := cos(a)
		var s := sin(a)
		_wood.put(at + Vector3(0, s * ry, c * rz), n, ink,
			Vector2(0.5 + 0.5 * c, -1.5 - 0.5 * s))
		if i:
			for index: int in [first, first + i, first + i + 1]:
				_wood.triangles.append(index)

func _steps() -> void:
	# Nested guides carry the tray out from under the tabletop. The tray has no
	# physics body. The player follows its two treads only during the lesson.
	_step_tray = Node3D.new()
	_slide_links = Node3D.new()
	_step_tray.name = "SlidingStepTray"
	_slide_links.name = "StepGuides"
	add_child(_step_tray)
	add_child(_slide_links)
	for x: float in [-0.276, 0.276]:
		_wood.path(Vector3(x, 0.043, -0.35), Vector3(x, 0.043, -0.13), Vector3(x, 0.043, 0.08),
			0.017, 0.017, POST, 6, 8)
	for x: float in [-0.205, 0.205]:
		_tray_wood.path(Vector3(x, 0.025, 0.38), Vector3(x, 0.025, 0.59), Vector3(x, 0.025, 0.80),
			0.019, 0.019, POST, 6, 8)
		_tray_wood.path(Vector3(x, 0.035, 0.78), Vector3(x, 0.11, 0.60), Vector3(x, 0.19, 0.40),
			0.016, 0.016, CUT, 7, 8)
		for tread: Vector2 in [Vector2(0.48, 0.22), Vector2(0.69, 0.11)]:
			_tray_wood.path(Vector3(x, 0.028, tread.x), Vector3(x, tread.y * 0.56, tread.x),
				Vector3(x, tread.y - 0.020, tread.x), 0.017, 0.014, POST, 5, 8)
	for tread: Vector2 in [Vector2(0.48, 0.22), Vector2(0.69, 0.11)]:
		for plank in 2:
			_step_tread(Vector3(0, tread.y, tread.x + (plank - 0.5) * 0.104), 0.050,
				CUT if plank == 0 else Color("b9824b"))
		for x: float in [-0.205, 0.205]:
			_tray_wood.oval(Vector3(x, tread.y - 0.003, tread.x), Vector3(0.010, 0.005, 0.010),
				EDGE, Basis.IDENTITY, 8, 5)

func _step_tread(at: Vector3, depth: float, tone: Color) -> void:
	const WIDTH := 0.25
	var d := depth
	var e := [Vector2(-WIDTH+0.01,-d), Vector2(WIDTH-0.01,-d), Vector2(WIDTH,-d+0.01),
		Vector2(WIDTH,d-0.01), Vector2(WIDTH-0.01,d), Vector2(-WIDTH+0.01,d),
		Vector2(-WIDTH,d-0.01), Vector2(-WIDTH,-d+0.01)]
	var ink := tone.srgb_to_linear()
	for ring in 3:
		var inset := 0.94 if ring == 2 else 1.0
		var height: float = [-0.027, -0.006, 0.0][ring]
		for k in 9:
			var v: Vector2 = e[k % 8]
			var n := Vector3(v.x / WIDTH, 0.7 if ring == 2 else 0.0, v.y / d).normalized()
			_tray_wood.put(at + Vector3(v.x * inset, height, v.y * inset), n, ink,
				Vector2(float(k) / 8.0, v.x + WIDTH))
		if ring:
			_tray_wood.connect_strip(_tray_wood.vertices.size() - 18, 8, true)
	var first: int = _tray_wood.vertices.size()
	_tray_wood.put(at, Vector3.UP, ink, Vector2(0.5, WIDTH))
	for k in 9:
		var v: Vector2 = e[k % 8] * 0.94
		_tray_wood.put(at + Vector3(v.x, 0, v.y), Vector3.UP, ink, Vector2(0.5 + v.y / (2.0 * d), v.x + WIDTH))
		if k:
			for index: int in [first, first + k, first + k + 1]:
				_tray_wood.triangles.append(index)

func step_slide(amount: float) -> void:
	if _step_tray == null or _slide_links == null:
		return
	var fraction := clampf(amount, 0.0, 1.0)
	_step_tray.position.z = -0.72 * (1.0 - fraction)
	_slide_links.position.z = 0.36 * fraction

func _plank(z: float, number: int, tone: Color) -> void:
	# Split boards have a broad face, softened corners and a narrow saw kerf.
	# Their tops stay at the same height as the pegs and the work frame.
	const W := 0.070
	const H := 0.047
	const B := 0.010
	var edge := [Vector2(-W+B,H), Vector2(W-B,H), Vector2(W,H-B), Vector2(W,-H+B),
		Vector2(W-B,-H), Vector2(-W+B,-H), Vector2(-W,-H+B), Vector2(-W,H-B)]
	var normals := [Vector3(0,1,-0.16), Vector3(0,1,0.16), Vector3(0,0.45,0.9),
		Vector3(0,-0.45,0.9), Vector3(0,-1,0.16), Vector3(0,-1,-0.16),
		Vector3(0,-0.45,-0.9), Vector3(0,0.45,-0.9)]
	var u := [0.0, 0.30, 0.34, 0.49, 0.53, 0.83, 0.87, 0.98, 1.0]
	var ink := tone.srgb_to_linear()
	for row in 21:
		var t := float(row) / 20.0
		var x := lerpf(-0.78, 0.78, t)
		var bevel := lerpf(0.91, 1.0, smoothstep(0.0, 0.025, minf(x + 0.78, 0.78 - x)))
		var centre := Vector3(x, 0.494 + 0.0015 * sin(PI * t), z + 0.002 * sin(PI * t) * sin(number * 2.1))
		for k in 9:
			var e: Vector2 = edge[k % 8]
			var n: Vector3 = normals[k % 8]
			var tint := ink.darkened(0.10 * maxf(0.0, -n.y))
			_wood.put(centre + Vector3(0, e.y * bevel, e.x * bevel), n.normalized(), tint,
				Vector2(u[k], x + 0.78))
		if row:
			_wood.connect_strip(_wood.vertices.size() - 18, 8, true)
	for side: float in [-1.0, 1.0]:
		var at := Vector3(side * 0.7805, 0.494, z)
		var n := Vector3.RIGHT * side
		var first: int = _wood.vertices.size()
		var end_ink := tone.lightened(0.12).srgb_to_linear()
		_wood.put(at, n, end_ink, Vector2(0.5, -1.5))
		for k in 9:
			var e: Vector2 = edge[k % 8]
			_wood.put(at + Vector3(0, e.y * 0.91, e.x * 0.91), n, end_ink,
				Vector2(0.5 + e.x / (2.0 * W), -1.5 - e.y / (2.0 * H)))
			if k:
				for index: int in [first, first + k, first + k + 1]:
					_wood.triangles.append(index)

func _rack() -> void:
	for x: float in [-0.72, 0.72]:
		_wood.path(Vector3(x, 0.43, -0.54), Vector3(x * 0.97, 0.92, -0.55),
			Vector3(x, 1.26, -0.54), 0.024, 0.022, POST, 8, 7)
	for y: float in [0.78, 1.23]:
		_wood.path(Vector3(-0.77, y, -0.54), Vector3(0, y + 0.015, -0.56),
			Vector3(0.77, y, -0.54), 0.022, 0.020, CUT, 12, 8)
	for x: float in [-0.39, 0.39]:
		for s: float in [-1.0, 1.0]:
			_wood.path(Vector3(x + s * 0.17, 0.82, -0.53), Vector3(x + s * 0.17, 1.02, -0.52),
				Vector3(x + s * 0.17, 1.21, -0.53), 0.013, 0.013, POST, 6, 6)
		for y: float in [0.82, 1.21]:
			_wood.path(Vector3(x - 0.17, y, -0.53), Vector3(x, y, -0.53), Vector3(x + 0.17, y, -0.53),
				0.014, 0.014, CUT, 7, 6)

func _tools() -> void:
	# Spindles carry three dyed wraps. Shavings curl beneath the trestle.
	for i in 3:
		var p := Vector3(-0.66 + i * 0.015, 0.555, -0.19 + i * 0.17)
		var tint: Color = [Color("b75b65"), Color("718d62"), CORD][i]
		_bindings.twig(PackedVector3Array([p, p + Vector3.RIGHT * 0.13]),
			PackedFloat32Array([0.019, 0.019]), EDGE, 8)
		for j in 5:
			var q := p + Vector3.RIGHT * (0.026 + j * 0.019)
			_bindings.oval(q, Vector3(0.013, 0.027, 0.027), tint, Basis.IDENTITY, 9, 5)
	for i in 5:
		var pts := PackedVector3Array()
		var radii := PackedFloat32Array()
		for j in 23:
			var t := float(j) / 22.0
			var a := t * TAU * 1.4
			pts.append(Vector3(0.15 + i * 0.12 + 0.055 * cos(a) * t,
				0.025 + 0.022 * sin(a) * t, -0.25 + 0.08 * t + 0.015 * i))
			radii.append(0.008 * (0.4 + t * 0.6))
		_bindings.twig(pts, radii, CUT, 5)
