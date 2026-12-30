extends RefCounted
## Soft, pressed-leaf satchel pieces in local metres. The single grass strap
## follows the torso from the pouch, over one shoulder and back around the hip.

const CRAFT := preload("res://features/hollow/glen/blooms/case_craft.gd")
const BOOK := preload("res://features/hollow/glen/seed_book.gd")
const SURFACE := preload("res://features/hollow/glen/blooms/satchel.gdshader")
const LEAF := 0.10
const GRASS := 0.30
const GOLD := 0.50
const THREAD := 0.75
const PAPER := 0.90
const DARK := Color("344429")
const SAGE := Color("658647")
const LIGHT := Color("becb65")
const EDGE := Color("6c783a")
const TWINE := Color("ceb164")
const GOLDEN := Color("d5a44c")
const DYES := [Color("dc785d"), Color("e4b64f"), Color("a08ad4"),
	Color("f0d59c"), Color("d878a7"), Color("86c8a5")]
const KINDS := ["seed", "parcel", "gift", "moss", "bark", "leaves", "brush"]

static var _material: ShaderMaterial
static var _cache: Dictionary = {}


static func material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = SURFACE
	return _material


static func _save(key: String, mesh: ArrayMesh) -> ArrayMesh:
	if _cache.size() >= 48:
		_cache.erase(_cache.keys()[0])
	_cache[key] = mesh
	return mesh


static func _signed_pow(x: float, power: float) -> float:
	return signf(x) * pow(absf(x), power)


static func _body_point(profile: Array, row: int, angle: float) -> Vector3:
	var p: Vector3 = profile[row]
	var ripple := 1.0 + 0.014 * sin(angle * 7.0 + p.y * 13.0) + 0.009 * sin(angle * 13.0)
	return Vector3(p.x * _signed_pow(cos(angle), 0.70) * ripple,
		p.y + 0.0018 * sin(angle * 3.0 + 0.4), p.z * _signed_pow(sin(angle), 0.70) * ripple)


