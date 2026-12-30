extends RefCounted
## Split hazel ribbons pass alternately over and under one another. The second
## UV set records when each point of a weft is reached by the shuttle.

const SIZE := Vector2(0.56, 0.53)
const COUNT := 8
const PATTERNS := 4
const DYES := 6
const CODE_COUNT := PATTERNS * DYES
const COLOURS := [
	[Color("d9a65e"), Color("eac77d"), Color("a76c39"), Color("c68a48")],
	[Color("b65361"), Color("ec9e8e"), Color("884455"), Color("ce6970")],
	[Color("59836a"), Color("a3b782"), Color("456552"), Color("769c70")],
	[Color("485a9e"), Color("8694d0"), Color("344475"), Color("5d70b4")],
	[Color("cb702f"), Color("edab63"), Color("944a26"), Color("df8543")],
	[Color("ab88c4"), Color("d9b8e4"), Color("805f99"), Color("bc9ad2")],
]
# A supplementary weft forms an acorn over the plain weave. Each row is one
# pair of strands, with a separate dark band beneath the cup.
const ACORN := ["....#...", "...##...", "..####..", ".######.", "..####..", "..####..", "...##...", "....#..."]
# Two prints left by Hazel on the cloth. All offsets use the same
# embroidery chart on the frame, on the rounded stool and in the book.
const TRACKS := [Vector3(-.278,-.196,-.37),Vector3(.283,.257,.21)]
const PADS := [Vector4(.0,.018,.054,.042),Vector4(-.051,-.039,.014,.022),
	Vector4(-.018,-.055,.015,.024),Vector4(.018,-.055,.015,.024),Vector4(.051,-.039,.014,.022)]
const THREAD := Color("fff0c1")
const FIBRE := preload("res://features/hollow/workshop/fibre.gdshader")
const FORM := preload("res://features/hollow/art/forms.gd")
static var _meshes: Dictionary = {}
static var _mounted: Dictionary = {}
static var _rims: Dictionary = {}
static var _solid: ShaderMaterial

## The first nine codes retain their original meaning in existing saves. The
## first three dyes occupy 0–11 and the pressed-flower dyes occupy 12–23.
static func code_count() -> int:
	return CODE_COUNT

static func design(pattern: int, dye: int) -> int:
	pattern = clampi(pattern, 0, PATTERNS - 1)
	dye = clampi(dye, 0, DYES - 1)
	return pattern * 3 + dye if dye < 3 else 12 + pattern * 3 + dye - 3

static func dye_of(code: int) -> int:
	code = clampi(code, 0, CODE_COUNT - 1)
	return code % 3 if code < 12 else 3 + (code - 12) % 3

static func pattern_of(code: int) -> int:
	code = clampi(code, 0, CODE_COUNT - 1)
	return floori(float(code if code < 12 else code - 12) / 3.0)

static func acorn(warp: int, weft: int) -> bool:
	return warp >= 0 and warp < COUNT and weft >= 0 and weft < COUNT \
		and ACORN[weft].substr(warp, 1) == "#"

static func over(warp: int, weft: int, pattern: int) -> bool:
	match pattern:
		1:
			# The slant reverses halfway across, making a herringbone.
			var turn := weft if weft < 4 else COUNT - 1 - weft
			return posmod(warp + turn, 4) < 2
		2:
			var distance := absi(2 * warp - (COUNT - 1)) + absi(2 * weft - (COUNT - 1))
			return posmod(distance, 8) < 4
		_:
			return (warp + weft) % 2 == 0

static func _level(warp: int, weft: int, pattern: int, is_warp: bool) -> float:
	var high := over(warp, weft, pattern)
	return 0.008 if high == is_warp else -0.008

static func _height(t: float, strand: int, pattern: int, is_warp: bool) -> float:
	var at := clampf(t * COUNT - 0.5, 0.0, float(COUNT - 1))
	var a := floori(at)
	var b := mini(a + 1, COUNT - 1)
	var w := smoothstep(0.0, 1.0, at - a)
	var h0 := _level(strand, a, pattern, true) if is_warp else _level(a, strand, pattern, false)
	var h1 := _level(strand, b, pattern, true) if is_warp else _level(b, strand, pattern, false)
	return lerpf(h0, h1, w)

# This is the shape of the guest stool's cushion in the mounted seat's
# coordinates. The insert follows its dome all the way to the bound edge.
static func mount_height(x: float, z: float) -> float:
	var a := x * 0.76 / 0.321
	var b := z * 0.72 / 0.291
	return (0.447 + 0.086 * sqrt(maxf(0.04, 1.0 - a*a - b*b)) + 0.009 - 0.552) / 0.8

static func _mount_normal(x: float, z: float) -> Vector3:
	var dx := (mount_height(x + 0.0001, z) - mount_height(x - 0.0001, z)) / 0.0002
	var dz := (mount_height(x, z + 0.0001) - mount_height(x, z - 0.0001)) / 0.0002
	return Vector3(-dx, 1.0, -dz)

