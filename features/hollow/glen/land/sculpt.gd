extends RefCounted
## Small indexed surfaces, built once when the glen is installed.

class Surface:
	var tool := SurfaceTool.new()
	var count := 0

	func _init() -> void:
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)

	func vertex(p: Vector3, uv := Vector2.ZERO, tint := Color.WHITE) -> int:
		tool.set_uv(uv)
		tool.set_color(tint)
		tool.add_vertex(p)
		count += 1
		return count - 1

	func tri(a: int, b: int, c: int) -> void:
		tool.add_index(a)
		tool.add_index(b)
		tool.add_index(c)

	func quad(a: int, b: int, c: int, d: int) -> void:
		tri(a, b, d)
		tri(d, b, c)

	func finish(material: Material) -> ArrayMesh:
		tool.set_material(material)
		tool.generate_normals()
		return tool.commit()

var moss := Surface.new()
var wood := Surface.new()
var foliage := Surface.new()
var herbs := Surface.new()
var stone := Surface.new()

## Sweep a tapered, gently ribbed tube through a Catmull-Rom curve.
func tube(out: Surface, control: Array, radii: Array, tint: Color, sides := 8, steps := 4, rib := 0.0, uv_scale := 1.0) -> void:
	if control.size() < 2:
		return
	var samples := PackedVector3Array()
	var widths := PackedFloat32Array()
	for k in control.size() - 1:
		var a: Vector3 = control[k]
		var b: Vector3 = control[k + 1]
		var before: Vector3 = control[maxi(0, k - 1)]
		var after: Vector3 = control[mini(control.size() - 1, k + 2)]
		for j in steps:
			var t := float(j) / steps
			samples.append(a.cubic_interpolate(b, before, after, t))
			widths.append(lerpf(float(radii[k]), float(radii[k + 1]), t))
	samples.append(control.back())
	widths.append(float(radii.back()))
	var side := Vector3.ZERO
	var length := 0.0
	var last := -1
	for i in samples.size():
		var p := samples[i]
		var tangent := (samples[mini(i + 1, samples.size() - 1)] - samples[maxi(i - 1, 0)]).normalized()
		if side.length_squared() < 0.1:
			side = tangent.cross(Vector3.UP).normalized()
			if side.length_squared() < 0.1:
				side = tangent.cross(Vector3.RIGHT).normalized()
		else:
			side = (side - tangent * side.dot(tangent)).normalized()
		var up := tangent.cross(side).normalized()
		if i > 0:
			length += p.distance_to(samples[i - 1])
		var start := out.count
		for j in sides + 1:
			var u := float(j) / sides
			var angle := u * TAU
			var r := widths[i] * (1.0 + rib * sin(5.0 * angle + 0.7 * length))
			out.vertex(p + (side * cos(angle) + up * sin(angle)) * r, Vector2(u * uv_scale, length), tint)
		if last >= 0:
			for j in sides:
				out.quad(last + j, start + j, start + j + 1, last + j + 1)
		last = start

## Low, irregular velvet cushions. The outer edge disappears below the soil.
func cushion(at: Vector3, radius: Vector2, height: float, phase: float) -> void:
	var rings := 5
	var sides := 14
	var last := -1
	for i in rings + 1:
		var t := 0.001 + 0.999 * float(i) / rings
		var start := moss.count
		for j in sides:
			var angle := TAU * float(j) / sides
			var wobble := 1.0 + 0.10 * sin(angle * 3.0 + phase) + 0.055 * cos(angle * 5.0 - phase)
			var x := cos(angle) * radius.x * t * wobble
			var z := sin(angle) * radius.y * t * wobble
			var y := height * pow(maxf(0.0, 1.0 - t * t), 0.68) * (1.0 + 0.10 * t * sin(angle * 4.0 + phase))
			moss.vertex(at + Vector3(x, y, z), Vector2(t, float(j) / sides))
		if last >= 0:
			for j in sides:
				var n := (j + 1) % sides
				moss.quad(last + j, start + j, start + n, last + n)
		last = start

