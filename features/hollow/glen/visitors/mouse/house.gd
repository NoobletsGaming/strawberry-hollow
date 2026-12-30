extends Node3D
## A small field-mouse shelter. All geometry and anchors are house-local, with
## the doorway facing +Z. The route owns building, carrying and guest state.

const SCULPT := preload("res://features/hollow/glen/land/sculpt.gd")
const BARK := preload("res://features/hollow/glen/land/bark.gdshader")
const LEAF := preload("res://features/hollow/glen/land/bank_leaf.gdshader")
const MOSS := preload("res://features/hollow/glen/land/moss.gdshader")
const BOOK := preload("res://features/hollow/glen/seed_book.gd")
const PIGMENT_LIGHT := [Color("ffb09c"), Color("ffda76"), Color("d2b1ff"), Color("fff0c7"),
	Color("f7add1"), Color("b4ebbf"), Color("a8d8ff"), Color("c598c8")]

enum Roof { LEAF, BELL, MOSS }

const ROOF_PIVOT := Vector3(0.0, 0.51, -0.56)
const ENTRY := Vector3(0.0, 0.056, 0.64)
const FLOWER := Vector3(-0.56, 0.072, 0.61)
const WINDOW := Vector3(0.48, 0.38, -0.075)
const ACCENTS := [Color("b99161"), Color("a69a70"), Color("a18c91"), Color("819c78"), Color("b58b76")]

# The same mesh resources serve every copy. Materials and poses stay local.
static var _cache: Dictionary = {}

var _built := false
var _roof_kind: int = Roof.LEAF
var _line := ""
var _window := true
var _bedding := 0.5
var _progress := 0.0
var _peel := 0.0
var _foundation: Node3D
var _frame: Node3D
var _bed: Node3D
var _open_window: Node3D
var _closed_window: Node3D
var _roof: Node3D
var _variants: Array[Node3D] = []
var _wood: ShaderMaterial
var _leaf: ShaderMaterial
var _moss: ShaderMaterial
var _natural: StandardMaterial3D
var _accent: StandardMaterial3D
var _quilt: StandardMaterial3D
var _lamp: StandardMaterial3D
var _petal: StandardMaterial3D


static func accent_for(line: String) -> Color:
	if BOOK.valid(line):
		var look: Dictionary = BOOK.looks(line, 0, false)
		return PIGMENT_LIGHT[int(look.color)]
	if line.is_empty():
		return ACCENTS[0]
	return ACCENTS[posmod(line.hash(), ACCENTS.size())]


func setup() -> void:
	if _built:
		return
	if _cache.is_empty():
		_make_cache()
	_wood = ShaderMaterial.new()
	_wood.shader = BARK
	_leaf = ShaderMaterial.new()
	_leaf.shader = LEAF
	_moss = ShaderMaterial.new()
	_moss.shader = MOSS
	_moss.set_shader_parameter("cushions", true)
	_natural = StandardMaterial3D.new()
	_natural.vertex_color_use_as_albedo = true
	_natural.roughness = 0.79
	_natural.cull_mode = BaseMaterial3D.CULL_DISABLED
	_accent = StandardMaterial3D.new()
	_accent.vertex_color_use_as_albedo = true
	_accent.roughness = 0.65
	_accent.cull_mode = BaseMaterial3D.CULL_DISABLED
	_quilt = StandardMaterial3D.new()
	_quilt.vertex_color_use_as_albedo = true
	_quilt.roughness = 0.88
	_quilt.cull_mode = BaseMaterial3D.CULL_DISABLED
	_petal = StandardMaterial3D.new()
	_petal.vertex_color_use_as_albedo = true
	_petal.roughness = 0.54
	_petal.metallic_specular = 0.30
	_petal.rim_enabled = true
	_petal.rim = 0.16
	_petal.cull_mode = BaseMaterial3D.CULL_DISABLED
	_lamp = StandardMaterial3D.new()
	_lamp.vertex_color_use_as_albedo = true
	_lamp.cull_mode = BaseMaterial3D.CULL_DISABLED
	_lamp.roughness = 0.55
	_lamp.emission_enabled = true
	_lamp.emission = Color("ffbb62")
	_lamp.emission_energy_multiplier = 0.20
	_foundation = _group(self, "Foundation")
	_place(_foundation, "base_wood", _wood)
	_place(_foundation, "base_moss", _moss)
	_place(_foundation, "base_natural", _natural)
	_place(_foundation, "base_leaf", _leaf)
	_frame = _group(self, "Frame")
	_place(_frame, "frame_wood", _wood)
	_place(_frame, "frame_leaf", _leaf)
	_place(_frame, "frame_trim", _accent)
	_place(_frame, "frame_lamp", _lamp)
	_open_window = _group(_frame, "OpenWindow")
	_place(_open_window, "window_wood", _wood)
	_closed_window = _group(_frame, "ClosedWindow")
	_place(_closed_window, "window_leaf", _leaf)
	_bed = _group(_frame, "Bed")
	_bed.position.y = 0.056
	_place(_bed, "bed_moss", _moss)
	_place(_bed, "bed_leaf", _leaf)
	_place(_bed, "bed_quilt", _quilt)
	_roof = _group(self, "RoofHinge")
	var shell := _group(_roof, "Shell")
	shell.position = -ROOF_PIVOT
	_place(shell, "roof_wood", _wood)
	_place(shell, "front_wood", _wood)
	_place(shell, "front_dye", _quilt)
	_place(shell, "roof_dye", _petal)
	for key: String in ["roof_leaf", "roof_bell", "roof_moss"]:
		var variant := _group(shell, key.capitalize())
		_variants.append(variant)
		if key == "roof_leaf":
			_place(variant, key, _leaf)
		elif key == "roof_bell":
			_place(variant, key, _petal)
		else:
			_place(variant, key, _moss)
	_place(shell, "roof_trim", _accent)
	_built = true
	_apply()
	_apply_appearance()


