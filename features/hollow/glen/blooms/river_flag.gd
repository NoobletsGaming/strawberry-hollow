extends Node3D
## A small stitched pennant. +X is the trailing cloth direction in this frame.
## Mount it beneath the raft's rocking hull using mount(pots).

const C := preload("res://features/hollow/glen/blooms/case_craft.gd")
const BOOK := preload("res://features/hollow/glen/seed_book.gd")
const CLOTH := preload("res://features/hollow/glen/blooms/river_flag.gdshader")
const LINE := [Color("ef9e86"), Color("e9b84e"), Color("b395d5"),
	Color("e7c997"), Color("e393ae"), Color("94bc87")]
const PIGMENTS := {"bilberry": Color("485a9e"), "marigold": Color("cb702f"), "lilac": Color("ab88c4")}
const WOOD := Color("795236")
const LIGHT_WOOD := Color("b4844c")
const TWINE := Color("d2aa6b")
const ROWS := 8
const COLS := 18

static var _mast_mesh: ArrayMesh
static var _flag_mesh: ArrayMesh

var _built := false
var _line := "0000"
var _emblem := 0
var _pigment := ""
var _phase := 0.0
var _speed := 0.0
var _cloth: ShaderMaterial


## +Z is the bow. These frames are in the hull's space, before rocking.
## Rotation is proper, with no negative scale. Cloth trails toward the stern.
static func mount(pots: int) -> Transform3D:
	var at := Vector3(-0.24, 0.05, -0.57) if pots <= 1 else Vector3(-0.42, 0.08, -0.56)
	return Transform3D(Basis(Vector3.UP, PI * 0.5), at)


## Idempotent and safe after present(). No processing or physics is installed.
func setup() -> void:
	if _built:
		return
	if _mast_mesh == null:
		_mast_mesh = _mast()
	if _flag_mesh == null:
		_flag_mesh = _flag()
	var peg := MeshInstance3D.new()
	peg.name = "BoundTwig"
	peg.mesh = _mast_mesh
	peg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(peg)
	var panel := MeshInstance3D.new()
	panel.name = "StitchedPennant"
	panel.mesh = _flag_mesh
	panel.custom_aabb = AABB(Vector3(-0.02, 0.19, -0.05), Vector3(0.28, 0.22, 0.10))
	panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cloth = ShaderMaterial.new()
	_cloth.shader = CLOTH
	panel.material_override = _cloth
	add_child(panel)
	_built = true
	_apply()


## Digits retain the seed book's shape, opening, scent and marks order.
## Unknown lines or pigments use undyed, warm thread.
func present(line: String, emblem: int, pigment: String) -> void:
	_line = line if BOOK.valid(line) else "0000"
	_emblem = clampi(emblem, 0, 2)
	_pigment = pigment if PIGMENTS.has(pigment) else ""
	if _built:
		_apply()


func _apply() -> void:
	var shape := BOOK.gene(_line, 0)
	var habit := BOOK.gene(_line, 1)
	var scent := BOOK.gene(_line, 2)
	var marks := BOOK.gene(_line, 3)
	var fabric := Color("d59098").lerp(LINE[marks], 0.24 + 0.025 * shape)
	var trim := Color("804c54").lerp(LINE[habit], 0.18)
	var thread: Color = PIGMENTS.get(_pigment, Color("794452").lerp(LINE[scent], 0.12))
	_cloth.set_shader_parameter(&"fabric", fabric)
	_cloth.set_shader_parameter(&"trim", trim)
	_cloth.set_shader_parameter(&"thread_dye", thread)
	_cloth.set_shader_parameter(&"emblem", _emblem)
	_cloth.set_shader_parameter(&"weave_shift", float(shape * 6 + habit) * 0.19)


## Speed is a normalized measure of travel. A stopped raft still catches a
## little air. Time belongs to this visual node and never changes game state.
func advance(delta: float, speed: float) -> void:
	if not is_finite(delta) or delta < 0.0:
		return
	_speed = clampf(speed, 0.0, 1.0) if is_finite(speed) else 0.0
	_phase = fposmod(_phase + delta * (1.15 + _speed * 2.2), TAU)
	if _built:
		_cloth.set_shader_parameter(&"phase", _phase)
		_cloth.set_shader_parameter(&"wind", _speed)


## A close view in flag-local space. Transform eye and aim through the mount
## and the moving hull frame when framing the raft.
func shot() -> Dictionary:
	return {"eye": Vector3(0.17, 0.37, 0.40), "aim": Vector3(0.105, 0.30, 0.0), "fov": 37.0}


static func _mast() -> ArrayMesh:
	var c := C.new()
	var path: Array = []
	var radii: Array = []
	for i in 13:
		var t := float(i) / 12.0
		path.append(Vector3(-0.007 * sin(PI * t), lerpf(-0.027, 0.402, t), 0.004 * sin(PI * t * 1.2)))
		radii.append(lerpf(0.010, 0.0055, t))
	c.tube(path, radii, WOOD, C.WOOD, 7)
	# A low fork braces the peg into the leaf or the reed lashing.
	for sign_value: float in [-1.0, 1.0]:
		c.tube([Vector3(0, 0.075, 0), Vector3(sign_value * 0.029, 0.032, 0),
			Vector3(sign_value * 0.052, -0.014, 0.008)], [0.005, 0.004, 0.003], LIGHT_WOOD, C.WOOD, 5)
	var wrap: Array = []
	for i in 34:
		var t := float(i) / 33.0
		var a := TAU * 3.1 * t
		wrap.append(Vector3(0.012 * cos(a), 0.008 + 0.049 * t, 0.012 * sin(a)))
	c.tube(wrap, [0.0028], TWINE, C.PAPER, 5)
	for h: float in [0.238, 0.362]:
		var loop: Array = []
		for j in 15:
			var a := TAU * float(j) / 14.0
			loop.append(Vector3(0.003 + 0.013 * cos(a), h + 0.002 * sin(a), 0.004 + 0.012 * sin(a)))
		c.tube(loop, [0.0023], TWINE, C.PAPER, 5)
	# A little carved seed on top of the twig.
	c.oval(Vector3(-0.002, 0.407, -0.002), Vector3(0.012, 0.018, 0.012), LIGHT_WOOD, C.WOOD)
	return c.finish()


