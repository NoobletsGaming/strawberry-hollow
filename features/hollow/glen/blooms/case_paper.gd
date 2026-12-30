extends RefCounted
## Folded seed slips, pressed seals and their small ink labels. The sheets and
## lettering are batched into one mesh per packet.

const CRAFT := preload("res://features/hollow/glen/blooms/case_craft.gd")
const BOOK := preload("res://features/hollow/glen/seed_book.gd")
const FONT := preload("res://assets/fonts/lora/Lora.ttf")
const WAX := [Color("b95643"), Color("b47a29"), Color("795995"),
	Color("a58a58"), Color("a44c74"), Color("508b70")]
const EDGE := Color("a87d4b")

static var _cache: Dictionary = {}

static func packet(code: String) -> ArrayMesh:
	if not BOOK.valid(code):
		return null
	if _cache.has(code):
		return _cache[code]
	if _cache.size() >= 48:
		_cache.erase(_cache.keys()[0])
	var c := CRAFT.new()
	# Three folded papers with offset edges and a slight curl at the ends.
	for layer in 3:
		_sheet(c, layer)
	_flap(c)
	_label(c, BOOK.title(code))
	_seal(c, code)
	var mesh := c.finish()
	_cache[code] = mesh
	return mesh

static func _height(x: float, z: float, layer: int) -> float:
	var u := clampf((x + 0.10) / 0.20, 0.0, 1.0)
	var v := clampf((z + 0.163) / 0.326, 0.0, 1.0)
	return -0.009 + layer * 0.0056 + 0.0025 * sin(PI * u) * sin(PI * v) \
		+ 0.0028 * pow(absf(v * 2.0 - 1.0), 7.0) * (0.65 + 0.35 * cos(u * 5.0 + layer))

static func _sheet(c: CRAFT, layer: int) -> void:
	var shift := Vector2((layer - 1) * 0.0025, (1 - layer) * 0.0022)
	var dye := [Color("bb925e"), Color("d0a874"), Color("ddba83")][layer] as Color
	var last := -1
	var left_edge: Array[Vector3] = []
	var right_edge: Array[Vector3] = []
	for row in 21:
		var v := float(row) / 20.0
		var z := lerpf(-0.163, 0.163, v)
		var r := 0.009
		var corner := maxf(0.0, absf(z) - (0.163 - r))
		var half := 0.099 - r + sqrt(maxf(0.0, r * r - corner * corner))
		var first := -1
		for col in 9:
			var x := lerpf(-half, half, float(col) / 8.0)
			var y := _height(x, z, layer)
			var n := Vector3(-(_height(x + 0.0001, z, layer) - _height(x - 0.0001, z, layer)) / 0.0002,
				1.0, -(_height(x, z + 0.0001, layer) - _height(x, z - 0.0001, layer)) / 0.0002).normalized()
			var p := Vector3(x + shift.x, y, z + shift.y)
			var shade := dye.lerp(Color("ac8152"), 0.08 * absf(x / 0.10) + 0.025 * sin(v * 29.0))
			var id: int = c.point(p, n, shade, CRAFT.PAPER)
			if col == 0:
				first = id
				left_edge.append(p)
			elif col == 8:
				right_edge.append(p)
		if last >= 0:
			for j in 8:
				c.triangle(last + j, last + j + 1, first + j)
				c.triangle(first + j, last + j + 1, first + j + 1)
		last = first
	c.tube(left_edge, [0.0009], EDGE, CRAFT.PAPER, 4)
	c.tube(right_edge, [0.0009], EDGE, CRAFT.PAPER, 4)

static func _flap(c: CRAFT) -> void:
	# A gently bowed flap, with a folded-over corner and a fine crease.
	var a := Vector2(-0.092, -0.151)
	var b := Vector2(0.092, -0.151)
	var tip := Vector2(0.001, 0.029)
	var last := -1
	for row in 13:
		var t := float(row) / 12.0
		var left := a.lerp(tip, t * 0.999)
		var right := b.lerp(tip, t * 0.999)
		var first := -1
		for col in 9:
			var p := left.lerp(right, float(col) / 8.0)
			var y := _height(p.x, p.y, 2) + 0.0018 + 0.0012 * sin(PI * t)
			var colour := Color("e4c38b").lerp(Color("c79c62"), t * 0.22 + 0.05 * col / 8.0)
			var id: int = c.point(Vector3(p.x + 0.0025, y, p.y - 0.0022), Vector3.UP, colour, CRAFT.PAPER)
			if col == 0:
				first = id
		if last >= 0:
			for j in 8:
				c.triangle(last + j, last + j + 1, first + j)
				c.triangle(first + j, last + j + 1, first + j + 1)
		last = first
	var seam: Array[Vector3] = []
	for end in [a, tip, b]:
		var p: Vector2 = end
		seam.append(Vector3(p.x + 0.0025, _height(p.x, p.y, 2) + 0.0022, p.y - 0.0022))
	c.tube(seam, [0.0008], Color("9e7748"), CRAFT.PAPER, 5)
	var corner := Vector3(0.091, _height(0.091, 0.146, 2) + 0.0014, 0.146)
	c.face(corner, corner + Vector3(-0.023, 0.0004, 0.0), corner + Vector3(0.0, 0.0005, -0.024),
		Color("cba974"), CRAFT.PAPER)

