extends Node3D
## A reversible seed-paper skiff. The five authored poses share topology, so
## the same sheet, ink, stitches and eyelets remain joined throughout the fold.

const C := preload("res://features/hollow/glen/blooms/case_craft.gd")
const BOOK := preload("res://features/hollow/glen/seed_book.gd")
const PAPER := preload("res://features/hollow/glen/rain/fold_boat.gdshader")
const LINE := [Color("ef9e86"), Color("e9b84e"), Color("b395d5"),
	Color("e7c997"), Color("e393ae"), Color("94bc87")]
const DYES := {"bilberry": Color("485a9e"), "marigold": Color("cb702f"), "lilac": Color("ab88c4")}
const SHEET := Color("dfc594")
const EDGE := Color("e8cfa1")
const THREAD := Color("b38055")
const GOLD := Color("e0ac50")
const BRASS := Color("9a6833")

## Bottom and rim corners run clockwise around the hull, starting at the bow.
## The rim's distance from the bottom corner is held constant during each fold.
const B := [Vector3(0, 0.008, 0.229), Vector3(0.074, -0.005, 0.145),
	Vector3(0.074, -0.005, -0.149), Vector3(0, 0.006, -0.229),
	Vector3(-0.074, -0.005, -0.149), Vector3(-0.074, -0.005, 0.145)]
const R := [Vector3(0, 0.117, 0.295), Vector3(0.185, 0.075, 0.170),
	Vector3(0.185, 0.068, -0.180), Vector3(0, 0.105, -0.295),
	Vector3(-0.185, 0.068, -0.180), Vector3(-0.185, 0.075, 0.170)]
const POSES := 5

## Collects matching vertices and normals for every fold pose. UV and material
## data belong to the sheet and therefore need only be stored once.
class PaperMesh:
	var points: Array = [[], [], [], [], []]
	var normals: Array = [[], [], [], [], []]
	var uv: Array = []
	var uv2: Array = []
	var colours: Array = []
	var indices: Array = []

	func point(p: Array, n: Array, tex: Vector2, fold_uv: Vector2, colour: Color) -> int:
		var id := uv.size()
		for pose in 5:
			points[pose].append(p[pose])
			normals[pose].append(n[pose])
		uv.append(tex)
		uv2.append(fold_uv)
		colours.append(colour)
		return id

	func tri(a: int, b: int, c: int) -> void:
		indices.append_array([a, b, c])

	func quad(a: int, b: int, c: int, d: int) -> void:
		tri(a, b, c)
		tri(a, c, d)

	func finish() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array(points[0])
		arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array(normals[0])
		arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array(uv)
		arrays[Mesh.ARRAY_TEX_UV2] = PackedVector2Array(uv2)
		arrays[Mesh.ARRAY_COLOR] = PackedColorArray(colours)
		arrays[Mesh.ARRAY_INDEX] = PackedInt32Array(indices)
		var shapes: Array[Array] = []
		for pose in range(1, 5):
			var shape := []
			shape.resize(Mesh.ARRAY_MAX)
			shape[Mesh.ARRAY_VERTEX] = PackedVector3Array(points[pose])
			shape[Mesh.ARRAY_NORMAL] = PackedVector3Array(normals[pose])
			shapes.append(shape)
		var mesh := ArrayMesh.new()
		mesh.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
		for name: String in ["Crease", "Pinch", "Lift", "Lock"]:
			mesh.add_blend_shape(name)
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, shapes)
		return mesh

static var _paper_mesh: ArrayMesh
static var _seat_mesh: ArrayMesh
var _paper: MeshInstance3D
var _seat: MeshInstance3D
var _ink: ShaderMaterial
var _amount := 0.0
var _mark := "0000"
var _emblem := 0
var _dye := ""
var _mend := 0.0

