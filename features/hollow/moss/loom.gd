extends RefCounted
## Batch all of the fibres of one moving part in a single surface. A branch
## can still move without rebuilding its lichen, frayed end or bindings.
const FIBRE := preload("res://features/hollow/moss/fibre.gdshader")
var yarn := ShaderMaterial.new()
var spool := SurfaceTool.new()
var index := 0

func _init() -> void:
	yarn.shader = FIBRE
	begin()

func begin() -> void:
	spool.clear()
	spool.begin(Mesh.PRIMITIVE_TRIANGLES)
	spool.set_material(yarn)
	index = 0

func piece(host: Node3D, title: String) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = title
	spool.generate_normals()
	node.mesh = spool.commit()
	host.add_child(node)
	begin()
	return node

func _point(p: Vector3, c: Color) -> void:
	spool.set_color(c.srgb_to_linear())
	spool.add_vertex(p)
	index += 1

func _stitch(a: int, b: int, n: int) -> void:
	spool.add_index(a)
	spool.add_index(a + n)
	spool.add_index(b)
	spool.add_index(b)
	spool.add_index(a + n)
	spool.add_index(b + n)

func _row(ribs: int) -> void:
	var start := index - 2 * ribs
	for j in ribs:
		_stitch(start + j, start + (j + 1) % ribs, ribs)

func oval(center: Vector3, radius: Vector3, shadow: String, crown: String, twist := 0.0, rng := 0.0, ribs := 12) -> void:
	var rot := Basis(Vector3.BACK, twist)
	var rows := maxi(6, roundi(ribs * 0.61))
	var bottom := Color(shadow)
	var top := Color(crown)
	for i in rows + 1:
		var h := float(i) / rows
		var alpha := PI * h
		var strip := maxf(0.003, sin(alpha))
		for j in ribs:
			var a := TAU * j / ribs
			var moss := 1.0 + 0.058 * rng * sin(4.0 * a + 2.04 * i) + 0.044 * rng * sin(3.0 * a + 0.86 * i)
			var q := Vector3(cos(a) * strip * moss, -cos(alpha), sin(a) * strip * moss)
			_point(center + rot * (q * radius), bottom.lerp(top, h * (0.97 - 0.03 * sin(a * 3.0))))
		if i > 0:
			_row(ribs)

func cord(points: Array, widths: Array, dye: String, ribs := 7) -> void:
	var last := Vector3.RIGHT
	for i in points.size():
		var start: Vector3 = points[maxi(0, i-1)]
		var end: Vector3 = points[mini(points.size() - 1, i+1)]
		var tangent := (end - start).normalized()
		var across := last.slide(tangent).normalized()
		if across.is_zero_approx():
			across = Vector3.BACK.slide(tangent).normalized()
		var sideways := across.cross(tangent)
		last = across
		var r := float(widths[mini(i, widths.size() - 1)])
		for j in ribs:
			var a := TAU * j / ribs
			var offset := across * cos(a) + sideways * sin(a)
			_point(points[i] + offset * r, Color(dye).darkened(0.085 - 0.08 * cos(3.0 * a + i * 0.12)))
		if i:
			_row(ribs)

func loop(center: Vector3, x: Vector3, z: Vector3, radius: float, dye: String, sweep := TAU) -> void:
	var pts := []
	for i in 23:
		var a := sweep * float(i) / 22.0
		pts.append(center + x * cos(a) + z * sin(a))
	cord(pts, [radius], dye, 6)

func leaf(stem: Vector3, tip: Vector3, width: Vector3, rise: Vector3, colour: String, ribs := 4) -> void:
	# A rib in relief, a shallow folded lip and pairs of arcing veins.
	var points := []
	var dye := Color(colour)
	for i in 13:
		var u := float(i) / 12.0
		var arch := sin(PI * u)
		var at := stem.lerp(tip, u) + rise * arch
		points.append(at)
		for j in 7:
			var v := (j - 3.0) / 3.0
			var w := width * (0.013 + 0.987 * pow(maxf(0, arch), 0.72)) * v
			var fold := rise * arch * v * v * 0.36
			var rib := 0.043 * sin(28.0 * u - 0.16 * j)
			var tint := dye.lightened(0.12 * u * u + rib).darkened(0.17 * absf(v))
			if j == 3:
				tint = dye.lightened(0.18)
			_point(at + w - fold, tint)
		if i > 0:
			for j in 6:
				_stitch(index - 14 + j, index - 13 + j, 7)
	cord(points, [0.012, 0.010, 0.008, 0.006], dye.lightened(0.21).to_html(false), 5)
	for i in ribs:
		var k := 2 + i * 2
		var v := sin(PI * (k + 2) / 12.0)
		for sign_x: float in [-1.0, 1.0]:
			cord([points[k], points[k+1] + width * sign_x * v * 0.48 - rise * v * 0.06,
				points[k+2] + width * sign_x * v * 0.90 - rise * v * 0.28],
				[0.006, 0.005, 0.002], dye.lightened(0.15).to_html(false), 5)
