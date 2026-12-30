extends Node3D
## A clipping of woven cloth and one pressed petal, caught in the front of the
## moss cradle. Mount at the same origin as lining.gd. Neither occupies the cup.

const LINING := preload("res://features/hollow/immersion/nesting/lining.gd")
const WOVEN := preload("res://features/hollow/workshop/woven.gd")
const BOOK := preload("res://features/hollow/glen/seed_book.gd")
const BASE: Vector3 = LINING.BASE
const RADII: Vector2 = LINING.RADII

# The petal colours follow the seed book's pressed colour studies.
const DARKS := [Color("b84d3d"), Color("aa691d"), Color("74549c"), Color("a77f47"),
	Color("a44873"), Color("438365")]
const LIGHTS := [Color("f6a484"), Color("f3c66b"), Color("c5a7e0"), Color("f6e4bd"),
	Color("ed9cbf"), Color("a9d2a2")]
const FLAX := Color("b99b60")
const FLAX_LIGHT := Color("dfc688")

var _cloth: MeshInstance3D
var _petal: MeshInstance3D
var _material: StandardMaterial3D
var _cloth_stage := 0
var _cloth_code := -1
var _petal_stage := 0
var _petal_code := ""

## Clockwise triangles are front-facing in Godot. Check winding against the
## supplied outward normal so curved strips and small tubes stay consistent.
class MeshBuilder:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	var indices := PackedInt32Array()

	func vertex(p: Vector3, n: Vector3, c: Color) -> int:
		var index := points.size()
		points.append(p)
		normals.append(n.normalized())
		colours.append(c)
		return index

	func triangle(a: int, b: int, c: int) -> void:
		var cross := (points[b] - points[a]).cross(points[c] - points[a])
		if cross.dot(normals[a] + normals[b] + normals[c]) > 0.0:
			indices.append_array(PackedInt32Array([a, c, b]))
		else:
			indices.append_array(PackedInt32Array([a, b, c]))

	func grid(first: int, rows: int, columns: int) -> void:
		for row in rows:
			for col in columns:
				var a := first + row * (columns + 1) + col
				var b := a + columns + 1
				triangle(a, b, a + 1)
				triangle(a + 1, b, b + 1)

	func tube(path: PackedVector3Array, widths: PackedFloat32Array, low: Color, high: Color, sides := 5) -> void:
		var first := points.size()
		for i in path.size():
			var tangent := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
			var axis := Vector3.UP if absf(tangent.y) < 0.88 else Vector3.RIGHT
			var u := tangent.cross(axis).normalized()
			var v := tangent.cross(u).normalized()
			for j in sides + 1:
				var a := TAU * float(j) / sides
				var n := u * cos(a) + v * sin(a)
				vertex(path[i] + n * widths[i], n, low.lerp(high, 0.5 + 0.35 * cos(a)))
		grid(first, path.size() - 1, sides)

	func mesh() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colours
		arrays[Mesh.ARRAY_INDEX] = indices
		var result := ArrayMesh.new()
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return result

func setup() -> void:
	if _cloth != null:
		return
	_material = StandardMaterial3D.new()
	_material.vertex_color_use_as_albedo = true
	_material.vertex_color_is_srgb = true
	_material.roughness = 0.91
	_material.metallic_specular = 0.13
	_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_cloth = _instance("Cloth")
	_petal = _instance("Petal")

func _instance(label: String) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = label
	node.material_override = _material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visible = false
	add_child(node)
	return node

## Invalid inputs are treated as absent. The two keepsakes are independent.
## A stage of zero hides both, even when their codes are valid.
func dress(stage: int, cloth: int, flower: String) -> void:
	setup()
	var safe_stage := stage if stage >= 1 and stage <= 3 else 0
	var cloth_code := cloth if cloth >= 0 and cloth < WOVEN.CODE_COUNT else -1
	var petal_code := flower if BOOK.valid(flower) else ""
	_cloth.visible = safe_stage > 0 and cloth_code >= 0
	_petal.visible = safe_stage > 0 and not petal_code.is_empty()
	if _cloth.visible and (safe_stage != _cloth_stage or cloth_code != _cloth_code):
		_cloth.mesh = _cloth_mesh(safe_stage, cloth_code)
		_cloth_stage = safe_stage
		_cloth_code = cloth_code
	if _petal.visible and (safe_stage != _petal_stage or petal_code != _petal_code):
		_petal.mesh = _petal_mesh(safe_stage, petal_code)
		_petal_stage = safe_stage
		_petal_code = petal_code

