extends RefCounted
## Builds three shared, opaque meshes for the little bark carving. The body is
## one continuous loft, with a draped wing on each side and three upturned
## tail feathers. All points are in the ornament's soil-contact frame.

const SCULPT := preload("res://features/hollow/glen/land/sculpt.gd")
const SURFACE := preload("res://features/hollow/homemaking/wren_art_surface.gdshader")

# x, centre height, vertical radius, lateral radius. The forehead is round
# and full, while the back falls away into the root of the tail.
const BODY := [
	Vector4(-.083, .108, .0004, .0004), Vector4(-.077, .111, .016, .019),
	Vector4(-.063, .118, .030, .034), Vector4(-.046, .124, .041, .045),
	Vector4(-.025, .131, .047, .048), Vector4(-.004, .139, .049, .047),
	Vector4(.014, .150, .047, .043), Vector4(.030, .158, .042, .040),
	Vector4(.046, .159, .041, .038), Vector4(.061, .155, .033, .033),
	Vector4(.072, .149, .021, .025), Vector4(.079, .148, .009, .013),
	Vector4(.081, .148, .0004, .0004),
]

var bark := Color("a65a30").srgb_to_linear()
var warm := Color("cf8546").srgb_to_linear()
var shade := Color("71371f").srgb_to_linear()
var cut := Color("e7bc77").srgb_to_linear()
var pale := Color("f2d497").srgb_to_linear()
var groove := Color("502717").srgb_to_linear()
var lip := Color("efb15f").srgb_to_linear()
var moss_low := Color("47572a").srgb_to_linear()
var moss_mid := Color("748c36").srgb_to_linear()
var moss_tip := Color("a9b957").srgb_to_linear()
var eye_dark := Color("302018").srgb_to_linear()
var eye_light := Color("ffe8b1").srgb_to_linear()

var _carving := SCULPT.Surface.new()
var _moss := SCULPT.Surface.new()
var _eyes := SCULPT.Surface.new()
var _shapes := SCULPT.new()


func build() -> Dictionary:
	_body()
	_bill()
	_tail()
	_wings()
	for side: float in [-1.0, 1.0]:
		_eye(side)
		_feet(side)
		_body_stroke(Vector2(.025, .180), Vector2(.061, .180), .0026, .0017, side)
		_body_stroke(Vector2(.028, .132), Vector2(.035, .138), .0004, .00065, side)
		_body_stroke(Vector2(.042, .130), Vector2(.050, .137), .0004, .00065, side)
	_moss_pad()
	return {
		"Moss": _moss.finish(_material(1)),
		"Carving": _carving.finish(_material(0)),
		"Eyes": _eyes.finish(_material(2)),
	}


func _material(kind: int) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SURFACE
	mat.set_shader_parameter(&"finish_kind", kind)
	return mat


## Cubic interpolation keeps the head and back part of the same surface.
static func _profile(t: float) -> Vector4:
	var scaled := clampf(t, 0.0, 1.0) * float(BODY.size() - 1)
	var i := mini(int(scaled), BODY.size() - 2)
	var f := scaled - float(i)
	var a: Vector4 = BODY[maxi(0, i - 1)]
	var b: Vector4 = BODY[i]
	var c: Vector4 = BODY[i + 1]
	var d: Vector4 = BODY[mini(BODY.size() - 1, i + 2)]
	return (b * 2.0 + (c - a) * f + (a * 2.0 - b * 5.0 + c * 4.0 - d) * f * f
		+ (-a + b * 3.0 - c * 3.0 + d) * f * f * f) * 0.5


static func _row(x: float) -> Vector4:
	var lo := 0.0
	var hi := 1.0
	for i in 16:
		var mid := (lo + hi) * 0.5
		if _profile(mid).x < x:
			lo = mid
		else:
			hi = mid
	return _profile((lo + hi) * 0.5)


static func _side_z(x: float, y: float) -> float:
	return _row_side_z(_row(x), y)