## Idempotent. The caller owns the transform at the waterline, and all timing.
func setup() -> void:
	if _paper != null:
		return
	if _paper_mesh == null:
		_paper_mesh = _make_paper()
	if _seat_mesh == null:
		_seat_mesh = _make_seat()
	_ink = ShaderMaterial.new()
	_ink.shader = PAPER
	_paper = MeshInstance3D.new()
	_paper.name = "FoldedSeedPaper"
	_paper.mesh = _paper_mesh
	_paper.material_override = _ink
	_paper.custom_aabb = bounds()
	add_child(_paper)
	_seat = MeshInstance3D.new()
	_seat.name = "MendedWoodAndLeafSeat"
	_seat.mesh = _seat_mesh
	_seat.position = Vector3(0, 0.019, -0.014)
	add_child(_seat)
	_apply()

## Amount travels through four continuous strokes. Mark is a seed-book line.
## Emblem selects wave, acorn or flower. Mend reveals the later repair and seat.
func fold(amount: float, mark: String, emblem: int = 0, dye: String = "", mend: float = 0.0) -> void:
	_amount = clampf(amount, 0.0, 1.0) if is_finite(amount) else 0.0
	_mark = mark if BOOK.valid(mark) else "0000"
	_emblem = clampi(emblem, 0, 2)
	_dye = dye if DYES.has(dye) else ""
	_mend = clampf(mend, 0.0, 1.0) if is_finite(mend) else 0.0
	if _paper != null:
		_apply()

## The interpolation matches the renderer and the attached hand marks.
static func _stroke(amount: float) -> Vector2:
	var u := clampf(amount, 0.0, 1.0) * 4.0
	var step := mini(3, floori(u))
	return Vector2(float(step), smoothstep(0.0, 1.0, u - float(step)))

func _apply() -> void:
	var phase := _stroke(_amount)
	var step := int(phase.x)
	for i in 4:
		var weight := 0.0
		if i == step:
			weight = phase.y
		if step > 0 and i == step - 1:
			weight = 1.0 - phase.y
		_paper.set_blend_shape_value(i, weight)
	var shape := BOOK.gene(_mark, 0)
	var opening := BOOK.gene(_mark, 1)
	var scent := BOOK.gene(_mark, 2)
	var marks := BOOK.gene(_mark, 3)
	var thread: Color = DYES.get(_dye, Color("855139").lerp(LINE[scent], 0.15))
	_ink.set_shader_parameter(&"line_shape", shape)
	_ink.set_shader_parameter(&"line_marks", marks)
	_ink.set_shader_parameter(&"emblem", _emblem)
	_ink.set_shader_parameter(&"ink", Color("865a36").lerp(LINE[marks], 0.30))
	_ink.set_shader_parameter(&"thread_dye", thread)
	_ink.set_shader_parameter(&"paper_tint", SHEET.lerp(LINE[opening], 0.045))
	_ink.set_shader_parameter(&"mend", _mend)
	var reveal := smoothstep(0.78, 1.0, _amount) * smoothstep(0.0, 0.68, _mend)
	_seat.visible = reveal > 0.001
	_seat.scale = Vector3.ONE * maxf(0.001, reveal)

## The frog's body origin, facing +Z, rests just above the leaf seat.
func seat_pose() -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(0, 0.022, -0.014))

## Two eyelets at the bow. These follow the current fold, including mid-stroke.
func bow_moorings() -> Array[Vector3]:
	var phase := _stroke(_amount)
	return [_wall(0, 0.20, 0.82, int(phase.x)).lerp(_wall(0, 0.20, 0.82, int(phase.x) + 1), phase.y),
		_wall(5, 0.80, 0.82, int(phase.x)).lerp(_wall(5, 0.80, 0.82, int(phase.x) + 1), phase.y)]

## The active hand gesture, as a pair of local points. Strokes are the centre
## crease, the bow pinch, the rising side and the last corner tuck.
func crease(stroke: int) -> Array[Vector3]:
	var phase := _stroke(_amount)
	var low := int(phase.x)
	var high := low + 1
	var a: Vector3
	var b: Vector3
	match clampi(stroke, 0, 3):
		0:
			a = _bottom(3, low).lerp(_bottom(3, high), phase.y)
			b = _bottom(0, low).lerp(_bottom(0, high), phase.y)
		1:
			a = _bottom(0, low).lerp(_bottom(0, high), phase.y)
			b = _rim(0, low).lerp(_rim(0, high), phase.y)
		2:
			a = _bottom(1, low).lerp(_bottom(1, high), phase.y)
			b = _rim(1, low).lerp(_rim(1, high), phase.y)
		3:
			a = _wall(0, 0.20, 0.55, low).lerp(_wall(0, 0.20, 0.55, high), phase.y)
			b = _wall(0, 0.80, 0.90, low).lerp(_wall(0, 0.80, 0.90, high), phase.y)
	return [a, b]