## The tiny binding holds the clipping still. No motion is needed at this scale.
func advance(_t: float, _breeze: float) -> void:
	pass

## The same irregular coordinates as lining.gd, with a separate radial section
## for the cloth to roll over the brow instead of lying beneath its moss tufts.
func _section(a: float, r: float, level: float, stage: int) -> Vector3:
	var height := 0.105 if stage == 1 else (0.190 if stage == 2 else 0.235)
	var wave := 1.0 + 0.080 * sin(3.0*a + 0.7) + 0.055 * cos(5.0*a - 0.8) + 0.025 * sin(9.0*a)
	var x := RADII.x*r*wave*cos(a) + 0.027*r*r*sin(a + 0.3)
	var z := RADII.y*r*wave*sin(a)
	var lip := r*r*(0.019*cos(a - 0.5) + 0.012*sin(3.0*a + 0.6))
	return BASE + Vector3(x, height*level + lip*level, z)

func _curve(a: float, b: float, c: float, d: float, t: float) -> float:
	var s := 1.0 - t
	return s*s*s*a + 3.0*s*s*t*b + 3.0*s*t*t*c + t*t*t*d

func _cloth_surface(u: float, v: float, stage: int) -> Vector3:
	# The tucked end lies in the rim. The free cut rolls over it and hangs
	# asymmetrically, with a broad soft fold rather than a straight band.
	var travel := v*(0.80 + 0.18*u + 0.025*sin(PI*u))
	var a := -1.97 + (u - 0.5)*0.77 + (travel - 0.5)*0.09
	var start_r := 0.75 if stage == 1 else 0.80
	var start_y := 0.77 if stage == 1 else 0.96
	var r := _curve(start_r, 1.42, 1.31, 1.18, travel)
	r += 0.028*sin(PI*travel)*(0.5 + 0.5*cos(TAU*(1.35*u + 0.18*travel)))
	var level := _curve(start_y, 1.55, 0.68, 0.29, travel)
	return _section(a, r, level, stage)

func _cloth_normal(u: float, v: float, stage: int) -> Vector3:
	var across := _cloth_surface(u + 0.001, v, stage) - _cloth_surface(u - 0.001, v, stage)
	var down := _cloth_surface(u, v + 0.001, stage) - _cloth_surface(u, v - 0.001, stage)
	return across.cross(down).normalized()

func _cloth_at(u: float, v: float, stage: int, lift := 0.0) -> Vector3:
	return _cloth_surface(u, v, stage) + _cloth_normal(u, v, stage)*lift