## Rounded leaf masses for the tree canopy, including the visible underside.
func crown(at: Vector3, size: Vector3, phase: float) -> void:
	var last := -1
	for i in 8:
		var phi := 0.008 + (PI - 0.016) * float(i) / 7.0
		var start := moss.count
		for j in 14:
			var a := TAU * float(j) / 14.0
			var lobe := 1.0 + 0.13 * sin(3.0 * a + phase + phi) + 0.07 * cos(5.0 * a - phase)
			moss.vertex(at + Vector3(cos(a) * sin(phi) * size.x * lobe,
				cos(phi) * size.y, sin(a) * sin(phi) * size.z * lobe))
		if last >= 0:
			for j in 14:
				var n := (j + 1) % 14
				moss.quad(last + j, last + n, start + n, start + j)
		last = start

## Fine, rounded moss shoots; the bend is shared by both sides of a blade.
func tuft(at: Vector3, size: float, turn: float, tint: Color) -> void:
	for j in 4:
		var a := turn + float(j) * 2.39996
		var d := Vector3(cos(a), 0.0, sin(a))
		var side := Vector3.UP.cross(d) * size * 0.105
		var root := at + d * size * 0.11
		var bend := root + d * size * 0.24 + Vector3.UP * size * 0.61
		var tip := root + d * size * 0.55 + Vector3.UP * size * (0.82 + 0.12 * sin(a))
		var v := herbs.vertex(root - side, Vector2.ZERO, tint.darkened(0.32))
		herbs.vertex(root + side, Vector2.ZERO, tint.darkened(0.32))
		herbs.vertex(bend + side * 0.64, Vector2.ZERO, tint)
		herbs.vertex(bend - side * 0.64, Vector2.ZERO, tint)
		herbs.vertex(tip, Vector2.ZERO, tint.lightened(0.15))
		herbs.quad(v, v + 1, v + 2, v + 3)
		herbs.tri(v + 3, v + 2, v + 4)

## Rounded slate with warm seams near its foot.
func pebble(at: Vector3, size: Vector3, phase: float) -> void:
	var sides := 11
	var rings := 6
	var last := -1
	var low := Color("645346").srgb_to_linear()
	var high := Color("a89b78").srgb_to_linear()
	for i in rings + 1:
		var v := float(i) / rings
		var phi := 0.005 + (PI - 0.010) * v
		var start := stone.count
		for j in sides:
			var angle := TAU * float(j) / sides
			var wobble := 1.0 + 0.12 * sin(3.0 * angle + phase + v * 2.0) + 0.06 * cos(5.0 * angle - phase)
			var p := Vector3(cos(angle) * sin(phi) * size.x * wobble,
				cos(phi) * size.y, sin(angle) * sin(phi) * size.z * wobble)
			var c := low.lerp(high, clampf(0.78 - 0.62 * v + 0.09 * sin(angle * 2.0 + phase), 0.0, 1.0))
			stone.vertex(at + p, Vector2(v, angle / TAU), c)
		if last >= 0:
			for j in sides:
				var n := (j + 1) % sides
				stone.quad(last + j, last + n, start + n, start + j)
		last = start

