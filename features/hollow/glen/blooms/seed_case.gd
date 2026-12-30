extends Node3D
## A hinged seed case on a cut stump. The owner supplies the selected line
## and packet previews. This prop has no inventory or save state.

const CRAFT := preload("res://features/hollow/glen/blooms/case_craft.gd")
const CARVE := preload("res://features/hollow/glen/blooms/case_carving.gd")
const PAPER := preload("res://features/hollow/glen/blooms/case_paper.gd")
const DYES := ["dc785d", "e4b64f", "a08ad4", "f0d59c", "d878a7", "86c8a5"]
const LID_HINGE := Vector3(0.0, 0.603, -0.286)
const GRIP := Vector3(0.035, 0.593, 0.368)
const SLOT_X := [-0.258, 0.0, 0.258]

static var _brush_mesh: ArrayMesh
var _built := false
var _target := 0.0
var _open := 0.0
var _filled := false
var _brush_visible := true
var _selected := 0
var _lines: Array = []
var _hinge: Node3D
var _brush: Node3D
var _halo: Node3D
var _badges: Array[Node3D] = []
var _packets: Array[MeshInstance3D] = []
var _packet_codes: Array[String] = ["", "", ""]


func setup() -> void:
	if _built:
		return
	_built = true
	_make_stump()
	_make_base()
	_make_lid()
	_brush = make_brush()
	_brush.name = "MountedBrush"
	_brush.transform = brush_grip()
	_brush.visible = _brush_visible
	add_child(_brush)
	for i in 3:
		var packet := MeshInstance3D.new()
		packet.name = "FoldedPacket%d" % i
		add_child(packet)
		_packets.append(packet)
	_refresh()
	advance(0.0)


func set_open(value: bool) -> void:
	_target = 1.0 if value else 0.0


func set_filled(value: bool) -> void:
	_filled = value
	if _built:
		_refresh()


func select_line(code: String) -> void:
	_selected = _line_shape(code)
	if _built:
		_refresh()


func preview_packets(lines: Array) -> void:
	var valid: Array = []
	for code in lines:
		if code is String and _valid_line(code):
			valid.append(code)
		if valid.size() == 3:
			break
	_lines = valid
	if _built:
		_refresh()


func show_brush(value: bool) -> void:
	_brush_visible = value
	if _brush != null:
		_brush.visible = value


func advance(delta: float) -> void:
	if not _built:
		return
	_open = move_toward(_open, _target, maxf(0.0, delta) * 1.65)
	_hinge.rotation.x = -1.88 * smoothstep(0.0, 1.0, _open)


func interaction_anchor() -> Vector3:
	return Vector3(0.0, 0.55, 0.34)


func camera_anchor() -> Transform3D:
	var eye := Vector3(0.72, 1.27, 1.42)
	var target := Vector3(0.0, 0.63, 0.0)
	return Transform3D(Basis.looking_at(target - eye, Vector3.UP), eye)


func brush_grip() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, PI * 0.5), GRIP)


static func brush_tip() -> Vector3:
	return Vector3(0.0, 0.0, -0.315)


static func _valid_line(code: String) -> bool:
	if code.length() != 4:
		return false
	for i in 4:
		if code.unicode_at(i) < 48 or code.unicode_at(i) > 53:
			return false
	return true


static func _line_shape(code: String) -> int:
	return code.unicode_at(0) - 48 if _valid_line(code) else 0


func _piece(host: Node3D, title: String, craft: CRAFT) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = title
	node.mesh = craft.finish()
	host.add_child(node)
	return node