func _cloth_mesh(stage: int, code: int) -> ArrayMesh:
	var form := MeshBuilder.new()
	var palette: Array = WOVEN.COLOURS[WOVEN.dye_of(code)]
	var pattern := WOVEN.pattern_of(code)
	# A continuous woven ground reads as cloth at the viewing distance. The
	# threads vary gently within one dye, rather than alternating bright blocks.
	var body: Color = palette[0].lerp(palette[3], 0.28)
	for row in 17:
		var v := float(row)/16.0
		for col in 25:
			var u := float(col)/24.0
			var i := mini(floori(u*8.0), 7)
			var j := mini(floori(v*8.0), 7)
			var crossing := 1.0 if WOVEN.over(i, j, pattern) else -1.0
			var nap := 0.026*cos(TAU*8.0*u) + 0.024*cos(TAU*8.0*v) + 0.076*crossing
			var tone := body.lightened(maxf(0.0, nap)).darkened(maxf(0.0, -nap))
			form.vertex(_cloth_at(u, v, stage), _cloth_normal(u, v, stage), tone)
	form.grid(0, 16, 24)
	# Fine warp and weft catch the light without changing the silhouette.
	for direction in 2:
		for strand in 4:
			var first := form.points.size()
			for step in 17:
				var t := float(step)/16.0
				for edge in 2:
					var cross := (float(strand)*2.0 + 0.5 + (float(edge) - 0.5)*.072)/8.0
					var u := cross if direction == 0 else t
					var v := t if direction == 0 else cross
					form.vertex(_cloth_at(u, v, stage, 0.0015), _cloth_normal(u, v, stage),
						body.lerp(palette[1], .16 if direction == 0 else .085))
			form.grid(first, 16, 1)
	_cloth_corner(form, stage, body, palette[1])
	if pattern == 3:
		_acorn_stitches(form, stage, palette)
	# A few uneven fibres at the cut edge soften its silhouette.
	for i in 5:
		var u := (float(i) + 0.5) / 5.0
		var path := PackedVector3Array()
		var width := PackedFloat32Array()
		for j in 4:
			var t := float(j) / 3.0
			path.append(_cloth_at(u + 0.012*t*sin(i*2.3), 0.99 + t*(0.045 + 0.025*sin(i*1.7)), stage, 0.001))
			width.append(lerpf(0.0016, 0.00035, t))
		form.tube(path, width, body, palette[1])
	# Two separate stitches pass through the tucked upper edge into the moss.
	for turn in 2:
		var path := PackedVector3Array()
		var width := PackedFloat32Array()
		for j in 9:
			var t := float(j) / 8.0
			var u := 0.20 + float(turn)*0.58 + 0.045*(t - 0.5)
			var v := lerpf(.15,.47,t)
			path.append(_cloth_at(u, v, stage, -0.003 + 0.010*sin(PI*t)))
			width.append(.0045)
		form.tube(path, width, FLAX, FLAX_LIGHT)
	return form.mesh()

## The turned corner is a small second layer with a rounded fold, attached to
## the main scrap along the diagonal. Both share the same curved cloth surface.
func _cloth_corner(form: MeshBuilder, stage: int, body: Color, light: Color) -> void:
	var a := Vector2(0.58, 0.99)
	var b := Vector2(0.99, 0.58)
	var tip := Vector2(0.99, 0.99)
	var first := form.points.size()
	for row in 5:
		var s := float(row)/4.0
		for col in 7:
			var t := float(col)/6.0
			var uv := a.lerp(b, t).lerp(tip, s*0.985)
			var lift := 0.0025 + 0.011*sin(PI*s)*sin(PI*t)
			form.vertex(_cloth_at(uv.x, uv.y, stage, lift), _cloth_normal(uv.x, uv.y, stage),
				body.lerp(light, 0.13 + 0.10*s))
	form.grid(first, 4, 6)

## The supplementary weft makes the workshop's acorn. Each float sinks back
## into the ground cloth at both ends. The two little satin prints use the
## same track and pad coordinates as the finished workshop cloth.
func _acorn_stitches(form: MeshBuilder, stage: int, palette: Array) -> void:
	for row in WOVEN.COUNT:
		var col := 0
		while col < WOVEN.COUNT:
			if not WOVEN.acorn(col, row):
				col += 1
				continue
			var first_col := col
			while col < WOVEN.COUNT and WOVEN.acorn(col, row):
				col += 1
			var first := form.points.size()
			var steps := (col - first_col)*2 + 2
			var tone: Color = palette[2] if row == 4 else (palette[3] if row < 4 else palette[1])
			for step in steps + 1:
				var t := float(step) / float(steps)
				var u := lerpf((float(first_col) - 0.06)/float(WOVEN.COUNT),
						(float(col) + 0.06)/float(WOVEN.COUNT), t)
				var lift := lerpf(-0.003, 0.006, smoothstep(0.0, 0.19, minf(t, 1.0 - t)))
				for side in 3:
					var s := float(side - 1)
					var v := (float(row) + 0.5 + s*0.34)/float(WOVEN.COUNT)
					var n := _cloth_normal(u, v, stage)
					form.vertex(_cloth_at(u, v, stage, lift + 0.001*(1.0 - s*s)), n,
						tone.darkened(0.06*absf(s)))
			form.grid(first, steps, 2)
	for track: Vector3 in WOVEN.TRACKS:
		for pad: Vector4 in WOVEN.PADS:
			var centre := Vector2(track.x, track.y) + Vector2(pad.x, pad.y).rotated(track.z)
			var first := form.points.size()
			for ring in 3:
				var radius: float = [0.015, 0.72, 1.0][ring]
				var lift: float = [0.008, 0.007, 0.0005][ring]
				for side in 7:
					var direction := Vector2.from_angle(TAU * float(side)/6.0)
					var uv := Vector2.ONE*0.5 + centre + (Vector2(pad.z, pad.w)*direction*radius).rotated(track.z)
					var n := _cloth_normal(uv.x, uv.y, stage)
					var tone: Color = WOVEN.THREAD.lerp(palette[2], [0.06, 0.15, 0.90][ring])
					form.vertex(_cloth_at(uv.x, uv.y, stage, lift), n, tone)
			form.grid(first, 2, 6)