func configure(roof: int, line: String, window: bool, bedding: float) -> void:
	var kind := clampi(roof, Roof.LEAF, Roof.MOSS)
	var fill := clampf(bedding, 0.0, 1.0)
	if _roof_kind == kind and _line == line and _window == window and is_equal_approx(_bedding, fill):
		return
	_roof_kind = kind
	_line = line
	_window = window
	_bedding = fill
	if _built:
		_apply()
		_apply_appearance()


func set_build(progress: float) -> void:
	## 0..1 lays the base, 1..2 raises the frame and bed, 2..3 adds the roof.
	var p := clampf(progress, 0.0, 3.0)
	if is_equal_approx(_progress, p):
		return
	_progress = p
	if _built:
		_apply()


func peel(amount: float) -> void:
	## Lift the completed roof around its rear hinge for an unobstructed view.
	var p := clampf(amount, 0.0, 1.0)
	if is_equal_approx(_peel, p):
		return
	_peel = p
	if _built:
		_apply()


func anchor(kind: String) -> Transform3D:
	match kind:
		"entry":
			return Transform3D(Basis.IDENTITY, ENTRY)
		"rest":
			var bed_height := 0.056 + 0.064 * (0.75 + 0.50 * _bedding)
			return Transform3D(Basis.IDENTITY, Vector3(0.0, bed_height, -0.22))
		"flower":
			return Transform3D(Basis.IDENTITY, FLOWER)
		"window":
			return Transform3D(Basis(Vector3.UP, PI * 0.5), WINDOW)
	return Transform3D.IDENTITY


func _apply() -> void:
	var base := smoothstep(0.0, 1.0, _progress)
	var frame := smoothstep(1.0, 2.0, _progress)
	var roof := smoothstep(2.0, 3.0, _progress)
	_foundation.visible = base > 0.001
	_foundation.scale = Vector3(1.0, maxf(base, 0.001), 1.0)
	_frame.visible = frame > 0.001
	_frame.scale = Vector3(1.0, maxf(frame, 0.001), 1.0)
	_bed.scale = Vector3(1.0, 0.75 + 0.50 * _bedding, 1.0)
	_open_window.visible = _window
	_closed_window.visible = not _window
	_roof.visible = roof > 0.001
	_roof.position = ROOF_PIVOT + Vector3.UP * (1.0 - roof) * 0.065
	_roof.rotation = Vector3(-_peel * roof * 1.06, 0.0, 0.0)
	_roof.scale = Vector3(1.0, maxf(roof, 0.001), 1.0)
	for i in range(_variants.size()):
		_variants[i].visible = i == _roof_kind


func _apply_appearance() -> void:
	var hue := accent_for(_line)
	_accent.albedo_color = hue.lerp(Color.WHITE, 0.26)
	_quilt.albedo_color = hue
	_petal.albedo_color = hue


func _group(parent: Node3D, label: String) -> Node3D:
	var node := Node3D.new()
	node.name = label
	parent.add_child(node)
	return node


func _place(parent: Node3D, key: String, material: Material) -> void:
	var mesh := MeshInstance3D.new()
	mesh.name = key
	mesh.mesh = _cache[key]
	mesh.material_override = material
	parent.add_child(mesh)


func _finish(surface: SCULPT.Surface, key: String) -> void:
	# The material is overridden on each instance, so the mesh can be shared.
	var placeholder := StandardMaterial3D.new()
	_cache[key] = surface.finish(placeholder)


func _tone(hex: String) -> Color:
	return Color(hex).srgb_to_linear()


func _twig(builder: SCULPT, out: SCULPT.Surface, points: Array, sizes: Array) -> void:
	builder.tube(out, points, sizes, _tone("8b5835"), 7, 3, 0.06, 1.0)


func _ring(builder: SCULPT, out: SCULPT.Surface, center: Vector3, axis: Vector3, radius: float, width: float, tint: Color) -> void:
	var x := axis.cross(Vector3.UP).normalized()
	if x.length_squared() < 0.1:
		x = axis.cross(Vector3.RIGHT).normalized()
	var y := axis.cross(x).normalized()
	var pts: Array = []
	var sizes: Array = []
	for i in range(13):
		var a := TAU * float(i) / 12.0
		pts.append(center + (x * cos(a) + y * sin(a)) * radius)
		sizes.append(width)
	builder.tube(out, pts, sizes, tint, 5, 1)


func _blob(out: SCULPT.Surface, center: Vector3, radii: Vector3, tint: Color, basis := Basis.IDENTITY) -> void:
	const ROWS := 8
	const SIDES := 14
	var start := out.count
	for i in range(ROWS + 1):
		var p := 0.002 + (PI - 0.004) * float(i) / ROWS
		for j in range(SIDES):
			var a := TAU * float(j) / SIDES
			var q := Vector3(sin(p) * cos(a) * radii.x, cos(p) * radii.y, sin(p) * sin(a) * radii.z)
			out.vertex(center + basis * q, Vector2(float(j) / SIDES, float(i) / ROWS), tint)
	for i in range(ROWS):
		for j in range(SIDES):
			var a := start + i * SIDES + j
			var b := start + i * SIDES + (j + 1) % SIDES
			out.quad(a, a + SIDES, b + SIDES, b)


