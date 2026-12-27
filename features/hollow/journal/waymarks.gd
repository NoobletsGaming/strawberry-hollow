extends RefCounted
## A little folded walk. Coordinates are those of the journey projection.
## The journal supplies an opaque double-sided material and caches the sheet.

static func draw(facts: Dictionary) -> ArrayMesh:
	return Paper.new().paint(facts)


class Paper:
	const INK := Color("693e37")
	const BARK := Color("84482f")
	const OCHRE := Color("e69938")
	const GOLD := Color("ffd776")
	const LEAF := Color("526337")
	const MOSS := Color("98ad53")
	const MILK := Color("fff4d7")
	const ROSE := Color("94384c")
	const WATER := Color("356372")
	const SPRAY := Color("dbf4e5")
	const HUB := Vector2(1.76, .63)
	const PAGE := Vector2(1024, 400)

	var _xyz := PackedVector3Array()
	var _color := PackedColorArray()
	var _index := PackedInt32Array()
	var _stamp := Transform2D.IDENTITY

	func paint(facts: Dictionary) -> ArrayMesh:
		_ground()
		_walk()
		_silk(facts.get("beads", []))
		_crossing(facts)
		_oak()
		_shelter()
		_garden(facts)
		_cottage()
		_margins()
		if not facts.get("creek",{}).is_empty():
			_stream(facts.creek)
		if facts.get("spring", false):
			_spring()
		if facts.get("hazel", false):
			_cut_hazel()
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = _xyz
		arrays[Mesh.ARRAY_COLOR] = _color
		arrays[Mesh.ARRAY_INDEX] = _index
		var result := ArrayMesh.new()
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return result

	# One local drawing frame per motif. Widths follow its scale uniformly.
	func _here(p := Vector2.ZERO, angle := 0.0, magnification := 1.0) -> void:
		_stamp = Transform2D(angle, Vector2.ONE * magnification, 0.0, p)

	func _point(p: Vector2, k: int, tint: Color) -> void:
		var q := _stamp * p
		_xyz.append(Vector3(q.x, k * .125, q.y))
		_color.append(tint)

	func _tri(a: int, b: int, c: int) -> void:
		_index.append(a)
		_index.append(b)
		_index.append(c)

	# The same cubic pencil marks as Chibi's field sketch, sampled only once.
	func _curve(c: Array, steps := 6) -> PackedVector2Array:
		var line := PackedVector2Array([Vector2(c[0], c[1])])
		for i in range(2, c.size(), 6):
			var a := line[-1]
			var b := Vector2(c[i], c[i + 1])
			var d := Vector2(c[i + 2], c[i + 3])
			var e := Vector2(c[i + 4], c[i + 5])
			for j in range(1, steps + 1):
				line.append(a.bezier_interpolate(b, d, e, float(j) / steps))
		return line

	func _fill(k: int, rim: PackedVector2Array, light: Color, shade: Color) -> void:
		var faces := Geometry2D.triangulate_polygon(rim)
		var base := _xyz.size()
		var top := rim[0].y
		var foot := top
		for p in rim:
			top = minf(top, p.y)
			foot = maxf(foot, p.y)
		for p in rim:
			_point(p, k, light.lerp(shade, (p.y - top) / maxf(foot - top, .01)))
		for i in faces:
			_index.append(base + i)

	func _line(k: int, pts: PackedVector2Array, w: float, tint: Color) -> void:
		var loop := pts[0] == pts[-1]
		for i in pts.size():
			var a := pts[-2] if i == 0 and loop else pts[maxi(i - 1, 0)]
			var b := pts[1] if i == pts.size() - 1 and loop else pts[mini(i + 1, pts.size() - 1)]
			var pen := a.direction_to(b).orthogonal() * w * .5
			var n := _xyz.size()
			_point(pts[i] - pen, k, tint)
			_point(pts[i] + pen, k, tint)
			if i > 0:
				_tri(n - 2, n - 1, n)
				_tri(n, n - 1, n + 1)

	func _ink(k: int, w: float, tint: Color, c: Array) -> void:
		_line(k, _curve(c), w, tint)

	func _dash(k: int, w: float, tint: Color, a: Vector2, b: Vector2) -> void:
		_line(k, PackedVector2Array([a, b]), w, tint)

	func _wash(k: int, light: Color, shade: Color, c: Array, w := 0.0, edge := INK) -> void:
		var rim := _curve(c)
		if rim[0] == rim[-1]:
			rim.resize(rim.size() - 1)
		_fill(k, rim, light, shade)
		if w > 0.0:
			rim.append(rim[0])
			_line(k + 1, rim, w, edge)

	func _oval(k: int, tint: Color, x: float, y: float, rx: float, ry: float) -> void:
		var n := _xyz.size()
		var sides := 10 if maxf(rx, ry) < 7.0 else 18
		for i in sides:
			var p := Vector2.from_angle(TAU * i / sides)
			_point(Vector2(x + rx * p.x, y + ry * p.y), k, tint)
			if i >= 2:
				_tri(n, n + i - 1, n + i)

	func _leaf(k: int, a: Vector2, b: Vector2, breadth: float, tint := MOSS) -> void:
		var side := a.direction_to(b).orthogonal() * breadth
		var m := a.lerp(b, .46)
		var u := m + side
		var v := m - side * .85
		_wash(k, tint.lightened(.12), tint.darkened(.08),
				[a.x,a.y, u.x,u.y,u.x,u.y,b.x,b.y, v.x,v.y,v.x,v.y,a.x,a.y], 1.8, LEAF)
		_dash(k + 2, 1.6, LEAF, a, m.lerp(b, .48))

	func _ground() -> void:
		_here()
		_fill(0, PackedVector2Array([Vector2.ZERO, Vector2(PAGE.x, 0), PAGE, Vector2(0, PAGE.y)]),
				Color("ffefc5"), Color("efd5a4"))
		# Light ochre at the page edge, a second uneven line inside the binding.
		for edge: Vector2 in [Vector2(4, 6), Vector2(9, 11)]:
			var hi: Vector2 = PAGE - edge
			var tone := Color("c39d6b")
			for y: float in [edge.y, hi.y]:
				_dash(1, 2, tone, Vector2(edge.x,y), Vector2(hi.x,y))
			for x: float in [edge.x, hi.x]:
				_dash(1, 2, tone, Vector2(x,edge.y), Vector2(x,hi.y))
		_wash(2, Color("ece5ad"), Color("d3d489"),
				[18,278, 49,218,147,241,192,167, 206,151,273,165,292,222,
				264,285,203,277,175,337, 164,376,59,392,24,365, 14,348,11,300,18,278])
		_wash(3, Color("aebe71"), Color("e5df98"),
				[30,311, 121,265,139,310,182,206, 201,176,241,156,263,208,
				227,254,188,256,165,309, 143,343,70,376,30,354, 21,340,19,325,30,311])
		_wash(2, Color("d3d48b"), Color("efe2b3"),
				[269,93, 307,10,393,19,454,49, 496,69,569,22,610,84,
				659,144,695,93,722,49, 792,16,929,15,979,60,
				1010,103,987,214,925,208, 817,193,732,244,645,212,
				541,147,479,179,399,156, 339,157,282,148,269,93])
		_wash(3, Color("a8ba65"), Color("d8d88f"),
				[292,116, 335,45,367,70,441,69, 519,59,603,100,624,126,
				648,150,705,115,733,118, 747,125,751,179,696,198,
				635,206,607,158,547,158, 497,154,443,117,391,132,
				352,146,294,163,292,116])
		# A brushful of the brook. Broken ends keep the banks on this spread.
		var water := _curve([198,64, 232,105,248,128,282,162, 310,193,322,225,361,250])
		_line(4, water, 93, Color("bbbf80"))
		_line(5, water, 78, Color("4d7c75"))
		_line(6, water, 72, Color("98d5bd"))
		_line(7, water, 54, Color("67b5ac"))
		_ink(8, 4.0, SPRAY, [183,82, 216,129,247,132,260,177])
		_ink(8, 4.0, SPRAY, [281,196, 316,218,307,241,339,254])
		_ink(8, 3.0, SPRAY, [269,106, 261,101,253,86,250,82])
		_ink(8, 2.5, SPRAY, [340,199, 346,213,361,214,366,225])
		_ink(8, 3.0, SPRAY, [204,75, 220,78,219,100,236,104])
		_ink(8, 2.6, SPRAY, [322,188, 334,187,335,197,339,199])
		_ink(8, 3.0, SPRAY, [323,215, 329,217,335,233,350,232])
		_ink(8, 2.0, WATER, [201,108, 192,107,183,93,181,87])
		_ink(8, 2.4, WATER, [356,236, 351,233,341,236,335,225])
		# Fade the cut ends with dry brush scallops and moss-covered stones.
		for p: Vector2 in [Vector2(167,89), Vector2(186,66), Vector2(208,51), Vector2(228,44),
				Vector2(340,272), Vector2(362,257), Vector2(384,242), Vector2(391,225)]:
			var r := 11.0 + fposmod(p.x * .48, 6.0)
			_oval(9, Color("e8e4ac"), p.x, p.y, r+8, r+4)
			_oval(10, Color("79886c"), p.x, p.y - 1, r, r*.73)
			_oval(11, Color("b0be6a"), p.x - 1, p.y - 4, r*.80, r*.48)
			_oval(12, Color("dae090"), p.x - 4, p.y - 6, r*.36, 2)

	func _path(c: Array) -> void:
		var route := _curve(c)
		_line(14, route, 33, Color("906337"))
		_line(15, route, 27, Color("dfaa59"))
		_line(16, route, 20, Color("ffe2a1"))
		_line(17, route, 11, Color("ffeab5"))
		for p: Vector2 in [route[0], route[-1]]:
			_oval(14, Color("906337"), p.x,p.y, 16.5,16.5)
			_oval(15, Color("dfaa59"), p.x,p.y, 13.5,13.5)
			_oval(16, Color("ffe2a1"), p.x,p.y, 10,10)
			_oval(17, Color("ffeab5"), p.x,p.y, 5.5,5.5)

	func _walk() -> void:
		_path([83,344, 108,345,126,313,145,297, 155,285,182,261,193,249,
				211,231,238,209,246,190])
		_path([320,132, 338,125,349,100,376,95, 394,91,411,95,433,95,
				462,97,487,94,508,101, 535,111,541,120,565,128,
				593,135,609,144,642,150, 660,155,685,177,700,173,
				742,153,762,107,822.5,65])
		_ink(18, 3.1, MILK, [393,92,421,88,451,97,478,94])
		_ink(18, 2.6, MILK, [583,131,600,135,612,143,632,145])
		_ink(18, 3.1, MILK, [695,177,719,180,732,150,745,145])
		_ink(18, 2.8, MILK, [762,118,778,102,783,103,792,90])
		# Two ledges, then a single mossy branch, just as under Chibi's feet.
		_here(Vector2(145,297), -.80)
		for x: int in [-9, 7]:
			_dash(19, 12, BARK, Vector2(x,-20), Vector2(x,20))
			_dash(20, 8, Color("b4b85d"), Vector2(x + 1,-20), Vector2(x + 1,20))
			_dash(21, 3, MILK, Vector2(x + 4,-16), Vector2(x + 4,14))
		_here(Vector2(193,249), -.81)
		_ink(18, 34, INK, [-32,0, -15,-1,11,3,34,0])
		_ink(19, 28, Color("bb743b"), [-32,0, -15,-1,11,3,34,0])
		_ink(20, 12, LEAF, [-32,-6, -15,-9,11,-2,34,-7])
		_ink(21, 7, MOSS, [-33,-7, -16,-10,13,-4,33,-9])
		_ink(21, 3, GOLD, [-30,7, -14,2,7,12,29,6])
		_oval(22, INK, -31,0, 8,17)
		_oval(23, Color("f4c36d"), -31,0, 5,13)
		_oval(24, BARK, -31,0, 2,7)
		_here()

	func _silk(beads: Array) -> void:
		_here(Vector2(76,268))
		# The off-centre hub and selected rim points are in lace.gd's plane.
		var rim := PackedVector2Array([Vector2(.99,.98), Vector2(1.67,.92),
				Vector2(2.42,1.02), Vector2(2.39,.49), Vector2(2.44,.18),
				Vector2(1.69,.16), Vector2(1.01,.17), Vector2(1.06,.45)])
		_wash(24, Color("e9e4ab"), Color("f3d699"),
				[-57,-15, -46,-59,35,-46,49,-20, 60,2,55,37,35,41,
				0,53,-48,42,-55,28, -59,18,-58,-7,-57,-15])
		var plane := Vector2(65,-70)
		for i in rim.size():
			var to := (rim[i] - HUB) * plane
			var next := (rim[(i + 1) % rim.size()] - HUB) * plane
			_dash(25, 2.0, WATER, Vector2.ZERO, to)
			for r: float in [.47, 1.0]:
				var a := to * r
				var b := next * r
				var m := a.lerp(b,.5) * .84 + Vector2(0,.8)
				_ink(25, 2.2, WATER, [a.x,a.y,m.x,m.y,m.x,m.y,b.x,b.y])
		_ink(26, 6, INK, [-52,45, -40,12,-48,-15,-51,-34])
		_ink(26, 6, INK, [49,44, 41,22,39,-11,44,-35])
		_ink(27, 2.5, OCHRE, [-53,44, -41,12,-49,-15,-52,-34])
		_ink(27, 2.5, OCHRE, [48,43, 40,22,38,-11,43,-34])
		_leaf(28, Vector2(-50,-29), Vector2(-31,-45), 8)
		_leaf(28, Vector2(43,-26), Vector2(29,-44), 8)
		_leaf(28, Vector2(43,-26), Vector2(61,-34), 6)
		# A witnessed arrangement, never a count of what is left to drink.
		for i in mini(24, beads.size()):
			var drop: Array = beads[i]
			if drop.size() < 3:
				continue
			var p := (Vector2(drop[0],drop[1]) - HUB) * plane
			var r := clampf(float(drop[2]) * 158.0, 4.4, 7.2)
			var k := 32 + 3 * i
			_oval(k, WATER, p.x,p.y, r+1.8,r+2)
			_oval(k+1, Color("6fd2cf"), p.x,p.y, r,r+.4)
			_oval(k+2, Color.WHITE, p.x-r*.27,p.y-r*.36, r*.52,r*.47)

	func _crossing(facts: Dictionary) -> void:
		_here()
		# The vine stays usable beside the deck. Even the loose end is leafy.
		_ink(23, 12, LEAF, [319,125, 337,173,294,213,245,191])
		_ink(24, 6, MOSS, [319,125, 337,173,294,213,245,191])
		_leaf(25, Vector2(316,168), Vector2(345,155), 11)
		_leaf(25, Vector2(298,188), Vector2(323,205), 9)
		_ink(28, 10, INK, [266,185, 268,192,269,199,268,203])
		_ink(29, 5, OCHRE, [266,185, 268,192,269,199,268,203])
		var deck: Array = facts.get("deck", [])
		if not facts.get("bridge", false) or deck.size() != 4:
			return
		# Use the inner edge of the drawing for the walk line and open the
		# width away from the swing's pin. Index zero is the home shore.
		var north := Vector2(305,132)
		var south := Vector2(231,190)
		_here(north, north.angle_to_point(south))
		var pitch := north.distance_to(south) / 4.0
		var cord := ROSE if facts.get("lacing", 0) == 1 else GOLD
		_dash(30, 39, INK, Vector2(-1,17), Vector2(4*pitch+1,17))
		for i in 4:
			var x := pitch * (.5 + i)
			var reed := int(deck[i]) == 1
			var tint := Color("edc464") if reed else Color("bf7744")
			_dash(31, pitch - 3, tint, Vector2(x,0), Vector2(x,34))
			if reed:
				for dx: int in [-5, 0, 5]:
					_dash(32, 2.2, BARK, Vector2(x + dx,2), Vector2(x + dx,32))
				_dash(33, 3, MILK, Vector2(x-9,16), Vector2(x+9,17))
			else:
				_ink(32, 2.3, Color("813d2c"), [x-4,1,x-9,17,x+2,14,x-5,31])
				_oval(32, BARK, x+3,19, 3.6,6.0)
				_oval(33, GOLD, x+3,19, 1.6,3.4)
		for y: int in [3, 31]:
			_dash(34, 7, INK, Vector2(-4,y), Vector2(4*pitch+3,y))
			_dash(35, 4, cord, Vector2(-3,y), Vector2(4*pitch+2,y))
			for j in 5:
				var u := j * pitch
				_dash(36, 3.6, MILK, Vector2(u-3,y-5), Vector2(u+3,y+5))
		if facts.get("caught", false):
			_leaf(37, Vector2(14,29), Vector2(-6,49), 12, Color("d3842e"))
		_here()

	func _oak() -> void:
		_here(Vector2(379,57))
		# A canopy with light at its outer tip, and two roots left open.
		_wash(24, Color("d4d968"), Color("72964b"),
				[-70,-7, -73,-24,-53,-29,-44,-27, -39,-41,-19,-40,-11,-37,
				-2,-50,20,-45,25,-35, 46,-37,56,-30,56,-21, 78,-16,80,9,58,9,
				51,23,26,21,12,14, -2,19,-20,20,-33,14,
				-50,20,-71,7,-70,-7], 3.8, LEAF)
		_ink(26, 4, LEAF, [-56,-9,-47,-19,-31,-20,-24,-12,-21,-26,-7,-26,-2,-21])
		_ink(26, 4, LEAF, [9,-27,18,-31,34,-21,32,-12,42,-18,55,-10,56,-3])
		_wash(27, Color("c18240"), BARK,
				[-44,27, -9,11,-8,8,-33,-6, -17,-2,-9,-3,-4,3,
				-3,-12,2,-15,8,-21, 5,-4,7,0,9,4, 15,-6,26,-4,39,-6,
				17,7,5,13,43,28, 25,27,13,25,5,18, -6,25,-23,25,-44,27], 3.5)
		_ink(29, 3, GOLD, [-23,20, -2,16,2,10,1,-4])
		for q: Vector2 in [Vector2(-49,5),Vector2(-14,-27), Vector2(48,-6)]:
			_dash(29, 2, BARK, q, q + Vector2(1,13))
			_oval(30, OCHRE, q.x+1,q.y+14, 5,6)
			_oval(31, MILK, q.x,q.y+13, 3.4,4.2)

	func _shelter() -> void:
		_here(Vector2(569,76))
		_oval(24, LEAF, 0,22, 48,12)
		_oval(25, MOSS, 0,19, 44,10)
		for i in 7:
			var end := Vector2.from_angle(-2.62 + i*.35) * Vector2(44,46)
			_leaf(26 + i*3, Vector2(0,21), Vector2(0,21)+end, 12)
		_ink(48, 12, INK, [-42,19,-44,-9,-23,-27,0,-35, 17,-30,43,-12,42,20])
		_ink(49, 6, Color("ba763a"), [-42,19,-44,-9,-23,-27,0,-35, 17,-30,43,-12,42,20])
		_oval(50, LEAF, 0,17, 31,8)
		_oval(51, Color("c4ca68"), 0,12, 30,8)
		for x: int in [-41, 41]:
			_dash(52, 7, GOLD, Vector2(x-8,1), Vector2(x+8,4))
			_oval(53, INK, x,2, 7,8)
			_oval(54, GOLD, x,2, 5,6)
			_oval(55, BARK, x,2, 2.3,3.4)

	func _cottage() -> void:
		_here(Vector2(866,53))
		_oval(66, Color("b99458"), 1,33, 55,9)
		_wash(67, Color("b9724a"), Color("925039"),
				[-49,-8, -42,-12,40,-14,44,-8, 51,0,49,25,43,32,
				20,37,-29,38,-47,30, -53,19,-54,0,-49,-8], 3.6)
		_wash(69, Color("492d2e"), INK,
				[-5,34,-7,25,-10,0,-4,-9, 1,-17,23,-16,29,-9, 39,-1,31,28,32,34])
		_oval(70, Color("452d30"), -19,11, 13,14)
		_oval(71, GOLD, -19,11, 10.5,11)
		_dash(72, 2.6, INK, Vector2(-19,0), Vector2(-19,22))
		_dash(72, 2.6, INK, Vector2(-30,11), Vector2(-8,11))
		_oval(73, BARK, 13,31, 15,4.8)
		_oval(74, OCHRE, 13,31, 10,2.5)
		for x: int in [-4, 30]:
			_wash(75, Color("f59987"), ROSE,
					[x-8,-9, x-8,0,x-4,9,x-3,15, x-3,21,x-7,29,x-6,35,
					x-2,36,x+3,36,x+6,34, x+3,26,x+3,21,x+2,16,
					x+3,10,x+8,0,x+8,-9], 2.5)
			_ink(77, 2.5, Color("ffc79b"), [x-3,-9,x-4,1,x+1,16,x-2,31])
			_oval(78, INK, x,16, 8,5.8)
			_oval(79, GOLD, x,16, 7,4)
			_oval(80, BARK, x,16, 3.5,1.8)
		_oval(78, OCHRE, 13,2, 5.8,5.5)
		_oval(79, MILK, 13,3, 3.5,3.5)
		_wash(81, Color("bd7341"), Color("78342c"),
				[-60,-5,-53,-26,-25,-30,-5,-30, 17,-33,46,-28,59,-9,
				58,-3,45,-3,41,-6, 39,-1,24,-1,20,-5, 16,-1,3,-2,-2,-5,
				-6,0,-20,-1,-23,-6, -28,-2,-37,-2,-42,-6, -47,-3,-55,-3,-60,-5], 3.6)
		_ink(83, 3, INK, [-41,-19,-36,-13,-24,-13,-19,-17,-15,-11,-4,-11,0,-16,
				6,-11,16,-12,20,-16,26,-11,37,-12,40,-17])
		_ink(84, 6, INK, [-3,-27,-3,-34,9,-34,8,-41])
		_leaf(85, Vector2(1,-32), Vector2(-22,-39), 9)
		_leaf(85, Vector2(37,12), Vector2(50,-3), 7)
		_leaf(86, Vector2(41,24), Vector2(48,8), 6)
		_oval(89, Color("f5aa92"), 39,12, 4.2,4.2)
		_oval(90, GOLD, 39,12, 2,2)

	func _garden(facts: Dictionary) -> void:
		_here()
		_wash(6, Color("e8e7a9"), Color("c2cf7a"),
				[707,131, 726,59,823,42,899,47, 962,45,991,99,971,156,
				957,215,870,187,823,201, 750,222,681,193,707,131])
		if facts.get("meadow", false):
			var pots: PackedVector2Array = facts.get("pots", PackedVector2Array())
			var blooms: PackedInt32Array = facts.get("blooms", PackedInt32Array())
			var petals: PackedInt32Array = facts.get("petals", PackedInt32Array())
			for i in mini(pots.size(), mini(blooms.size(), petals.size())):
				_bed(pots[i], blooms[i], petals[i])
		var spare: Vector2 = facts.get("cradle", Vector2.ZERO)
		if facts.get("nursery", false) and spare != Vector2.ZERO:
			_here(spare)
			_oval(42, INK, 0,0, 20,8)
			_oval(43, Color("d79346"), 0,-2, 17,6)
			_oval(44, LEAF, 0,-3, 13,4)
			_ink(45, 5, BARK, [-16,-1,-21,-35,21,-35,16,0])
			_dash(46, 8, BARK, Vector2(-8,-25), Vector2(8,-25))
			_dash(47, 5, GOLD, Vector2(-7,-25), Vector2(7,-25))
			_ink(47, 3, MILK, [-17,-1,-10,5,11,5,17,-1])
		var reed: Vector2 = facts.get("reed", Vector2.ZERO)
		if reed != Vector2.ZERO:
			_here(reed)
			_oval(50, INK, 3,2, 17,9)
			_oval(51, Color("c08240"), 3,-5, 15,14)
			for hole: Vector2 in [Vector2(-4,-9),Vector2(5,-11),Vector2(11,-5),
					Vector2(2,-3),Vector2(-6,0),Vector2(5,4)]:
				_oval(52, GOLD, hole.x,hole.y, 4,4)
				_oval(53, INK, hole.x,hole.y, 2.8,2.8)
			_ink(54, 5, INK, [-17,-8,-9,-18,-2,-22,0,-22, 4,-22,18,-13,23,-6])
			_leaf(55, Vector2(-1,-22), Vector2(23,-6), 9)
		_here()

	# One pressed petal on the damp edge. Only draw wings after Chibi
	# actually felt their weight. A visit through the night stays a surprise.
	func _stream(patch: Dictionary) -> void:
		var p: Vector2 = patch.spot
		_here(p)
		_oval(20,Color("678258"),0,0,20,10)
		_oval(21,Color("c7d26f"),0,-2,17,8)
		_bed(p,patch.stage,patch.petal)
		if not patch.held:
			return
		_here(p+Vector2(17,-25),-0.4)
		for side: int in [-1,1]:
			_oval(35,BARK,side*7,-5,7.3,7.7)
			_oval(36,Color("ee8738"),side*7,-5,5.3,5.5)
			_oval(37,BARK,side*5,4,5.6,5)
			_oval(38,GOLD,side*5,4,3.5,3.2)
			_oval(39,MILK,side*9,-7,1.6,1.6)
		_oval(40,INK,0,0,2.1,8)


	func _bed(p: Vector2, stage: int, kind: int) -> void:
		_here(p)
		_oval(23, INK, 0,0, 15,7)
		_oval(24, Color("ab6637"), 0,-2, 12,5)
		if stage <= 0:
			return
		var head := Vector2(21,-21) if p.x > 918 else Vector2(-9,-21)
		if p.y < 120:
			head = Vector2(-26,-4)
		_leaf(25, Vector2(0,-2), Vector2(-16,-14), 6)
		_leaf(28, Vector2(0,-3), Vector2(14,-16), 6)
		if stage == 1:
			return
		_ink(31, 3.8, LEAF, [0,-2,2,-11,head.x,-14,head.x,head.y])
		_here(p + head)
		var petals := Color("fa9bad")
		var edge := ROSE
		if kind == 1:
			petals = GOLD
			edge = BARK
		elif kind == 2:
			petals = Color("ceaeef")
			edge = Color("6f4784")
		if stage == 2:
			_oval(32, edge, 0,0, 8,10)
			_oval(33, petals, 0,-1, 5,7)
			_oval(34, LEAF, 0,6, 7,3)
			return
		for i in 5:
			var at := Vector2.from_angle(i * TAU / 5 - 1.6) * 7
			_oval(32, edge, at.x,at.y, 7,7)
			_oval(33, petals, at.x,at.y, 5,5)
		_oval(34, edge, 0,0, 6,6)
		_oval(35, GOLD, 0,0, 4,4)

	func _bell(p: Vector2, angle: float, s: float) -> void:
		_here(p, angle, s)
		_oval(11, Color("66436e"), 0,28, 21,8)
		for x: int in [-8, 1, 10]:
			_dash(12, 2.8, OCHRE, Vector2(x,25), Vector2(x-1,40))
			_oval(13, GOLD, x-1,40, 3.4,5)
		_wash(14, Color("795289"), Color("ce90b8"),
				[0,-3,23,-4,12,18,27,27, 23,33,17,34,13,30, 9,27,5,27,1,31,
				-5,37,-11,36,-14,30, -17,26,-20,25,-26,28, -16,11,-19,1,0,-3],
				2.7, Color("69416a"))
		_ink(16, 3, Color("e4b7ce"), [-4,3,-12,8,-8,17,-13,23])
		_oval(17, LEAF, 0,0, 9,6)
		_oval(18, MOSS, 0,-1, 6,4)

	# A narrow running stitch ties each drawing to its pin. The cream
	# under-stroke crosses the footpath without becoming another path.
	func _stitch(c: Array, stitches: int) -> void:
		var line := _curve(c, stitches * 2)
		for i in range(0, line.size()-1, 2):
			_dash(27, 6.2, MILK, line[i], line[i+1])
			_dash(28, 3.1, BARK, line[i], line[i+1])

	func _spring() -> void:
		_here()
		# From (724,64) to the near rim of the spring. WELL projects
		# to (798.35,123.8). Keep the rising spout clear of the cottage.
		_stitch([731,74, 739,100,766,98,782,121], 6)
		_here(Vector2(805,126))
		_oval(29, LEAF, 0,7, 26,11)
		_leaf(30, Vector2(11,-4), Vector2(24,-17), 7)
		_oval(33, INK, 0,2, 25,13)
		_oval(34, Color("d4be8f"), 0,1, 22,11)
		_oval(35, WATER, 0,0, 19,8)
		_oval(36, Color("61c1b7"), 0,-1, 15,6)
		_ink(37, 2.6, SPRAY, [-7,1, -5,4,6,4,9,0])
		for x: int in [-14, 0, 14]:
			var y := 12.0 if x == 0 else 9.0
			_oval(38, INK, x,y, 8.3,5.9)
			_oval(39, MOSS if x == 0 else Color("c0ac83"), x,y-1, 6.1,3.8)
		# Bent reed, a gold binding and one drop on its way down.
		var reed := [-16,-4, -17,-22,-5,-24,0,-16]
		_ink(40, 10, INK, reed)
		_ink(41, 5, OCHRE, reed)
		_dash(42, 3, GOLD, Vector2(-7,-15), Vector2(-1,-22))
		_oval(43, WATER, 1,-9, 4.9,6.9)
		_oval(44, SPRAY, 1,-8, 2.6,4.1)
		_here()

	func _cut_hazel() -> void:
		_here()
		# HEAP projects to (484.28,83). Place the cut ends just beneath
		# the path and the (470,98) pin, on the left of the page fold.
		_stitch([474,109, 474,127,493,128,493,146], 4)
		_here(Vector2(486,157), -.18)
		_oval(29, LEAF, 2,9, 26,8)
		_leaf(30, Vector2(-4,-4), Vector2(-14,-27), 9)
		_leaf(33, Vector2(-4,-4), Vector2(10,-24), 8)
		# The three under-twigs persist at the site after delivery.
		for i in 3:
			var k := 36 + i * 6
			var y := -9 + i * 9
			var end := 15 if i == 0 else 18 if i == 1 else 13
			var twig := [-20+i*2,y+1, -8,y-3,7,y+2,end,y]
			_ink(k, 13, INK, twig)
			_ink(k+1, 8, Color("ae6232") if i != 1 else Color("c68447"), twig)
			_ink(k+2, 2.4, OCHRE, [-17+i*2,y-1, -14,y-3,-5,y-3,1,y-2])
			_oval(k+3, INK, end,y, 7.3,7.1)
			_oval(k+4, GOLD, end,y, 4.7,4.7)
			_oval(k+5, BARK, end+1,y, 2.0,2.1)
		_here()

	func _margins() -> void:
		# The bells at the bend, pressed between the leaves of the book.
		# Keep their stalks out of the walking line and reserved label area.
		_here()
		var stalk := [624,376, 601,321,582,253,520,253, 469,248,455,265,445,290]
		_ink(7, 8, LEAF, stalk)
		_ink(8, 3, MOSS, stalk)
		_ink(8, 5, LEAF, [585,305, 575,273,535,286,521,301])
		_ink(8, 5, LEAF, [569,272, 556,260,522,244,505,225])
		_leaf(9, Vector2(609,349), Vector2(626,259), 20)
		_leaf(9, Vector2(613,359), Vector2(539,343), 17)
		_leaf(9, Vector2(511,235), Vector2(472,212), 12)
		_bell(Vector2(445,290), .5, 1.05)
		_bell(Vector2(521,301), .24, .84)
		_bell(Vector2(505,225), 1.13, .77)
		_here()
		_ink(7, 6, LEAF, [32,37, 100,25,99,75,111,97])
		_ink(7, 4, LEAF, [64,40, 50,52,48,65,49,78])
		_leaf(9, Vector2(64,40), Vector2(136,27), 16)
		_bell(Vector2(111,97), -.48, .88)
		_bell(Vector2(49,78), -.22, .75)
		_here()
		for p: Vector2 in [Vector2(81,191), Vector2(229,337), Vector2(446,149),
				Vector2(641,87), Vector2(731,67), Vector2(963,51)]:
			var lean := sin(p.x) * 5.0
			_leaf(20, p, p + Vector2(-15,-19-lean), 7)
			_leaf(20, p, p + Vector2(18-lean,-15+lean), 8)
			_oval(22, OCHRE, p.x+lean,p.y-23, 3.2,4)
			_oval(23, MILK, p.x-8,p.y+5, 5.2,2.4)
			_oval(23, MILK, p.x+3,p.y+9, 3,2.4)
		# Rest the lower-right corner under the journal's selection card.
		_ink(4, 3, Color("cfa86d"), [700,364,801,369,969,386,979,284])
		_ink(4, 2, Color("cfa86d"), [38,369,110,390,224,374,281,367])