## A folded heart leaflet with a shallow notch at its outer end.
func heart(root: Vector3, dir: Vector3, width: float, lift: float, tint: Color, detail := 20) -> void:
	var cross := Vector3.UP.cross(dir).normalized()
	var sides := detail
	var rings := 3 if detail >= 16 else 2
	var middle := root + dir * 0.56 + Vector3.UP * lift
	var center := foliage.vertex(middle, Vector2(0.0, 0.56), tint)
	var last := -1
	for i in range(1, rings + 1):
		var r := float(i) / rings
		var start := foliage.count
		for j in sides:
			var a := TAU * float(j) / sides
			var x := sin(a) * sin(a) * sin(a)
			var h := (13.0 * cos(a) - 5.0 * cos(2.0 * a) - 2.0 * cos(3.0 * a) - cos(4.0 * a) + 17.0) / 29.0
			var t := lerpf(0.56, h, r)
			var across := x * r
			var fold := lift * sin(clampf(t, 0.0, 1.0) * PI) - absf(across) * width * 0.16
			foliage.vertex(root + dir * t + cross * across * width + Vector3.UP * fold,
				Vector2(across, t), tint)
		for j in sides:
			var n := (j + 1) % sides
			if last < 0:
				foliage.tri(center, start + j, start + n)
			else:
				foliage.quad(last + j, start + j, start + n, last + n)
		last = start

## A slender, arched fern leaflet. The crease gives it a lit edge.
func leaflet(root: Vector3, dir: Vector3, width: float, tint: Color) -> void:
	var side := Vector3.UP.cross(dir).normalized() * width
	var a := herbs.vertex(root, Vector2.ZERO, tint.darkened(0.27))
	var b := herbs.vertex(root + dir * 0.47 + side, Vector2(0, 0), tint)
	var c := herbs.vertex(root + dir * 0.46 + Vector3.UP * width * 0.31, Vector2(0, 0), tint.lightened(0.13))
	var d := herbs.vertex(root + dir * 0.47 - side, Vector2(0, 0), tint)
	var e := herbs.vertex(root + dir + Vector3.UP * width * 0.10, Vector2(0, 0), tint.lightened(0.10))
	herbs.tri(a, b, c)
	herbs.tri(a, c, d)
	herbs.tri(b, e, c)
	herbs.tri(c, e, d)

func clover(at: Vector3, scale: float, turn: float, tint: Color) -> void:
	var joint := at + Vector3(0.13 * scale * cos(turn), 0.70 * scale, 0.13 * scale * sin(turn))
	tube(herbs, [at, at.lerp(joint, 0.56) + Vector3.RIGHT * scale * 0.08, joint],
		[scale * 0.036, scale * 0.026, scale * 0.019], tint.darkened(0.24), 5, 2)
	for j in 3:
		var angle := turn + TAU * float(j) / 3.0
		var dir := Vector3(cos(angle), 0, sin(angle)) * scale * 0.58
		heart(joint, dir, scale * 0.31, scale * 0.13, tint)

## A tall clover with three broad, folded leaflets on a curved petiole.
func umbrella(at: Vector3, size: float, turn: float, tint: Color) -> void:
	var bend := Vector3(cos(turn), 0.0, sin(turn))
	var tip := at + bend * size * 0.32 + Vector3.UP * size * 1.63
	var arc := at + bend * size * 0.04 + Vector3.UP * size * 0.91
	tube(herbs, [at, arc, tip], [size * 0.045, size * 0.035, size * 0.020],
		tint.darkened(0.28), 8, 6)
	for j in 3:
		var a := turn + TAU * float(j) / 3.0
		var dir := Vector3(cos(a), 0.08 + 0.08 * sin(a * 2.0), sin(a)) * size * 0.88
		heart(tip, dir, size * 0.53, size * 0.16, tint.lightened(0.025 * j))

## A branch ends in several small, tilted fans of leaves. Each fan has its
## own petiole, so the canopy has depth when viewed from underneath.
func spray(at: Vector3, size: float, turn: float, tint: Color) -> void:
	for k in 4:
		var a := turn + float(k) * 2.39996
		var d := Vector3(cos(a), 0.0, sin(a))
		var joint := at + d * size * (0.39 + 0.13 * sin(a * 2.0)) + \
			Vector3.UP * size * (0.19 + 0.23 * cos(a * 1.7))
		tube(herbs, [at, at.lerp(joint, 0.56) + Vector3.UP * size * 0.08, joint],
			[size * 0.025, size * 0.016, size * 0.008], tint.darkened(0.32), 5, 2)
		for j in 3:
			var b := a + TAU * float(j) / 3.0
			var dir := Vector3(cos(b), 0.15 + 0.25 * sin(b * 1.8 + turn), sin(b))
			dir *= size * (0.53 + 0.09 * sin(b * 2.1))
			heart(joint, dir, size * 0.33, size * 0.10, tint.lightened(0.02 * j), 12)

