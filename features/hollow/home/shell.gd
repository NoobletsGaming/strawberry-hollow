extends "res://features/hollow/home/joinery.gd"
## A pressed acorn cap over a hazel frame. Z=0 is the outer face of the
## two jambs. A full-height opening runs under the arched lintel.

func walls() -> void:
	for i in 10:
		var h := 0.111 + i * 0.23
		var bark: String = ["8d4b31", "9a5637", "a8613c", "915037"][i % 4]
		plank(Vector3(0, h, -4.0), Vector3(2.5, 0.118, 0.104), bark)
		for s: float in [-1.0, 1.0]:
			plank(Vector3(2.4 * s, h, -1.96), Vector3(0.104, 0.118, 1.99), bark)
	for s: float in [-1.0, 1.0]:
		cord([Vector3(2.18*s,-0.11,-3.79), Vector3(2.24*s,0.74,-3.81),
			Vector3(2.22*s,1.71,-3.82), Vector3(2.23*s,2.32,-3.84)], [0.18,0.142,0.129,0.166], "673524", 12)
		for i in 3:
			var d := 0.45 + i * 1.48
			cord([Vector3(2.99*s,-0.18,-d), Vector3(2.62*s,0.61,-d-0.13),
				Vector3(2.49*s,1.31,-d), Vector3(2.49*s,2.33,-d+0.09)], [0.29,0.23,0.169,0.18], "713522", 11)
			oval(Vector3(2.93*s,0.09,-d), Vector3(0.43,0.26,0.56), "365021", "88a83b", 0, 0.73)
	cord([Vector3(-2.43,2.18,-3.86), Vector3(-0.6,2.24,-3.84), Vector3(2.44,2.20,-3.9)],
		[0.156,0.127,0.18], "603423", 13)

func floorboards() -> void:
	# Dark subfloor under the bevels keeps the meadow outside the room.
	plank(Vector3(0,-0.046,-1.871),Vector3(2.32,0.051,2.046),"5b3223")
	for i in 17:
		var tone: String = ["ac663f", "bc7749", "af7046", "bc8253", "bd7547"][i % 5]
		plank(Vector3(0,-0.027,0.092-0.238*i), Vector3(2.36,0.04,0.12), tone)
	plank(Vector3(0,-0.035,0.256), Vector3(1.15,0.05,0.119), "c2854e")
	for s: float in [-1.0, 1.0]:
		plank(Vector3(2.27*s,0.064,-1.97), Vector3(0.065,0.082,1.96), "623022")
	plank(Vector3(0,0.064,-3.85), Vector3(2.31,0.082,0.06), "5f3321")

func porch() -> void:
	for s: float in [-1.0, 1.0]:
		for i in 7:
			var colour: String = ["bd7440", "b96937", "cf8849", "b76a38"][i % 4]
			plank(Vector3(s*(0.968+0.219*i),1.112,0), Vector3(0.112,1.14,0.10), colour)
		var jamb := [
			Vector3(2.57*s,-0.15,0), Vector3(2.32*s,0.53,0.09), Vector3(2.33*s,1.20,0.085),
			Vector3(2.22*s,1.85,0.061), Vector3(1.95*s,2.34,0.083),
		]
		cord(jamb,[0.31,0.203,0.148,0.137,0.175],"773a24",12)
		var post := [Vector3(1.01*s,-0.12,0.11),Vector3(0.974*s,0.53,0.124),
			Vector3(0.984*s,1.12,0.128),Vector3(0.968*s,1.86,0.117),
			Vector3(0.764*s,2.09,0.15),Vector3(0.32*s,2.231,0.13),Vector3(0,2.27,0.14)]
		cord(post,[0.165,0.114,0.099,0.126,0.132,0.126,0.141],"804227",12)
		cord([Vector3(1.10*s,0.12,0.14),Vector3(1.64*s,0.09,0.12),Vector3(2.52*s,0.13,0.11)],
			[0.095,0.12,0.15],"653624",11)
		# A real return and a short hanging end under the two windings.
		knot(Vector3(1.089*s,0.902,0.221),0.211,-s)
		for i in 8:
			var p := Vector3(s*(1.34+0.19*i),0.086,0.188+0.076*sin(1.6*i))
			oval(p,Vector3(0.20,0.17+0.06*cos(i),0.199),"263e1e","80a537",0.0,0.73,10)
			if i % 3 == 1:
				flower(p + Vector3(0.018,0.151,0.115), 0.096)
	plank(Vector3(0,2.154,0.0),Vector3(1.0,0.206,0.10),"894329")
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