static func _row_side_z(row: Vector4, y: float) -> float:
	var h := (y - row.y) / maxf(.0001, row.z)
	return row.w * sqrt(maxf(0.0, 1.0 - h * h))


func _body() -> void:
	const ROWS := 52
	const SIDES := 40
	var last := -1
	for i in ROWS + 1:
		var t := float(i) / ROWS
		var row := _profile(t)
		var start := _carving.count
		# Put the texture seam underneath the belly.
		for j in SIDES + 1:
			var u := float(j) / SIDES
			var a := PI + TAU * u
			var y := row.y + cos(a) * row.z
			var z := sin(a) * row.w
			var crown := smoothstep(-.72, .86, cos(a))
			var tint := shade.lerp(bark, .58 + .36 * crown).lerp(warm, .32 * crown)
			# The pale cut wraps the breast and opens toward the front.
			var edge_y := .150 + .32 * (row.x - .050)
			var breast := (1.0 - smoothstep(edge_y - .0018, edge_y + .0018, y)) \
				* smoothstep(-.036, .025, row.x + .42 * (y - .115))
			var cut_edge := (1.0 - smoothstep(.0, .0025, absf(y - edge_y))) * breast
			tint = tint.lerp(cut.lerp(pale, .35 + .27 * crown), breast)
			tint = tint.lerp(shade, .25 * cut_edge)
			z *= 1.0 - .018 * cut_edge
			_carving.vertex(Vector3(row.x, y, z), Vector2(t, u), tint)
		if last >= 0:
			for j in SIDES:
				_carving.quad(last + j, start + j, start + j + 1, last + j + 1)
		last = start


func _bill() -> void:
	const SIDES := 16
	var last := -1
	for i in 17:
		var t := float(i) / 16.0
		var x := lerpf(.070, .115, t)
		var y := lerpf(.151, .1435, t) + .0020 * sin(PI * t)
		var taper := maxf(.006, pow(1.0 - t, .76))
		var start := _carving.count
		for j in SIDES + 1:
			var u := float(j) / SIDES
			var a := PI + TAU * u
			var c := cos(a)
			var p := Vector3(x, y + c * (.010 if c >= 0.0 else .007) * taper,
				sin(a) * .0115 * taper)
			var tint := cut.lerp(shade, .45) if c < 0.0 else shade.lerp(warm, .35 + .32 * c)
			var mouth := 1.0 - smoothstep(.0, .23, absf(c))
			_carving.vertex(p, Vector2(t * .42, u), tint.lerp(groove, .85 * mouth))
		if last >= 0:
			for j in SIDES:
				_carving.quad(last + j, start + j, start + j + 1, last + j + 1)
		last = start


func _tail() -> void:
	# The centre feather reaches highest. The side feathers fan slightly,
	# giving the tail thickness and a notched edge when seen from above.
	for fan: float in [-1.0, 1.0, 0.0]:
		var root := Vector3(-.063 + fan * .003, .109, fan * .006)
		var tip := Vector3(-.112 + fan * .012, .236 - absf(fan) * .012, fan * .016)
		var along := (tip - root).normalized()
		var across := Vector3(along.y, -along.x, 0.0).normalized()
		var last := -1
		const SIDES := 16
		for i in 25:
			var t := float(i) / 24.0
			var belly := maxf(.006, pow(maxf(0.0, sin(PI * t)), .65))
			var centre := root.lerp(tip, t) - Vector3.RIGHT * (.004 * sin(PI * t))
			var width := belly * lerpf(.008, .015, t)
			var start := _carving.count
			for j in SIDES + 1:
				var u := float(j) / SIDES
				var a := PI + TAU * u
				var across_fraction := cos(a)
				var p := centre + across * across_fraction * width + Vector3.BACK * sin(a) * belly * .0048
				var rib := 1.0 - smoothstep(.0, .34, absf(across_fraction))
				var score := pow(maxf(0.0, cos(TAU * (3.6 * t + absf(across_fraction) * .33))), 10.0)
				var tint := bark.lerp(warm, .19 + .26 * rib).lerp(shade, .25 * score)
				_carving.vertex(p, Vector2(t * .79, u), tint)
			if last >= 0:
				for j in SIDES:
					_carving.quad(last + j, start + j, start + j + 1, last + j + 1)
			last = start