func _tile(out: SCULPT.Surface, root: Vector3, tip: Vector3, across: Vector3, lift: Vector3, tint: Color) -> void:
	# A cupped blade with a raised midrib, rolled edge and darker underside.
	const ROWS := 9
	const COLS := 6
	var first := out.count
	var face_up := (tip - root).cross(across).dot(lift) > 0.0
	var down := lift.normalized() * 0.007
	for side in range(2):
		for i in range(ROWS + 1):
			var t := float(i) / ROWS
			var bow := maxf(sin(PI * t), 0.0001)
			var width := pow(bow, 0.58) * lerpf(0.84, 1.08, t)
			for j in range(COLS + 1):
				var v := lerpf(-1.0, 1.0, float(j) / COLS)
				var p := root.lerp(tip, t) + across * v * width + lift * bow * (1.0 - 0.72 * v * v)
				if side == 1:
					p -= down
				var c := tint.darkened(0.23 if side == 1 else 0.10 * absf(v))
				out.vertex(p, Vector2(v, t), c)
	var stride := (ROWS + 1) * (COLS + 1)
	for side in range(2):
		for i in range(ROWS):
			for j in range(COLS):
				var a := first + side * stride + i * (COLS + 1) + j
				var b := a + 1
				var c := a + COLS + 1
				if face_up == (side == 0):
					out.quad(a, b, c + 1, c)
				else:
					out.quad(a, c, c + 1, b)
	for i in range(ROWS):
		for j: int in [0, COLS]:
			var a := first + i * (COLS + 1) + j
			var b := a + COLS + 1
			out.quad(a, b, b + stride, a + stride)


func _cup(out: SCULPT.Surface, center: Vector3, size: float, tint: Color) -> void:
	# An open acorn cup with a thick lip and a visible inner bowl.
	var rings := [Vector2(0.20, 0.0), Vector2(0.72, 0.20), Vector2(0.98, 0.74),
		Vector2(1.0, 0.88), Vector2(0.86, 0.87), Vector2(0.62, 0.39), Vector2(0.08, 0.28)]
	const SIDES := 16
	var base := out.count
	for r in range(rings.size()):
		var ring: Vector2 = rings[r]
		for j in range(SIDES):
			var a := TAU * float(j) / SIDES
			var wobble := 1.0 + 0.045 * cos(8.0 * a + r * 0.35)
			var p := center + Vector3(cos(a) * ring.x * size * wobble, ring.y * size, sin(a) * ring.x * size * wobble)
			out.vertex(p, Vector2(float(j) / SIDES, float(r) / rings.size()), tint.darkened(0.12 if r > 3 else 0.0))
	for r in range(rings.size() - 1):
		for j in range(SIDES):
			var a := base + r * SIDES + j
			var b := base + r * SIDES + (j + 1) % SIDES
			out.quad(a, a + SIDES, b + SIDES, b)


func _make_cache() -> void:
	var sculpt := SCULPT.new()
	var wood := SCULPT.Surface.new()
	var moss := SCULPT.Surface.new()
	var natural := SCULPT.Surface.new()
	var leaf := SCULPT.Surface.new()
	var trim := SCULPT.Surface.new()
	# Ground rails and woven floor leave the central approach open.
	for s: float in [-1.0, 1.0]:
		_twig(sculpt, wood, [Vector3(s * 0.49, 0.025, -0.57), Vector3(s * 0.50, 0.055, -0.04), Vector3(s * 0.48, 0.028, 0.57)], [0.034, 0.028, 0.032])
		for z: float in [-0.48, 0.48]:
			_blob(moss, Vector3(s * 0.46, 0.025, z), Vector3(0.14, 0.063, 0.14), _tone("688b3d"))
	for i in range(8):
		var z := lerpf(-0.53, 0.53, float(i) / 7.0)
		_twig(sculpt, wood, [Vector3(-0.49, 0.045, z), Vector3(0.01, 0.049 + 0.005 * sin(i * 2.0), z + 0.018), Vector3(0.49, 0.045, z)], [0.017, 0.015, 0.017])
	_cup(natural, Vector3(-0.56, 0.007, 0.60), 0.072, _tone("a16b3b"))
	for i in range(9):
		var a := float(i) * 2.4
		var p := Vector3(-0.56 + 0.085 * cos(a), 0.018, 0.60 + 0.065 * sin(a))
		_blob(natural, p, Vector3(0.009, 0.006, 0.014), _tone("c89a53"))
	_ring(sculpt, natural, Vector3(-0.56, 0.071, 0.60), Vector3.UP, 0.067, 0.007, _tone("c68d4e"))
	for s: float in [-1.0, 1.0]:
		_blob(natural, Vector3(s * 0.46, 0.068, -0.50), Vector3(0.065, 0.070, 0.061), _tone("a66b35"))
		_cup(natural, Vector3(s * 0.46, 0.091, -0.50), 0.070, _tone("785130"))
	# Cover the entire rail lattice with a fitted lining before overlapping
	# the broad blades. The tapered tips alone leave gaps at the threshold.
	var start := leaf.count
	for row in 19:
		var v := float(row)/18.0
		for col in 13:
			var u := float(col)/12.0
			var wave := sin(PI*u*6.0)*sin(PI*v*9.0)
			var at := Vector3(lerpf(-.477,.477,u),.064+.0009*wave,lerpf(-.518,.521,v))
			leaf.vertex(at,Vector2(u*2.0-1.0,v),_tone("789347").darkened(.033*(1.0+wave)))
	for row in 18:
		for col in 12:
			var k := start+row*13+col
			leaf.quad(k,k+1,k+14,k+13)
	for i in range(4):
		var x := lerpf(-0.34, 0.34, float(i) / 3.0)
		_tile(leaf, Vector3(x, 0.066, -0.52), Vector3(x + 0.019, 0.066, 0.508), Vector3(0.147, 0.0, 0.0), Vector3.UP * 0.009, _tone("749447"))
	_finish(wood, "base_wood")
	_finish(moss, "base_moss")
	_finish(natural, "base_natural")
	# The floor leaves share the same material as the frame's leaf cladding.
	_finish(leaf, "base_leaf")
	_make_frame(sculpt)
	_make_bed(sculpt)
	_make_roofs(sculpt)