static func body() -> ArrayMesh:
	if _cache.has("body"):
		return _cache["body"]
	var c := CRAFT.new()
	# Half-width, height and half-depth describe the outer shell, the rolled
	# mouth and the darker lining in one continuous surface.
	var profile: Array[Vector3] = [Vector3(0.001, -0.185, 0.001), Vector3(0.105, -0.184, 0.050),
		Vector3(0.158, -0.174, 0.070), Vector3(0.188, -0.144, 0.086),
		Vector3(0.200, -0.080, 0.094), Vector3(0.197, 0.025, 0.091),
		Vector3(0.183, 0.102, 0.082), Vector3(0.174, 0.139, 0.073),
		Vector3(0.171, 0.151, 0.070), Vector3(0.163, 0.153, 0.062),
		Vector3(0.157, 0.145, 0.056), Vector3(0.158, 0.103, 0.058),
		Vector3(0.155, -0.087, 0.057), Vector3(0.115, -0.146, 0.038), Vector3(0.001, -0.149, 0.001)]
	var previous := -1
	for row in profile.size():
		var first := -1
		for j in 48:
			var a := TAU * j / 48.0
			var p := _body_point(profile, row, a)
			var along := _body_point(profile, mini(profile.size() - 1, row + 1), a) \
				- _body_point(profile, maxi(0, row - 1), a)
			var across := _body_point(profile, row, a + 0.001) - _body_point(profile, row, a - 0.001)
			var normal := along.cross(across).normalized()
			var value := clampf(0.35 + (p.y + 0.185) * 1.25 + 0.07 * sin(5.0 * a), 0.0, 1.0)
			var hue := DARK.lerp(SAGE, value)
			if row >= 10:
				hue = hue.lerp(Color("766b39"), 0.42)
			var id: int = c.point(p, normal, hue, LEAF)
			if j == 0:
				first = id
		if previous >= 0:
			c.join(previous, first, 48)
		previous = first
	# A folded lower seam with visible crossed grass stitches.
	var seam := []
	for j in 49:
		var a := TAU * j / 48.0
		seam.append(_body_point(profile, 3, a) + Vector3(cos(a), 0.0, sin(a)) * 0.0015)
	c.tube(seam, [0.0025], EDGE, GRASS, 6)
	for j in 32:
		var a := TAU * (j + 0.5) / 32.0
		var p := _body_point(profile, 3, a) + Vector3(cos(a), 0, sin(a)) * 0.002
		var side := Vector3(-sin(a), 0, cos(a)) * 0.0045
		c.tube([p - side - Vector3.UP * 0.003, p + side + Vector3.UP * 0.004],
			[0.0011], TWINE, THREAD, 4)
	# The lip rolls over a darker leather lining. Twin strands and the
	# hitch at each end stay visible when the leaf opens.
	for rim in 2:
		var roll := []
		for j in 65:
			var a := TAU*j/64.0
			roll.append(_body_point(profile,8 if rim else 7,a)+Vector3(cos(a),.1,sin(a))*.002)
		c.tube(roll,[.0034 if rim else .0018],LIGHT if rim else EDGE.darkened(.29),GRASS,6)
	for i in 18:
		var a := -PI + PI*(i+.5)/18.0
		var raw := _body_point(profile,7,a)
		var out := Vector3(cos(a),0,sin(a))*.004
		var near := raw+out
		var diag := Vector3(-sin(a),.55,cos(a))*.006
		c.tube([near-diag,near+diag],[.0016],Color("ffd082"),THREAD,5)
	# Hand-embroidered strawberry sprig sewn across the belly. Low relief so
	# it still reads as stitching beside a real berry.
	var vine := []
	for i in 17:
		var t := i/16.0
		vine.append(Vector3(-.106+.205*t,-.126+.085*t+.009*sin(TAU*t),-.095-.005*sin(PI*t)))
	c.tube(vine,[.0027],Color("d7cf77"),THREAD,6)
	for j in [3,6,9,12,14]:
		var start: Vector3 = vine[j]
		var angle := (-.92 if j%2==0 else 1.10)+.48
		var end := start+Vector3(cos(angle)*.027,sin(angle)*.027,-.003)
		c.oval(start.lerp(end,.55),Vector3(.022,.009,.003),Color("c5d17a") if j%2 else Color("97bb61"),THREAD,Basis(Vector3.BACK,angle))
		c.tube([start+Vector3.FORWARD*.004,end+Vector3.FORWARD*.004],[.0011],Color("ffe097"),THREAD,4)
	for j in [5,11]:
		var bud: Vector3 = vine[j]+Vector3(.0,.025 if j==5 else -.025,-.004)
		var hue := Color("faab85") if j==5 else Color("ffe1a6")
		c.tube([vine[j],bud],[.002],TWINE,THREAD,4)
		for i in 5:
			var a := TAU*i/5.0+.14
			c.oval(bud+Vector3(cos(a),sin(a),-.03)*.013,Vector3(.011,.0065,.003),hue,THREAD,Basis(Vector3.BACK,a))
		c.oval(bud+Vector3.FORWARD*.004,Vector3(.008,.008,.003),GOLDEN,GOLD)
	return _save("body", c.finish())


static func _flap_point(t: float, s: float, back := false) -> Vector3:
	var arch := maxf(0.0, sin(PI * t))
	var width := 0.173 * (1.0 + 0.065 * arch) * (0.012 + sqrt(maxf(0.0, 1.0 - smoothstep(0.48, 1.0, t))))
	var thickness := 0.0035 * sqrt(maxf(0.02, 1.0 - s * s)) * (1.0 if back else -1.0)
	return Vector3(width * s, -0.207 * t + 0.012 * (1.0 - s * s) * arch,
		-0.151 * smoothstep(0.0, 0.42, t) - 0.012 * (1.0 - s * s) * arch + thickness)


