extends "res://features/hollow/home/joinery.gd"
## A pressed acorn cap over a hazel frame. Z=0 is the outer face of the
## two jambs. A full-height opening runs under the arched lintel.

func walls() -> void:
	# Pale clay fills the woven hazel frame. The alpha channel marks these
	# panels for the plaster finish in the wood shader.
	plank(Vector3(0, 1.115, -4.0), Vector3(2.5, 1.13, 0.104), "e2bf96", 0.0, 0.32)
	for s: float in [-1.0, 1.0]:
		plank(Vector3(2.4 * s, 1.115, -1.96), Vector3(0.104, 1.13, 1.99), "dfbb93", 0.0, 0.32)
		plank(Vector3(2.27 * s, 0.32, -1.96), Vector3(0.060, 0.040, 1.97), "a36a3c")
		for d: float in [-1.13, -2.62]:
			cord([Vector3(2.28*s,0.02,d+0.05), Vector3(2.27*s,0.71,d),
				Vector3(2.28*s,1.53,d-0.025), Vector3(2.29*s,2.24,d+0.025)],
				[0.080,0.065,0.059,0.076], "9c6038", 11)
			cord([Vector3(2.28*s,1.82,d-0.01), Vector3(2.28*s,2.00,d-0.19),
				Vector3(2.28*s,2.21,d-0.35)], [0.052,0.048,0.051], "a5673b", 9)
	plank(Vector3(0, 0.32, -3.88), Vector3(2.31, 0.040, 0.055), "a36a3c")
	for s: float in [-1.0, 1.0]:
		# The exposed cutaway ends in a rooted jamb, just outside the opening.
		# The post remains when the porch and cap are lifted for the room view.
		cord([Vector3(2.73*s,-0.16,-0.12), Vector3(2.49*s,0.36,-0.035),
			Vector3(2.39*s,1.12,0.005), Vector3(2.40*s,1.87,-0.025), Vector3(2.38*s,2.40,-0.075)],
			[0.27,0.205,0.173,0.157,0.18], "75412b", 15)
		oval(Vector3(2.38*s,2.398,-0.075),Vector3(0.176,0.045,0.173),"78412a","c08650",0.0,0.12,16)
		for r: float in [0.065,0.112,0.151]:
			loop(Vector3(2.38*s,2.438,-0.075),Vector3(r,0,0),Vector3(0,0,r*0.91),0.0055,"8f5834")
		for j in 4:
			var x := s * (2.29 + 0.059*j)
			var z := 0.123 + 0.015*sin(j*1.9)
			cord([Vector3(x+s*0.15,0.28,z-0.036),Vector3(x+s*0.045,0.74,z),
				Vector3(x,1.30,z+0.006),Vector3(x+s*0.02,1.88,z-0.020),Vector3(x+s*0.02,2.25,z-0.052)],
				[0.001,0.005,0.004,0.004,0.001], "a6673c" if j % 2 else "583324", 5)
		knot(Vector3(2.39*s,1.95,-0.02),0.205,s)
		cord([Vector3(2.18*s,-0.11,-3.79), Vector3(2.24*s,0.74,-3.81),
			Vector3(2.22*s,1.71,-3.82), Vector3(2.23*s,2.32,-3.84)], [0.18,0.142,0.129,0.166], "673524", 12)
		cord([Vector3(2.22*s,1.68,-3.79),Vector3(1.99*s,1.95,-3.78),Vector3(1.70*s,2.22,-3.79)],
			[0.12,0.102,0.095],"74422b",12)
		for i in 3:
			var d := 0.45 + i * 1.48
			cord([Vector3(2.99*s,-0.18,-d), Vector3(2.62*s,0.61,-d-0.13),
				Vector3(2.49*s,1.31,-d), Vector3(2.49*s,2.33,-d+0.09)], [0.29,0.23,0.169,0.18], "713522", 11)
			oval(Vector3(2.93*s,0.09,-d), Vector3(0.43,0.26,0.56), "365021", "88a83b", 0, 0.73)
	cord([Vector3(-2.43,2.18,-3.86), Vector3(-0.6,2.24,-3.84), Vector3(2.44,2.20,-3.9)],
		[0.156,0.127,0.18], "603423", 13)