func fern(at: Vector3, scale: float, turn: float, tint: Color) -> void:
	for j in 5:
		var angle := turn + j * TAU / 5.0
		var dir := Vector3(cos(angle), 0, sin(angle))
		var side := Vector3.UP.cross(dir)
		var tip := at + dir * scale * 0.73 + Vector3.UP * scale * 0.76
		var arch := at + dir * scale * 0.34 + Vector3.UP * scale * 0.70
		tube(herbs, [at, arch, tip], [scale * 0.023, scale * 0.015, scale * 0.005], tint.darkened(0.17), 5, 3)
		for k in 4:
			var t := 0.22 + 0.17 * k
			var base := at.lerp(tip, t) + Vector3.UP * sin(t * PI) * scale * 0.22
			var reach := scale * (0.22 - 0.030 * k)
			for sign_value: float in [-1.0, 1.0]:
				leaflet(base, side * sign_value * reach + dir * reach * 0.56, reach * 0.20, tint)
	# One curled new frond, with a spiral emerging above the fans.
	var curl: Array = [at, at + Vector3.UP * scale * 0.54]
	var widths: Array = [scale * 0.029, scale * 0.021]
	for k in 9:
		var t := float(k) / 8.0
		var a := -PI * 0.5 + t * TAU * 0.91
		var r := scale * 0.17 * (1.0 - 0.80 * t)
		curl.append(at + dir_from_angle(turn) * (scale * 0.17 + cos(a) * r) + Vector3.UP * (scale * 0.86 + sin(a) * r))
		widths.append(scale * (0.020 - 0.012 * t))
	tube(herbs, curl, widths, tint.lightened(0.10), 5, 2)

func dir_from_angle(a: float) -> Vector3:
	return Vector3(cos(a), 0, sin(a))

## A curved stem and a layered, warm ochre cap with pale gills.
func mushroom(at: Vector3, scale: float, turn: float) -> void:
	var cream := Color("e4c897").srgb_to_linear()
	var ochre := Color("c8773c").srgb_to_linear()
	var stem_top := at + Vector3(cos(turn) * scale * 0.11, scale * 0.75, sin(turn) * scale * 0.11)
	tube(herbs, [at, at.lerp(stem_top, 0.54) + Vector3.RIGHT * scale * 0.035, stem_top],
		[scale * 0.13, scale * 0.095, scale * 0.085], cream, 8, 3)
	var last := -1
	for i in 7:
		var t := float(i) / 6.0
		var radius := scale * (0.015 + sin(t * PI * 0.53) * 0.52)
		var y := scale * (0.35 * cos(t * PI * 0.5) - 0.08 * pow(t, 7.0))
		var start := herbs.count
		for j in 14:
			var a := TAU * float(j) / 14.0
			var w := 1.0 + 0.036 * sin(5.0 * a + turn)
			var p := stem_top + Vector3(cos(a) * radius * w, y, sin(a) * radius * w)
			herbs.vertex(p, Vector2(t, float(j) / 14.0), ochre.lerp(cream, 0.22 * t))
		if last >= 0:
			for j in 14:
				var n := (j + 1) % 14
				herbs.quad(last + j, last + n, start + n, start + j)
		last = start
	var center := herbs.vertex(stem_top - Vector3.UP * scale * 0.04, Vector2.ZERO, cream)
	for j in 14:
		herbs.tri(center, last + (j + 1) % 14, last + j)