static func flap() -> ArrayMesh:
	if _cache.has("flap"):
		return _cache["flap"]
	var c := CRAFT.new()
	var skins: Array[PackedInt32Array] = []
	for back in [false, true]:
		var ids := PackedInt32Array()
		for row in 23:
			var t := float(row) / 22.0
			for j in 13:
				var s := float(j) / 6.0 - 1.0
				var p := _flap_point(t, s, back)
				var along := _flap_point(minf(1.0, t + 0.001), s, back) - _flap_point(maxf(0.0, t - 0.001), s, back)
				var across := _flap_point(t, minf(1.0, s + 0.001), back) - _flap_point(t, maxf(-1.0, s - 0.001), back)
				var normal := across.cross(along).normalized() * (-1.0 if back else 1.0)
				var hue := DARK.lerp(LIGHT, 0.35 + 0.27 * (1.0 - absf(s)) + 0.14 * t)
				if back:
					hue = hue.lerp(Color("a79a55"), 0.35)
				ids.append(c.point(p, normal, hue, LEAF))
				if row > 0 and j > 0:
					var k := row * 13 + j
					var a := ids[k - 14]
					var b := ids[k - 1]
					var d := ids[k - 13]
					var e := ids[k]
					if back:
						c.triangle(a, d, b)
						c.triangle(b, d, e)
					else:
						c.triangle(a, b, d)
						c.triangle(b, e, d)
		skins.append(ids)
	# The leaf's rolled edge joins the two skins and carries crossed stitches.
	for side in 2:
		var edge := []
		for i in 23:
			var t := float(i) / 22.0
			edge.append(_flap_point(t, -1.0 if side == 0 else 1.0))
			if i > 0:
				var a := (i - 1) * 13 + (0 if side == 0 else 12)
				var b := i * 13 + (0 if side == 0 else 12)
				c.triangle(skins[0][a], skins[1][a], skins[0][b])
				c.triangle(skins[0][b], skins[1][a], skins[1][b])
		c.tube(edge, [0.0026], EDGE.lerp(TWINE, 0.30), GRASS, 6)
		for i in range(2, 21, 2):
			var t := float(i) / 22.0
			var sign_value := -1.0 if side == 0 else 1.0
			var a := _flap_point(t - 0.018, sign_value * 0.90) + Vector3.FORWARD * 0.001
			var b := _flap_point(t + 0.018, sign_value * 0.98) + Vector3.FORWARD * 0.001
			c.tube([a, b], [0.0011], TWINE, THREAD, 4)
	# Embossed midrib and veins, with a few visible woven strands.
	var midrib := []
	for i in 17:
		midrib.append(_flap_point(0.03 + i * 0.057, 0.0) + Vector3.FORWARD * 0.001)
	c.tube(midrib, [0.0019], LIGHT, GRASS, 6)
	for i in 5:
		var t := 0.13 + i * 0.145
		for sign_value in [-1.0, 1.0]:
			var vein := []
			for j in 6:
				var u := float(j) / 5.0
				vein.append(_flap_point(minf(0.98, t + u * 0.14), sign_value * u * 0.84)
					+ Vector3.FORWARD * 0.001)
			c.tube(vein, [0.0010, 0.0009, 0.0008, 0.0007, 0.0006, 0.0003], LIGHT.lerp(SAGE, 0.38), GRASS, 4)
	# Small coral petal embroidery sits to one side of the central vein.
	var flower := _flap_point(0.48, -0.54) + Vector3.FORWARD * 0.003
	for i in 5:
		var a := TAU * i / 5.0
		var p := flower + Vector3(cos(a), sin(a), 0.0) * 0.012
		c.oval(p, Vector3(0.006, 0.010, 0.0035), Color("f98870"), THREAD, Basis(Vector3.BACK, a - PI * 0.5))
	c.oval(flower + Vector3.FORWARD * 0.002, Vector3(0.005, 0.005, 0.003), GOLDEN, GOLD)
	# A tiny acorn clasp at the tip of the flap.
	var clasp := _flap_point(0.91, 0.0) + Vector3.FORWARD * 0.004
	c.oval(clasp, Vector3(0.012, 0.017, 0.008), Color("b6863f"), GOLD)
	c.oval(clasp + Vector3(0, 0.010, -0.001), Vector3(0.015, 0.008, 0.009), GOLDEN, GOLD)
	c.tube([clasp + Vector3(0.0, 0.015, 0.0), clasp + Vector3(-0.003, 0.022, 0.0)],
		[0.0025, 0.0018], TWINE, GRASS, 6)
	return _save("flap", c.finish())


static func _catmull(a: Vector3, b: Vector3, c: Vector3, d: Vector3, t: float) -> Vector3:
	return 0.5 * (2.0 * b + (-a + c) * t + (2.0 * a - 5.0 * b + 4.0 * c - d) * t * t
		+ (-a + 3.0 * b - 3.0 * c + d) * t * t * t)


static func _strap_frame(path: Array[Vector3], i: int) -> Array:
	var tangent := (path[mini(i + 1, path.size() - 1)] - path[maxi(0, i - 1)]).normalized()
	var out := Vector3(path[i].x, 0.0, path[i].z - 0.19).normalized()
	out += Vector3.UP * smoothstep(0.10, 0.21, path[i].y) * 1.8
	out = out.normalized()
	var side := out.cross(tangent).normalized()
	out = tangent.cross(side).normalized()
	return [side, out]


