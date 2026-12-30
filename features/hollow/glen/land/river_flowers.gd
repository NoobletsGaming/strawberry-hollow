extends RefCounted
## Small, hand-shaped woodland flower clusters. One mesh per habit is shared
## across the whole bank. Placement is supplied by river_wood, in route space.

const SCULPT := preload("res://features/hollow/glen/land/sculpt.gd")
const PETALS := preload("res://features/hollow/glen/land/river_petals.gdshader")
const HABITS := 4
const STEM := Color("74863a")
const LEAF := Color("a0b84a")
const GOLD := Color("e9b555")
const PALE := Color("ffe2a0")
const PIGMENTS := [
	[Color("f2a650"), Color("ffe09a"), Color("e88751")],
	[Color("d6b9e4"), Color("f8dce8"), Color("ac93d4")],
	[Color("e98a9b"), Color("ffc3aa"), Color("db7190")],
	[Color("f2c484"), Color("fff0bd"), Color("ed9d74")],
]


## Hash the supplied placement, so a different batching order keeps the same
## flowers in the same place. The parent already provides scale and rotation.
static func habit_at(at: Vector3) -> int:
	var n := absi(roundi(at.x * 173.0) * 31 + roundi(at.z * 197.0) * 17)
	return n % HABITS


static func _pigment(c: Color, tissue := 0.0) -> Color:
	return Color(c.r, c.g, c.b, tissue)


## A fleshy petal with a rolled lip and a closed, warm underside. The four
## points around each section give it a ridge, a lip and a real lower surface.
static func _petal(s: SCULPT, root: Vector3, radial: Vector3, side: Vector3,
		face: Vector3, length: float, width: float, lift: float, base: Color,
		tip: Color, phase: float) -> void:
	var stations := [0.0, 0.36, 0.72, 0.92, 1.0]
	var widths := [0.08, 0.73, 1.0, 0.67, 0.08]
	var last := -1
	for k in stations.size():
		var t: float = stations[k]
		var w: float = width * widths[k]
		var arch := sin(t * PI)
		var p := root + radial * length * t + face * (lift * t * t + length * 0.10 * arch)
		p += side * length * 0.07 * sin(phase + t * 2.0) * t
		var c: Color = base.lerp(tip, clampf(0.10 + t * 0.85, 0.0, 1.0))
		var start: int = s.herbs.count
		# Vertex colour alpha marks petals for the light shader. UV describes
		# the midrib and the distance from the throat.
		s.herbs.vertex(p - side * w + face * w * 0.03, Vector2(-1.0, t), _pigment(c, 1.0))
		s.herbs.vertex(p + face * w * 0.34, Vector2(0.0, t), _pigment(c.lightened(0.08), 1.0))
		s.herbs.vertex(p + side * w + face * w * 0.03, Vector2(1.0, t), _pigment(c, 1.0))
		s.herbs.vertex(p - face * w * 0.30, Vector2(0.0, t), _pigment(c.darkened(0.16), 1.0))
		if last >= 0:
			for j in 4:
				var n := (j + 1) % 4
				s.herbs.quad(last + j, last + n, start + n, start + j)
		last = start


## Curved, folded leaf at the soil or on the stalk. The first point is buried
## in the stem, and the folded tip reaches out into the light.
static func _leaf(s: SCULPT, root: Vector3, reach: Vector3, width: float,
		c: Color) -> void:
	var side := Vector3.UP.cross(reach).normalized()
	var last := -1
	for j in 4:
		var t := float(j) / 3.0
		var w: float = width * [0.06, 1.0, 0.77, 0.025][j]
		var p := root + reach * t + Vector3.UP * sin(t * PI) * width * 0.72
		var start: int = s.herbs.count
		s.herbs.vertex(p - side * w, Vector2.ZERO, _pigment(c.darkened(0.15)))
		s.herbs.vertex(p + Vector3.UP * w * 0.35, Vector2.ZERO, _pigment(c.lightened(0.10)))
		s.herbs.vertex(p + side * w, Vector2.ZERO, _pigment(c))
		if last >= 0:
			for k in 2:
				s.herbs.quad(last + k, last + k + 1, start + k + 1, start + k)
		last = start


## Small, rounded centre, bud or seed head. Three rings are enough at this
## distance; the irregular shoulders catch light without a separate draw.
static func _bead(s: SCULPT, centre: Vector3, axis: Vector3, radius: float,
		height: float, c: Color, phase: float, tissue := 0.0) -> void:
	var right := axis.cross(Vector3.RIGHT).normalized()
	if right.length_squared() < 0.1:
		right = axis.cross(Vector3.FORWARD).normalized()
	var across := axis.cross(right).normalized()
	var last := -1
	for k in 5:
		var t := float(k) / 4.0
		var r := maxf(0.015, sin(t * PI)) * radius
		var start: int = s.herbs.count
		for j in 6:
			var a := TAU * float(j) / 6.0
			var ripple := 1.0 + 0.10 * sin(a * 3.0 + phase)
			var p := centre + axis * (height * (t - 0.5)) + (right * cos(a) + across * sin(a)) * r * ripple
			s.herbs.vertex(p, Vector2(0.0, t), _pigment(c.darkened(0.18 * (1.0 - t)), tissue))
		if last >= 0:
			for j in 6:
				var n := (j + 1) % 6
				s.herbs.quad(last + j, start + j, start + n, last + n)
		last = start