func _petal_at(u: float, v: float, stage: int, code: String) -> Vector3:
	# The base is tucked into the brow. The broad blade cups toward the light,
	# then turns back up at its free tip, clear of the woven stems below.
	var t := clampf(v, 0.0, 1.0)
	var width := pow(maxf(0.012, sin(PI*pow(t, 0.72))), 0.64)
	var shape := BOOK.gene(code, BOOK.SHAPE)
	var a := -1.17 + (u - 0.5)*(0.43 + 0.014*shape)*width + (t - 0.5)*0.11
	var start_r := 0.75 if stage == 1 else 0.80
	var start_y := 0.77 if stage == 1 else 0.96
	var edge := pow(absf(2.0*u - 1.0), 2.0)
	var curl := smoothstep(0.72, 1.0, t)
	var r := _curve(start_r, 1.44, 1.26, 1.22, t) + 0.08*curl + width*(0.035*edge + 0.012*(1.0 - edge))
	var level := _curve(start_y, 1.55, 0.57, 0.27, t) + 0.36*curl
	return _section(a, r, level, stage)

func _petal_normal(u: float, v: float, stage: int, code: String) -> Vector3:
	var across := _petal_at(u + 0.001, v, stage, code) - _petal_at(u - 0.001, v, stage, code)
	var down := _petal_at(u, v + 0.001, stage, code) - _petal_at(u, v - 0.001, stage, code)
	return across.cross(down).normalized()

func _petal_mesh(stage: int, code: String) -> ArrayMesh:
	var form := MeshBuilder.new()
	var mark := BOOK.gene(code, BOOK.MARKS)
	var dark: Color = DARKS[mark]
	var light: Color = LIGHTS[mark]
	for row in 13:
		var v := float(row) / 12.0
		for col in 7:
			var u := float(col) / 6.0
			var n := _petal_normal(u, v, stage, code)
			var tint := clampf(0.30 + 0.52*(1.0 - v) + 0.18*pow(absf(2.0*u - 1.0), 2.0), 0.0, 1.0)
			form.vertex(_petal_at(u, v, stage, code), n, dark.lerp(light, tint))
	form.grid(0, 12, 6)
	# A fine midrib and shorter branching veins lie on the petal itself.
	for vein in 7:
		var path := PackedVector3Array()
		var widths := PackedFloat32Array()
		for j in 5:
			var t := float(j) / 4.0
			var v := lerpf(0.89, 0.10, t) if vein == 0 else lerpf(0.78 - 0.17*floori(float(vein - 1)/2.0), 0.39 - 0.12*floori(float(vein - 1)/2.0), t)
			var side := -1.0 if vein % 2 == 0 else 1.0
			var u := 0.5 if vein == 0 else 0.5 + side*0.39*sin(PI*t*0.5)
			var p := _petal_at(u, v, stage, code)
			p += _petal_normal(u, v, stage, code)*0.0009
			path.append(p)
			widths.append(lerpf(.00192 if vein==0 else .00121,.00034,t))
		form.tube(path, widths, dark.lerp(light, 0.43), light, 4)
	return form.mesh()