static func strap() -> ArrayMesh:
	if _cache.has("strap"):
		return _cache["strap"]
	var c := CRAFT.new()
	var knots: Array[Vector3] = [Vector3(-0.145, 0.125, 0.061), Vector3(-0.155, 0.192, 0.145),
		Vector3(-0.139, 0.177, 0.276), Vector3(-0.074, 0.093, 0.325),
		Vector3(0.022, -0.014, 0.339), Vector3(0.133, -0.125, 0.298),
		Vector3(0.207, -0.145, 0.177), Vector3(0.177, -0.118, 0.056)]
	var path: Array[Vector3] = []
	for i in knots.size() - 1:
		for j in 7:
			var t := float(j) / 7.0
			path.append(_catmull(knots[maxi(0, i - 1)], knots[i], knots[i + 1],
				knots[mini(knots.size() - 1, i + 2)], t))
	path.append(knots[knots.size() - 1])
	var previous := -1
	var edges := [[], []]
	for i in path.size():
		var frame := _strap_frame(path, i)
		var side: Vector3 = frame[0]
		var out: Vector3 = frame[1]
		var first := -1
		for j in 8:
			var a := TAU * j / 8.0
			var s := sin(a)
			var p := path[i] + side * 0.0185 * s + out * (0.0035 * cos(a) + 0.0018 * (1.0 - absf(s)))
			var n := (out * cos(a) + side * sin(a) * 0.30).normalized()
			var hue := EDGE.lerp(SAGE, 0.45 + 0.25 * cos(a))
			var id: int = c.point(p, n, hue, GRASS)
			if j == 0:
				first = id
		if previous >= 0:
			c.join(previous, first, 8)
		previous = first
		for edge in 2:
			var s := -0.81 if edge == 0 else 0.81
			edges[edge].append(path[i] + side * 0.0185 * s + out * 0.0031)
	for edge in edges:
		c.tube(edge, [0.0009], TWINE.lerp(EDGE, 0.42), GRASS, 4)
	# Twine bindings make the two joins legible at a glance.
	for end in [0, path.size() - 1]:
		var frame := _strap_frame(path, end)
		var side: Vector3 = frame[0]
		var out: Vector3 = frame[1]
		for j in 3:
			var at := path[end].lerp(path[2 if end == 0 else path.size() - 3], j * 0.22)
			c.loop(at, side * 0.020, out * 0.005, 0.0015, TWINE, THREAD)
	return _save("strap", c.finish())


static func pocket(sign_value: float) -> ArrayMesh:
	var key := "pocketLeft" if sign_value < 0.0 else "pocketRight"
	if _cache.has(key):
		return _cache[key]
	var c := CRAFT.new()
	var center := Vector3(sign_value * 0.019, -0.063, 0.0)
	c.oval(center, Vector3(0.040, 0.076, 0.065), EDGE.lerp(SAGE, 0.42), LEAF)
	# Rolled pocket mouth and a small overlapping leaf flap.
	c.loop(Vector3(center.x, -0.017, 0.0), Vector3(0.035, 0, 0), Vector3(0, 0, 0.057),
		0.0020, TWINE.lerp(EDGE, 0.40), GRASS)
	c.oval(Vector3(center.x + sign_value * 0.019, -0.034, 0.0), Vector3(0.025, 0.030, 0.057),
		SAGE.lerp(LIGHT, 0.18), LEAF)
	for j in 5:
		var z := -0.041 + j * 0.0205
		var p := Vector3(center.x + sign_value * 0.040, -0.035, z)
		c.tube([p + Vector3(0, -0.004, -0.003), p + Vector3(0, 0.004, 0.003)],
			[0.0011], TWINE, THREAD, 4)
	c.oval(Vector3(center.x + sign_value * 0.043, -0.050, 0.0), Vector3(0.005, 0.008, 0.006), GOLDEN, GOLD)
	return _save(key, c.finish())


static func roll() -> ArrayMesh:
	if _cache.has("roll"):
		return _cache["roll"]
	var c := CRAFT.new()
	var path := []
	var widths := []
	for i in 9:
		var t := float(i) / 8.0
		path.append(Vector3(lerpf(-0.148, 0.148, t), 0.0, 0.0))
		widths.append(0.032 + 0.003 * sin(PI * t))
	c.tube(path, widths, SAGE, LEAF, 14)
	for x in [-0.146, 0.146]:
		c.oval(Vector3(x, 0, 0), Vector3(0.003, 0.029, 0.029), LIGHT.lerp(EDGE, 0.35), LEAF)
	for x in [-0.088, 0.088]:
		for j in 3:
			c.loop(Vector3(x + j * 0.004, 0, 0), Vector3(0, 0.035, 0), Vector3(0, 0, 0.035),
				0.0018, TWINE, GRASS)
	return _save("roll", c.finish())