static func _label(c: CRAFT, title: String) -> void:
	# The title is real font geometry, batched with the slip. No additional
	# Label3D, viewport or material is needed for each packet.
	var a := Vector3(-0.077, 0.0110, 0.080)
	var b := Vector3(0.072, 0.0110, 0.078)
	var d := Vector3(-0.075, 0.0110, 0.124)
	var e := Vector3(0.078, 0.0110, 0.122)
	c.face(a, b, d, Color("d6af75"), CRAFT.PAPER)
	c.face(d, b, e, Color("d6af75"), CRAFT.PAPER)
	c.tube([a, b, e, d, a], [0.00065], Color("a68051"), CRAFT.PAPER, 4)
	var text := TextMesh.new()
	text.font = FONT
	text.text = title
	text.font_size = 28
	text.pixel_size = 0.001
	text.depth = 0.0
	text.curve_step = 1.5
	var box := text.get_aabb()
	if box.size.x <= 0.0 or box.size.y <= 0.0 or text.get_surface_count() == 0:
		return
	var scale := minf(0.135 / box.size.x, 0.025 / box.size.y)
	var turn := Basis(Vector3.RIGHT, -PI * 0.5)
	var centre := box.get_center()
	var at := Vector3(0.0, 0.0145, 0.101)
	for surface in text.get_surface_count():
		var arrays: Array = text.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var ids := PackedInt32Array()
		for i in vertices.size():
			var p := at + turn * ((vertices[i] - centre) * scale)
			var n := turn * normals[i] if normals.size() == vertices.size() else Vector3.UP
			ids.append(c.point(p, n, Color("715035"), CRAFT.PAPER))
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		if index.is_empty():
			for i in range(0, ids.size() - 2, 3):
				c.triangle(ids[i], ids[i + 1], ids[i + 2])
		else:
			for i in range(0, index.size(), 3):
				c.triangle(ids[index[i]], ids[index[i + 1]], ids[index[i + 2]])

static func _seal(c: CRAFT, code: String) -> void:
	var shape := BOOK.gene(code, BOOK.SHAPE)
	var mark := BOOK.gene(code, BOOK.MARKS)
	var wax: Color = WAX[mark]
	var centre := Vector3(0.0025, 0.0116, 0.026)
	c.oval(centre, Vector3(0.0195, 0.0037, 0.0185), wax.darkened(0.13), CRAFT.ENAMEL)
	c.oval(centre + Vector3.UP * 0.0028, Vector3(0.0158, 0.0025, 0.0155), wax, CRAFT.ENAMEL)
	var face := centre + Vector3.UP * 0.0055
	if shape in [0, 4]:
		c.star(face, 0.010, Basis.IDENTITY, Color("e1b875"), CRAFT.BRASS)
	elif shape in [1, 2, 3]:
		for i in 5:
			var a := TAU * i / 5.0
			c.oval(face + Vector3(cos(a) * 0.005, 0.0, sin(a) * 0.005),
				Vector3(0.0032, 0.0012, 0.0043), Color("dfb775"), CRAFT.BRASS, Basis(Vector3.UP, -a))
	else:
		for i in 3:
			c.oval(face + Vector3((i - 1) * 0.006, 0.0, 0.0), Vector3(0.0025, 0.0012, 0.006),
				Color("dfb775"), CRAFT.BRASS)
	if BOOK.PATTERNS[mark] == 1:
		for i in 3:
			c.oval(face + Vector3((i - 1) * 0.006, 0.001, -0.007), Vector3.ONE * 0.0018,
				Color("f2ce86"), CRAFT.BRASS)
	elif BOOK.PATTERNS[mark] == 2:
		for i in [-1.0, 1.0]:
			c.tube([face + Vector3(i * 0.010, 0.0006, -0.006),
				face + Vector3(i * 0.008, 0.0008, 0.0), face + Vector3(i * 0.006, 0.0006, 0.006)],
				[0.0008], Color("e7bd7a"), CRAFT.BRASS, 4)