func _make_frame(sculpt: SCULPT) -> void:
	var wood := SCULPT.Surface.new()
	var leaf := SCULPT.Surface.new()
	var ties := SCULPT.Surface.new()
	# Continuous inner lining keeps the leaf cladding sheltered between tiles.
	_woven_panel(leaf, Vector3(-0.448, 0.09, -0.49), Vector3(0, 0, 0.98), Vector3(0, 0.447, 0), Vector3.RIGHT, _tone("688144"))
	_woven_panel(leaf, Vector3(-0.46, 0.09, -0.465), Vector3(0.92, 0, 0), Vector3(0, 0.444, 0), Vector3.BACK, _tone("698047"))
	_woven_panel(leaf, Vector3(0.448, 0.09, -0.49), Vector3(0, 0, 0.98), Vector3(0, 0.15, 0), Vector3.LEFT, _tone("698447"))
	# Close the rear gable with a curved leaf stitched behind the rear arch.
	var first := leaf.count
	for i in 21:
		var u := i/20.0
		var x := lerpf(-.419,.419,u)
		var height := .745-.53*absf(x)+.02*sin(PI*u)
		leaf.vertex(Vector3(x,.492,-.469),Vector2(2*u-1.0,.53),_tone("657f40"))
		leaf.vertex(Vector3(x,height,-.474),Vector2(2*u-1.0,1),_tone("8da350"))
		if i > 0:
			var k := first+(i-1)*2
			leaf.quad(k,k+1,k+3,k+2)
	for side: float in [-1.0,1.0]:
		for j in 8:
			var x := (.023+.046*j)*side
			var h := .711-absf(x)*.52
			sculpt.tube(ties,[Vector3(x,h,-.461),Vector3(x+side*.023,h-.028,-.457)],
				[.004,.003],_tone("efcd89"),5,1)
	# Bent uprights and a clear arched doorway at the front.
	for z: float in [-0.48]:
		_twig(sculpt, wood, [Vector3(-0.48, 0.06, z), Vector3(-0.46, 0.45, z),
			Vector3(-0.29, 0.611, z), Vector3(0.0, 0.75, z), Vector3(0.29, 0.611, z),
			Vector3(0.46, 0.45, z), Vector3(0.48, 0.06, z)], [0.030, 0.027, 0.024, 0.022, 0.024, 0.027, 0.030])
	# The front arch travels with the roof when peeled. These posts remain.
	for side: float in [-1.0, 1.0]:
		_twig(sculpt, wood, [Vector3(side * 0.48, 0.06, 0.44), Vector3(side * 0.47, 0.29, 0.44),
			Vector3(side * 0.46, 0.49, 0.44)], [0.034, 0.030, 0.025])
	for side: float in [-1.0, 1.0]:
		_twig(sculpt, wood, [Vector3(side * 0.48, 0.13, -0.50), Vector3(side * 0.49, 0.15, 0.0),
			Vector3(side * 0.47, 0.13, 0.50)], [0.021, 0.017, 0.020])
		_twig(sculpt, wood, [Vector3(side * 0.46, 0.51, -0.49), Vector3(side * 0.47, 0.513, 0.02),
			Vector3(side * 0.46, 0.51, 0.49)], [0.022, 0.018, 0.022])
		for z: float in [-0.48, 0.48]:
			_twist(sculpt, ties, Vector3(side * 0.47, 0.48, z), Vector3.UP, 0.033, 0.058)
			for j in range(3):
				_ring(sculpt, ties, Vector3(side * 0.47, 0.47 + 0.016 * j, z), Vector3.UP,
					0.031, 0.0042, _tone("d7b774"))
	# The left wall is fully clad. The right leaves a real window opening.
	for i in range(5):
		var z := lerpf(-0.40, 0.40, float(i) / 4.0)
		for row in range(2):
			var y := 0.53 - 0.205 * row
			_clad(leaf, Vector3(-0.46, y, z - 0.015), Vector3(-0.48, y - 0.235, z + 0.012),
				Vector3(0.0, 0.0, 0.145), Vector3(-0.022, 0.0, 0.0), _tone("668b43"))
		_clad(leaf, Vector3(0.46, 0.26, z), Vector3(0.48, 0.09, z + 0.015), Vector3(0.0, 0.0, 0.145),
			Vector3(0.022, 0.0, 0.0), _tone("6c9046"))
		_clad(leaf, Vector3(0.43, 0.546, z), Vector3(0.47, 0.50, z + 0.012), Vector3(0.0, 0.0, 0.145),
			Vector3(0.018, 0.0, 0.0), _tone("75994c"))
	for z: float in [-0.43, 0.32, 0.45]:
		_clad(leaf, Vector3(0.46, 0.51, z), Vector3(0.48, 0.24, z + 0.01), Vector3(0.0, 0.0, 0.10),
			Vector3(0.022, 0.0, 0.0), _tone("688b44"))
	# Rear leaves close the shelter behind the bedding.
	for i in range(4):
		var x := lerpf(-0.36, 0.36, float(i) / 3.0)
		for row in range(2):
			var y := 0.539 - 0.21 * row
			_clad(leaf, Vector3(x, y, -0.48), Vector3(x + 0.015, y - 0.25, -0.50), Vector3(0.15, 0.0, 0.0),
				Vector3(0.0, 0.0, -0.024), _tone("668443"))
	_twig(sculpt, wood, [Vector3(0.47, 0.52, 0.48), Vector3(0.40, 0.51, 0.55), Vector3(0.37, 0.47, 0.56)],
		[0.012, 0.009, 0.007])
	_finish(wood, "frame_wood")
	_finish(leaf, "frame_leaf")
	_finish(ties, "frame_trim")
	var lamp := SCULPT.Surface.new()
	_cup(lamp, Vector3(0.37, 0.395, 0.56), 0.034, _tone("ae7442"))
	_blob(lamp, Vector3(0.37, 0.438, 0.56), Vector3(0.019, 0.034, 0.019), _tone("f6c77b"))
	_blob(lamp, Vector3(0.37, 0.464, 0.56), Vector3(0.024, 0.009, 0.024), _tone("95633c"))
	_finish(lamp, "frame_lamp")
	var window_wood := SCULPT.Surface.new()
	var x := 0.49
	for z: float in [-0.27, 0.12]:
		_twig(sculpt, window_wood, [Vector3(x, 0.245, z), Vector3(x + 0.006, 0.38, z), Vector3(x, 0.51, z)],
			[0.014, 0.013, 0.014])
	for y: float in [0.25, 0.50]:
		_twig(sculpt, window_wood, [Vector3(x, y, -0.28), Vector3(x + 0.007, y + 0.008, -0.075), Vector3(x, y, 0.13)],
			[0.016, 0.013, 0.016])
	_twig(sculpt, window_wood, [Vector3(x, 0.50, -0.28), Vector3(x, 0.511, -0.075), Vector3(x, 0.50, 0.13)],
		[0.013, 0.014, 0.013])
	_finish(window_wood, "window_wood")
	var window_leaf := SCULPT.Surface.new()
	_woven_panel(window_leaf, Vector3(0.472, 0.24, -0.28), Vector3(0, 0, 0.41), Vector3(0, 0.27, 0), Vector3.RIGHT, _tone("65803e"))
	for z: float in [-0.20, -0.065, 0.07]:
		_clad(window_leaf, Vector3(0.47, 0.51, z), Vector3(0.48, 0.24, z + 0.01), Vector3(0.0, 0.0, 0.10),
			Vector3(0.022, 0.0, 0.0), _tone("6d9047"))
	_finish(window_leaf, "window_leaf")


