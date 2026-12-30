extends "res://features/hollow/moss/loom.gd"
## Hazel, rolled edges and the same lengths of cord as the dormouse bed.
## Each part that moves or cuts away is a single vertex-coloured surface.

func plank(at: Vector3, half: Vector3, tint: String, yaw := 0.0, surface := 1.0, corner_limit := 0.056) -> void:
	var r := minf(half.y * 0.64, minf(0.036, minf(half.x, half.z) * 0.4))
	var turn := Basis(Vector3.UP, yaw)
	var colour := Color(tint)
	colour.a = surface
	for row in 6:
		var h := half.y - (r if row == 2 or row == 3 else 0.0)
		var margin := 0.0 if row == 2 or row == 3 else r
		var size := Vector2(half.x, half.z) - Vector2.ONE * margin
		if row == 0 or row == 5:
			size *= 0.0001
		var curve := minf(corner_limit, minf(size.x, size.y) * 0.43)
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

func _window_arc(p: Vector3, r: float, z: float, start: float, finish: float) -> Array:
	var line := []
	for i in 97:
		var a := lerpf(start, finish, float(i) / 96.0)
		var bend := r * (1.0 + 0.002 * sin(3.0 * a + 0.7))
		line.append(p + Vector3(bend * cos(a), bend * sin(a), z))
	return line

func pane(p: Vector3, r: float) -> void:
	# A bent hazel ring with a broad, bevelled face. The front lip and sill
	# cover the edges of the glass and tie into the clay wall behind them.
	var widths := [-0.164,-0.164,-0.125,0.115,0.157,0.164,0.145,-0.145]
	var depths := [-0.125,0.042,0.104,0.104,0.067,-0.072,-0.145,-0.145]
	var values := [0.68,0.84,1.03,1.0,0.87,0.73,0.65,0.67]
	var tone := Color("8e6045")
	for i in 97:
		var a := TAU * float(i) / 96.0
		var ray := Vector3(cos(a), sin(a), 0)
		var curve := r * (1.0 + 0.002 * sin(3.0 * a + 0.7))
		for j in 8:
			var v := tone.darkened(1.0 - float(values[j])) if j != 2 else tone.lightened(0.03)
			_point(p + ray * (curve + r * float(widths[j])) + Vector3.BACK * (r * float(depths[j])), v)
		if i:
			_row(8)
	cord(_window_arc(p, r * 0.884, r * 0.109, 0.0, TAU), [r * 0.020], "c08b55", 7)
	var x := Vector3.RIGHT * r
	var y := Vector3.UP * r
	var z := Vector3.BACK * r
	cord([p-x,p-x*0.43+z*0.062,p+z*0.070,p+x*0.48+z*0.052,p+x], [0.048*r], "9e6841", 10)
	cord([p-y,p-y*0.47+z*0.061,p+z*0.074,p+y*0.49+z*0.056,p+y], [0.053*r], "9e6841", 10)
	oval(p + z * 0.12, Vector3.ONE * r * 0.054, "774a30", "b37f4e", 0.0, 0.0, 12)
	plank(p - y * 1.04 + z * 0.07, Vector3(1.33, 0.102, 0.395) * r, "ac7548")
	plank(p - y * 1.15 + z * 0.04, Vector3(1.18, 0.046, 0.34) * r, "895938")
	for side: float in [-1.0, 1.0]:
		var foot := p + x * side * 0.74 - y * 1.37 - z * 0.27
		var tip := p + x * side * 0.74 - y * 1.12 + z * 0.30
		cord([foot,foot.lerp(tip,0.43)-y*0.035,tip], [r*0.050,r*0.047,r*0.036], "996441", 9)