static func _tiny_leaf(c: CRAFT, base: Vector3, tip: Vector3, width: float, hue: Color) -> void:
	var axis := (tip - base).normalized()
	var side := Vector3.FORWARD.cross(axis).normalized()
	var mid := base.lerp(tip, 0.52) + Vector3.FORWARD * 0.0025
	var left := base.lerp(tip, 0.47) + side * width
	var right := base.lerp(tip, 0.47) - side * width
	c.face(base, left, mid, hue.darkened(0.17), LEAF)
	c.face(left, tip, mid, hue, LEAF)
	c.face(base, mid, right, hue, LEAF)
	c.face(mid, tip, right, hue.lightened(0.12), LEAF)
	c.tube([base + Vector3.FORWARD * 0.0008, mid + Vector3.FORWARD * 0.0008,
		tip + Vector3.FORWARD * 0.0008], [0.0009, 0.0006, 0.0002], TWINE.lerp(hue, 0.40), GRASS, 4)


static func supply(kind: String, code: String) -> ArrayMesh:
	if kind not in KINDS:
		return null
	var line := code if BOOK.valid(code) else "0000"
	var key := "supply/" + kind + "/" + line
	if _cache.has(key):
		return _cache[key]
	var c := CRAFT.new()
	var dye: Color = DYES[BOOK.gene(line, BOOK.MARKS)]
	match kind:
		"seed":
			# An upright folded envelope, its little wax seal facing outward.
			c.box(Vector3.ZERO, Vector3(0.065, 0.098, 0.014), 0.005, Color("c79e65"), PAPER)
			var a := Vector3(-0.029, 0.044, -0.0078)
			var b := Vector3(0.029, 0.044, -0.0078)
			var tip := Vector3(0.0, 0.001, -0.0090)
			c.face(a, b, tip, Color("e3bf82"), PAPER)
			c.tube([a, tip, b], [0.0008], Color("947247"), THREAD, 4)
			c.oval(tip + Vector3.FORWARD * 0.002, Vector3(0.007, 0.008, 0.003), dye, GOLD)
		"parcel", "gift":
			c.box(Vector3.ZERO, Vector3(0.067, 0.079, 0.025), 0.008, Color("be985e"), PAPER)
			c.box(Vector3(0.0, 0.004, -0.009), Vector3(0.061, 0.068, 0.009), 0.004,
				Color("dfb97c"), PAPER)
			c.tube([Vector3(0, -0.040, -0.010), Vector3(0, -0.035, -0.015), Vector3(0, 0.034, -0.015),
				Vector3(0, 0.040, -0.010)], [0.0017], TWINE, GRASS, 5)
			c.tube([Vector3(-0.034, 0, 0), Vector3(-0.030, 0, -0.016), Vector3(0.030, 0, -0.016),
				Vector3(0.034, 0, 0)], [0.0017], dye, THREAD, 5)
			c.oval(Vector3(0, 0, -0.017), Vector3(0.007, 0.007, 0.003), dye, GOLD)
		"moss":
			for i in 5:
				var p := Vector3(0.016 * sin(i * 2.4), -0.023 + i * 0.010, -0.002 * (i % 2))
				c.oval(p, Vector3(0.022, 0.019, 0.012), Color("87935a").lerp(Color("bfc69a"), (i % 3) * 0.20), LEAF)
		"bark":
			for i in 3:
				var x := (i - 1) * 0.012
				c.tube([Vector3(x - 0.006, -0.040, 0.0), Vector3(x + 0.004, 0.0, -0.006),
					Vector3(x + 0.010, 0.040, 0.0)], [0.007, 0.009, 0.006], Color("986c40"), LEAF, 6)
		"leaves":
			for i in 3:
				var tip := Vector3((i - 1) * 0.025, 0.036 - absf(i - 1) * 0.013, -0.004 * i)
				_tiny_leaf(c, Vector3(0, -0.042, 0.0), tip, 0.012, SAGE.lerp(LIGHT, i * 0.12))
		"brush":
			c.tube([Vector3(-0.007, -0.045, 0.0), Vector3(0.002, -0.003, 0.0), Vector3(0.004, 0.010, 0.0)],
				[0.0035, 0.004, 0.003], Color("8a6338"), LEAF, 7)
			for i in 5:
				c.tube([Vector3(0.004, 0.008, 0), Vector3(0.004 + (i - 2) * 0.003, 0.027, -0.001),
					Vector3(0.004 + (i - 2) * 0.004, 0.044, 0)], [0.002, 0.0018, 0.0005], TWINE, THREAD, 4)
	return _save(key, c.finish())
