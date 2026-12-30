extends RefCounted
## A single asymmetric seed, batched in the flight view. +Y is up and the
## bottom of the husk is at the origin, which is also its contact point.

const HUSK := Color("ac7137")
const SHAFT := Color("e4b45f")
const DOWN := Color("f9dc8e")
const TIP := Color("fff0b0")

class Surface:
	var tool := SurfaceTool.new()
	var count := 0

	func _init() -> void:
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)

	func point(p: Vector3, colour: Color) -> int:
		tool.set_color(colour.srgb_to_linear())
		tool.add_vertex(p)
		count += 1
		return count - 1

	func quad(a: int, b: int, c: int, d: int) -> void:
		for i in [a, b, d, d, b, c]:
			tool.add_index(i)

	func tube(points: Array, widths: Array, colour: Color, sides := 4) -> void:
		var last := -1
		var right := Vector3.RIGHT
		for i in points.size():
			var tangent: Vector3 = (points[mini(i + 1, points.size() - 1)] - points[maxi(0, i - 1)]).normalized()
			right = (right - tangent * right.dot(tangent)).normalized()
			if right.length_squared() < 0.1:
				right = tangent.cross(Vector3.BACK).normalized()
			var up := tangent.cross(right).normalized()
			var start := count
			for j in sides:
				var a := TAU * float(j) / sides
				point(points[i] + (right * cos(a) + up * sin(a)) * float(widths[i]), colour)
			if last >= 0:
				for j in sides:
					var k := (j + 1) % sides
					quad(last + j, start + j, start + k, last + k)
			last = start

	func oval(at: Vector3, size: Vector3, colour: Color, tilt := Vector3.ZERO) -> void:
		var turn := Basis.from_euler(tilt)
		var last := -1
		const SIDES := 6
		for i in 5:
			var phi := 0.008 + (PI - 0.016) * float(i) / 4.0
			var start := count
			for j in SIDES:
				var a := TAU * float(j) / SIDES
				var p := Vector3(cos(a) * sin(phi) * size.x, cos(phi) * size.y, sin(a) * sin(phi) * size.z)
				point(at + turn * p, colour)
			if last >= 0:
				for j in SIDES:
					var k := (j + 1) % SIDES
					quad(last + j, last + k, start + k, start + j)
			last = start


static func build() -> ArrayMesh:
	var s := Surface.new()
	# A pointed husk, warm curved shaft, then an uneven umbrella of down.
	s.oval(Vector3(0, 0.017, 0), Vector3(0.009, 0.017, 0.008), HUSK, Vector3(0.03, 0, -0.10))
	s.tube([Vector3(0,0.026,0), Vector3(0.003,0.049,0), Vector3(0.008,0.073,0), Vector3(0.008,0.092,0)],
		[0.0026,0.0023,0.0019,0.0015], SHAFT, 5)
	for i in 7:
		var a := TAU * float(i) / 7.0 + 0.22 * sin(i * 2.1)
		var r := 0.040 + 0.013 * (0.5 + 0.5 * sin(i * 2.4))
		var dir := Vector3(cos(a), 0, sin(a))
		var root := Vector3(0.008, 0.088, 0)
		var mid := root + dir * r * 0.48 + Vector3.UP * (0.020 + 0.003 * cos(a))
		var end := root + dir * r + Vector3.UP * (0.017 + 0.009 * sin(a + 0.6))
		s.tube([root, mid, end], [0.0018,0.0015,0.0009], DOWN, 4)
		s.oval(end, Vector3(0.0046,0.0032,0.0036), TIP, Vector3(0, a, 0))
		if i % 2 == 0:
			var barb := mid + dir * r * 0.38 + Vector3.UP * 0.013
			s.tube([mid, barb], [0.0013,0.0007], TIP, 4)
	return s.tool.commit()