static func _ribbon(st: SurfaceTool, start: int, strand: int, pattern: int, colour: int,
		is_warp: bool, mounted := false) -> int:
	var along := Vector3.BACK if is_warp else Vector3.RIGHT
	var across := Vector3.RIGHT if is_warp else Vector3.BACK
	var length := SIZE.y if is_warp else SIZE.x
	var breadth := SIZE.x if is_warp else SIZE.y
	var side_at := breadth * ((strand + 0.5) / COUNT - 0.5)
	var half_width := breadth / COUNT * 0.458
	var palette: Array = COLOURS[colour]
	var tone: Color = palette[(strand * 7 + (0 if is_warp else 2)) % 4]
	const STEPS := COUNT * 6
	const CROSS := 5
	for row in STEPS + 1:
		var t := float(row) / STEPS
		for k in CROSS:
			var v: float = [-1.0, -0.84, 0.0, 0.84, 1.0][k]
			var side := side_at + v * half_width
			var physical := t
			if mounted:
				var u := side / (breadth * 0.5)
				physical = 0.5 + (t - 0.5) * sqrt(maxf(0.0, 1.0 - u*u))
			var y := _height(physical, strand, pattern, is_warp)
			var slope := (_height(physical + 0.0005, strand, pattern, is_warp)
				- _height(physical - 0.0005, strand, pattern, is_warp)) / (0.001 * length)
			var crown := 0.0028 * (1.0 - v * v)
			var p := along * ((physical - 0.5) * length) + across * side
			p.y = y + crown
			var n := Vector3.UP - along * slope + across * (0.0056 * v / half_width)
			if mounted:
				p.y += mount_height(p.x, p.z)
				var bent := _mount_normal(p.x, p.z)
				n += Vector3(bent.x, 0, bent.z)
			st.set_normal(n.normalized())
			st.set_color(tone.darkened(0.13 * absf(v)).srgb_to_linear())
			st.set_uv(Vector2(t, (v + 1.0) * 0.5))
			var reveal := -1.0
			if not is_warp:
				var pass_index := floori(float(strand) / 2.0)
				var travel := physical if pass_index % 2 == 0 else 1.0 - physical
				reveal = (pass_index + travel) / 4.0
			st.set_uv2(Vector2(reveal, 0.0))
			st.add_vertex(p)
			if row and k:
				var d := start + row * CROSS + k
				var a := d - CROSS - 1
				var b := d - CROSS
				var c := d - 1
				# The fibre material is double-sided, with explicit top normals.
				var indices: Array = [a, c, b, b, c, d] if is_warp else [a, b, c, b, d, c]
				for index: int in indices:
					st.add_index(index)
	return start + (STEPS + 1) * CROSS

static func _float_height(x: float, left: float, right: float) -> float:
	# The supplementary weft dips beneath the ground at the ends of each float.
	var edge := smoothstep(0.0, 0.014, minf(x - left, right - x))
	return lerpf(-0.015, 0.014, edge)

static func _float_strip(st: SurfaceTool, start: int, row: int, a: int, b: int,
		colour: int, mounted: bool) -> int:
	var cell := SIZE.x / COUNT
	var left := (a - COUNT * 0.5) * cell - 0.010
	var right := (b - COUNT * 0.5) * cell + 0.010
	var z := SIZE.y * ((row + 0.5) / COUNT - 0.5)
	var half_width := SIZE.y / COUNT * 0.37
	var palette: Array = COLOURS[colour]
	var tone: Color = palette[2] if row == 4 else (palette[3] if row < 4 else palette[1])
	var steps := (b - a) * 8 + 4
	const CROSS := 5
	for i in steps + 1:
		var t := float(i) / steps
		var x := lerpf(left, right, t)
		var y := _float_height(x, left, right)
		var slope := (_float_height(x + 0.0001, left, right) - _float_height(x - 0.0001, left, right)) / 0.0002
		for k in CROSS:
			var v: float = [-1.0, -0.84, 0.0, 0.84, 1.0][k]
			var p := Vector3(x, y + 0.0028 * (1.0 - v * v), z + v * half_width)
			var n := Vector3(-slope, 1.0, 0.0056 * v / half_width)
			if mounted:
				p.y += mount_height(p.x, p.z)
				var bent := _mount_normal(p.x, p.z)
				n += Vector3(bent.x, 0, bent.z)
			var cap := 0.06 * (0.5 + 0.5 * cos(TAU * x / cell)) if row < 4 else 0.0
			st.set_normal(n.normalized())
			st.set_color(tone.darkened(0.13 * absf(v) + cap).srgb_to_linear())
			st.set_uv(Vector2(t, (v + 1.0) * 0.5))
			var pass_index := floori(float(row) / 2.0)
			var physical := clampf(x / SIZE.x + 0.5, 0.0, 1.0)
			var travel := physical if pass_index % 2 == 0 else 1.0 - physical
			st.set_uv2(Vector2((pass_index + travel) / 4.0, 0.0))
			st.add_vertex(p)
			if i and k:
				var d := start + i * CROSS + k
				for index: int in [d - CROSS - 1, d - CROSS, d - 1, d - CROSS, d, d - 1]:
					st.add_index(index)
	return start + (steps + 1) * CROSS