## Parametric cloth. The shallow swallowtail is monotonic in U, and both faces
## share exactly the same UVs. Their separation is real cloth thickness.
static func _point(u: float, v: float) -> Vector3:
	var notch := 0.028 * pow(u, 5.0) * (1.0 - absf(2.0 * v - 1.0))
	return Vector3(0.012 + 0.202 * u - notch,
		lerpf(0.233, 0.367, v) - 0.010 * u * u + 0.003 * sin(PI * u) * sin(PI * v),
		0.008 * sin(PI * u) * sin(PI * v + 0.6))


static func _normal(u: float, v: float) -> Vector3:
	var du := _point(minf(1.0, u + 0.001), v) - _point(maxf(0.0, u - 0.001), v)
	var dv := _point(u, minf(1.0, v + 0.001)) - _point(u, maxf(0.0, v - 0.001))
	return du.cross(dv).normalized()


static func _vertex(tool: SurfaceTool, p: Vector3, n: Vector3, uv: Vector2) -> void:
	tool.set_normal(n)
	tool.set_uv(uv)
	tool.add_vertex(p)


static func _tri(tool: SurfaceTool, a: int, b: int, c: int) -> void:
	tool.add_index(a)
	tool.add_index(b)
	tool.add_index(c)


static func _edge(tool: SurfaceTool, a: Vector2, b: Vector2, first: int) -> int:
	var p := _point(a.x, a.y)
	var q := _point(b.x, b.y)
	var n := Vector3(q.y - p.y, p.x - q.x, 0.0).normalized()
	var thick := Vector3.BACK * 0.0012
	_vertex(tool, p + thick, n, a)
	_vertex(tool, p - thick, n, a)
	_vertex(tool, q + thick, n, b)
	_vertex(tool, q - thick, n, b)
	_tri(tool, first, first + 1, first + 2)
	_tri(tool, first + 2, first + 1, first + 3)
	return first + 4

## A round, rolled hem follows the cloth edge. The UV of each ring stays on
## the edge so its breeze and stitching match both faces of the cloth.
static func _hem(tool: SurfaceTool, first: int) -> void:
	var edge: Array[Vector2] = []
	for i in COLS:
		edge.append(Vector2(float(i) / COLS, 0))
	for i in ROWS:
		edge.append(Vector2(1, float(i) / ROWS))
	for i in COLS:
		edge.append(Vector2(1.0 - float(i) / COLS, 1))
	for i in ROWS:
		edge.append(Vector2(0, 1.0 - float(i) / ROWS))
	const SIDES := 6
	for i in edge.size() + 1:
		var k := i % edge.size()
		var uv := edge[k]
		var at := _point(uv.x, uv.y)
		var tangent := (_point(edge[(k + 1) % edge.size()].x, edge[(k + 1) % edge.size()].y)
			- _point(edge[(k + edge.size() - 1) % edge.size()].x, edge[(k + edge.size() - 1) % edge.size()].y)).normalized()
		var normal := _normal(uv.x, uv.y)
		var across := tangent.cross(normal).normalized()
		for j in SIDES:
			var a := TAU * float(j) / SIDES
			var n := across * cos(a) + normal * sin(a)
			_vertex(tool, at + n * 0.0019, n, uv)
		if i > 0:
			var start := first + (i - 1) * SIDES
			for j in SIDES:
				var next := (j + 1) % SIDES
				_tri(tool, start + j, start + next, start + SIDES + j)
				_tri(tool, start + next, start + SIDES + next, start + SIDES + j)


static func _flag() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stride := COLS + 1
	var sheet := (ROWS + 1) * stride
	for face in 2:
		var sign_value := 1.0 if face == 0 else -1.0
		for row in ROWS + 1:
			for col in COLS + 1:
				var u := float(col) / COLS
				var v := float(row) / ROWS
				_vertex(tool, _point(u, v) + Vector3.BACK * (0.0012 * sign_value),
					_normal(u, v) * sign_value, Vector2(u, v))
				if row > 0 and col > 0:
					var a := face * sheet + (row - 1) * stride + col - 1
					var b := a + 1
					var c := a + stride
					var d := c + 1
					if face == 0:
						_tri(tool, a, c, b)
						_tri(tool, b, c, d)
					else:
						_tri(tool, a, b, c)
						_tri(tool, b, d, c)
	var next := sheet * 2
	for i in COLS:
		var a := float(i) / COLS
		var b := float(i + 1) / COLS
		next = _edge(tool, Vector2(a, 0), Vector2(b, 0), next)
		next = _edge(tool, Vector2(b, 1), Vector2(a, 1), next)
	for i in ROWS:
		var a := float(i) / ROWS
		var b := float(i + 1) / ROWS
		next = _edge(tool, Vector2(1, a), Vector2(1, b), next)
		next = _edge(tool, Vector2(0, b), Vector2(0, a), next)
	_hem(tool, next)
	return tool.commit()