func _make_bed(_sculpt: SCULPT) -> void:
	var moss := SCULPT.Surface.new()
	var leaves := SCULPT.Surface.new()
	var quilt := SCULPT.Surface.new()
	# The quilt is a padded mattress, with a draped, tufted upper face. Moss
	# gathers at its head, leaving the dyed stitching visible from the door.
	_blob(quilt, Vector3(0, 0.018, -0.20), Vector3(0.31, 0.030, 0.27), Color(0.73, 0.73, 0.73))
	_quilt_cover(quilt)
	var hem: Array = []
	var hem_size: Array = []
	for i in range(33):
		var a := PI * float(i) / 32.0
		hem.append(Vector3(0.306 * cos(a), 0.023, -0.20 + 0.268 * sin(a)))
		hem_size.append(0.0045)
	_sculpt.tube(quilt, hem, hem_size, Color(0.70, 0.70, 0.70), 6, 1)
	_blob(moss, Vector3(0, 0.027, -0.31), Vector3(0.27, 0.037, 0.16), _tone("779348"))
	for i in range(7):
		var a := PI + PI * float(i) / 6.0
		var p := Vector3(0.235 * cos(a), 0.031 + 0.003 * sin(3.0 * a), -0.30 + 0.135 * sin(a))
		_blob(moss, p, Vector3(0.065, 0.030, 0.060), _tone("79944c"))
	# Two folded leaves make a pillow at the back of the moss.
	for s: float in [-1.0, 1.0]:
		_tile(leaves, Vector3(s * 0.03, 0.045, -0.40), Vector3(s * 0.19, 0.045, -0.26),
			Vector3(0.0, 0.0, 0.085), Vector3.UP * 0.022, _tone("a6a653"))
	_finish(moss, "bed_moss")
	_finish(leaves, "bed_leaf")
	_finish(quilt, "bed_quilt")


func _roof_y(x: float) -> float:
	return 0.79 - 0.33 * pow(clampf(absf(x) / 0.60, 0.0, 1.0), 1.15)


