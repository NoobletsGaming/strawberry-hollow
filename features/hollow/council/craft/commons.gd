extends Node3D
## The tabletop grows out of a living root. The separate seats can be mended
## without cutting the tree. Grain follows the curve of the root.
const KIT := preload("res://features/hollow/council/craft/bindings.gd")
const YARN := preload("res://features/hollow/moss/loom.gd")
const TABLE_WOOD := preload("res://features/hollow/council/craft/table_wood.gdshader")
const SEATS := [Vector3(-4.07, 2.20, -35.13), Vector3(-2.12, 2.20, -35.03),
	Vector3(-3.58, 2.20, -33.91), Vector3(-2.73, 2.20, -33.89)]
var _wood := SurfaceTool.new()
var _fibre := YARN.new()
var _weave := SurfaceTool.new()
var _weave_index := 0

func build(kit: KIT) -> void:
	_root()
	_engraving()
	for side: float in [-1.0, 1.0]:
		for t: float in [0.43, 0.76]:
			# Short rootlets spread under the crown, with their ends in the soil.
			var at := _table_point(t, 0.38 if side > 0.0 else PI - 0.38) - Vector3.UP * 0.08
			var foot := Vector3(at.x + side * 0.21, 2.20, at.z + 0.16)
			_fibre.cord([at, at.lerp(foot, 0.32) + Vector3(side * 0.012, 0.0, -0.025),
				at.lerp(foot, 0.72) + Vector3(side * 0.039, 0.0, 0.019), foot],
				[0.095, 0.078, 0.061, 0.018], "825136", 9)
	_bowl(kit)
	_begin_weave()
	for i in SEATS.size():
		_stool(kit, SEATS[i], i)
	_finish_weave()
	_fibre.piece(self, "BindingsAndGrain")
	# The root and seats are solid, even when approached from the back.
	var solid := StaticBody3D.new()
	solid.name = "CommonsContacts"
	add_child(solid)
	_box(solid, Vector3(-3.16, 2.42, -34.83), Vector3(1.68, 0.28, 1.37))
	for seat: Vector3 in SEATS:
		_box(solid, seat + Vector3.UP * 0.20, Vector3(0.48, 0.40, 0.43))

