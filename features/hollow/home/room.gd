extends "res://features/hollow/home/joinery.gd"
## Small signs of the households who came to help. Leave a bare shelf
## and a turning circle in the middle for the new occupant.

# Only the near-side pillow post keeps a long end. Both turns still sit
# on the hazel. The loop leans out towards the aisle and a little down.
func _pillow_knot(at: Vector3) -> void:
	var post := at + Vector3.RIGHT*0.006
	var tilt := Vector3(0.066,0.008,0)
	loop(post - Vector3.UP*0.017,Vector3.FORWARD*0.066,tilt,0.017,"e49335")
	loop(post + Vector3.UP*0.017,Vector3.FORWARD*0.066,tilt,0.018,"ffd261")
	# Pull a bight through the two turns, with both ends buried in the binding.
	cord([at+Vector3(0.030,0.020,0.060), at+Vector3(0.034,0.026,0.087), at+Vector3(0.044,0.050,0.089),
		at+Vector3(0.062,0.071,0.082), at+Vector3(0.084,0.088,0.070), at+Vector3(0.113,0.094,0.059),
		at+Vector3(0.140,0.086,0.051), at+Vector3(0.164,0.065,0.045), at+Vector3(0.179,0.034,0.044),
		at+Vector3(0.184,0.000,0.051), at+Vector3(0.176,-0.033,0.066), at+Vector3(0.156,-0.061,0.087),
		at+Vector3(0.128,-0.081,0.110), at+Vector3(0.095,-0.087,0.124), at+Vector3(0.065,-0.079,0.127),
		at+Vector3(0.040,-0.057,0.123), at+Vector3(0.023,-0.031,0.110), at+Vector3(0.009,-0.006,0.090),
		at+Vector3(-0.001,0.007,0.064)],
		[0.012,0.017,0.019,0.018], "ffe58a",8)
	# The short end crosses the neck, then kinks back towards the wood.
	cord([at+Vector3(0.006,0.024,0.070), at+Vector3(0.012,0.005,0.107), at+Vector3(0.008,-0.018,0.132),
		at+Vector3(-0.007,-0.043,0.123), at+Vector3(-0.026,-0.075,0.110), at+Vector3(-0.031,-0.106,0.104),
		at+Vector3(-0.021,-0.139,0.116), at+Vector3(-0.010,-0.152,0.126)],
		[0.012,0.020,0.019,0.018,0.016,0.014,0.010,0.005], "ffbd4b",7)
	oval(at+Vector3(-0.010,-0.152,0.126),Vector3(0.005,0.006,0.005),"bf752b","ffd477",0,0,6)

func cradle() -> void:
	plank(Vector3(0,0.17,0), Vector3(0.559,0.064,0.955), "985936")
	for s: float in [-1.0, 1.0]:
		for e: float in [-1.0, 1.0]:
			var base := Vector3(0.503*s,0,0.884*e)
			var top := base + Vector3(0,0.51 if e > 0 else 0.75,0)
			cord([base,base.lerp(top,0.56)+Vector3(s*0.02,0,0),top],[0.063,0.048,0.053],"754026",10)
			oval(top, Vector3(0.074,0.092,0.074),"8c4227","da9445")
			var tie := top - Vector3.UP*0.116
			if s > 0.0 and e < 0.0:
				_pillow_knot(tie)
			else:
				knot(tie,0.062,s)
		cord([Vector3(s*0.51,0.25,0.91),Vector3(s*0.552,0.193,0),
			Vector3(s*0.51,0.25,-0.91)], [0.065,0.055,0.065], "6a3925",10)
	# A little arch repeats the silhouette of the shelter at the pillow.
	cord([Vector3(-0.50,0.67,-0.88),Vector3(-0.37,0.85,-0.905),
		Vector3(-0.18,0.934,-0.926),Vector3(0,0.96,-0.93),Vector3(0.21,0.916,-0.927),
		Vector3(0.39,0.83,-0.91),Vector3(0.50,0.67,-0.88)],[0.046],"b36b33",10)
	for j in 7:
		var x := (j-3)*0.124
		leaf(Vector3(x*0.95,0.24,-0.923),Vector3(x,0.935-0.81*x*x,-0.90),
			Vector3(0.146,0.013,0),Vector3(0,0,-0.071),"8a9f3b",2)
	flower(Vector3(0,0.959,-0.89),0.102)
	plank(Vector3(0,0.303,0),Vector3(0.525,0.117,0.889),"d4b86a")
	for j in 28:
		var a := j*TAU/28.0
		var x := 0.44*signf(cos(a))*pow(absf(cos(a)),0.39)
		var z := 0.829*signf(sin(a))*pow(absf(sin(a)),0.39)
		oval(Vector3(x,0.303,z), Vector3(0.111,0.102,0.123),"4e632b","9bb73e",0.0,0.63,10)
	oval(Vector3(0,0.46,-0.59), Vector3(0.407,0.102,0.26),"e4a674","ffebba",0.034,0.1,28)
	loop(Vector3(0,0.481,-0.59), Vector3.RIGHT*0.39,Vector3.BACK*0.25,0.01,"dc8459")
	# Three newly cut buds from the picker beside the headboard.
	for s: float in [-1.0,1.0]:
		leaf(Vector3(s*0.436,0.67,-0.866),Vector3(s*0.611,0.853,-0.826),
			Vector3(0.066,0,0.043),Vector3(0,0.008,0.028),"87a331",1)

func sitting_room() -> void:
	# A rug coiled outwards from a seed. The pale bands are inlaid
	# rather than raised over the walking surface.
	oval(Vector3(0.176,0.012,-1.81),Vector3(1.071,0.016,1.15),"442637","81413d",0,0.13,38)
	for i in 18:
		var r := 0.058 + 0.056*i
		var colour: String = ["965343","ac6851","b7704e","cb8f56","b55c45","98443b"][i%6]
		if i == 14 or i == 16:
			colour = "e1ae64"
		loop(Vector3(0.176,0.016,-1.81),Vector3.RIGHT*r,Vector3.BACK*r*1.076,0.023,colour)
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
	# A collector's sprig reaching over the shelf.
	for i in 3:
		var foot := Vector3(1.978,0.752,-2.262)
		var end := foot + Vector3(-0.234+0.15*i,0.31+0.06*sin(i*2.1),0.151*i)
		cord([foot,foot.lerp(end,0.57)+Vector3(0.04,0,0.01),end],[0.014,0.012,0.007],"7c8d34")
		flower(end,0.098,"fff7ec" if i < 2 else "e7979e")

func cloth() -> void:
	# The quilt shader uses these row fractions to open the cover without
	# rebuilding the surface. UV.y runs from the foot end to the tucked edge.
	for i in 35:
		for j in 47:
			var u := j/46.0
			var v := i/34.0
			spool.set_uv(Vector2(u,v))
			_point(Vector3((u-0.5)*1.18,0.46,0.96-1.21*v),Color.WHITE)
		if i:
			for j in 46:
				_stitch(index-94+j,index-93+j,47)