func _make_stump() -> void:
	var c := CRAFT.new()
	var bark_dark := Color("493326")
	var bark_light := Color("85603e")
	var sides := 48
	var levels := [0.0, 0.035, 0.10, 0.19, 0.29, 0.345, 0.369]
	var widths := [0.57, 0.56, 0.53, 0.515, 0.49, 0.49, 0.47]
	var rings: Array[int] = []
	for row in levels.size():
		var start := -1
		for i in sides:
			var a := TAU * i / sides
			var wrinkle := 1.0 + 0.048 * sin(a * 7.0 + 0.4) + 0.031 * sin(a * 13.0)
			var r := float(widths[row]) * wrinkle
			var p := Vector3(cos(a) * r, float(levels[row]), sin(a) * r)
			var n := Vector3(cos(a), 0.13, sin(a)).normalized()
			var hue := bark_dark.lerp(bark_light, 0.49 + 0.25 * sin(a * 11.0 + row * 0.13))
			var id: int = c.point(p, n, hue, CRAFT.BARK)
			if i == 0:
				start = id
		rings.append(start)
		if row > 0:
			c.join(rings[row - 1], start, sides)
	# Cut end grain and its slightly raised annual rings.
	var previous := -1
	for row in 15:
		var t := maxf(0.001, row / 14.0)
		var start := -1
		for i in sides:
			var a := TAU * i / sides
			var r := 0.47 * t * (1.0 + 0.048 * sin(a * 7.0 + 0.4) + 0.031 * sin(a * 13.0))
			var p := Vector3(cos(a) * r, 0.370 + 0.002 * sin(3.0 * a) * t, sin(a) * r)
			var grain := Color("987044").lerp(Color("b48d5a"), 0.46 + 0.22 * sin(t * 43.0 + 0.65 * sin(a * 3.0)))
			var id: int = c.point(p, Vector3.UP, grain, CRAFT.WOOD)
			if i == 0:
				start = id
		if previous >= 0:
			for i in sides:
				var k := (i + 1) % sides
				c.triangle(previous + i, start + i, previous + k)
				c.triangle(start + i, start + k, previous + k)
		previous = start
	# Fine irregular growth rings stay close to the cut surface.
	for ring in 8:
		var first := -1
		var radius := 0.058 + ring * 0.050
		for i in 49:
			var a := TAU * i / 48.0
			var r := radius * (1.0 + 0.035 * sin(3.0 * a + ring * 0.38) + 0.022 * sin(7.0 * a))
			var p := Vector3(0.018 + cos(a) * r, 0.374 + 0.002 * sin(3.0 * a), -0.012 + sin(a) * r)
			var id: int = c.point(p, Vector3.UP, Color("896440"), CRAFT.WOOD)
			c.point(p + Vector3(cos(a), 0, sin(a)) * 0.0018, Vector3.UP, Color("a67e50"), CRAFT.WOOD)
			if i == 0:
				first = id
			else:
				var previous_id := first + (i - 1) * 2
				c.triangle(previous_id, previous_id + 1, id)
				c.triangle(id, previous_id + 1, id + 1)
	# Root flares and a few cushions of moss stay below the cut surface.
	for i in 5:
		var a := TAU * i / 5.0 + 0.23
		var dir := Vector3(cos(a), 0.0, sin(a))
		c.tube([dir * 0.40 + Vector3.UP * 0.15, dir * 0.53 + Vector3.UP * 0.065,
			dir * (0.62 + 0.035 * sin(i * 2.1)) + Vector3.UP * 0.013],
			[0.065, 0.062, 0.015], Color("69452e"), CRAFT.BARK, 9)
	for i in 9:
		var a := 0.18 + i * 0.37
		var p := Vector3(cos(a) * 0.49, 0.28 + 0.055 * sin(i * 1.9), sin(a) * 0.49)
		c.oval(p, Vector3(0.060, 0.024, 0.045), Color("768b36"), CRAFT.BARK)
	_piece(self, "CutStump", c)