static func _acorn_floats(st: SurfaceTool, start: int, colour: int, mounted: bool) -> int:
	var offset := start
	for row in COUNT:
		var col := 0
		while col < COUNT:
			if not acorn(col, row):
				col += 1
				continue
			var first := col
			while col < COUNT and acorn(col, row):
				col += 1
			offset = _float_strip(st, offset, row, first, col, colour, mounted)
	return offset

static func _footprints(st:SurfaceTool, offset:int, colour:int, mounted:bool) -> void:
	# A cushion of satin stitch. The pad returns below the top thread at
	# its edge. Match the relevant shuttle pass so it never floats in air.
	var shade: Color = COLOURS[colour][2]
	const SIDES := 14
	for print_at: Vector3 in TRACKS:
		for shape: Vector4 in PADS:
			var from := Vector2(print_at.x,print_at.y)+Vector2(shape.x,shape.y).rotated(print_at.z)
			var radius := Vector2(shape.z,shape.w)
			var along := floori((from.y+.5)*4.)
			var progress := (along+.5+(from.x if along%2==0 else -from.x))/4.
			for layer in 4:
				var distance: float = [.015,.72,.94,1.][layer]
				var y: float = [.024,.021,.016,.003][layer]
				for k in SIDES+1:
					var dir := Vector2.from_angle(TAU*k/SIDES)
					var d := (radius*dir).rotated(print_at.z)
					var point := (from+d*distance)*SIZE
					var ink := THREAD.lerp(shade,[.04,.11,.89,1.0][layer])
					var p := Vector3(point.x,y,point.y)
					var n := Vector3(d.x*15.*distance,1.,d.y*15.*distance)
					if mounted:
						p.y += mount_height(p.x,p.z)
						n += _mount_normal(p.x,p.z)-Vector3.UP
					st.set_color(ink.srgb_to_linear())
					st.set_uv((Vector2.ONE+dir*distance)*.5)
					st.set_uv2(Vector2(progress,0))
					st.set_normal(n.normalized())
					st.add_vertex(p)
					if k and layer:
						var idx := offset+layer*(SIDES+1)+k
						for mark: int in [idx-SIDES-2,idx-1,idx-SIDES-1,idx-1,idx,idx-SIDES-1]:
							st.add_index(mark)
				if layer==0:
					for k in range(1,SIDES-1):
						for mark: int in [offset,offset+k,offset+k+1]: st.add_index(mark)
			offset+=4*(SIDES+1)

static func _mesh(code: int, mounted: bool) -> ArrayMesh:
	code = clampi(code, 0, CODE_COUNT - 1)
	var cache := _mounted if mounted else _meshes
	if cache.has(code):
		return cache[code]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var offset := 0
	var pattern := pattern_of(code)
	var colour := dye_of(code)
	for direction in 2:
		for strand in COUNT:
			offset = _ribbon(st, offset, strand, pattern, colour, direction == 0, mounted)
	if pattern == 3:
		offset = _acorn_floats(st, offset, colour, mounted)
		_footprints(st, offset, colour, mounted)
	var mesh := st.commit()
	cache[code] = mesh
	return mesh

static func mesh_for(code: int) -> ArrayMesh:
	return _mesh(code, false)

static func mounted_for(code: int) -> ArrayMesh:
	return _mesh(code, true)

static func rim_for(colour: int) -> ArrayMesh:
	colour = clampi(colour, 0, DYES - 1)
	if _rims.has(colour):
		return _rims[colour]
	var f := FORM.new()
	var palette: Array = COLOURS[colour]
	# Three grasses twist around the turned edge and cover the cut ends.
	for strand in 3:
		var points := PackedVector3Array()
		var widths := PackedFloat32Array()
		for i in 225:
			var a := TAU * i / 224.0
			var twist := 18.0 * a + TAU * strand / 3.0
			var x := SIZE.x * 0.5 * cos(a)
			var z := SIZE.y * 0.5 * sin(a)
			var outward := Vector3(cos(a), 0, sin(a)).normalized()
			points.append(Vector3(x, mount_height(x, z) + 0.004, z)
				+ outward * (0.006 * cos(twist)) + Vector3.UP * (0.006 * sin(twist)))
			widths.append(0.0065)
		f.twig(points, widths, palette[strand], 6, 0.03, 0.08)
	var mesh := f.mesh(solid())
	_rims[colour] = mesh
	return mesh

static func material(completion := 1.01) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = FIBRE
	mat.set_shader_parameter(&"completion", completion)
	return mat

static func solid() -> ShaderMaterial:
	if not _solid:
		_solid = material()
	return _solid

static func make(code: int) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh_for(code)
	part.material_override = solid()
	return part