## Small flowers emerge at the restored edge of the field walk.
func bloom(at: Vector3, scale: float, turn: float) -> void:
	var stem := Color("699234").srgb_to_linear()
	var petal := Color("e5a3ca").lerp(Color("f7d98f"), 0.5 + 0.5 * sin(turn * 1.7)).srgb_to_linear()
	var pollen := Color("f3bd4b").srgb_to_linear()
	var head := at + Vector3(scale * 0.11 * cos(turn), scale, scale * 0.11 * sin(turn))
	tube(herbs, [at, at.lerp(head, 0.55) + Vector3.RIGHT * scale * 0.07, head],
		[scale * 0.045, scale * 0.031, scale * 0.025], stem, 5, 3)
	for j in 5:
		var a := turn + TAU * float(j) / 5.0
		var d := Vector3(cos(a), 0.18, sin(a)) * scale * 0.40
		leaflet(head, d, scale * 0.16, petal)
	var center := herbs.vertex(head + Vector3.UP * scale * 0.09, Vector2.ZERO, pollen)
	var rim := herbs.count
	for j in 8:
		var a := TAU * float(j) / 8.0
		herbs.vertex(head + Vector3(cos(a), 0.0, sin(a)) * scale * 0.12, Vector2.ZERO, pollen)
	for j in 8:
		herbs.tri(center, rim + j, rim + (j + 1) % 8)

## A nodding woodland bell with a folded, scalloped lip.
func bell(at: Vector3, size: float, turn: float, tint: Color) -> void:
	var green := Color("779b35").srgb_to_linear()
	var dir := Vector3(cos(turn), 0.0, sin(turn))
	var neck := at + dir * size * 0.32 + Vector3.UP * size * 0.78
	tube(herbs, [at, at + Vector3.UP * size * 0.52, neck + Vector3.UP * size * 0.10, neck],
		[size * 0.026, size * 0.021, size * 0.014, size * 0.012], green, 6, 3)
	leaflet(at + Vector3.UP * size * 0.22, -dir * size * 0.28 + Vector3.UP * size * 0.15, size * 0.065, green)
	leaflet(at + Vector3.UP * size * 0.32, dir * size * 0.25 + Vector3.UP * size * 0.13, size * 0.055, green)
	var last := -1
	for i in 7:
		var t := float(i) / 6.0
		var radius := size * (0.014 + 0.12 * pow(t, 1.55))
		var start := herbs.count
		for j in 20:
			var a := TAU * float(j) / 20.0
			var lobe := cos(a * 5.0 + turn)
			var r := radius * (1.0 + 0.09 * lobe * t)
			var y := -size * (t * 0.24 + 0.025 * pow(t, 6.0) * lobe)
			var p := neck + Vector3(cos(a) * r, y, sin(a) * r)
			herbs.vertex(p, Vector2(t, float(j) / 20.0), tint.darkened(0.25).lerp(tint.lightened(0.17), t))
		if last >= 0:
			for j in 20:
				var n := (j + 1) % 20
				herbs.quad(last + j, last + n, start + n, start + j)
		last = start

## Slender rushes with soft seed heads at the water's edge.
func rush(at: Vector3, size: float, turn: float) -> void:
	var reed := Color("849b35").srgb_to_linear()
	var seed := Color("a46f35").srgb_to_linear()
	for j in 3:
		var a := turn + float(j) * 2.39996
		var d := Vector3(cos(a), 0.0, sin(a))
		var base := at + d * size * 0.10
		var top := base + d * size * 0.18 + Vector3.UP * size * (0.86 + 0.12 * sin(a * 2.0))
		tube(herbs, [base, base.lerp(top, 0.56) - d * size * 0.04, top],
			[size * 0.018, size * 0.013, size * 0.008], reed, 5, 3)
		tube(herbs, [top - Vector3.UP * size * 0.19, top - Vector3.UP * size * 0.12, top],
			[size * 0.012, size * 0.039, size * 0.009], seed, 7, 3)
		leaflet(base, d * size * 0.24 + Vector3.UP * size * 0.54, size * 0.037, reed)