func _make_roofs(sculpt: SCULPT) -> void:
	var wood := SCULPT.Surface.new()
	var trim := SCULPT.Surface.new()
	var front_wood := SCULPT.Surface.new()
	var front_dye := SCULPT.Surface.new()
	var roof_dye := SCULPT.Surface.new()
	_front_fascia(sculpt, front_wood, front_dye)
	_roof_ridge(roof_dye)
	_finish(front_wood, "front_wood")
	_finish(front_dye, "front_dye")
	_finish(roof_dye, "roof_dye")
	_twig(sculpt, wood, [Vector3(0.0, 0.77, -0.61), Vector3(0.01, 0.79, 0.0), Vector3(0.0, 0.77, 0.61)],
		[0.027, 0.030, 0.027])
	for side: float in [-1.0, 1.0]:
		_twig(sculpt, wood, [Vector3(side * 0.59, 0.422, -0.61), Vector3(side * 0.60, 0.422, 0.0),
			Vector3(side * 0.59, 0.422, 0.61)], [0.022, 0.019, 0.022])
		for z: float in [-0.49, -0.24, 0.0, 0.24, 0.49]:
			_twig(sculpt, wood, [Vector3(0.0, 0.76, z), Vector3(side * 0.29, 0.611, z + 0.006),
				Vector3(side * 0.59, 0.422, z)], [0.015, 0.013, 0.013])
		for z: float in [-0.50, 0.0, 0.50]:
			_twist(sculpt, trim, Vector3(side * 0.59, 0.445, z), Vector3.BACK, 0.023, 0.042)
			_ring(sculpt, trim, Vector3(side * 0.59, 0.445, z), Vector3.BACK, 0.023, 0.0035, _tone("d7b573"))
	_finish(wood, "roof_wood")
	_finish(trim, "roof_trim")
	var leaves := SCULPT.Surface.new()
	var bells := SCULPT.Surface.new()
	var moss := SCULPT.Surface.new()
	# A curved underlayer closes the gaps between the overlapping shingles.
	_roof_sheet(leaves, _tone("55763d"))
	_roof_sheet(bells, Color(0.58, 0.58, 0.58))
	_roof_sheet(moss, _tone("65853e"))
	for side: float in [-1.0, 1.0]:
		for i in range(6):
			var z := lerpf(-0.52, 0.52, float(i) / 5.0)
			# Two overlapping courses expose the rounded edges of each shingle.
			for row in range(2):
				var x0 := 0.012 if row == 0 else 0.265
				var x1 := 0.39 if row == 0 else 0.62
				var zz := z + (0.045 if row == 1 else 0.0)
				_shingle(leaves, side, x0, x1, zz, _tone("739348") if row == 0 else _tone("648641"))
			# Flower-bell petals fall farther over the eaves and cup inward.
			_bell_petal(bells, Vector3(side * 0.015, 0.80, z - 0.015),
				Vector3(side * 0.39, _roof_y(0.39) + 0.025, z + 0.015), Color(0.88, 0.88, 0.88))
			_bell_petal(bells, Vector3(side * 0.27, _roof_y(0.27) + 0.02, z + 0.035),
				Vector3(side * 0.62, 0.438, z + 0.075), Color(0.76, 0.76, 0.76))
			var basis := Basis(Vector3.BACK, -side * 0.48)
			_blob(moss, Vector3(side * 0.31, 0.66 + 0.012 * sin(i * 2.1), z),
				Vector3(0.29, 0.084, 0.18), _tone("769545"), basis)
	for i in range(5):
		var z := lerpf(-0.47, 0.47, float(i) / 4.0)
		_blob(moss, Vector3(0.0, 0.78, z), Vector3(0.15, 0.075, 0.18), _tone("819e4d"))
	_finish(leaves, "roof_leaf")
	_finish(bells, "roof_bell")
	_finish(moss, "roof_moss")

func _woven_panel(out: SCULPT.Surface, origin: Vector3, along: Vector3, up: Vector3, face: Vector3, tint: Color) -> void:
	# Broad, interlaced ribs form the inside lining. The relief also catches
	# light from the doorway when the roof is lifted.
	var first := out.count
	const U := 32
	const V := 20
	for i in range(V + 1):
		var v := float(i) / V
		for j in range(U + 1):
			var u := float(j) / U
			var weave := sin(TAU * u * 8.0) * sin(TAU * v * 5.0)
			var bow := sin(PI * u) * sin(PI * v)
			var p := origin + along * u + up * v + face * (0.013 * bow + 0.0038 * weave)
			out.vertex(p, Vector2(2.0 * u - 1.0, v), tint.darkened(0.09 * (1.0 - weave) + 0.10 * (1.0 - bow)))
	for i in range(V):
		for j in range(U):
			var k := first + i * (U + 1) + j
			out.quad(k, k + 1, k + U + 2, k + U + 1)

func _clad(out: SCULPT.Surface, root: Vector3, tip: Vector3, across: Vector3, lift: Vector3, tint: Color) -> void:
	# Broad, rolled leaf scales overlap at the shoulders and turn under at the lip.
	const ROWS := 9
	const COLS := 6
	var first := out.count
	var normal := lift.normalized()
	for back in range(2):
		for i in range(ROWS + 1):
			var t := float(i) / ROWS
			for j in range(COLS + 1):
				var v := (float(j) / COLS) * 2.0 - 1.0
				var p := root.lerp(tip, t) + across * v * (0.96 + 0.04 * sin(PI * t))
				p -= (tip - root) * 0.13 * pow(absf(v), 4.0) * pow(t, 6.0)
				p += lift * (0.40 + 0.60 * sin(PI * t)) * (1.0 - 0.65 * v * v)
				if back:
					p -= normal * 0.009
				out.vertex(p, Vector2(v, t), tint.darkened(0.24 if back else 0.10 * absf(v)))
	var stride := (ROWS + 1) * (COLS + 1)
	for i in range(ROWS):
		for j in range(COLS):
			var k := first + i * (COLS + 1) + j
			out.quad(k, k + 1, k + COLS + 2, k + COLS + 1)
			out.quad(k + stride, k + stride + COLS + 1, k + stride + COLS + 2, k + stride + 1)
		for j: int in [0, COLS]:
			var k := first + i * (COLS + 1) + j
			out.quad(k, k + COLS + 1, k + stride + COLS + 1, k + stride)
	for j in range(COLS):
		var k := first + ROWS * (COLS + 1) + j
		out.quad(k, k + 1, k + stride + 1, k + stride)