static func _wing_centre(t: float) -> float:
	return .104 + .041 * t + .007 * sin(PI * t)


static func _wing_width(t: float) -> float:
	return .0195 * pow(maxf(.00001, sin(PI * t)), .72) * (.83 + .25 * t)


static func _wing_point(t: float, v: float, side: float, row: Vector4) -> Vector3:
	var x := lerpf(-.076, .014, t)
	var y := _wing_centre(t) + v * _wing_width(t)
	var swell := .0105 * pow(maxf(.0, sin(PI * t)), .70) * pow(maxf(.0, 1.0 - v * v), .65)
	return Vector3(x, y, side * (_row_side_z(row, y) + .00020 + swell))


static func _wing_xy(p: Vector2, side: float) -> Vector3:
	var t := clampf((p.x + .076) / .090, .001, .999)
	var v := clampf((p.y - _wing_centre(t)) / _wing_width(t), -.999, .999)
	return _wing_point(t, v, side, _row(lerpf(-.076, .014, t)))


func _wings() -> void:
	const ROWS := 36
	const COLS := 16
	for side: float in [-1.0, 1.0]:
		var last := -1
		for i in ROWS + 1:
			var t := float(i) / ROWS
			var row := _row(lerpf(-.076, .014, t))
			var start := _carving.count
			for j in COLS + 1:
				var v := 2.0 * float(j) / COLS - 1.0
				var p := _wing_point(t, v, side, row)
				var edge := smoothstep(.81, 1.0, absf(v))
				var tint := shade.lerp(bark, .43 + .32 * (1.0 - v * v)).lerp(groove, .60 * edge)
				_carving.vertex(p, Vector2(t * .72 + .17, .43 + v * .12), tint)
			if last >= 0:
				for j in COLS:
					if side > 0.0:
						_carving.quad(last + j, last + j + 1, start + j + 1, start + j)
					else:
						_carving.quad(last + j, start + j, start + j + 1, last + j + 1)
			last = start
		# The crossed cuts are the maker's small mark. A bright bevel catches
		# light along one edge of each dark incision.
		_wing_stroke(Vector2(-.035, .125), Vector2(-.016, .144), .0, .00255, side, .00055)
		_wing_stroke(Vector2(-.035, .143), Vector2(-.016, .125), .0, .00255, side, .00085)
		_wing_stroke(Vector2(-.069, .107), Vector2(-.037, .117), -.0013, .0015, side, .00055)
		_wing_stroke(Vector2(-.064, .117), Vector2(-.041, .136), -.0010, .0015, side, .00055)


## Fine V-shaped lines have a shadow, a warm cut edge and tapered ends.
func _stroke(a: Vector2, b: Vector2, bend: float, width: float, side: float,
		lift: float, wing: bool) -> void:
	var across := Vector2(-(b - a).y, (b - a).x).normalized()
	var offsets := [-1.0, -.48, .0, .48, 1.0]
	var heights := [.0, .00008, .00004, .00015, .0]
	var inks := [bark, groove, groove, lip, bark] if wing else [cut, shade, shade, pale, cut]
	var last := -1
	for i in 17:
		var t := float(i) / 16.0
		var p := a.lerp(b, t) + across * bend * sin(PI * t)
		var w := width * maxf(.008, pow(maxf(.0, sin(PI * t)), .56))
		var start := _carving.count
		for j in 5:
			var q := p + across * float(offsets[j]) * w
			var at: Vector3
			if wing:
				at = _wing_xy(q, side)
			else:
				at = Vector3(q.x, q.y, side * _side_z(q.x, q.y))
			at.z += side * (lift + float(heights[j]))
			_carving.vertex(at, Vector2((q.x + .1) * 6.5, (q.y - .09) * 12.0), inks[j])
		if last >= 0:
			for j in 4:
				if side > 0.0:
					_carving.quad(last + j, last + j + 1, start + j + 1, start + j)
				else:
					_carving.quad(last + j, start + j, start + j + 1, last + j + 1)
		last = start