func floorboards() -> void:
	# Dark subfloor under the bevels keeps the meadow outside the room.
	plank(Vector3(0,-0.046,-1.871),Vector3(2.32,0.051,2.046),"845737")
	for i in 17:
		var z := 0.092-0.238*i
		var join := 1.30*sin(float(i)*2.23+0.47)
		for section in 2:
			var lo := -2.36 if section == 0 else join+0.0015
			var hi := join-0.0015 if section == 0 else 2.36
			var tone: String = ["c18c59", "bd8754", "c3935e", "b98758", "c1905c", "b98a59", "c59661"][(i*3+section*2)%7]
			# Shallow bevels leave a fine joint, with a staggered butt on each row.
			plank(Vector3((lo+hi)*0.5,0.006,z),Vector3((hi-lo)*0.5,0.007,0.1175),tone,0.0,1.0,0.005)
		if i % 3 != 1:
			for s: float in [-1.0,1.0]:
				for d: float in [-1.0,1.0]:
					var p := Vector3(join+s*0.037,0.012,z+d*0.062)
					oval(p,Vector3(0.010,0.0025,0.010),"855934","b68a55",0.0,0.0,8)
	plank(Vector3(0,-0.035,0.256), Vector3(1.15,0.05,0.119), "c2854e")
	for s: float in [-1.0, 1.0]:
		plank(Vector3(2.27*s,0.064,-1.97), Vector3(0.065,0.082,1.96), "623022")
	plank(Vector3(0,0.064,-3.85), Vector3(2.31,0.082,0.06), "5f3321")

func _bend(points: Array, widths: Array) -> Array:
	# The door frame is bent from green hazel. Interpolate its centreline
	# before sweeping the bark so that the arch has a continuous curve.
	var path := []
	var radii := []
	for i in range(points.size() - 1):
		var a: Vector3 = points[maxi(0, i - 1)]
		var b: Vector3 = points[i]
		var c: Vector3 = points[i + 1]
		var d: Vector3 = points[mini(points.size() - 1, i + 2)]
		for j in 6:
			var t := float(j) / 6.0
			var t2 := t*t
			var t3 := t2*t
			path.append(0.5 * ((2.0*b) + (-a+c)*t + (2.0*a-5.0*b+4.0*c-d)*t2 + (-a+3.0*b-3.0*c+d)*t3))
			radii.append(lerpf(float(widths[i]),float(widths[i+1]),t))
	path.append(points.back())
	radii.append(widths.back())
	return [path,radii]

func _frame_grain(path: Array, radii: Array) -> void:
	# A few long raised fibres break the light on the front of each bent
	# length. Their offsets follow its changing radius and disappear at the feet.
	for strand in 4:
		var line := []
		var width := []
		for i in range(1, path.size() - 1):
			var tangent: Vector3 = (path[i+1] - path[i-1]).normalized()
			var front := Vector3.BACK.slide(tangent).normalized()
			var across := tangent.cross(front).normalized()
			var t := float(i) / float(path.size() - 1)
			var v := -0.69 + strand * 0.43 + 0.045*sin(t*13.0 + strand*2.0)
			var r := float(radii[i]) * 0.991
			line.append(Vector3(path[i]) + across*r*v + front*r*sqrt(1.0-v*v))
			width.append(0.0028 * minf(1.0, minf(t, 1.0-t)*14.0))
		cord(line,width,"c38e5b" if strand % 2 else "92603d",5)

func _wood_peg(p: Vector3) -> void:
	# The end of the wooden dowel is flush with the outer face of the jamb.
	oval(p,Vector3(0.042,0.042,0.016),"704329","c18b54",0.0,0.0,12)
	loop(p+Vector3.BACK*0.013,Vector3.RIGHT*0.026,Vector3.UP*0.026,0.003,"805533")