func _make_base() -> void:
	var c := CRAFT.new()
	CARVE.tray(c)
	for x: float in SLOT_X:
		# Small brass stamps in the bottoms of the empty wells.
		c.star(Vector3(x, 0.517, 0), 0.028, Basis.IDENTITY, Color("8f7847"), CRAFT.BRASS)
	for x: float in [-0.32, 0.32]:
		c.tube([Vector3(x - 0.058, 0.600, -0.287), Vector3(x + 0.058, 0.600, -0.287)],
			[0.024], Color("bc8742"), CRAFT.BRASS, 12)
		c.oval(Vector3(x, 0.597, -0.281), Vector3(0.018, 0.014, 0.023), Color("85572d"), CRAFT.BRASS)
	# The little U cradles hold the brush in front of the case.
	for x: float in [-0.18, 0.19]:
		c.box(Vector3(x, 0.520, 0.368), Vector3(0.042, 0.065, 0.057), 0.012, Color("795031"))
		c.tube([Vector3(x, 0.590, 0.344), Vector3(x, 0.556, 0.351),
			Vector3(x, 0.552, 0.383), Vector3(x, 0.590, 0.392)],
			[0.008], Color("bb8b49"), CRAFT.BRASS, 8)
	# Front clasp and inset pin heads.
	c.box(Vector3(0, 0.554, 0.292), Vector3(0.094, 0.084, 0.022), 0.010, Color("b88b4c"), CRAFT.BRASS)
	c.oval(Vector3(0, 0.550, 0.308), Vector3(0.020, 0.020, 0.010), Color("715032"), CRAFT.BRASS)
	for x: float in [-0.386, 0.386]:
		c.oval(Vector3(x, 0.554, 0.291), Vector3(0.012, 0.012, 0.006), Color("d8a656"), CRAFT.BRASS)
	_piece(self, "CarvedCase", c)


func _make_lid() -> void:
	_hinge = Node3D.new()
	_hinge.name = "LidHinge"
	_hinge.position = LID_HINGE
	add_child(_hinge)
	var c := CRAFT.new()
	CARVE.lid(c)
	for x: float in [-0.389, 0.389]:
		for z: float in [0.073, 0.498]:
			c.oval(Vector3(x, 0.070, z), Vector3(0.014, 0.006, 0.014), Color("c3944c"), CRAFT.BRASS)
	_piece(_hinge, "LidWood", c)
	var down := Basis(Vector3.RIGHT, PI)
	for i in 6:
		var p := Vector3(float(SLOT_X[i % 3]), -0.010, 0.17 if i < 3 else 0.405)
		var glyph := CRAFT.new()
		_motif(glyph, p, down, i, 0.047)
		var badge := _piece(_hinge, "InnerEnamel%d" % i, glyph)
		_badges.append(badge)
		var outer := CRAFT.new()
		_motif(outer, Vector3(0, 0.073, 0.286), Basis.IDENTITY, i, 0.062)
		var cover := _piece(_hinge, "CoverEnamel%d" % i, outer)
		cover.set_meta(&"cover", true)
	var halo_craft := CRAFT.new()
	halo_craft.loop(Vector3.ZERO, Vector3.RIGHT * 0.062, Vector3.BACK * 0.062, 0.003,
		Color("e0b65f"), CRAFT.BRASS)
	_halo = Node3D.new()
	_hinge.add_child(_halo)
	_piece(_halo, "SelectedRim", halo_craft)


func _motif(c: CRAFT, center: Vector3, basis: Basis, shape: int, r: float) -> void:
	var enamel := Color(DYES[shape])
	c.oval(center, Vector3(r * 1.12, r * 0.10, r * 1.12), Color("765632"), CRAFT.BRASS, basis)
	c.oval(center + basis * Vector3.UP * r * 0.05, Vector3(r, r * 0.12, r), Color("344b43"), CRAFT.ENAMEL, basis)
	c.loop(center + basis * Vector3.UP * r * 0.10, basis * Vector3.RIGHT * r, basis * Vector3.BACK * r,
		r * 0.055, Color("d5a65e"), CRAFT.BRASS)
	var lift := center + basis * Vector3.UP * r * 0.17
	if shape == 0 or shape == 4:
		c.star(lift, r * 0.70, basis, enamel, CRAFT.ENAMEL)
	elif shape == 1 or shape == 2:
		for j in 5:
			var a := TAU * j / 5.0
			var turn := basis * Basis(Vector3.UP, a)
			var p := lift + turn * Vector3(0, 0, r * 0.38)
			c.oval(p, Vector3(r * 0.20, r * 0.09, r * 0.32), enamel, CRAFT.ENAMEL, turn)
	elif shape == 3:
		c.star(lift, r * 0.60, basis, enamel, CRAFT.ENAMEL)
		c.oval(lift + basis * Vector3.UP * r * 0.08, Vector3.ONE * r * 0.13, Color("f2d78c"), CRAFT.BRASS, basis)
	else:
		for j in 3:
			var p := lift + basis * Vector3(0, 0, r * (j - 1) * 0.35)
			c.oval(p, Vector3(r * (0.44 - 0.08 * j), r * 0.08, r * 0.17), enamel, CRAFT.ENAMEL, basis)