func bounds() -> AABB:
	return AABB(Vector3(-0.245, -0.032, -0.375), Vector3(0.49, 0.18, 0.75))

## A close view in skiff-local space, with enough room for the flat sheet.
func shot() -> Dictionary:
	var t := _amount
	return {"eye": Vector3(0.47, 0.49, 0.54).lerp(Vector3(0.35, 0.33, 0.43), t),
		"aim": Vector3(0, 0.025 * t, 0.015), "fov": lerpf(45.0, 40.0, t)}

static func _bottom(i: int, pose: int) -> Vector3:
	var p: Vector3 = B[i]
	p.y *= 1.0 if pose >= 1 else 0.0
	return p

static func _rim(i: int, pose: int) -> Vector3:
	var base: Vector3 = B[i]
	var target: Vector3 = R[i]
	var delta := target - base
	var horizontal := Vector3(delta.x, 0, delta.z)
	var distance := delta.length()
	var angle := atan2(delta.y, horizontal.length())
	var end := i == 0 or i == 3
	var amount := 0.0
	if end:
		amount = [0.0, 0.0, 0.94, 0.98, 1.0][pose]
	else:
		amount = [0.0, 0.0, 0.10, 0.94, 1.0][pose]
	return _bottom(i, pose) + horizontal.normalized() * (distance * cos(angle * amount)) \
		+ Vector3.UP * (distance * sin(angle * amount))

## Each side has a real diagonal crease. Using the two flat triangles also
## makes every decoration lie on the same sheet throughout the fold.
static func _wall(edge: int, t: float, w: float, pose: int) -> Vector3:
	var next := (edge + 1) % 6
	var a := _bottom(edge, pose)
	var b := _bottom(next, pose)
	var c := _rim(edge, pose)
	var d := _rim(next, pose)
	if t >= w:
		return a * (1.0 - t) + b * (t - w) + d * w
	return a * (1.0 - w) + c * (w - t) + d * t

static func _tone(colour: Color, kind: float) -> Color:
	var c := colour.srgb_to_linear()
	return Color(c.r, c.g, c.b, kind)

## Face vertices are ordered clockwise as seen from the inside of the boat.
static func _face(out: PaperMesh, poses: Array, uv2: Array, colour: Color) -> void:
	var norms := []
	for pose in 5:
		var p: Array = poses[pose]
		var a: Vector3 = p[0]
		var b: Vector3 = p[1]
		var c: Vector3 = p[2]
		norms.append((c - a).cross(b - a).normalized())
	var ids := []
	for j in 3:
		var p := []
		for pose in 5:
			p.append(poses[pose][j])
		var rest: Vector3 = p[0]
		ids.append(out.point(p, norms, Vector2(rest.x, rest.z), uv2[j], colour))
	out.tri(ids[0], ids[1], ids[2])

## A small rounded edge, seam or eyelet, carried by all five paper poses.
static func _tube(out: PaperMesh, paths: Array, radius: float, colour: Color,
		progress := Vector2(0, 1), sides := 6) -> void:
	var count: int = paths[0].size()
	var previous := -1
	var frames: Array = [Vector3.RIGHT, Vector3.RIGHT, Vector3.RIGHT, Vector3.RIGHT, Vector3.RIGHT]
	for row in count:
		var axes := []
		var cross_axes := []
		for pose in 5:
			var path: Array = paths[pose]
			var a: Vector3 = path[maxi(0, row - 1)]
			var b: Vector3 = path[mini(count - 1, row + 1)]
			var tangent := (b - a).normalized()
			var side: Vector3 = frames[pose]
			side = side.slide(tangent).normalized()
			if side.length_squared() < 0.1:
				side = Vector3.BACK.slide(tangent).normalized()
			frames[pose] = side
			axes.append(side)
			cross_axes.append(tangent.cross(side).normalized())
		var start := -1
		for j in sides:
			var angle := TAU * float(j) / float(sides)
			var p := []
			var n := []
			for pose in 5:
				var v: Vector3 = axes[pose] * cos(angle) + cross_axes[pose] * sin(angle)
				var centre: Vector3 = paths[pose][row]
				p.append(centre + v * radius)
				n.append(v)
			var u := lerpf(progress.x, progress.y, float(row) / float(count - 1))
			var id := out.point(p, n, Vector2(u, float(j) / float(sides)), Vector2(-1, 0), colour)
			if j == 0:
				start = id
		if previous >= 0:
			for j in sides:
				var k := (j + 1) % sides
				out.quad(previous + j, start + j, start + k, previous + k)
		previous = start