func _curtain_tie(side: float) -> void:
	# The cord turns around the gathered silk and post. The small bight and
	# two unequal ends are pulled through the turns at the front.
	var centre := Vector3(side*1.089,0.902,0.221)
	for turn in 2:
		for strand in 2:
			var line := []
			for i in 65:
				var a := TAU * float(i) / 64.0
				var twist := a*13.0 + PI*strand
				var ring := Vector3(cos(a)*0.195,0.0,sin(a)*0.192)
				var fibre := Vector3(cos(a)*cos(twist),sin(twist),sin(a)*cos(twist))*0.008
				line.append(centre + ring + fibre + Vector3.UP*(0.035*turn-0.017+0.010*cos(a)*side))
			cord(line,[0.010],"e4a756" if strand else "c18440",6)
	var p := centre + Vector3.BACK*0.195
	var bight := [p+Vector3(0.014*side,0.011,0.0),p+Vector3(0.054*side,0.056,0.017),
		p+Vector3(0.090*side,0.059,0.029),p+Vector3(0.105*side,0.024,0.035),
		p+Vector3(0.089*side,-0.011,0.037),p+Vector3(0.043*side,-0.023,0.030),
		p+Vector3(0.005*side,-0.002,0.016)]
	var curve := _bend(bight,[0.013,0.015,0.015,0.015,0.015,0.013,0.012])
	cord(curve[0],curve[1],"e7ae5f",7)
	var tail := [p+Vector3(-0.012*side,0.006,0.010),p+Vector3(-0.020*side,-0.030,0.041),
		p+Vector3(-0.043*side,-0.092,0.044),p+Vector3(-0.036*side,-0.145,0.028),
		p+Vector3(-0.021*side,-0.181,0.016)]
	curve = _bend(tail,[0.013,0.017,0.015,0.010,0.006])
	cord(curve[0],curve[1],"d99d50",7)
	oval(p+Vector3(0.002*side,0.0,0.017),Vector3(0.027,0.031,0.021),"9e6230","eab36a",0.25*side,0.0,10)

func porch() -> void:
	for s: float in [-1.0, 1.0]:
		for i in 7:
			var colour: String = ["c08a56", "b68050", "c49461", "b78354"][i % 4]
			plank(Vector3(s*(0.968+0.219*i),1.112,0), Vector3(0.112,1.14,0.10), colour)
		var jamb := [
			Vector3(2.57*s,-0.15,0), Vector3(2.32*s,0.53,0.09), Vector3(2.33*s,1.20,0.085),
			Vector3(2.22*s,1.85,0.061), Vector3(1.95*s,2.34,0.083),
		]
		var outer := _bend(jamb,[0.31,0.203,0.148,0.137,0.175])
		cord(outer[0],outer[1],"9b613c",16)
		_frame_grain(outer[0],outer[1])
		var post := [Vector3(1.01*s,-0.12,0.11),Vector3(0.974*s,0.53,0.124),
			Vector3(0.984*s,1.12,0.128),Vector3(0.968*s,1.86,0.117),
			Vector3(0.764*s,2.09,0.15),Vector3(0.32*s,2.231,0.13),Vector3(0,2.27,0.14)]
		var inner := _bend(post,[0.165,0.114,0.099,0.126,0.132,0.126,0.141])
		cord(inner[0],inner[1],"b17a49",16)
		_frame_grain(inner[0],inner[1])
		_wood_peg(Vector3(0.978*s,1.807,0.242))
		_wood_peg(Vector3(2.244*s,1.787,0.194))
		cord([Vector3(1.10*s,0.12,0.14),Vector3(1.64*s,0.09,0.12),Vector3(2.52*s,0.13,0.11)],
			[0.095,0.12,0.15],"653624",11)
		# A real return and a short hanging end under the two windings.
		_curtain_tie(s)
		for i in 8:
			var p := Vector3(s*(1.34+0.19*i),0.086,0.188+0.076*sin(1.6*i))
			oval(p,Vector3(0.20,0.17+0.06*cos(i),0.199),"263e1e","80a537",0.0,0.73,10)
			if i % 3 == 1:
				flower(p + Vector3(0.018,0.151,0.115), 0.096)
	plank(Vector3(0,2.154,0.0),Vector3(1.0,0.206,0.10),"a66c41")
	# A portlight over a ledge and a flowering bough beside the entrance.
	pane(Vector3(-1.68,1.286,0.202),0.397)
	for j in 3:
		oval(Vector3(-1.95+0.086*j,0.977,0.297), Vector3(0.054,0.074,0.053),"612720","df4a39",0.11*j)
	for i in 6:
		var a := i * 0.63
		var p := Vector3(1.93+0.26*cos(a),0.32+0.229*i,0.19)
		leaf(p,p+Vector3(-0.27+0.59*sin(a*1.67),0.541,0.126),
			Vector3(0.195,0,0.012),Vector3(0.0,0.0,0.131),"739335",2)
		if i % 2:
			flower(p + Vector3(-0.071,0.08,0.23), 0.122, "ffc4b2")