func _refresh() -> void:
	if _hinge == null:
		return
	for child in _hinge.get_children():
		if child is Node3D and child.has_meta(&"cover"):
			(child as Node3D).visible = child.name == "CoverEnamel%d" % _selected
	_halo.position = Vector3(float(SLOT_X[_selected % 3]), -0.019, 0.17 if _selected < 3 else 0.405)
	for i in 3:
		var packet := _packets[i]
		var code := String(_lines[i]) if i < _lines.size() else ""
		packet.visible = _filled and code != ""
		if code != _packet_codes[i]:
			_packet_codes[i] = code
			if code != "":
				packet.mesh = _packet_mesh(code)
				packet.position = Vector3(float(SLOT_X[i]), 0.541, 0.0)
				packet.rotation.y = (i - 1) * 0.035


func _packet_mesh(code: String) -> ArrayMesh:
	return PAPER.packet(code)


static func make_brush() -> Node3D:
	if _brush_mesh == null:
		var c := CRAFT.new()
		var path := []
		var widths := []
		for i in 13:
			var t := i / 12.0
			path.append(Vector3(0.009 * sin(PI * t * 1.3), 0.004 * sin(PI * t * 2.1), lerpf(0.139, -0.193, t)))
			widths.append(0.011 + 0.003 * sin(PI * t) - 0.004 * t)
		c.tube(path, widths, Color("805332"), CRAFT.WOOD, 10)
		c.oval(Vector3(0.006, 0.003, 0.092), Vector3(0.013, 0.012, 0.019), Color("976139"), CRAFT.WOOD)
		c.tube([Vector3(0.005, 0, 0.079), Vector3(0.024, 0.013, 0.063),
			Vector3(0.028, 0.018, 0.043)], [0.006, 0.005, 0.003], Color("805332"), CRAFT.WOOD, 8)
		c.oval(Vector3(0.028, 0.018, 0.043), Vector3(0.006, 0.006, 0.009), Color("9b9b49"), CRAFT.BARK)
		for i in 5:
			c.loop(Vector3(0.004, 0.0, -0.161 - i * 0.008), Vector3.RIGHT * 0.014,
				Vector3.UP * 0.014, 0.0025, Color("c69c5c"), CRAFT.PAPER)
		# Grass bristles fan out from the binding and taper to the tip.
		for i in 17:
			var a := TAU * i / 17.0
			var spread := Vector3(cos(a), sin(a), 0.0)
			var end := Vector3(0.0, 0.0, -0.315 + 0.010 * (0.5 + 0.5 * sin(i * 2.3)))
			end += spread * 0.006
			c.tube([Vector3(0, 0, -0.192) + spread * 0.009,
				Vector3(0, 0, -0.244) + spread * 0.022,
				Vector3(0, 0, -0.283) + spread * 0.015, end],
				[0.0038, 0.0035, 0.0027, 0.0008],
				Color("cfa86a").lerp(Color("f0d894"), (i % 5) / 5.0), CRAFT.PAPER, 6)
		_brush_mesh = c.finish()
	var brush := Node3D.new()
	brush.name = "TwigBrush"
	var body := MeshInstance3D.new()
	body.mesh = _brush_mesh
	brush.add_child(body)
	return brush