static func _make_paper() -> ArrayMesh:
	var out := PaperMesh.new()
	for edge in 6:
		var next := (edge + 1) % 6
		# The folded centre is a shallow V. Separate faces keep its crease crisp.
		var floor_poses := []
		var first := []
		var second := []
		for pose in 5:
			var centre := Vector3(0, -0.014 if pose >= 1 else 0.0, 0)
			floor_poses.append([centre, _bottom(next, pose), _bottom(edge, pose)])
			var a := _bottom(edge, pose)
			var b := _bottom(next, pose)
			var c := _rim(edge, pose)
			var d := _rim(next, pose)
			first.append([a, b, d])
			second.append([a, d, c])
		_face(out, floor_poses, [Vector2(-1, 0), Vector2(-1, 0), Vector2(-1, 0)], _tone(SHEET, 0.0))
		var e := float(edge)
		_face(out, first, [Vector2(e, 0), Vector2(e + 0.5, 0), Vector2(e + 0.5, 1)], _tone(SHEET, 0.0))
		_face(out, second, [Vector2(e, 0), Vector2(e + 0.5, 1), Vector2(e, 1)], _tone(SHEET, 0.0))
		var rim := []
		for pose in 5:
			rim.append([_rim(edge, pose), _rim(next, pose)])
		_tube(out, rim, 0.0017, _tone(EDGE, 0.25))
		# The turned edge of each bow and stern panel catches a soft line.
		if edge in [0, 2, 3, 5]:
			var seam := []
			for pose in 5:
				seam.append([_bottom(edge, pose), _rim(next, pose)])
			_tube(out, seam, 0.00075, _tone(EDGE.darkened(0.10), 0.25))
	# Fine saddle stitches hold the long folded gunwales together.
	for edge: int in [1, 4]:
		for j in 9:
			var t := 0.08 + float(j) * 0.103
			var stitch := []
			for pose in 5:
				stitch.append([_wall(edge, t, 0.91, pose), _wall(edge, t + 0.035, 0.96, pose)])
			_tube(out, stitch, 0.00115, _tone(THREAD, 0.50), Vector2(0, 1), 5)
	# Two small brass-lined paper eyelets, one for each beetle's tow thread.
	for pair: Vector3 in [Vector3(0, 0.20, 0.82), Vector3(5, 0.80, 0.82)]:
		var loop := []
		for pose in 5:
			var edge := int(pair.x)
			var centre := _wall(edge, pair.y, pair.z, pose)
			var u := (_wall(edge, pair.y + 0.01, pair.z, pose) - centre).normalized()
			var v := (_wall(edge, pair.y, pair.z + 0.01, pose) - centre).normalized()
			var path := []
			for j in 13:
				var a := TAU * float(j) / 12.0
				path.append(centre + u * cos(a) * 0.0045 + v * sin(a) * 0.0045)
			loop.append(path)
		_tube(out, loop, 0.00115, _tone(BRASS, 0.75), Vector2(0, 1), 5)
	# Golden repair stitches appear in order when a friend mends the far side.
	for j in 7:
		var t := 0.19 + float(j) * 0.085
		var repair := []
		for pose in 5:
			repair.append([_wall(4, t, 0.44, pose), _wall(4, t + 0.045, 0.60, pose)])
		_tube(out, repair, 0.00165, _tone(GOLD, 0.90), Vector2(float(j) / 7.0, float(j + 1) / 7.0), 5)
	return out.finish()