func _front_pair(t: float) -> PackedVector2Array:
	var inner: Vector2
	var outer: Vector2
	if t < 0.20:
		var u := t / 0.20
		inner = Vector2(-0.30, lerpf(0.064, 0.36, u))
		outer = Vector2(-0.535, lerpf(0.064, _roof_y(0.535) - 0.015, u))
	elif t > 0.80:
		var u := (1.0 - t) / 0.20
		inner = Vector2(0.30, lerpf(0.064, 0.36, u))
		outer = Vector2(0.535, lerpf(0.064, _roof_y(0.535) - 0.015, u))
	else:
		var a := PI * (t - 0.20) / 0.60
		inner = Vector2(-0.30 * cos(a), 0.36 + 0.295 * sin(a))
		var x := -0.535 * cos(a)
		outer = Vector2(x, _roof_y(x) - 0.015)
	return PackedVector2Array([inner, outer])

func _front_fascia(sculpt: SCULPT, wood: SCULPT.Surface, dye: SCULPT.Surface) -> void:
	# The whole recessed gable lifts with the roof. The arch leaves a clear
	# 0.41 by 0.50 metre passage, including at the height of the mouse's head.
	const ROWS := 64
	const COLS := 8
	var first := wood.count
	for back in range(2):
		for i in range(ROWS + 1):
			var t := float(i) / ROWS
			var pair := _front_pair(t)
			for j in range(COLS + 1):
				var v := float(j) / COLS
				var p := pair[0].lerp(pair[1], v)
				var z := 0.48 + 0.034 * sin(PI * v) if back == 0 else 0.408 - 0.010 * sin(PI * v)
				wood.vertex(Vector3(p.x, p.y, z), Vector2(v * 0.5, t * 3.0))
	var stride := (ROWS + 1) * (COLS + 1)
	for i in range(ROWS):
		for j in range(COLS):
			var k := first + i * (COLS + 1) + j
			wood.quad(k, k + 1, k + COLS + 2, k + COLS + 1)
			wood.quad(k + stride, k + stride + COLS + 1, k + stride + COLS + 2, k + stride + 1)
		for j: int in [0, COLS]:
			var k := first + i * (COLS + 1) + j
			wood.quad(k, k + COLS + 1, k + stride + COLS + 1, k + stride)
	var rim: Array = []
	var radii: Array = []
	for i in range(ROWS + 1):
		var pair := _front_pair(float(i) / ROWS)
		rim.append(Vector3(pair[0].x, pair[0].y, 0.482))
		radii.append(0.023 + 0.003 * sin(PI * float(i) / ROWS))
	sculpt.tube(wood, rim, radii, _tone("96623e"), 8, 1, 0.035)
	# A folded band of the chosen flower dye is woven into the bark face.
	var start := dye.count
	for i in range(ROWS + 1):
		var t := float(i) / ROWS
		var pair := _front_pair(t)
		for j in range(7):
			var v := lerpf(0.26, 0.80, float(j) / 6.0)
			var p := pair[0].lerp(pair[1], v)
			var weave := sin(TAU * t * 28.0 + 5.0 * v) * sin(TAU * t * 28.0 - 5.0 * v)
			var z := 0.482 + 0.034 * sin(PI * v) + 0.0018 * weave
			var c := 0.69 + 0.13 * weave + 0.09 * sin(PI * float(j) / 6.0)
			dye.vertex(Vector3(p.x, p.y, z), Vector2(float(j) / 6.0, t), Color(c, c, c))
	for i in range(ROWS):
		for j in range(6):
			var k := start + i * 7 + j
			dye.quad(k, k + 1, k + 8, k + 7)

func _roof_ridge(out: SCULPT.Surface) -> void:
	var first := out.count
	for back in range(2):
		for i in range(33):
			var t := float(i) / 32.0
			var z := lerpf(-0.61, 0.61, t)
			for j in range(9):
				var v := (float(j) - 4.0) * 0.25
				var x := v * 0.092 * (0.88 + 0.12 * sin(PI * t))
				var y := _roof_y(x) + (0.005 if back else 0.038 + 0.032 * (1.0 - absf(v)))
				var c := 0.69 + 0.13 * (1.0 - absf(v)) + 0.06 * cos(t * TAU * 9.0 - absf(v) * 3.0)
				out.vertex(Vector3(x, y, z), Vector2(v, t), Color(c, c, c))
	const STRIDE := 33 * 9
	for i in range(32):
		for j in range(8):
			var k := first + i * 9 + j
			out.quad(k, k + 1, k + 10, k + 9)
			out.quad(k + STRIDE, k + STRIDE + 9, k + STRIDE + 10, k + STRIDE + 1)
		for j: int in [0, 8]:
			var k := first + i * 9 + j
			out.quad(k, k + 9, k + STRIDE + 9, k + STRIDE)
	for j in range(8):
		var k := first + 32 * 9 + j
		out.quad(k, k + 1, k + STRIDE + 1, k + STRIDE)