static func _head(s: SCULPT, at: Vector3, face: Vector3, habit: int,
		colour: Color, light: Color, phase: float, scale_factor: float) -> void:
	var right := face.cross(Vector3.RIGHT).normalized()
	if right.length_squared() < 0.1:
		right = face.cross(Vector3.FORWARD).normalized()
	var across := face.cross(right).normalized()
	var petals := 6 if habit == 1 else 5
	var length: float = [0.067, 0.073, 0.060, 0.063][habit] * scale_factor
	var width: float = [0.033, 0.021, 0.027, 0.030][habit] * scale_factor
	var lift: float = [0.037, 0.009, 0.062, 0.027][habit] * scale_factor
	for j in petals:
		var a := phase + TAU * float(j) / petals + 0.06 * sin(2.1 * j + phase)
		var radial := right * cos(a) + across * sin(a)
		var side := face.cross(radial).normalized()
		var uneven := 1.0 + 0.11 * sin(j * 2.37 + phase)
		_petal(s, at + radial * 0.006 * scale_factor, radial, side, face,
			length * uneven, width * (1.0 + 0.08 * cos(j + phase)),
			lift * uneven, colour, light, a)
	_bead(s, at + face * 0.012 * scale_factor, face, 0.019 * scale_factor,
		0.028 * scale_factor, GOLD.srgb_to_linear(), phase)


## One compact mesh per habit, with five unequal rooted stems. No individual
## flower nodes, collisions, timers or gameplay state are created.
static func mesh_for(habit: int, material: Material) -> ArrayMesh:
	var s := SCULPT.new()
	var h := posmod(habit, HABITS)
	var stem := _pigment(STEM.srgb_to_linear())
	var leaf := LEAF.srgb_to_linear()
	for j in 5:
		var a := j * 2.39996 + h * 0.61
		var radial := Vector3(cos(a), 0.0, sin(a))
		var side := Vector3.UP.cross(radial)
		var root := radial * (0.115 + 0.014 * j) - Vector3.UP * 0.052
		var height: float = [0.35, 0.27, 0.31, 0.24, 0.29][j] * (0.96 + 0.08 * sin(a + h))
		if j == 0:
			# Keep one flower above the low clover even in the compact habit.
			height = maxf(height,.365)
		var nod := h == 2 or j == 3
		var tip := root + radial * (0.030 + 0.013 * j) + Vector3.UP * height
		var shoulder := root.lerp(tip, 0.60) - radial * 0.024
		if nod:
			shoulder += Vector3.UP * 0.052
		s.tube(s.herbs, [root, shoulder, tip], [0.009, 0.006, 0.004], stem, 5, 2)
		_leaf(s, root + Vector3.UP * 0.024, side * 0.103 + radial * 0.037 + Vector3.UP * 0.051,
			0.030, leaf)
		_leaf(s, root.lerp(shoulder, 0.75), -side * 0.083 + radial * 0.030 + Vector3.UP * 0.046,
			0.024, stem.lerp(leaf, 0.65))
		var pigment: Array = PIGMENTS[h]
		var colour: Color = pigment[j % 3].srgb_to_linear()
		var light: Color = pigment[(j + 1) % 3].lerp(PALE, 0.34).srgb_to_linear()
		if j == 4 and h % 2 == 0:
			# A ripening seed head, with two enclosing sepals.
			_bead(s, tip + Vector3.UP * 0.012, Vector3.UP, 0.022, 0.064,
				GOLD.srgb_to_linear(), a)
			_leaf(s, tip - Vector3.UP * 0.018, side * 0.022 + Vector3.UP * 0.041, 0.010, stem)
		elif j == 4 or (j == 3 and h == 1):
			_bead(s, tip, (Vector3.UP + radial * 0.36).normalized(), 0.027, 0.071,
				colour, a, 1.0)
		else:
			var face := (Vector3.UP + radial * (0.29 + 0.14 * j)).normalized()
			if nod:
				face = (radial + Vector3.UP * (0.08 if h != 2 else -0.31)).normalized()
			_head(s, tip, face, h, colour, light, a, 0.83 + 0.10 * sin(a * 1.4))
	return s.herbs.finish(material)


## Install the replacement at the old flower batch's transforms. This keeps
## all authored bank exclusions, stream distances and random seeds unchanged.
static func mount(host: Node3D, places: Array[Transform3D], distance := 40.0) -> int:
	if places.is_empty():
		return 0
	var material := ShaderMaterial.new()
	material.shader = PETALS
	var groups: Array = [[], [], [], []]
	for frame in places:
		groups[habit_at(frame.origin)].append(frame)
	var total := 0
	for h in HABITS:
		if groups[h].is_empty():
			continue
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = mesh_for(h, material)
		batch.instance_count = groups[h].size()
		for i in batch.instance_count:
			batch.set_instance_transform(i, groups[h][i])
		var draw := MultiMeshInstance3D.new()
		draw.name = "RiverFlowers%d" % h
		draw.multimesh = batch
		draw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		draw.visibility_range_end = distance
		draw.visibility_range_end_margin = 1.4
		host.add_child(draw)
		total += batch.instance_count
	return total