func curtains() -> void:
	# Gather the silk at the same point as the hazel post's bindings.
	for s: float in [-1.0, 1.0]:
		for row in 25:
			var t := float(row)/24.0
			var gather := smoothstep(0.0,0.54,absf(t - 0.4))
			for j in 21:
				var v := j/20.0
				var width := 0.213+0.311*gather
				var x := 1.092+(v-0.5)*width+0.08*gather
				var h := 0.075+2.10*t+0.097*v*v*gather
				var fold := cos(v*TAU*3.0+0.55*t)
				var d := 0.302+0.041*gather+0.031*fold
				var dye := Color("a44349").lerp(Color("f69d87"),0.59+0.32*fold)
				if row == 1 or j == 0:
					dye = Color("f6bc7a")
				_point(Vector3(s*x,h,d),dye)
			if row:
				for j in 20:
					_stitch(index-42+j,index-41+j,21)

func _dome(angle: float, high: float, out: float) -> Vector3:
	var x := cos(angle)
	var z := sin(angle)
	var width := cos(high)*2.99 + out
	var depth := cos(high)*2.65 + out
	return Vector3(signf(x)*sqrt(absf(x))*width,2.202+1.58*sin(high)+out*sin(high),
		-1.94+signf(z)*sqrt(absf(z))*depth)

func roof() -> void:
	for row in 20:
		for i in 96:
			_point(_dome(TAU*i/96.0,1.569*row/19.0,0),Color("6d3424"))
		if row:
			_row(96)
	# Equal-length steps around a softened rectangle keep the corner scales
	# close in size to the ones over the door.
	for row in 6:
		var count: int = [32,30,26,22,16,10][row]
		for tile in count:
			var hue: String = ["a45931","9b4a2b","aa6236","b16637","9d5231"][(tile+row*3)%5]
			for i in 7:
				var t := i/6.0
				for j in 9:
					var v := (j-4.0)/4.0
					var q := TAU*(tile + 0.5*(row%2) + 0.57*v)/count
					var angle := atan2(sin(q)*absf(sin(q)),cos(q)*absf(cos(q)))
					var high := 0.222*row+0.334*t-0.047+(0.091*v*v)*(1.0-t)
					var relief := 0.05+0.165*(1.0-v*v)*(1.0-0.56*t)
					var p := _dome(angle,high,relief)
					p.y += relief * 0.42
					_point(p,Color(hue).darkened(0.22*absf(v)+0.19*(1.0-t)))
				if i:
					for j in 8:
						_stitch(index-18+j,index-17+j,9)
	var apex := Vector3(0,3.81,-1.94)
	oval(apex,Vector3(0.85,0.26,0.74),"814029","ae6038",0,0.29,24)
	cord([apex,apex+Vector3(0.084,0.35,0),apex+Vector3(0.41,0.624,0.04),
		apex+Vector3(0.495,0.854,0.19)], [0.269,0.184,0.14,0.105],"6c3923",13)
	leaf(apex+Vector3(0.42,0.6,0.1),apex+Vector3(-0.82,0.31,1.08),
		Vector3(0.239,0.112,0.406),Vector3(0,0.36,0),"87a735")
	leaf(apex+Vector3(0.40,0.61,0.11),apex+Vector3(1.49,0.37,0.55),
		Vector3(-0.13,0.061,0.407),Vector3(0,0.26,0),"719036")
