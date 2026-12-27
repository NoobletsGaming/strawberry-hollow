extends "res://features/hollow/moss/loom.gd"
## Hazel, rolled edges and the same lengths of cord as the dormouse bed.
## Each part that moves or cuts away is a single vertex-coloured surface.

func plank(at: Vector3, half: Vector3, tint: String, yaw := 0.0) -> void:
	var r := minf(half.y * 0.64, minf(0.036, minf(half.x, half.z) * 0.4))
	var turn := Basis(Vector3.UP, yaw)
	var colour := Color(tint)
	for row in 6:
		var h := half.y - (r if row == 2 or row == 3 else 0.0)
		var margin := 0.0 if row == 2 or row == 3 else r
		var size := Vector2(half.x, half.z) - Vector2.ONE * margin
		if row == 0 or row == 5:
			size *= 0.0001
		var curve := minf(0.056, minf(size.x, size.y) * 0.43)
		for corner in 4:
			var ang := (corner + 0.5) * PI * 0.5
			var base := Vector2(signf(cos(ang)), signf(sin(ang))) * (size - Vector2.ONE * curve)
			for j in 4:
				var a := PI * 0.5 * (corner + j / 3.0)
				var p := base + Vector2(cos(a), sin(a)) * curve
				var dye := colour.darkened(0.27 if row < 3 else 0.06 if row == 3 else 0.0)
				_point(at + turn * Vector3(p.x, -h if row < 3 else h, p.y), dye)
		if row:
			_row(16)

func knot(at: Vector3, radius: float, side := 1.0) -> void:
	# Two distinct wraps and a single loop pulled through both.
	var x := Vector3.RIGHT * radius
	var z := Vector3.BACK * radius
	var y := Vector3.UP * radius
	for i in 2:
		loop(at + y * (0.30 * i - 0.15), x + y * 0.11 * side, z, radius * 0.166,
			"db842d" if i == 0 else "ffcd64")
	var tie := at + z * 1.11
	loop(tie + x * 0.48 * side, x * 0.59 * side + y * 0.17, y * 0.56 + z * 0.10, radius * 0.102, "ffdb78")
	cord([tie + y * 0.26, tie, tie + y * -0.53 + z * 0.08,
		tie + y * -0.87 - x * 0.32 * side + z * 0.29], [radius * 0.13, radius * 0.16, radius * 0.12, radius * 0.063], "f1ac42")

func flower(p: Vector3, radius: float, tint := "fff3cb") -> void:
	for j in 5:
		var a := TAU * j / 5.0 + p.x * 0.75
		var d := Vector3(-sin(a), cos(a), 0.06)
		oval(p + d * radius * 0.58, Vector3(0.307, 0.475, 0.16) * radius, "d1876c", tint, a, 0.16, 8)
	oval(p + Vector3.BACK * radius * 0.16, Vector3(0.31, 0.31, 0.20) * radius, "bf692b", "ffdb51", 0, 0.02, 9)

func pane(p: Vector3, r: float) -> void:
	var x := Vector3.RIGHT * r
	var y := Vector3.UP * r
	var z := Vector3.BACK * r
	loop(p, x, y, r * 0.164, "613727")
	loop(p + z * 0.09, x * 0.91, y * 0.91, r * 0.074, "c68849")
	cord([p - x, p + z * 0.07, p + x], [0.05 * r], "8d552d")
	cord([p - y, p + z * 0.074, p + y], [0.055 * r], "8d552d")
	plank(p - y * 1.04 + z * 0.07, Vector3(1.33, 0.102, 0.395) * r, "985333")