func _box(body: StaticBody3D, at: Vector3, size: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var part := CollisionShape3D.new()
	part.position = at
	part.shape = shape
	body.add_child(part)

func _root() -> void:
	_wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	var coat := ShaderMaterial.new()
	coat.shader = TABLE_WOOD
	_wood.set_material(coat)
	var ribs := 40
	for i in 53:
		var t := float(i) / 52.0
		var breadth := smoothstep(0.13, 0.60, t) * (1.0 - smoothstep(0.83, 1.0, t))
		var centre := Vector3(-3.78 + 0.62 * smoothstep(0.0, 0.72, t),
			2.21 + 0.24 * breadth, -37.18 + t * 3.20)
		var width := 0.16 + 0.74 * breadth
		var height := 0.13 + 0.045 * (1.0 - breadth)
		for j in ribs:
			var a := TAU * j / ribs
			var crown := maxf(0.0, sin(a))
			var ripple := cos(a * 5.0 + t * 3.6)
			var x := cos(a) * width * (1.0 + 0.024 * ripple)
			var y := sin(a) * height
			# Flatten the upper face gently. This is one continuous surface.
			if y > 0.0:
				y = height * pow(crown, 0.27)
			var tint := Color("70472f").lerp(Color("bd8c58"), crown * 0.76)
			_wood.set_color(tint)
			_wood.add_vertex(centre + Vector3(x, y, 0))
			if i > 0:
				var a0 := i * ribs + j
				var b0 := i * ribs + (j + 1) % ribs
				for v: int in [a0 - ribs, b0 - ribs, b0, a0 - ribs, b0, a0]:
					_wood.add_index(v)
	_wood.generate_normals()
	var top := MeshInstance3D.new()
	top.name = "LivingRootTable"
	top.mesh = _wood.commit()
	add_child(top)

# Sample the same cross section used by the tabletop. The grain and the
# repair sit just above the wood, following its bend around the living root.
func _table_point(t: float, angle: float) -> Vector3:
	var breadth := smoothstep(0.13, 0.60, t) * (1.0 - smoothstep(0.83, 1.0, t))
	var centre := Vector3(-3.78 + 0.62 * smoothstep(0.0, 0.72, t),
		2.21 + 0.24 * breadth, -37.18 + t * 3.20)
	var ripple := cos(angle * 5.0 + t * 3.6)
	var x := cos(angle) * (0.16 + 0.74 * breadth) * (1.0 + 0.024 * ripple)
	var h := (0.13 + 0.045 * (1.0 - breadth)) * pow(maxf(0.0, sin(angle)), 0.27)
	return centre + Vector3(x, h + 0.006, 0)

func _engraving() -> void:
	var ink := StandardMaterial3D.new()
	ink.vertex_color_use_as_albedo = true
	ink.vertex_color_is_srgb = true
	ink.roughness = 0.93
	ink.cull_mode = BaseMaterial3D.CULL_DISABLED
	_wood = SurfaceTool.new()
	_wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	_wood.set_material(ink)
	var n := 0
	for line in 9:
		var start := 0.30 + 0.012 * (line % 3)
		var end := 0.84 - 0.016 * ((line + 1) % 3)
		for j in 33:
			var u := float(j) / 32.0
			var t := lerpf(start, end, u)
			var a := 0.40 + 2.31 * line / 8.0 + 0.034 * sin(t * 16.0 + line)
			# A small knot bends the fibres in the near half of the table.
			a += 0.085 * sin(PI * smoothstep(0.50, 0.69, t)) * sin(line * 0.81)
			var width := 0.0045 * (0.08 + sin(PI * u))
			var dye := Color("a27347") if line % 3 else Color("c29159")
			for side: float in [-1.0, 1.0]:
				_wood.set_color(dye)
				_wood.add_vertex(_table_point(t, a + side * width))
			if j:
				for k: int in [n-2, n-1, n, n-1, n+1, n]:
					_wood.add_index(k)
			n += 2
	# A dark split is bound by three small turns of grass cord.
	for j in 25:
		var u := float(j) / 24.0
		var t := lerpf(0.48, 0.72, u)
		var a := 1.84 + 0.043 * sin(u * 8.1)
		for side: float in [-1.0, 1.0]:
			_wood.set_color(Color("68402c"))
			_wood.add_vertex(_table_point(t, a + side * 0.012 * sin(PI * u)))
		if j:
			for k: int in [n-2, n-1, n, n-1, n+1, n]:
				_wood.add_index(k)
		n += 2
	_wood.generate_normals()
	var marks := MeshInstance3D.new()
	marks.name = "GrainAndSplit"
	marks.mesh = _wood.commit()
	marks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(marks)
	for t: float in [0.54, 0.61, 0.67]:
		var a := 1.84 + 0.043 * sin((t - 0.48) / 0.24 * 8.1)
		var left := _table_point(t - 0.004, a - 0.085)
		var right := _table_point(t + 0.004, a + 0.085)
		_fibre.cord([left - Vector3.UP * 0.008, left.lerp(right, 0.5) + Vector3.UP * 0.018,
			right - Vector3.UP * 0.008], [0.009, 0.011, 0.009], "d2a45e", 6)
	# The knot bends the grain around a small, darker heart in the near edge.
	for ring in 4:
		var pts := []
		var scale := 0.34 + ring * 0.22
		for j in 33:
			var a := TAU * float(j) / 32.0
			var t := 0.755 + scale * (0.047 * cos(a) + 0.006 * sin(2.0*a))
			var angle := 1.14 + scale * (0.10 * sin(a) + 0.018 * cos(2.0*a))
			pts.append(_table_point(t, angle))
		_fibre.cord(pts, [0.0038], "805336" if ring % 2 == 0 else "ae7e4e", 5)
	for side: float in [0.0, PI]:
		for line in 3:
			var pts := []
			for j in 27:
				var t := lerpf(0.32 + 0.018 * line, 0.90 - 0.012 * line, float(j) / 26.0)
				var a := 0.067 + 0.062 * line + 0.012 * sin(22.0*t + line)
				pts.append(_table_point(t, a if side == 0.0 else PI - a))
			_fibre.cord(pts, [0.0035], "70462e" if line % 2 == 0 else "a36d42", 5)

func _bowl(kit: KIT) -> void:
	# A little acorn cup is kept at the centre for seeds brought to the table.
	var at := _table_point(0.72, PI * 0.5) + Vector3.UP * 0.009
	var vessel := Node3D.new()
	vessel.name = "SeedCup"
	vessel.position = at
	add_child(vessel)
	kit.oval(vessel, Vector3(0, 0.025, 0), Vector3(0.092, 0.027, 0.092), "744a30")
	var shell := SurfaceTool.new()
	shell.begin(Mesh.PRIMITIVE_TRIANGLES)
	var clay := StandardMaterial3D.new()
	clay.vertex_color_use_as_albedo = true
	clay.vertex_color_is_srgb = true
	clay.cull_mode = BaseMaterial3D.CULL_DISABLED
	clay.roughness = 0.82
	shell.set_material(clay)
	var radii := [0.067, 0.112, 0.166, 0.177, 0.159, 0.120, 0.055, 0.001]
	var heights := [0.025, 0.045, 0.094, 0.131, 0.137, 0.085, 0.060, 0.057]
	for i in radii.size():
		for j in 28:
			var a := TAU * j / 28.0
			var r: float = radii[i] * (1.0 + 0.014 * cos(7.0 * a))
			shell.set_color(Color("9c673f") if i < 3 else Color("c59556") if i < 5 else Color("b6824b"))
			shell.add_vertex(Vector3(cos(a) * r, heights[i], sin(a) * r))
			if i:
				var here := i * 28 + j
				var next := i * 28 + (j + 1) % 28
				for v: int in [here - 28, here, next, here - 28, next, next - 28]:
					shell.add_index(v)
	shell.generate_normals()
	var bowl := MeshInstance3D.new()
	bowl.mesh = shell.commit()
	vessel.add_child(bowl)
	for j in 3:
		var a := TAU * j / 3.0
		kit.oval(vessel, Vector3(cos(a) * 0.047, 0.086 + 0.009 * j, sin(a) * 0.047),
			Vector3(0.022, 0.029, 0.022), "88523a" if j else "ac6940")

func _stool(kit: KIT, at: Vector3, index: int) -> void:
	var seat := Node3D.new()
	seat.name = "Seat%d" % (index + 1)
	seat.position = at
	add_child(seat)
	# The seat is a shallow frame with rushes woven across it. The dark
	# underlay is visible through the tiny spaces between the strands.
	kit.oval(seat, Vector3(0, 0.345, 0), Vector3(0.216, 0.025, 0.174), "68462f")
	var rim := []
	for j in 65:
		var a := TAU * float(j) / 64.0
		rim.append(at + Vector3(0.235 * cos(a), 0.362 + 0.002 * cos(3.0 * a), 0.192 * sin(a)))
	_fibre.cord(rim, [0.022], "926039", 9)
	# Two thin grasses wind round the frame in opposite colours.
	for strand in 2:
		var braid := []
		for j in 193:
			var a := TAU * float(j) / 192.0
			var twist := 22.0 * a + PI * strand
			var r := 0.019 * cos(twist)
			braid.append(at + Vector3((0.235 + r) * cos(a), 0.362 + 0.019 * sin(twist), (0.192 + r) * sin(a)))
		_fibre.cord(braid, [0.0045], "c18b4b" if strand == 0 else "a87540", 5)
	for row in range(-5, 6):
		_rush(at, row, false, index)
	for column in range(-7, 8):
		_rush(at, column, true, index)
	for j in 3:
		var a := TAU * j / 3.0 + 0.27
		var upper := Vector3(cos(a) * 0.13, 0.34, sin(a) * 0.12)
		var foot := Vector3(cos(a) * 0.20, 0.0, sin(a) * 0.18)
		kit.rod(seat, foot, upper, 0.035, "77452d")
		var bind := foot.lerp(upper, 0.79) + at
		_fibre.loop(bind, Vector3.RIGHT * 0.040, Vector3.BACK * 0.040, 0.009, "e3ac58")
	# One repaired leg has a short, visible sleeve.
	if index == 1:
		kit.rod(seat, Vector3(0.188, 0.08, 0.05), Vector3(0.163, 0.19, 0.045), 0.043, "b7884d")

func _begin_weave() -> void:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.roughness = 0.91
	_weave.begin(Mesh.PRIMITIVE_TRIANGLES)
	_weave.set_material(material)
	_weave_index = 0

func _rush(at: Vector3, lane: int, crosswise: bool, seat_index: int) -> void:
	# Each strip rises and dips over its neighbours. Both directions use
	# the same spacing, so their crossings alternate all across the seat.
	const A := 0.207
	const B := 0.168
	const SPACING := 0.0275
	var fixed := lane * SPACING
	var axis := A if crosswise else B
	var span := (B if crosswise else A) * sqrt(maxf(0.0, 1.0 - pow(fixed / axis, 2.0)))
	var sections := 48 if crosswise else 64
	var hue := Color("a87940") if crosswise else Color("b4864b")
	hue = hue.darkened(0.025 * float(seat_index % 3) + 0.018 * (1.0 + sin(lane * 2.3)))
	for j in sections + 1:
		var along := lerpf(-span, span, float(j) / sections)
		var over := cos(PI * (along / SPACING + lane))
		if crosswise:
			over = -over
		for edge in 3:
			var side := float(edge - 1)
			var x := fixed + side * 0.009 if crosswise else along
			var z := along if crosswise else fixed + side * 0.009
			var radial := pow(x / A, 2.0) + pow(z / B, 2.0)
			var y := 0.377 + 0.012 * radial + 0.0038 * over + 0.0015 * (1.0 - absf(side))
			_weave.set_color(hue.darkened(0.09 * absf(side) + 0.025 * sin(along * 137.0 + lane)))
			_weave.add_vertex(at + Vector3(x, y, z))
			_weave_index += 1
		if j:
			var row := _weave_index - 6
			for edge in 2:
				var triangle := [row + edge, row + edge + 3, row + edge + 1,
					row + edge + 1, row + edge + 3, row + edge + 4]
				if crosswise:
					triangle.reverse()
				for v: int in triangle:
					_weave.add_index(v)

func _finish_weave() -> void:
	_weave.generate_normals()
	var seat_fabric := MeshInstance3D.new()
	seat_fabric.name = "WovenRushSeats"
	seat_fabric.mesh = _weave.commit()
	seat_fabric.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(seat_fabric)