func _quilt_cover(out: SCULPT.Surface) -> void:
	var first := out.count
	const ROWS := 24
	const COLS := 24
	for i in range(ROWS + 1):
		var t := float(i) / ROWS
		var z := lerpf(-0.24, 0.069, t)
		var dz := (z + 0.20) / 0.27
		var width := 0.31 * sqrt(maxf(0.0001, 1.0 - dz * dz))
		for j in range(COLS + 1):
			var u := (float(j) / COLS) * 2.0 - 1.0
			var x := width * u
			var dome := sqrt(maxf(0.0, 1.0 - pow(x / 0.31, 2.0) - dz * dz))
			var stitch := absf(sin(56.0 * x + 52.0 * z) * sin(56.0 * x - 52.0 * z))
			var y := .025 + .038*dome + .004*stitch + .014*sin(PI*dome)
			var c := (.45 + .32*stitch) * (1.0-.50*smoothstep(.44,.92,dome))
			out.vertex(Vector3(x, y, z), Vector2(u, t), Color(c, c, c))
	for i in range(ROWS):
		for j in range(COLS):
			var k := first + i * (COLS + 1) + j
			out.quad(k, k + 1, k + COLS + 2, k + COLS + 1)

func _shingle(out: SCULPT.Surface, side: float, x0: float, x1: float, z: float, tint: Color) -> void:
	var first := out.count
	const ROWS := 10
	const COLS := 8
	for back in range(2):
		for i in range(ROWS + 1):
			var t := float(i) / ROWS
			for j in range(COLS + 1):
				var v := (float(j) / COLS) * 2.0 - 1.0
				var x := lerpf(x0, x1, t) - 0.035 * pow(absf(v), 4.0) * pow(t, 5.0)
				var zz := z + 0.145 * v * (0.90 + 0.10 * sin(PI * t)) + 0.018 * t
				var y := _roof_y(x) + 0.018 + 0.030 * sin(PI * t) * (1.0 - 0.65 * v * v)
				y -= 0.012 * pow(t, 8.0) + (0.012 if back else 0.0)
				out.vertex(Vector3(side * x, y, zz), Vector2(v, t), tint.darkened(0.20 if back else 0.09 * absf(v)))
	var stride := (ROWS + 1) * (COLS + 1)
	for i in range(ROWS):
		for j in range(COLS):
			var k := first + i * (COLS + 1) + j
			out.quad(k, k + 1, k + COLS + 2, k + COLS + 1)
			out.quad(k + stride, k + stride + COLS + 1, k + stride + COLS + 2, k + stride + 1)
		for j: int in [0, COLS]:
			var k := first + i * (COLS + 1) + j
			out.quad(k, k + COLS + 1, k + stride + COLS + 1, k + stride)
	for j in range(COLS):
		var k := first + ROWS * (COLS + 1) + j
		out.quad(k, k + 1, k + stride + 1, k + stride)

func _twist(builder: SCULPT, out: SCULPT.Surface, center: Vector3, axis: Vector3, radius: float, length: float) -> void:
	var points: Array = []
	var sizes: Array = []
	var right := axis.cross(Vector3.UP).normalized()
	if right.length_squared() < 0.1:
		right = Vector3.RIGHT
	var other := axis.cross(right).normalized()
	for i in range(31):
		var t := float(i) / 30.0
		var a := TAU * 3.0 * t
		points.append(center + axis * (t - 0.5) * length + (right * cos(a) + other * sin(a)) * radius)
		sizes.append(0.0038)
	builder.tube(out, points, sizes, _tone("c9a86b"), 5, 1)

func _bell_petal(out: SCULPT.Surface, root: Vector3, tip: Vector3, tint: Color) -> void:
	var first := out.count
	const ROWS := 12
	const COLS := 8
	for back in range(2):
		for i in range(ROWS + 1):
			var t := float(i) / ROWS
			var width := 0.155 * (0.24 + 0.76 * smoothstep(0.0, 0.70, t))
			for j in range(COLS + 1):
				var v := (float(j) / COLS) * 2.0 - 1.0
				var p := root.lerp(tip, t) + Vector3(0, 0.036 * sin(PI * t) * (1.0 - 0.65 * v * v), width * v)
				var vein := cos(v * PI * 3.0 + 0.5 * sin(PI * t)) * sin(PI * t)
				p.y += 0.0025 * vein
				p += (root - tip) * 0.10 * pow(absf(v), 3.0) * smoothstep(0.82, 1.0, t)
				p.y -= 0.010 if back else 0.0
				out.vertex(p, Vector2(v, t), tint.darkened(0.20 if back else 0.10 * absf(v) + 0.025 * (1.0 - vein)))
	var stride := (ROWS + 1) * (COLS + 1)
	for i in range(ROWS):
		for j in range(COLS):
			var k := first + i * (COLS + 1) + j
			out.quad(k, k + 1, k + COLS + 2, k + COLS + 1)
			out.quad(k + stride, k + stride + COLS + 1, k + stride + COLS + 2, k + stride + 1)
		for j: int in [0, COLS]:
			var k := first + i * (COLS + 1) + j
			out.quad(k, k + COLS + 1, k + stride + COLS + 1, k + stride)
	for j in range(COLS):
		var k := first + ROWS * (COLS + 1) + j
		out.quad(k, k + 1, k + stride + 1, k + stride)

func _roof_sheet(out: SCULPT.Surface, tint: Color) -> void:
	var first := out.count
	for i in range(17):
		var x := lerpf(-0.605, 0.605, float(i) / 16.0)
		for j in range(13):
			var z := lerpf(-0.60, 0.60, float(j) / 12.0)
			var y := _roof_y(x) - 0.012 + 0.003 * cos(z * 31.0)
			out.vertex(Vector3(x, y, z), Vector2(z, absf(x)), tint)
	for i in range(16):
		for j in range(12):
			var a := first + i * 13 + j
			out.quad(a, a + 1, a + 14, a + 13)