func _wing_stroke(a: Vector2, b: Vector2, bend: float, width: float, side: float, lift: float) -> void:
	_stroke(a, b, bend, width, side, lift, true)


func _body_stroke(a: Vector2, b: Vector2, bend: float, width: float, side: float) -> void:
	_stroke(a, b, bend, width, side, .00028, false)


func _eye(side: float) -> void:
	var x := .046
	var y := .169
	var z := _side_z(x, y)
	var centre := Vector3(x, y, side * z)
	var step := .0001
	var dx := (_side_z(x + step, y) - _side_z(x - step, y)) / (2.0 * step)
	var dy := (_side_z(x, y + step) - _side_z(x, y - step)) / (2.0 * step)
	var normal := Vector3(-dx, -dy, side).normalized()
	var across := (Vector3.RIGHT - normal * normal.x).normalized()
	var up := (Vector3.UP - normal * normal.y - across * across.y).normalized()
	# A low bevel surrounds the darker inlay, with its outer edge buried in
	# the head. The bright speck is part of the carved eye.
	_eye_rings(_carving, centre, normal, across, up, [.0092, .0080, .0065, .0056],
		[-.0012, .0007, .00075, .00015], [bark, lip, shade, groove])
	_eye_rings(_eyes, centre, normal, across, up, [.0057, .0048, .0030, .0001],
		[.00018, .00065, .0010, .0011], [groove, eye_dark, eye_dark, eye_dark])
	var glint := centre + across * .00165 + up * .00215 + normal * .0013
	_eye_rings(_eyes, glint, normal, across, up, [.00195, .00138, .00008],
		[-.00010, .00006, .00010], [eye_dark, eye_light, eye_light])


func _eye_rings(out: SCULPT.Surface, centre: Vector3, normal: Vector3, across: Vector3,
		up: Vector3, radii: Array, depths: Array, tints: Array) -> void:
	const SIDES := 24
	var last := -1
	for i in radii.size():
		var start := out.count
		for j in SIDES:
			var a := TAU * float(j) / SIDES
			var p := centre + (across * cos(a) + up * sin(a)) * float(radii[i]) + normal * float(depths[i])
			out.vertex(p, Vector2(float(j) / SIDES, float(i) / radii.size()), tints[i])
		if last >= 0:
			for j in SIDES:
				var n := (j + 1) % SIDES
				out.quad(last + j, last + n, start + n, start + j)
		last = start


func _feet(side: float) -> void:
	var stride := side * .0055
	var ankle := Vector3(.004 + stride, .046, side * .020)
	_shapes.tube(_carving, [Vector3(-.003, .101, side * .020), Vector3(-.005, .075, side * .021), ankle],
		[.0057, .0042, .0038], shade.lerp(bark, .42), 8, 3, .06)
	_oval(_carving, Vector3(.009 + stride, .045, side * .020), Vector3(.015, .0055, .0075),
		shade.lerp(bark, .52), 14, 7)
	# Three shallow toe cuts on the wooden feet.
	for digit in [-1, 0, 1]:
		var end := Vector3(.022 + stride, .043, side * .020 + float(digit) * .004)
		_shapes.tube(_carving, [ankle + Vector3(.004, .001, 0.0), end.lerp(ankle, .30) + Vector3.UP * .001, end],
			[.0019, .0015, .0005], bark, 6, 2)


