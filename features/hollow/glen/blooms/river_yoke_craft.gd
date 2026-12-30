extends RefCounted
## A woven twig tray, with removable pots made by the raft's own pottery craft.
## All dimensions are metres in the yoke's frame, +Z away from the carrier.

const C := preload("res://features/hollow/glen/blooms/case_craft.gd")
const RAFT := preload("res://features/hollow/glen/blooms/raft_craft.gd")
const BARK := Color("765536")
const TWIG := Color("a9854e")
const CUT := Color("d4ad70")
const FLAX := Color("c19b58")
const PAD := Color("819369")

static func _curve(a: Vector3, b: Vector3, c: Vector3, d: Vector3, count := 10) -> Array[Vector3]:
	var path: Array[Vector3] = []
	for i in range(count + 1):
		path.append(a.bezier_interpolate(b, c, d, float(i) / count))
	return path

static func _wrap(c: C, at: Vector3, along: Vector3, radius: float) -> void:
	var axis := along.normalized()
	var across := Vector3.UP.cross(axis).normalized()
	var path: Array[Vector3] = []
	for i in range(31):
		var t := float(i) / 30.0
		var a := TAU * 3.0 * t
		path.append(at + axis * lerpf(-0.008, 0.008, t) +
			across * radius * cos(a) + Vector3.UP * radius * sin(a))
	c.tube(path, [0.0017], FLAX, C.PAPER, 5)

static func tray(_count: int, seats: Array[Vector3]) -> ArrayMesh:
	var c := C.new()
	# A slightly irregular bent perimeter, with rounded and bound corners.
	var rim: Array[Vector3] = []
	var corners := [Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)]
	for corner in range(4):
		var sign: Vector2 = corners[corner]
		var center := Vector2(sign.x * 0.205, sign.y * 0.125)
		for j in range(7):
			var a := (float(corner) + float(j) / 6.0) * PI * 0.5
			rim.append(Vector3(center.x + 0.028 * cos(a), -0.006 + 0.0015 * sin(a * 2.0),
				center.y + 0.028 * sin(a)))
	rim.append(rim[0])
	c.tube(rim, [0.0075], BARK.lerp(TWIG, 0.36), C.WOOD, 9)
	# Woven split twigs alternate above and below each crossing.
	for row in range(7):
		var z := lerpf(-0.118, 0.118, float(row) / 6.0)
		var path: Array[Vector3] = []
		for j in range(37):
			var t := float(j) / 36.0
			var y := -0.010 + 0.0042 * cos(TAU * 3.0 * t + float(row) * PI)
			path.append(Vector3(lerpf(-0.222, 0.222, t), y, z + 0.0015 * sin(PI * t)))
		c.tube(path, [0.0040], TWIG.lerp(CUT, 0.13 if row % 2 == 0 else 0.03), C.WOOD, 6)
	for col in range(7):
		var x := lerpf(-0.198, 0.198, float(col) / 6.0)
		var path: Array[Vector3] = []
		for j in range(37):
			var t := float(j) / 36.0
			var y := -0.010 - 0.0042 * cos(TAU * 3.0 * t + float(col) * PI)
			path.append(Vector3(x + 0.001 * sin(PI * t), y, lerpf(-0.145, 0.145, t)))
		c.tube(path, [0.0037], BARK.lerp(TWIG, 0.68), C.WOOD, 6)
	for side: float in [-1.0, 1.0]:
		for z: float in [-0.119, 0.119]:
			_wrap(c, Vector3(side * 0.226, -0.006, z), Vector3.BACK, 0.009)
		# The underside pads spread the load across each palm.
		c.oval(Vector3(side * 0.150, -0.025, -0.050), Vector3(0.042, 0.010, 0.050),
			PAD.lerp(TWIG, 0.20), C.PAPER)
		for z: float in [-0.079, -0.051, -0.023]:
			var seam := _curve(Vector3(side * 0.150 - 0.029, -0.031, z),
				Vector3(side * 0.150 - 0.012, -0.036, z + 0.004),
				Vector3(side * 0.150 + 0.012, -0.036, z + 0.004),
				Vector3(side * 0.150 + 0.029, -0.031, z), 8)
			c.tube(seam, [0.0015], FLAX, C.PAPER, 5)
	# Small cushioned seats support each pot's narrow base.
	for seat: Vector3 in seats:
		c.oval(seat + Vector3.DOWN * 0.005, Vector3(0.064, 0.005, 0.064),
			PAD.lerp(BARK, 0.24), C.PAPER)
		c.loop(seat + Vector3.DOWN * 0.002, Vector3.RIGHT * 0.062, Vector3.BACK * 0.062,
			0.0023, FLAX, C.PAPER)
	# The little thread loop is tied to the back rail, clear of the pots.
	var loop: Array[Vector3] = []
	for i in range(33):
		var a := TAU * float(i) / 32.0
		loop.append(Vector3(0.030 * cos(a), 0.000 + 0.008 * sin(a), -0.124 + 0.023 * sin(a)))
	c.tube(loop, [0.0023], FLAX, C.PAPER, 6)
	_wrap(c, Vector3(0, -0.006, -0.148), Vector3.RIGHT, 0.009)
	for side: float in [-1.0, 1.0]:
		var end := _curve(Vector3(side * 0.004, -0.002, -0.148), Vector3(side * 0.013, 0.004, -0.144),
			Vector3(side * 0.020, 0.003, -0.139), Vector3(side * 0.023, -0.002, -0.133), 7)
		c.tube(end, [0.0018], CUT, C.PAPER, 5)
	return c.finish()

static func pot() -> ArrayMesh:
	var c := C.new()
	# Keep the very same coir lining, rim, wet earth and root fibres as the raft.
	RAFT._pot(c, Vector3.ZERO)
	return c.finish()
