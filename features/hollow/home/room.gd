extends "res://features/hollow/home/joinery.gd"
## Small signs of the households who came to help. Leave a bare shelf
## and a turning circle in the middle for the new occupant.

func _binding_curve(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> Array:
	var points := []
	for i in 21:
		points.append(a.bezier_interpolate(b,c,d,float(i)/20.0))
	return points

func _bed_binding(at: Vector3, side: float, long_end: bool) -> void:
	# Two twisted turns hug the hazel. A short bight and unequal ends sit
	# outside the post, leaving the pillow and the sleeper's face clear.
	var post := at + Vector3.RIGHT*side*0.005
	for turn in 2:
		for strand in 2:
			var line := []
			for i in 49:
				var a := TAU*float(i)/48.0
				var twist := 11.0*a + PI*strand
				var radius := 0.053 + 0.003*cos(twist)
				line.append(post + Vector3(radius*cos(a),0.014*turn-0.007+0.003*sin(twist),radius*sin(a)))
			cord(line,[0.0047],"d1a15c" if strand else "aa783e",6)
	var front := Vector3(side*0.67,0,0.742).normalized()
	var right := Vector3.UP.cross(front).normalized()
	var p := post + front*0.057
	var bight := _binding_curve(p, p+right*0.031+Vector3.UP*0.032+front*0.007,
		p+right*0.041-Vector3.UP*0.012+front*0.010, p+front*0.004)
	cord(bight,[0.0065],"d6a760",7)
	var length := 0.087 if long_end else 0.060
	cord(_binding_curve(p, p-right*0.018-Vector3.UP*0.018+front*0.014,
		p-right*0.020-Vector3.UP*length+front*0.009, p-right*0.013-Vector3.UP*length+front*0.015),
		[0.0062],"c7954e",7)
	cord(_binding_curve(p, p+right*0.010-Vector3.UP*0.017+front*0.014,
		p+right*0.019-Vector3.UP*0.039+front*0.015, p+right*0.022-Vector3.UP*0.047+front*0.011),
		[0.0054],"dda95d",7)
	oval(p+front*0.006,Vector3(0.010,0.012,0.010),"996533","dca45a",0.0,0.0,9)

func _mattress() -> void:
	# A softly stuffed linen top, with shallow channels where the filling is
	# held by stitches. The berry quilt rests just above this surface.
	var base := Color("dfbd80")
	var high := Color("efd398")
	const ROWS := 37
	const COLS := 23
	for i in ROWS:
		var v := 2.0 * i / float(ROWS - 1) - 1.0
		for j in COLS:
			var u := 2.0 * j / float(COLS - 1) - 1.0
			var x := 0.515 * u * (1.0 - 0.042 * pow(absf(v), 8.0))
			var z := 0.883 * v * (1.0 - 0.036 * pow(absf(u), 8.0))
			var puff := (1.0 - pow(absf(u), 8.0)) * (1.0 - pow(absf(v), 8.0))
			var seam := pow(absf(cos(PI * (u + 1.0) * 3.0)), 18.0)
			var y := 0.422 + puff * (0.024 - 0.0025 * seam)
			var dye := base.lerp(high, 0.35 + 0.60 * puff - 0.11 * seam)
			dye.a = 0.34
			_point(Vector3(x, y, z), dye)
			if i and j:
				_stitch(index - COLS - 2, index - COLS - 1, COLS)
	var edge := []
	for i in 97:
		var a := TAU * i / 96.0
		var x := 0.519 * signf(cos(a)) * pow(absf(cos(a)), 0.34)
		var z := 0.889 * signf(sin(a)) * pow(absf(sin(a)), 0.34)
		edge.append(Vector3(x, 0.423, z))
	cord(edge, [0.009], "d5aa69", 6)

func _pillow() -> void:
	# The square pillow is pinched into four corners and sewn around its lip.
	var centre := Vector3(0, 0.469, -0.603)
	var low := Color("cda579")
	var high := Color("f6e3bb")
	const SIDES := 56
	for i in 19:
		var lat := PI * i / 18.0
		var r := maxf(0.002, pow(maxf(0.0, sin(lat)), 0.67))
		for j in SIDES:
			var a := TAU * j / SIDES
			var x := 0.397 * signf(cos(a)) * pow(absf(cos(a)), 0.49) * r
			var z := 0.252 * signf(sin(a)) * pow(absf(sin(a)), 0.49) * r
			var corner := pow(absf(sin(2.0 * a)), 14.0)
			var top := smoothstep(PI * 0.5, PI, lat)
			var crease := 0.006 * cos(4.0 * a) * pow(r, 3.0)
			crease -= 0.016 * top * corner * smoothstep(0.55, 0.86, r) * (1.0 - smoothstep(0.91, 1.0, r))
			# The filling settles in the middle and gathers towards the sewn corners.
			var dip := 0.015 * top * pow(1.0 - r * r, 2.0)
			var y := -0.095 * cos(lat) + crease - dip
			var dye := low.lerp(high, 0.19 + 0.78 * float(i) / 18.0)
			dye.a = 0.34
			_point(centre + Vector3(x, y, z), dye)
		if i:
			_row(SIDES)
	var seam := []
	for j in 97:
		var a := TAU * j / 96.0
		var x := 0.399 * signf(cos(a)) * pow(absf(cos(a)), 0.49)
		var z := 0.254 * signf(sin(a)) * pow(absf(sin(a)), 0.49)
		seam.append(centre + Vector3(x, 0.006 * cos(4.0 * a), z))
	cord(seam, [0.010], "d79a63", 7)
	for j in 36:
		var a := TAU * (j + 0.13) / 36.0
		var b := a + TAU * 0.39 / 36.0
		var a0 := centre + Vector3(0.397 * signf(cos(a)) * pow(absf(cos(a)), 0.49),
			0.009 + 0.006 * cos(4.0 * a), 0.252 * signf(sin(a)) * pow(absf(sin(a)), 0.49))
		var b0 := centre + Vector3(0.397 * signf(cos(b)) * pow(absf(cos(b)), 0.49),
			0.009 + 0.006 * cos(4.0 * b), 0.252 * signf(sin(b)) * pow(absf(sin(b)), 0.49))
		cord([a0, b0], [0.0025], "f3d292", 5)

func _hazel_rail(side: float) -> void:
	# The bent rails bow outwards between the posts. Fine ridges follow the
	# same bend, and a wooden peg crosses each mortise at the ends.
	var points := []
	var widths := []
	for i in 25:
		var t := float(i) / 24.0
		var bend := sin(PI * t)
		points.append(Vector3(side * (0.51 + 0.042 * bend), 0.25 - 0.057 * bend, lerpf(0.91, -0.91, t)))
		widths.append(0.065 - 0.010 * bend)
	cord(points, widths, "80492c", 12)
	for line in 3:
		var grain := []
		var thin := []
		for i in 33:
			var t := float(i) / 32.0
			var bend := sin(PI * t)
			var radius := 0.065 - 0.010 * bend
			var a := -0.65 + 0.61 * line + 0.11 * sin(t * 9.0 + line * 2.1)
			grain.append(Vector3(side * (0.51 + 0.042 * bend + radius * cos(a)),
				0.25 - 0.057 * bend + radius * sin(a), lerpf(0.88, -0.88, t)))
			thin.append(0.0008 + 0.0018 * bend)
		cord(grain, thin, "94603d" if line == 1 else "704229", 5)
	for z: float in [-0.87, 0.87]:
		oval(Vector3(side * 0.565, 0.25, z), Vector3(0.010, 0.029, 0.029),
			"663722", "b97840", 0.0, 0.0, 12)

func _tick_point(angle: float, v: float) -> Vector3:
	var bulge := sin(PI * v)
	var x := (0.519 + 0.012 * bulge) * signf(cos(angle)) * pow(absf(cos(angle)), 0.34)
	var z := (0.889 + 0.010 * bulge) * signf(sin(angle)) * pow(absf(sin(angle)), 0.34)
	var pinch := pow(maxf(0.0, cos((z + 0.70) * TAU / 0.24)), 20.0) * bulge
	x *= 1.0 - 0.012 * pinch
	return Vector3(x, lerpf(0.207, 0.422, v), z)

func _mattress_sides() -> void:
	# Linen encloses the moss filling. The sides bow between the tufting ties,
	# and the lower seam is tucked into the bed frame.
	const RING := 161
	var low := Color("ad895d")
	var high := Color("d6b77e")
	for i in 13:
		var v := float(i) / 12.0
		for j in RING:
			var a := TAU * float(j) / float(RING - 1)
			var p := _tick_point(a, v)
			var dye := low.lerp(high, 0.30 + 0.61 * v + 0.035 * sin(11.0 * a))
			dye.a = 0.34
			_point(p, dye)
			if i and j:
				_stitch(index - RING - 2, index - RING - 1, RING)
	var lower := []
	for j in RING:
		lower.append(_tick_point(TAU * float(j) / float(RING - 1), 0.13))
	cord(lower, [0.007], "b18b55", 6)
	for side: float in [-1.0, 1.0]:
		for j in 7:
			var z := -0.70 + j * 0.24
			var thread := []
			for k in 9:
				var v := lerpf(0.16, 0.92, float(k) / 8.0)
				var bulge := sin(PI * v)
				var s := clampf(signf(z) * pow(absf(z) / (0.889 + 0.010 * bulge), 1.0 / 0.34), -1.0, 1.0)
				var a := asin(s) if side > 0.0 else PI - asin(s)
				var p := _tick_point(a, v) + Vector3.RIGHT * side * 0.002
				thread.append(p)
			cord(thread, [0.003], "c3a268", 5)
			var knot: Vector3 = thread[4]
			loop(knot + Vector3.RIGHT * side * 0.003, Vector3.UP * 0.011,
				Vector3.BACK * 0.009, 0.003, "ac884f")

func _post_finial(top: Vector3, side: float, end: float) -> void:
	# Turned hazel, with a narrow collar and a slightly leaning bud. The neck
	# overlaps the post rather than balancing a sphere on top of it.
	var heights := [-0.018, -0.005, 0.006, 0.017, 0.029, 0.042, 0.054, 0.065, 0.076, 0.086, 0.092]
	var radii := [0.049, 0.041, 0.034, 0.035, 0.046, 0.054, 0.056, 0.052, 0.039, 0.022, 0.005]
	var axis := Vector3(side * 0.004, 0, end * 0.003)
	var spine := []
	for i in heights.size():
		var t := float(i) / float(heights.size() - 1)
		spine.append(top + Vector3.UP * float(heights[i]) + axis * t * t)
	cord(spine, radii, "a36539", 18)
	for h: float in [0.004, 0.015]:
		loop(top + Vector3.UP * h, Vector3.RIGHT * 0.036, Vector3.BACK * 0.036,
			0.0035, "895031")
	# Fine cuts follow the rounded surface and die into the collar.
	for j in 7:
		var strand := []
		var widths := []
		for i in range(3, 10):
			var t := float(i - 3) / 6.0
			var a := TAU * j / 7.0 + 0.38 * t
			var r: float = float(radii[i]) * 0.992
			strand.append(Vector3(spine[i]) + Vector3(cos(a) * r, 0, sin(a) * r))
			widths.append(0.0018 * sin(PI * t) + 0.0005)
		cord(strand, widths, "b67b48" if j % 2 else "855032", 5)

func _woven_headboard() -> void:
	# Vertical hazel splints are threaded through four bent willow wands. The
	# over-and-under crossings give the panel real depth at bedside distance.
	var colours := ["9c7240", "a67b45", "9b7546", "aa8050", "9c7748"]
	for j in 9:
		var x := (j - 4) * 0.103
		var top := 0.948 - 1.10 * x * x
		var cross := [-1.0, -0.78, 0.0, 0.78, 1.0, 0.0]
		var depth := [0.0, 0.005, 0.009, 0.005, 0.0, -0.007]
		var base := Color(colours[j % colours.size()])
		var edge := []
		for i in 17:
			var t := float(i) / 16.0
			var y := lerpf(0.234, top, t)
			var z := -0.916 + 0.009 * sin(t * PI * 2.0 + j * PI)
			var bx := x + 0.006 * sin(PI * t) * sin(j * 2.1)
			var w := 0.041 * (0.94 + 0.06 * sin(PI * t))
			for k in 6:
				_point(Vector3(bx + float(cross[k]) * w, y, z + float(depth[k])),
					base.darkened(0.08 if k == 0 or k == 4 or k == 5 else 0.0))
			if i:
				_row(6)
			edge.append(Vector3(bx + 0.012, y, z + 0.0085))
		cord(edge, [0.0015], "b38753", 5)
	for row in 4:
		var y := 0.36 + row * 0.145
		var reach := minf(0.489, sqrt((0.949 - y) / 1.10))
		var wand := []
		for k in 73:
			var x := lerpf(-reach, reach, float(k) / 72.0)
			var z := -0.905 + 0.025 * cos(PI * (x / 0.103 + 4.0 + row))
			wand.append(Vector3(x, y + 0.003 * sin(PI * k / 36.0), z))
		cord(wand, [0.011], "a58751" if row % 2 else "927648", 8)

func cradle() -> void:
	plank(Vector3(0,0.17,0), Vector3(0.559,0.064,0.955), "985936")
	for s: float in [-1.0, 1.0]:
		for e: float in [-1.0, 1.0]:
			var base := Vector3(0.503*s,0,0.884*e)
			var top := base + Vector3(0,0.51 if e > 0 else 0.75,0)
			cord([base,base.lerp(top,0.56)+Vector3(s*0.02,0,0),top],[0.063,0.048,0.053],"754026",10)
			_post_finial(top,s,e)
			var tie := top - Vector3.UP*0.116
			_bed_binding(tie,s,s > 0.0 and e < 0.0)
		_hazel_rail(s)
	# A little arch repeats the silhouette of the shelter at the pillow.
	cord([Vector3(-0.50,0.67,-0.88),Vector3(-0.37,0.85,-0.905),
		Vector3(-0.18,0.934,-0.926),Vector3(0,0.96,-0.93),Vector3(0.21,0.916,-0.927),
		Vector3(0.39,0.83,-0.91),Vector3(0.50,0.67,-0.88)],[0.046],"b36b33",10)
	_woven_headboard()
	flower(Vector3(0,0.959,-0.89),0.102)
	_mattress_sides()
	_mattress()
	_pillow()
	# Three newly cut buds from the picker beside the headboard.
	for s: float in [-1.0,1.0]:
		leaf(Vector3(s*0.436,0.67,-0.866),Vector3(s*0.611,0.853,-0.826),
			Vector3(0.066,0,0.043),Vector3(0,0.008,0.028),"87a331",1)

func _woven_rug() -> void:
	# A flat rush mat has a square woven centre and an oval bound edge.
	# Its rows run across the room, with small variations in the old dye.
	var centre := Vector3(0.176, 0.0, -1.81)
	oval(centre + Vector3.UP * 0.010, Vector3(1.071, 0.014, 1.15), "634538", "99684e", 0, 0.10, 38)
	var rose := Color("92614e")
	var clay := Color("a97759")
	var flax := Color("bc925e")
	var rows := 80
	var columns := 240
	for i in rows + 1:
		var r := maxf(0.001, float(i) / rows)
		for j in columns + 1:
			var a := TAU * j / columns
			var x := 1.071 * r * cos(a)
			var z := 1.15 * r * sin(a)
			var dye := 0.43 + 0.09 * sin(floor((z + 0.013) * 15.0) * 1.87)
			dye += 0.028 * sin(x * 8.4 + z * 6.3)
			var trim := 1.0 - smoothstep(0.015, 0.036, absf(r - 0.81))
			trim += 1.0 - smoothstep(0.009, 0.023, absf(r - 0.94))
			var tone := rose.lerp(clay, dye).lerp(flax, 0.32 * minf(trim, 1.0))
			tone.a = 0.56
			var y := 0.031 + 0.0009 * sin(x * 13.0 + z * 4.0) * sin(z * 12.0)
			y = lerpf(y, 0.017, smoothstep(0.974, 1.0, r))
			_point(centre + Vector3(x, y, z), tone)
			if i > 0 and j > 0:
				_stitch(index - (columns + 1) - 2, index - (columns + 1) - 1, columns + 1)
	# Two actual strands bind the rim, crossing at different heights.
	for strand in 2:
		var edge := []
		for j in 481:
			var a := TAU * j / 480.0
			var phase := 52.0 * a + PI * strand
			var normal := Vector3(cos(a), 0, sin(a))
			var at := centre + Vector3(1.063 * cos(a), 0.023, 1.142 * sin(a))
			edge.append(at + normal * (0.0065 * cos(phase)) + Vector3.UP * (0.0065 * sin(phase)))
		cord(edge, [0.0075], "b58b5b" if strand else "a2754c", 6)

func _picture_rim(at: Vector3, radii: Vector2, width: float, tint: String) -> void:
	# A smoothly rounded bent-hazel frame catches light along its lip.
	var edge := []
	for i in 81:
		var a := TAU * float(i) / 80.0
		edge.append(at + Vector3(radii.x * cos(a), radii.y * sin(a), 0.0))
	cord(edge, [width], tint, 8)

func _pressed_sprig() -> void:
	# A pressed strawberry runner hangs over the pillow in a bent hazel frame.
	# The fibres and tiny seed stitches belong to the same handmade furnishings.
	var c := Vector3(-1.69, 1.65, -3.868)
	oval(c, Vector3(0.337, 0.405, 0.047), "623521", "985b35", 0.0, 0.10, 48)
	oval(c + Vector3.BACK * 0.044, Vector3(0.274, 0.339, 0.024),
		"ae7950", "e2bd7a", 0.0, 0.0, 48)
	_picture_rim(c + Vector3.BACK * 0.051, Vector2(0.310,0.374), 0.021, "a97042")
	_picture_rim(c + Vector3.BACK * 0.065, Vector2(0.280,0.343), 0.010, "c89653")
	cord([c + Vector3(-0.11,-0.23,0.073), c + Vector3(-0.055,-0.10,0.081),
		c + Vector3(0.005,0.03,0.081), c + Vector3(0.038,0.21,0.073)],
		[0.009,0.008,0.006,0.003], "6e7137", 7)
	for i in 4:
		var s := -1.0 if i % 2 == 0 else 1.0
		var p := c + Vector3(-0.07 + i*0.028, -0.15 + i*0.082, 0.080)
		leaf(p, p + Vector3(s*0.141, 0.105, 0.003), Vector3(s*0.038,-0.036,0),
			Vector3.BACK * 0.010, "71803a" if i % 2 else "869242", 3)
	flower(c + Vector3(0.047,0.225,0.087), 0.057, "f3dbac")
	for i in 3:
		var berry := c + Vector3(0.073 + 0.046*i, -0.080 - 0.034*(i%2), 0.093)
		cord([c + Vector3(0.005,0.025,0.083), berry], [0.005,0.003], "77763a", 6)
		oval(berry, Vector3(0.026,0.036,0.017), "a23c29", "d45d38", 0.14*i, 0.0, 9)
	cord([c + Vector3(-0.17,0.33,0.0), c + Vector3(0,0.49,-0.017), c + Vector3(0.17,0.33,0.0)],
		[0.009], "c69953", 6)
	oval(c + Vector3(0,0.49,0.0), Vector3.ONE*0.027, "774326", "b27b42", 0.0, 0.0, 9)

func _shade_binding(top: Vector3, radius: float, rise: float, drop: float) -> void:
	# A split-hazel hoop is tied through the leaf shade. Its small collar is
	# seated on the stem, and the hoop follows the curve of the petals.
	var cap := radius * 0.24
	oval(top + Vector3.UP * cap * 0.17, Vector3(cap, cap * 0.66, cap),
		"895333", "bf8450", 0.0, 0.0, 14)
	loop(top + Vector3.UP * cap * 0.11, Vector3.RIGHT * cap * 0.92,
		Vector3.BACK * cap * 0.92, radius * 0.021, "bd8c52")
	var rim := []
	for i in 81:
		var a := TAU * float(i) / 80.0
		var t := 0.76 + 0.014 * sin(8.0 * a)
		var r := radius * t + rise * sin(PI * t)
		rim.append(top + Vector3(r * cos(a), -drop * t, r * sin(a)))
	cord(rim, [radius * 0.026], "a87640", 6)

func _wall_bracket() -> void:
	# The small reading light is fixed to a branch and a woven leaf shade.
	var c := Vector3(1.43, 1.72, -3.859)
	oval(c, Vector3(0.143,0.204,0.041), "653724", "a96b3d", 0, 0.0, 18)
	loop(c + Vector3.BACK*0.041, Vector3.RIGHT*0.110, Vector3.UP*0.169, 0.012, "c28b49")
	cord([c, c + Vector3(-0.028,0.09,0.09), c + Vector3(0.0,0.115,0.25),
		c + Vector3(0.0,0.07,0.33)], [0.035,0.029,0.022,0.018], "8a512d", 9)
	var top := c + Vector3(0,0.075,0.33)
	for i in 7:
		var a := TAU*i/7.0
		var dir := Vector3(cos(a),0,sin(a))
		leaf(top, top + dir*0.132 - Vector3.UP*0.156, Vector3(-dir.z,0,dir.x)*0.051,
			dir*0.038, "d28a43" if i%2 else "e2a455", 1)
	_shade_binding(top,0.132,0.038,0.156)

func _reed_cloth(u: float, t: float) -> Vector3:
	# The folded cloth hangs from the middle peg, with its weight gathered at
	# the top. Its edge lies clear of the bed and the walking path.
	var width := lerpf(0.159,0.219,smoothstep(0.0,0.72,t))
	var fold := sin(u*8.8 + 1.0*t) * (0.012 + 0.019*t)
	var turn := 0.031 * sin(PI*minf(t*5.0,1.0))
	return Vector3(-2.115 + fold - turn, 1.687 - 0.565*t + 0.013*cos(u*9.7)*t*t,
		-1.900 + u*width + 0.026*t)

func _peg_rail() -> void:
	# A small mended reed cloth on the side wall, made from the same flax as
	# the room's woven shades. One peg is left empty for a visitor.
	plank(Vector3(-2.263,1.670,-1.90),Vector3(0.529,0.064,0.036),"ab7448",PI*0.5)
	cord([Vector3(-2.219,1.629,-2.38),Vector3(-2.217,1.621,-1.92),Vector3(-2.219,1.630,-1.42)],
		[0.008,0.007,0.008],"93603c",7)
	for z: float in [-2.26,-1.90,-1.54]:
		cord([Vector3(-2.245,1.68,z),Vector3(-2.16,1.685,z),Vector3(-2.081,1.719,z)],
			[0.026,0.020,0.019],"96623d",8)
		oval(Vector3(-2.081,1.718,z),Vector3(0.022,0.031,0.030),"87512f","c3975c",0.0,0.0,9)
	cord([Vector3(-2.109,1.679,-1.955),Vector3(-2.128,1.715,-1.948),
		Vector3(-2.140,1.731,-1.921),Vector3(-2.141,1.735,-1.893),
		Vector3(-2.127,1.718,-1.859),Vector3(-2.105,1.677,-1.851)],
		[0.007,0.007,0.007,0.007,0.007,0.007],"c0a56c",6)
	var dark := Color("808657")
	var light := Color("b3ad76")
	const COLS := 49
	const ROWS := 65
	for i in ROWS:
		var t := float(i)/float(ROWS-1)
		for j in COLS:
			var v := float(j)/float(COLS-1)
			var u := 2.0*v-1.0
			var weave := cos(TAU*v*12.0) * cos(TAU*t*16.0)
			var p := _reed_cloth(u,t) + Vector3.RIGHT * (0.0018*weave)
			var dye := dark.lerp(light,0.44+0.18*weave+0.11*sin(u*4.0+t))
			dye.a = 0.34
			_point(p,dye)
			if i and j:
				_stitch(index-COLS-2,index-COLS-1,COLS)
	for edge: float in [-1.0,1.0]:
		var rim := []
		for i in 33:
			rim.append(_reed_cloth(edge,float(i)/32.0)+Vector3.RIGHT*0.002)
		cord(rim,[0.0045],"a59a62",6)
	# A woven patch covers a worn corner. The little diagonal stitches cross
	# the edge and meet the cloth, rather than floating above it.
	for i in 9:
		var t := lerpf(0.55,0.88,float(i)/8.0)
		for j in 9:
			var u := lerpf(-0.72,-0.04,float(j)/8.0) + 0.025*sin(t*17.0)
			var p := _reed_cloth(u,t)+Vector3.RIGHT*(0.008+0.001*cos(j*PI)*cos(i*PI))
			var dye := Color("ba9e65").lerp(Color("d2ba81"),0.42+0.12*cos(j*PI)*cos(i*PI))
			dye.a = 0.34
			_point(p,dye)
			if i and j:
				_stitch(index-11,index-10,9)
	for j in 5:
		var u := lerpf(-0.68,-0.08,float(j)/4.0)
		for t: float in [0.55,0.88]:
			cord([_reed_cloth(u-0.035,t-0.018)+Vector3.RIGHT*0.012,
				_reed_cloth(u+0.035,t+0.018)+Vector3.RIGHT*0.012],[0.0035],"dfc58b",5)
	for i in 4:
		var t := lerpf(0.59,0.84,float(i)/3.0)
		for u: float in [-0.72,-0.04]:
			cord([_reed_cloth(u-0.05,t-0.014)+Vector3.RIGHT*0.012,
				_reed_cloth(u+0.05,t+0.014)+Vector3.RIGHT*0.012],[0.0035],"dfc58b",5)

func sitting_room() -> void:
	# A little hazel table beside the pillow holds Chibi's notebook overnight.
	# The splayed legs stay tucked under the top, clear of the bedside path.
	var ledge := Vector3(-0.48, 0.48, -3.35)
	for i in 3:
		var a := TAU * i / 3.0 + 0.41
		var shoulder := ledge + Vector3(0.135 * cos(a), -0.035, 0.224 * sin(a))
		var foot := Vector3(ledge.x + 0.166 * cos(a), 0.018, ledge.z + 0.267 * sin(a))
		cord([foot, foot.lerp(shoulder, 0.58) + Vector3(0.012 * sin(a), 0, 0), shoulder],
			[0.031, 0.026, 0.036], "815033", 8)
		loop(foot.lerp(shoulder, 0.81), Vector3.RIGHT * 0.034, Vector3.BACK * 0.034, 0.008, "d09a50")
	plank(ledge, Vector3(0.207, 0.035, 0.314), "a66d43")
	plank(ledge - Vector3.UP * 0.043, Vector3(0.192, 0.018, 0.292), "75432c")
	_woven_rug()
	# Trestle table legs, a low round stool and a ladder of shelves.
	for i in 3:
		var angle := i*TAU/3.0
		var spread := Vector3(cos(angle),0,sin(angle))
		var seat := Vector3(1.343,0.369,-2.115)
		cord([seat+spread*0.19,seat+spread*0.253-Vector3.UP*0.38],[0.037,0.046],"754027",8)
	oval(Vector3(1.343,0.37,-2.115),Vector3(0.373,0.085,0.338),"663422","d7873e",0,0.12,21)
	oval(Vector3(1.343,0.447,-2.115),Vector3(0.321,0.086,0.291),"315a5a","65a797",0,0.18,20)
	loop(Vector3(1.343,0.444,-2.115),Vector3.RIGHT*0.321,Vector3.BACK*0.291,0.012,"edb967")
	for s: float in [-1.0,1.0]:
		for d in [-3.23,-1.75]:
			var p := Vector3(1.895+s*0.221,0.657,d)
			cord([p,p+Vector3(0.07*s,-0.663,0.031)],[0.066,0.087],"85462a",9)
			knot(p-Vector3.UP*0.149,0.082,s)
	plank(Vector3(1.895,0.68,-2.487),Vector3(0.355,0.058,0.921),"c08651")
	plank(Vector3(2.06,1.28,-2.64),Vector3(0.251,0.047,0.881),"a9633a")
	# Several partly used spools of the same colours as the curtains.
	for i in 4:
		var base := Vector3(2.074,1.34,-3.20+i*0.238)
		var wool: String = ["be5354","609982","ac6285","d39035"][i]
		cord([base,base+Vector3.UP*0.251],[0.059],"cd9a67",9)
		for j in 6-i:
			loop(base+Vector3.UP*(0.025+j*0.034),Vector3.RIGHT*0.078,Vector3.BACK*0.078,0.023,wool)
	for i in 3:
		var p := Vector3(1.764,0.77,-3.0+i*0.081)
		oval(p,Vector3.ONE*0.062,"7e2736","db4d53",0,0,10)
	_peg_rail()
	_pressed_sprig()
	_wall_bracket()
	pane(Vector3(-0.60,1.504,-3.767),0.474)
	# The low light travels down a stem from the rear oak beam.
	cord([Vector3(0.31,2.25,-3.87),Vector3(0.34,2.32,-3.59),
		Vector3(0.53,2.24,-3.38),Vector3(0.53,2.103,-3.38)],[0.038,0.029,0.027,0.023],"663321")
	for i in 8:
		var turn := TAU*i/8.0
		var dir := Vector3(cos(turn),0,sin(turn))
		var top := Vector3(0.53,2.092,-3.38)
		leaf(top,top+dir*0.205-Vector3.UP*0.27,Vector3(-dir.z,0,dir.x)*0.082,
			dir*0.083,"eb8247" if i%2 else "f9a557",1)
	_shade_binding(Vector3(0.53,2.092,-3.38),0.205,0.083,0.27)
	# A collector's sprig reaching over the shelf.
	for i in 3:
		var foot := Vector3(1.978,0.752,-2.262)
		var end := foot + Vector3(-0.234+0.15*i,0.31+0.06*sin(i*2.1),0.151*i)
		cord([foot,foot.lerp(end,0.57)+Vector3(0.04,0,0.01),end],[0.014,0.012,0.007],"7c8d34")
		flower(end,0.098,"fff7ec" if i < 2 else "e7979e")

func cloth() -> void:
	# The quilt shader uses these row fractions to open the cover without
	# rebuilding the surface. UV.y runs from the foot end to the tucked edge.
	const ROWS := 57
	const COLS := 73
	for i in ROWS:
		for j in COLS:
			var u := float(j) / (COLS - 1)
			var v := float(i) / (ROWS - 1)
			spool.set_uv(Vector2(u,v))
			spool.set_uv2(Vector2.ZERO)
			_point(Vector3((u-0.5)*1.18,0.46,0.96-1.21*v),Color.WHITE)
		if i:
			for j in COLS - 1:
				_stitch(index - 2 * COLS + j, index - 2 * COLS + j + 1, COLS)
	for side: float in [0.0, 1.0]:
		_quilt_hem(true, side, ROWS - 1)
		_quilt_hem(false, side, COLS - 1)

func _quilt_hem(vertical: bool, side: float, divisions: int) -> void:
	# A rolled binding wraps down around the cut cloth. UV2 carries its small
	# displacement so it follows the same folds as the quilt during the tuck.
	const RING := 9
	for i in divisions + 1:
		var t := float(i) / divisions
		var uv := Vector2(side, t) if vertical else Vector2(lerpf(0.003, 0.997, t), side)
		for j in RING:
			var a := PI * float(j) / (RING - 1)
			spool.set_uv(uv)
			spool.set_uv2(Vector2(-0.012 * (1.0 - cos(a)), 0.012 * sin(a)))
			_point(Vector3((uv.x - 0.5) * 1.18, 0.46, 0.96 - 1.21 * uv.y), Color.WHITE)
		if i:
			for j in RING - 1:
				_stitch(index - 2 * RING + j, index - 2 * RING + j + 1, RING)