func _oval(out: SCULPT.Surface, at: Vector3, size: Vector3, tint: Color, sides: int, rings: int) -> void:
	var last := -1
	for i in rings + 1:
		var phi := .001 + (PI - .002) * float(i) / rings
		var start := out.count
		for j in sides:
			var a := TAU * float(j) / sides
			var p := at + Vector3(cos(a) * sin(phi) * size.x, cos(phi) * size.y, sin(a) * sin(phi) * size.z)
			out.vertex(p, Vector2(float(j) / sides, float(i) / rings), tint)
		if last >= 0:
			for j in sides:
				var n := (j + 1) % sides
				out.quad(last + j, last + n, start + n, start + j)
		last = start


## Pressed under the carving, fuller and slightly uneven around its rim.
static func _moss_point(r: float, a: float) -> Vector3:
	var wobble := 1.0 + .060 * sin(3.0 * a + .9) + .035 * cos(5.0 * a - .5)
	var x := cos(a) * .118 * r * wobble + .006 * r * r * sin(a + .6)
	var z := sin(a) * .083 * r * wobble
	var y := -.014 + .068 * pow(maxf(.0, 1.0 - r * r), .62)
	y += .007 * sin(4.0 * a + .8) * r * pow(maxf(.0, 1.0 - r), .60)
	y += .008 * exp(-pow((x + .065) / .035, 2.0) - pow((z + .023) / .035, 2.0))
	y -= .014 * exp(-pow(x / .063, 2.0) - pow(z / .045, 2.0))
	return Vector3(x, y, z)


func _moss_pad() -> void:
	const RINGS := 12
	const SIDES := 48
	var last := -1
	for i in RINGS + 1:
		var r := .0001 + .9999 * float(i) / RINGS
		var start := _moss.count
		for j in SIDES:
			var a := TAU * float(j) / SIDES
			var p := _moss_point(r, a)
			var shade_at := clampf((p.y + .012) / .066, 0.0, 1.0)
			var tint := moss_low.lerp(moss_mid, .28 + .65 * shade_at)
			tint = tint.lerp(moss_tip, .13 * shade_at * (.5 + .5 * sin(a * 3.0 + r * 4.0)))
			_moss.vertex(p, Vector2(p.x, p.z), tint)
		if last >= 0:
			for j in SIDES:
				var n := (j + 1) % SIDES
				_moss.quad(last + j, start + j, start + n, last + n)
		last = start
	# Sparse short fronds soften the edge without obscuring the pressed pad.
	for i in 8:
		var a := TAU * float(i) / 8.0 + .16 * sin(float(i) * 2.3)
		var r := .68 + .15 * (.5 + .5 * sin(float(i) * 2.7 + .4))
		var at := _moss_point(r, a) - Vector3.UP * .0015
		for j in 3:
			var turn := a + (float(j) - 1.0) * .83 + .18 * sin(float(i) * 3.1)
			var length := .010 + .005 * (.5 + .5 * sin(float(i * 3 + j) * 2.17))
			_moss_blade(at, turn, length)


func _moss_blade(at: Vector3, a: float, length: float) -> void:
	var dir := Vector3(cos(a), 0.0, sin(a))
	var across := Vector3(-sin(a), 0.0, cos(a))
	var last := -1
	for i in 7:
		var t := float(i) / 6.0
		var p := at + dir * length * (.12 * t + .52 * t * t) + Vector3.UP * length * t
		var w := length * .16 * maxf(.006, pow(maxf(.0, sin(PI * t)), .72))
		var tint := moss_low.lerp(moss_mid, .5 + .46 * t).lerp(moss_tip, .28 * t)
		var start := _moss.count
		_moss.vertex(p - across * w, Vector2(t, 0.0), tint)
		_moss.vertex(p + Vector3.UP * w * .34, Vector2(t, .5), tint.lerp(moss_tip, .14))
		_moss.vertex(p + across * w, Vector2(t, 1.0), tint)
		if last >= 0:
			_moss.quad(last, start, start + 1, last + 1)
			_moss.quad(last + 1, start + 1, start + 2, last + 2)
		last = start