## A little seat made from three bent twigs and a folded green leaf. It is
## deliberately separate from the paper, so the repaired skiff stays one draw
## until the friend has fitted it.
static func _make_seat() -> ArrayMesh:
	var out := C.new()
	var wood := Color("835431")
	var grain := Color("b1844b")
	var green := Color("698442")
	var leaf_light := Color("a5ad58")
	var fibre := Color("b58b57")
	for i in 3:
		var z := -0.050 + float(i) * 0.050
		out.box(Vector3(0, 0, z), Vector3(0.145, 0.009, 0.038), 0.003, wood.lerp(grain, 0.10 * i), C.WOOD)
		for x: float in [-0.060, 0.060]:
			# Paired willow lashings wrap the slats, including their undersides.
			for strand in 2:
				var wrap := []
				for j in 25:
					var a := TAU * float(j) / 24.0
					var c := cos(a)
					var s := sin(a)
					var dz := 0.0192 * signf(c) * pow(absf(c), 0.38)
					var dy := 0.0052 * signf(s) * pow(absf(s), 0.46)
					wrap.append(Vector3(x + (float(strand) - 0.5) * 0.0025 + 0.0015 * s, dy, z + dz))
				out.tube(wrap, [0.0009], fibre.lerp(wood, float(strand) * 0.26), C.WOOD, 5)
			out.oval(Vector3(x, 0.0056, z + 0.004), Vector3(0.0026, 0.0018, 0.0035),
				fibre.lerp(grain, 0.45), C.WOOD)
		# Short grain lines follow the top of each bent piece of wood.
		for j in 3:
			var stroke := []
			for k in 9:
				var t := float(k) / 8.0
				stroke.append(Vector3(lerpf(-0.054, 0.054, t), 0.0046,
					z + (float(j) - 1.0) * 0.009 + 0.0015 * sin(PI * t * 1.6 + float(i))))
			out.tube(stroke, [0.0002, 0.00045, 0.00045, 0.00045, 0.00045, 0.00045, 0.00045, 0.0003, 0.0001],
				wood.lerp(grain, 0.32 + 0.12 * float(j)), C.WOOD, 5)
	var midrib := []
	var last := -1
	for row in 13:
		var t := float(row) / 12.0
		var arch := pow(maxf(0.0001, sin(PI * t)), 0.65)
		var z := lerpf(-0.076, 0.076, t)
		var start := -1
		for col in 7:
			var u := float(col) / 3.0 - 1.0
			var p := Vector3(0.059 * arch * u, 0.006 + 0.008 * arch - 0.0035 * u * u * arch, z)
			var n := Vector3(u * 0.17, 1, -0.04 * cos(PI * t)).normalized()
			var id: int = out.point(p, n, green.lerp(leaf_light, 0.10 + 0.28 * absf(u)), C.PAPER)
			if col == 0:
				start = id
		if last >= 0:
			for col in 6:
				out.triangle(last + col, last + col + 1, start + col)
				out.triangle(start + col, last + col + 1, start + col + 1)
		last = start
		midrib.append(Vector3(0, 0.007 + 0.008 * arch, z))
	out.tube(midrib, [0.0014], leaf_light, C.PAPER, 5)
	for i in range(2, 10, 2):
		var t := float(i) / 12.0
		var z := lerpf(-0.076, 0.076, t)
		for sign_value: float in [-1.0, 1.0]:
			var vein := []
			var radii := []
			for j in 7:
				var u := float(j) / 6.0
				var vt := clampf(t + 0.14 * u, 0.0, 1.0)
				var arch := pow(maxf(0.0001, sin(PI * vt)), 0.65)
				var side := sign_value * u * 0.89
				vein.append(Vector3(0.059 * arch * side,
					0.0065 + 0.008 * arch - 0.0035 * side * side * arch,
					lerpf(-0.076, 0.076, vt)))
				radii.append(lerpf(0.0009, 0.0002, u))
			out.tube(vein, radii, leaf_light, C.PAPER, 5)
	return out.finish()
